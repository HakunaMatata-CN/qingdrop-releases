# SPDX-License-Identifier: GPL-2.0-only
"""QingDrop Windows distribution. Use only firmware in the checked-out engine's catalog."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def require(value, message):
    if not value:
        raise RuntimeError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest().upper()


def targets(repo):
    rust = (repo/'rust/crates/nekodrop-core/src/firmware.rs').read_text(encoding='utf-8')
    pairs = re.findall(r'const \w+: FirmwareBlob = FirmwareBlob \{\s*name: "([A-Za-z0-9][A-Za-z0-9_.-]+)",\s*sha256: "([0-9A-F]{64})",',rust)
    require(len(pairs)==len(set(x.casefold() for x,_ in pairs))==rust.count(': FirmwareBlob = FirmwareBlob {') and len(pairs)>0,
            'Unexpected firmware catalog. Review upstream data before building.')
    supported = rust.split('pub fn blobs_for_vid_pid(',1)[1].split('_ => None,',1)[0]
    ids = sorted({vid+':'+pid for vid,group in re.findall(r'\("([A-F0-9]{4})",\s*("[0-9A-F]{4}"(?:\s*\|\s*"[0-9A-F]{4}")*)\)',supported)
                  for pid in re.findall(r'"([0-9A-F]{4})"',group)})
    require('8086:7A70' in ids and '8086:2725' in ids, 'Missing Intel adapter regression cases')
    return dict(pairs), ids


def plan(engine,dest,ids):
    cmd = [str(engine),'cli','fetch-firmware','--dest',str(dest),'--dry-run','--json']
    for device in ids:
        cmd.extend(['--device',device])
    output = subprocess.check_output(cmd,timeout=90)
    entries = json.loads(output)['entries']
    return {e['name']:(e['sha256'].upper(), e['status']) for e in entries}


def bundle(repo):
    catalog, ids = targets(repo)
    tp = repo/'third_party'
    stage = repo/'build/stage'
    engine = stage/'nekodrop-engine.exe'
    dest = stage/'radio/firmware'
    folders = [tp/'ForbiddenItlwm/itlwm/firmware',tp/'firmware',*sorted(tp.glob('linux-firmware-*'))]
    dest.mkdir(parents=True,exist_ok=True)
    for name, expected in catalog.items():
        # Some chip families ship multiple filenames for the same RF variant.
        match = next((d/name for d in folders if (d/name).is_file() and sha(d/name)==expected),None)
        require(match is not None,'Missing or incorrect pinned firmware: '+name)
        shutil.copyfile(match,dest/name)
        require(sha(dest/name)==expected,'Staged firmware differs: '+name)
    require({p.name for p in dest.iterdir()}==set(catalog),'Unexpected firmware in stage')
    for src,out in [('linux-firmware-iwm9000/LICENCE.iwlwifi_firmware','iwlwifi-linux-firmware.txt'),
                    ('linux-firmware-wcn7850/Notice.txt','wcn7850-notice.txt')]:
        shutil.copyfile(tp/src,stage/'licenses'/out)
    for name in ['iwlwifi-firmware.txt','iwlwifi-linux-firmware.txt','rtlwifi-firmware.txt','wcn7850-notice.txt','mediatek-firmware.txt']:
        require((stage/'licenses'/name).stat().st_size>0,'Missing notice: '+name)

    # Run the real pinned engine without networking. Report the same names and
    # hashes for every supported VID:PID, none requiring even a mirror lookup.
    result = plan(engine,dest,ids)
    require(result == {name:(digest,'present') for name,digest in catalog.items()},'Engine or staged catalog mismatch: '+str(result))
    print('PASS offline firmware: %d matching files across %d hardware IDs' % (len(catalog),len(ids)))
    target = 'iwlwifi-so-a0-gf-a0-68.ucode'
    for adapter in ['8086:7A70','8086:2725']:
        check = plan(engine,dest,[adapter])
        require(check.get(target)==(catalog[target],'present') and all(v[1]=='present' for v in check.values()),'Intel offline test failed: '+adapter)
        print('PASS offline '+adapter+': '+str(len(check))+' present incl. '+target+' '+str((dest/target).stat().st_size)+' bytes')
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp)/target).write_bytes(b'incomplete')
        check = plan(engine,Path(tmp),['8086:7A70'])
        require(check[target][1]=='would-download' and all(v[1]=='would-download' for v in check.values()),'Broken or missing firmware accepted')
    print('PASS engine rejects partial and absent firmware in offline check')


if __name__=='__main__':
    bundle(Path(__file__).resolve().parent/'U')
