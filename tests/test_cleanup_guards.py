"""Exercise the guest cleanup assertions with leftover files, without host changes."""

import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = (
    'tests/stable020-release-upgrade-guest.sh',
    'tests/ubuntu-release-upgrade-guest.sh',
)


@unittest.skipUnless(shutil.which('bash'), 'requires Bash')
class CleanupGuards(unittest.TestCase):
    def run_guard(self, script, leftover):
        source = (ROOT / script).read_text(encoding='utf-8')
        function = re.search(r'^assert_clean\(\) \{.*?^\}', source, re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix='dvt-cleanup-') as temp:
            case = Path(temp)
            (case / 'meminfo').write_text('SwapTotal: 0 kB\n', encoding='utf-8')
            (case / 'fstab').write_text('', encoding='utf-8')
            if leftover:
                (case / leftover).write_text('left behind\n', encoding='utf-8')
            shell_path = case.as_posix()
            if os.name == 'nt':
                shell_path = subprocess.check_output(
                    ['bash', '-c', 'cygpath -u "$1"', 'cleanup-test', shell_path],
                    text=True,
                ).strip()
            replacements = {
                '/var/lib/proxy-vps-tuning': 'state-dir',
                '/swapfile-proxy': 'swapfile',
                '/proc/meminfo': 'meminfo',
                '/etc/fstab': 'fstab',
            }
            for original, relative in replacements.items():
                function = function.replace(original, shlex.quote(shell_path + '/' + relative))
            body = (
                'set -Eeuo pipefail\n'
                f'case_root={shlex.quote(shell_path)}\n'
                'state="$case_root/state.json"\n'
                'jq() { printf "%s\\n" "$case_root/managed-first" "$case_root/managed-last"; }\n'
                'swapon() { :; }\n'
                + function + '\nassert_clean ignored.json\nprintf "CLEAN\\n"\n'
            )
            return subprocess.run(['bash'], input=body.encode(), capture_output=True)

    def test_clean_fixture_passes(self):
        for script in SCRIPTS:
            with self.subTest(script=script):
                result = self.run_guard(script, None)
                self.assertEqual(result.returncode, 0, result.stderr.decode(errors='replace'))

    def test_any_remaining_file_fails(self):
        for script in SCRIPTS:
            for leftover in ('state.json', 'managed-first', 'swapfile'):
                with self.subTest(script=script, leftover=leftover):
                    result = self.run_guard(script, leftover)
                    self.assertNotEqual(result.returncode, 0, result.stdout.decode(errors='replace'))

    def test_remaining_state_directory_path_fails(self):
        result = self.run_guard(SCRIPTS[0], 'state-dir')
        self.assertNotEqual(result.returncode, 0, result.stdout.decode(errors='replace'))


if __name__ == '__main__':
    unittest.main()
