"""执行生产事务函数；真实子进程终止和磁盘状态，内核操作以有状态替身隔离。"""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]


def functions(*names):
    if 'external_sysctl_active' not in names:
        names = ('external_sysctl_active',) + names
    source = (ROOT / 'tools/profile-template.sh.in').read_text(encoding='utf-8')
    return '\n'.join(re.search(r'^' + name + r'\(\) \{.*?^\}', source,
                               re.M | re.S).group() for name in names) + '\n'


@unittest.skipUnless(shutil.which('bash') and shutil.which('jq'), 'Bash and jq required')
class ProfileTransactionTests(unittest.TestCase):
    def run_shell(self, source, body):
        result = subprocess.run([shutil.which('bash')], input=(
            'set -euo pipefail\n' + source + r'''
tmp=$(mktemp -d)
trap 'command rm -rf -- "$tmp"' EXIT
error() { printf '%s\n' "$*" >&2; }
info() { :; }; warn() { :; }
die() { local rc="$1"; shift; error "$*"; exit "$rc"; }
''' + body).encode(), cwd=ROOT, capture_output=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr.decode(errors='replace'))

    def swap_source(self):
        return functions('atomic_json_commit', 'state_set_swap_created',
                         'state_set_fstab_swap_owned',
                         'ensure_fstab_swap_line', 'create_swap_if_needed',
                         'remove_fstab_swap_line', 'purge_owned_swap')

    @unittest.skipUnless(sys.platform.startswith('linux'), 'requires native Linux symlinks')
    def test_preflight_rejects_dangling_swap_before_other_checks(self):
        self.run_shell(functions('check_managed_paths', 'run_preflight'), r'''
STATE_DIR="$tmp/state"; STATE_FILE="$STATE_DIR/state.json"; SWAP_FILE="$tmp/swap"
SYSCTL_FILE="$tmp/sysctl"; JOURNAL_FILE="$tmp/journal"; FQ_HELPER="$tmp/helper"
FQ_SERVICE="$tmp/service"; XUI_DROPIN="$tmp/dropin"; EXIT_CONFLICT=4
PROVIDER_SYSCTL_TRANSFER_REQUIRED=0; WARNINGS=0
state_exists() { [ -f "$STATE_FILE" ]; }
ensure_required_tools() { :; }; check_supported_os() { :; }
validate_inputs() { :; }; check_resource_profile() { :; }
scan_sysctl_conflicts() { touch "$tmp/past-path-check"; }
check_bbr_fq_capability() { :; }; validate_qdisc_topology() { :; }
check_swap_preconditions() { :; }; show_environment() { :; }
ln -s "$tmp/missing-target" "$SWAP_FILE"
for ENABLE_SWAP in 0 1; do
  rc=0; (run_preflight apply) || rc=$?
  [ "$rc" = "$EXIT_CONFLICT" ]
  [ ! -e "$STATE_DIR" ] && [ ! -e "$tmp/past-path-check" ]
  [ -L "$SWAP_FILE" ] && [ ! -e "$SWAP_FILE" ]
  [ "$(readlink "$SWAP_FILE")" = "$tmp/missing-target" ]
done
command rm -- "$SWAP_FILE"
run_preflight apply
[ -e "$tmp/past-path-check" ] && [ ! -e "$STATE_DIR" ]
''')

    def swap_fixture(self):
        return r'''
STATE_FILE="$tmp/state.json"; SWAP_FILE="$tmp/swap"; FSTAB_FILE="$tmp/fstab"
ENABLE_SWAP=1; SWAP_CREATE_ALLOWED=1; SWAP_MB=1; EXIT_CONFLICT=4; EXIT_UNSUPPORTED=3
printf '{"swap":{"path":"%s","created_by_script":false,"active":false}}\n' "$SWAP_FILE" >"$STATE_FILE"
printf '# unrelated fstab entry\n' >"$FSTAB_FILE"
state_get() { command jq -r "$1" "$STATE_FILE" | tr -d '\r'; }
state_file_is_valid() { jq -e 'type == "object"' "$STATE_FILE" >/dev/null; }
chown() { :; }
swapon() {
  if [ "$1" = --show=NAME ]; then
    [ ! -e "$tmp/active" ] || printf '%s\n' "$SWAP_FILE"
    return "${query_rc:-0}"
  fi
  touch "$tmp/active"
  if [ "${kill_at:-}" = activation ]; then kill -KILL "$BASHPID"; fi
}
swapoff() { [ "${off_rc:-0}" = 0 ] || return "$off_rc"; command rm -f "$tmp/active"; }
fallocate() {
  printf 'allocated\n' >"$SWAP_FILE"
  if [ "${kill_at:-}" = allocation ]; then kill -KILL "$BASHPID"; fi
}
dd() { printf 'dd-allocated\n' >"$SWAP_FILE"; }
mkswap() { if [ "${kill_at:-}" = initialization ]; then kill -KILL "$BASHPID"; fi; }
'''

    def test_killed_creation_can_be_purged_from_persisted_ownership(self):
        for phase in ('allocation', 'initialization', 'activation'):
            with self.subTest(phase=phase):
                self.run_shell(self.swap_source(), self.swap_fixture() + f'kill_at={phase}\n' + r'''
rc=0; (create_swap_if_needed) || rc=$?
[ "$rc" = 137 ]
[ -e "$SWAP_FILE" ]
# 新启动的 Bash 只获得函数和固定路径；操作证据来自磁盘，不继承创建时变量。
unset kill_at
declare -f >"$tmp/functions.sh"
export STATE_FILE SWAP_FILE FSTAB_FILE tmp
bash -euo pipefail -c 'source "$1"; purge_owned_swap' _ "$tmp/functions.sh"
[ ! -e "$SWAP_FILE" ] && [ ! -e "$tmp/active" ]
''')

    def test_failed_swapoff_keeps_active_file_and_ownership(self):
        self.run_shell(self.swap_source(), self.swap_fixture() + r'''
ensure_fstab_swap_line() { return 71; }
off_rc=77
rc=0; (create_swap_if_needed) || rc=$?
[ "$rc" != 0 ]
[ -e "$SWAP_FILE" ] && [ -e "$tmp/active" ]
[ "$(state_get '.swap.created_by_script')" = true ]
if purge_owned_swap; then exit 1; fi
[ -e "$SWAP_FILE" ]
off_rc=0
(purge_owned_swap)
[ ! -e "$SWAP_FILE" ] && [ ! -e "$tmp/active" ]
''')

    def test_query_failure_is_not_no_swap_or_safe_to_remove(self):
        self.run_shell(self.swap_source() + functions('check_swap_preconditions'), self.swap_fixture() + r'''
query_rc=77
if (check_swap_preconditions); then exit 1; fi
if (create_swap_if_needed); then exit 1; fi
[ ! -e "$SWAP_FILE" ]
query_rc=0
create_swap_if_needed
query_rc=77
if purge_owned_swap; then exit 1; fi
[ -e "$SWAP_FILE" ] && [ -e "$tmp/active" ]
query_rc=0
purge_owned_swap
[ ! -e "$SWAP_FILE" ]
''')

    def test_long_active_list_prevents_allocation(self):
        self.run_shell(self.swap_source() + functions('check_swap_preconditions'), self.swap_fixture() + r'''
swapon() {
  printf '/existing-swap\n'
  local i
  for ((i=0; i<2000; i++)); do printf '/%0200d/swap\n' "$i"; done
}
check_swap_preconditions
create_swap_if_needed
[ ! -e "$SWAP_FILE" ]
[ "$(state_get '.swap.created_by_script')" = false ]
''')

    def test_fallback_preserves_registered_inode_and_fstab(self):
        self.run_shell(self.swap_source(), self.swap_fixture() + r'''
swapon() {
  if [ "$1" = --show=NAME ]; then
    [ ! -e "$tmp/active" ] || printf '%s\n' "$SWAP_FILE"
    return 0
  fi
  [ "$(state_get '.swap.inode')" = "$(stat -c '%i' "$SWAP_FILE")" ] || return 99
  if [ ! -e "$tmp/first-attempt" ]; then touch "$tmp/first-attempt"; return 1; fi
  touch "$tmp/active"
}
create_swap_if_needed
[ "$(state_get '.swap.active')" = true ]
grep -Fqx "$SWAP_FILE none swap sw 0 0" "$FSTAB_FILE"
purge_owned_swap
grep -Fqx '# unrelated fstab entry' "$FSTAB_FILE"
[ ! -e "$SWAP_FILE" ] && [ ! -e "$tmp/active" ]
''')

    def test_ownership_commit_failure_does_not_activate(self):
        self.run_shell(self.swap_source(), self.swap_fixture() + r'''
atomic_json_commit() { return 71; }
if (create_swap_if_needed); then exit 1; fi
[ ! -e "$tmp/active" ]
[ "$(state_get '.swap.created_by_script')" = false ]
# 创建与登记之间没有原子跨资源操作；未归属的残留只能停止，不能当作已清理。
if [ -e "$SWAP_FILE" ]; then
  if purge_owned_swap; then exit 1; fi
fi
''')

    def test_snapshot_requires_every_interface_in_any_failure_position(self):
        self.run_shell(functions('write_qdisc_snapshot'), r'''
IFACES=(ethA ensB enpC); QDISC_STATE_FILE="$tmp/snapshot"
install() { cp "${@: -2:1}" "${@: -1}"; }
for fail in ethA ensB enpC; do
  qdisc_snapshot_for_iface() {
    [ "$1" != "$fail" ] || return 77
    printf '{"interface":"%s","qdiscs":[{"root":true,"kind":"fq_codel"}]}\n' "$1"
  }
  printf 'original\n' >"$QDISC_STATE_FILE"
  if write_qdisc_snapshot; then exit 1; fi
  grep -qx original "$QDISC_STATE_FILE"
done
fail=''
write_qdisc_snapshot
jq -e 'map(.interface) == ["ethA","ensB","enpC"]' "$QDISC_STATE_FILE" >/dev/null
''')

    def test_snapshot_rejects_wrong_duplicate_or_empty_interface_set(self):
        self.run_shell(functions('write_qdisc_snapshot'), r'''
QDISC_STATE_FILE="$tmp/snapshot"
install() { cp "${@: -2:1}" "${@: -1}"; }
qdisc_snapshot_for_iface() {
  printf '{"interface":"ethA","qdiscs":[{"root":true,"kind":"fq"}]}\n'
}
for variant in wrong duplicate empty; do
  case "$variant" in
    wrong) IFACES=(ethA ethB);;
    duplicate) IFACES=(ethA ethA);;
    empty) IFACES=();;
  esac
  printf 'original\n' >"$QDISC_STATE_FILE"
  if write_qdisc_snapshot; then exit 1; fi
  grep -qx original "$QDISC_STATE_FILE"
done
''')


if __name__ == '__main__':
    unittest.main()
