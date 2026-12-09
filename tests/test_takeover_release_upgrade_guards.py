"""执行新 RC 退出/重装 guest 的恢复守卫，不运行安装或内核写入。"""
import json
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUEST = ROOT / 'tests/takeover-release-upgrade-guest.sh'


@unittest.skipUnless(shutil.which('bash'), 'requires Bash')
class TakeoverReleaseUpgradeGuards(unittest.TestCase):
    def restored(self, residue=None, conditional=False):
        function = re.search(r'^assert_restored\(\) \{.*?^\}', GUEST.read_text(), re.M | re.S)[0]
        scratch = ROOT / '.tmp/local/takeover-release-upgrade-guards'
        scratch.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=scratch) as directory:
            base = Path(directory)
            (base / 'source.conf').write_text('original bytes\n')
            (base / 'source.original').write_text('original bytes\n')
            path = base.relative_to(ROOT).as_posix()
            function = function.replace('/var/lib/proxy-vps-tuning', path + '/state-dir')
            function = function.replace('/swapfile-proxy', path + '/swap')
            if residue == 'managed':
                (base / 'managed.conf').write_text('residual managed file')
            elif residue == 'swap':
                (base / 'swap').write_text('residual swap')
            elif residue == 'source':
                (base / 'source.conf').write_text('changed original bytes\n')
            body = '''set -Eeuo pipefail
jq() { printf '%s\\n' "$fixture/managed.conf" "$fixture/absent.conf"; }
swapon() { :; }
awk() { :; }
'''
            body += 'fixture=' + shlex.quote(path) + '\n'
            body += 'evidence="$fixture"; source="$fixture/source.conf"; state="$fixture/state-dir/state.json"\n'
            body += 'stat -c "%u:%g:%a" "$source" >"$evidence/source.metadata"\n'
            body += function + ('\nif assert_restored source; then printf COMPLETED; else exit 23; fi\n' if conditional else '\nassert_restored source\nprintf COMPLETED\n')
            return subprocess.run(['bash'], cwd=ROOT, input=body, text=True,
                                  capture_output=True, timeout=20)

    def test_restoration_accepts_clean_original(self):
        result = self.restored()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('COMPLETED', result.stdout)

    def test_source_swap_or_first_managed_residue_is_fatal(self):
        for residue in ('source', 'swap', 'managed'):
            for conditional in (False, True):
                with self.subTest(residue=residue, conditional=conditional):
                    result = self.restored(residue, conditional)
                    self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertNotIn('COMPLETED', result.stdout)

    def test_conditional_clean_original_completes(self):
        result = self.restored(conditional=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('COMPLETED', result.stdout)

    def test_source_residue_is_fatal_in_direct_call(self):
        result = self.restored('source')
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn('COMPLETED', result.stdout)

    def test_managed_value_change_fails_real_snapshot_comparison(self):
        body = re.search(r'^assert_values\(\) \{.*?<<\'PY\'\n(.*?)\nPY',
                         GUEST.read_text(), re.M | re.S)[1]
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            body = body.replace("pathlib.Path('/root/dvt-evidence')", 'pathlib.Path(' + repr(directory) + ')')
            (base / 'before.sysctl.json').write_text(json.dumps({'vm.swappiness': '15'}))
            qdisc = [{'dev': 'eth0', 'root': True, 'kind': 'fq_codel', 'handle': '0:',
                      'options': {'target': 5000, 'interval': 100000}}]
            for label in ('before', 'after'):
                (base / (label + '.qdisc.json')).write_text(json.dumps(qdisc))
            for changed in (False, True):
                (base / 'after.sysctl.json').write_text(json.dumps({'vm.swappiness': '20' if changed else '15'}))
                result = subprocess.run([sys.executable, '-c', body, 'before', 'after'],
                                        capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode == 0, not changed, result.stderr)


if __name__ == '__main__':
    unittest.main()
