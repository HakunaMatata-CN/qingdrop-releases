"""Offline tests with a real installer-shaped fixture, nested ZIP and mocked GitHub."""
import hashlib
import io
import os
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch
import zipfile

import Delivery as D
import Resolve as R
import TestRelease as T

VERSION = '3.7.2'
SHA, HEAD = T.SHA, T.HEAD


class Delivery(unittest.TestCase):
    def setUp(self):
        self.fixture = T.Publication()
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.root = Path.cwd()
        self.item = dict(id=7, expired=False, name=f'qingdrop-preview-{VERSION}-{SHA}-1',
                         workflow_run=dict(id=12, head_branch='main', head_sha=HEAD,
                                           repository_id=2, head_repository_id=2))
        self.repo = dict(id=2, full_name=R.OWNER)
        self.run = dict(id=12, run_number=4, run_attempt=1, path='.github/workflows/windows.yml',
                        status='completed', conclusion='failure', event='schedule',
                        head_sha=HEAD, head_branch='main', repository=self.repo, head_repository=self.repo)
        self.jobs = [dict(name='Preview / '+stage, run_id=12, run_attempt=1, head_sha=HEAD,
                          status='completed', conclusion='success',
                          steps=[dict(name=marker, conclusion='success')])
                     for stage, marker in [('verify', 'Windows checks passed'), ('package', 'Package uploaded')]]
        self.make_zip()
        self.enterContext(patch.dict(os.environ, GITHUB_RUN_ID='13', GITHUB_RUN_NUMBER='5'))
        self.enterContext(patch.object(R, 'api', side_effect=self.api))
        self.download = self.enterContext(patch.object(subprocess, 'run', side_effect=self.fetch))

    def make_zip(self, extra=None):
        data = io.BytesIO()
        with zipfile.ZipFile(data, 'w') as archive:
            for path in (self.fixture.exe, str(self.fixture.exe)+'.sha256', 'source.zip', 'resolved.json'):
                archive.write(path)
            if extra:
                archive.writestr(extra, b'bad')
        self.payload = data.getvalue()
        self.digest = hashlib.sha256(self.payload).hexdigest()
        self.item.update(size_in_bytes=len(self.payload), digest='sha256:'+self.digest)

    def api(self, path):
        prefix = R.OWNER+'/actions/'
        if path in [prefix+'artifacts?per_page=100', prefix+'runs/12/artifacts?per_page=100']:
            return {'artifacts':[self.item]}
        if path == prefix+'runs/12':
            return self.run
        if path == prefix+'runs/12/jobs?per_page=100&filter=all':
            return {'jobs':self.jobs}
        if path == prefix+'runs/12/jobs?per_page=100':
            return {'jobs':[j for j in self.jobs if j['run_attempt'] == self.run['run_attempt']]}
        return self.fixture.api(path)

    def fetch(self, cmd, stdout, **kwargs):
        self.assertEqual(cmd, ['gh', 'api', f'repos/{R.OWNER}/actions/artifacts/7/zip'])
        stdout.write(self.payload)

    def deliver(self):
        D.deliver(VERSION, SHA, True, 12, '7', self.digest)

    def test_prior_failed_publish_reuses_verified_bytes(self):
        item = D.recover(VERSION, SHA, True)
        self.assertEqual(item, {'run':12, 'id':7, 'digest':self.digest})
        self.download.assert_not_called()
        D.deliver(VERSION, SHA, True, item['run'], item['id'], item['digest'])
        self.assertEqual(self.fixture.calls, ['create','upload','edit'])
        self.assertEqual(Path.cwd(), self.root)

    def test_current_unfinished_run_with_both_markers(self):
        self.run.update(status='in_progress', conclusion=None)
        with patch.dict(os.environ, GITHUB_RUN_ID='12'):
            self.assertIsNone(D.recover(VERSION, SHA, True))
            self.deliver()
            self.assertIn('edit', self.fixture.calls)

    def test_rerun_only_publisher(self):
        self.run.update(run_attempt=2, status='in_progress', conclusion=None)
        with patch.dict(os.environ, GITHUB_RUN_ID='12'):
            self.deliver()
            self.assertIn('edit', self.fixture.calls)

    def test_rerun_package_uses_prior_verify_but_never_superseded_jobs(self):
        self.run.update(run_attempt=2)
        self.jobs.insert(0, dict(self.jobs[1], run_attempt=2))
        self.assertIsNone(D.recover(VERSION, SHA, True))
        self.item.update(name=f'qingdrop-preview-{VERSION}-{SHA}-2')
        self.assertEqual(D.recover(VERSION, SHA, True)['id'], 7)
        self.run.update(run_attempt=3)
        self.jobs.append(dict(self.jobs[1], run_attempt=3, conclusion='failure'))
        self.assertIsNone(D.recover(VERSION, SHA, True))
        self.assertRaises(ValueError, self.deliver)
        self.download.assert_not_called()

    def test_identity_checks(self):
        self.assertIsNone(D.recover(VERSION, SHA, False))
        self.assertIsNone(D.recover(VERSION, 'f'*40, True))
        self.assertIsNone(D.recover('3.7.3', SHA, True))
        for obj, change in [
                (self.item, dict(expired=True)), (self.item, dict(name='qingdrop-preview-3.7.2-1')),
                (self.item['workflow_run'], dict(head_sha='a'*40)), (self.item['workflow_run'], dict(head_repository_id=3)),
                (self.run, dict(status='in_progress')), (self.run, dict(event='pull_request_target')),
                (self.run, dict(path='.github/workflows/other.yml')), (self.run, dict(head_branch='other')),
                (self.run, dict(head_repository=dict(id=2, full_name='Other/fork'))),
                (self.jobs[1], dict(run_attempt=2)), (self.jobs[0], dict(conclusion='failure')),
                (self.jobs[0]['steps'][0], dict(conclusion='skipped')), (self.jobs[1], dict(steps=[]))]:
            with self.subTest(change=change), patch.dict(obj, change):
                self.assertIsNone(D.recover(VERSION, SHA, True))
                self.assertRaises(ValueError, self.deliver)
        self.download.assert_not_called()

    def test_digest_tampering_untrusted_paths_and_source_change(self):
        self.payload = b'Z' + self.payload[1:]
        self.assertRaises(ValueError, self.deliver)
        self.make_zip('../injected')
        self.assertRaises(ValueError, self.deliver)
        self.assertFalse((self.root/'injected').exists())
        Path('resolved.json').write_text('{}')
        self.make_zip()
        self.assertRaisesRegex(ValueError, 'provenance', self.deliver)
        self.assertFalse(self.fixture.calls)
        self.assertEqual(Path.cwd(), self.root)

    def test_transient_download_failure_can_retry(self):
        self.download.side_effect = subprocess.TimeoutExpired('gh', 180)
        self.assertRaises(OSError, self.deliver)
        self.assertFalse(self.fixture.calls)
        self.download.side_effect = self.fetch
        self.deliver()
        self.assertIn('edit', self.fixture.calls)
