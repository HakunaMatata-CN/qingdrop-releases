"""Apply only the reviewed QingDrop UI, artwork and distribution files."""
import json, subprocess, shutil, sys, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
UP = ROOT / 'U'
import os, zipfile
import Adapt
from Resolve import VERSION, SHA, UPSTREAM, distribution, product, UI_NOTES
TARGETS = {
    'app/shellext/shell.cpp',
    'installer/install.ps1',
    'installer/report.ps1',
    'installer/restore.ps1',
    'installer/sparse/AppxManifest.xml',
    'installer/uninstall.ps1',
    'rust/crates/nekodrop-airdrop/src/identity.rs',
    'rust/crates/nekodrop-airdrop/src/receiver.rs',
    'rust/crates/nekodrop-core/src/airdrop_engine.rs',
    'rust/crates/nekodrop-core/src/appleid.rs',
    'rust/crates/nekodrop-core/src/l10n.rs',
    'rust/crates/nekodrop-core/src/modules.rs',
    'rust/crates/nekodrop-core/src/networking.rs',
    'rust/crates/nekodrop-core/src/persistence.rs',
    'rust/crates/nekodrop-core/src/plugin_installer.rs',
    'rust/crates/nekodrop-core/src/system.rs',
    'rust/crates/nekodrop-core/src/transport.rs',
    'rust/crates/nekodrop-core/src/updater.rs',
    'rust/crates/nekodrop-core/src/xiaomi_account.rs',
    'rust/crates/nekodrop-desktop/src/desktop.rs',
    'rust/crates/nekodrop-desktop/src/desktop/notifications.rs',
    'rust/crates/nekodrop-desktop/src/desktop/selftests.rs',
    'rust/crates/nekodrop-flclash-link/src/lib.rs',
    'rust/crates/nekodrop-flclash-link/src/link_store.rs',
    'rust/crates/nekodrop-flclash-link/src/win_lifecycle.rs',
    'rust/crates/nekodrop-flclash-shim/src/main.rs',
    'rust/crates/nekodrop-gpui/build.rs',
    'rust/crates/nekodrop-gpui/src/about.rs',
    'rust/crates/nekodrop-gpui/src/cast_receive.rs',
    'rust/crates/nekodrop-gpui/src/cast_send.rs',
    'rust/crates/nekodrop-gpui/src/client.rs',
    'rust/crates/nekodrop-gpui/src/confirm.rs',
    'rust/crates/nekodrop-gpui/src/desk.rs',
    'rust/crates/nekodrop-gpui/src/live.rs',
    'rust/crates/nekodrop-gpui/src/live/mcp.rs',
    'rust/crates/nekodrop-gpui/src/main.rs',
    'rust/crates/nekodrop-gpui/src/material.rs',
    'rust/crates/nekodrop-gpui/src/navigation.rs',
    'rust/crates/nekodrop-gpui/src/pages.rs',
    'rust/crates/nekodrop-gpui/src/placement.rs',
    'rust/crates/nekodrop-gpui/src/preferences.rs',
    'rust/crates/nekodrop-gpui/src/quick.rs',
    'rust/crates/nekodrop-gpui/src/radar.rs',
    'rust/crates/nekodrop-gpui/src/receive.rs',
    'rust/crates/nekodrop-gpui/src/shell.rs',
    'rust/crates/nekodrop-gpui/src/skin.rs',
    'rust/crates/nekodrop-gpui/src/wireless.rs',
    'rust/crates/nekodrop-huaweishare/src/identity.rs',
    'rust/crates/nekodrop-localsend/src/cli.rs',
    'rust/crates/nekodrop-media/src/preview.rs',
    'rust/crates/nekodrop-win-shell/src/host.rs',
    'rust/crates/nekodrop-win-shell/src/shell_reg.rs',
    'rust/crates/nekodrop-win-shell/src/single_instance.rs',
    'rust/crates/nekodrop-win-shell/src/toast.rs',
    'rust/crates/nekodrop-win-shell/src/tray.rs',
    'rust/crates/nekodrop-xiaomi/src/lyra/runner.rs',
}
ASSETS = {
    'launcher.png':'app/assets/nekodrop.png','logo150.png':'app/assets/logo150.png',
    'QingDrop.ico':'app/assets/nekodrop.ico','qingdrop.nekotheme':'app/client/Themes/qingdrop.nekotheme'
}
def git(*args):
    return subprocess.check_output(['git','-C',str(UP),*args],text=True,encoding='utf-8').strip()

