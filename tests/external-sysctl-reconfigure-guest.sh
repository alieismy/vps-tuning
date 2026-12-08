#!/usr/bin/env bash
# 仅用于显式授权的本机 Debian 13 amd64 隔离 VM；无生产代码测试 hook。
set -Eeuo pipefail
export LC_ALL=C
umask 077
action="${1:-}"
case "$action" in interrupt|after-reboot) ;; *) exit 2 ;; esac
require_absent() {
  local path
  for path in "$@"; do
    if [ -e "$path" ] || [ -L "$path" ]; then
      printf 'Refusing pre-existing or remaining path: %s\n' "$path" >&2
      return 1
    fi
  done
}
authorization=/root/dvt-isolated-platform-guest
[ -f "$authorization" ] || exit 1
[ ! -L "$authorization" ] || exit 1
[ "$(stat -c '%u:%g:%a' "$authorization")" = 0:0:600 ]
[ "$(cat "$authorization")" = DVT_ISOLATED_DEBIAN13_SYSCTL_032 ]
# shellcheck disable=SC1091
. /etc/os-release
[ "$ID:$VERSION_ID:$(uname -m)" = debian:13:x86_64 ]
[ -f /root/dvt-cloud-ready ]
cd /root/dvt-bundle
sha256sum -c SHA256SUMS >/dev/null
evidence=/root/dvt-evidence/reconfigure-recovery
state=/var/lib/proxy-vps-tuning/state.json
source=/etc/sysctl.d/99-bbr-network.conf
vendor=/usr/lib/sysctl.d/50-default.conf
shim=/usr/local/sbin/python3
driver="$evidence/driver.py"
shim_created=0
shim_sha256=''

remove_shim() {
  [ "$shim_created" = 1 ] || return 0
  if [ -e "$shim" ] || [ -L "$shim" ]; then
    [ -f "$shim" ] && [ ! -L "$shim" ] && [ -n "$shim_sha256" ] || return 1
    [ "$(sha256sum "$shim" | awk '{print $1}')" = "$shim_sha256" ] || return 1
    rm -- "$shim" || return 1
  fi
  /usr/bin/python3 -c 'import os; f=os.open("/usr/local/sbin",os.O_RDONLY); os.fsync(f); os.close(f)' || return 1
  shim_created=0
}
trap remove_shim EXIT

snapshot() {
  /usr/bin/python3 - "$evidence" "$1" <<'PY'
import hashlib,json,pathlib,re,stat,subprocess,sys
base=pathlib.Path(sys.argv[1]); out=base/sys.argv[2]; out.mkdir()
keys=re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)',pathlib.Path('debian13-1c1g-vps-tuning.sh').read_text(),re.S)[1].split()
assert len(keys)==len(set(keys))==17
def values(names): return {k:' '.join(subprocess.check_output(['sysctl','-n',k],text=True).split()) for k in names}
def save(name,value): (out/name).write_text(json.dumps(value,sort_keys=True))
save('runtime.json',values(keys))
save('unmanaged.json',values(['kernel.panic','net.ipv6.conf.all.accept_ra','net.ipv6.conf.default.accept_ra','net.ipv6.conf.all.autoconf']))
save('qdisc.json',json.loads(subprocess.check_output(['tc','-j','qdisc','show'],text=True)))
paths=['/etc/sysctl.d/99-bbr-network.conf','/usr/lib/sysctl.d/50-default.conf',
       '/var/lib/proxy-vps-tuning/external-sysctl.original',
       '/var/lib/proxy-vps-tuning/reconfigure-state.previous.json',
       '/var/lib/proxy-vps-tuning/reconfigure-sysctl.previous.conf']
reference=pathlib.Path('/var/lib/proxy-vps-tuning/state.json')
if reference.exists():
    data=reference.read_bytes(); (out/'state.json').write_bytes(data)
    paths += [x['path'] for x in json.loads(data)['managed_files']]
elif (base/'applied/state.json').exists():
    paths += [x['path'] for x in json.loads((base/'applied/state.json').read_bytes())['managed_files']]
files={}; identities={}
for name in paths:
    p=pathlib.Path(name)
    if not p.exists() and not p.is_symlink(): files[name]=None; identities[name]=None; continue
    st=p.lstat(); assert stat.S_ISREG(st.st_mode) and not p.is_symlink()
    files[name]={'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'uid':st.st_uid,'gid':st.st_gid,
        'mode':oct(stat.S_IMODE(st.st_mode)),'nlink':st.st_nlink,'type':'regular file'}
    identities[name]={'device':st.st_dev,'inode':st.st_ino,'mtime_ns':st.st_mtime_ns,'ctime_ns':st.st_ctime_ns}
