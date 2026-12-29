"""Offline tracker regression tests. No GitHub requests or real deliveries."""
import json
import os
import runpy
import unittest
from unittest.mock import mock_open, patch
from urllib.error import HTTPError

import Track as T
from TestRelease import release

BASE, NEXT, TIP, OVERLAY = (c*40 for c in 'abcd')
SAVED = dict(run=14, id=28, digest='f'*64)


class Tracker(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.dict(os.environ, dict(
            GITHUB_REPOSITORY=T.R.OWNER, GITHUB_REF='refs/heads/main',
            GITHUB_SHA=OVERLAY, GITHUB_EVENT_NAME='schedule', GITHUB_RUN_ID='36',
        ), clear=True))
        self.upstream = [release('4.0.0')]
        self.local = []
        self.mock(T.R, 'releases', side_effect={T.R.UPSTREAM:self.upstream, T.R.OWNER:self.local}.__getitem__)
        self.api = self.mock(T.R, 'api', return_value={'object':dict(type='commit',sha=BASE)})
        self.lookup = self.mock(T.R, 'resolve', side_effect=lambda v: dict(
            version=T.R.distribution(v), sha={'4.0.0':BASE, '4.1.0':NEXT}[v]))
        self.recover = self.mock(T.D, 'recover', return_value=None)
        self.check = self.mock(T.P, 'check_tag')
        self.match = self.mock(T.P, 'promotion_source')
        self.promote = self.mock(T.P, 'promote')
        self.deliver = self.mock(T.D, 'deliver')
        self.out = self.mock(T, 'emit')
        self.mock(T, 'note')
        self.mock(T.traceback, 'print_exc')
        self.mock(T.time, 'sleep')
        self.state = self.mock(T, 'STATE')
        self.state.is_file.return_value = False

    def mock(self, module, name, **kwargs):
        return self.enterContext(patch.object(module, name, **kwargs))

    def outputs(self):
        return dict(c.args for c in self.out.call_args_list)

    def test_published_tip_does_no_work(self):
        self.local.append(dict(release('4.0.0'), body=f'<!-- QingDrop upstream={BASE} overlay={OVERLAY} -->'))
        T.resolve()
        self.out.assert_not_called()
        self.lookup.assert_not_called()
        self.recover.assert_not_called()

    def test_unreleased_tip_only_requests_probe_once(self):
        self.local.append(release('4.0.0'))
        self.api.return_value['object']['sha'] = TIP
        T.resolve()
        out = self.outputs()
        self.assertEqual(set(out), {'upcoming','tasks','prior'})
        self.assertEqual(out['upcoming'], dict(version='main',sha=TIP))
        self.assertEqual(out['tasks']['upcoming']['action'], 'probe')
        for status in ('compatible', 'conflict'):
            previous, alarms = T.classify({}, out['tasks'], {'upcoming':dict(state=status)}, {})
            self.assertFalse(alarms)
            self.assertEqual(T.plan(previous, False)['upcoming']['action'], 'hold')

    def test_preview_promotion_no_windows_build(self):
        old = release('4.0.0', True)
        self.local.append(old)
        T.resolve()
        out = self.outputs()
        self.assertTrue(out['ready'])
        self.assertNotIn('stable', out)
        self.assertEqual(out['tasks']['stable']['action'], 'promote')
        self.match.assert_called_once_with('4.0.0', BASE, old, OVERLAY)
        self.recover.assert_not_called()
        self.assertEqual(T.publish(out['tasks'], {}), {'stable':'published'})
        self.promote.assert_called_once_with('4.0.0', BASE)
        self.deliver.assert_not_called()

    def test_promotion_mismatch_blocks_replacement(self):
        self.local.append(release('4.0.0', True))
        self.match.side_effect = ValueError('Changed product inputs')
        self.assertEqual(T.plan({}, False)['stable']['action'], 'invalid')
        self.check.assert_not_called()

    def test_partial_draft_requires_verified_artifact(self):
        self.local.append(release('4.0.0', draft=True))
        self.assertEqual(T.plan({}, False)['stable']['action'], 'invalid')
        self.recover.return_value = SAVED
        T.resolve()
        out = self.outputs()
        self.assertTrue(out['ready'])
        self.assertNotIn('stable', out)
        self.assertEqual(out['tasks']['stable']['action'], 'resume')
        self.assertEqual(T.publish(out['tasks'], {}), {'stable':'published'})
        self.deliver.assert_called_once_with('4.0.0', BASE, False, 14, 28, SAVED['digest'])
        self.check.assert_not_called()

    def test_two_channels_independent(self):
        self.upstream.append(release('4.1.0', True))
        self.api.return_value['object']['sha'] = NEXT
        T.resolve()
        out = self.outputs()
        self.assertEqual(out['stable'], dict(version='4.0.0',sha=BASE))
        self.assertEqual(out['preview'], dict(version='4.1.0',sha=NEXT))
        self.assertNotIn('upcoming', out)
        tasks = out['tasks']
        builds = {'stable':dict(state='built',artifact_id='92',artifact_digest='e'*64),
                  'preview':dict(state='conflict',reason='ui.rs')}
        published = T.publish(tasks, builds)
        self.assertEqual(published, {'stable':'published'})
        self.deliver.assert_called_once_with('4.0.0', BASE, False, '36', '92', 'e'*64)
        state, alarms = T.classify({}, tasks, builds, published)
        self.assertEqual(set(state), {'preview'})
        self.assertEqual(len(alarms), 1)

    def test_manual_stable_default_and_explicit_preview(self):
        self.upstream.append(release('4.1.0', True))
        os.environ['GITHUB_EVENT_NAME'] = 'workflow_dispatch'
        self.assertEqual(set(T.plan({}, False)), {'stable'})
        self.api.assert_not_called()
        self.assertEqual(set(T.plan({}, True)), {'stable','preview'})

    def test_upstream_probe_error_cannot_block_release(self):
        self.api.side_effect = TimeoutError()
        self.assertEqual(T.plan({}, False)['stable']['action'], 'build')

    def test_blocked_retry_and_changed_inputs(self):
        tasks = T.plan({}, False)
        builds = {'stable':dict(state='conflict',reason='client.rs:134')}
        state, alerts = T.classify({}, tasks, builds, {})
        self.assertEqual(len(alerts), 1)
        self.recover.reset_mock()
        self.assertEqual(T.plan(state, False)['stable']['action'], 'hold')
        self.recover.assert_not_called()
        for change in (dict(GITHUB_RUN_ATTEMPT='2'), dict(RETRY_BLOCKED='true'), dict(GITHUB_SHA=TIP)):
            with patch.dict(os.environ, change):
                self.assertEqual(T.plan(state, False)['stable']['action'], 'build')
        self.upstream.append(release('4.1.0'))
        new = T.plan(state, False)
        self.assertEqual(new['stable']['action'], 'build')
        builds['stable']['reason'] = 'client.rs:872'
        self.assertFalse(T.classify(state, new, builds, {})[1])
        builds['stable']['reason'] = 'menus.rs:872'
        self.assertTrue(T.classify(state, new, builds, {})[1])

    def test_repeated_failures_alert_once_and_clear_after_success(self):
        tasks = T.plan({}, False)
        for status, limit in (('test',2), ('compile',2), ('package',2), ('runner',3)):
            with self.subTest(status=status):
                state = {}
                for n in range(1,limit+2):
                    state, alerts = T.classify(state,tasks, {'stable':dict(state=status)}, {})
                    self.assertEqual(bool(alerts), n == limit)
                    self.assertEqual(state['stable']['stop'], n >= limit)
                self.assertEqual(T.classify(state,tasks, {'stable':dict(state='built')},
                                            {'stable':'published'}), ({},[]))

    def test_transient_issues_report_once_without_blocking_recovery(self):
        for action in ('resume','network'):
            tasks = {'stable':dict(action=action, key='a'*64)}
            state = {}
            for attempt in range(5):
                tasks['stable']['reason'] = f'Timeout after {attempt} seconds'
                state, alerts = T.classify(state, tasks, {}, {})
                self.assertEqual(bool(alerts), attempt == 2)
                self.assertFalse(state['stable']['stop'])

    def test_workflow_publishes_only_successful_build_outputs(self):
        self.upstream.append(release('4.1.0', True))
        tasks = T.plan({}, False)
        completed = dict(state='built',artifact_id='48',artifact_digest='a'*64)
        needs = {'stable':dict(result='failure',outputs=completed),
                 'preview':dict(result='success',outputs=completed),
                 'resolve':dict(result='success',outputs={})}
        os.environ.update(TASKS=json.dumps(tasks), BUILDS=json.dumps(needs), GITHUB_OUTPUT='mocked')
        with patch('sys.argv', ['Track.py','publish']), patch('builtins.open', mock_open()) as writer:
            runpy.run_module('Track', run_name='__main__')
        self.deliver.assert_called_once_with('4.1.0', NEXT, True, '36', '48', 'a'*64)
        self.assertIn('published={"preview":"published"}', ''.join(
            c.args[0] for c in writer.return_value.write.call_args_list))

    def test_resolve_outage_retries_then_recovers(self):
        with patch.object(T, 'plan', side_effect=TimeoutError('upstream')):
            T.resolve()
        tasks = self.outputs()['tasks']
        self.assertEqual(tasks['resolve']['action'], 'network')
        state = {}
        for n in range(4):
            state, alarms = T.classify(state, tasks, {}, {})
            self.assertFalse(state['resolve']['stop'])
            self.assertEqual(bool(alarms), n==2)
        self.assertEqual(T.classify(state, {}, {}, {}), ({},[]))

    def test_no_retry_on_integrity_superseded_or_rate_limit(self):
        self.recover.return_value = SAVED
        tasks = T.plan({}, False)
        for exc, expected in [(ValueError('bad digest'),'integrity'),
                              (ValueError('Stale release workflow'),'superseded'),
                              (HTTPError('url',429,'limit',{},None),'upload')]:
            self.deliver.reset_mock()
            self.deliver.side_effect = exc
            self.assertEqual(T.publish(tasks,{}), {'stable':expected})
            self.deliver.assert_called_once()
        self.deliver.reset_mock()
        self.deliver.side_effect = [TimeoutError(), TimeoutError(), None]
        self.assertEqual(T.publish(tasks,{}), {'stable':'published'})
        self.assertEqual(self.deliver.call_count, 3)

    def test_cache_is_validated_and_report_contains_no_raw_error(self):
        tasks = T.plan({}, False)
        builds = {'stable':dict(state='conflict', reason='client.rs:42\n::error::test')}
        with patch('builtins.print') as printer:
            T.report(tasks, {}, builds, {})
        self.assertEqual(self.outputs(), {'save':True, 'alert':True})
        self.assertIn('%0A', printer.call_args.args[0])
        payload = self.state.write_text.call_args.args[0]
        self.assertNotIn('client.rs', payload)
        self.state.is_file.return_value = True
        self.state.is_symlink.return_value = False
        self.state.stat.return_value.st_size = len(payload)
        self.state.read_bytes.return_value = payload.encode()
        previous = T.read_previous()
        self.assertEqual(previous, json.loads(payload))
        for bad in (b'not json',b'[]',b'{"stable":null}',b'{"other":{}}',
                    json.dumps({'stable':dict(previous['stable'], count=True)}).encode()):
            self.state.read_bytes.return_value = bad
            self.assertEqual(T.read_previous(), {})
