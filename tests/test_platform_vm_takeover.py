"""只检查 VM 模式准入，不下载镜像或执行宿主/客体配置。"""
import contextlib
import importlib.util
import io
import itertools
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('platform_vm_takeover', ROOT / 'tests/platform-vm.py')
VM = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(VM)


class PlatformVMTakeoverMode(unittest.TestCase):
    def test_only_two_approved_platform_combinations_are_accepted(self):
        for arch, resource in [('amd64', 'legacy'), ('arm64', 'adaptive')]:
            with self.subTest(arch=arch, resource=resource):
                args = VM.parse_arguments(['--platform', 'debian13', '--arch', arch,
                                           '--resource-profile', resource, '--sysctl-takeover'])
                self.assertTrue(args.sysctl_takeover)
                self.assertIsNone(args.migration_source)

    def test_platform_resource_and_architecture_fail_before_vm_start(self):
        for platform, arch, resource in itertools.product(
                ('debian12', 'debian13', 'ubuntu2404', 'ubuntu2604'),
                ('amd64', 'arm64'), ('adaptive', 'legacy')):
            if (platform, arch, resource) in {('debian13', 'amd64', 'legacy'),
                                             ('debian13', 'arm64', 'adaptive')}:
                continue
            with self.subTest(platform=platform, arch=arch, resource=resource):
                with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
                    VM.parse_arguments(['--platform', platform, '--arch', arch,
                                        '--resource-profile', resource, '--sysctl-takeover'])
                self.assertEqual(error.exception.code, 2)

    def test_migration_and_public_modes_cannot_share_takeover(self):
        for (arch, resource), mode in itertools.product(
                [('amd64', 'legacy'), ('arm64', 'adaptive')],
                (['--migration-source', '0.3.0'], ['--migration-source', '0.3.1'],
                 ['--ubuntu-release-upgrade-source', '0.3.0'],
                 ['--ubuntu-release-upgrade-source', '0.3.1'],
                 ['--frozen-stable020-exit-source'], ['--verify-public-release'])):
            with self.subTest(arch=arch, resource=resource, mode=mode):
                base = ['--platform', 'debian13', '--arch', arch, '--resource-profile',
                        resource, '--sysctl-takeover']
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

    def test_032_series_null_and_restore_modes_have_distinct_dispatch_and_reject_combinations(self):
        for source in ('0.3.2-rc.1', '0.3.2'):
            with self.subTest(source=source):
                migration = VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64',
                                                '--resource-profile', 'legacy', '--migration-source', source])
                self.assertEqual(VM.guest_phase_command(migration, 'source-verified'),
                                 'bash /root/dvt-bundle/tests/migration-guest.sh source-verified legacy')
                ubuntu = VM.parse_arguments(['--platform', 'ubuntu2404', '--arch', 'amd64',
                                             '--ubuntu-release-upgrade-source', source])
                self.assertIn('ubuntu-release-upgrade-guest.sh', VM.guest_phase_command(ubuntu, 'target-apply'))
                base = ['--platform', 'debian13', '--arch', 'amd64', '--resource-profile', 'legacy',
                        '--takeover-release-upgrade-source', source]
                args = VM.parse_arguments(base)
                self.assertEqual(VM.guest_phase_command(args, 'source-verified'),
                                 'bash /root/dvt-bundle/tests/takeover-release-upgrade-guest.sh source-verified')
                for extra in (['--migration-source', source], ['--sysctl-takeover'],
                              ['--frozen-stable020-exit-source'],
                              ['--ubuntu-release-upgrade-source', source]):
                    with self.subTest(extra=extra), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                        VM.parse_arguments(base + extra)
                for platform, arch, resource in itertools.product(('debian12', 'debian13', 'ubuntu2404'),
                                                                 ('amd64', 'arm64'), ('legacy', 'adaptive')):
                    if (platform, arch, resource) == ('debian13', 'amd64', 'legacy'):
                        continue
                    with self.subTest(platform=platform, arch=arch, resource=resource), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                        VM.parse_arguments(['--platform', platform, '--arch', arch, '--resource-profile', resource,
                                            '--takeover-release-upgrade-source', source])

    def test_takeover_commands_bind_platform_arch_resource_and_explicit_swap_every_phase(self):
        for arch, resource, prefix in [('amd64', 'legacy', 'ENABLE_SWAP=1 SWAP_MB=1024 '),
                                       ('arm64', 'adaptive', 'ENABLE_SWAP=0 ')]:
            args = VM.parse_arguments(['--platform', 'debian13', '--arch', arch,
                                      '--resource-profile', resource, '--sysctl-takeover'])
            for phase in ('apply', 'after-reboot', 'after-rollback-reboot'):
                with self.subTest(arch=arch, phase=phase):
                    self.assertEqual(VM.guest_phase_command(args, phase), prefix +
                                     'bash /root/dvt-bundle/tests/external-sysctl-guest.sh ' +
                                     phase + ' debian13 ' + arch + ' ' + resource)

    def test_runner_rejects_wrong_guest_platform_arch_profile_or_swap_receipt(self):
        for arch, resource, profile, swap in [('amd64', 'legacy', 'debian13-1c1g', 1),
                                             ('arm64', 'adaptive', 'debian13-adaptive', 0)]:
            args = VM.parse_arguments(['--platform', 'debian13', '--arch', arch,
                                      '--resource-profile', resource, '--sysctl-takeover'])
            receipt = {'platform': 'debian13', 'arch': arch, 'resource_profile': resource,
                       'profile_id': profile, 'enable_swap': swap, 'swap_size_mib': 1024 if swap else 0}
            VM.verify_takeover_contract(args, receipt)
            for key, value in [('platform', 'debian12'), ('arch', 'wrong'), ('resource_profile', 'wrong'),
                               ('profile_id', 'debian13-1c2g'), ('enable_swap', 1 - swap),
                               ('swap_size_mib', 512), ('enable_swap', bool(swap)),
                               ('swap_size_mib', float(receipt['swap_size_mib'])), ('unexpected', True)]:
                with self.subTest(arch=arch, wrong_field=key), self.assertRaises(AssertionError):
                    VM.verify_takeover_contract(args, dict(receipt, **{key: value}))

    def test_ubuntu_031_sources_accept_only_existing_ubuntu_adaptive_modes(self):
        for platform, arch in itertools.product(('ubuntu2404', 'ubuntu2604'), ('amd64', 'arm64')):
            args = VM.parse_arguments(['--platform', platform, '--arch', arch,
                                      '--ubuntu-release-upgrade-source', '0.3.1'])
            self.assertEqual(args.ubuntu_release_upgrade_source, '0.3.1')
            self.assertEqual(VM.guest_phase_command(args, 'target-verified'),
                             'bash /root/dvt-bundle/tests/ubuntu-release-upgrade-guest.sh target-verified')
        for extra in (['--resource-profile', 'legacy'], ['--migration-source', '0.3.1'],
                      ['--frozen-stable020-exit-source']):
            with self.subTest(extra=extra):
                with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
                    VM.parse_arguments(['--platform', 'ubuntu2404', '--arch', 'amd64',
                                        '--ubuntu-release-upgrade-source', '0.3.1'] + extra)
                self.assertEqual(error.exception.code, 2)

    def test_public_release_source_modes_use_their_own_guest_contracts(self):
        for platform, resource, mode, script, source in (
                ('debian13', 'legacy', '--migration-source', 'migration-guest.sh', '0.3.1'),
                ('debian13', 'legacy', '--migration-source', 'migration-guest.sh', '0.3.2-rc.1'),
                ('ubuntu2404', 'adaptive', '--ubuntu-release-upgrade-source', 'ubuntu-release-upgrade-guest.sh', '0.3.1'),
                ('ubuntu2404', 'adaptive', '--ubuntu-release-upgrade-source', 'ubuntu-release-upgrade-guest.sh', '0.3.2-rc.1'),
                ('debian13', 'legacy', '--migration-source', 'migration-guest.sh', '0.3.2'),
                ('ubuntu2404', 'adaptive', '--ubuntu-release-upgrade-source', 'ubuntu-release-upgrade-guest.sh', '0.3.2'),
                ('debian13', 'legacy', '--takeover-release-upgrade-source', 'takeover-release-upgrade-guest.sh', '0.3.2-rc.1'),
                ('debian13', 'legacy', '--takeover-release-upgrade-source', 'takeover-release-upgrade-guest.sh', '0.3.2')):
            with self.subTest(platform=platform, mode=mode, source=source):
                args = VM.parse_arguments(['--platform', platform, '--arch', 'amd64',
                                           '--resource-profile', resource, mode, source,
                                           '--verify-public-release'])
                expected = 'bash /root/dvt-bundle/tests/' + script + ' target-apply'
                if mode == '--migration-source':
                    expected += ' legacy'
                self.assertEqual(VM.guest_phase_command(args, 'target-apply'), expected + ' public-release')

    def test_public_release_requires_a_source_before_starting_vm(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64', '--verify-public-release'])

    def test_ordinary_and_legacy_migration_guest_commands_preserve_existing_dispatch(self):
        ordinary = VM.parse_arguments(['--platform', 'debian12', '--arch', 'arm64'])
        self.assertEqual(VM.guest_phase_command(ordinary, 'apply'),
                         'bash /root/dvt-bundle/tests/platform-guest.sh apply')
        migration = VM.parse_arguments(['--platform', 'debian13', '--arch', 'amd64',
                                        '--resource-profile', 'legacy', '--migration-source', '0.3.1',
                                        '--verify-public-release'])
        self.assertEqual(VM.guest_phase_command(migration, 'source-applied'),
                         'bash /root/dvt-bundle/tests/migration-guest.sh source-applied legacy public-release')

    @unittest.skipUnless(shutil.which('bash'), 'requires Bash for argument-only guest prefix')
    def test_guest_prefix_accepts_only_approved_explicit_swap_contracts(self):
        # 只执行 cd/系统识别之前的纯参数段，不读写任何客体路径。
        prefix = (ROOT / 'tests/external-sysctl-guest.sh').read_text(encoding='utf-8').split('cd /root/dvt-bundle', 1)[0]
        for arch, resource, swap, size, expected in (
                ('amd64', 'legacy', '1', '1024', 0), ('arm64', 'adaptive', '0', None, 0),
                ('amd64', 'adaptive', '0', None, 2), ('arm64', 'legacy', '1', '1024', 2),
                ('amd64', 'legacy', '0', '1024', 2), ('amd64', 'legacy', '1', '512', 2),
                ('arm64', 'adaptive', '1', '1024', 2), ('arm64', 'adaptive', None, None, 2)):
            env = {k: v for k, v in os.environ.items() if k not in ('ENABLE_SWAP', 'SWAP_MB')}
            if swap is not None:
                env['ENABLE_SWAP'] = swap
            if size is not None:
                env['SWAP_MB'] = size
            with self.subTest(arch=arch, resource=resource, swap=swap, size=size):
                result = subprocess.run(['bash', '-s', '--', 'apply', 'debian13', arch, resource],
                                        input=(prefix + '\nexit 0\n').encode(), env=env,
                                        capture_output=True, timeout=10)
                self.assertEqual(result.returncode, expected, result.stderr.decode(errors='replace'))

    @unittest.skipUnless(shutil.which('jq'), 'requires jq for real guest state filter')
    def test_guest_state_filter_rejects_wrong_version_profile_architecture_and_phase(self):
        source = (ROOT / 'tests/external-sysctl-guest.sh').read_text(encoding='utf-8')
        expression = re.search(r'--argjson port "\$port" \'(.*?)\' "\$state"', source, re.S)[1]
        for arch, profile in [('x86_64', 'debian13-1c1g'), ('aarch64', 'debian13-adaptive')]:
            good = {'schema_version': 4, 'script_version': '0.3.3', 'state': 'VERIFIED',
                    'profile': {'id': profile, 'os_id': 'debian', 'os_version': '13', 'architecture': arch},
                    'network': {'port_speed_mbps': 500}, 'swap': {'creation_pending': False},
                    'external_sysctl_takeover': {'phase': 'TRANSFERRED', 'keys': [1, 2, 3]}}
            for key, value in [(None, None), ('schema_version', 5), ('script_version', '0.3.1'),
                               ('state', 'APPLIED'), ('profile', {**good['profile'], 'id': 'wrong'}),
                               ('profile', {**good['profile'], 'architecture': 'wrong'}),
                               ('external_sysctl_takeover', None),
                               ('external_sysctl_takeover', {'phase': 'RESTORED', 'keys': [1, 2, 3]}),
                               ('swap', {'creation_pending': True})]:
                candidate = good if key is None else dict(good, **{key: value})
                with self.subTest(arch=arch, field=key, value=value):
                    result = subprocess.run(['jq', '-e', '--arg', 'version', '0.3.3',
                                             '--arg', 'profile', profile, '--arg', 'arch', arch,
                                             '--argjson', 'port', '500', expression],
                                            input=json.dumps(candidate).encode(), capture_output=True, timeout=10)
                    self.assertEqual(result.returncode, 0 if key is None else 1,
                                     result.stderr.decode(errors='replace'))


if __name__ == '__main__':
    unittest.main()
