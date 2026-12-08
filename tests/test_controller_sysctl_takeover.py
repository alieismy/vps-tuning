"""接管控制器协议与授权隔离；只执行真实 Bash 函数和本地 fixture。"""
from pathlib import Path
import hashlib
import json
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
CONTROLLER = ROOT / 'debian-vps-tuning.sh'
BASH = shutil.which('bash')
VERSION = re.search(r"^CONTROLLER_VERSION='([^']+)'", CONTROLLER.read_text(encoding='utf-8'), re.M)[1]
BASELINE = {'path': '/usr/lib/sysctl.d/50-default.conf', 'key': 'net.core.default_qdisc',
            'value': 'fq_codel', 'package': 'linux-sysctl-defaults', 'action': 'preserve'}


def functions(*names):
    source = CONTROLLER.read_text(encoding='utf-8')
    return '\n'.join(re.search(r'^' + name + r'\(\) \{.*?^\}', source, re.M | re.S)[0]
                     for name in names)


def envelope():
    plan = {
        'plan_version': 1,
        'target': {'script_version': VERSION, 'script_sha256': 'a' * 64,
                   'os_id': 'debian', 'os_version': '13', 'profile_id': 'debian13-1c1g',
                   'boot_id': 'fixture-boot'},
        'source': {'path': '/etc/sysctl.d/vendor.conf', 'sha256': 'b' * 64,
                   'metadata': {'uid': 0, 'gid': 0, 'mode': '644', 'size': 100,
                                'device': 1, 'inode': 2}, 'transferred_sha256': 'c' * 64},
        'inventory_sha256': 'd' * 64,
        'distribution_baselines': [],
        'keys': [{'key': 'vm.swappiness', 'line_number': 3, 'persisted_value': '15',
                  'runtime_value': '60', 'target_value': '20'}],
        'apply_intent': {'port_mbps': 500, 'target_rtt_ms': 100, 'buffer_mode': 'auto',
                         'buffer_max_bytes': 33554432, 'swap_enabled': False,
                         'swap_mib': None, 'proxy_units': ['x-ui.service'], 'proxy_units_explicit': False,
                         'require_proxy_service': False},
        'source_attestation': 'operator-attested-static',
    }
    digest = hashlib.sha256(json.dumps(plan, sort_keys=True, separators=(',', ':'),
                                      ensure_ascii=False).encode()).hexdigest()
    return {'plan': plan, 'sha256': digest}


