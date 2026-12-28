"""Publish tested QingDrop artifacts from a clean Ubuntu job. Never run build outputs."""
import hashlib
import http.client
import time
import json
import os
import re
import subprocess
import sys
import zipfile
from pathlib import Path
from urllib.error import HTTPError
import Resolve as R

def require(ok, message):
    if not ok:
        raise ValueError(message)

def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()

def artifacts(version, sha, overlay):
    exe = Path(f'out/QingDrop_Windows_{version}.exe')
    checksum = exe.with_suffix('.exe.sha256')
    source = Path('source.zip')
    record = Path('resolved.json')
    files = [exe, checksum, source, record]
    for path in files:
        require(path.is_file() and not path.is_symlink() and path.stat().st_size > 0
                and path.resolve() == Path.cwd() / path, 'Missing or unsafe release file')
    require(record.stat().st_size < 65536 and checksum.stat().st_size < 512, 'Unexpected metadata size')
    info = json.loads(record.read_bytes())
    product = R.product(version)
    require(version == R.distribution(product), 'Unexpected distribution revision')
    expected = dict(version=version,product=product, sha=sha, repository=R.UPSTREAM, tag='v'+version, upstream_tag='v'+product, overlay=overlay)
    require(all(info.get(k) == v for k, v in expected.items())
            and info.get('variant') == 'Build' and R.SHA.fullmatch(info.get('tree', '')),
            'Build provenance mismatch')
    with exe.open('rb') as f:
        require(f.read(2) == b'MZ', 'Missing Windows executable header')
        f.seek(60)
        f.seek(int.from_bytes(f.read(4), 'little'))
        require(f.read(4) == b'PE\0\0', 'Not a PE installer')
    hashes = {p.name: digest(p) for p in files}
    require(checksum.read_text('ascii').strip() == hashes[exe.name] + '  ' + exe.name,
            'Installer checksum mismatch')
    with zipfile.ZipFile(source) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) and all(
            not name.startswith('/') and '..' not in name.split('/') and '\\' not in name and ':' not in name
            for name in names), 'Unsafe source archive')
        require(sum(item.file_size for item in z.infolist()) < 4 * 1024**3
                and z.getinfo('resolved.json').file_size < 65536
                and z.getinfo('LICENSE').file_size > 0
                and json.loads(z.read('resolved.json')) == info, 'Source identity mismatch')
        for path, line in [('U/installer/nekodrop.iss', f'#define AppVersion "{product}"'),
                           ('U/rust/crates/nekodrop-core/src/platform_hooks.rs',
                            f'pub const APP_VERSION: &str = "{product}";')]:
            require(z.getinfo(path).file_size < 4 * 1024**2 and
                    line in z.read(path).decode('utf-8-sig').splitlines(), 'Wrong source version')
        require(z.testzip() is None, 'Corrupt source archive')
    return files, hashes

def notes(row, sha, overlay, hashes):
    author = row['tag_name']
    tag = 'v' + R.distribution(author[1:])
    exe = f'QingDrop_Windows_{tag[1:]}.exe'
    # Treat upstream Markdown as untrusted plain text. No remote images,
    # mentions, links, HTML or shell interpolation in the copied excerpts.
    changes = []
    for line in (row.get('body') or '').splitlines():
        text = line.strip().lstrip('-*# >').strip()
        text = re.split(r'[。！？]感谢', text, maxsplit=1)[0].rstrip('。') + '。'
        text = re.sub(r'（#[0-9]+(?:、#[0-9]+)*）', '', text)
        if not 8 <= len(text) <= 180 or not re.search('[一-鿿]', text):
            continue
        if re.search(r'[@<>\[\]{}|\\]|https?://|sha.?256|下载|安装包|校验|[\x00-\x1f]', text, re.I):
            continue
        changes.append('- ' + text.replace('**', '').replace('`', ''))
        if len(changes) >= 3:
            break
    summary = ('以下更新摘自 zheznanohana 的 NekoDrop 发布说明。\n\n' + '\n'.join(changes)
               if changes else '本版同步 zheznanohana 发布的 NekoDrop，具体变化请查看作者的更新说明。')
    if tag != author:
        summary = '本次为轻传维护更新，沿用原有 NekoDrop 版本。\n\n' + '\n'.join('- ' + s for s in R.UI_NOTES)
    return f"""SHA-256: {hashes[exe]}

轻传沿用轻系列收发面板和独立更新通道，支持拖放发送。

{summary}

[作者完整更新说明](https://github.com/{R.UPSTREAM}/releases/tag/{author}) · [上游源码](https://github.com/{R.UPSTREAM}/tree/{sha})
轻传是基于 NekoDrop 的非官方 Windows 界面版，遵循 GPL-2.0-only。安装包未签名，请核对上方 SHA-256。
[下载对应完整源码及构建脚本](https://github.com/{R.OWNER}/releases/download/{tag}/source.zip)

<!-- QingDrop upstream={sha} overlay={overlay} -->"""

