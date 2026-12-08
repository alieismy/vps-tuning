"""执行隔离 guest 的真实 Bash 守卫及嵌入 Python；不执行安装或内核操作。"""
import ast
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import patch

GUEST = Path(__file__).with_name('external-sysctl-reconfigure-guest.sh')


def source():
    return GUEST.read_text(encoding='utf-8')


def function(name):
    match = re.search(r'^' + name + r'\(\) \{.*?^\}', source(), re.M | re.S)
    return match[0] if match else ''


@unittest.skipUnless(shutil.which('bash'), 'requires Bash')
class BashGuestGuards(unittest.TestCase):
    def shell(self, body):
        with tempfile.TemporaryDirectory() as temporary:
            script = 'set -Eeuo pipefail\ncd "$DVT_FIXTURE_DIR"\n' + function('require_absent') + '\n' + body
            return subprocess.run(['bash', '-s'], input=script, text=True, capture_output=True,
                env={**os.environ, 'DVT_FIXTURE_DIR': Path(temporary).as_posix()}, timeout=15)

    def test_absence_guard_accepts_missing_paths(self):
        result = self.shell('require_absent missing-state missing-swap missing-shim\necho ACCEPTED\n')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('ACCEPTED', result.stdout)

    def test_preexisting_fixture_paths_refuse_before_install(self):
        block = re.search(r'\n(?:\[ ! -e "\$evidence"|require_absent "\$evidence").*?'
                          r'(?=\[ -f /root/dvt-evidence/sysctl-takeover.COMPLETED)', source(), re.S)[0]
        block = block.replace('/var/lib/proxy-vps-tuning', '"$PWD/state-dir"').replace('/swapfile-proxy', '"$PWD/swap"')
        for existing in ('state-dir', 'swap', 'shim', 'evidence'):
            with self.subTest(existing=existing):
                result = self.shell('evidence="$PWD/evidence"; shim="$PWD/shim"\n'
                    'install() { echo MUTATED; }\n'
                    'touch ' + existing + '\n' + block + '\necho PROCEEDED\n')
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertNotIn('PROCEEDED', result.stdout)
                self.assertNotIn('MUTATED', result.stdout)

    def test_existing_competitor_refuses_before_write(self):
        check = next(line for line in source().splitlines()
                     if ('require_absent "$competitor"' in line or '[ ! -e "$competitor" ]' in line))
        result = self.shell('competitor="$PWD/competitor"; printf original >"$competitor"\n' +
            check + '\necho PROCEEDED\n')
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn('PROCEEDED', result.stdout)

    @unittest.skipIf(os.name == 'nt', 'requires native symlinks')
    def test_dangling_symlinks_are_refused_and_unverifiable_shim_is_preserved(self):
        for name in ('state-dir', 'swap', 'shim', 'competitor', 'evidence'):
            with self.subTest(name=name):
                result = self.shell('ln -s absent ' + name + '\nrequire_absent ' + name + '\necho PROCEEDED\n')
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertNotIn('PROCEEDED', result.stdout)
        cleanup = function('remove_shim').replace('/usr/bin/python3', 'fixture_python')
        result = self.shell('shim="$PWD/shim"; shim_created=1; shim_sha256=unknown\n'
            'fixture_python() { :; }\nln -s absent "$shim"\n' + cleanup + '\n'
            'if remove_shim; then exit 1; fi\n[ -L "$shim" ]\n')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipIf(os.name == 'nt', 'requires native symlinks')
    def test_authorization_symlink_refuses_before_read(self):
        check = source().split('authorization=/root/dvt-isolated-platform-guest\n', 1)[1].split('[ "$(stat', 1)[0]
        result = self.shell('authorization="$PWD/authorization"; touch real; ln -s real "$authorization"\n'
            + check + '\necho PROCEEDED\n')
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn('PROCEEDED', result.stdout)

    def test_remove_shim_never_deletes_unowned_or_unverifiable_object(self):
        cleanup = function('remove_shim').replace('/usr/bin/python3', 'fixture_python')
        for owned, changed in ((0, False), (1, True)):
            with self.subTest(owned=owned, changed=changed):
                result = self.shell('evidence="$PWD/evidence"; mkdir "$evidence"; shim="$PWD/shim"\n'
                    'fixture_python() { :; }\n' + cleanup + '\n'
                    'printf original >"$shim"\n'
                    'shim_sha256="$(sha256sum "$shim" | awk \'{print $1}\')"\n'
                    'printf "%s\\n" "$shim_sha256" >"$evidence/shim.sha256"\n'
                    'shim_created=' + str(owned) + '\n' +
                    ('printf changed >"$shim"\n' if changed else '') +
                    # 条件上下文会禁用函数内隐含 errexit；显式守卫仍必须有效。
                    'if remove_shim; then :; fi\n[ -f "$shim" ]\n')
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_remove_shim_deletes_only_matching_object_created_by_this_invocation(self):
        cleanup = function('remove_shim').replace('/usr/bin/python3', 'fixture_python')
        result = self.shell('evidence="$PWD/evidence"; mkdir "$evidence"; shim="$PWD/shim"\n'
            'fixture_python() { :; }\n' + cleanup + '\n'
            'printf original >"$shim"; shim_created=1\n'
            'shim_sha256="$(sha256sum "$shim" | awk \'{print $1}\')"\n'
            'printf "%s\\n" "$shim_sha256" >"$evidence/shim.sha256"\n'
            'remove_shim\n[ ! -e "$shim" ]\n')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_cleanup_checks_refuse_each_remaining_path(self):
        # 同时执行 rollback 与 after-reboot 的实际清理断言，后置命令暴露被吞掉的失败。
        lines = [line.strip() for line in source().splitlines()
                 if '/var/lib/proxy-vps-tuning' in line and '/swapfile-proxy' in line]
        self.assertEqual(len(lines), 3)
        for line in (lines[0], lines[-1]):
            check = line.replace('/var/lib/proxy-vps-tuning', '"$PWD/state-dir"').replace('/swapfile-proxy', '"$PWD/swap"')
            for remaining in ('state-dir', 'swap'):
                with self.subTest(check=line, remaining=remaining):
                    result = self.shell('touch ' + remaining + '\n' + check + '\necho PROCEEDED\n')
                    self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertNotIn('PROCEEDED', result.stdout)


