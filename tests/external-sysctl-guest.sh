#!/usr/bin/env bash
# 仅在 platform-vm.py 批准的 Debian 13 双架构接管组合客体执行。
# 此文件定义待运行的隔离门禁；静态检查不证明真实重启或故障恢复已通过。
set -Eeuo pipefail
export LC_ALL=C
[ "$#" = 4 ] || { printf 'expected phase platform arch resource-profile\n' >&2; exit 2; }
expected_platform="$2"; expected_arch="$3"; resource_profile="$4"
case "$expected_platform:$expected_arch:$resource_profile" in
  debian13:amd64:legacy)
    profile_id=debian13-1c1g; profile=debian13-1c1g-vps-tuning.sh; expected_uname=x86_64
    [ "${ENABLE_SWAP:-}" = 1 ] && [ "${SWAP_MB:-}" = 1024 ] || exit 2 ;;
  debian13:arm64:adaptive)
    profile_id=debian13-adaptive; profile=debian13-adaptive-vps-tuning.sh; expected_uname=aarch64
    [ "${ENABLE_SWAP:-}" = 0 ] || exit 2 ;;
  *) printf 'unsupported takeover guest combination\n' >&2; exit 2 ;;
esac
cd /root/dvt-bundle

# shellcheck disable=SC1091
. /etc/os-release
[ "$ID:$VERSION_ID" = debian:13 ]
[ "$(dpkg --print-architecture)" = "$expected_arch" ]
[ "$(uname -m)" = "$expected_uname" ]
evidence=/root/dvt-evidence
state=/var/lib/proxy-vps-tuning/state.json
source=/etc/sysctl.d/99-bbr-network.conf
vendor=/usr/lib/sysctl.d/50-default.conf
mkdir -p "$evidence"
target_version="$(sed -n "s/^CONTROLLER_VERSION='\([^']*\)'$/\1/p" debian-vps-tuning.sh)"
[[ "$target_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]

assert_installed_state() {
  local port="$1" swaps
  jq -e --arg version "$target_version" --arg profile "$profile_id" --arg arch "$expected_uname" --argjson port "$port" '
    .schema_version==4 and .script_version==$version and .profile.id==$profile and
    .profile.os_id=="debian" and .profile.os_version=="13" and .profile.architecture==$arch and
    .network.port_speed_mbps==$port and .state=="VERIFIED" and
    .external_sysctl_takeover.phase=="TRANSFERRED" and (.external_sysctl_takeover.keys|length)==3 and
    .swap.creation_pending==false' "$state" >/dev/null
  swaps="$(swapon --show=NAME --noheadings)"
  if [ "$ENABLE_SWAP" = 1 ]; then
    jq -e '.swap.created_by_script==true and .swap.active==true and .swap.size_mib==1024 and
      .swap.path=="/swapfile-proxy" and .swap.fstab_entry_created==true' "$state" >/dev/null
    [ "$swaps" = /swapfile-proxy ]
    [ -f /swapfile-proxy ]
    [ ! -L /swapfile-proxy ]
    [ "$(stat -c '%u:%g:%a:%h:%s' /swapfile-proxy)" = 0:0:600:1:1073741824 ]
    [ "$(stat -c '%d' /swapfile-proxy)" = "$(jq -r '.swap.device' "$state")" ]
    [ "$(stat -c '%i' /swapfile-proxy)" = "$(jq -r '.swap.inode' "$state")" ]
    [ "$(grep -Fxc '/swapfile-proxy none swap sw 0 0' /etc/fstab)" = 1 ]
  else
    jq -e '.swap.created_by_script==false and .swap.active==false and .swap.size_mib==0 and
      .swap.fstab_entry_created==false' "$state" >/dev/null
    [ ! -e /swapfile-proxy ]
    [ ! -L /swapfile-proxy ]
    [ -z "$swaps" ]
    [ -z "$(awk '$1 !~ /^#/ && ($3=="swap" || $1=="/swapfile-proxy") {print}' /etc/fstab)" ]
  fi
}

assert_contract() {
  jq -e --arg platform "$expected_platform" --arg arch "$expected_arch" --arg resource "$resource_profile" \
    --arg profile "$profile_id" --argjson swap "$ENABLE_SWAP" '
    . == {platform:$platform,arch:$arch,resource_profile:$resource,profile_id:$profile,
      enable_swap:$swap,swap_size_mib:(if $swap==1 then 1024 else 0 end)}' \
    "$evidence/takeover-contract.json" >/dev/null
}

snapshot() {
  python3 - "$1" "$profile" <<'PY'
import json, pathlib, re, subprocess, sys
p = pathlib.Path('/root/dvt-evidence')
script = pathlib.Path(sys.argv[2]).read_text()
keys = re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)', script, re.S)[1].split()
assert len(keys) == len(set(keys)) == 17
unmanaged = ('kernel.panic', 'net.ipv6.conf.all.accept_ra',
             'net.ipv6.conf.default.accept_ra', 'net.ipv6.conf.all.autoconf')
for suffix, names in (('sysctl', keys), ('unmanaged', unmanaged)):
    values = {key: ' '.join(subprocess.check_output(['sysctl', '-n', key], text=True).split())
              for key in names}
    (p / (sys.argv[1] + '.' + suffix + '.json')).write_text(json.dumps(values, sort_keys=True))
(p / (sys.argv[1] + '.qdisc.json')).write_text(subprocess.check_output(['tc', '-j', 'qdisc', 'show'], text=True))
PY
}

unmanaged_sentinels() {
  # 故意与源文件持久值不同，检出 rollback 意外执行全局/整文件加载。
  sysctl -q -w kernel.panic=0 net.ipv6.conf.all.accept_ra=1 \
    net.ipv6.conf.default.accept_ra=1 net.ipv6.conf.all.autoconf=0
}

vendor_metadata() {
  stat -c '{"uid":%u,"gid":%g,"mode":"%a","nlink":%h,"type":"%F"}' "$vendor"
}

assert_vendor_unchanged() {
  cmp "$vendor" "$evidence/distribution-baseline.original"
  vendor_metadata | cmp - "$evidence/distribution-baseline.metadata.json"
}

assert_source_restored() {
  cmp "$source" "$evidence/source.original"
  test "$(stat -c '%u:%g:%a' "$source")" = "$(cat "$evidence/source.metadata")"
  assert_vendor_unchanged
}

assert_clean() {
  test ! -e "$state"
  test ! -L "$state"
  test ! -e /var/lib/proxy-vps-tuning
  test ! -L /var/lib/proxy-vps-tuning
  jq -r '.managed_files[].path' "$evidence/applied-state.json" |
    while IFS= read -r path; do
      test ! -e "$path"
      test ! -L "$path"
    done
  test ! -e /swapfile-proxy
  test ! -L /swapfile-proxy
  test -z "$(swapon --show=NAME --noheadings)"
  test -z "$(awk '$1 !~ /^#/ && ($3=="swap" || $1=="/swapfile-proxy") {print}' /etc/fstab)"
  test -z "$(find /etc/sysctl.d -maxdepth 1 -name '.dvt-sysctl-*.tmp' -print -quit)"
  if systemctl is-active --quiet proxy-vps-fq.service; then
    printf 'DVT service remains active after rollback\n' >&2; exit 1
  fi
  if systemctl is-enabled --quiet proxy-vps-fq.service; then
    printf 'DVT service remains enabled after rollback\n' >&2; exit 1
  fi
  assert_source_restored
}

case "${1:-}" in
  apply)
    modprobe tcp_bbr
    modprobe sch_fq
    test ! -e "$source"
    test ! -L "$source"
    test ! -e /var/lib/proxy-vps-tuning
    test ! -L /var/lib/proxy-vps-tuning
    test ! -e /swapfile-proxy
    test ! -L /swapfile-proxy
    test -z "$(swapon --show=NAME --noheadings)"
    test -z "$(find /etc/sysctl.d -maxdepth 1 -name '.dvt-sysctl-*.tmp' -print -quit)"
    test ! -L "$vendor"
    test "$(stat -c '%F' "$vendor")" = 'regular file'
    cp "$vendor" "$evidence/distribution-baseline.original"
    vendor_metadata >"$evidence/distribution-baseline.metadata.json"
    cp /etc/os-release "$evidence/os-release"
    uname -a >"$evidence/uname.txt"
    dpkg-query -W -f='${binary:Package} ${Version}\n' >"$evidence/package-versions.txt"
    cat /proc/sys/kernel/random/boot_id >"$evidence/boot-before"
    # 用户提供的 DMIT 原始文本；说明注释仅作为需原样保留的输入。
    cat >"$evidence/source.original" <<'EOF_SAMPLE'
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
# vm.swappiness=15 — light swap pressure (15 = mildly prefer keeping
# pages in RAM but allow occasional swap to free memory under
# pressure). 0 = "never swap until OOM" is fine on host-class
# hardware but causes thrashing on smaller cloud VMs that hit the
# memory limit unexpectedly. 15 is a widely-recommended balance for
# database / mixed workloads.
vm.swappiness = 15
# kernel.panic=-1 — on a panic, reboot IMMEDIATELY (no wait). A PVE
# template has no live operator to read the panic message anyway; the
# faster the VM recovers, the lower the customer's downtime. Positive
# values delay N seconds; 0 = halt forever; -1 = no delay.
kernel.panic = -1
# IPv6 Router Advertisements: accept and add default route on all
# interfaces (=2 keeps RA processing even when forwarding is on,
# which is the right default for cloud VMs that may NAT containers).
net.ipv6.conf.all.accept_ra = 2
net.ipv6.conf.default.accept_ra = 2
net.ipv6.conf.all.autoconf = 1
EOF_SAMPLE
    install -o root -g root -m 0644 "$evidence/source.original" "$source"
    stat -c '%u:%g:%a' "$source" >"$evidence/source.metadata"
    unmanaged_sentinels
    snapshot before
    bash install.sh --source-dir /root/dvt-bundle --no-launch
    test "$(dvt --version)" = "controller=${target_version} release=v${target_version}"
    rc=0
    dvt preflight --port 500 >"$evidence/plain-preflight.log" 2>&1 || rc=$?
    cat "$evidence/plain-preflight.log"
    test "$rc" = 4
    test ! -e "$state"
    assert_source_restored
    dvt preflight --port 500 --takeover-sysctl "$source" | tee "$evidence/selected-preflight.log"
    python3 - "$evidence/selected-preflight.log" "$evidence/accepted-plan.sha256" "$profile_id" "$profile" "$ENABLE_SWAP" <<'PY'
