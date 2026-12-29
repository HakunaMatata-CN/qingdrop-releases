"""Select published upstream Windows releases and resolve their immutable Git commits."""
import os, json, re
import http.client
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

OWNER = 'HakunaMatata-CN/qingdrop-releases'
UPSTREAM = 'zheznanohana/nekodrop'
NUMBER = r'(?:0|[1-9][0-9]{0,4})'
PRODUCT = re.compile(rf'{NUMBER}\.{NUMBER}\.{NUMBER}')
VERSION = re.compile(rf'{PRODUCT.pattern}(?:\.[1-9][0-9]{{0,4}})?')

# Only an explicit UI refresh gets a new installer revision. This manifest
# cannot pick an older release. Always select the newest eligible Windows
# release in each channel first. A new upstream release starts at revision 0.
MAINTENANCE = {
    '3.7.4': (5, '1568720919816cc937c892ef412ea119bde37ee6'),
}
UI_NOTES = (
    '微调左上角图标与中英文名称的对齐，优化托盘菜单文字的抗锯齿和高分屏显示。',
    '新增 OPPO、一加、vivo、三星和 realme 手机插图，优先根据型号和名称识别设备。',
    '读取 NekoDrop 版本信息时遇到临时网络故障会自动重试，并保留最近一次的结果。',
)

def product(version):
    if not VERSION.fullmatch(version) or max(map(int, version.split('.'))) > 65535:
        raise ValueError('Invalid QingDrop version')
    return '.'.join(version.split('.')[:3])

def distribution(version):
    if product(version) != version:
        raise ValueError('Expected a three-part product version')
    if version not in MAINTENANCE:
        return version
    revision, _ = MAINTENANCE[version]
    if type(revision) is not int or not 1 <= revision <= 65535:
        raise ValueError('Invalid UI revision')
    return f'{version}.{revision}'

def delivery_number(row):
    return tuple(map(int, distribution(row['tag_name'][1:]).split('.')))


BASE = (3, 6, 5)
SHA = re.compile('[0-9a-f]{40}')

def api(path):
    headers = {'Accept':'application/vnd.github+json', 'User-Agent':'QingDrop-Windows'}
    if os.environ.get('GH_TOKEN'):
        headers['Authorization'] = 'Bearer ' + os.environ['GH_TOKEN']
    req = Request('https://api.github.com/repos/' + path, headers=headers)
    for delay in (2, 7, None):
        try:
            with urlopen(req, timeout=25) as f:
                return json.load(f)
        except HTTPError as exc:
            if exc.code not in (408, 429, 500, 502, 503, 504) or delay is None:
                raise
            hint = (exc.headers or {}).get('Retry-After')
            if hint:
                if not hint.isdecimal() or int(hint)>30:
                    raise
                delay = max(delay, int(hint))
        except (OSError, http.client.HTTPException, json.JSONDecodeError):
            if delay is None:
                raise
        time.sleep(delay)

def same_inputs(current, previous):
    from BuildInputs import product_files
    if not SHA.fullmatch(current) or not SHA.fullmatch(previous):
        raise ValueError('Invalid comparison commit')
    def files(ref):
        return product_files(api(f'{OWNER}/git/trees/{ref}?recursive=1'))
    return current == previous or files(current) == files(previous)

def resolve(version):
    delivery = distribution(version)
    ref = api(f'{UPSTREAM}/git/ref/tags/v{version}')['object']
    for _ in range(4):
        if not SHA.fullmatch(ref['sha']):
            break
        if ref['type'] == 'commit':
            if version in MAINTENANCE and ref['sha'] != MAINTENANCE[version][1]:
                raise ValueError('Upstream tag changed since UI review')
            return {'version':delivery, 'sha':ref['sha']}
        if ref['type'] != 'tag':
            break
        ref = api(f"{UPSTREAM}/git/tags/{ref['sha']}")['object']
    raise ValueError('Upstream tag did not resolve to a commit')

def number(row):
    tag = row.get('tag_name', '')
    if not tag.startswith('v') or not VERSION.fullmatch(tag[1:]):
        return None
    parts = tuple(map(int, tag[1:].split('.')))
    return parts if parts >= BASE and max(parts) <= 65535 else None

def releases(repo):
    rows = []
    for page in range(1, 101):
        batch = api(f'{repo}/releases?per_page=100&page={page}')
        if not isinstance(batch, list):
            raise ValueError('Invalid release list')
        rows.extend(batch)
        if len(batch) < 100:
            return rows
    raise ValueError('Unexpectedly large release list')

def public(row):
    return (row.get('draft') is False and bool(row.get('published_at'))
            and type(row.get('prerelease')) is bool and number(row) is not None)

def windows(row):
    if not public(row) or not PRODUCT.fullmatch(row['tag_name'][1:]):
        return False
    name = f"nekodrop-{row['tag_name'][1:]}-setup.exe"
    return any(a.get('name') == name and a.get('state') == 'uploaded'
               and a.get('size', 0) > 0 for a in row.get('assets', []))

def candidates(upstream, local):
    # Compare version numbers, not publication times. A backport or a promoted
    # preview can be published after a newer preview without superseding it.
    official = [r for r in upstream if windows(r)]
    published = [r for r in local if public(r)]
    stable = max((r for r in official if not r['prerelease']), key=number, default=None)
    preview = max((r for r in official if r['prerelease']), key=number, default=None)
    latest = max((number(r) for r in published if not r['prerelease']), default=())
    highest = max(map(number, published), default=())
    if stable and delivery_number(stable) > latest:
        yield stable
    if preview and delivery_number(preview) > max(highest, delivery_number(stable) if stable else ()):
        yield preview

def select(scheduled=False):
    if os.environ.get('GITHUB_REPOSITORY', OWNER).lower() != OWNER.lower():
        raise ValueError('Unexpected release repository')
    # Manual maintenance tracks the latest stable product. A separate
    # scheduled run keeps both release channels and the compatibility probe.
    stable_only = not scheduled and os.getenv('GITHUB_EVENT_NAME') == 'workflow_dispatch'
    rows = candidates(releases(UPSTREAM), [] if os.getenv('TEST_ONLY') == 'true' else releases(OWNER))
    return [dict(resolve(r['tag_name'][1:]), preview=r['prerelease'])
            for r in rows if not stable_only or not r['prerelease']]

if __name__ == '__main__':
    matrix = select(os.environ.get('GITHUB_EVENT_NAME') == 'schedule')
    print('Eligible Windows releases:', matrix)
    if 'GITHUB_OUTPUT' in os.environ:
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            print('matrix=' + json.dumps(matrix, separators=(',',':')), file=f)