def require(ok, message):
    if not ok:
        raise SystemExit(message)

# Keep one copy of the panel and of the modifications shared across release lines.
# The adapters are selected per file, never by guessing a user's version range.
UI = {'rust/crates/nekodrop-gpui/src/'+name+'.rs' for name in ('desk','cast_send','cast_receive')}
PROTOCOL = 'rust/crates/nekodrop-contracts/src/service_protocol.rs'
BASES = {
    'tracking': '76aaf436dff17bff7fb0eab5b88f04bd7f7ea6d6',
    'current': '1568720919816cc937c892ef412ea119bde37ee6',
    'modern': '318bbf87fe67c62182056ea6a33b21ea57680ff3',
    'shared': '318bbf87fe67c62182056ea6a33b21ea57680ff3',
    'legacy': 'd54b1dfea0e7acbc4490719e24fb7d47f2474c59',
}
def adapters():
    choices={}
    for family in ('shared','modern','legacy','bridge','current','tracking'):
        contents=(ROOT/(family+'.patch')).read_bytes().replace(b'\r\n',b'\n')
        for part in re.split(br'(?=^diff --git )',contents,flags=re.M):
            if not part:
                continue
            header=re.match(br'diff --git a/(\S+) b/\1\nindex ([0-9a-f]{40})\.\.[0-9a-f]{40} 100644\n--- a/\1\n\+\+\+ b/\1\n',part)
            require(header,'Invalid patch header in '+family)
            name,base=(val.decode('ascii') for val in header.groups())
            require(name not in UI or family=='tracking','Unexpected panel patch in '+family)
            choices.setdefault(name,[]).append((family,base,part))
    require(set(choices)==TARGETS|{PROTOCOL},'Unexpected patch targets')
    require(all(len(choices[path])==1 for path in UI),'Duplicate panel adapter')
    return choices

# Build all layers in a detached worktree. The checkout that goes to the
# compiler never contains a partly applied UI or conflict markers.
class ContextConflict(ValueError):
    pass

def integrate(revision=0):
    import tempfile
    require(not git('status', '--porcelain'), 'Need a clean upstream checkout')
    head = git('rev-parse', 'HEAD')
    def apply(delta, merge=False):
        cmd=['git', '-C', str(UP), 'apply', '--whitespace=error-all', '--index']
        if merge:
            cmd.append('--3way')
        r=subprocess.run([*cmd,'-'], input=delta, capture_output=True)
        if r.returncode:
            lines=r.stderr.decode('utf-8','replace').splitlines()
            info=next((line for line in lines if line.startswith(('U ', 'error:', 'CONFLICT'))), 'patch failed')
            raise ContextConflict('Upstream changes conflict in '+info.removeprefix('U '))
    def projection(ref):
        with tempfile.TemporaryDirectory(prefix='qd-') as tmp:
            tree=Path(tmp)/'ui'
            git('worktree','add','-q','--detach',str(tree),ref)
            try:
                targets=_compose(tree,revision)
                delta=subprocess.check_output(['git','-C',str(tree),'diff','--cached','--full-index',
                                               '--binary','--no-renames','--no-ext-diff','HEAD','--'])
                return targets,delta
            finally:
                git('worktree','remove','--force',str(tree))
    try:
        targets,delta=projection(head)
    except ContextConflict:
        # A later layer may depend on nearby lines changed by upstream, even
        # if the final edits don't overlap. Recompose the *entire* UI against
        # a reviewed base of the same API, then merge only its net changes.
        # No "ours"/"theirs" resolution. Never build or release the base.
        ref=Adapt.reference((UP/Adapt.MAIN).read_text('utf-8'))
        if head == ref:
            raise
        ensure_commit(UP,ref)
        targets,delta=projection(ref)
        print('Merging complete QingDrop UI delta onto',head,'using base',ref)
        apply(delta,merge=True)
    else:
        apply(delta)
    require(git('rev-parse','HEAD')==head and not git('ls-files','--unmerged'), 'Unresolved UI merge')
    Adapt.validate(UP)
    return targets