def embedded(marker):
    return re.search(r"<<'" + marker + r"'\n(.*?)\n" + marker + r'\n', source(), re.S)[1]


class ReadyPublication(unittest.TestCase):
    def test_readiness_is_invisible_until_complete_json_is_published(self):
        driver = ast.parse(embedded('PY_DRIVER'))
        operation = next(node for node in driver.body if isinstance(node, ast.FunctionDef) and node.name == 'replace')
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary); state_path = base / 'state.json'; incoming = base / 'pending.json'
            incoming.write_text(json.dumps({'state': 'RECONFIGURING', 'reconfigure': {'candidate_sysctl_sha256': None}}))
            target = base / 'ready.json'; published = []; synchronized = []; file_synced = []
            def path(value):
                return state_path if str(value) == '/var/lib/proxy-vps-tuning/state.json' else Path(value)
            def replace(old, new):
                os.replace(path(old), path(new))
                if path(new) == target:
                    self.assertTrue(file_synced, 'receipt was renamed before its file fsync')
                    published.append(json.loads(target.read_text()))
                synchronized.append(path(new).parent)
            real_fsync = os.fsync
            def fsync(fd):
                real_fsync(fd)
                file_synced.append(fd)
            real_dump = json.dump
            def dump(value, stream):
                self.assertFalse(target.exists(), 'ready.json exposed before the JSON write completed')
                return real_dump(value, stream)
            namespace = {'original_replace': replace, 'base': base, 'pathlib': SimpleNamespace(Path=path),
                'ns': {'loads': json.loads, 'fsync_path': lambda value: synchronized.append(value)},
                'json': json, 'os': os, 'hashlib': __import__('hashlib'), 'start': lambda pid: '123',
                'time': SimpleNamespace(monotonic=iter((0, 901)).__next__, sleep=lambda _: None)}
            exec(compile(ast.Module(body=[operation], type_ignores=[]), '<guest-driver>', 'exec'), namespace)
            with patch.object(json, 'dump', side_effect=dump), patch.object(os, 'fsync', side_effect=fsync), \
                 self.assertRaisesRegex(RuntimeError, 'no signal received'):
                namespace['replace'](incoming, '/var/lib/proxy-vps-tuning/state.json')
            self.assertEqual(len(published), 1)
            self.assertEqual(published[0]['event'], 'RECONFIGURING_DURABLE_BEFORE_CANDIDATE_WRITE')
            self.assertIn(base, synchronized)


class HelperExit(unittest.TestCase):
    def test_recovery_waits_for_recorded_helper_exit_or_identity_change(self):
        code = re.search(r'\"\$evidence/ready.json\" <<\x27PY\x27\n(.*?)\nPY\n', source(), re.S)[1]
        operation = next((node for node in ast.parse(code).body
                          if isinstance(node, ast.FunctionDef) and node.name == 'wait_helper_exit'), None)
        self.assertIsNotNone(operation, 'recover has no wait for the recorded helper')
        def process(state='S', start='123'):
            return '123 (helper with spaces) ' + ' '.join([state] + ['0'] * 18 + [start])
        for observations in ((None,), (process(start='124'),), (process(state='Z'),),
                             (process(), None), (process(),)):
            with self.subTest(observations=observations):
                reads = []
                class ProcStat:
                    def __truediv__(self, value): return self
                    def read_text(self):
                        value = observations[min(len(reads), len(observations) - 1)]
                        reads.append(value)
                        if value is None: raise FileNotFoundError('isolated helper exited')
                        return value
                clock = iter(range(0, 100, 10))
                namespace = {'pathlib': SimpleNamespace(Path=lambda value: ProcStat()),
                    'time': SimpleNamespace(monotonic=clock.__next__, sleep=lambda duration: None)}
                exec(compile(ast.Module(body=[operation], type_ignores=[]), '<guest-helper-exit>', 'exec'), namespace)
                if observations == (process(),):
                    with self.assertRaisesRegex(RuntimeError, 'helper.*exit'):
                        namespace['wait_helper_exit'](123, '123')
                else:
                    namespace['wait_helper_exit'](123, '123')
                self.assertLessEqual(len(reads), 4)


if __name__ == '__main__':
    unittest.main()
