"""Conservative equality for promoting a tested preview after CI-only changes."""
import re

# Changes to these files do not enter the application or its build recipe.
NON_PRODUCT = {
    'README.md', 'BuildInputs.py', 'Publish.py', 'Delivery.py', 'Track.py',
    'TestDelivery.py', 'TestPromote.py', 'TestRelease.py', 'TestTrack.py', 'TestInputs.py',
}
# Reviewed exceptions for the published 3.8.5 preview: the only changes here
# are release scheduling, download retries, artifact metadata and test scope.
# Future, unreviewed build script changes still force a different identity.
CI_ONLY = {
    'Resolve.py': ('a06c0d80045e62a8e1405c26e8d6e4778d60d161', '4034bce605574a325f0662ec3adda69256e39eb8'),
    'Build.ps1': ('1938ce415c10b2bc4753b8398f3bd143c525702d', 'c44aeca207c292660a3718809ade140128911933'),
    '.github/workflows/windows.yml': ('3e5f8b2be0935c9ffe38e08ca1fb854e02564374', '01d6902c78c24268dc07e1cd550facaf1bedf2d1'),
    '.github/workflows/series.yml': ('c28a0eac7dc1ab43ca295f1a57248c36b522a24e', '0924489d1a262131fe9cd4bf47f9bfd8826c221a'),
}

def product_files(tree):
    if tree.get('truncated') is not False:
        raise ValueError('Incomplete comparison tree')
    files = {}
    for e in tree['tree']:
        if e['type'] == 'tree':
            continue
        path, mode, sha = e['path'], e['mode'], e['sha']
        if (not path or path in files or e['type'] != 'blob' or
                mode not in ('100644','100755') or not re.fullmatch('[a-f0-9]{40}', sha)):
            raise ValueError('Unexpected comparison entry')
        if path in NON_PRODUCT:
            continue
        reviewed = CI_ONLY.get(path)
        if reviewed and sha == reviewed[1]:
            sha = reviewed[0]
        files[path] = (mode, sha)
    if not {'Prepare.py', 'Desktop.iss', 'Build.ps1', 'Resolve.py',
            '.github/workflows/series.yml', '.github/workflows/windows.yml'} <= files.keys():
        raise ValueError('Build inputs missing')
    return files