def write(method, suffix, data):
    # Fixed hosts and repository. Never use redirects or a server-provided
    # URL with the repository token. Upload by release ID, not by tag lookup.
    upload = isinstance(data, Path)
    host = 'uploads.github.com' if upload else 'api.github.com'
    content = data.read_bytes() if upload else json.dumps(data).encode()
    conn = http.client.HTTPSConnection(host, timeout=180)
    try:
        conn.request(method, f'/repos/{R.OWNER}/releases{suffix}', body=content, headers={
            'Authorization':'Bearer '+os.environ['GH_TOKEN'], 'User-Agent':'QingDrop-Windows',
            'Accept':'application/vnd.github+json',
            'Content-Type':'application/octet-stream' if upload else 'application/json'})
        response = conn.getresponse()
        data = json.loads(response.read())
        require(response.status == (201 if method == 'POST' else 200),
                f'GitHub {method} {suffix} returned {response.status}: ' + str(data.get('message',''))[:160])
        return data
    finally:
        conn.close()

def identity(obj):
    rid = obj.get('id')
    require(type(rid) is int and rid > 0, 'Missing numeric release ID')
    return rid

def clean(text):
    return (text or '').strip().replace('\r\n','\n')

def verify_draft(obj, meta):
    require(obj.get('draft') is True and obj.get('tag_name') == meta['tag_name']
            and obj.get('prerelease') is meta['prerelease'] and obj.get('name') == meta['name'],
            'Unexpected draft tag, channel or title')
    require(obj.get('target_commitish') == meta['target_commitish'], 'Unexpected draft commit')
    require(clean(obj.get('body')) == clean(meta['body']), 'Unexpected draft notes')

def complete_draft(rid, meta, hashes):
    # GitHub's list endpoint can still show an earlier snapshot after a write.
    for delay in (0, 1, 2, 4, 8, 12):
        if delay:
            time.sleep(delay)
        try:
            obj = R.api(f'{R.OWNER}/releases/{rid}')
        except HTTPError as exc:
            if exc.code == 404: continue
            raise
        require(identity(obj) == rid and obj.get('draft') is True, 'Draft changed during upload')
        if len(obj['assets']) != len(hashes) or not all(a.get('digest') for a in obj['assets']):
            continue
        verify_draft(obj, meta)
        require(remote_assets(obj) == hashes, 'Attachment verification failed')
        return
    raise ValueError('Missing or incomplete draft attachments')

def finish(rid, meta, hashes):
    payload = dict(meta, draft=False, make_latest='false' if meta['prerelease'] else 'true')
    published = write('PATCH', f'/{rid}', payload)
    require(identity(published) == rid and published['draft'] is False and
            published['tag_name'] == meta['tag_name'] and
            published['prerelease'] is meta['prerelease'] and remote_assets(published) == hashes,
            'Unexpected final release response')
    check_tag(meta['tag_name'], meta['target_commitish'], required=True)
    print('Published', meta['tag_name'], rid, 'preview:', meta['prerelease'])

def find(rows, tag):
    matches = [row for row in rows if row['tag_name'] == tag]
    require(len(matches) <= 1, 'Ambiguous local release')
    return matches[0] if matches else None

def remote_assets(row):
    assets = row['assets']
    result = {}
    for a in assets:
        require(a['state'] == 'uploaded' and a['size'] > 0 and a['name'] not in result
                and re.fullmatch(r'sha256:[0-9a-f]{64}', a.get('digest') or ''),
                'Incomplete or ambiguous release assets')
        result[a['name']] = a['digest'][7:]
    return result

def check_tag(tag, overlay, required=False):
    try:
        ref = R.api(f'{R.OWNER}/git/ref/tags/{tag}')['object']
    except HTTPError as exc:
        if exc.code == 404 and not required:
            return
        raise
    require(ref['type'] == 'commit' and ref['sha'] == overlay, 'Existing destination tag differs')

