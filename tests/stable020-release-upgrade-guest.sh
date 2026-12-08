#!/usr/bin/env bash
# 仅供可丢弃 Debian13/amd64 2C1G 客体，验证固定0.2.0退出后新装；不是生产迁移器。
set -Eeuo pipefail
export LC_ALL=C
cd /root/dvt-bundle

evidence=/root/dvt-evidence
state=/var/lib/proxy-vps-tuning/state.json
target_version="$(sed -n "s/^CONTROLLER_VERSION='\([^']*\)'$/\1/p" debian-vps-tuning.sh)"
[[ "$target_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]
mkdir -p "$evidence"

capture_failure() {
  local rc="$1" location="$2" command="$3"
  trap - ERR
  set +e
  printf 'exit=%s location=%s command=%s\n' "$rc" "$location" "$command" >"$evidence/failure.txt"
  printf 'FAIL guest command at %s (exit %s): %s\n' "$location" "$rc" "$command" >&2
  systemctl show dvt-ci-mq-topology.service dvt-ci-mq-route.service \
    -p Id -p ActiveState -p SubState -p Result -p ExecMainStatus >"$evidence/fixture-units-show.txt" 2>&1
  systemctl status --no-pager --full dvt-ci-mq-topology.service dvt-ci-mq-route.service \
    >"$evidence/fixture-units-status.txt" 2>&1
  journalctl -b --no-pager -n 100 -u dvt-ci-mq-topology.service -u dvt-ci-mq-route.service \
    >"$evidence/fixture-units-journal.txt" 2>&1
  # 失败诊断只记录默认路由的接口和属性，不保存地址/网关。
  python3 - <<'PY'
import json, pathlib, subprocess
rows=[]
for family in ('4','6'):
    result=subprocess.run(['ip','-j','-'+family,'route','show','default'],capture_output=True,text=True)
    if result.returncode:
        rows.append({'family':family,'query_exit':result.returncode})
    else:
        rows.extend({'family':family,**{key:r[key] for key in ('dev','protocol','scope','type') if key in r}} for r in json.loads(result.stdout))
p=pathlib.Path('/root/dvt-evidence')
(p/'failure-default-interfaces.json').write_text(json.dumps(rows,sort_keys=True))
result=subprocess.run(['ip','-j','-d','link','show','dev','dvt-mq'],capture_output=True,text=True)
if result.returncode==0:
    (p/'failure-topology.json').write_text(json.dumps([{key:r[key] for key in ('ifname','link_type','flags','operstate','num_tx_queues','num_rx_queues') if key in r} for r in json.loads(result.stdout)],sort_keys=True))
PY
  cat "$evidence/fixture-units-show.txt" "$evidence/failure-default-interfaces.json" >&2
  exit "$rc"
}
trap 'capture_failure "$?" "${BASH_SOURCE[0]}:$LINENO" "$BASH_COMMAND"' ERR
# shellcheck disable=SC1091
. /etc/os-release
test "$ID:$VERSION_ID:$(uname -m)" = debian:13:x86_64
test "$(nproc)" = 2
test "$(cat /root/dvt-source/VERSION)" = 0.2.0
test "$(awk '/^MemTotal:/ {print int($2/1024)}' /proc/meminfo)" -ge 900
test "$(awk '/^MemTotal:/ {print int($2/1024)}' /proc/meminfo)" -le 1024

install_mq_fixture() {
  # veth 的默认 noqueue 不等于内核默认 mq 0:。本用例明确创建非零mq，
  # mq0寻址仍由既有rc18 fixture及后续云NIC验收负责。
  cat >/root/dvt-ci-mq-topology.sh <<'EOF_TOPOLOGY'
#!/usr/bin/env bash
set -Eeuo pipefail
modprobe veth
modprobe sch_fq_codel
ip link add name dvt-mq numtxqueues 2 numrxqueues 2 type veth peer name dvt-peer numtxqueues 2 numrxqueues 2
ip link set dvt-peer up
ip link set dvt-mq up
tc qdisc replace dev dvt-mq root handle 100: mq
tc qdisc replace dev dvt-mq parent 100:1 handle 101: fq_codel
tc qdisc replace dev dvt-mq parent 100:2 handle 102: fq_codel
test "$(find /sys/class/net/dvt-mq/queues -maxdepth 1 -name 'tx-*' | wc -l)" = 2
tc -j qdisc show dev dvt-mq | jq -e '
  length==3 and ([.[]|select(.root==true and .kind=="mq" and .handle=="100:")]|length)==1 and
  ([.[]|select(.kind=="fq_codel")|.parent]|sort)==["100:1","100:2"]' >/dev/null
EOF_TOPOLOGY
  cat >/root/dvt-ci-mq-route.sh <<'EOF_ROUTE'
#!/usr/bin/env bash
set -Eeuo pipefail
# 只改可丢弃客体默认路由；原virtio的connected SSH路由保持。
while ip -4 route show default | grep -q .; do ip -4 route del default; done
ip -4 route add default dev dvt-mq
test "$(ip -4 route show default | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}')" = dvt-mq
test -z "$(ip -6 route show default)"
EOF_ROUTE
  chmod 0700 /root/dvt-ci-mq-topology.sh /root/dvt-ci-mq-route.sh
  cat >/etc/systemd/system/dvt-ci-mq-topology.service <<'EOF_TOPOLOGY_UNIT'
[Unit]
Description=Disposable CI native veth two-queue explicit mq baseline
DefaultDependencies=no
After=systemd-modules-load.service
Before=systemd-sysctl.service proxy-vps-fq.service dvt-ci-mq-route.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/root/dvt-ci-mq-topology.sh
[Install]
WantedBy=sysinit.target
EOF_TOPOLOGY_UNIT
  cat >/etc/systemd/system/dvt-ci-mq-route.service <<'EOF_ROUTE_UNIT'
[Unit]
Description=Disposable CI single default interface for mq lifecycle
After=network-online.target dvt-ci-mq-topology.service
Wants=network-online.target
Requires=dvt-ci-mq-topology.service
Before=proxy-vps-fq.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/root/dvt-ci-mq-route.sh
[Install]
WantedBy=multi-user.target
EOF_ROUTE_UNIT
  cp /etc/systemd/system/dvt-ci-mq-topology.service /etc/systemd/system/dvt-ci-mq-route.service \
    /root/dvt-ci-mq-topology.sh /root/dvt-ci-mq-route.sh "$evidence/"
  systemctl daemon-reload
  systemctl enable --now dvt-ci-mq-topology.service dvt-ci-mq-route.service
  printf '%s\n' 'Native Linux veth, two tx queues, explicit mq 100:, original fq_codel leaves 101:/102:; not mq0 or cloud NIC driver evidence' >"$evidence/topology-scope.txt"
}

assert_fixture() {
  systemctl start dvt-ci-mq-route.service
  test "$(systemctl show dvt-ci-mq-topology.service -p Result --value)" = success
  test "$(systemctl show dvt-ci-mq-route.service -p Result --value)" = success
  test "$(ip -4 route show default | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}')" = dvt-mq
  test -z "$(ip -6 route show default)"
}

snapshot() {
  python3 - "$1" <<'PY'
import json, pathlib, re, subprocess, sys
source = pathlib.Path('debian13-adaptive-vps-tuning.sh').read_text()
keys = re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)', source, re.S)[1].split()
p = pathlib.Path('/root/dvt-evidence')
values = {key: ' '.join(subprocess.check_output(['sysctl', '-n', key], text=True).split()) for key in keys}
(p / (sys.argv[1] + '.sysctl.json')).write_text(json.dumps(values, sort_keys=True))
query = ['tc', '-j', 'qdisc', 'show', 'dev', 'dvt-mq']
rows = json.loads(subprocess.check_output(query, text=True))
# 定向tc输出可省略dev；接口身份来自明确的查询参数，显式冲突仍拒绝。
for row in rows:
    assert row.get('dev', 'dvt-mq') == 'dvt-mq', 'qdisc query interface mismatch'
    row['dev'] = 'dvt-mq'
(p / (sys.argv[1] + '.qdisc.json')).write_text(json.dumps(rows, sort_keys=True))
(p / (sys.argv[1] + '.qdisc-query.json')).write_text(json.dumps({'interface':'dvt-mq','query':query,'identity_origin':'explicit query argument; missing row dev bound to query'},sort_keys=True))
# 只保留接口名、类型、queue数量和默认接口；不采集地址。
links = json.loads(subprocess.check_output(['ip', '-j', '-d', 'link', 'show', 'dev', 'dvt-mq'], text=True))
(p / (sys.argv[1] + '.topology.json')).write_text(json.dumps({'default_interface':'dvt-mq','links':[{k:x[k] for k in ('ifname','link_type','num_tx_queues','num_rx_queues') if k in x} for x in links]},sort_keys=True))
PY
}

assert_managed_mq() {
  tc -j qdisc show dev dvt-mq | jq -e '
    length==3 and ([.[]|select(.root==true and .kind=="mq")]|length)==1 and
    ([.[]|select(.kind=="fq")|.parent]|sort)==["100:1","100:2"]' >/dev/null
  printf 'PASS native mq two fq leaves: %s\n' "$1"
}

assert_clean() {
  local saved="$1"
  test ! -e "$state" && test ! -L "$state" || return 1
  test ! -e /var/lib/proxy-vps-tuning && test ! -L /var/lib/proxy-vps-tuning || return 1
  jq -r '.managed_files[].path' "$saved" |
    while IFS= read -r path; do
      test ! -e "$path" && test ! -L "$path" || return 1
    done || return 1
  test ! -e /swapfile-proxy && test ! -L /swapfile-proxy || return 1
  test -z "$(swapon --show=NAME --noheadings)"
  test "$(awk '$1=="SwapTotal:" {print $2}' /proc/meminfo)" = 0
  test -z "$(awk '$1 !~ /^#/ && ($3=="swap" || $1=="/swapfile-proxy") {print}' /etc/fstab)"
  printf 'PASS state/files/no-swap cleanup: %s\n' "$saved"
}

assert_restored() {
  python3 - "$1" "$2" <<'PY'
import json, pathlib, re, sys
p = pathlib.Path('/root/dvt-evidence')
before, after = sys.argv[1:]
expected = json.loads((p / (before + '.sysctl.json')).read_text())
actual = json.loads((p / (after + '.sysctl.json')).read_text())
assert len(expected)==len(actual)==17 and expected==actual, '17 original sysctls mismatch'
def queues(label):
    rows=json.loads((p / (label + '.qdisc.json')).read_text())
    assert {q['dev'] for q in rows}=={'dvt-mq'}
    mq=[q for q in rows if q.get('root') and q['kind']=='mq']
    assert len(mq)==1
    major=mq[0]['handle'].split(':')[0].lower()
    result={}
    for q in rows:
        parent=q.get('parent','')
        # 仅同一mq根的叶parent按major归一化；其他parent/handle严格比较。
        match=re.fullmatch(r'(:|0:)([0-9a-fA-F]+)',parent) if major=='0' else re.fullmatch(re.escape(major)+r':([0-9a-fA-F]+)',parent)
        if match:parent='mq-queue:'+match.groups()[-1].lower()
        identity=(q['dev'],bool(q.get('root')),parent)
        assert identity not in result,'duplicate root/queue'
        result[identity]={'kind':q['kind'],'handle':q.get('handle',''),'options':q.get('options',{})}
    assert len(result)==3 and sum(not key[1] for key in result)==2
    return result
old,new=queues(before),queues(after)
assert old.keys()==new.keys(),'interface/queue set changed'
for key,saved in old.items():
    observed=new[key]
    assert saved['kind']==observed['kind'] and saved['handle']==observed['handle'],(key,'kind/handle changed')
    a,b=saved['options'],observed['options']
    assert a.keys()==b.keys(),(key,'option set changed')
    for option,value in a.items():
        if saved['kind']=='fq_codel' and option in ('target','interval','ce_threshold'):
            assert abs(value-b[option])<=1,(key,option)
        else:assert value==b[option],(key,option)
assert all(q['kind']=='fq_codel' for key,q in new.items() if not key[1])
print('PASS 17 original values and complete native mq root/two-leaf recovery:',before,after)
PY
}

case "$1" in
  source-apply)
    modprobe tcp_bbr
    modprobe sch_fq
    install_mq_fixture
    assert_fixture
    test ! -e "$state"
    cat /etc/os-release >"$evidence/os-release"
    cat /proc/meminfo >"$evidence/meminfo.txt"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-boot-before"
    snapshot source-before
    bash /root/dvt-source/install.sh --source-dir /root/dvt-source --no-launch
    env BUFFER_TARGET_RTT_MS=200 BUF_MAX=auto ENABLE_SWAP=0 dvt apply --port 1000
    dvt verify
    assert_managed_mq source-applied
    jq -e '.script_version=="0.2.0" and .state=="VERIFIED" and .profile.id=="debian13-adaptive" and
      .network.port_speed_mbps==1000 and .network.target_rtt_ms==200 and
      (.network.buffer_mode=="auto" or .network.buffer_mode=="auto-clamped") and .swap.created_by_script==false' "$state" >/dev/null
    cp "$state" "$evidence/source-state.json"
    cp /var/lib/proxy-vps-tuning/qdisc-original.json "$evidence/source-original-qdisc.json"
    snapshot source-applied
    ;;
  source-verified)
    assert_fixture
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/source-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-boot-after"
    dvt verify
    assert_managed_mq source-reboot-verified
    snapshot source-reboot-verified
    dvt rollback
    assert_clean "$evidence/source-state.json"
    snapshot source-rollback
    assert_restored source-before source-rollback
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-rollback-boot-before"
    ;;
  target-apply)
    assert_fixture
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/source-rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-rollback-boot-after"
    assert_clean "$evidence/source-state.json"
    snapshot source-restored
    assert_restored source-before source-restored
    snapshot target-before
    bash install.sh --source-dir /root/dvt-bundle --prefix /root/dvt-target-stable030 --no-launch
    test "$(dvt --version)" = 'controller=0.2.0 release=v0.2.0'
    port="$(jq -r '.network.port_speed_mbps' "$evidence/source-state.json")"
    rtt="$(jq -r '.network.target_rtt_ms' "$evidence/source-state.json")"
    env BUFFER_TARGET_RTT_MS="$rtt" BUF_MAX=auto ENABLE_SWAP=0 /root/dvt-target-stable030/bin/dvt preflight --port "$port"
    env BUFFER_TARGET_RTT_MS="$rtt" BUF_MAX=auto ENABLE_SWAP=0 /root/dvt-target-stable030/bin/dvt apply --port "$port"
    /root/dvt-target-stable030/bin/dvt verify
    test "$(dvt --version)" = 'controller=0.2.0 release=v0.2.0'
    assert_managed_mq target-applied
    cp "$state" "$evidence/target-state.json"
    cp /var/lib/proxy-vps-tuning/qdisc-original.json "$evidence/target-original-qdisc.json"
    snapshot target-applied
    python3 - "$target_version" <<'PY'
