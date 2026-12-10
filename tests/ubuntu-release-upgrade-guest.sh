#!/usr/bin/env bash
# 仅在可丢弃 Ubuntu 客体核验旧版退出后新装；不执行跨 OS 或 checkpoint 迁移。
set -Eeuo pipefail
export LC_ALL=C
cd /root/dvt-bundle
public_check="${2:-}"
case "$public_check" in '' | public-release) ;; *) exit 2 ;; esac
# shellcheck disable=SC1091
. tests/public-release-install.sh

evidence=/root/dvt-evidence
state=/var/lib/proxy-vps-tuning/state.json
target_version="$(sed -n "s/^CONTROLLER_VERSION='\([^']*\)'$/\1/p" debian-vps-tuning.sh)"
[ -n "$target_version" ]
mkdir -p "$evidence"
# shellcheck disable=SC1091
. /etc/os-release
case "$ID:$VERSION_ID" in ubuntu:24.04 | ubuntu:26.04) ;; *) exit 2 ;; esac
source_version="$(cat /root/dvt-source/VERSION)"
case "$source_version" in 0.3.0-rc.2 | 0.3.0 | 0.3.1-rc.1 | 0.3.1 | 0.3.2-rc.1 | 0.3.2) ;; *) exit 2 ;; esac
# 显式缓冲用于证明退出/新装保留配置意图；没有公网测速。
port=2000
rtt=100
buffer=16777216

snapshot() {
  python3 - "$1" <<'PY'
import json, pathlib, re, subprocess, sys
source = pathlib.Path('ubuntu2604-adaptive-vps-tuning.sh').read_text()
keys = re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)', source, re.S)[1].split()
values = {key: ' '.join(subprocess.check_output(['sysctl', '-n', key], text=True).split()) for key in keys}
p = pathlib.Path('/root/dvt-evidence')
(p / (sys.argv[1] + '.sysctl.json')).write_text(json.dumps(values, sort_keys=True))
(p / (sys.argv[1] + '.qdisc.json')).write_text(subprocess.check_output(['tc', '-j', 'qdisc', 'show'], text=True))
PY
}

assert_clean() {
  local saved_state="$1"
  test ! -e "$state" && test ! -L "$state" || return 1
  jq -r '.managed_files[].path' "$saved_state" |
    while IFS= read -r path; do
      test ! -e "$path" && test ! -L "$path" || return 1
    done || return 1
  test ! -e /swapfile-proxy && test ! -L /swapfile-proxy || return 1
  test -z "$(swapon --show=NAME --noheadings)"
  test "$(awk '$1=="SwapTotal:" {print $2}' /proc/meminfo)" = 0
  test -z "$(awk '$1 !~ /^#/ && ($3=="swap" || $1=="/swapfile-proxy") {print}' /etc/fstab)"
}

assert_restored() {
  local original="$1" actual="$2" cross_boot="${3:-0}"
  python3 - "$original" "$actual" "$cross_boot" "$VERSION_ID" <<'PY'
import json, pathlib, sys
p = pathlib.Path('/root/dvt-evidence')
before, after, cross_boot, version = sys.argv[1:]
expected = json.loads((p / (before + '.sysctl.json')).read_text())
actual = json.loads((p / (after + '.sysctl.json')).read_text())
assert len(expected) == len(actual) == 17
if cross_boot == '1' and version == '26.04':
    boot, value = pathlib.Path('/run/dvt-ci-kernel-tcp-rmem').read_text().splitlines()
    assert boot == pathlib.Path('/proc/sys/kernel/random/boot_id').read_text().strip()
    assert actual['net.ipv4.tcp_rmem'] == ' '.join(value.split())
    expected['net.ipv4.tcp_rmem'] = actual['net.ipv4.tcp_rmem']
assert expected == actual, (before, after, 'sysctl restoration mismatch')
def roots(label):
    return {q['dev']: q for q in json.loads((p / (label + '.qdisc.json')).read_text()) if q.get('root')}
old, new = roots(before), roots(after)
assert old.keys() == new.keys(), 'root interface set changed'
for dev, saved in old.items():
    observed = new[dev]
    assert saved['kind'] == observed['kind'], (dev, 'root kind changed')
    if saved.get('handle') != '0:':
        assert saved.get('handle') == observed.get('handle'), (dev, 'explicit handle changed')
    old_options, new_options = saved.get('options', {}), observed.get('options', {})
    assert old_options.keys() == new_options.keys(), (dev, 'option set changed')
    for key, value in old_options.items():
        if saved['kind'] == 'fq_codel' and key in ('target', 'interval', 'ce_threshold'):
            assert abs(value - new_options[key]) <= 1, (dev, key, value, new_options[key])
        else:
            assert value == new_options[key], (dev, key, value, new_options[key])
print('PASS restore', before, after, 'same-boot' if cross_boot == '0' else 'cross-boot')
PY
}

