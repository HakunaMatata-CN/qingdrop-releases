"""Recover a completed Windows package and verify it again before publishing."""
from contextlib import chdir
import hashlib
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile
import time
import zipfile

import Publish as P
import Resolve as R

DIGEST = re.compile('[0-9a-f]{64}')
MAX_ARCHIVE = 1025 << 20


def _request(version, sha, preview):
    env = os.environ
    P.require(type(preview) is bool and R.VERSION.fullmatch(version) and R.SHA.fullmatch(sha)
              and R.distribution(R.product(version)) == version, 'Invalid release request')
    P.require(env['GITHUB_REPOSITORY'] == R.OWNER and env['GITHUB_REF'] == 'refs/heads/main'
              and R.SHA.fullmatch(env['GITHUB_SHA']), 'Unexpected release context')
    return f"qingdrop-{'preview' if preview else 'stable'}-{version}-{sha}-"


def _number(value):
    P.require(type(value) in (str, int) and re.fullmatch('[1-9][0-9]*', str(value)), 'Invalid Actions ID')
    return int(value)


def _candidate(item, prefix):
    origin = item.get('workflow_run') or {}
    match = re.fullmatch(re.escape(prefix) + '([1-9][0-9]*)', item.get('name', ''))
    if (match and origin.get('head_branch') == 'main' and origin.get('head_sha') == os.environ['GITHUB_SHA']
            and origin.get('repository_id') == origin.get('head_repository_id') and origin.get('repository_id')
            and item.get('expired') is False and 0 < item.get('size_in_bytes', 0) <= MAX_ARCHIVE
            and re.fullmatch('sha256:[0-9a-f]{64}', item.get('digest') or '')):
        return int(match[1])


def _jobs(path, multiple_attempts):
    # A re-run of only the failed publish job need not include the successful
    # package or verify jobs in the latest attempt. Ask for their history.
    url = path + '/jobs?per_page=100' + ('&filter=all' if multiple_attempts else '')
    page = 1
    while True:
        result = R.api(url + (f'&page={page}' if page > 1 else ''))
        yield from result['jobs']
        if page * 100 >= result.get('total_count', len(result['jobs'])):
            return
        page += 1


def _verified(item, preview, attempt, current):
    origin = item['workflow_run']
    run = _number(origin['id'])
    path = f'{R.OWNER}/actions/runs/{run}'
    info = R.api(path)
    if not (info['id'] == run and info['event'] in ('schedule', 'workflow_dispatch')
            and info['path'] == '.github/workflows/windows.yml'
            and info['head_branch'] == 'main' and info['head_sha'] == os.environ['GITHUB_SHA']
            and all((info.get(k) or {}).get('full_name') == R.OWNER
                    and info[k]['id'] == origin['repository_id'] for k in ('repository', 'head_repository'))
            and info['run_attempt'] >= attempt):
        return False
    if run != current and (info['status'] != 'completed' or
                           info['run_number'] >= int(os.environ['GITHUB_RUN_NUMBER'])):
        return False

    # A publish failure can leave the whole run red. Conversely, a failed job
    # can be marked successful by continue-on-error. Require the final success
    # markers from both Windows jobs, including the actual upload attempt.
    jobs = list(_jobs(path, info['run_attempt'] > 1))
    for job, marker in [('verify', 'Windows checks passed'), ('package', 'Package uploaded')]:
        name = ('Preview' if preview else 'Stable') + ' / ' + job
        matches = [j for j in jobs if j['name'] == name]
        # Never fall back to an older result if a newer check failed.
        latest = max((j['run_attempt'] for j in matches), default=0)
        matches = [j for j in matches if j['run_attempt'] == latest]
        if len(matches) != 1 or not 1 <= latest <= info['run_attempt']:
            return False
        row = matches[0]
        if not (row['run_id'] == run and row['head_sha'] == info['head_sha']
                and row['status'] == 'completed' and row['conclusion'] == 'success'
                and (row['run_attempt'] == attempt if job == 'package' else row['run_attempt'] <= attempt)
                and any(s['name'] == marker and s['conclusion'] == 'success' for s in row['steps'])):
            return False
    return True


def recover(version, sha, preview):
    """Called only for missing releases. No archive or untrusted code in resolution."""
    prefix = _request(version, sha, preview)
    current = _number(os.environ['GITHUB_RUN_ID'])
    for item in R.api(f'{R.OWNER}/actions/artifacts?per_page=100')['artifacts']:
        attempt = _candidate(item, prefix)
        if not attempt or item['workflow_run']['id'] == current:
            continue
        if _verified(item, preview, attempt, current):
            return dict(run=item['workflow_run']['id'], id=_number(item['id']), digest=item['digest'][7:])
    return None


def _extract(version, aid, digest, size):
    exe = f'out/QingDrop_Windows_{version}.exe'
    limits = {exe: 512 << 20, exe + '.sha256': 512, 'source.zip': 512 << 20, 'resolved.json': 65536}
    Path('out').mkdir()
    with tempfile.TemporaryFile() as raw:
        try:
            subprocess.run(['gh', 'api', f'repos/{R.OWNER}/actions/artifacts/{aid}/zip'],
                           stdout=raw, timeout=180, check=True)
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as exc:
            raise OSError('Actions package download failed') from exc
        P.require(raw.seek(0, 2) == size, 'Artifact size mismatch')
        raw.seek(0)
        P.require(hashlib.file_digest(raw, 'sha256').hexdigest() == digest, 'Artifact checksum mismatch')
        with zipfile.ZipFile(raw) as archive:
            P.require(sorted(archive.namelist()) == sorted(limits), 'Unexpected artifact members')
            for name, limit in limits.items():
                info = archive.getinfo(name)
                P.require(0 < info.file_size <= limit and stat.S_IFMT(info.external_attr >> 16)
                          in (0, stat.S_IFREG), 'Invalid release file')
                with archive.open(info) as src, open(name, 'xb') as out:
                    shutil.copyfileobj(src, out)


def deliver(version, sha, preview, run, aid, digest):
    """Trust neither a prior resolver decision nor a caller-supplied run ID."""
    prefix = _request(version, sha, preview)
    current = _number(os.environ['GITHUB_RUN_ID'])
    run, aid = _number(run), _number(aid)
    P.require(DIGEST.fullmatch(digest), 'Invalid artifact digest')
    for delay in (0, 2, 5, 15):
        if delay:
            time.sleep(delay)
        rows = R.api(f'{R.OWNER}/actions/runs/{run}/artifacts?per_page=100')['artifacts']
        item = next((i for i in rows if i['id'] == aid), None)
        if not item or not item.get('digest'):
            continue
        attempt = _candidate(item, prefix)
        P.require(attempt and item['workflow_run']['id'] == run and item['digest'] == 'sha256:' + digest,
                  'Wrong package identity or digest')
        if _verified(item, preview, attempt, current):
            break
        P.require(run == current, 'Unverified prior package')
    else:
        raise OSError('Actions package or verification results unavailable')

    # Git commands in Publish must see the trusted checkout. The package only
    # contributes fixed data files, never .git, executable code or import paths.
    with tempfile.TemporaryDirectory(dir=Path.cwd()) as tmp, chdir(tmp):
        _extract(version, aid, digest, item['size_in_bytes'])
        # publish() calls artifacts() first to check the upstream SHA, overlay,
        # installer digest, source and embedded metadata before any writes.
        P.publish(version, sha, 'true' if preview else 'false')