def ensure_commit(root, ref):
    cmd=['git','-C',str(root)]
    if subprocess.run([*cmd,'cat-file','-e',ref+'^{commit}'],capture_output=True).returncode:
        origin=subprocess.check_output([*cmd,'remote','get-url','origin'],text=True).strip().removesuffix('.git')
        require(origin=='https://github.com/'+UPSTREAM, 'Unknown upstream remote')
        subprocess.check_call([*cmd,'fetch','--no-tags','--depth=1','origin',ref], timeout=120)

def _compose(UP,revision):
    def git(*args):
        return subprocess.check_output(['git','-C',str(UP),*args],text=True,encoding='utf-8').strip()
    require(type(revision) is int and 0 <= revision <= 65535, 'Unexpected distribution revision')
    floor = f'Some({revision})'.encode('ascii') if revision else b'None'
    choices=adapters()
    panel=[choices.pop(path)[0][2] for path in sorted(UI)]
    # GPUI 0.3 moved window creation to gpui_platform and changed the focus,
    # scroll and keyboard APIs. Select by the actual upstream interface.
    gpui3='gpui_platform::application(' in (UP/'rust/crates/nekodrop-gpui/src/main.rs').read_text(encoding='utf-8')
    bind, rows = False, ''
    if gpui3:
        main, bind = Adapt.bind_chrome((UP/Adapt.MAIN).read_text('utf-8'))
        if bind:
            Adapt.modify(UP, Adapt.MAIN, main, git)
        general, rows = Adapt.take_rows((UP/Adapt.GENERAL).read_text('utf-8'))
        if rows:
            Adapt.modify(UP, Adapt.GENERAL, general, git)
    if 'fn clash_watcher_mutex(' not in (UP/PROTOCOL).read_text(encoding='utf-8'):
        del choices[PROTOCOL]
    staged={line.split('\t',1)[1]:line.split()[1] for line in git('ls-files','--stage').splitlines() if '\t' in line}
    cmd=['git','-C',str(UP),'apply','--index','--whitespace=error-all']
    def apply_ui(patch):
        # Report Git's first concrete conflict, including the path, to the CI summary.
        result = subprocess.run([*cmd,'-'],input=patch,capture_output=True)
        if result.returncode:
            lines = result.stderr.decode('utf-8','replace').splitlines()
            detail = next((line for line in lines if 'error:' in line), 'UI patch failed')
            raise ContextConflict(detail)
    def clean(patch):
        return subprocess.run([*cmd,'--check','-'],input=patch,capture_output=True).returncode==0
    selected=[]
    fetch=set()
    stats={}
    for path,options in sorted(choices.items()):
        require(path in staged, 'Upstream removed '+path)
        if any(kind=='tracking' for kind,_,_ in options):
            options=[opt for opt in options if (opt[0]=='tracking')==gpui3]
            require(options,'Missing GPUI adapter for '+path)
        choice=next((item for item in options if staged[path]==item[1]),None)
        if choice is None:
            choice=next((item for item in options if clean(item[2])),None)
        if choice:
            family,_,patch=choice
            selected.append(patch)
        else:
            # Git takes the old author blob as the base and retains upstream edits.
            # A conflict is an error. Never fall back to replacing a whole source file.
            family='merge'
            for kind,base,patch in options:
                if kind not in BASES: continue
                if subprocess.run(['git','-C',str(UP),'cat-file','-e',base],capture_output=True).returncode:
                    ref=BASES[kind]
                    if ref not in fetch:
                        ensure_commit(UP,ref)
                        fetch.add(ref)
                attempt=subprocess.run([*cmd,'--3way','-'],input=patch,capture_output=True)
                if attempt.returncode==0: break
                git('restore','--staged','--worktree','--source=HEAD','--',path)
            else:
                raise ContextConflict('Upstream changes conflict in '+path)
        stats[family]=stats.get(family,0)+1
    apply_ui(b''.join(selected))
    for path in sorted(UI):
        require(not (UP/path).exists(),'Upstream now provides '+path)
        shutil.copyfile(ROOT/Path(path).name,UP/path)
    git('add','--force','--',*UI)
    if gpui3:
        # The same three QingDrop sources ship for both API families. Apply
        # the GPUI 0.3 edits only to their staged copies in the build tree.
        apply_ui(b''.join(panel))
    print('QingDrop adapters:',stats)

    # The Feiye layer follows the upstream API. Preserve new upstream
    # controls and fail on overlapping edits rather than replacing files.
    additional = {
        'rust/crates/nekodrop-gpui/src/about.rs',
        'rust/crates/nekodrop-gpui/src/apps.rs',
        'rust/crates/nekodrop-gpui/src/cast_receive.rs',
        'rust/crates/nekodrop-gpui/src/cast_send.rs',
        'rust/crates/nekodrop-gpui/src/controls.rs',
        'rust/crates/nekodrop-gpui/src/desk.rs',
        'rust/crates/nekodrop-gpui/src/device_android.png',
        'rust/crates/nekodrop-gpui/src/device_harmony.png',
        'rust/crates/nekodrop-gpui/src/device_laptop.png',
        'rust/crates/nekodrop-gpui/src/device_monitor.png',
        'rust/crates/nekodrop-gpui/src/device_neutral.png',
        'rust/crates/nekodrop-gpui/src/device_peer.png',
        'rust/crates/nekodrop-gpui/src/device_tablet.png',
        'rust/crates/nekodrop-gpui/src/device_tv.png',
        'rust/crates/nekodrop-gpui/src/device_xiaomi.png',
        'rust/crates/nekodrop-gpui/src/finder.rs',
        'rust/crates/nekodrop-gpui/src/forms.rs',
        'rust/crates/nekodrop-gpui/src/general.rs',
        'rust/crates/nekodrop-gpui/src/glyphs.png',
        'rust/crates/nekodrop-gpui/src/hardware.rs',
        'rust/crates/nekodrop-gpui/src/identity.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/mcp.rs',
        'rust/crates/nekodrop-gpui/src/module_fields.rs',
        'rust/crates/nekodrop-gpui/src/navigation.rs',
        'rust/crates/nekodrop-gpui/src/nearby.rs',
        'rust/crates/nekodrop-gpui/src/network.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/placement.rs',
        'rust/crates/nekodrop-gpui/src/plugin_views.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/quick.rs',
        'rust/crates/nekodrop-gpui/src/radar.rs',
        'rust/crates/nekodrop-gpui/src/receive.rs',
        'rust/crates/nekodrop-gpui/src/send_computer.png',
        'rust/crates/nekodrop-gpui/src/send_folder.png',
        'rust/crates/nekodrop-gpui/src/send_phone.png',
        'rust/crates/nekodrop-gpui/src/send_tablet.png',
        'rust/crates/nekodrop-gpui/src/send_zone.png',
        'rust/crates/nekodrop-gpui/src/settings_neko.png',
        'rust/crates/nekodrop-gpui/src/shell.rs',
        'rust/crates/nekodrop-gpui/src/shop.rs',
        'rust/crates/nekodrop-gpui/src/skin.rs',
        'rust/crates/nekodrop-gpui/src/targets.rs',
        'rust/crates/nekodrop-gpui/src/wireless.rs',
        'rust/crates/nekodrop-gpui/src/wordmark.rs',
        'rust/crates/nekodrop-gpui/src/xiaomi_panel.rs',
        'rust/crates/nekodrop-win-shell/src/host.rs',
    }
    if gpui3:
        additional.add('rust/crates/nekodrop-gpui/src/accessibility.rs')
    names = ('feiye-common.patch', 'feiye-gpui3.patch' if gpui3 else 'feiye-gpui2.patch')
    overlay = b''.join((ROOT/file).read_bytes().replace(b'\r\n',b'\n') for file in names)
    seen = re.findall(br'^diff --git a/(\S+) b/\1$', overlay, flags=re.M)
    require(len(seen) == len(additional) and {p.decode('ascii') for p in seen} == additional,
            'Unexpected Feiye overlay file')
    apply_ui(overlay)
    # Installer recovery, draft feedback, drag routing and native work-area sizing.
    fixes={
        'installer/install.ps1',
        'rust/crates/nekodrop-gpui/src/about.rs',
        'rust/crates/nekodrop-gpui/src/client.rs',
        'rust/crates/nekodrop-gpui/src/desk.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/navigation.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/shell.rs',
        'rust/crates/nekodrop-gpui/src/wireless.rs',
        'rust/crates/nekodrop-win-shell/src/host.rs',
    }
    layers=('recovery-common.patch','recovery-gpui3.patch' if gpui3 else 'recovery-gpui2.patch')
    fixes_patch=b''.join((ROOT/p).read_bytes().replace(b'\r\n',b'\n') for p in layers)
    touched=re.findall(br'^diff --git a/(\S+) b/\1$',fixes_patch,flags=re.M)
    require(len(touched)==len(fixes) and {n.decode('ascii') for n in touched}==fixes, 'Unexpected recovery targets')
    apply_ui(fixes_patch)
    # Trials 6–8. Keep common repairs, setup handoff and firmware staging
    # together. Only select alternate hunks where GPUI or its upstream UI differs.
    review={
        'installer/install.ps1',
        'rust/crates/nekodrop-gpui/src/client.rs',
        'rust/crates/nekodrop-gpui/src/desk.rs',
        'rust/crates/nekodrop-gpui/src/general.rs',
        'rust/crates/nekodrop-gpui/src/hardware.rs',
        'rust/crates/nekodrop-gpui/src/identity.rs',
        'rust/crates/nekodrop-gpui/src/live.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/module_fields.rs',
        'rust/crates/nekodrop-gpui/src/navigation.rs',
        'rust/crates/nekodrop-gpui/src/network.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/shell.rs',
        'rust/crates/nekodrop-gpui/src/shop.rs',
        'rust/crates/nekodrop-gpui/src/wireless.rs',
        'scripts/build-installer.ps1',
    }
    layers=('review-common.patch','review-gpui3.patch' if gpui3 else 'review-gpui2.patch')
    review_patch=b''.join((ROOT/p).read_bytes().replace(b'\r\n',b'\n') for p in layers)
    touched=re.findall(br'^diff --git a/(\S+) b/\1$',review_patch,flags=re.M)
    require(len(touched)==len(review) and {n.decode('ascii') for n in touched}==review, 'Unexpected review targets')
    apply_ui(review_patch)
    # QingDrop: device labels, plugin actions, independent author notes.
    handoff = (ROOT/'review9.patch').read_bytes().replace(b'\r\n',b'\n')
    files = [b'rust/crates/nekodrop-core/src/updater.rs', b'rust/crates/nekodrop-gpui/src/about.rs', b'rust/crates/nekodrop-gpui/src/identity.rs', b'rust/crates/nekodrop-gpui/src/live.rs', b'rust/crates/nekodrop-gpui/src/live/upstream.rs', b'rust/crates/nekodrop-gpui/src/nearby.rs', b'rust/crates/nekodrop-gpui/src/preferences.rs', b'rust/crates/nekodrop-gpui/src/radar.rs', b'rust/crates/nekodrop-gpui/src/shop.rs']
    require(re.findall(br'^diff --git a/(\S+) b/\1$',handoff,flags=re.M)==files,'Review desktop update targets')
    require(handoff.count(b'@REVISION@') == 1, 'Review installed version marker')
    apply_ui(handoff.replace(b'@REVISION@', floor))
    # Reuse verified Windows drivers; keep desktop startup at user privilege.
    maintenance = (ROOT/'maintenance.patch').read_bytes().replace(b'\r\n', b'\n')
    paths = [b'installer/install.ps1', b'rust/crates/nekodrop-gpui/src/general.rs',
             b'rust/crates/nekodrop-gpui/src/live.rs', b'scripts/build-installer.ps1']
    require(re.findall(br'^diff --git a/(\S+) b/\1$', maintenance, flags=re.M) == paths,
            'Review Windows maintenance targets')
    apply_ui(maintenance)
    # Release-specific numbers stay out of the Windows product metadata.
    gp = 'rust/crates/nekodrop-gpui/src/'
    updater = 'rust/crates/nekodrop-core/src/updater.rs'
    host = 'rust/crates/nekodrop-win-shell/src/host.rs'
    def checked(name, targets):
        data = (ROOT/name).read_bytes().replace(b'\r\n', b'\n')
        found = re.findall(br'^diff --git a/(\S+) b/\1$', data, flags=re.M)
        require([p.decode('ascii') for p in found] == targets, 'Review targets in '+name)
        return data
    extras = [updater,gp+'about.rs']
    patch = checked('revision.patch',extras)
    zh = '轻传维护更新\n' + '\n'.join('- ' + s for s in UI_NOTES)
    en = ('QingDrop maintenance\n- Aligned the sidebar logo and improved tray text rendering and phone illustrations.\n'
          '- Retry temporary errors and keep recent NekoDrop release information offline.')
    for key, value in [(b'@REVISION@', floor), (b'@REVISION_ZH@',zh), (b'@REVISION_EN@',en)]:
        require(patch.count(key) == 1, 'Review revision marker')
        if isinstance(value, str):
            value = json.dumps(value if revision else '',ensure_ascii=False).encode('utf-8')
        patch = patch.replace(key,value)
    apply_ui(patch)
    detail = [gp+'identity.rs',host]+[gp+s+'.rs' for s in ('about','desk','live','radar')]
    apply_ui(checked('interface.patch',detail))
    apply_ui(checked('popup.patch',[gp+'shell.rs',host]))
    apply_ui(checked('flyout.patch',[host]))
    settings = [gp+s+'.rs' for s in ('general','network','pages','preferences')]
    apply_ui(checked('highlight-gpui3.patch' if gpui3 else 'highlight-gpui2.patch',settings))
    if bind:
        Adapt.modify(UP, Adapt.DESK, Adapt.attach_close((UP/Adapt.DESK).read_text('utf-8')), git)
    if rows:
        Adapt.modify(UP, Adapt.GENERAL, Adapt.put_rows((UP/Adapt.GENERAL).read_text('utf-8'), rows), git)
    handsets = [gp+'cast_send.rs']+[gp+'device_'+name+'.png' for name in ('oneplus','oppo','realme','samsung','vivo')]
    apply_ui(checked('handset.patch',handsets))
    apply_ui(checked('text-quality.patch',[gp+'desk.rs',host]))
    apply_ui(checked('notes-cache.patch',[gp+'about.rs',gp+'live.rs',gp+'live/upstream.rs']))
    return set(handsets)|set(choices)|UI|additional|fixes|review|{f.decode() for f in files+paths}|set(extras+detail+settings)

