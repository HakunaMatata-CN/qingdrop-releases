"""Apply only the reviewed QingDrop UI, artwork and distribution files."""
import json, subprocess, shutil, sys, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
UP = ROOT / 'U'
import os, zipfile
from Resolve import VERSION, SHA, UPSTREAM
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
    'current': '1568720919816cc937c892ef412ea119bde37ee6',
    'modern': '318bbf87fe67c62182056ea6a33b21ea57680ff3',
    'shared': '318bbf87fe67c62182056ea6a33b21ea57680ff3',
    'legacy': 'd54b1dfea0e7acbc4490719e24fb7d47f2474c59',
}
def adapters():
    choices={}
    for family in ('shared','modern','legacy','bridge','current'):
        contents=(ROOT/(family+'.patch')).read_bytes().replace(b'\r\n',b'\n')
        for part in re.split(br'(?=^diff --git )',contents,flags=re.M):
            if not part:
                continue
            header=re.match(br'diff --git a/(\S+) b/\1\nindex ([0-9a-f]{40})\.\.[0-9a-f]{40} 100644\n--- a/\1\n\+\+\+ b/\1\n',part)
            require(header,'Invalid patch header in '+family)
            name,base=(val.decode('ascii') for val in header.groups())
            choices.setdefault(name,[]).append((family,base,part))
    require(set(choices)==(TARGETS-UI)|{PROTOCOL},'Unexpected patch targets')
    return choices

