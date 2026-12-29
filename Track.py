"""Plan cheaply, build only missing products and report actionable incidents once."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import sys
import time
import traceback
from urllib.error import HTTPError

import Delivery as D
import Publish as P
import Resolve as R

CHANNELS = ('stable', 'preview')
LABEL = {'stable':'稳定版', 'preview':'预览版', 'upcoming':'未发布主分支', 'resolve':'版本检查'}
STATE = Path('.qd-status.json')
SHA256 = re.compile('[a-f0-9]{64}')

def emit(key, value):
    with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as out:
        print(key+'='+json.dumps(value, separators=(',',':'), ensure_ascii=True), file=out)

def note(text):
    print(text)
    if os.getenv('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'],'a',encoding='utf-8') as f:
            print(text+'\n', file=f)

def fingerprint(text):
    return hashlib.sha256(text.encode()).hexdigest()

def read_previous():
    # Advisory only. Never use the cache as a source of versions, assets,
    # digests, Git refs or permission to publish.
    try:
        if not STATE.is_file() or STATE.is_symlink() or STATE.stat().st_size > 8192:
            return {}
        saved = json.loads(STATE.read_bytes())
        if not isinstance(saved, dict) or not set(saved) <= LABEL.keys():
            return {}
        for row in saved.values():
            if (set(row) != {'key','count','issue','stop','alert'} or
                any(not SHA256.fullmatch(row[k]) for k in ('key','issue')) or
                type(row['count']) != int or not 0 <= row['count'] <= 3 or
                type(row['stop']) != bool or type(row['alert']) != bool):
                return {}
        return saved
    except (OSError, TypeError, ValueError, KeyError):
        return {}

def blocked(previous, channel, key):
    item = previous.get(channel, {})
    return (item.get('key') == key and item.get('stop') and
            os.getenv('RETRY_BLOCKED') != 'true' and os.getenv('GITHUB_RUN_ATTEMPT','1') == '1')

def problem(exc):
    if isinstance(exc, HTTPError):
        if exc.code in (401, 404, 422):
            return 'invalid'
        return 'network'
    if isinstance(exc,(OSError,http.client.HTTPException,json.JSONDecodeError)):
        return 'network'
    return 'invalid'

def identify(channel, version, sha):
    return fingerprint('|'.join((channel, version, sha, os.environ['GITHUB_SHA'])))

def plan(previous, include_preview):
    overlay = os.environ['GITHUB_SHA']
    P.require(os.environ['GITHUB_REPOSITORY']==R.OWNER and R.SHA.fullmatch(overlay)
              and os.environ['GITHUB_REF']=='refs/heads/main', 'Unexpected tracker context')
    upstream, local = R.releases(R.UPSTREAM), R.releases(R.OWNER)
    scheduled = os.getenv('GITHUB_EVENT_NAME') == 'schedule'
    tasks = {}
    # A release already checked by the release pipeline must not come back
    # through the speculative Windows path on the next timer tick.
    known = set()
    for r in local:
        if R.public(r):
            m = re.search(r'<!-- QingDrop upstream=([a-f0-9]{40}) overlay=[a-f0-9]{40} -->', r.get('body') or '')
            if m:
                known.add(m[1])
    for row in R.candidates(upstream, local):
        preview = row['prerelease']
        if preview and not (include_preview or scheduled):
            continue
        channel = 'preview' if preview else 'stable'
        product = row['tag_name'][1:]
        version = R.distribution(product)
        task = tasks[channel] = dict(version=version, key=identify(channel, version, 'unresolved'))
        try:
            release = R.resolve(product)
            sha = release['sha']
            P.require(release['version']==version and R.SHA.fullmatch(sha), 'Invalid release')
            known.add(sha)
            task.update(sha=sha, key=identify(channel,version,sha))
            if blocked(previous, channel, task['key']):
                task.update(action='hold')
                continue
            existing = P.find(local, 'v'+version)
            if existing and not existing['draft']:
                P.require(not preview, 'Existing public tag')
                P.promotion_source(version,sha,existing,overlay)
                task.update(action='promote')
                continue
            saved = D.recover(version,sha,preview)
            if saved:
                task.update(action='resume', artifact=saved)
            elif existing and existing.get('assets'):
                # Rebuilding produces different timestamps. Never splice a
                # new package into an existing, partially uploaded draft.
                raise ValueError('Draft has assets but the verified package is unavailable')
            else:
                P.check_tag('v'+version, overlay)
                task.update(action='build')
        except Exception as exc:
            traceback.print_exc()
            task.update(action=problem(exc), reason=str(exc)[:250])
    if scheduled or include_preview:
        try:
            tip=R.api(f'{R.UPSTREAM}/git/ref/heads/main')['object']
            P.require(tip['type']=='commit' and R.SHA.fullmatch(tip['sha']), 'Invalid upstream head')
            sha=tip['sha']
            if sha not in known:
                key = identify('upcoming','main',sha)
                tasks['upcoming'] = dict(key=key, version='main', sha=sha,
                                         action='hold' if blocked(previous,'upcoming',key) else 'probe')
        except Exception:
            # Failure of an optional early warning must not affect a release.
            traceback.print_exc()
            note('上游主分支暂不可读，下次定时检查时再试。')
    return tasks

def resolve():
    previous = read_previous()
    try:
        tasks = plan(previous, os.getenv('INCLUDE_PREVIEW')=='true')
    except Exception as exc:
        traceback.print_exc()
        tasks = {'resolve': dict(action=problem(exc), key=fingerprint('resolve'), reason=str(exc)[:250])}
    for channel, task in tasks.items():
        action = task['action']
        note(f"{LABEL[channel]} {task.get('version','')} · {action}")
        if action in ('build','probe'):
            emit(channel, dict(version=task['version'], sha=task['sha']))
    if not tasks:
        note('没有新版本或待适配的提交，跳过编译和打包。')
    if any(row['action'] in ('promote','resume') for row in tasks.values()):
        emit('ready',True)
    if any(row['action'] != 'hold' for row in tasks.values()) or 'resolve' in previous:
        emit('tasks', tasks)
        emit('prior', previous)

def publish(tasks, builds):
    result = {}
    for channel in CHANNELS:
        task = tasks.get(channel, {})
        action = task.get('action')
        build = builds.get(channel) or {}
        if action not in ('resume','promote') and not (action == 'build' and build.get('state')=='built'):
            continue
        version, sha = task['version'],task['sha']
        for pause in (0,5,20):
            time.sleep(pause)
            try:
                if action=='promote':
                    P.require(channel=='stable', 'Unexpected preview promotion')
                    P.promote(version,sha)
                else:
                    info = (task['artifact'] if action=='resume' else
                            dict(run=os.environ['GITHUB_RUN_ID'],id=build['artifact_id'],digest=build['artifact_digest']))
                    D.deliver(version,sha,channel=='preview',info['run'],info['id'],info['digest'])
                result[channel]='published'
                break
            except Exception as exc:
                traceback.print_exc()
                if str(exc) in ('Stale release workflow', 'Upstream channel, commit or latest version changed'):
                    result[channel] = 'superseded'
                    break
                if problem(exc) == 'invalid':
                    result[channel]='integrity'
                    break
                result[channel]='upload'
                if isinstance(exc, HTTPError) and exc.code in (403,429):
                    break
    return result

def classify(previous, tasks, builds, published):
    # Never silence a new incident because a different channel was healthy.
    current = previous.copy()
    current.pop('resolve', None)
    seen = {v['issue'] for v in previous.values() if v['alert']}
    alarms = []
    for channel, task in tasks.items():
        action = task['action']
        if action == 'hold':
            continue
        result = builds.get(channel) or {}
        status = result.get('state') or 'runner'
        if action not in ('probe','build'):
            status = action
        if status in ('built','promote','resume'):
            status = published.get(channel) or 'upload'
        key = task['key']
        title = LABEL[channel] + ' ' + task.get('version','')
        if status in ('published','superseded'):
            note(title + (' 已核验发布。' if status=='published' else ' 上游版本已变化，下一轮重新选择。'))
            current.pop(channel,None)
            continue
        reason = result.get('reason') or task.get('reason') or ''
        # Persist hashes only. Ignore commit IDs and line offsets when
        # matching a recurring patch conflict on later releases.
        brief = re.sub(r'[a-f0-9]{40}|:\d+', '', reason)
        issue = fingerprint(status+'|'+(brief if status=='conflict' else channel+'|'+key))
        old = previous.get(channel,{})
        n = min(3,1+(old.get('count',0) if old.get('key')==key and old.get('issue')==issue else 0))
        # No public release exists for an unpublished tip. A conflict there
        # gets a summary only. A real tag will always be evaluated separately.
        quiet = channel=='upcoming'
        limit = 1 if status in ('conflict','invalid','integrity','compatible') else (
                2 if status in ('test','compile','package') else 3)
        alert = not quiet and status!='compatible' and n>=limit
        stop = n>=limit and channel!='resolve' and status not in ('network','upload')
        current[channel]=dict(key=key,count=n,issue=issue,stop=stop,alert=alert)
        note(f'{title} · {status} · ' + ('仅作预检' if quiet else
             ('暂停此版本，保留当前可用版本' if stop else '下次检查自动重试')))
        if alert and issue not in seen:
            alarms.append((title,status,reason))
            seen.add(issue)
    return current, alarms

def report(tasks, prior, results, published):
    state, alarms = classify(prior,tasks,results,published)
    if state!=prior:
        STATE.write_text(json.dumps(state,sort_keys=True),encoding='utf-8')
        emit('save',True)
    for title,status,reason in alarms:
        message = (title+' · '+status+' '+reason).replace('%','%25').replace('\r','%0D').replace('\n','%0A')
        print('::error title=轻传更新需要人工核对::'+message)
    if alarms:
        emit('alert',True)

if __name__ == '__main__':
    if sys.argv[1]=='resolve':
        resolve()
    else:
        load = lambda name: json.loads(os.environ.get(name) or '{}')
        builds = {k:(v.get('outputs') or {}) for k,v in load('BUILDS').items()
                  if k in LABEL and v.get('result') == 'success'}
        if sys.argv[1]=='publish':
            emit('published',publish(load('TASKS'),builds))
        elif sys.argv[1]=='report':
            report(load('TASKS'),load('PRIOR'),builds,load('PUBLISHED'))
        else:
            raise ValueError('Unknown step')
