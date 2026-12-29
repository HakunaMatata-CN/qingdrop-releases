"""Offline release tests. No network, executable launch or git writes."""
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
import zipfile
import Resolve as R
import Publish as P

SHA, HEAD = 'a'*40, 'b'*40

def release(v, preview=False, draft=False):
    return dict(tag_name='v'+v, draft=draft, prerelease=preview, published_at='2026-12-01',
                body='- 修复部分设备传输异常\n- 请点击 https://bad.example\n- @everyone 不应出现在更新说明',
                assets=[dict(name=f'nekodrop-{v}-setup.exe', size=1, state='uploaded')])

class Adapter(unittest.TestCase):
    def test_close_preserves_action_and_rejects_unknown_binding(self):
        import Adapt as a
        self.assertEqual(a.bind_chrome(a.OLD), (a.OLD, False))
        actual = a.NEW + '\n' + a.MAC_NEW
        self.assertEqual(a.bind_chrome(actual), (a.OLD + '\n' + a.MAC_OLD, True))
        with self.assertRaises(ValueError):
            a.bind_chrome(actual + actual)
        with self.assertRaises(ValueError):
            a.bind_chrome(actual.replace('quits_on_close', 'another_action'))
        desk = '112002,cx,|s,w,cx|s.close_panel(w,cx)).aria_label(L::t("send.close"))'
        self.assertIn('Ui::explicit_close', a.attach_close(desk))

    def test_new_toggles_keep_callbacks_order_and_storage(self):
        import Adapt as a
        row = """        let val = g.example.unwrap_or(self.state.example);
        let label = L::t("set.example");
        let y = group.row(cx, label.clone(), L::t("set.exampleHint"), 40., false);
        group.child(accessibility::toggle(click(
            pages::toggle(482., y - 10., val, self.still),
            123,
            cx,
            move |s, _, _| s.prefs.general.example = Some(!val),
        ), label, val));
"""
        key = 'if let Some(v) = self.example.filter(|v| *v != s.example) { p["SavedKey"] = json!(v); }'
        block = a.START + row + row.replace('example','second').replace('123','124') + a.END
        with self.assertRaises(ValueError):
            a.take_rows(block)
        text = block + key + '\n' + key.replace('example','second').replace('SavedKey','SecondKey')
        base, rows = a.take_rows(text)
        result = a.put_rows(base, rows)
        self.assertLess(result.index('draft_row("SavedKey"'), result.index('draft_row("SecondKey"'))
        self.assertIn('s.prefs.general.second = Some(!val)', result)
        self.assertEqual(result.count('forms::RIGHT - 38.'), 2)
        self.assertIn('124,', result)
        custom = text.replace('Some(!val)', 'Some(s.custom())')
        self.assertEqual(a.take_rows(custom), (custom, ''))