import json,pathlib,sys
p=pathlib.Path('/root/dvt-evidence')
source=json.loads((p/'source-state.json').read_text())
target=json.loads((p/'target-state.json').read_text())
baseline=json.loads((p/'target-before.sysctl.json').read_text())
assert {k:' '.join(v.split()) for k,v in target['original_sysctls'].items()}==baseline
assert target['network']==source['network']
assert target['profile']['id']==source['profile']['id']=='debian13-adaptive'
assert target['script_version']==sys.argv[1] and target['state']=='VERIFIED'
assert target['swap']['created_by_script']==False
PY
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-boot-before"
    ;;
  target-verified)
    assert_fixture
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/target-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-boot-after"
    test "$(dvt --version)" = 'controller=0.2.0 release=v0.2.0'
    /root/dvt-target-stable030/bin/dvt verify
    assert_managed_mq target-reboot-verified
    snapshot target-reboot-verified
    # 第二次重启核验通过后才切全局入口，不再次apply。
    bash install.sh --source-dir /root/dvt-bundle --no-launch
    test "$(dvt --version)" = "controller=${target_version} release=v${target_version}"
    dvt verify
    dvt rollback
    assert_clean "$evidence/target-state.json"
    snapshot target-rollback
    assert_restored target-before target-rollback
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-rollback-boot-before"
    ;;
  after-target-rollback-reboot)
    assert_fixture
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/target-rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-rollback-boot-after"
    assert_clean "$evidence/target-state.json"
    snapshot target-restored
    assert_restored target-before target-restored
    printf '%s\n' 'Frozen 0.2.0 Debian13 amd64 adaptive/no-swap native veth mq2 restore/fresh apply; no cloud driver/business acceptance' >"$evidence/COMPLETED"
    ;;
  *) exit 2 ;;
esac
