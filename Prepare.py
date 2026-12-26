"""Apply only the reviewed QingDrop UI, artwork and distribution files."""
import json, subprocess, shutil, sys, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
UP = ROOT / 'U'
SHA = 'd54b1dfea0e7acbc4490719e24fb7d47f2474c59'
VERSION = '3.6.5'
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

def main():
    require(git('rev-parse','HEAD')==SHA, 'Checkout the reviewed upstream commit first')
    require(not git('status','--porcelain'), 'Upstream source must be clean')
    theme=json.loads((ROOT/'qingdrop.nekotheme').read_bytes())
    require(theme['version']==VERSION and theme['id']=='qingdrop','Incorrect theme')
    patch=ROOT/"windows.patch"
    if b"\r\n" in patch.read_bytes():
        patch.write_bytes(patch.read_bytes().replace(b"\r\n", b"\n"))
    require(set(re.findall(r'^\+\+\+ b/(.*)$',patch.read_text(encoding='utf-8'),re.M))==ALLOWED,'Unexpected patch targets')
    git('apply','--check','--whitespace=error-all',str(patch))
    git('apply','--whitespace=error-all',str(patch))
    require(set(git('diff','--name-only').splitlines())==ALLOWED,'Unexpected delta')
    for source,dest in ASSETS.items():
        shutil.copyfile(ROOT/source,UP/dest)
    git('add','--force','--',*sorted(ALLOWED),*ASSETS.values())
    require(set(git('diff','--cached','--name-only').splitlines())==ALLOWED|set(ASSETS.values()),'Review file list')
    git('diff','--cached','--check')
    src=(UP/'rust/crates/nekodrop-core/src/updater.rs').read_text(encoding='utf-8').split('#[cfg(test)]')[0]
    require('zheznanohana/nekodrop/releases' not in src and 'HakunaMatata-CN/qingdrop-releases/releases' in src,'Update feed mismatch')
    print(git('diff','--cached','--stat'))
    print('Upstream',SHA, 'version',VERSION)
if __name__=='__main__':
    main()