class Selection(unittest.TestCase):
    def pick(self, upstream, local=()):
        return [r['tag_name'] for r in R.candidates(upstream, local)]

    def test_numeric_order_and_two_channels(self):
        upstream = [release('3.7.2', True), release('3.6.5'), release('3.6.4'),
                    release('3.7.1', True), release('3.10.0', True, True)]
        self.assertEqual(self.pick(upstream), ['v3.6.5','v3.7.2'])
        self.assertEqual(self.pick(upstream+[release('3.10.0')]), ['v3.10.0'])

    def test_no_duplicate_or_rollback(self):
        rows = [release('3.6.5'),release('3.7.2', True)]
        self.assertEqual(self.pick(rows, rows), [])
        self.assertEqual(self.pick(rows, [release('3.8.0')]), [])
        self.assertEqual(self.pick(rows, [release('3.8.0', True)]), ['v3.6.5'])
        self.assertEqual(self.pick([release('3.7.2')], rows), ['v3.7.2'])

    def test_reject_unpublished_and_unready(self):
        rows = [release('3.6.8'), release('3.7.2-beta',True), release('3.9.0',False,True), release('3.8.8')]
        rows[0]['assets'][0]['state'] = 'starter'
        rows[-1]['published_at'] = None
        self.assertEqual(self.pick(rows), [])

    def test_maintenance_stays_in_its_channel(self):
        base = [release('3.7.4'), release('3.8.4', True)]
        local = [release('3.7.4.1'), release('3.7.4.2'), release('3.7.4.3'), release('3.8.4', True)]
        self.assertEqual(self.pick(base,local), ['v3.7.4'])
        local.append(release(R.distribution('3.7.4')))
        self.assertEqual(self.pick(base,local), [])
        self.assertEqual(self.pick(base+[release('3.7.5')],local), ['v3.7.5'])
        self.assertEqual(self.pick(base+[release('3.8.4')],local), ['v3.8.4'])
        self.assertEqual(self.pick(base+[release('3.8.5',True)],local), ['v3.8.5'])
        self.assertEqual(R.distribution('3.7.5'),'3.7.5')
        self.assertFalse(R.windows(release('3.7.4.3')))
        for v in ['3.7.4.0','3.7.4.02','3.7.4.65536','3.7.4.2.1','3.7','3.7.4-test']:
            self.assertRaises(ValueError,R.product,v)

    def test_ui_revision_does_not_pin_future_upstream(self):
        old = [release('3.7.4.4'), release('3.8.4', True)]
        incoming = [release('3.7.4'), release('3.8.5',True)]
        self.assertEqual(self.pick(incoming, old), ['v3.7.4','v3.8.5'])
        delivered = [release(R.distribution('3.7.4')),release('3.8.5',True)]
        self.assertEqual(self.pick(incoming, delivered), [])
        incoming.extend([release('3.8.5'), release('3.8.6',True)])
        self.assertEqual(self.pick(incoming, delivered), ['v3.8.5','v3.8.6'])

    def test_reject_retargeted_maintenance(self):
        with patch.object(R,'api',return_value={'object':dict(type='commit',sha=HEAD)}):
            self.assertRaises(ValueError,R.resolve,'3.7.4')

    def test_resolve_annotated_tag(self):
        with patch.object(R, 'api', side_effect=[{'object':dict(type='tag',sha=HEAD)},
                                                 {'object':dict(type='commit',sha=SHA)}]):
            self.assertEqual(R.resolve('3.6.5'), dict(version='3.6.5',sha=SHA))

