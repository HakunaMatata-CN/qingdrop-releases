"""Select published upstream Windows releases and resolve their immutable Git commits."""
import os, json, re
from urllib.request import Request, urlopen

OWNER = 'HakunaMatata-CN/qingdrop-releases'
UPSTREAM = 'zheznanohana/nekodrop'
NUMBER = r'(?:0|[1-9][0-9]{0,4})'
VERSION = re.compile(rf'{NUMBER}\.{NUMBER}\.{NUMBER}')
BASE = (3, 6, 5)
SHA = re.compile('[0-9a-f]{40}')

def api(path):
    headers = {'Accept':'application/vnd.github+json', 'User-Agent':'QingDrop-Windows'}
    if os.environ.get('GH_TOKEN'):
        headers['Authorization'] = 'Bearer ' + os.environ['GH_TOKEN']
    with urlopen(Request('https://api.github.com/repos/' + path, headers=headers), timeout=35) as f:
        return json.load(f)

def resolve(version):
    if not VERSION.fullmatch(version):
        raise ValueError('Unexpected tag')
    ref = api(f'{UPSTREAM}/git/ref/tags/v{version}')['object']
    for _ in range(4):
        if not SHA.fullmatch(ref['sha']):
            break
        if ref['type'] == 'commit':
            return {'version':version, 'sha':ref['sha']}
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
    if not public(row):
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
    if stable and number(stable) > latest:
        yield stable
    if preview and number(preview) > max(highest, number(stable) if stable else ()):
        yield preview

def select(scheduled=False):
    if os.environ.get('GITHUB_REPOSITORY', OWNER).lower() != OWNER.lower():
        raise ValueError('Unexpected release repository')
    return [dict(resolve(r['tag_name'][1:]), preview=r['prerelease'])
            for r in candidates(releases(UPSTREAM), [] if os.getenv('TEST_ONLY') == 'true' else releases(OWNER))]

if __name__ == '__main__':
    matrix = select(os.environ.get('GITHUB_EVENT_NAME') == 'schedule')
    print('Eligible Windows releases:', matrix)
    if 'GITHUB_OUTPUT' in os.environ:
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            print('matrix=' + json.dumps(matrix, separators=(',',':')), file=f)