def validate(version, sha, preview, overlay):
    head = R.api(f'{R.OWNER}/git/ref/heads/main')['object']
    require(head['type'] == 'commit' and head['sha'] == overlay, 'Stale release workflow')
    rows = R.releases(R.OWNER)
    existing = find(rows, 'v'+version)
    if existing and R.public(existing) and (preview or not existing['prerelease']):
        return None, existing
    row = next((r for r in R.candidates(R.releases(R.UPSTREAM), rows)
                if r['tag_name'] == 'v'+R.product(version) and r['prerelease'] == preview), None)
    require(row and R.resolve(R.product(version)) == dict(version=version, sha=sha), 'Upstream channel, commit or latest version changed')
    return row, existing

def publish(version, sha, channel):
    require(channel in ('true', 'false') and R.VERSION.fullmatch(version) and R.SHA.fullmatch(sha),
            'Invalid release request')
    preview = channel == 'true'
    tag = 'v'+version
    overlay = os.environ['GITHUB_SHA']
    require(os.environ['GH_TOKEN'] and os.environ['GITHUB_REPOSITORY'].lower() == R.OWNER.lower()
            and os.environ['GITHUB_REF'] == 'refs/heads/main' and R.SHA.fullmatch(overlay)
            and subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == overlay,
            'Wrong repository, branch, or checkout')
    files, hashes = artifacts(version, sha, overlay)
    row, existing = validate(version, sha, preview, overlay)
    if row is None:
        print('Already published', tag)
        return
    title = '轻传 QingDrop ' + tag + (' · 预发布版' if preview else '')
    if existing and not existing['draft']:
        # Promote the exact original bytes; never replace a public asset,
        # even if rebuilding the same source produces a different timestamp.
        old = remote_assets(existing)
        body = existing['body']
        marker = re.search(r'<!-- QingDrop upstream=([a-f0-9]{40}) overlay=([a-f0-9]{40}) -->', body)
        require(not preview and R.public(existing) and existing['prerelease'] and marker
                and marker[1] == sha and set(old) == set(hashes)
                and body.startswith('SHA-256: ' + old[files[0].name]), 'Unsafe preview promotion')
        check_tag(tag, marker[2], required=True)
        finish(identity(existing), dict(tag_name=tag, target_commitish=marker[2],
               name=title, prerelease=False, body=notes(row, sha, marker[2], old)), old)
        return
    check_tag(tag, overlay)
    meta = dict(tag_name=tag, target_commitish=overlay, draft=True, name=title,
                prerelease=preview, body=notes(row, sha, overlay, hashes))
    if not existing:
        existing = write('POST', '', meta)
    elif not existing['assets'] and (existing['target_commitish'] != overlay
                                      or clean(existing['body']) != clean(meta['body'])):
        # A prior run may have stopped between creation and its first upload.
        # Only our empty bot draft with the exact expected prior text can resume.
        target = existing['target_commitish']
        old = clean(existing['body'])
        prefix = re.match(r'SHA-256: ([a-f0-9]{64})\n', old)
        require(R.SHA.fullmatch(target) and prefix and
                existing.get('author',{}).get('login') == 'github-actions[bot]',
                'Unrelated empty draft')
        prior = dict(meta, target_commitish=target,
                     body=notes(row, sha, target, {files[0].name: prefix[1]}))
        verify_draft(existing, prior)
        rid = identity(existing)
        current = R.api(f'{R.OWNER}/releases/{rid}')
        verify_draft(current, prior)
        require(not current['assets'] and identity(current) == rid, 'Draft already in use')
        existing = write('PATCH', f'/{rid}', meta)
        require(identity(existing) == rid, 'Wrong draft updated')
    verify_draft(existing, meta)
    rid = identity(existing)
    uploaded = remote_assets(existing)
    require(all(hashes.get(k) == h for k, h in uploaded.items()), 'Conflicting draft attachment')
    for f in files:
        if f.name not in uploaded:
            entry = write('POST', f'/{rid}/assets?name={f.name}', f)
            require(entry.get('name') == f.name and entry.get('size') == f.stat().st_size
                    and entry.get('state') == 'uploaded', 'Unexpected upload response')
    complete_draft(rid, meta, hashes)
    fresh, listed = validate(version, sha, preview, overlay)
    require(fresh and (not listed or (listed['draft'] and identity(listed) == rid)),
            'Release changed while uploading')
    check_tag(tag, overlay)
    finish(rid, meta, hashes)

if __name__ == '__main__':
    publish(*sys.argv[1:])
