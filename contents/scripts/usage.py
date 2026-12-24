#!/usr/bin/python3
import base64, calendar, datetime, json, os, re, shlex, shutil, subprocess, sys, tempfile, time
from pathlib import Path

home = Path.home()
if sys.platform == 'darwin':
    os.environ['PATH'] = os.pathsep.join([str(home/'.local/bin'), '/opt/homebrew/bin',
        '/usr/local/bin', '/Applications/Codex.app/Contents/Resources', os.environ.get('PATH','')])

def cli(name):
    return shutil.which(name) or str(home/'.local/bin'/name)

def parse_date(value):
    # Apple's Command Line Tools can provide Python 3.9.
    return datetime.datetime.fromisoformat(value.replace('Z', '+00:00') if isinstance(value,str) else value)
cache = home / '.cache/pocket-usage'
config = home / '.config/pocket-usage'
config.mkdir(mode=0o700, parents=True, exist_ok=True)
cache.mkdir(mode=0o700, parents=True, exist_ok=True)

def read(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}

def save(path, data):
    with tempfile.NamedTemporaryFile('w', dir=path.parent, delete=False) as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(f.name, path)

def capture():
    raw = sys.stdin.buffer.read()
    try:
        limits = json.loads(raw).get('rate_limits') or {}
        rows = [row(n, limits[k]['used_percentage'], limits[k].get('resets_at'))
                for k,n in [('five_hour',300),('seven_day',10080)]
                if (limits.get(k) or {}).get('used_percentage') is not None]
        if rows:
            account=read(home/'.claude.json').get('oauthAccount') or {}
            save(cache/'claude.json', dict(rows=rows, stamp=int(time.time()), owner=account.get('accountUuid')))
    except Exception:
        pass
    old = read(config/'original.json').get('command')
    if old:
        sys.exit(subprocess.run(old, shell=True, input=raw).returncode)

def hook(remove=False):
    path = home/'.claude/settings.json'
    settings = json.loads(path.read_text())
    cmd = 'python3 "$HOME/.local/share/plasma/plasmoids/local.pocket.autousage/contents/scripts/usage.py" capture'
    if sys.platform == 'darwin':
        cmd = shlex.join([sys.executable, str(Path(__file__).resolve()), 'capture'])
    current = settings.get('statusLine', {})
    if remove:
        if current.get('command') != cmd:
            return
        original = read(config/'original.json')
        if original:
            settings['statusLine'] = original
        else:
            settings.pop('statusLine')
    elif current.get('command') != cmd:
        save(config/'original.json',current)
        settings['statusLine'] = dict(current, type='command', command=cmd)
    save(path, settings)

def row(minutes, used, reset):
    return dict(label={300:'5-hour',10080:'Weekly',1440:'Daily'}.get(minutes,str(minutes)+' min' if minutes else 'Current'),
                left=max(0,min(100,round(100-float(used),1))), reset=int(reset or 0))