import hashlib, json, pathlib, sys
def unique(items):
    obj = {}
    for key, value in items:
        assert key not in obj, 'duplicate plan member'
        obj[key] = value
    return obj
prefix = 'DVT_SYSCTL_TAKEOVER_PLAN_V1='
rows = [line[len(prefix):] for line in pathlib.Path(sys.argv[1]).read_text().splitlines()
        if line.startswith(prefix)]
assert len(rows) == 1
item = json.loads(rows[0], object_pairs_hook=unique)
assert set(item) == {'plan', 'sha256'} and item['plan']['plan_version'] == 1
assert item['plan']['target']['profile_id'] == sys.argv[3]
assert item['plan']['target']['script_sha256'] == hashlib.sha256(pathlib.Path(sys.argv[4]).read_bytes()).hexdigest()
assert item['plan']['apply_intent']['port_mbps'] == 500
assert item['plan']['apply_intent']['swap_enabled'] is (sys.argv[5] == '1')
assert item['plan']['apply_intent']['swap_mib'] == (1024 if sys.argv[5] == '1' else None)
assert item['plan']['distribution_baselines'] == [{
    'path': '/usr/lib/sysctl.d/50-default.conf', 'key': 'net.core.default_qdisc',
    'value': 'fq_codel', 'package': 'linux-sysctl-defaults', 'action': 'preserve'}]