save('files.json',files)
# 此身份快照只比较同一boot内的拒绝前后；不用于跨rename恢复或重启的vendor断言。
save('identities.json',identities)
services={}
for verb in ('is-active','is-enabled'):
    r=subprocess.run(['systemctl',verb,'proxy-vps-fq.service'],capture_output=True,text=True)
    services[verb]={'exit':r.returncode,'stdout':r.stdout.strip()}
r=subprocess.run(['systemctl','show','proxy-vps-fq.service','-p','InvocationID','-p','MainPID',
                  '-p','NRestarts'],capture_output=True,text=True)
services['invocation']={'exit':r.returncode,'stdout':r.stdout.strip()}
save('service.json',services)
PY
}

assert_baseline_unchanged() {
  cmp "$source" "$evidence/source.original"
  cmp "$vendor" "$evidence/vendor.original"
  [ "$(stat -c '%u:%g:%a:%h:%F' "$source")" = "$(cat "$evidence/source.metadata")" ]
  [ "$(stat -c '%u:%g:%a:%h:%F' "$vendor")" = "$(cat "$evidence/vendor.metadata")" ]
}

assert_responsibility() {
  /usr/bin/python3 - "$evidence" "$state" <<'PY'
import hashlib,json,pathlib,stat,sys
base=pathlib.Path(sys.argv[1]); current=json.loads(pathlib.Path(sys.argv[2]).read_bytes())
old=json.loads((base/'applied/state.json').read_bytes())
assert current['external_sysctl_takeover']==old['external_sysctl_takeover']
assert current['original_sysctls']==old['original_sysctls']
backup=pathlib.Path(current['external_sysctl_takeover']['backup_path']); st=backup.lstat()
assert stat.S_ISREG(st.st_mode) and not backup.is_symlink() and st.st_nlink==1
assert (st.st_uid,st.st_gid,stat.S_IMODE(st.st_mode))==(0,0,0o600)
assert backup.read_bytes()==(base/'source.original').read_bytes()
assert hashlib.sha256(backup.read_bytes()).hexdigest()==current['external_sysctl_takeover']['original_sha256']
assert pathlib.Path('/etc/sysctl.d/99-bbr-network.conf').read_bytes()==(base/'source.transferred').read_bytes()
assert pathlib.Path('/usr/lib/sysctl.d/50-default.conf').read_bytes()==(base/'vendor.original').read_bytes()
PY
}

if [ "$action" = after-reboot ]; then
  [ "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/rollback-boot-before")" ]
  cat /proc/sys/kernel/random/boot_id >"$evidence/rollback-boot-after"
  require_absent /var/lib/proxy-vps-tuning /swapfile-proxy
  require_absent /etc/sysctl.d/90-proxy-vps.conf "$shim"
  [ -z "$(find /etc/sysctl.d -maxdepth 1 -name '.dvt-sysctl-*.tmp' -print -quit)" ]
  assert_baseline_unchanged
  snapshot final
  /usr/bin/python3 - "$evidence" <<'PY'
import json,pathlib,sys
p=pathlib.Path(sys.argv[1]); v=json.loads((p/'final/runtime.json').read_text())
assert {k:v[k] for k in ('net.core.default_qdisc','net.ipv4.tcp_congestion_control','vm.swappiness')}=={
    'net.core.default_qdisc':'fq','net.ipv4.tcp_congestion_control':'bbr','vm.swappiness':'15'}
assert all(value is None for name,value in json.loads((p/'final/files.json').read_text()).items()
           if name not in ('/etc/sysctl.d/99-bbr-network.conf','/usr/lib/sysctl.d/50-default.conf'))
PY
  if systemctl is-active --quiet proxy-vps-fq.service; then exit 1; fi
  if systemctl is-enabled --quiet proxy-vps-fq.service; then exit 1; fi
  printf 'PASS real reconfigure SIGKILL, ownership refusal, recover, rollback and reboot\n' >"$evidence/COMPLETED"
  exit 0
fi

