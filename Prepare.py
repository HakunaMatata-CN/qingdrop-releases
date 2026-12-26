"""Apply only the reviewed QingDrop UI, artwork and distribution files."""
import json, subprocess, shutil, sys, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
UP = ROOT / 'U'
import os, zipfile
from Resolve import VERSION, SHA, UPSTREAM
ISOLATION = {
    'data.patch': {
        'rust/crates/nekodrop-airdrop/src/identity.rs',
        'rust/crates/nekodrop-airdrop/src/receiver.rs',
        'rust/crates/nekodrop-core/src/airdrop_engine.rs',
        'rust/crates/nekodrop-core/src/appleid.rs',
        'rust/crates/nekodrop-core/src/modules.rs',
        'rust/crates/nekodrop-core/src/networking.rs',
        'rust/crates/nekodrop-core/src/persistence.rs',
        'rust/crates/nekodrop-core/src/plugin_installer.rs',
        'rust/crates/nekodrop-core/src/system.rs',
        'rust/crates/nekodrop-core/src/transport.rs',
        'rust/crates/nekodrop-core/src/xiaomi_account.rs',
        'rust/crates/nekodrop-desktop/src/desktop/notifications.rs',
        'rust/crates/nekodrop-desktop/src/desktop/selftests.rs',
        'rust/crates/nekodrop-flclash-link/src/lib.rs',
        'rust/crates/nekodrop-flclash-link/src/link_store.rs',
        'rust/crates/nekodrop-flclash-link/src/win_lifecycle.rs',
        'rust/crates/nekodrop-flclash-shim/src/main.rs',
        'rust/crates/nekodrop-gpui/src/live/mcp.rs',
        'rust/crates/nekodrop-huaweishare/src/identity.rs',
        'rust/crates/nekodrop-localsend/src/cli.rs',
        'rust/crates/nekodrop-media/src/preview.rs',
        'rust/crates/nekodrop-xiaomi/src/lyra/runner.rs',
    },
    'shell.patch': {
        'rust/crates/nekodrop-gpui/build.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/shell.rs',
        'rust/crates/nekodrop-win-shell/src/host.rs',
        'rust/crates/nekodrop-win-shell/src/shell_reg.rs',
        'rust/crates/nekodrop-win-shell/src/single_instance.rs',
        'rust/crates/nekodrop-win-shell/src/toast.rs',
    },
    'platform.patch': {
        'installer/install.ps1',
        'installer/uninstall.ps1',
    },
    'report.patch': {
        'installer/report.ps1',
    },
    'notice.patch': {
        'rust/crates/nekodrop-gpui/src/radar.rs',
        'rust/crates/nekodrop-gpui/src/wireless.rs',
    },
    'links.patch': {
        'rust/crates/nekodrop-desktop/src/desktop.rs',
        'rust/crates/nekodrop-desktop/src/desktop/notifications.rs',
    },
    'restore.patch': {
        'installer/restore.ps1',
    },
    'panel.patch': {
        'rust/crates/nekodrop-gpui/src/cast_receive.rs',
        'rust/crates/nekodrop-gpui/src/cast_send.rs',
        'rust/crates/nekodrop-gpui/src/client.rs',
        'rust/crates/nekodrop-gpui/src/desk.rs',
        'rust/crates/nekodrop-gpui/src/main.rs',
        'rust/crates/nekodrop-gpui/src/navigation.rs',
        'rust/crates/nekodrop-gpui/src/pages.rs',
        'rust/crates/nekodrop-gpui/src/placement.rs',
        'rust/crates/nekodrop-gpui/src/preferences.rs',
        'rust/crates/nekodrop-gpui/src/quick.rs',
        'rust/crates/nekodrop-gpui/src/radar.rs',
        'rust/crates/nekodrop-gpui/src/receive.rs',
        'rust/crates/nekodrop-gpui/src/shell.rs',
        'rust/crates/nekodrop-win-shell/src/host.rs',
        'rust/crates/nekodrop-win-shell/src/tray.rs',
    },
}
ALLOWED = {
    'app/shellext/shell.cpp','installer/nekodrop.iss','installer/sparse/AppxManifest.xml',
    'rust/crates/nekodrop-core/src/l10n.rs','rust/crates/nekodrop-core/src/updater.rs',
    'rust/crates/nekodrop-gpui/build.rs',
    *('rust/crates/nekodrop-gpui/src/'+f+'.rs' for f in ['about','confirm','main','preferences','receive','shell','skin']),
    'rust/crates/nekodrop-win-shell/src/shell_reg.rs','rust/crates/nekodrop-win-shell/src/tray.rs',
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

def apply(name, targets):
    patch=ROOT/name
    content=patch.read_bytes().replace(b'\r\n', b'\n')
    require(set(re.findall(r'^\+\+\+ b/(.*)$',content.decode(),re.M))==targets, 'Unexpected patch targets')
    for check in (['--check'], []):
        subprocess.run(['git','-C',str(UP),'apply','--index','--whitespace=error-all',*check,'-'],input=content,check=True)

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
    apply('windows.patch',ALLOWED)
    for source,dest in ASSETS.items():
        if source.endswith('.nekotheme'):
            (UP/dest).write_bytes((json.dumps(theme,ensure_ascii=False,indent=2)+'\n').encode())
        else:
            shutil.copyfile(ROOT/source,UP/dest)
    git('add','--force','--',*ASSETS.values())
    expected=ALLOWED|set(ASSETS.values())
    require(set(git('diff','--cached','--name-only').splitlines())==expected,'Review UI delta')
    for name,targets in ISOLATION.items():
        apply(name,targets)
        expected |= targets
    installer=UP/'installer/nekodrop.iss'
    setup=installer.read_text(encoding='utf-8')
    require('AppId={{6C1F2E7A-4B8E-4E57-9C61-5E2B1D0A9F31}' in setup,'Review new upstream installer identity')
    languages=setup[setup.index('[Languages]'):setup.index('[Tasks]')]
    template=(ROOT/'Desktop.iss').read_text(encoding='utf-8')
    require(template.count('@VERSION@')==template.count('@LANGUAGES@')==1,'Review installer template')
    installer.write_bytes(template.replace('@VERSION@',version).replace('@LANGUAGES@',languages).encode())
    git('add','--','installer/nekodrop.iss')
    require(set(git('diff','--cached','--name-only').splitlines())==expected,'Review isolation delta')
    git('diff','--cached','--check')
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

if __name__=='__main__':
    main(*sys.argv[1:])