assert hashlib.sha256(json.dumps(item['plan'], sort_keys=True, separators=(',', ':'),
                                ensure_ascii=False).encode()).hexdigest() == item['sha256']
pathlib.Path(sys.argv[2]).write_text(item['sha256'] + '\n')
PY
    plan="$(cat "$evidence/accepted-plan.sha256")"
    dvt apply --port 500 --takeover-sysctl "$source" --accept-sysctl-plan "$plan"
    dvt verify
    assert_vendor_unchanged
    assert_installed_state 500
    jq --arg platform "$expected_platform" --arg arch "$expected_arch" --arg resource "$resource_profile" \
      --argjson swap "$ENABLE_SWAP" '{platform:$platform,arch:$arch,resource_profile:$resource,
        profile_id:.profile.id,enable_swap:$swap,swap_size_mib:.swap.size_mib}' "$state" >"$evidence/takeover-contract.json"
    assert_contract
    cmp /var/lib/proxy-vps-tuning/external-sysctl.original "$evidence/source.original"
    cp "$state" "$evidence/applied-state.json"
    # 同一确认重复 apply 只核验，既不重建备份也不改写状态。
    dvt apply --port 500 --takeover-sysctl "$source" --accept-sysctl-plan "$plan"
    cmp "$state" "$evidence/applied-state.json"
    assert_installed_state 500
    python3 - "$source" "$evidence/source.original" <<'PY'