def codex():
    process=subprocess.Popen([cli('codex'),'app-server'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,cwd=cache,text=True)
    def send(method, **args):
        print(json.dumps(dict(method=method,**args)),file=process.stdin,flush=True)
    try:
        send('initialize',id=1,params=dict(clientInfo=dict(name='pocket_usage',version='1.0')))
        for line in process.stdout:
            msg=json.loads(line)
            if msg.get('id')==1:
                send('initialized')
                send('account/rateLimits/read',id=2)
            elif msg.get('id')==2:
                limits=msg['result']['rateLimits']
                return dict(plan=limits.get('planType') or '',stamp=int(time.time()),
                    rows=[row(w.get('windowDurationMins'),w['usedPercent'],w.get('resetsAt'))
                          for w in [limits.get('primary'),limits.get('secondary')] if w])
        raise RuntimeError()
    finally:
        process.terminate()
        try:
            process.wait(timeout=1)
        except subprocess.TimeoutExpired:
            process.kill()

def codex_period():
    # Display-only account metadata. Never persist or send the token.
    try:
        token=read(home/'.codex/auth.json')['tokens']['id_token']
        info=json.loads(base64.urlsafe_b64decode(token.split('.')[1]+'==='))['https://api.openai.com/auth']
        end=parse_date(info['chatgpt_subscription_active_until'])
        if end.timestamp()>time.time():
            return int(end.timestamp())
    except (ValueError,IndexError,TypeError,KeyError,AttributeError):
        pass

def estimated_month(start,now):
    for offset in (0,1):
        year,month=divmod(now.year*12+now.month-1+offset,12)
        day=min(start.day,calendar.monthrange(year,month+1)[1])
        candidate=start.replace(year=year,month=month+1,day=day)
        if candidate>now:
            return int(candidate.timestamp())

def switcher_data(owner, force):
    state = home/'.claude-account-switcher/state.json'
    tool = home/'Applications/claude-account-switcher'
    if not (config/'use-account-switcher').exists() or not state.is_file():
        return {}
    last = cache/'switcher-check'
    try:
        if force or not last.exists() or time.time() - last.stat().st_mtime >= 300:
            last.touch()
            subprocess.run([str(tool), '-json'], timeout=30,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        pass
    for entry in read(state).get('accounts') or []:
        if entry.get('uuid') != owner:
            continue
        usage = entry.get('usage') or {}
        try:
            checked = re.sub(r'(\.\d{6})\d+', r'\1', usage['checkedAt'])
            stamp = int(parse_date(checked).timestamp())
        except (KeyError, TypeError, ValueError):
            continue
        rows = []
        for key, minutes in [('session', 300), ('weekly', 10080)]:
            try:
                reset = parse_date(usage[key+'Reset']).timestamp()
                if reset > time.time():
                    rows.append(row(minutes, usage[key], reset))
            except (KeyError, TypeError, ValueError):
                continue
        if rows:
            return dict(plan=entry.get('plan'), stamp=stamp, rows=rows)
    return {}

def claude_data(plan, force=False):
    data=read(home/'.claude.json')
    account=data.get('oauthAccount') or {}
    owner=account.get('accountUuid')
    recent=data.get('cachedUsageUtilization') or {}
    capture_data=read(cache/'claude.json')
    result={'plan':plan.get('name'),'rows':[]}
    if not owner:
        return result
    switched = switcher_data(owner, force)
    if plan.get('signedOut'):
        return switched or result
    if recent.get('accountUuid')==owner:
        result['stamp']=int(recent.get('fetchedAtMs',0)/1000)
        for key,minutes in [('five_hour',300),('seven_day',10080)]:
            metrics=(recent.get('utilization') or {}).get(key) or {}
            try:
                reset=parse_date(metrics['resets_at']).timestamp()
                used=metrics.get('utilization_precise')
                result['rows'].append(row(minutes,metrics['utilization'] if used is None else used,reset))
            except (TypeError,ValueError,KeyError):
                continue
    if capture_data.get('owner')==owner and capture_data.get('stamp',0)>result.get('stamp',0):
        result.update(rows=capture_data['rows'],stamp=capture_data['stamp'])
    if switched and (not result['rows'] or switched['stamp'] > result.get('stamp', 0)):
        result.update(switched)
    if plan.get('tier') in ('max_5x','max_20x'):
        result['plan']='Max '+plan['tier'][4:-1]+'×'
    try:
        start=parse_date(account['subscriptionCreatedAt'])
        if plan.get('name')=='max' and account.get('billingType')=='stripe_subscription':
            result['estimate']=estimated_month(start,datetime.datetime.now(start.tzinfo))
    except (KeyError,ValueError,TypeError):
        pass
    return result

def collect(force):
    cx = read(cache/'codex.json')
    if force or time.time()-cx.get('stamp',0)>300:
        try:
            import signal
            def timeout(*args):
                raise TimeoutError()
            signal.signal(signal.SIGALRM,timeout)
            signal.alarm(14)
            try:
                cx=codex()
            finally:
                signal.alarm(0)
            save(cache/'codex.json',cx)
        except Exception:
            cx['offline']=True
    plan=read(cache/'plan.json')
    if force or time.time()-plan.get('stamp',0)>900:
        try:
            auth=json.loads(subprocess.check_output([cli('claude'),'auth','status','--json'],timeout=7,stderr=subprocess.DEVNULL))
            plan=dict(name=auth.get('subscriptionType') or '',tier=auth.get('planTier'),signedOut=not auth.get('loggedIn'),stamp=int(time.time()))
            save(cache/'plan.json',plan)
            if not auth.get('loggedIn'):
                (cache/'claude.json').unlink(missing_ok=True)
        except Exception:
            pass
    cl=claude_data(plan,force)
    cx['periodEnd']=codex_period()
    for d in [cx,cl]:
        d['rows']=[r for r in d.get('rows',[]) if not r['reset'] or r['reset']>time.time()]
        d['plan']={'prolite':'Pro Lite'}.get(d.get('plan'),(d.get('plan') or '').title())
    print(json.dumps([cx,cl]))

if __name__=='__main__':
    action=sys.argv[1] if len(sys.argv)>1 else ''
    if action=='capture': capture()
    elif action in ('hook','unhook'): hook(action=='unhook')
    else: collect(action=='refresh')
