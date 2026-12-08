"""执行真实 guest 清理断言，确认单个残留不会被下一项成功掩盖。"""
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which('bash'), 'requires Bash')
class TakeoverGuestCleanup(unittest.TestCase):
    source = ROOT / 'tests/external-sysctl-guest.sh'

    def exercise(self, leftover):
        function = re.search(r'^assert_clean\(\) \{.*?^\}', self.source.read_text(encoding='utf-8'), re.M | re.S)[0]
        scratch = ROOT / '.tmp/local/guest-cleanup-tests'
        scratch.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=scratch) as directory:
            base = Path(directory)
            if leftover:
                (base / 'managed.conf').write_text('managed residue')
            path = base.relative_to(ROOT).as_posix()
            function = function.replace('/var/lib/proxy-vps-tuning', path + '/state-dir')
            function = function.replace('/swapfile-proxy', path + '/swap')
            # 唯一实际文件是测试目录中的第一条 managed path；第二条保持缺失。
            body = '''set -Eeuo pipefail
state=/nonexistent-dvt-test/state.json
evidence=unused
jq() { printf '%s\\n' "$fixture/managed.conf" "$fixture/absent.conf"; }
swapon() { :; }
find() { :; }
awk() { :; }
systemctl() { return 1; }
assert_source_restored() { :; }
'''
            body += 'fixture=' + shlex.quote(path) + '\n' + function + '\nassert_clean\nprintf DONE\n'
            return subprocess.run(['bash'], cwd=ROOT, input=body, text=True,
                                  capture_output=True, timeout=20)

    def test_first_managed_residue_is_fatal_even_when_next_path_is_absent(self):
        result = self.exercise(True)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn('DONE', result.stdout)

    def test_clean_paths_complete(self):
        result = self.exercise(False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('DONE', result.stdout)


if __name__ == '__main__':
    unittest.main()