def integrate():
    choices=adapters()
    if 'fn clash_watcher_mutex(' not in (UP/PROTOCOL).read_text(encoding='utf-8'):
        del choices[PROTOCOL]
    staged={line.split('\t',1)[1]:line.split()[1] for line in git('ls-files','--stage').splitlines() if '\t' in line}
    cmd=['git','-C',str(UP),'apply','--index','--whitespace=error-all']
    def clean(patch):
        return subprocess.run([*cmd,'--check','-'],input=patch,capture_output=True).returncode==0
    selected=[]
    fetch=set()
    stats={}
    for path,options in sorted(choices.items()):
        require(path in staged, 'Upstream removed '+path)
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
                    origin=git('remote','get-url','origin').removesuffix('.git')
                    require(origin=='https://github.com/'+UPSTREAM,'Unknown upstream remote')
                    ref=BASES[kind]
                    if ref not in fetch:
                        git('fetch','--no-tags','--depth=1','origin',ref)
                        fetch.add(ref)
                attempt=subprocess.run([*cmd,'--3way','-'],input=patch,capture_output=True)
                if attempt.returncode==0: break
                git('restore','--staged','--worktree','--source=HEAD','--',path)
            else:
                raise SystemExit('Upstream changes conflict in '+path)
        stats[family]=stats.get(family,0)+1
    subprocess.run([*cmd,'-'],input=b''.join(selected),check=True)
    for path in sorted(UI):
        require(not (UP/path).exists(),'Upstream now provides '+path)
        shutil.copyfile(ROOT/Path(path).name,UP/path)
    git('add','--force','--',*UI)
    print('QingDrop adapters:',stats)

    # Feiye binds presentation only. An unmergeable author change must fail closed.
    design = { 'rust/crates/nekodrop-gpui/src/'+f for f in ['main.rs', 'navigation.rs', 'wireless.rs', 'placement.rs', 'skin.rs', 'shell.rs', 'quick.rs', 'forms.rs', 'general.rs', 'pages.rs', 'preferences.rs', 'about.rs', 'shop.rs'] }
    pictures = ['glyphs.png', 'send_computer.png', 'send_folder.png', 'send_phone.png', 'send_tablet.png', 'send_zone.png', 'settings_neko.png']
    subprocess.run(['git','-C',str(UP),'apply','--index','--whitespace=error-all','-'],
                   input=(ROOT/'feiye.patch').read_bytes().replace(b'\r\n',b'\n'), check=True)
    for f in pictures:
        p = 'rust/crates/nekodrop-gpui/src/'+f
        require(not (UP/p).exists(),'Image name conflict: '+f)
        shutil.copyfile(ROOT/f, UP/p)
        git('add','--force','--',p)
        design.add(p)
    # Apply the desktop spacing and inline release-notes changes on the tested UI only.
    subprocess.run(['git','-C',str(UP),'apply','--index','--whitespace=error-all','-'],
                   input=(ROOT/'layout.patch').read_bytes().replace(b'\r\n',b'\n'),check=True)
    design.update({
        'rust/crates/nekodrop-gpui/src/about.rs',
        'rust/crates/nekodrop-gpui/src/apps.rs',
        'rust/crates/nekodrop-gpui/src/cast_receive.rs',
        'rust/crates/nekodrop-gpui/src/cast_send.rs',
        'rust/crates/nekodrop-gpui/src/desk.rs',
        'rust/crates/nekodrop-gpui/src/forms.rs',
        'rust/crates/nekodrop-gpui/src/general.rs',
        'rust/crates/nekodrop-gpui/src/hardware.rs',
        'rust/crates/nekodrop-gpui/src/identity.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/mcp.rs',
        'rust/crates/nekodrop-gpui/src/module_fields.rs',
        'rust/crates/nekodrop-gpui/src/navigation.rs',
        'rust/crates/nekodrop-gpui/src/nearby.rs',
        'rust/crates/nekodrop-gpui/src/network.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/plugin_views.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/radar.rs',
        'rust/crates/nekodrop-gpui/src/shop.rs',
        'rust/crates/nekodrop-gpui/src/skin.rs',
        'rust/crates/nekodrop-gpui/src/targets.rs',
        'rust/crates/nekodrop-gpui/src/wireless.rs',
        'rust/crates/nekodrop-gpui/src/xiaomi_panel.rs',
        'rust/crates/nekodrop-win-shell/src/host.rs'
    })
    # Apply the high DPI controls and connectivity settings on the tested UI only.
    subprocess.run(['git','-C',str(UP),'apply','--index','--whitespace=error-all','-'],
                   input=(ROOT/'controls.patch').read_bytes().replace(b'\r\n',b'\n'),check=True)
    design.update({
        'rust/crates/nekodrop-gpui/src/about.rs',
        'rust/crates/nekodrop-gpui/src/cast_receive.rs',
        'rust/crates/nekodrop-gpui/src/cast_send.rs',
        'rust/crates/nekodrop-gpui/src/controls.rs',
        'rust/crates/nekodrop-gpui/src/desk.rs',
        'rust/crates/nekodrop-gpui/src/finder.rs',
        'rust/crates/nekodrop-gpui/src/general.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/navigation.rs',
        'rust/crates/nekodrop-gpui/src/network.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/plugin_views.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/quick.rs',
        'rust/crates/nekodrop-gpui/src/receive.rs',
        'rust/crates/nekodrop-gpui/src/shop.rs',
        'rust/crates/nekodrop-gpui/src/targets.rs',
        'rust/crates/nekodrop-gpui/src/wordmark.rs'
    })
    # Additional Feiye presentation changes only. Any drift aborts the build.
    subprocess.run(['git','-C',str(UP),'apply','--index','--whitespace=error-all','-'],
                   input=(ROOT/'trial4.patch').read_bytes().replace(b'\r\n',b'\n'),check=True)
    design.update({
        'rust/crates/nekodrop-gpui/src/cast_send.rs',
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
        'rust/crates/nekodrop-gpui/src/hardware.rs',
        'rust/crates/nekodrop-gpui/src/identity.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/module_fields.rs',
        'rust/crates/nekodrop-gpui/src/nearby.rs',
        'rust/crates/nekodrop-gpui/src/network.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/radar.rs',
        'rust/crates/nekodrop-win-shell/src/host.rs'
    })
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
    layers=('trial5.patch',)
    fixes_patch=b''.join((ROOT/p).read_bytes().replace(b'\r\n',b'\n') for p in layers)
    touched=re.findall(br'^diff --git a/(\S+) b/\1$',fixes_patch,flags=re.M)
    require(len(touched)==len(fixes) and {n.decode('ascii') for n in touched}==fixes, 'Unexpected recovery targets')
    subprocess.run([*cmd,'-'],input=fixes_patch,check=True)
    # Windows installer and settings review, based on the stable source.
    review={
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
    }
    review_patch=(ROOT/'review6.patch').read_bytes().replace(b'\r\n',b'\n')
    touched=re.findall(br'^diff --git a/(\S+) b/\1$',review_patch,flags=re.M)
    require(len(touched)==len(review) and {n.decode('ascii') for n in touched}==review, 'Unexpected review targets')
    subprocess.run([*cmd,'-'],input=review_patch,check=True)
    # Trial 7: early hardware validation and service diagnostics only.
    handoff = (ROOT/'review7.patch').read_bytes().replace(b'\r\n',b'\n')
    files = [b'installer/install.ps1',b'rust/crates/nekodrop-gpui/src/wireless.rs']
    require(re.findall(br'^diff --git a/(\S+) b/\1$',handoff,flags=re.M)==files,'Review service repair targets')
    subprocess.run([*cmd,'-'],input=handoff,check=True)
    # Trial 8: verify and bundle the matching firmware before ISCC.
    handoff = (ROOT/'review8.patch').read_bytes().replace(b'\r\n',b'\n')
    files = [b'scripts/build-installer.ps1']
    require(re.findall(br'^diff --git a/(\S+) b/\1$',handoff,flags=re.M)==files,'Review firmware staging target')
    subprocess.run([*cmd,'-'],input=handoff,check=True)
    # QingDrop: device labels, plugin actions, independent author notes.
    handoff = (ROOT/'review9.patch').read_bytes().replace(b'\r\n',b'\n')
    files = [b'rust/crates/nekodrop-core/src/updater.rs', b'rust/crates/nekodrop-gpui/src/about.rs', b'rust/crates/nekodrop-gpui/src/identity.rs', b'rust/crates/nekodrop-gpui/src/live.rs', b'rust/crates/nekodrop-gpui/src/live/upstream.rs', b'rust/crates/nekodrop-gpui/src/nearby.rs', b'rust/crates/nekodrop-gpui/src/preferences.rs', b'rust/crates/nekodrop-gpui/src/radar.rs', b'rust/crates/nekodrop-gpui/src/shop.rs']
    require(re.findall(br'^diff --git a/(\S+) b/\1$',handoff,flags=re.M)==files,'Review desktop update targets')
    subprocess.run([*cmd,'-'],input=handoff,check=True)
    return set(choices)|UI|design|fixes|review|{f.decode() for f in files}|{'scripts/build-installer.ps1'}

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
    require(git('rev-parse','HEAD')==sha, 'Checkout the resolved release first')
    require(not git('status','--porcelain'), 'Upstream source must be clean')
    for file,expected in [('installer/nekodrop.iss',f'#define AppVersion "{version}"'),
                          ('rust/crates/nekodrop-core/src/platform_hooks.rs',f'pub const APP_VERSION: &str = "{version}";')]:
        require(expected in (UP/file).read_text(encoding='utf-8').splitlines(),'Version mismatch: '+file)
    theme=json.loads((ROOT/'qingdrop.nekotheme').read_bytes())
    require(theme['id']=='qingdrop','Incorrect theme')
    theme['version']=version
    targets=integrate()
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
    record=dict(version=version,sha=sha,repository=UPSTREAM,variant=task,tag='v'+version,
                overlay=os.environ.get('GITHUB_SHA','local'),tree=git('write-tree'))
    Path('resolved.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    print(git('diff','--cached','--stat'))
    print(record)
    if task!='Test':
        snapshot()
        # On the Windows trial runner fail fast on either Inno code path
        # before spending time compiling the client. Full checks still run later.
        if (os.name=='nt' and os.environ.get('GITHUB_ACTIONS')=='true'
                and os.environ.get('GITHUB_REF_NAME')=='feiye-win-374'
                and (Path(os.environ.get('ProgramFiles(x86)',''))/'Inno Setup 6'/'ISCC.exe').is_file()):
            subprocess.run(['pwsh.exe','-NoProfile','-File',str(ROOT/'DesktopCheck.ps1'),'-CompileOnly'], check=True)

if __name__=='__main__':
    main(*sys.argv[1:])