import pathlib, sys
actual, original = map(pathlib.Path, sys.argv[1:])
keys = (b'net.core.default_qdisc = fq', b'net.ipv4.tcp_congestion_control = bbr', b'vm.swappiness = 15')
expected = b'\n'.join((b'# DVT ownership transferred: ' if line in keys else b'') + line
                       for line in original.read_bytes().split(b'\n'))
assert actual.read_bytes() == expected, 'unselected bytes or selected lines changed unexpectedly'
PY
    snapshot applied
    cmp "$evidence/before.unmanaged.json" "$evidence/applied.unmanaged.json"
    cp "$source" "$evidence/source.transferred"
    assert_vendor_unchanged
    ;;
  after-reboot)
    assert_contract
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/boot-after"
    assert_vendor_unchanged
    dvt verify
    dvt apply --port 500
    assert_installed_state 500
    cp "$state" "$evidence/after-reboot-state.json"
    # T15：已有接管责任必须跨两次端口重配置原样保留；不额外重启。
    for port in 600 500; do
      dvt reconfigure --port "$port"
      dvt verify
      assert_installed_state "$port"
      assert_vendor_unchanged
      python3 - "$state" "$evidence/after-reboot-state.json" "$source" "$evidence/source.transferred" "$port" <<'PY'
import hashlib, json, pathlib, stat, sys
current, baseline = (json.loads(pathlib.Path(name).read_text()) for name in sys.argv[1:3])
assert current['network']['port_speed_mbps'] == int(sys.argv[5])
assert current['external_sysctl_takeover'] == baseline['external_sysctl_takeover'], 'takeover responsibility changed during reconfigure'
assert current['original_sysctls'] == baseline['original_sysctls'], 'runtime recovery baseline changed during reconfigure'
takeover = current['external_sysctl_takeover']
backup = pathlib.Path(takeover['backup_path'])
attrs = backup.lstat()
assert stat.S_ISREG(attrs.st_mode) and attrs.st_nlink == 1 and attrs.st_uid == attrs.st_gid == 0
assert stat.S_IMODE(attrs.st_mode) == 0o600
assert hashlib.sha256(backup.read_bytes()).hexdigest() == takeover['original_sha256']
assert pathlib.Path(sys.argv[3]).read_bytes() == pathlib.Path(sys.argv[4]).read_bytes(), 'external source changed during reconfigure'
PY
      cp "$state" "$evidence/reconfigure-${port}-state.json"
    done
    unmanaged_sentinels
    snapshot before-rollback
    PURGE_CREATED_SWAP=1 dvt rollback
    assert_clean
    snapshot rollback
    cmp "$evidence/before.sysctl.json" "$evidence/rollback.sysctl.json"
    cmp "$evidence/before-rollback.unmanaged.json" "$evidence/rollback.unmanaged.json"
    cat /proc/sys/kernel/random/boot_id >"$evidence/rollback-boot-before"
    ;;
  after-rollback-reboot)
    assert_contract
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/rollback-boot-after"
    assert_clean
    snapshot final
    python3 - <<'PY'
import json, pathlib
p = pathlib.Path('/root/dvt-evidence')
values = json.loads((p / 'final.sysctl.json').read_text())
assert {key: values[key] for key in ('net.core.default_qdisc', 'net.ipv4.tcp_congestion_control', 'vm.swappiness')} == {
    'net.core.default_qdisc': 'fq', 'net.ipv4.tcp_congestion_control': 'bbr', 'vm.swappiness': '15'}
assert json.loads((p / 'final.unmanaged.json').read_text()) == {
    'kernel.panic': '-1', 'net.ipv6.conf.all.accept_ra': '2',
    'net.ipv6.conf.default.accept_ra': '2', 'net.ipv6.conf.all.autoconf': '1'}
PY
    printf 'PASS takeover apply/repeat/verify, two real reboots, exact source and runtime restoration\n' >"$evidence/sysctl-takeover.COMPLETED"
    ;;
  *) printf 'unknown takeover guest phase\n' >&2; exit 2 ;;
esac