@unittest.skipUnless(BASH, 'requires Bash')
class ControllerSysctlTakeover(unittest.TestCase):
    def shell(self, body, expected=0):
        prefix = r'''set -Eeuo pipefail
export MSYS2_ARG_CONV_EXCL='*'
EXIT_USAGE=2 EXIT_CONFLICT=4
ACTION='' ACTION_ARGS=() ACTION_FROM_MENU=0
CLI_PORT_SPEED_MBPS='' CLI_UPDATE_TAG=''
CLI_SYSCTL_TAKEOVER_PATH='' CLI_SYSCTL_TAKEOVER_ACCEPT=''
SYSCTL_TAKEOVER_PATH_SEEN=0 SYSCTL_TAKEOVER_ACCEPT_SEEN=0
DISPATCH_NOTE='' STATE_PROFILE='' UI_STYLED=0
die() { local code="$1"; shift; printf '%s\n' "$*" >&2; exit "$code"; }
error() { printf '%s\n' "$*" >&2; }
info() { printf '%s\n' "$*"; }
need_command() { command -v "$1" >/dev/null; }
takeover_boot_id() { printf 'fixture-boot\n'; }
'''
        prefix += 'python3() { ' + shlex.quote(sys.executable.replace('\\', '/')) + ' "$@"; }\n'
        result = subprocess.run([BASH, '--noprofile', '--norc'],
                                input=(prefix + body).encode(), cwd=ROOT, capture_output=True)
        self.assertEqual(result.returncode, expected,
                         result.stdout.decode(errors='replace') + result.stderr.decode(errors='replace'))
        return result.stdout.decode().replace('\r\n', '\n')

    def parse(self, arguments, expected=0):
        body = functions('parse_arguments', 'validate_takeover_options')
        body += '\nparse_arguments ' + shlex.join(arguments) + '\nvalidate_takeover_options\n'
        return self.shell(body, expected)

    def validate(self, payload, expected=0, selected_path='/etc/sysctl.d/vendor.conf'):
        value = payload if isinstance(payload, str) else 'DVT_SYSCTL_TAKEOVER_PLAN_V1=' + json.dumps(payload)
        body = functions('validate_takeover_plan_output')
        body += f"\nCONTROLLER_VERSION={shlex.quote(VERSION)} DETECTED_PROFILE=debian13-1c1g PROFILE_SHA256={'a' * 64}\n"
        body += 'CLI_SYSCTL_TAKEOVER_PATH=' + shlex.quote(selected_path) + ' PORT_SPEED_MBPS_SELECTED=500\n'
        body += "printf '%s\\n' " + shlex.quote(value) + ' | validate_takeover_plan_output\n'
        return self.shell(body, expected)

    def test_valid_plan_digest(self):
        item = envelope()
        self.assertEqual(self.validate(item).strip(), item['sha256'])

    def test_literal_unicode_line_separator_is_not_a_protocol_delimiter(self):
        item = envelope()
        path = '/etc/sysctl.d/vendor\u2028local.conf'
        item['plan']['source']['path'] = path
        self.rehash(item)
        payload = 'DVT_SYSCTL_TAKEOVER_PLAN_V1=' + json.dumps(item, ensure_ascii=False)
        self.assertEqual(self.validate(payload, selected_path=path).strip(), item['sha256'])

    def test_explicit_buffer_profile_minimum_is_accepted(self):
        item = envelope()
        item['plan']['apply_intent'].update(buffer_mode='explicit', buffer_max_bytes=262144)
        self.rehash(item)
        self.validate(item)
        item['plan']['apply_intent']['buffer_max_bytes'] = 262143
        self.rehash(item)
        self.validate(item, 1)

    def test_unsupported_platform_conflict_does_not_offer_takeover(self):
        body = functions('interactive_apply_preflight') + '''
DETECTED_PROFILE=debian12-adaptive
run_profile() { return 4; }
interactive_apply_preflight </dev/null
'''
        output = self.shell(body, 4)
        self.assertNotIn('/etc/sysctl.d/', output)

    def baseline_envelope(self):
        item = envelope()
        item['plan']['distribution_baselines'] = [dict(BASELINE)]
        item['plan']['keys'].insert(0, {'key': 'net.core.default_qdisc', 'line_number': 1,
            'persisted_value': 'fq', 'runtime_value': 'fq_codel', 'target_value': 'fq'})
        self.rehash(item)
        return item

    @staticmethod
    def rehash(item):
        item['sha256'] = hashlib.sha256(json.dumps(item['plan'], sort_keys=True,
            separators=(',', ':'), ensure_ascii=False).encode()).hexdigest()

    def test_distribution_baseline_exact_preserve_list_and_fq_source_are_accepted(self):
        item = self.baseline_envelope()
        self.assertEqual(self.validate(item).strip(), item['sha256'])

    def test_distribution_baseline_field_is_required_even_when_empty(self):
        item = envelope()
        del item['plan']['distribution_baselines']
        self.rehash(item)
        self.validate(item, 1)

    def test_distribution_baseline_malformed_fields_and_duplicate_items_are_rejected(self):
        mutations = (
            lambda p: p.update(distribution_baselines=None),
            lambda p: p.update(distribution_baselines={}),
            lambda p: p.update(distribution_baselines='preserve'),
            lambda p: p['distribution_baselines'].append(dict(BASELINE)),
            lambda p: p['distribution_baselines'][0].update(path='/lib/sysctl.d/50-default.conf'),
            lambda p: p['distribution_baselines'][0].update(path='/usr/lib/sysctl.d/95-default.conf'),
            lambda p: p['distribution_baselines'][0].update(key='vm.swappiness'),
            lambda p: p['distribution_baselines'][0].update(value='fq'),
            lambda p: p['distribution_baselines'][0].update(package='another-package'),
            lambda p: p['distribution_baselines'][0].update(action='takeover'),
            lambda p: p['distribution_baselines'][0].update(extra=True),
            lambda p: p['distribution_baselines'][0].pop('package'),
        )
        for number, mutation in enumerate(mutations):
            item = self.baseline_envelope(); mutation(item['plan']); self.rehash(item)
            with self.subTest(mutation=number): self.validate(item, 1)
        text = 'DVT_SYSCTL_TAKEOVER_PLAN_V1=' + json.dumps(self.baseline_envelope())
        text = text.replace('"action": "preserve"', '"action": "preserve", "action": "preserve"')
        self.validate(text, 1)

    def test_distribution_baseline_requires_fq_selected_key_and_correct_loading_order(self):
        item = self.baseline_envelope()
        item['plan']['keys'] = [k for k in item['plan']['keys'] if k['key'] != 'net.core.default_qdisc']
        self.rehash(item); self.validate(item, 1)
        item = self.baseline_envelope()
        item['plan']['source']['path'] = '/etc/sysctl.d/40-vendor.conf'
        self.rehash(item); self.validate(item, 1, selected_path='/etc/sysctl.d/40-vendor.conf')
        item = self.baseline_envelope(); item['plan']['target']['os_id'] = 'ubuntu'
        self.rehash(item); self.validate(item, 1)

    def test_distribution_baseline_list_is_bound_by_plan_digest(self):
        item = self.baseline_envelope()
        item['plan']['distribution_baselines'] = []
        self.validate(item, 1)

    def test_absent_duplicate_and_broken_envelope_rejected(self):
        value = 'DVT_SYSCTL_TAKEOVER_PLAN_V1=' + json.dumps(envelope())
        for payload in ('ordinary log', value + '\n' + value, value[:-1],
                        value.replace('"plan_version": 1', '"plan_version": 1, "plan_version": 1')):
            with self.subTest(payload=payload[:80]):
                self.validate(payload, 1)

    def test_unknown_fields_and_bad_types_rejected_even_with_matching_digest(self):
        for mutation in (lambda p: p.update(extra=True),
                         lambda p: p.update(plan_version=True),
                         lambda p: p['apply_intent'].update(swap_enabled=0),
                         lambda p: p['apply_intent'].update(proxy_units_explicit=0),
                         lambda p: p['apply_intent'].update(proxy_units=['x-ui.service', 'x-ui.service']),
                         lambda p: p['keys'].append(p['keys'][0]),
                         lambda p: p['source']['metadata'].update(uid=1)):
            item = envelope()
            mutation(item['plan'])
            item['sha256'] = hashlib.sha256(json.dumps(item['plan'], sort_keys=True,
                separators=(',', ':'), ensure_ascii=False).encode()).hexdigest()
            self.validate(item, 1)

    def test_target_and_digest_bindings(self):
        for field, value in (('script_version', '0.3.1'), ('profile_id', 'debian12-1c1g'),
                             ('script_sha256', 'f' * 64), ('boot_id', 'previous-boot')):
            item = envelope()
            item['plan']['target'][field] = value
            self.rehash(item)
            self.validate(item, 1)
        item = envelope()
        item['sha256'] = '0' * 64
        self.validate(item, 1)

    def test_decimal_swappiness_matches_profile_admissibility(self):
        for value in ('000', '015', '200', '201', '-1', '15.0', '0200'):
            item = envelope()
            item['plan']['keys'][0]['persisted_value'] = value
            item['sha256'] = hashlib.sha256(json.dumps(item['plan'], sort_keys=True,
                separators=(',', ':'), ensure_ascii=False).encode()).hexdigest()
            self.validate(item, 0 if value in ('000', '015', '200') else 1)

    def test_allowed_options(self):
        for action in ('preflight', 'guided', 'apply'):
            self.parse([action, '--takeover-sysctl', '/etc/sysctl.d/vendor.conf'])
        self.parse(['apply', '--takeover-sysctl=/etc/sysctl.d/vendor.conf',
                    '--accept-sysctl-plan=' + 'a' * 64])

    def test_unsupported_actions_and_companion_forwarding(self):
        for action in ('verify', 'status', 'rollback', 'recover', 'update', 'reconfigure',
                       'migrate', 'probe', 'htb', 'measure', 'diagnose', 'report'):
            self.parse([action, '--takeover-sysctl', '/etc/sysctl.d/vendor.conf'], 2)
        self.parse(['preflight', '--accept-sysctl-plan=' + 'a' * 64], 2)
        self.parse(['apply', '--accept-sysctl-plan=' + 'a' * 64], 2)

    def test_invalid_repeated_and_empty_inputs(self):
        base = ['apply', '--takeover-sysctl', '/etc/sysctl.d/vendor.conf']
        for tail in (['--takeover-sysctl='], ['--takeover-sysctl', '/etc/sysctl.d/other.conf'],
                     ['--accept-sysctl-plan='], ['--accept-sysctl-plan=' + 'A' * 64],
                     ['--accept-sysctl-plan=' + 'a' * 64, '--accept-sysctl-plan=' + 'a' * 64]):
            self.parse(base + tail, 2)
        for path in ('', 'relative.conf', '/etc/sysctl.d/../other.conf',
                     '/etc/sysctl.d/90-proxy-vps.conf', '/etc/sysctl.d/new\nline.conf'):
            self.parse(['apply', '--takeover-sysctl', path], 2)

    def test_preflight_failure_cannot_accept_or_apply(self):
        body = functions('run_takeover_preflight') + '''
CLI_SYSCTL_TAKEOVER_ACCEPT=''
run_profile() { printf 'DVT_SYSCTL_TAKEOVER_PLAN_V1={}\n'; return 4; }
validate_takeover_plan_output() { printf 'UNEXPECTED_VALIDATION\n'; return 0; }
if run_takeover_preflight; then exit 90; else [ "$?" = 4 ]; fi
[ -z "$CLI_SYSCTL_TAKEOVER_ACCEPT" ]
'''
        self.assertNotIn('UNEXPECTED_VALIDATION', self.shell(body))

    def test_guided_confirmation_decline_is_one_prompt_and_no_apply(self):
        body = functions('dispatch_action', 'confirm_takeover_apply', 'confirm_answer') + '''
ACTION=guided CLI_SYSCTL_TAKEOVER_PATH=/etc/sysctl.d/vendor.conf
CLI_SYSCTL_TAKEOVER_ACCEPT=fixture
is_interactive_terminal() { return 0; }
interactive_apply_preflight() { printf 'fixture preflight\n'; }
run_profile() { printf 'UNEXPECTED_APPLY\n'; }
dispatch_action </dev/null
[ "$DISPATCH_NOTE" = declined ]
'''
        output = self.shell(body)
        self.assertNotIn('UNEXPECTED_APPLY', output)
        self.assertEqual(output.count('[y/N]'), 1)
        self.assertIn('没有执行 apply', output)

    def test_guided_accepted_plan_reaches_apply_once(self):
        item = envelope()
        body = functions('dispatch_action', 'interactive_apply_preflight',
                         'run_takeover_preflight', 'validate_takeover_plan_output',
                         'confirm_takeover_apply', 'confirm_answer')
        body += f"\nCONTROLLER_VERSION={shlex.quote(VERSION)} DETECTED_PROFILE=debian13-1c1g PROFILE_SHA256={'a' * 64}\n"
        body += "ACTION=guided CLI_SYSCTL_TAKEOVER_PATH=/etc/sysctl.d/vendor.conf PORT_SPEED_MBPS_SELECTED=500\n"
        body += 'fixture=' + shlex.quote('DVT_SYSCTL_TAKEOVER_PLAN_V1=' + json.dumps(item)) + '\n'
        body += '''
is_interactive_terminal() { return 0; }
run_profile() {
  if [ "$1" = preflight ]; then printf '%s\\n' "$fixture";
  else printf 'FIXTURE_APPLY:%s\\n' "$CLI_SYSCTL_TAKEOVER_ACCEPT"; fi
}
dispatch_action <<<'y'
'''
        output = self.shell(body)
        self.assertEqual(output.count('[y/N]'), 1)
        self.assertEqual(output.count('FIXTURE_APPLY:' + item['sha256']), 1)

    def test_partial_confirmation_at_eof_cannot_apply(self):
        body = functions('dispatch_action', 'confirm_takeover_apply', 'confirm_answer') + '''
ACTION=guided CLI_SYSCTL_TAKEOVER_PATH=/etc/sysctl.d/vendor.conf
CLI_SYSCTL_TAKEOVER_ACCEPT=fixture
is_interactive_terminal() { return 0; }
interactive_apply_preflight() { return 0; }
run_profile() { printf 'UNEXPECTED_APPLY\\n'; }
for answer in y yes; do
  dispatch_action < <(printf '%s' "$answer")
  [ "$DISPATCH_NOTE" = declined ]
done
'''
        self.assertNotIn('UNEXPECTED_APPLY', self.shell(body))

    def test_interactive_conflict_selection_eof_preserves_preflight_failure(self):
        body = functions('dispatch_action', 'interactive_apply_preflight') + '''
ACTION=guided
DETECTED_PROFILE=debian13-adaptive
is_interactive_terminal() { return 0; }
run_profile() { [ "$1" = preflight ] || exit 90; return 4; }
if dispatch_action </dev/null; then exit 90; else [ "$?" = 4 ]; fi
[ "$DISPATCH_NOTE" != declined ]
'''
        output = self.shell(body)
        self.assertNotIn('[y/N]', output)
        self.assertIn('没有执行 apply', output)

    def test_run_profile_explicit_environment(self):
        scratch = ROOT / '.tmp' / 'local' / 'controller-takeover-tests'
        scratch.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=scratch) as directory:
            profile = Path(directory) / 'profile.sh'
            profile.write_text('printf "%s|%s|%s\\n" "$1" "${DVT_SYSCTL_TAKEOVER_PATH-unset}" "${DVT_SYSCTL_TAKEOVER_ACCEPT-unset}"\n', encoding='utf-8')
            body = functions('run_profile')
            body += '\nPROFILE_PATH=' + shlex.quote(profile.relative_to(ROOT).as_posix()) + '\n'
            body += '''
PORT_SPEED_MBPS_SELECTED=500 TRAFFIC_BUDGET_PATH=fixture
export DVT_SYSCTL_TAKEOVER_PATH=INHERITED DVT_SYSCTL_TAKEOVER_ACCEPT=INHERITED
CLI_SYSCTL_TAKEOVER_PATH=/etc/sysctl.d/vendor.conf CLI_SYSCTL_TAKEOVER_ACCEPT=accepted
run_profile preflight
run_profile apply
run_profile verify
run_profile rollback
run_profile reconfigure
run_profile benchmark
'''
            self.assertEqual(self.shell(body).splitlines(), [
                'preflight|/etc/sysctl.d/vendor.conf|',
                'apply|/etc/sysctl.d/vendor.conf|accepted', 'verify||', 'rollback||',
                'reconfigure||', 'benchmark||'])


if __name__ == '__main__':
    unittest.main()