require_absent "$evidence"
require_absent /var/lib/proxy-vps-tuning /swapfile-proxy
require_absent "$shim"
install -d -o root -g root -m 0700 "$evidence"
[ -f /root/dvt-evidence/sysctl-takeover.COMPLETED ]
cmp "$source" /root/dvt-evidence/source.original
cp "$source" "$evidence/source.original"; cp "$vendor" "$evidence/vendor.original"
stat -c '%u:%g:%a:%h:%F' "$source" >"$evidence/source.metadata"
stat -c '%u:%g:%a:%h:%F' "$vendor" >"$evidence/vendor.metadata"
sha256sum SHA256SUMS >"$evidence/manifest.sha256"
cat /proc/sys/kernel/random/boot_id >"$evidence/boot-before"
bash install.sh --source-dir /root/dvt-bundle --no-launch >"$evidence/install.log" 2>&1
[ "$(dvt --version)" = 'controller=0.3.2-rc.1 release=v0.3.2-rc.1' ]
cmp debian13-1c1g-vps-tuning.sh /usr/local/lib/debian-vps-tuning/current/debian13-1c1g-vps-tuning.sh
sysctl -q -w kernel.panic=0 net.ipv6.conf.all.accept_ra=1 net.ipv6.conf.default.accept_ra=1 net.ipv6.conf.all.autoconf=0
snapshot before
ENABLE_SWAP=0 dvt preflight --port 500 --takeover-sysctl "$source" >"$evidence/preflight.log" 2>&1
accepted="$(/usr/bin/python3 - "$evidence/preflight.log" <<'PY'
import hashlib,json,pathlib,sys
prefix='DVT_SYSCTL_TAKEOVER_PLAN_V1='
rows=[s[len(prefix):] for s in pathlib.Path(sys.argv[1]).read_text().splitlines() if s.startswith(prefix)]
assert len(rows)==1
def unique(items):
    obj={}
    for k,v in items: assert k not in obj; obj[k]=v
    return obj
e=json.loads(rows[0],object_pairs_hook=unique); assert set(e)=={'plan','sha256'}
assert hashlib.sha256(json.dumps(e['plan'],sort_keys=True,separators=(',',':'),ensure_ascii=False).encode()).hexdigest()==e['sha256']
print(e['sha256'])
PY
)"
ENABLE_SWAP=0 dvt apply --port 500 --takeover-sysctl "$source" --accept-sysctl-plan "$accepted" >"$evidence/apply.log" 2>&1
dvt verify >"$evidence/verify.log" 2>&1
cp "$source" "$evidence/source.transferred"
snapshot applied
assert_responsibility

cat >"$driver" <<'PY_DRIVER'
import hashlib,json,os,pathlib,sys,time
args=sys.argv[1:]; assert args[:2]==['-','commit']
payload=sys.stdin.read(); ns={'__name__':'dvt_reconfigure_fault','__file__':'<installed-profile-stdin>'}
exec(compile(payload,'<installed-profile-stdin>','exec'),ns)
original_replace=ns['durable_replace']; base=pathlib.Path('/root/dvt-evidence/reconfigure-recovery')
def start(pid): return pathlib.Path('/proc/'+str(pid)+'/stat').read_text().rsplit(')',1)[1].split()[19]
def replace(temp,destination):
    original_replace(temp,destination)
    if str(destination)!='/var/lib/proxy-vps-tuning/state.json': return
    state=ns['loads'](pathlib.Path(destination).read_text())
    if state['state']!='RECONFIGURING' or state['reconfigure']['candidate_sysctl_sha256'] is not None: return
    ready={'event':'RECONFIGURING_DURABLE_BEFORE_CANDIDATE_WRITE','helper_pid':os.getpid(),
        'profile_pid':os.getppid(),'helper_start':start(os.getpid()),'profile_start':start(os.getppid()),
        'state_sha256':hashlib.sha256(pathlib.Path(destination).read_bytes()).hexdigest()}
    target=base/'ready.json'
    temporary=base/'ready.json.tmp'
    with temporary.open('x') as f: json.dump(ready,f); f.flush(); os.fsync(f.fileno())
    original_replace(temporary,target)
    deadline=time.monotonic()+900
    while time.monotonic()<deadline: time.sleep(1)
    raise RuntimeError('no signal received at isolated reconfigure boundary')
ns['durable_replace']=replace
ns['main'](args[1:])
PY_DRIVER
(
set -o noclobber
cat >"$shim" <<'SH_SHIM'
#!/usr/bin/env bash
set -Eeuo pipefail
if [ "${1:-}" = '-' ] && [ "${2:-}" = commit ]; then
  exec /usr/bin/python3 /root/dvt-evidence/reconfigure-recovery/driver.py "$@"
fi
exec /usr/bin/python3 "$@"
SH_SHIM
)
shim_created=1
chmod 0755 "$shim"
shim_sha256="$(sha256sum "$shim" | awk '{print $1}')"
printf '%s\n' "$shim_sha256" >"$evidence/shim.sha256"
dvt reconfigure --port 600 >"$evidence/interrupted-reconfigure.log" 2>&1 &
launch_pid=$!
for ((attempt=0;attempt<240;attempt++)); do
  [ ! -f "$evidence/ready.json" ] || break
  kill -0 "$launch_pid" 2>/dev/null || { wait "$launch_pid"; exit 1; }
  sleep 1