def snapshot():
    with zipfile.ZipFile('source.zip','w',zipfile.ZIP_DEFLATED) as z:
        for base,folder in [(ROOT,''),(UP,'U/')]:
            names=subprocess.check_output(['git','-C',str(base),'ls-files','-z']).decode().strip('\0').split('\0')
            for name in names:
                path=base/name
                require(not path.is_symlink() and path.is_file() and path.resolve().is_relative_to(base),'Unexpected source path')
                z.write(path,folder+name)
        z.write('resolved.json')

def main(task,version,sha):
    require(task in ('Build','Test') and VERSION.fullmatch(version) and SHA.fullmatch(sha),'Incorrect build parameters')
    delivery = version
    version = product(delivery)
    require(distribution(version) == delivery,'Wrong UI revision for this checkout')
    revision = int(delivery.split('.')[3]) if delivery != version else 0
    require(git('rev-parse','HEAD')==sha, 'Checkout the resolved release first')
    require(not git('status','--porcelain'), 'Upstream source must be clean')
    for file,expected in [('installer/nekodrop.iss',f'#define AppVersion "{version}"'),
                          ('rust/crates/nekodrop-core/src/platform_hooks.rs',f'pub const APP_VERSION: &str = "{version}";')]:
        require(expected in (UP/file).read_text(encoding='utf-8').splitlines(),'Version mismatch: '+file)
    theme=json.loads((ROOT/'qingdrop.nekotheme').read_bytes())
    require(theme['id']=='qingdrop','Incorrect theme')
    theme['version']=version
    targets=integrate(revision)
    for source,dest in ASSETS.items():
        if source.endswith('.nekotheme'):
            (UP/dest).write_bytes((json.dumps(theme,ensure_ascii=False,indent=2)+'\n').encode())
        else:
            shutil.copyfile(ROOT/source,UP/dest)
    git('add','--force','--',*ASSETS.values())
    expected=targets|set(ASSETS.values())|{'installer/nekodrop.iss'}
    installer=UP/'installer/nekodrop.iss'
    setup=installer.read_text(encoding='utf-8')
    require('AppId={{6C1F2E7A-4B8E-4E57-9C61-5E2B1D0A9F31}' in setup,'Review new upstream installer identity')
    languages=setup[setup.index('[Languages]'):setup.index('[Tasks]')]
    languages=re.sub(r'(?m)^([^=]+(?:StartNow|Failed)=.*)$', lambda m:m[0].replace('nekodrop','QingDrop'),languages)
    languages=languages.replace('zh.Mcp=AI 助手 (MCP)', 'zh.Mcp=启用 AI 助手（MCP）').replace('zh.StartNow=启动 QingDrop', 'zh.StartNow=打开轻传').replace('zh.Installing=正在安装驱动、TAP 网卡、防火墙规则和 nekodrop 服务（约需 1 分钟）…', 'zh.Installing=正在配置轻传服务和网络驱动，请稍候…')
    template=(ROOT/'Desktop.iss').read_text(encoding='utf-8')
    require(template.count('@VERSION@')==template.count('@LANGUAGES@')==1,'Review installer template')
    installer.write_bytes(template.replace('@VERSION@',version).replace('@LANGUAGES@',languages).encode())
    git('add','--','installer/nekodrop.iss')
    require(set(git('diff','--cached','--name-only').splitlines())==expected,'Review isolation delta')
    git('diff','--cached','--check')
    require(not git('ls-files','--unmerged'),'Unmerged upstream files')
    require(not git('diff','--name-only'),'Unstaged changes')
    src=(UP/'rust/crates/nekodrop-core/src/updater.rs').read_text(encoding='utf-8').split('#[cfg(test)]')[0]
    require('zheznanohana/nekodrop/releases' not in src and 'HakunaMatata-CN/qingdrop-releases/releases' in src,'Update feed mismatch')
    record=dict(version=delivery, product=version, upstream_tag='v'+version,
                sha=sha,repository=UPSTREAM,variant=task,tag='v'+delivery,
                overlay=os.environ.get('GITHUB_SHA','local'),tree=git('write-tree'))
    Path('resolved.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    print(git('diff','--cached','--stat'))
    print(record)
    if task!='Test':
        snapshot()

if __name__=='__main__':
    main(*sys.argv[1:])
