#!/usr/bin/env bash
# 仅在 Debian 13 amd64 legacy 隔离客体验证固定 0.3.2 系列来源恢复及重新确认接管。
set -Eeuo pipefail
export LC_ALL=C
cd /root/dvt-bundle
public_check="${2:-}"
case "$public_check" in '' | public-release) ;; *) exit 2 ;; esac
# shellcheck disable=SC1091
. tests/public-release-install.sh
# shellcheck disable=SC1091
. /etc/os-release
[ "$ID:$VERSION_ID:$(dpkg --print-architecture)" = debian:13:amd64 ]
source_version="$(cat /root/dvt-source/VERSION)"
case "$source_version" in 0.3.2-rc.1 | 0.3.2) ;; *) exit 2 ;; esac
evidence=/root/dvt-evidence
state=/var/lib/proxy-vps-tuning/state.json
source=/etc/sysctl.d/99-bbr-network.conf
profile=debian13-1c1g-vps-tuning.sh
target_version="$(sed -n "s/^CONTROLLER_VERSION='\([^']*\)'$/\1/p" debian-vps-tuning.sh)"
[ "$target_version" = 0.3.3 ]
mkdir -p "$evidence"

snapshot() {
  python3 - "$1" <<'PY'
import json, pathlib, re, subprocess, sys
p = pathlib.Path('/root/dvt-evidence')
keys = re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)', pathlib.Path('debian13-1c1g-vps-tuning.sh').read_text(), re.S)[1].split()
assert len(keys) == len(set(keys)) == 17
values = {k: ' '.join(subprocess.check_output(['sysctl', '-n', k], text=True).split()) for k in keys}
(p / (sys.argv[1] + '.sysctl.json')).write_text(json.dumps(values, sort_keys=True))
(p / (sys.argv[1] + '.qdisc.json')).write_text(subprocess.check_output(['tc', '-j', 'qdisc', 'show'], text=True))
PY
}

assert_restored() {
  cmp "$source" "$evidence/source.original" || return 1
  test "$(stat -c '%u:%g:%a' "$source")" = "$(cat "$evidence/source.metadata")" || return 1
  test ! -e "$state" && test ! -L "$state" || return 1
  test ! -e /var/lib/proxy-vps-tuning && test ! -L /var/lib/proxy-vps-tuning || return 1
  test ! -e /swapfile-proxy && test ! -L /swapfile-proxy || return 1
  test -z "$(swapon --show=NAME --noheadings)" || return 1
  test -z "$(awk '$1 !~ /^#/ && ($3=="swap" || $1=="/swapfile-proxy") {print}' /etc/fstab)" || return 1
  jq -r '.managed_files[].path' "$evidence/$1-state.json" |
    while IFS= read -r path; do test ! -e "$path" && test ! -L "$path" || return 1; done || return 1
}

assert_values() {
  python3 - "$1" "$2" <<'PY'
import json, pathlib, sys
p = pathlib.Path('/root/dvt-evidence')
a, b = sys.argv[1:]
assert json.loads((p / (a + '.sysctl.json')).read_text()) == json.loads((p / (b + '.sysctl.json')).read_text())
roots = lambda n: {q['dev']: q for q in json.loads((p / (n + '.qdisc.json')).read_text()) if q.get('root')}
before, after = roots(a), roots(b)
assert before.keys() == after.keys()
for dev, old in before.items():
    new = after[dev]
    assert old['kind'] == new['kind']
    if old.get('handle') != '0:': assert old.get('handle') == new.get('handle')
    assert old.get('options', {}).keys() == new.get('options', {}).keys()
    for key, value in old.get('options', {}).items():
        actual = new['options'][key]
        if old['kind'] == 'fq_codel' and key in ('target', 'interval', 'ce_threshold'):
            assert abs(value - actual) <= 1
        else: assert value == actual
PY
}