done
[ -f "$evidence/ready.json" ]
/usr/bin/python3 - "$evidence/ready.json" <<'PY'
import hashlib,json,os,pathlib,signal,sys,time
def wait_helper_exit(pid,expected_start):
    reference=pathlib.Path('/proc')/str(pid)/'stat'
    deadline=time.monotonic()+30
    while True:
        try: fields=reference.read_text().rsplit(')',1)[1].split()
        except FileNotFoundError: return
        if fields[19]!=expected_start or fields[0]=='Z': return
        if time.monotonic()>=deadline: raise RuntimeError('recorded helper did not exit before recover')
        time.sleep(0.1)
r=json.loads(pathlib.Path(sys.argv[1]).read_text())
assert r['event']=='RECONFIGURING_DURABLE_BEFORE_CANDIDATE_WRITE'
assert hashlib.sha256(pathlib.Path('/var/lib/proxy-vps-tuning/state.json').read_bytes()).hexdigest()==r['state_sha256']
for name,token in (('helper','reconfigure-recovery/driver.py'),('profile','debian13-1c1g-vps-tuning.sh')):
    p=pathlib.Path('/proc')/str(r[name+'_pid'])
    assert p.joinpath('stat').read_text().rsplit(')',1)[1].split()[19]==r[name+'_start']
    assert token.encode() in p.joinpath('cmdline').read_bytes()
# 先终止 profile，避免 helper 先退出后 profile 抢先进入自动恢复 trap。
for name in ('profile','helper'): os.kill(r[name+'_pid'],signal.SIGKILL)
# helper 不是本 shell 的子进程；按 PID/start 对账退出，防止继承的 flock 尚未释放。
wait_helper_exit(r['helper_pid'],r['helper_start'])
PY
rc=0; wait "$launch_pid" || rc=$?
[ "$rc" = 137 ]; printf '%s\n' "$rc" >"$evidence/reconfigure.exit"
remove_shim
cp "$state" "$evidence/state-after-kill.json"
competitor=/etc/sysctl.d/98-dvt-reconfigure-test.conf
require_absent "$competitor"
(set -o noclobber; printf 'vm.swappiness = 17\n' >"$competitor")
chmod 0644 "$competitor"
competitor_hash="$(sha256sum "$competitor" | awk '{print $1}')"
sysctl -q -w vm.swappiness=17
snapshot blocked-before
rc=0; dvt recover >"$evidence/blocked-recover.log" 2>&1 || rc=$?
[ "$rc" = 6 ]
snapshot blocked-after
for part in runtime unmanaged qdisc files identities service; do
  cmp "$evidence/blocked-before/$part.json" "$evidence/blocked-after/$part.json"
done
# 拒绝会记录 DEGRADED 和更新时间；其他状态字段及恢复责任必须不变。
/usr/bin/python3 - "$evidence" <<'PY'
import json,pathlib,sys
base=pathlib.Path(sys.argv[1])
before=json.loads((base/'blocked-before/state.json').read_text())
after=json.loads((base/'blocked-after/state.json').read_text())
assert before.pop('state')=='RECONFIGURING'
assert after.pop('state')=='DEGRADED'
before['timestamps'].pop('last_update')
after['timestamps'].pop('last_update')
assert before==after, 'guard refusal changed unrelated state or recovery responsibility'
PY
assert_responsibility
[ -f "$competitor" ] && [ ! -L "$competitor" ] || exit 1
[ "$(sha256sum "$competitor" | awk '{print $1}')" = "$competitor_hash" ]
cp "$competitor" "$evidence/competitor.fixture"
rm -- "$competitor"
dvt recover >"$evidence/recover.log" 2>&1
dvt verify >"$evidence/recovered-verify.log" 2>&1
snapshot recovered
assert_responsibility
for part in runtime unmanaged qdisc files service; do
  cmp "$evidence/applied/$part.json" "$evidence/recovered/$part.json"
done
jq -e '.state=="VERIFIED" and .network.port_speed_mbps==500 and (.reconfigure==null)' "$state" >/dev/null
PURGE_CREATED_SWAP=1 dvt rollback >"$evidence/rollback.log" 2>&1
snapshot rollback
cmp "$evidence/before/runtime.json" "$evidence/rollback/runtime.json"
cmp "$evidence/before/unmanaged.json" "$evidence/rollback/unmanaged.json"
cmp "$evidence/before/qdisc.json" "$evidence/rollback/qdisc.json"
assert_baseline_unchanged
require_absent /var/lib/proxy-vps-tuning /swapfile-proxy
cat /proc/sys/kernel/random/boot_id >"$evidence/rollback-boot-before"
printf 'PASS SIGKILL durable reconfigure, competing source refusal without system changes and successful recover/rollback\n'
