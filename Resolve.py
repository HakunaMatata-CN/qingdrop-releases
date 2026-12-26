"""Select published upstream Windows releases and resolve their immutable Git commits."""
import os, json, re
from datetime import datetime, timedelta, timezone
from urllib.request import Request, urlopen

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

def select(scheduled):
    # Markers live for 90 days. A shorter catch-up window avoids repeating old builds.
    cutoff = datetime.now(timezone.utc) - timedelta(days=60)
    latest = api(UPSTREAM + '/releases/latest')
    rows = [latest]
    if scheduled:
        for page in range(1, 11):
            batch = api(f'{UPSTREAM}/releases?per_page=100&page={page}')
            rows.extend(batch)
            if len(batch) < 100 or all(r['published_at'] and
                    datetime.fromisoformat(r['published_at'].replace('Z','+00:00')) < cutoff for r in batch):
                break
    chosen = {}
    for row in rows:
        if row['draft'] or row['prerelease'] or not row.get('published_at'):
            continue
        version = row['tag_name'].removeprefix('v')
        if row['tag_name'] != 'v'+version or not VERSION.fullmatch(version):
            if row['id'] == latest['id']:
                raise ValueError('Review new upstream version format')
            continue
        parts = tuple(map(int,version.split('.')))
        if parts < BASE or (scheduled and datetime.fromisoformat(row['published_at'].replace('Z','+00:00')) < cutoff):
            continue
        if not any(a['name']==f'nekodrop-{version}-setup.exe' and a['state']=='uploaded' and a['size']>0 for a in row['assets']):
            print('Waiting for official installer', version)
            continue
        chosen[parts] = version
    if not scheduled and not chosen:
        raise ValueError('No eligible stable NekoDrop release')
    seen = set()
    if scheduled and chosen:
        owner = os.environ['GITHUB_REPOSITORY']
        for page in range(1, 101):
            batch = api(f'{owner}/actions/artifacts?per_page=100&page={page}')['artifacts']
            seen.update(a['name'] for a in batch if not a['expired'])
            if len(batch) < 100:
                break
    result = []
    for parts, version in sorted(chosen.items()):
        if 'tracked-'+version in seen:
            continue
        result.append(resolve(version))
        if len(result) == 5:
            break
    return result

if __name__ == '__main__':
    matrix = select(os.environ.get('GITHUB_EVENT_NAME') == 'schedule')
    print('New stable releases:', matrix)
    if 'GITHUB_OUTPUT' in os.environ:
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            print('matrix=' + json.dumps(matrix, separators=(',',':')), file=f)