accept_plan() {
  local label="$1" root="$2" version="$3" plan
  env ENABLE_SWAP=1 SWAP_MB=1024 dvt preflight --port 500 --takeover-sysctl "$source" >"$evidence/$label-plan.log"
  python3 - "$evidence/$label-plan.log" "$evidence/$label-plan.sha256" "$root/$profile" <<'PY'
import hashlib, json, pathlib, sys
def unique(pairs):
    result = {}
    for k, v in pairs:
        assert k not in result
        result[k] = v
    return result
prefix = 'DVT_SYSCTL_TAKEOVER_PLAN_V1='
rows = [s[len(prefix):] for s in pathlib.Path(sys.argv[1]).read_text().splitlines() if s.startswith(prefix)]
assert len(rows) == 1
item = json.loads(rows[0], object_pairs_hook=unique)
assert item['plan']['target']['script_sha256'] == hashlib.sha256(pathlib.Path(sys.argv[3]).read_bytes()).hexdigest()
assert item['plan']['target']['boot_id'] == pathlib.Path('/proc/sys/kernel/random/boot_id').read_text().strip()
assert item['plan']['apply_intent']['port_mbps'] == 500
assert item['plan']['apply_intent']['swap_enabled'] is True
assert item['plan']['apply_intent']['swap_mib'] == 1024
assert hashlib.sha256(json.dumps(item['plan'], sort_keys=True, separators=(',', ':'), ensure_ascii=False).encode()).hexdigest() == item['sha256']
pathlib.Path(sys.argv[2]).write_text(item['sha256'] + '\n')
PY
  plan="$(cat "$evidence/$label-plan.sha256")"
  env ENABLE_SWAP=1 SWAP_MB=1024 dvt apply --port 500 --takeover-sysctl "$source" --accept-sysctl-plan "$plan"
  dvt verify
  jq -e --arg version "$version" '.script_version==$version and .state=="VERIFIED" and
    .profile.id=="debian13-1c1g" and .network.port_speed_mbps==500 and
    .external_sysctl_takeover.phase=="TRANSFERRED" and (.external_sysctl_takeover.keys|length)==3 and
    .swap.created_by_script==true and .swap.size_mib==1024' "$state" >/dev/null
  cmp /var/lib/proxy-vps-tuning/external-sysctl.original "$evidence/source.original"
  cp "$state" "$evidence/$label-state.json"
}

case "${1:-}" in
  source-apply)
    modprobe tcp_bbr; modprobe sch_fq
    test ! -e "$source"
    test ! -L "$source"
    test ! -e /var/lib/proxy-vps-tuning
    test -z "$(swapon --show=NAME --noheadings)"
    printf '%s\n' '# Preserve this comment across both version-owned transactions.' \
      'net.core.default_qdisc = fq' 'net.ipv4.tcp_congestion_control = bbr' \
      'vm.swappiness = 15' 'kernel.panic = -1' >"$evidence/source.original"
    install -o root -g root -m 0644 "$evidence/source.original" "$source"
    stat -c '%u:%g:%a' "$source" >"$evidence/source.metadata"
    # 与持久输入建立相同的已知基线，不执行全局 sysctl 加载。
    sysctl -q -w net.core.default_qdisc=fq net.ipv4.tcp_congestion_control=bbr vm.swappiness=15 kernel.panic=-1
    # 写 default_qdisc 不会改变现有接口的队列；先建立与持久 fq 一致的实际基线。
    # 删除临时显式队列后，内核按当前 default_qdisc 创建 handle 0: 的默认队列，
    # 避免把自动分配的显式 handle 当作需要跨重启保持的配置。
    interface="$(ip -j route show default | python3 -c 'import json,sys; rows=json.load(sys.stdin); names={r["dev"] for r in rows}; assert len(names)==1; print(names.pop())')"
    tc qdisc replace dev "$interface" root fq
    tc qdisc del dev "$interface" root
    tc -j qdisc show dev "$interface" >"$evidence/fixture-persistent-root.json"
    python3 - "$evidence/fixture-persistent-root.json" <<'PY'