class Publication(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.tmp.name)
        self.local, self.upstream = [], [release('3.7.2', True)]
        self.calls, self.refs = [], {}
        self.sha, self.head = SHA, HEAD
        self.exe = Path('out/QingDrop_Windows_3.7.2.exe')
        self.exe.parent.mkdir()
        self.make_files()
        for mock in [
            patch.dict(os.environ, GITHUB_EVENT_NAME='schedule', GH_TOKEN='test', GITHUB_REPOSITORY=R.OWNER,
                       GITHUB_SHA=HEAD, GITHUB_REF='refs/heads/main'),
            patch.object(P.subprocess, 'check_output', return_value=HEAD+'\n'),
            patch.object(P, 'write', self.write), patch.object(P.time, 'sleep'), patch.object(R, 'api', self.api)]:
            mock.start()
            self.addCleanup(mock.stop)

    def make_files(self):
        self.exe.write_bytes(b'MZ'+bytes(58)+(64).to_bytes(4, 'little')+b'PE\0\0fixture')
        Path(str(self.exe)+'.sha256').write_text(P.digest(self.exe)+'  '+self.exe.name+'\r\n')
        info = dict(version=self.exe.stem.split('_')[-1],product='3.7.2',upstream_tag='v3.7.2',sha=SHA,overlay=HEAD,tree='c'*40,repository=R.UPSTREAM,
                    variant='Build',tag='v'+self.exe.stem.split('_')[-1])
        Path('resolved.json').write_text(json.dumps(info))
        with zipfile.ZipFile('source.zip','w') as z:
            z.write('resolved.json')
            z.writestr('LICENSE','GPL')
            z.writestr('U/installer/nekodrop.iss','#define AppVersion "3.7.2"')
            z.writestr('U/rust/crates/nekodrop-core/src/platform_hooks.rs',
                       'pub const APP_VERSION: &str = "3.7.2";')

    def api(self, path):
        if path == R.OWNER+'/git/ref/heads/main':
            return {'object':dict(type='commit',sha=self.head)}
        if path.startswith(R.OWNER+'/git/ref/tags/'):
            if path not in self.refs:
                raise HTTPError(path,404,'not found',{},None)
            return {'object':dict(type='commit',sha=self.refs[path])}
        if path.startswith(R.UPSTREAM+'/git/ref/tags/'):
            return {'object':dict(type='commit',sha=self.sha)}
        if path == R.OWNER+'/releases/12':
            return self.local[0]
        if path.startswith(R.OWNER+'/releases?'):
            return self.local
        if path.startswith(R.UPSTREAM+'/releases?'):
            return self.upstream
        raise AssertionError(path)

    def write(self, method, suffix, data):
        if method == 'POST' and suffix == '':
            self.calls.append('create')
            self.assertTrue(data['draft'])
            row = dict(data, id=12, assets=[], published_at=None, author={'login':'github-actions[bot]'})
            self.local.append(row)
            return row
        row = self.local[0]
        if method == 'POST':
            self.assertEqual(suffix, '/12/assets?name='+data.name)
            self.assertTrue(row['draft'])
            self.assertNotIn(data.name, [a['name'] for a in row['assets']])
            if not self.calls or self.calls[-1] != 'upload':
                self.calls.append('upload')
            item = dict(id=100+len(row['assets']), name=data.name, size=data.stat().st_size, state='uploaded',
                        digest='sha256:'+P.digest(data))
            row['assets'].append(item)
            return item
        self.assertEqual((method, suffix), ('PATCH','/12'))
        if data['draft']:
            self.assertEqual(row['assets'], [])
            self.calls.append('resume')
        else:
            self.calls.append('edit')
            self.assertEqual(len(row['assets']), 4)
            self.assertEqual(data['make_latest'], 'false' if data['prerelease'] else 'true')
            self.refs[R.OWNER+'/git/ref/tags/'+data['tag_name']] = HEAD
            row['published_at'] = '2026-12-27'
        row.update(data)
        return row

    def run_release(self, channel='true'):
        P.publish('3.7.2', SHA, channel)

    def test_manual_maintenance_tracks_latest_stable_only(self):
        self.upstream.extend([release('3.6.5'),release('3.7.1')])
        with patch.dict(os.environ, GITHUB_EVENT_NAME='workflow_dispatch'):
            self.assertEqual(R.select(),[dict(version='3.7.1',sha=SHA,preview=False)])
            self.assertEqual(len(R.select(True)),2)
            self.upstream.append(release('3.9.0'))
            self.assertEqual(R.select(),[dict(version='3.9.0',sha=SHA,preview=False)])

    def test_revision_delivery_and_unchanged_product(self):
        with patch.dict(R.MAINTENANCE,{'3.7.2':(7,SHA)}):
            self.upstream[0]['prerelease'] = False
            self.exe = Path('out/QingDrop_Windows_3.7.2.7.exe')
            self.make_files()
            self.assertEqual(R.select(),[dict(version='3.7.2.7',sha=SHA,preview=False)])
            P.publish('3.7.2.7',SHA,'false')
            body = self.local[0]['body']
            self.assertIn('/releases/download/v3.7.2.7/source.zip', body)
            self.assertIn('/nekodrop/releases/tag/v3.7.2)', body)
            self.assertIn('轻传维护更新', body)
            self.assertNotIn('修复部分设备传输异常',body)
            self.assertEqual(R.select(),[])
            self.assertRaises(ValueError,P.publish,'3.7.2',SHA,'false')
            with patch.dict(R.MAINTENANCE,{'3.7.2':(8,SHA)}):
                self.assertEqual(R.select(),[dict(version='3.7.2.8',sha=SHA,preview=False)])

    def test_preview_and_promotion(self):
        self.assertEqual(R.select(),[dict(version='3.7.2',sha=SHA,preview=True)])
        self.run_release()
        self.assertEqual(self.calls,['create','upload','edit'])
        body = self.local[0]['body']
        self.assertTrue(body.startswith('SHA-256: '+P.digest(self.exe)))
        self.assertIn('修复部分设备传输异常',body)
        self.assertNotIn('bad.example',body)
        self.assertNotIn('@everyone',body)
        self.assertEqual(R.select(True),[])
        self.run_release()
        self.assertEqual(len(self.calls),3)
        self.upstream[0]['prerelease'] = False
        self.assertEqual(R.select(True),[dict(version='3.7.2',sha=SHA,preview=False)])
        # A preview that appears during a build must be verified from the
        # original release files, even when current checksums agree.
        files = P.promotion_files('3.7.2')
        content = {k:path.read_bytes() for k,(path,_) in files.items()}
        def download(asset, destination):
            destination.write_bytes(content[asset['name']])
        with patch.object(P, '_download_preview', side_effect=download) as fetch:
            self.run_release('false')
            self.assertEqual(fetch.call_count, 4)
        self.assertFalse(self.local[0]['prerelease'])
        self.assertEqual(self.calls,['create','upload','edit','edit'])

    def test_first_stable_with_newer_preview(self):
        self.upstream[0]['prerelease'] = False
        self.upstream.append(release('3.8.0', True))
        self.run_release('false')
        self.assertEqual(self.calls,['create','upload','edit'])
        self.assertFalse(self.local[0]['prerelease'])
        self.assertEqual(R.select(True), [dict(version='3.8.0',sha=SHA,preview=True)])

    def test_late_channel_change_stays_draft(self):
        def changed(action, tag, *args):
            reply = self.write(action, tag, *args)
            if '/assets?' in tag:
                self.upstream[0]['prerelease'] = False
            return reply
        with patch.object(P, 'write', changed):
            self.assertRaises(ValueError, self.run_release)
        self.assertTrue(self.local[0]['draft'])
        self.assertEqual(self.calls,['create','upload'])

    def test_resume_partial_draft(self):
        self.run_release()
        self.local[0]['draft'] = True
        self.local[0]['assets'].pop()
        self.calls.clear()
        self.run_release()
        self.assertEqual(self.calls,['upload','edit'])

    def test_resume_rejects_conflicting_attachment(self):
        self.run_release()
        self.local[0]['draft'] = True
        self.local[0]['assets'][0]['digest'] = 'sha256:'+'0'*64
        self.calls.clear()
        self.assertRaises(ValueError,self.run_release)
        self.assertEqual(self.calls,[])

    def test_release_stops_if_tag_or_branch_moved(self):
        self.sha = HEAD
        self.assertRaises(ValueError,self.run_release)
        self.sha, self.head = SHA, SHA
        self.assertRaises(ValueError,self.run_release)
        self.head = HEAD
        self.refs[R.OWNER+'/git/ref/tags/v3.7.2'] = SHA
        self.assertRaises(ValueError,self.run_release)
        self.assertEqual(self.calls,[])

    def test_corrupt_exe_or_source(self):
        self.exe.write_bytes(self.exe.read_bytes()+b'corrupt')
        self.assertRaises(ValueError,self.run_release)
        self.make_files()
        with zipfile.ZipFile('source.zip','a') as z:
            z.writestr('../outside','bad')
        self.assertRaises(ValueError,self.run_release)
        self.assertEqual(self.calls,[])

    def test_missing_remote_file_never_public(self):
        def incomplete(method, suffix, data):
            result = self.write(method, suffix, data)
            if '/assets?name=resolved.json' in suffix:
                self.local[0]['assets'].pop()
            return result
        with patch.object(P, 'write', incomplete):
            self.assertRaises(ValueError, self.run_release)
        self.assertTrue(self.local[0]['draft'])
        self.assertEqual(self.calls,['create','upload'])

    def test_release_list_lags_behind_direct_reads(self):
        def lag(path):
            if path.startswith(R.OWNER+'/releases?'): return []
            return self.api(path)
        with patch.object(R, 'api', lag):
            self.run_release()
        self.assertEqual(self.calls,['create','upload','edit'])

    def test_resume_empty_bot_draft_and_protect_unrelated_releases(self):
        prior = 'e'*40
        self.local.append(dict(id=12, draft=True, prerelease=True, name='轻传 QingDrop v3.7.2 · 预发布版',
                tag_name='v3.7.2', target_commitish=prior, assets=[], author={'login':'other'},
                body=P.notes(self.upstream[0], SHA, prior, {self.exe.name:'d'*64})))
        self.assertRaises(ValueError, self.run_release)
        self.local[0]['author']['login'] = 'github-actions[bot]'
        old = self.local[0]['body']
        self.local[0]['body'] += 'manual edit'
        self.assertRaises(ValueError, self.run_release)
        self.local[0]['body'] = old
        self.run_release()
        self.assertEqual(self.calls, ['resume','upload','edit'])
        self.assertEqual(self.local[0]['target_commitish'], HEAD)

if __name__ == '__main__':
    unittest.main()
