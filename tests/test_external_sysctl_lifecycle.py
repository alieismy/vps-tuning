"""真实 Bash 回滚函数的组合验证；内核、队列和外部扫描由显式状态替身隔离。

state_file_path_is_valid/所有权/17键恢复/调度/清理为生产函数；接管扩展
结构验证调用真实 Python validate。该文件不证明 Linux 属性或重启持久性。
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
TEMPLATE = ROOT / 'tools/profile-template.sh.in'


def function(name):
    source = TEMPLATE.read_text(encoding='utf-8')
    one = re.search(r'^' + name + r'\(\) \{[^\n]*\}$', source, re.M)
    return one[0] if one else re.search(r'^' + name + r'\(\) \{.*?^\}', source, re.M | re.S)[0]


FUNCTIONS = ('state_exists', 'state_get', 'external_sysctl_active', 'state_file_path_is_valid',
    'state_file_is_valid', 'validate_state_file', 'atomic_json_commit', 'state_set_phase',
    'state_managed_hash', 'is_marker_managed_file', 'assert_owned_file',
    'normalize_sysctl_value', 'project_managed_files_exist', 'original_sysctl_vectors_are_complete',
    'state_set_swap_created', 'external_sysctl_register_swap', 'external_sysctl_reconcile_swap',
    'cleanup_uninitialized_owned_swap',
    'restore_original_sysctls', 'original_sysctls_match_current', 'ensure_fq_service_stopped', 'rollback_already_restored',
    'prepare_rollback_cleanup', 'remove_managed_state', 'rollback_internal', 'main')

RECONFIGURE_FUNCTIONS = ('prepare_reconfigure_backups', 'cleanup_reconfigure_backups',
    'reconfigure_metadata_file_is_valid', 'begin_reconfigure_transaction',
    'restore_reconfigure_sysctl_backup', 'restore_reconfigure_state_backup',
    'reconfigure_backups_are_valid', 'write_reconfigure_failure_evidence',
    'record_reconfigure_recovery_failure', 'recover_incomplete_reconfigure',
    'confirm_published_reconfigure_state',
    'reconfigure_source_state_is_valid', 'reconfigure_port_settings',
    'reconfigure_external_guard', 'render_sysctl_profile')

ADAPTER = r'''
import importlib.util, json, os, pathlib, sys
repo, operation, *args = sys.argv[1:]
spec=importlib.util.spec_from_file_location('takeover_lifecycle', pathlib.Path(repo)/'tools/external_sysctl.py')
e=importlib.util.module_from_spec(spec); spec.loader.exec_module(e)
if operation=='init':
    directory=pathlib.Path(args[0]); temporary=pathlib.Path(args[1]); swap_path=args[2]
    values={k:('4096 65536 16777216' if k.endswith(('tcp_rmem','tcp_wmem')) else '7') for k in e.KEYS}
    values.update({'net.core.default_qdisc':'fq','net.ipv4.tcp_congestion_control':'bbr','vm.swappiness':'15'})
    extension={'format_version':1,'phase':'TRANSFERRED','plan_sha256':'a'*64,'inventory_sha256':'b'*64,
        'source_path':'/etc/sysctl.d/99-bbr-network.conf','backup_path':str(directory/'external-sysctl.original'),
        'original_sha256':e.digest(b'backup\n'),'transferred_sha256':'d'*64,
        'original_metadata':{'uid':0,'gid':0,'mode':'644','size':10,'device':1,'inode':1},
        'keys':[{'key':'vm.swappiness','line_number':1,'persisted_value':'15','target_value':'20'}],
        'authorization':{'method':'plan-digest','accepted_plan_sha256':'a'*64,
            'accepted_boot_id':'12345678-1234-1234-1234-123456789abc','accepted_at':'2026-12-05T00:00:00Z',
            'source_attestation':'operator-attested-static'},'pending_file':None,'last_error':None}
    state={'schema_version':4,'script_version':e.VERSION,'state':'VERIFIED','profile':{'id':'debian13-1c1g'},
        'network':{},'original_sysctls':values,'qdisc':{'file':str(directory/'qdisc-original.json'),'sha256':e.digest(b'[]\n')},
        'swap':{'created_by_script':False,'creation_pending':False,'active':False,'fstab_entry_created':False,
                'path':swap_path,'size_mib':0,'device':0,'inode':0},
        'managed_files':[],'timestamps':{},'external_sysctl_takeover':extension,
        'provider_sysctl_transfer':{'required':False,'source_path':str(temporary/'sysctl.conf'),
            'backup_path':str(directory/'provider-sysctl.conf.original'),'keys':[],'state':'NOT_REQUIRED',
            'original_sha256':None,'backup_sha256':None,'transferred_sha256':None,
            'original_uid':None,'original_gid':None,'original_mode':None}}
    (directory/'state.json').write_text(json.dumps(state))
    (temporary/'runtime.json').write_text(json.dumps(values))
elif operation=='validate':
    path=pathlib.Path(args[0]); e.Takeover().validate(e.loads(path.read_text()), args[1])
elif operation=='commit-post-rename-error':
    # Run the real commit dispatcher and os.replace; inject only its directory
    # fsync failure. Root Linux exercises real ownership; other fixtures cannot
    # chown to root. Windows also cannot exercise Linux no-follow flags.
    real_sync=e.fsync_path
    def fail_parent_sync(path):
        if pathlib.Path(path).is_dir():
            raise OSError('injected parent directory fsync failure after rename')
        if os.name=='nt':
            with open(path, 'r+b') as stream: os.fsync(stream.fileno())
        else: real_sync(path)
    e.fsync_path=fail_parent_sync
    if os.name=='nt' or os.geteuid()!=0: e.os.chown=lambda *unused: None
    e.main(['commit', *args])
else: raise RuntimeError(operation)
'''


@unittest.skipUnless(shutil.which('bash') and shutil.which('jq'), 'requires Bash and jq')
class BashTakeoverLifecycle(unittest.TestCase):
    def shell(self, body, timeout=45):
        source = '\n'.join(function(name) for name in FUNCTIONS)
        keys = re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)', TEMPLATE.read_text(encoding='utf-8'), re.S)[1]
        script = r'''set -Eeuo pipefail
tmp="$(mktemp -d)"; trap 'command rm -rf -- "$tmp"' EXIT
TRACE="$tmp/trace"; : >"$TRACE"
STATE_DIR="$tmp/state"; STATE_FILE="$STATE_DIR/state.json"; mkdir "$STATE_DIR"
QDISC_STATE_FILE="$STATE_DIR/qdisc-original.json"; printf '[]\n' >"$QDISC_STATE_FILE"
printf 'backup\n' >"$STATE_DIR/external-sysctl.original"
SYSCTL_SCAN_ROOT="$tmp"; SCRIPT_VERSION=0.3.2-rc.1; PROFILE_ID=debian13-1c1g
STATE_SCHEMA_VERSION=4; LEGACY_STATE_SCHEMA_VERSION=3; UPDATE_PREFLIGHT=0
EXIT_CONFLICT=4; EXIT_USAGE=2; PURGE_CREATED_SWAP=0; SWAP_FILE="$tmp/swapfile"
if command -v cygpath >/dev/null 2>&1; then SWAP_FILE="$(cygpath -m "$SWAP_FILE")"; fi
FSTAB_FILE="$tmp/fstab"; : >"$FSTAB_FILE"; SWAP_MB=1024; ACTIVE_SWAP=''
DVT_SYSCTL_TAKEOVER_PATH=''; DVT_SYSCTL_TAKEOVER_ACCEPT=''
SYSCTL_FILE="$tmp/managed-sysctl"; JOURNAL_FILE="$tmp/managed-journal"
FQ_HELPER="$tmp/managed-helper"; FQ_SERVICE="$tmp/managed-service"
XUI_DROPIN_DIR="$tmp/dropin"; XUI_DROPIN="$XUI_DROPIN_DIR/xui.conf"; FQ_SERVICE_NAME=fixture.service
MANAGED_MARKER='# Managed fixture'; QDISC_MATCH_REASON=fixture
GUARD_RC=0; RESTORE_RC=0; QDISC_RESTORE_RC=0; QDISC_MATCH=0; ORIGINAL_RC=1
RUNTIME="$tmp/runtime.json"; ADAPTER="$tmp/validate.py"; REPO="$PWD"
jq() { command jq "$@" | tr -d '\r'; }
stat() {
  if [ "$1" = -c ]; then
    case "$2" in %u) echo 0; return;; %u:%g:%a:%h) echo 0:0:600:1; return;; esac
  fi
  command stat "$@"
}
error() { printf '%s\n' "$*" >&2; }; warn() { :; }; info() { :; }
die() { local rc="$1"; shift; error "$*"; exit "$rc"; }
cat >"$ADAPTER" <<'PY_ADAPTER'
''' + ADAPTER + '''
PY_ADAPTER
"$DVT_TEST_PYTHON" "$ADAPTER" "$REPO" init "$STATE_DIR" "$tmp" "$SWAP_FILE"
jq --arg source "$SYSCTL_SCAN_ROOT/sysctl.conf" --arg backup "$STATE_DIR/provider-sysctl.conf.original" \
  '.provider_sysctl_transfer.source_path=$source | .provider_sysctl_transfer.backup_path=$backup' \
  "$STATE_FILE" >"$tmp/state.next"
command mv "$tmp/state.next" "$STATE_FILE"
PROFILE_SYSCTL_KEYS=(
''' + keys + r'''
)
''' + source + r'''
mutate() { jq "$1" "$STATE_FILE" >"$tmp/state.next"; command mv "$tmp/state.next" "$STATE_FILE"; }
external_sysctl_python() {
  local operation="$1"; shift
  case "$operation" in
    validate) "$DVT_TEST_PYTHON" "$ADAPTER" "$REPO" validate "$1" "$2" ;;
    commit) printf 'commit\n' >>"$TRACE"; command cp "$1" "$2"; command rm "$1" ;;
    guard) printf 'guard\n' >>"$TRACE"; return "$GUARD_RC" ;;
    verify) printf 'guard\n' >>"$TRACE"; return "$GUARD_RC" ;;
    original) printf 'original\n' >>"$TRACE"; return "$ORIGINAL_RC" ;;
    restore)
      printf 'source-restore\n' >>"$TRACE"; [ "$RESTORE_RC" = 0 ] || return "$RESTORE_RC"
      mutate '.state="ROLLBACK_PENDING" | .external_sysctl_takeover.phase="RESTORE_PENDING"' ;;
    restored)
      printf 'child-restored\n' >>"$TRACE"; [ ! -e "$SYSCTL_FILE" ] || return 1
      mutate '.external_sysctl_takeover.phase="RESTORED"' ;;
    failure) printf 'failure\n' >>"$TRACE"; mutate '.state="DEGRADED"' ;;
    sync) printf 'sync:%s\n' "$*" >>"$TRACE" ;;
    *) error "unexpected external boundary: $operation"; return 99 ;;
  esac
}
provider_sysctl_transfer_is_restorable() { return 0; }
provider_sysctl_transfer_matches_original() { return 0; }
restore_provider_sysctl_ownership() { return 0; }
provider_sysctl_key_was_transferred() { return 1; }
sysctl_defined_elsewhere() { return 0; }
qdisc_snapshot_file_is_valid() { [ -s "$QDISC_STATE_FILE" ]; }
qdisc_snapshot_matches_current() { [ "$QDISC_MATCH" = 1 ]; }
qdisc_snapshot_semantically_matches_current() { [ "$QDISC_MATCH" = 1 ]; }
restore_qdiscs() {
  printf 'qdisc-restore\n' >>"$TRACE"
  [ "$QDISC_RESTORE_RC" = 0 ] || return "$QDISC_RESTORE_RC"
  QDISC_MATCH=1
}
purge_owned_swap() { printf 'swap-purge\n' >>"$TRACE"; command rm -f "$SWAP_FILE"; mutate '.swap.created_by_script=false'; }
systemctl() {
  printf 'service:%s\n' "$1" >>"$TRACE"
  if [ "$1" = show ]; then printf 'LoadState=loaded\nActiveState=inactive\n'; fi
  return 0
}
swapon() { printf '%s\n' "$ACTIVE_SWAP"; }
sysctl() {
  if [ "$1" = --system ]; then printf 'GLOBAL-LOAD\n' >>"$TRACE"; return 99; fi
  if [ "$1" = -n ]; then jq -r --arg key "$2" '.[$key]' "$RUNTIME"; return; fi
  [ "$1" = -q ] && [ "$2" = -w ] || return 98
  local key="${3%%=*}" value="${3#*=}"
  printf 'kernel:%s\n' "$key" >>"$TRACE"
  jq --arg key "$key" --arg value "$value" '.[$key]=$value' "$RUNTIME" >"$tmp/runtime.next"
  command mv "$tmp/runtime.next" "$RUNTIME"
}
make_managed_files() {
  local path hash
  mkdir "$XUI_DROPIN_DIR"
  for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
    printf '%s\n%s\n' "$MANAGED_MARKER" "$path" >"$path"
    hash="$(sha256sum "$path" | awk '{print $1}')"
    jq --arg path "$path" --arg hash "$hash" '.managed_files += [{path:$path,sha256:$hash}]' "$STATE_FILE" >"$tmp/state.next"
    command mv "$tmp/state.next" "$STATE_FILE"
  done
}
state_file_is_valid || { error 'initial fixture is invalid'; exit 90; }
[ "$(sha256sum "$QDISC_STATE_FILE" | awk '{print $1}')" = "$(state_get '.qdisc.sha256')" ] || exit 91
''' + body
        env = dict(os.environ, DVT_TEST_PYTHON=sys.executable.replace('\\', '/'))
        result = subprocess.run(['bash'], input=script.encode(), cwd=ROOT, env=env,
                                capture_output=True, timeout=timeout)
        self.assertEqual(result.returncode, 0, result.stdout.decode(errors='replace') + result.stderr.decode(errors='replace'))

    def test_cleanup_ready_resumes_without_backup_or_system_revalidation(self):
        self.shell(r'''
mutate '.state="ROLLBACK_PENDING" | .external_sysctl_takeover.phase="RESTORED" | .rollback_cleanup_ready=true'
command rm "$QDISC_STATE_FILE" "$STATE_DIR/external-sysctl.original"
GUARD_RC=91; rollback_internal 0
[ ! -e "$STATE_DIR" ]
if grep -Eq 'guard|source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_swap_retained_without_purge_does_not_revalidate_external_source(self):
        self.shell(r'''
mutate '.state="SWAP_RETAINED" | .external_sysctl_takeover.phase="RESTORED" | .swap.created_by_script=true'
printf owned >"$SWAP_FILE"; command rm "$STATE_DIR/external-sysctl.original"
GUARD_RC=91; before="$(sha256sum "$STATE_FILE")"; rollback_internal 0
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
[ -f "$SWAP_FILE" ]
[ ! -s "$TRACE" ]
''')

    def test_swap_retained_purge_only_cleans_owned_swap_and_state(self):
        self.shell(r'''
mutate '.state="SWAP_RETAINED" | .external_sysctl_takeover.phase="RESTORED" | .swap.created_by_script=true'
printf owned >"$SWAP_FILE"; GUARD_RC=91; rollback_internal 1
[ ! -e "$SWAP_FILE" ]
[ ! -e "$STATE_DIR" ]
grep -Fxq swap-purge "$TRACE"
if grep -Eq 'guard|source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_missing_non_tcp_original_key_rejects_before_first_system_effect(self):
        self.shell(r'''
mutate 'del(.original_sysctls["net.core.somaxconn"])'
make_managed_files
before="$(sha256sum "$STATE_FILE" "$SYSCTL_FILE")"
rc=0; (rollback_internal 0) || rc=$?
[ "$rc" != 0 ]
[ ! -s "$TRACE" ]
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE")" = "$before" ]
''')

    def test_bad_qdisc_snapshot_blocks_before_external_restore(self):
        self.shell(r'''
make_managed_files; printf changed >"$QDISC_STATE_FILE"
rc=0; (rollback_internal 0) || rc=$?
[ "$rc" != 0 ]
[ -e "$SYSCTL_FILE" ]
if grep -Eq 'guard|source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_competitor_guard_failure_only_records_degraded(self):
        self.shell(r'''
make_managed_files; GUARD_RC=1
rc=0; (rollback_internal 0) || rc=$?
[ "$rc" != 0 ]
[ -e "$SYSCTL_FILE" ]
jq -e '.state=="DEGRADED"' "$STATE_FILE" >/dev/null
if grep -Eq 'source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_tampered_managed_file_blocks_before_external_source_restore(self):
        self.shell(r'''
make_managed_files; printf changed >>"$JOURNAL_FILE"
before="$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$JOURNAL_FILE")"
rc=0; (rollback_internal 0) || rc=$?
[ "$rc" != 0 ]
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$JOURNAL_FILE")" = "$before" ]
if grep -Eq 'source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_source_restore_failure_keeps_dvt_sysctl_and_services(self):
        self.shell(r'''
make_managed_files; RESTORE_RC=1
rc=0; (rollback_internal 0) || rc=$?
[ "$rc" != 0 ]
[ -e "$SYSCTL_FILE" ]
[ -e "$FQ_SERVICE" ]
jq -e '.state=="DEGRADED"' "$STATE_FILE" >/dev/null
if grep -Eq 'kernel:|service:|qdisc-restore|GLOBAL|child-restored' "$TRACE"; then exit 1; fi
''')

    def test_complete_rollback_restores_all_seventeen_before_cleanup_without_global_load(self):
        self.shell(r'''
make_managed_files
jq '. + {"kernel.panic":"99","net.ipv6.conf.all.accept_ra":"0"} | .["vm.swappiness"]="20"' "$RUNTIME" >"$tmp/runtime.next"
command mv "$tmp/runtime.next" "$RUNTIME"
rollback_internal 0
[ ! -e "$STATE_DIR" ]
[ "$(grep -c '^kernel:' "$TRACE")" = 17 ]
if grep -Eq 'GLOBAL|kernel:kernel.panic|kernel:net.ipv6' "$TRACE"; then exit 1; fi
jq -e '.["vm.swappiness"]=="15" and .["kernel.panic"]=="99" and .["net.ipv6.conf.all.accept_ra"]=="0"' "$RUNTIME" >/dev/null
[ "$(grep -n '^source-restore$' "$TRACE" | cut -d: -f1)" -lt "$(grep -n '^service:' "$TRACE" | head -n1 | cut -d: -f1)" ]
''')

    def test_restored_but_global_failure_retains_evidence_and_resumes(self):
        self.shell(r'''
make_managed_files; QDISC_RESTORE_RC=1
rc=0; rollback_internal 0 || rc=$?
[ "$rc" != 0 ]
[ -f "$STATE_DIR/external-sysctl.original" ]
jq -e '.state=="DEGRADED" and .external_sysctl_takeover.phase=="RESTORED"' "$STATE_FILE" >/dev/null
QDISC_RESTORE_RC=0; rollback_internal 0
[ ! -e "$STATE_DIR" ]
''', timeout=120)

    def test_prepared_original_shortcut_transitions_before_cleanup_without_kernel_write(self):
        self.shell(r'''
mutate '.state="PREPARED" | .external_sysctl_takeover.phase="PREPARED"'
QDISC_MATCH=1; ORIGINAL_RC=0; rollback_internal 0
[ ! -e "$STATE_DIR" ]
grep -Fxq source-restore "$TRACE"; grep -Fxq child-restored "$TRACE"
if grep -Eq 'kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_prepared_runtime_mismatch_refuses_without_restoring_or_removing_evidence(self):
        self.shell(r'''
mutate '.state="PREPARED" | .external_sysctl_takeover.phase="PREPARED"'
QDISC_MATCH=1; ORIGINAL_RC=0
jq '.["vm.swappiness"]="80"' "$RUNTIME" >"$tmp/runtime.next"; command mv "$tmp/runtime.next" "$RUNTIME"
before="$(sha256sum "$STATE_FILE" "$RUNTIME" "$STATE_DIR/external-sysctl.original")"
if rollback_internal 0; then exit 99; fi
[ "$(sha256sum "$STATE_FILE" "$RUNTIME" "$STATE_DIR/external-sysctl.original")" = "$before" ]
if grep -Eq 'source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 98; fi
''')

    def test_release_review_degraded_prepared_runtime_drift_preserves_evidence(self):
        self.shell(r'''
mutate '.state="DEGRADED" | .external_sysctl_takeover.phase="PREPARED"'
QDISC_MATCH=1; ORIGINAL_RC=0
jq '.["vm.swappiness"]="17"' "$RUNTIME" >"$tmp/runtime.next"; command mv "$tmp/runtime.next" "$RUNTIME"
before="$(sha256sum "$STATE_FILE" "$RUNTIME" "$STATE_DIR/external-sysctl.original")"
if rollback_internal 0; then exit 99; fi
[ "$(sha256sum "$STATE_FILE" "$RUNTIME" "$STATE_DIR/external-sysctl.original")" = "$before" ]
if grep -Eq 'source-restore|kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 98; fi
''', timeout=150)

    def test_release_review_active_fq_service_blocks_state_cleanup_until_stopped(self):
        self.shell(r'''
make_managed_files
FQ_ACTIVE=1; STOP_FAILS=1
systemctl() {
  printf 'service:%s\n' "$1" >>"$TRACE"
  case "$1" in
    disable) return 78 ;;
    show)
      printf 'LoadState=loaded\n'
      if [ "$FQ_ACTIVE" = 1 ]; then echo ActiveState=active; else echo ActiveState=inactive; fi ;;
    stop) [ "$STOP_FAILS" = 0 ] || return 79; FQ_ACTIVE=0 ;;
  esac
}
if rollback_internal 0; then exit 99; fi
test -f "$STATE_FILE"
test ! -e "$FQ_SERVICE"
ORIGINAL_RC=0; : >"$TRACE"
if rollback_internal 0; then exit 98; fi
test -f "$STATE_FILE"
[ "$FQ_ACTIVE" = 1 ]
grep -Fxq service:stop "$TRACE"
STOP_FAILS=0
rollback_internal 0
test ! -e "$STATE_DIR"
[ "$FQ_ACTIVE" = 0 ]
''', timeout=150)

    def test_release_review_absent_empty_swap_retries_unlink_parent_sync(self):
        self.shell(function('purge_owned_swap') + r'''
SWAP_FILE="${SWAP_FILE}.nested/swapfile"; mkdir "$(dirname "$SWAP_FILE")"
jq --arg path "$SWAP_FILE" '.swap.path=$path | .state="APPLYING"' "$STATE_FILE" >"$tmp/state.next"
command mv "$tmp/state.next" "$STATE_FILE"
: >"$SWAP_FILE"; state_set_swap_created false
QDISC_MATCH=1; ORIGINAL_RC=0
eval "$(declare -f external_sysctl_python | sed '1s/external_sysctl_python/production_external_sysctl_python/')"
SYNC_FAILS=1
external_sysctl_python() {
  if [ "$1" = sync ] && [ "$2" = "$(dirname "$SWAP_FILE")" ]; then
    printf 'swap-parent-sync\n' >>"$TRACE"
    [ "$SYNC_FAILS" = 0 ] || return 78
  fi
  production_external_sysctl_python "$@"
}
if rollback_internal 0; then exit 99; fi
test ! -e "$SWAP_FILE"
test -f "$STATE_FILE"
: >"$TRACE"
if rollback_internal 0; then exit 98; fi
test -f "$STATE_FILE"
grep -Fxq swap-parent-sync "$TRACE"
SYNC_FAILS=0
rollback_internal 0
test ! -e "$STATE_DIR"
''', timeout=150)

    def test_release_review_fq_query_accepts_unloaded_inactive_but_refuses_errors(self):
        for unloaded in (True, False):
            with self.subTest(unloaded=unloaded):
                self.shell(r'''
mutate '.state="DEGRADED" | .external_sysctl_takeover.phase="RESTORED"'
QDISC_MATCH=1; ORIGINAL_RC=0
systemctl() {
  printf 'service:%s\n' "$1" >>"$TRACE"
  if [ "$1" = show ]; then
''' + (r'''
    printf 'LoadState=not-found\nActiveState=inactive\n'; return 4
''' if unloaded else r'''
    return 1
''') + r'''
  fi
}
''' + (r'''
rollback_internal 0
test ! -e "$STATE_DIR"
''' if unloaded else r'''
if rollback_internal 0; then exit 99; fi
test -f "$STATE_FILE"
if grep -Fxq service:stop "$TRACE"; then exit 98; fi
'''), timeout=150)

    def test_restored_shortcut_reloads_services_and_preserves_state_on_failure(self):
        self.shell(r'''
mutate '.state="DEGRADED" | .external_sysctl_takeover.phase="RESTORED"'
QDISC_MATCH=1; ORIGINAL_RC=0
systemctl() {
  printf 'service:%s\n' "$1" >>"$TRACE"
  if [ "$1" = show ]; then printf 'LoadState=loaded\nActiveState=inactive\n'; fi
  [ "$1" != try-restart ]
}
if rollback_internal 0; then exit 99; fi
test -f "$STATE_FILE"
grep -Fxq service:daemon-reload "$TRACE"
grep -Fxq service:try-restart "$TRACE"
systemctl() {
  printf 'service:%s\n' "$1" >>"$TRACE"
  if [ "$1" = show ]; then printf 'LoadState=loaded\nActiveState=inactive\n'; fi
}
: >"$TRACE"
rollback_internal 0
test ! -e "$STATE_DIR"
grep -Fxq service:daemon-reload "$TRACE"
grep -Fxq service:try-restart "$TRACE"
''')

    def test_unknown_cleanup_material_preserves_all_remaining_evidence(self):
        self.shell(r'''
mutate '.state="ROLLBACK_PENDING" | .external_sysctl_takeover.phase="RESTORED" | .rollback_cleanup_ready=true'
printf unknown >"$STATE_DIR/unknown-recovery-material"
before="$(sha256sum "$STATE_FILE" "$STATE_DIR/external-sysctl.original" "$STATE_DIR/unknown-recovery-material")"
rc=0; rollback_internal 0 || rc=$?
[ "$rc" != 0 ]
[ "$(sha256sum "$STATE_FILE" "$STATE_DIR/external-sysctl.original" "$STATE_DIR/unknown-recovery-material")" = "$before" ]
[ ! -s "$TRACE" ]
''')

    def test_old_state_only_allows_readonly_preflight_validation(self):
        self.shell(r'''
mutate '.script_version="0.3.1" | del(.external_sysctl_takeover)'
before="$(sha256sum "$STATE_FILE")"
UPDATE_PREFLIGHT=1; state_file_is_valid
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
UPDATE_PREFLIGHT=0
rc=0; (rollback_internal 0) || rc=$?
[ "$rc" = 4 ]
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
[ ! -s "$TRACE" ]
''')

    def test_update_preflight_environment_cannot_reach_write_dispatch(self):
        self.shell(r'''
need_root() { printf root-reached >>"$TRACE"; }
acquire_lock() { printf lock-reached >>"$TRACE"; }
UPDATE_PREFLIGHT=1
for action in apply rollback verify reconfigure recover; do
  rc=0; (main "$action") || rc=$?
  [ "$rc" = 2 ]
[ ! -s "$TRACE" ]
done
''')

    def test_pending_missing_swap_reconciles_before_degraded_shortcut(self):
        self.shell(r'''
mutate '.state="APPLYING" | .external_sysctl_takeover.phase="PREPARED"'
external_sysctl_register_swap
jq -e '.swap.creation_pending==true and .swap.size_mib==1024' "$STATE_FILE" >/dev/null
mutate '.state="DEGRADED"'
QDISC_MATCH=1; ORIGINAL_RC=0; : >"$TRACE"
rollback_internal 0
[ ! -e "$STATE_DIR" ]
[ ! -e "$SWAP_FILE" ]
if grep -Eq 'kernel:|service:|qdisc-restore|GLOBAL' "$TRACE"; then exit 1; fi
''')

    def test_pending_swap_comments_and_longer_paths_do_not_block_reconciliation(self):
        self.shell(r'''
mutate '.state="APPLYING"'; external_sysctl_register_swap
printf '# %s none swap sw 0 0\n%s-old none swap sw 0 0\n' "$SWAP_FILE" "$SWAP_FILE" >"$FSTAB_FILE"
printf 'UUID=root / ext4 defaults 0 1 # %s\n' "$SWAP_FILE" >>"$FSTAB_FILE"
external_sysctl_reconcile_swap
jq -e '.swap.creation_pending==false' "$STATE_FILE" >/dev/null
''')

    def test_pending_swap_active_fstab_entry_blocks_reconciliation(self):
        for entry in ('%s none swap sw 0 0', '%s /mnt ext4 defaults 0 0',
                      '/source %s none bind 0 0', '%s'):
            with self.subTest(entry=entry):
                self.shell(r'''
mutate '.state="APPLYING"'; external_sysctl_register_swap
''' + "printf '  " + entry + r'''\n' "$SWAP_FILE" >"$FSTAB_FILE"
before="$(sha256sum "$STATE_FILE")"
if external_sysctl_reconcile_swap; then exit 99; fi
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
''')

    def test_swap_state_failures_remove_only_own_unpublished_candidate(self):
        for operation in ('external_sysctl_register_swap', 'external_sysctl_reconcile_swap'):
            for failure in ('jq', 'commit', 'published'):
                with self.subTest(operation=operation, failure=failure):
                    self.shell(r'''
mutate '.state="APPLYING" | .swap.creation_pending=true'
printf retain >"$STATE_FILE.tmp.foreign"
before="$(sha256sum "$STATE_FILE")"
''' + (r'''
jq() {
  case "$*" in *'.swap.creation_pending=false'* | *'.swap.creation_pending=true | .swap.size_mib='*) return 73 ;; esac
  command jq "$@" | tr -d '\r'
}
''' if failure == 'jq' else r'''
atomic_json_commit() { return 74; }
''' if failure == 'commit' else r'''
atomic_json_commit() { command mv "$2" "$1"; return 75; }
''') + '\nif ' + operation + r'''; then exit 99; fi
for candidate in "$STATE_FILE".tmp.*; do [ "$candidate" = "$STATE_FILE.tmp.foreign" ]; done
[ "$(cat "$STATE_FILE.tmp.foreign")" = retain ]
''' + (r'''
[ "$(sha256sum "$STATE_FILE")" != "$before" ]
''' if failure == 'published' else r'''
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
'''))

    def test_restored_shortcut_repeats_managed_directory_sync_before_state_cleanup(self):
        self.shell(r'''
mutate '.state="DEGRADED"'
QDISC_MATCH=1; ORIGINAL_RC=0
eval "$(declare -f external_sysctl_python | sed '1s/external_sysctl_python/production_external_sysctl_python/')"
external_sysctl_python() {
  if [ "$1" = sync ] && [ "$2" = "$(dirname "$SYSCTL_FILE")" ]; then
    printf 'managed-sync-failed\n' >>"$TRACE"; return 78
  fi
  production_external_sysctl_python "$@"
}
if rollback_internal 0; then exit 99; fi
test -f "$STATE_FILE"
grep -Fxq managed-sync-failed "$TRACE"
''')

    def test_managed_candidate_sync_failure_cleans_exact_temporary_file(self):
        self.shell(function('write_managed_file') + r'''
chown() { :; }
mutate '.state="RECONFIGURING"'
external_sysctl_python() { [ "$1" != sync ]; }
printf retain >"$SYSCTL_FILE.tmp.foreign"
if write_managed_file "$SYSCTL_FILE" 0644 <<<candidate; then exit 99; fi
test ! -e "$SYSCTL_FILE"
for candidate in "$SYSCTL_FILE".tmp.*; do [ "$candidate" = "$SYSCTL_FILE.tmp.foreign" ]; done
''')

    def test_pending_unregistered_empty_swap_preserves_external_inode_without_claiming(self):
        self.shell(r'''
mutate '.state="APPLYING"'; external_sysctl_register_swap
: >"$SWAP_FILE"; : >"$TRACE"
before="$(sha256sum "$STATE_FILE")"; inode="$(stat -c '%i' "$SWAP_FILE")"
if external_sysctl_reconcile_swap; then exit 99; fi
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
[ "$(stat -c '%i' "$SWAP_FILE")" = "$inode" ]
[ -f "$SWAP_FILE" ]
[ ! -s "$SWAP_FILE" ]
if grep -Eq 'kernel:|service:|qdisc-restore|GLOBAL|swap-purge|commit' "$TRACE"; then exit 98; fi
''')

    def test_registered_uninitialized_swap_is_purged_but_initialized_swap_is_retained(self):
        for initialized in (False, True):
            with self.subTest(initialized=initialized):
                self.shell(function('purge_owned_swap') + r'''
mutate '.state="APPLYING"'
: >"$SWAP_FILE"; state_set_swap_created false
''' + (r'''
printf initialized >"$SWAP_FILE"
''' if initialized else '') + r'''
rollback_internal 0
''' + (r'''
[ "$(state_get '.state')" = SWAP_RETAINED ]
test -s "$SWAP_FILE"
''' if initialized else r'''
test ! -e "$SWAP_FILE"
test ! -e "$STATE_DIR"
'''))

    def test_takeover_full_rollback_journald_failure_retains_retry_evidence(self):
        self.shell(r'''
make_managed_files
systemctl() {
  printf 'service:%s\n' "$1" >>"$TRACE"
  if [ "$1" = show ]; then printf 'LoadState=loaded\nActiveState=inactive\n'; fi
  [ "$1" != try-restart ]
}
if rollback_internal 0; then exit 99; fi
test -f "$STATE_FILE"
jq -e '.state=="DEGRADED"' "$STATE_FILE" >/dev/null
''')

    def test_forced_purge_cannot_bypass_uninitialized_swap_reference_refusal(self):
        self.shell(function('purge_owned_swap') + r'''
mutate '.state="APPLYING"'
: >"$SWAP_FILE"; state_set_swap_created false
printf '%s /mnt ext4 defaults 0 0\n' "$SWAP_FILE" >"$FSTAB_FILE"
before="$(sha256sum "$SWAP_FILE" "$FSTAB_FILE")"; inode="$(stat -c '%i' "$SWAP_FILE")"
if rollback_internal 1; then exit 99; fi
test -f "$SWAP_FILE"
[ "$(sha256sum "$SWAP_FILE" "$FSTAB_FILE")" = "$before" ]
[ "$(stat -c '%i' "$SWAP_FILE")" = "$inode" ]
jq -e '.state=="DEGRADED"' "$STATE_FILE" >/dev/null
''', timeout=90)

    def test_pending_unknown_nonempty_swap_is_preserved(self):
        self.shell(r'''
mutate '.state="APPLYING"'; external_sysctl_register_swap
printf unknown >"$SWAP_FILE"; : >"$TRACE"
before="$(sha256sum "$STATE_FILE" "$SWAP_FILE")"
rc=0; external_sysctl_reconcile_swap || rc=$?
[ "$rc" != 0 ]
[ "$(sha256sum "$STATE_FILE" "$SWAP_FILE")" = "$before" ]
[ ! -s "$TRACE" ]
''')

    def test_pending_swap_does_not_assume_fstab_query_error_means_no_reference(self):
        self.shell(r'''
mutate '.state="APPLYING"'; external_sysctl_register_swap
command rm "$FSTAB_FILE"; : >"$TRACE"; before="$(sha256sum "$STATE_FILE")"
rc=0; external_sysctl_reconcile_swap || rc=$?
[ "$rc" != 0 ]
[ "$(sha256sum "$STATE_FILE")" = "$before" ]
[ ! -s "$TRACE" ]
''')

    def reconfigure_fixture(self):
        return '\n'.join(function(name) for name in RECONFIGURE_FUNCTIONS) + r'''
RECONFIGURE_STATE_BACKUP="$STATE_DIR/reconfigure-state.previous.json"
RECONFIGURE_SYSCTL_BACKUP="$STATE_DIR/reconfigure-sysctl.previous.conf"
RECONFIGURE_FAILURE_EVIDENCE="$STATE_DIR/reconfigure-last-failure.json"
MIN_BUF_MAX=1; MAX_BUF_MAX=1073741824
BUFFER_TARGET_NUMERATOR=5; BUFFER_TARGET_DENOMINATOR=4
PROFILE_LABEL=fixture
chown() { :; }
install() {
  local -a operands=("$@")
  local length="${#operands[@]}"
  command cp "${operands[$((length-2))]}" "${operands[$((length-1))]}"
  command chmod 0600 "${operands[$((length-1))]}"
}
stat() {
  if [ "$1" = -c ]; then
    case "$2" in
      %u) echo 0; return;; %a) echo 600; return;;
      %u:%g:%a:%h)
        if [ "$3" = "$SYSCTL_FILE" ]; then echo 0:0:644:1; else echo 0:0:600:1; fi
        return;;
    esac
  fi
  command stat "$@"
}
make_managed_files
mutate '.network={port_speed_mbps:500,target_rtt_ms:200,buffer_target_numerator:5,buffer_target_denominator:4,buffer_max_bytes:16777216,buffer_mode:"auto"}'
target='{"port_speed_mbps":600,"target_rtt_ms":200,"buffer_target_numerator":5,"buffer_target_denominator":4,"buffer_max_bytes":18874368,"buffer_mode":"auto"}'
verify_settings() { external_sysctl_python guard "$STATE_FILE"; }
sysctl() { [ "$1" = -p ] || return 98; printf 'KERNEL-BATCH-WRITE\n' >>"$TRACE"; }
'''

    def test_reconfigure_recovery_guard_rejects_before_file_or_kernel_write(self):
        self.shell(self.reconfigure_fixture() + r'''
prepare_reconfigure_backups
begin_reconfigure_transaction "$target" true
reconfigure_backups_are_valid
GUARD_RC=91
eval "$(declare -f restore_reconfigure_sysctl_backup | sed '1s/restore_reconfigure_sysctl_backup/production_restore_reconfigure_sysctl_backup/')"
restore_reconfigure_sysctl_backup() {
  printf 'FILE-RESTORE\n' >>"$TRACE"
  production_restore_reconfigure_sysctl_backup
}
before="$(sha256sum "$SYSCTL_FILE" "$RECONFIGURE_SYSCTL_BACKUP" "$STATE_DIR/external-sysctl.original")"
: >"$TRACE"
rc=0; recover_incomplete_reconfigure || rc=$?
[ "$rc" != 0 ]
[ "$(sha256sum "$SYSCTL_FILE" "$RECONFIGURE_SYSCTL_BACKUP" "$STATE_DIR/external-sysctl.original")" = "$before" ]
grep -Fxq guard "$TRACE"
if grep -Eq 'FILE-RESTORE|KERNEL-BATCH-WRITE|kernel:|service:|qdisc-restore|source-restore' "$TRACE"; then exit 1; fi
''', timeout=90)

    def test_reconfigure_published_begin_error_preserves_backups_and_can_recover(self):
        self.shell(self.reconfigure_fixture() + r'''
cp "$STATE_FILE" "$tmp/original-state"
ensure_required_tools() { :; }; check_supported_os() { :; }; check_resource_profile() { :; }
sysctl_profile_matches_network() { :; }
PORT_SPEED_MBPS_INPUT=600; BUFFER_TARGET_RTT_MS_INPUT=''; BUF_MAX_ENV_WAS_SET=''
validate_inputs() {
  PORT_SPEED_MBPS="$PORT_SPEED_MBPS_INPUT"; BUFFER_TARGET_RTT_MS=200; BUF_MAX_MODE=auto
  if [ "$PORT_SPEED_MBPS" = 500 ]; then BUF_MAX=16777216; else BUF_MAX=18874368; fi
}
atomic_json_commit() {
  command mv "$2" "$1"
  # 正好模拟 rename 已发布、父目录 fsync 报错；旧 VERIFIED 恢复提交仍成功。
  if jq -e '.state=="RECONFIGURING"' "$1" >/dev/null; then return 1; fi
}
rc=0; (reconfigure_port_settings) || rc=$?
[ "$rc" = 4 ]
jq -e '.state=="RECONFIGURING"' "$STATE_FILE" >/dev/null
test -s "$RECONFIGURE_STATE_BACKUP"; test -s "$RECONFIGURE_SYSCTL_BACKUP"
reconfigure_backups_are_valid
recover_incomplete_reconfigure
cmp "$STATE_FILE" "$tmp/original-state"
test ! -e "$RECONFIGURE_STATE_BACKUP"; test ! -e "$RECONFIGURE_SYSCTL_BACKUP"
''', timeout=120)

    def test_reconfigure_final_publish_sync_error_can_be_confirmed_without_rewriting(self):
        self.shell(self.reconfigure_fixture() + '\n' + function('update_reconfigure_candidate_state') +
                   '\n' + function('finalize_reconfigure_state') +
                   '\n' + function('reconfigure_failure_handler') + r'''
prepare_reconfigure_backups
begin_reconfigure_transaction "$target" true
PORT_SPEED_MBPS=600; BUFFER_TARGET_RTT_MS=200; BUF_MAX=18874368
render_sysctl_profile >"$SYSCTL_FILE"
update_reconfigure_candidate_state
eval "$(declare -f external_sysctl_python | sed '1s/external_sysctl_python/production_external_sysctl_python/')"
external_sysctl_python() {
  if [ "$1" = commit ]; then
    "$DVT_TEST_PYTHON" "$ADAPTER" "$REPO" commit-post-rename-error "$2" "$3"
  else production_external_sysctl_python "$@"; fi
}
if finalize_reconfigure_state; then exit 99; fi
jq -e '.state=="VERIFIED" and .reconfigure==null' "$STATE_FILE" >/dev/null
validate_inputs() { PORT_SPEED_MBPS=600; BUFFER_TARGET_RTT_MS=200; BUF_MAX=18874368; BUF_MAX_MODE=auto; }
sysctl_profile_matches_network() { [ "$1:$2:$3" = 600:200:18874368 ]; }
before="$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")"
external_sysctl_python() {
  if [ "$1" = sync ]; then printf 'SYNC-FAILED\n' >>"$TRACE"; return 78; fi
  production_external_sysctl_python "$@"
}
if recover_incomplete_reconfigure; then exit 99; fi
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")" = "$before" ]
grep -Fxq SYNC-FAILED "$TRACE"
external_sysctl_python() { production_external_sysctl_python "$@"; }
: >"$TRACE"
recover_incomplete_reconfigure
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")" = "$before" ]
grep -Fxq "sync:$STATE_FILE $STATE_DIR" "$TRACE"
if grep -Eq 'commit|KERNEL|source-restore|FILE-RESTORE' "$TRACE"; then exit 1; fi
rc=0; (RECONFIGURE_ACTIVE=1; reconfigure_failure_handler 4) >"$tmp/automatic.out" 2>&1 || rc=$?
[ "$rc" = 4 ]
grep -Fq '已确认当前 VERIFIED 提交' "$tmp/automatic.out"
if grep -Fq '已自动恢复到重配置前' "$tmp/automatic.out"; then exit 1; fi
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")" = "$before" ]
GUARD_RC=91; : >"$TRACE"
if recover_incomplete_reconfigure; then exit 99; fi
if grep -q '^sync:' "$TRACE"; then exit 1; fi
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")" = "$before" ]
''', timeout=120)

    def test_reconfigure_old_state_postrename_sync_failure_preserves_verified_for_retry(self):
        self.shell(self.reconfigure_fixture() + r'''
prepare_reconfigure_backups
begin_reconfigure_transaction "$target" true
eval "$(declare -f external_sysctl_python | sed '1s/external_sysctl_python/production_external_sysctl_python/')"
external_sysctl_python() {
  if [ "$1" = commit ] && jq -e '.state=="VERIFIED" and .reconfigure==null' "$2" >/dev/null; then
    "$DVT_TEST_PYTHON" "$ADAPTER" "$REPO" commit-post-rename-error "$2" "$3"
  else production_external_sysctl_python "$@"; fi
}
if recover_incomplete_reconfigure; then exit 99; fi
cmp "$STATE_FILE" "$RECONFIGURE_STATE_BACKUP"
jq -e '.state=="VERIFIED" and .reconfigure==null' "$STATE_FILE" >/dev/null
test -f "$RECONFIGURE_SYSCTL_BACKUP"
external_sysctl_python() { production_external_sysctl_python "$@"; }
validate_inputs() { PORT_SPEED_MBPS=500; BUFFER_TARGET_RTT_MS=200; BUF_MAX=16777216; BUF_MAX_MODE=auto; }
sysctl_profile_matches_network() { [ "$1:$2:$3" = 500:200:16777216 ]; }
before="$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")"
recover_incomplete_reconfigure
[ "$(sha256sum "$STATE_FILE" "$SYSCTL_FILE" "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP")" = "$before" ]
''', timeout=120)

    def test_reconfigure_old_state_prepublication_failure_preserves_transaction_for_retry(self):
        self.shell(self.reconfigure_fixture() + r'''
prepare_reconfigure_backups
begin_reconfigure_transaction "$target" true
eval "$(declare -f atomic_json_commit | sed '1s/atomic_json_commit/production_atomic_json_commit/')"
atomic_json_commit() {
  if jq -e '.state=="VERIFIED" and .reconfigure==null' "$2" >/dev/null; then return 78; fi
  production_atomic_json_commit "$@"
}
if recover_incomplete_reconfigure; then exit 99; fi
jq -e '.state=="DEGRADED" and (.reconfigure | type=="object")' "$STATE_FILE" >/dev/null
reconfigure_backups_are_valid
atomic_json_commit() { production_atomic_json_commit "$@"; }
recover_incomplete_reconfigure
jq -e '.state=="VERIFIED" and .reconfigure==null' "$STATE_FILE" >/dev/null
''', timeout=120)

    def test_reconfigure_guard_accepts_old_and_exact_target_but_rejects_unknown_bytes(self):
        self.shell(self.reconfigure_fixture() + r'''
prepare_reconfigure_backups
begin_reconfigure_transaction "$target" true
reconfigure_external_guard
PORT_SPEED_MBPS=600; BUFFER_TARGET_RTT_MS=200; BUF_MAX=18874368
render_sysctl_profile >"$SYSCTL_FILE"
# 模拟 candidate 发布后、其hash尚未登记便中断，必须按已登记target精确识别。
jq -e '.reconfigure.candidate_sysctl_sha256==null' "$STATE_FILE" >/dev/null
reconfigure_external_guard
printf '# unrelated external edit\n' >>"$SYSCTL_FILE"
before="$(sha256sum "$SYSCTL_FILE")"
rc=0; reconfigure_external_guard || rc=$?
[ "$rc" != 0 ]
[ "$(sha256sum "$SYSCTL_FILE")" = "$before" ]
''', timeout=90)

    def test_reconfigure_backup_and_restore_sync_precede_publish(self):
        self.shell(self.reconfigure_fixture() + r'''
: >"$TRACE"
prepare_reconfigure_backups
grep -Fxq "sync:$RECONFIGURE_STATE_BACKUP $RECONFIGURE_SYSCTL_BACKUP $STATE_DIR" "$TRACE"
begin_reconfigure_transaction "$target" true
[ "$(grep -n '^sync:' "$TRACE" | head -n1 | cut -d: -f1)" -lt "$(grep -n '^commit$' "$TRACE" | head -n1 | cut -d: -f1)" ]
mv() { printf 'PUBLISH:%s\n' "${@: -1}" >>"$TRACE"; command mv "$@"; }
: >"$TRACE"
restore_reconfigure_sysctl_backup
[ "$(head -n1 "$TRACE")" != "PUBLISH:$SYSCTL_FILE" ]
grep -Fxq "PUBLISH:$SYSCTL_FILE" "$TRACE"
tail -n1 "$TRACE" | grep -Fxq "sync:$SYSCTL_FILE $(dirname "$SYSCTL_FILE")"
''', timeout=90)

    def test_empty_legacy_recovery_rejects_external_original_backup(self):
        self.shell(function('recover_empty_legacy_state') + r'''
ALLOW_EMPTY_STATE_RECOVERY=1
: >"$STATE_FILE"
QDISC_MATCH=1
systemctl() { [ "$1" != is-active ]; }
before="$(sha256sum "$STATE_FILE" "$STATE_DIR/external-sysctl.original" "$QDISC_STATE_FILE")"
rc=0; (recover_empty_legacy_state) || rc=$?
[ "$rc" = 4 ]
[ "$(sha256sum "$STATE_FILE" "$STATE_DIR/external-sysctl.original" "$QDISC_STATE_FILE")" = "$before" ]
test -d "$STATE_DIR"
''')

    def test_empty_legacy_recovery_keeps_genuine_old_positive_case(self):
        self.shell(function('recover_empty_legacy_state') + r'''
ALLOW_EMPTY_STATE_RECOVERY=1
command rm "$STATE_DIR/external-sysctl.original"
: >"$STATE_FILE"
QDISC_MATCH=1
systemctl() { [ "$1" != is-active ]; }
recover_empty_legacy_state
test ! -e "$STATE_DIR"
count=0
for path in "$STATE_DIR".recovered-*; do
  test -d "$path"; test -f "$path/state.json"; test -f "$path/qdisc-original.json"
  count=$((count+1))
done
[ "$count" = 1 ]
''')


if __name__ == '__main__':
    unittest.main()