install_kernel_probe() {
  [ "$VERSION_ID" = 26.04 ] || return 0
  # 复用新装生命周期的只读探针；不改 sysctl，不宽免即时17项恢复。
  cat >/etc/systemd/system/dvt-ci-kernel-baseline.service <<'EOF_BASELINE'
[Unit]
Description=Read-only CI kernel TCP baseline
DefaultDependencies=no
After=systemd-modules-load.service
Before=systemd-sysctl.service
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'cat /proc/sys/kernel/random/boot_id /proc/sys/net/ipv4/tcp_rmem'
StandardOutput=file:/run/dvt-ci-kernel-tcp-rmem
[Install]
WantedBy=sysinit.target
EOF_BASELINE
  cp /etc/systemd/system/dvt-ci-kernel-baseline.service "$evidence/"
  systemctl daemon-reload
  systemctl enable dvt-ci-kernel-baseline.service
}

case "$1" in
  source-apply)
    modprobe tcp_bbr
    modprobe sch_fq
    test ! -e "$state"
    cat /etc/os-release >"$evidence/os-release"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-boot-before"
    snapshot source-before
    bash /root/dvt-source/install.sh --source-dir /root/dvt-source --no-launch
    env BUFFER_TARGET_RTT_MS="$rtt" BUF_MAX="$buffer" ENABLE_SWAP=0 dvt apply --port "$port"
    dvt verify
    jq -e --arg version "$source_version" --arg os "$VERSION_ID" '
      .script_version==$version and .state=="VERIFIED" and .profile.os_id=="ubuntu" and
      .profile.os_version==$os and .network.port_speed_mbps==2000 and
      .network.target_rtt_ms==100 and .network.buffer_mode=="explicit" and
      .network.buffer_max_bytes==16777216 and .swap.created_by_script==false
    ' "$state" >/dev/null
    cp "$state" "$evidence/source-state.json"
    ;;
  source-verified)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/source-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-boot-after"
    dvt verify
    # 固定旧版自己的恢复入口；原始state保存在树外且不改写版本。
    PURGE_CREATED_SWAP=1 dvt rollback
    assert_clean "$evidence/source-state.json"
    snapshot source-rollback
    assert_restored source-before source-rollback
    install_kernel_probe
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-rollback-boot-before"
    ;;
  target-apply)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/source-rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-rollback-boot-after"
    assert_clean "$evidence/source-state.json"
    snapshot source-restored
    assert_restored source-before source-restored 1
    if [ "$VERSION_ID" = 26.04 ]; then
      test "$(systemctl show dvt-ci-kernel-baseline.service -p Result --value)" = success
      cp /run/dvt-ci-kernel-tcp-rmem "$evidence/kernel-tcp-rmem-source-restored.txt"
    fi
    # 本次启动的实际原值成为新装恢复基线，不复制旧版本state。
    snapshot target-before
    if [ "$public_check" = public-release ]; then
      install_public_target "$evidence"
    else
      bash install.sh --source-dir /root/dvt-bundle --no-launch
    fi
    port="$(jq -r '.network.port_speed_mbps' "$evidence/source-state.json")"
    rtt="$(jq -r '.network.target_rtt_ms' "$evidence/source-state.json")"
    buffer="$(jq -r '.network.buffer_max_bytes' "$evidence/source-state.json")"
    env BUFFER_TARGET_RTT_MS="$rtt" BUF_MAX="$buffer" ENABLE_SWAP=0 dvt apply --port "$port"
    dvt verify
    jq -e --arg version "$target_version" '
      .schema_version==4 and .script_version==$version and
      has("external_sysctl_takeover") and .external_sysctl_takeover==null
    ' "$state" >/dev/null
    cp "$state" "$evidence/target-state.json"
    python3 - <<'PY'
import json, pathlib
p = pathlib.Path('/root/dvt-evidence')
saved = json.loads((p / 'target-state.json').read_text())['original_sysctls']
observed = json.loads((p / 'target-before.sysctl.json').read_text())
assert {key: ' '.join(value.split()) for key, value in saved.items()} == observed
PY
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-boot-before"
    ;;
  target-verified)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/target-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-boot-after"
    dvt verify
    jq -e --arg version "$target_version" --slurpfile source "$evidence/source-state.json" '
      .schema_version==4 and .script_version==$version and
      has("external_sysctl_takeover") and .external_sysctl_takeover==null and
      .state=="VERIFIED" and
      .profile.id==$source[0].profile.id and .profile.os_id==$source[0].profile.os_id and
      .profile.os_version==$source[0].profile.os_version and
      .network==$source[0].network and .swap.created_by_script==false
    ' "$state" >/dev/null
    PURGE_CREATED_SWAP=1 dvt rollback
    assert_clean "$evidence/target-state.json"
    snapshot target-rollback
    assert_restored target-before target-rollback
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-rollback-boot-before"
    ;;
  after-target-rollback-reboot)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/target-rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-rollback-boot-after"
    assert_clean "$evidence/target-state.json"
    snapshot target-restored
    assert_restored target-before target-restored 1
    if [ "$VERSION_ID" = 26.04 ]; then
      test "$(systemctl show dvt-ci-kernel-baseline.service -p Result --value)" = success
      cp /run/dvt-ci-kernel-tcp-rmem "$evidence/kernel-tcp-rmem-target-restored.txt"
    fi
    printf '%s\n' 'Functional old-version restore/fresh apply; no automatic Ubuntu migration or business acceptance' >"$evidence/COMPLETED"
    ;;
  *) exit 2 ;;
esac
