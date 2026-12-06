"""只检查 VM 模式准入，不下载镜像或执行宿主/客体配置。"""
import contextlib
import importlib.util
import io
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('platform_vm_takeover', ROOT / 'tests/platform-vm.py')
VM = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(VM)


class PlatformVMTakeoverMode(unittest.TestCase):
    def test_only_exact_first_platform_is_accepted(self):
        args = VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64',
                                   '--resource-profile', 'legacy', '--sysctl-takeover'])
        self.assertTrue(args.sysctl_takeover)
        self.assertIsNone(args.migration_source)

    def test_platform_resource_and_architecture_fail_before_vm_start(self):
        for platform, arch, resource in [('debian12', 'amd64', 'legacy'),
                                         ('debian13', 'arm64', 'legacy'),
                                         ('debian13', 'amd64', 'adaptive'),
                                         ('ubuntu2404', 'amd64', 'legacy')]:
            with self.subTest(platform=platform, arch=arch, resource=resource):
                with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
                    VM.parse_arguments(['--platform', platform, '--arch', arch,
                                        '--resource-profile', resource, '--sysctl-takeover'])
                self.assertEqual(error.exception.code, 2)

    def test_migration_and_public_modes_cannot_share_takeover(self):
        base = ['--platform', 'debian13', '--arch', 'amd64', '--resource-profile',
                'legacy', '--sysctl-takeover']
        for mode in (['--migration-source', '0.3.0'],
                     ['--migration-source', '0.3.1'],
                     ['--ubuntu-release-upgrade-source', '0.3.0'],
                     ['--frozen-stable020-exit-source'], ['--verify-public-release']):
            with self.subTest(mode=mode):
                with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
                    VM.parse_arguments(base + mode)
                self.assertEqual(error.exception.code, 2)

    def test_existing_ordinary_lifecycle_keeps_default_mode(self):
        args = VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64'])
        self.assertFalse(args.sysctl_takeover)
        self.assertEqual(args.resource_profile, 'adaptive')

    def test_published_031_source_remains_a_fixed_legacy_migration(self):
        args = VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64',
                                   '--resource-profile', 'legacy', '--migration-source', '0.3.1'])
        self.assertEqual(args.migration_source, '0.3.1')
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64',
                                '--migration-source', '0.3.1'])
        self.assertEqual(error.exception.code, 2)


if __name__ == '__main__':
    unittest.main()
