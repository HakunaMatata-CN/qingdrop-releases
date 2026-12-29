"""Offline tests for promoting an already tested release without a Windows job."""
import copy
import os
import unittest
from unittest.mock import patch

import Publish as P
import Resolve as R
import TestRelease as T

VERSION = '3.7.2'

class Promotion(unittest.TestCase):
    def setUp(self):
        self.fx = T.Publication()
        self.addCleanup(self.fx.doCleanups)
        self.fx.setUp()
        self.fx.run_release()
        self.local = self.fx.local[0]
        self.fx.upstream[0]['prerelease'] = False
        self.fx.calls.clear()
        files = P.promotion_files(VERSION)
        self.contents = {}
        for index, asset in enumerate(self.local['assets'], start=100):
            asset['id'] = index
            path = files[asset['name']][0]
            self.contents[index] = path.read_bytes()
            path.unlink()  # No local build available to the publisher.

    def download(self, cmd, *, stdout, **kwargs):
        aid = int(cmd[-1].rsplit('/', 1)[1])
        self.assertEqual(cmd[-1], f'repos/{R.OWNER}/releases/assets/{aid}')
        self.assertIn('application/octet-stream', ' '.join(cmd))
        stdout.write(self.contents[aid])

    def run_promotion(self, download=None):
        with patch.object(P.subprocess, 'run', side_effect=download or self.download):
            P.promote(VERSION, T.SHA)

    def test_no_rebuild_no_upload_and_idempotent(self):
        before = copy.deepcopy(self.local['assets'])
        self.run_promotion()
        self.assertFalse(self.local['prerelease'])
        self.assertEqual(self.local['assets'], before)
        self.run_promotion()
        self.assertEqual(self.fx.calls, ['edit'])

    def test_different_checkout_requires_identical_build_inputs(self):
        head = 'd'*40
        self.fx.head = head
        with patch.dict(os.environ, GITHUB_SHA=head), \
             patch.object(P.subprocess, 'check_output', return_value=head+'\n'), \
             patch.object(R, 'same_inputs', create=True, return_value=False) as check:
            self.assertRaises(ValueError, self.run_promotion)
            self.assertEqual(self.fx.calls, [])
            check.assert_called_once_with(head, T.HEAD)
            check.return_value = True
            self.run_promotion()
            self.assertEqual(self.fx.calls, ['edit'])
            self.assertEqual(self.local['target_commitish'], T.HEAD)

    def test_impersonation_unsafe_files_and_moved_tags_fail_closed(self):
        for key, value in [
                ('author', {'login':'someone'}), ('name', 'different product'),
                ('target_commitish', T.SHA), ('tag_name', 'v3.7.3'),
                ('body', self.local['body']*2), ('body', self.local['body'].replace(T.SHA, T.HEAD))]:
            with self.subTest(key=key):
                self.assertRaises(ValueError, P.promotion_source, VERSION, T.SHA,
                                  dict(self.local, **{key:value}), T.HEAD)
        for field, value in [('name','../evil'), ('size', 1 << 30), ('state','starter'),
                             ('id', self.local['assets'][1]['id'])]:
            with self.subTest(field=field), patch.dict(self.local['assets'][0], {field:value}):
                self.assertRaises(ValueError, self.run_promotion)
        self.fx.refs[f'{R.OWNER}/git/ref/tags/v{VERSION}'] = T.SHA
        self.assertRaises(ValueError, self.run_promotion)
        self.assertEqual(self.fx.calls, [])

    def test_bytes_must_match_release_digests_and_sizes(self):
        original = self.contents[100]
        for damaged in [original[:-1], original+b'x', original[:-1]+b'x']:
            self.contents[100] = damaged
            self.assertRaises(ValueError, self.run_promotion)
        self.assertEqual(self.fx.calls, [])

    def test_recheck_after_download(self):
        def mutate(cmd, **kwargs):
            self.download(cmd, **kwargs)
            if cmd[-1].endswith('/103'):
                self.local['assets'][0]['id'] = 999
        self.assertRaises(ValueError, self.run_promotion, mutate)
        self.local['assets'][0]['id'] = 100
        def move(cmd, **kwargs):
            self.download(cmd, **kwargs)
            self.fx.sha = T.HEAD
        self.assertRaises(ValueError, self.run_promotion, move)
        self.assertEqual(self.fx.calls, [])

if __name__ == '__main__':
    unittest.main()
