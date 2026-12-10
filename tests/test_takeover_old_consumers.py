"""固定旧消费者对新 schema-4 版本的拒绝；不执行系统恢复或修改旧制品。"""
import importlib.util
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
VERSION = re.search(r"^TOOL_VERSION='([^']+)'", (ROOT / 'dvt-migrate.sh').read_text(encoding='utf-8'), re.M)[1]


def function(source, name):
    return re.search(r'^' + name + r'\(\) \{.*?^\}', source, re.M | re.S)[0]


@unittest.skipUnless(shutil.which('bash') and shutil.which('jq'), 'requires Bash and jq')
class OldShellConsumers(unittest.TestCase):
    def shell(self, body):
        result = subprocess.run(['bash'], cwd=ROOT, input=(
            'set -Eeuo pipefail\n'
            'jq() { command jq "$@" | tr -d "\\r"; }\n' + body).encode(),
            capture_output=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr.decode(errors='replace'))

    def test_actual_fixed_profiles_reject_new_version_with_or_without_extension(self):
        for tag in ('v0.2.0-rc.4', 'v0.2.0-rc.5', 'v0.3.0-rc.2', 'v0.3.0', 'v0.3.1-rc.1', 'v0.3.1', 'v0.3.2-rc.1', 'v0.3.2'):
            with self.subTest(tag=tag):
                self.check_fixed_profile(tag)

    def check_fixed_profile(self, tag):
        if not shutil.which('git'):
            self.skipTest('requires local fixed release tags')
        env = dict(os.environ, GIT_CONFIG_COUNT='0')
        old = subprocess.run(['git', 'show', tag + ':debian13-1c1g-vps-tuning.sh'],
                             cwd=ROOT, env=env, capture_output=True)
        if old.returncode:
            self.skipTest('local fixed ' + tag + ' asset unavailable; do not fetch implicitly')
        manifest = subprocess.run(['git', 'show', tag + ':SHA256SUMS'],
                                  cwd=ROOT, env=env, capture_output=True)
        self.assertEqual(manifest.returncode, 0, 'fixed tag manifest unavailable: ' + tag)
        pins = json.loads((ROOT / 'tests/migration-sources.json').read_text())
        self.assertEqual(hashlib.sha256(manifest.stdout).hexdigest(), pins[tag[1:]]['SHA256SUMS'],
                         'fixed tag manifest differs from approved source pin: ' + tag)
        entries = [line.split()[0] for line in manifest.stdout.decode().splitlines()
                   if len(line.split()) == 2 and line.split()[1].lstrip('*') == 'debian13-1c1g-vps-tuning.sh']
        self.assertEqual(len(entries), 1, 'fixed tag manifest entry must be unique: ' + tag)
        self.assertEqual(hashlib.sha256(old.stdout).hexdigest(), entries[0], 'fixed profile differs from tag manifest: ' + tag)
        source = old.stdout.decode()
        self.assertIn("SCRIPT_VERSION='" + tag[1:] + "'", source)
        self.shell('OLD_VERSION=' + tag[1:] + '\nCANDIDATE_VERSION=' + VERSION + '\n' + '\n'.join(function(source, name) for name in (
            'state_file_path_is_valid', 'validate_state_file', 'rollback_internal')) + r'''
temp="$(mktemp -d)"; trap 'rm -rf -- "$temp"' EXIT
STATE_DIR="$temp"; SYSCTL_SCAN_ROOT=/etc
STATE_SCHEMA_VERSION=4; LEGACY_STATE_SCHEMA_VERSION=3; UPDATE_PREFLIGHT=0
SCRIPT_VERSION="$OLD_VERSION"; PROFILE_ID=debian13-1c1g
EXIT_CONFLICT=4
error() { :; }; die() { exit "$1"; }
state_exists() { [ -f "$STATE_FILE" ]; }
state_file_is_valid() { state_file_path_is_valid "$STATE_FILE"; }
state_get() { touch "$temp/past-version-gate"; return 1; }
stat() { if [ "$2" = %u ]; then echo 0; else command stat "$@"; fi; }
jq -n --arg version "$OLD_VERSION" --arg source /etc/sysctl.conf --arg backup "$STATE_DIR/provider-sysctl.conf.original" '{schema_version:4,script_version:$version,profile:{id:"debian13-1c1g"},state:"VERIFIED",network:{},original_sysctls:{},qdisc:{file:"qdisc-original.json",sha256:("a"*64)},swap:{},managed_files:[],timestamps:{},provider_sysctl_transfer:{required:false,source_path:$source,backup_path:$backup,keys:[],state:"NOT_REQUIRED",original_sha256:null,backup_sha256:null,transferred_sha256:null,original_uid:null,original_gid:null,original_mode:null}}' >"$temp/old.json"
if [ "$OLD_VERSION" = 0.3.2-rc.1 ] || [ "$OLD_VERSION" = 0.3.2 ]; then
  jq '.external_sysctl_takeover=null' "$temp/old.json" >"$temp/next.json"; mv "$temp/next.json" "$temp/old.json"
fi
state_file_path_is_valid "$temp/old.json"
for extension in null '{"format_version":1,"phase":"TRANSFERRED"}'; do
  jq --arg version "$CANDIDATE_VERSION" --argjson extension "$extension" '.script_version=$version | .external_sysctl_takeover=$extension' "$temp/old.json" >"$temp/new.json"
  before="$(sha256sum "$temp/new.json")"
  if state_file_path_is_valid "$temp/new.json"; then exit 20; fi
  STATE_FILE="$temp/new.json"
  rc=0; (rollback_internal 0) || rc=$?
  [ "$rc" = 4 ]
  [ ! -e "$temp/past-version-gate" ]
  [ "$(sha256sum "$temp/new.json")" = "$before" ]
done
UPDATE_PREFLIGHT=1
if state_file_path_is_valid "$temp/new.json"; then exit 21; fi
''')

    def test_fixed_htb_baseline_rejects_candidate_before_runtime_reads(self):
        source = (ROOT / 'experiments/htb-aggregate/htb-aggregate-experiment.sh').read_text(encoding='utf-8')
        self.shell('CANDIDATE_VERSION=' + VERSION + '\n' + function(source, 'verify_managed_host_baseline') + r'''
temp="$(mktemp -d)"; trap 'rm -rf -- "$temp"' EXIT
MANAGED_STATE_FILE="$temp/state.json"
EXPECTED_MANAGED_STATE_SCHEMA=4; EXPECTED_TUNING_VERSION=0.1.0-rc.19; EXPECTED_PORT_MBIT=200
jq -n --arg version "$CANDIDATE_VERSION" '{schema_version:4,state:"VERIFIED",script_version:$version,profile:{id:"debian13-1c1g"},network:{port_speed_mbps:200},external_sysctl_takeover:null}' >"$MANAGED_STATE_FILE"
die() { exit 2; }
normalized_sysctl() { touch "$temp/runtime-read"; echo bbr; }
before="$(sha256sum "$MANAGED_STATE_FILE")"
rc=0; (verify_managed_host_baseline) || rc=$?
[ "$rc" = 2 ]
[ ! -e "$temp/runtime-read" ]
[ "$(sha256sum "$MANAGED_STATE_FILE")" = "$before" ]
''')


class OldTCPBaselineConsumer(unittest.TestCase):
    def test_fixed_historical_version_whitelist_rejects_candidate(self):
        spec = importlib.util.spec_from_file_location('takeover_tcp_recovery', ROOT / 'tools/recover_tcp_baseline.py')
        recovery = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(recovery)
        binding = {'script_version': VERSION, 'schema_version': 4}
        guard = {}
        plan = {'schema_version': 1, 'approved': True, 'host_id': 'VPS-01',
                'target_version': recovery.VERSION, 'binding': binding,
                'guard_sha256': recovery.sha(recovery.encode(guard))}
        with self.assertRaisesRegex(recovery.Refused, '来源版本'):
            recovery.validate_plan(plan, {'state': 'VERIFIED'}, binding, guard)


if __name__ == '__main__':
    unittest.main()
