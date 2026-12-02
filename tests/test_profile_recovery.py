"""Profile recovery regressions against real Bash functions and local files.

Kernel and ownership operations use explicit fixtures; no host tuning is run.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
PROFILE = ROOT / 'tools/profile-template.sh.in'
COUNTERS = ROOT / 'tools/measurement_counters.sh.in'


def functions(*names, path=PROFILE):
    text = path.read_text(encoding='utf-8')
    return '\n'.join(match[0] for name in names if
                     (match := re.search(r'^' + name + r'\(\) \{.*?^\}', text, re.M | re.S)))


@unittest.skipUnless(shutil.which('bash') and shutil.which('jq'), 'requires Bash and jq')
class ProfileRecovery(unittest.TestCase):
    def shell(self, body):
        prefix = '''set -Eeuo pipefail
mkdir -p .tmp
test_root="$(mktemp -d .tmp/profile-recovery.XXXXXX)"
trap 'rm -rf -- "$test_root"' EXIT
error() { printf '%s\\n' "$*" >&2; }
warn() { :; }
info() { :; }
die() { printf '%s\\n' "$*" >&2; exit "$1"; }
EXIT_CONFLICT=4
'''
        if os.name == 'nt':
            prefix += '''jq() { command jq -b "$@" | tr -d '\\r'; }
'''
        if os.name != 'posix' or os.geteuid() != 0:
            # Portable control-flow checks simulate root metadata only when
            # root ownership cannot be exercised; Linux root uses real tools.
            prefix += '''chown() { :; }
stat() { if [ "$1" = -c ] && [ "$2" = %u ]; then printf '0\\n'; else command stat "$@"; fi; }
'''
        result = subprocess.run(['bash'], input=(prefix + body).encode(), cwd=ROOT,
                                capture_output=True)
        self.assertEqual(result.returncode, 0, result.stdout.decode(errors='replace') +
                         result.stderr.decode(errors='replace'))
        return result

    def swap_functions(self):
        return functions('atomic_json_commit', 'state_get', 'state_set_swap_created',
                         'state_set_fstab_swap_owned', 'ensure_fstab_swap_line',
                         'create_swap_if_needed', 'purge_owned_swap', 'remove_fstab_swap_line') + '''
SWAP_FILE="$test_root/swapfile-proxy"
STATE_FILE="$test_root/state.json"
FSTAB_FILE="$test_root/fstab"
STATE_SCHEMA_VERSION=4
ENABLE_SWAP=1; SWAP_CREATE_ALLOWED=1; SWAP_MB=1
state_file_is_valid() { jq -e '.swap | type == "object"' "$STATE_FILE" >/dev/null; }
jq -n --arg path "$SWAP_FILE" '{swap:{created_by_script:false,path:$path,fstab_entry_created:false}}' > "$STATE_FILE"
swapon() { return 0; }
'''

    def test_fstab_without_final_newline_adds_standalone_entry(self):
        self.shell(self.swap_functions() + '''
printf '%s' 'UUID=root / ext4 defaults 0 1' > "$FSTAB_FILE"
ensure_fstab_swap_line
grep -Fqx 'UUID=root / ext4 defaults 0 1' "$FSTAB_FILE"
grep -Fqx "$SWAP_FILE none swap sw 0 0" "$FSTAB_FILE"
remove_fstab_swap_line
grep -Fqx 'UUID=root / ext4 defaults 0 1' "$FSTAB_FILE"
''')

    def test_allocation_failure_preserves_preexisting_fstab_line(self):
        self.shell(self.swap_functions() + '''
printf '%s none swap sw 0 0\\n' "$SWAP_FILE" > "$FSTAB_FILE"
cp "$FSTAB_FILE" "$test_root/original"
fallocate() { return 1; }
dd() { return 71; }
result=0; (create_swap_if_needed) || result=$?
[ "$result" -ne 0 ]
purge_owned_swap
cmp -s "$FSTAB_FILE" "$test_root/original"
[ ! -e "$SWAP_FILE" ]
''')

    def test_existing_fstab_line_is_not_claimed(self):
        self.shell(self.swap_functions() + '''
printf '%s none swap sw 0 0\\n' "$SWAP_FILE" > "$FSTAB_FILE"
cp "$FSTAB_FILE" "$test_root/original"
ensure_fstab_swap_line
jq -e '.swap.fstab_entry_created == false' "$STATE_FILE" >/dev/null
: > "$SWAP_FILE"; state_set_swap_created false
purge_owned_swap
cmp -s "$FSTAB_FILE" "$test_root/original"
''')

    def test_new_fstab_line_can_be_purged(self):
        self.shell(self.swap_functions() + '''
printf 'UUID=root / ext4 defaults 0 1\\n' > "$FSTAB_FILE"
cp "$FSTAB_FILE" "$test_root/original"
: > "$SWAP_FILE"; state_set_swap_created false
ensure_fstab_swap_line
jq -e '.swap.fstab_entry_created == true' "$STATE_FILE" >/dev/null
purge_owned_swap
cmp -s "$FSTAB_FILE" "$test_root/original"
''')

    def test_fstab_replace_failure_preserves_original_and_planned_ownership(self):
        self.shell(self.swap_functions() + '''
printf 'UUID=root / ext4 defaults 0 1\\n' > "$FSTAB_FILE"
cp "$FSTAB_FILE" "$test_root/original"
: > "$SWAP_FILE"; state_set_swap_created false
mv() { if [ "${@: -1}" = "$FSTAB_FILE" ]; then return 72; fi; command mv "$@"; }
if ensure_fstab_swap_line; then exit 99; fi
cmp -s "$FSTAB_FILE" "$test_root/original"
jq -e '.swap.fstab_entry_created == true' "$STATE_FILE" >/dev/null
purge_owned_swap
cmp -s "$FSTAB_FILE" "$test_root/original"
''')

    def test_published_fstab_entry_remains_owned_after_interruption(self):
        self.shell(self.swap_functions() + '''
printf 'UUID=root / ext4 defaults 0 1\\n' > "$FSTAB_FILE"
cp "$FSTAB_FILE" "$test_root/original"
: > "$SWAP_FILE"; state_set_swap_created false
mv() { command mv "$@" || return; if [ "${@: -1}" = "$FSTAB_FILE" ]; then kill -KILL "$BASHPID"; fi; }
result=0; (ensure_fstab_swap_line) || result=$?
[ "$result" -ne 0 ]
unset -f mv
purge_owned_swap
cmp -s "$FSTAB_FILE" "$test_root/original"
''')

    def test_fstab_state_failure_preserves_original(self):
        self.shell(self.swap_functions() + '''
printf 'UUID=root / ext4 defaults 0 1\\n' > "$FSTAB_FILE"
cp "$FSTAB_FILE" "$test_root/original"
state_set_fstab_swap_owned() { return 76; }
if ensure_fstab_swap_line; then exit 99; fi
cmp -s "$FSTAB_FILE" "$test_root/original"
''')

    def test_retained_swap_failure_is_retryable(self):
        for failure in ('query', 'swapoff'):
            with self.subTest(failure=failure):
                self.shell(self.swap_functions() + functions('rollback_internal') + '''
printf 'UUID=root / ext4 defaults 0 1\\n' > "$FSTAB_FILE"
: > "$SWAP_FILE"; state_set_swap_created false
jq '.state="SWAP_RETAINED"' "$STATE_FILE" > "$STATE_FILE.next"; command mv "$STATE_FILE.next" "$STATE_FILE"
PURGE_CREATED_SWAP=1
validate_state_file() { return 0; }
state_set_phase() { jq --arg phase "$1" '.state=$phase' "$STATE_FILE" > "$STATE_FILE.next"; command mv "$STATE_FILE.next" "$STATE_FILE"; }
remove_managed_state() { rm -f -- "$STATE_FILE"; }
''' + ('''swapon() { return 73; }
''' if failure == 'query' else '''swapon() { printf '%s\\n' "$SWAP_FILE"; }
swapoff() { return 74; }
''') + '''
if rollback_internal 1; then exit 99; fi
[ "$(state_get '.state')" = SWAP_RETAINED ]
[ -f "$SWAP_FILE" ]
swapon() { return 0; }
rollback_internal 1
[ ! -e "$STATE_FILE" ] && [ ! -e "$SWAP_FILE" ]
''')

    def initial_functions(self):
        return functions('atomic_json_commit', 'state_file_path_is_valid', 'state_file_is_valid',
                         'write_initial_state_files', 'write_initial_state', 'cleanup_uncommitted_state') + '''
STATE_DIR="$test_root/state"
STATE_FILE="$STATE_DIR/state.json"
QDISC_STATE_FILE="$STATE_DIR/qdisc-original.json"
STATE_DIR_CREATED=0
STATE_SCHEMA_VERSION=4; LEGACY_STATE_SCHEMA_VERSION=3; UPDATE_PREFLIGHT=0
SCRIPT_VERSION=fixture; PROFILE_ID=fixture; PROFILE_LABEL=fixture
TARGET_DEBIAN_VERSION=13; TARGET_OS_ID=debian; TARGET_OS_VERSION=13
PORT_SPEED_MBPS=1000; BUFFER_TARGET_RTT_MS=100; BUF_MAX=16777216; BUF_MAX_MODE=auto
BUFFER_TARGET_NUMERATOR=1; BUFFER_TARGET_DENOMINATOR=1
SYSCTL_SCAN_ROOT="$test_root/etc"; PROVIDER_SYSCTL_TRANSFER_REQUIRED=0
memory_mib() { printf '1024\\n'; }
original_sysctls_json() { printf '{}\\n'; }
write_qdisc_snapshot() { printf '[{"interface":"eth0","qdiscs":[{"root":true,"kind":"fq"}]}]\\n' > "$QDISC_STATE_FILE"; }
'''

    def test_initial_state_publishes_complete_directory_with_final_references(self):
        self.shell(self.initial_functions() + '''
write_initial_state
state_file_is_valid
[ -s "$QDISC_STATE_FILE" ]
[ "$(jq -r '.qdisc.file' "$STATE_FILE")" = "$QDISC_STATE_FILE" ]
[ "$(jq -r '.provider_sysctl_transfer.backup_path' "$STATE_FILE")" = "$STATE_DIR/provider-sysctl.conf.original" ]
[ "$(jq -r '.qdisc.sha256' "$STATE_FILE")" = "$(sha256sum "$QDISC_STATE_FILE" | awk '{print $1}')" ]
if [ "$(id -u)" = 0 ]; then
  [ "$(command stat -c '%u:%a' "$STATE_DIR")" = 0:700 ]
  [ "$(command stat -c '%u:%a' "$STATE_FILE")" = 0:600 ]
fi
''')

    def test_killed_initial_snapshot_leaves_final_path_available(self):
        self.shell(self.initial_functions() + '''
write_qdisc_snapshot() { : > "$QDISC_STATE_FILE"; kill -KILL "$BASHPID"; }
result=0; (write_initial_state) || result=$?
[ "$result" -ne 0 ]
[ ! -e "$STATE_DIR" ]
# An abandoned staging directory is evidence, never an obstacle to a new transaction.
write_qdisc_snapshot() { printf '[{"interface":"eth0","qdiscs":[{"root":true,"kind":"fq"}]}]\\n' > "$QDISC_STATE_FILE"; }
write_initial_state
state_file_is_valid
''')

    def test_initial_state_provider_references_final_backup(self):
        self.shell(self.initial_functions() + '''
mkdir -p "$SYSCTL_SCAN_ROOT"
printf 'net.core.default_qdisc=fq\\nnet.ipv4.tcp_congestion_control=bbr\\n' > "$SYSCTL_SCAN_ROOT/sysctl.conf"
PROVIDER_SYSCTL_TRANSFER_REQUIRED=1
write_initial_state
state_file_is_valid
jq -e '.provider_sysctl_transfer.required == true and (.provider_sysctl_transfer.keys | length == 2)' "$STATE_FILE" >/dev/null
[ "$(jq -r '.provider_sysctl_transfer.backup_path' "$STATE_FILE")" = "$STATE_DIR/provider-sysctl.conf.original" ]
''')

    def test_initial_snapshot_failure_does_not_publish_final_directory(self):
        self.shell(self.initial_functions() + '''
write_qdisc_snapshot() { : > "$QDISC_STATE_FILE"; return 77; }
if write_initial_state; then exit 99; fi
[ ! -e "$STATE_DIR" ]
cleanup_uncommitted_state
''')

    def test_initial_state_does_not_replace_unknown_final_directory(self):
        self.shell(self.initial_functions() + '''
mkdir "$STATE_DIR"
printf 'retain\\n' > "$STATE_DIR/unknown"
if write_initial_state; then exit 99; fi
[ "$(cat "$STATE_DIR/unknown")" = retain ]
[ ! -e "$STATE_FILE" ]
''')

    def test_initial_publish_does_not_replace_racing_final_directory(self):
        self.shell(self.initial_functions() + '''
mv() {
  if [ "$1" = -nT ]; then mkdir "$STATE_DIR"; printf 'retain\\n' > "$STATE_DIR/unknown"; fi
  command mv "$@"
}
if write_initial_state; then exit 99; fi
[ "$(cat "$STATE_DIR/unknown")" = retain ]
[ ! -e "$STATE_FILE" ]
''')

    def test_each_qdisc_interface_failure_propagates(self):
        for failure in ('tc', 'awk', 'none'):
            with self.subTest(failure=failure):
                self.shell(functions('qdisc_counter_snapshot', path=COUNTERS) + '''
printf 'eth0\\neth1\\n' > "$test_root/ifaces"
tc() {
''' + ('''  if [ "${@: -1}" = eth0 ]; then return 75; fi;
''' if failure == 'tc' else '') + ('''  if [ "${@: -1}" = eth0 ]; then printf 'qdisc fq 0: root\\n Sent invalid bytes 2 pkt (dropped 0, overlimits 0 requeues 0)\\n'; return; fi;
''' if failure == 'awk' else '') + '''  printf 'qdisc fq 0: root refcnt 2\\n Sent 200 bytes 2 pkt (dropped 0, overlimits 0 requeues 0)\\n'
}
result=0; qdisc_counter_snapshot "$test_root/ifaces" > "$test_root/sample" || result=$?
''' + ('''[ "$result" -eq 0 ]
grep -Fq 'eth0.root.fq.0:.bytes' "$test_root/sample"
grep -Fq 'eth1.root.fq.0:.bytes' "$test_root/sample"
''' if failure == 'none' else '''[ "$result" -ne 0 ]
! grep -Fq 'eth1.' "$test_root/sample"
'''))


if __name__ == '__main__':
    unittest.main()