import json, pathlib, sys
roots = [q for q in json.loads(pathlib.Path(sys.argv[1]).read_text()) if q.get('root')]
assert len(roots) == 1 and roots[0]['kind'] == 'fq' and roots[0]['handle'] == '0:'
PY
    snapshot source-before
    bash /root/dvt-source/install.sh --source-dir /root/dvt-source --no-launch
    accept_plan source /root/dvt-source "$source_version"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-boot-before"
    ;;
  source-verified)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/source-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-boot-after"
    dvt verify
    # 目标 checkpoint 不能消费旧接管责任；拒绝必须先于来源恢复或状态变化。
    cp "$state" "$evidence/before-refusal-state.json"
    cp "$source" "$evidence/before-refusal-source.conf"
    cp /var/lib/proxy-vps-tuning/external-sysctl.original "$evidence/before-refusal-original.conf"
    refusal=0
    bash dvt-migrate.sh prepare --checkpoint /root/dvt-rejected-migration \
      --source-profile /root/dvt-source/debian13-1c1g-vps-tuning.sh \
      --target-profile /root/dvt-bundle/debian13-1c1g-vps-tuning.sh \
      --source-version "$source_version" --target-version "$target_version" \
      --profile-id debian13-1c1g --port 500 --state-sha256 "$(sha256sum "$state" | awk '{print $1}')" \
      >"$evidence/checkpoint-refusal.log" 2>&1 || refusal=$?
    test "$refusal" = 2
    grep -Fq "${source_version} 来源含外部接管或扩展不完整" "$evidence/checkpoint-refusal.log"
    grep -Fq "先用固定 ${source_version} 恢复退出并核验重启" "$evidence/checkpoint-refusal.log"
    test ! -e /root/dvt-rejected-migration
    test ! -L /root/dvt-rejected-migration
    test ! -e /var/lib/debian-vps-tuning-migrations/active
    cmp "$state" "$evidence/before-refusal-state.json"
    cmp "$source" "$evidence/before-refusal-source.conf"
    cmp /var/lib/proxy-vps-tuning/external-sysctl.original "$evidence/before-refusal-original.conf"
    PURGE_CREATED_SWAP=1 dvt rollback
    assert_restored source
    snapshot source-rollback
    assert_values source-before source-rollback
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-rollback-boot-before"
    ;;
  target-apply)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/source-rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/source-rollback-boot-after"
    assert_restored source
    snapshot source-restored
    assert_values source-before source-restored
    snapshot target-before
    if [ "$public_check" = public-release ]; then
      install_public_target "$evidence"
    else
      bash install.sh --source-dir /root/dvt-bundle --no-launch
    fi
    # 未经新确认的 apply 必须拒绝，旧确认不能跨版本、跨 boot 继承。
    if env ENABLE_SWAP=1 SWAP_MB=1024 dvt apply --port 500 --takeover-sysctl "$source" --accept-sysctl-plan "$(cat "$evidence/source-plan.sha256")"; then exit 1; fi
    test ! -e "$state"
    accept_plan target /root/dvt-bundle "$target_version"
    test "$(cat "$evidence/source-plan.sha256")" != "$(cat "$evidence/target-plan.sha256")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-boot-before"
    ;;
  target-verified)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/target-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-boot-after"
    dvt verify
    PURGE_CREATED_SWAP=1 dvt rollback
    assert_restored target
    snapshot target-rollback
    assert_values target-before target-rollback
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-rollback-boot-before"
    ;;
  after-target-rollback-reboot)
    test "$(cat /proc/sys/kernel/random/boot_id)" != "$(cat "$evidence/target-rollback-boot-before")"
    cat /proc/sys/kernel/random/boot_id >"$evidence/target-rollback-boot-after"
    assert_restored target
    snapshot target-restored
    assert_values target-before target-restored
    printf 'PASS pinned %s takeover restored; fresh target authorization, rollback and four guest reboots\n' "$source_version" >"$evidence/COMPLETED"
    ;;
  *) exit 2 ;;
esac
