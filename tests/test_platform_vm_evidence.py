"""通过真实 main/finally 路径验证取证；外部 VM/SSH/时钟均为故障注入。"""
import contextlib
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location('platform_vm_evidence', Path(__file__).with_name('platform-vm.py'))
VM = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(VM)


class PlatformVMEvidence(unittest.TestCase):
    def exercise(self, failure=None, archive_timeout=False, rebase_failure=False, force_kill=False,
                 archive_status=0,
                 platform='ubuntu2604', arch='arm64', kvm=False):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        (root / 'tests').mkdir()
        spec = {'url': 'https://example.invalid/image', 'algorithm': 'sha256',
                'digest': hashlib.sha256(b'base image').hexdigest()}
        (root / 'tests/platform-images.json').write_text(json.dumps({platform: {arch: spec}}))
        (root / 'SHA256SUMS').write_text('digest  profile.sh\n')
        work = root / '.tmp/platform-vm'
        evidence = work / 'evidence'
        events = []
        clock = [0]
        boots = [0]
        stopped = [False]

        class Process:
            def poll(self):
                return None

            def terminate(self):
                events.append('terminate')

            def wait(self, timeout=None):
                if force_kill and timeout is not None:
                    raise subprocess.TimeoutExpired('qemu', timeout)
                stopped[0] = True
                events.append('stopped')
                return 0

            def kill(self):
                events.append('kill')

        def popen(argv, **kwargs):
            events.append(('qemu', argv))
            kwargs['stdout'].write(b'guest serial evidence\n')
            return Process()

        def command(argv, **kwargs):
            program = argv[0]
            if program == 'ssh-keygen':
                key = Path(argv[-1])
                key.write_text('fixture key')
                key.with_suffix('.pub').write_text('fixture public key')
            elif program == 'qemu-img':
                if argv[1] == 'create':
                    (work / 'disk.qcow2').write_bytes(b'guest disk')
                else:
                    self.assertTrue(stopped[0], 'never modify an active guest disk')
                    self.assertEqual(argv[1:-1], ['rebase', '-u', '-f', 'qcow2', '-F', 'qcow2', '-b', 'base.qcow2'])
                    self.assertEqual(Path(argv[-1]), evidence / 'failed-guest/disk.qcow2')
                    self.assertEqual((evidence / 'failed-guest/base.qcow2').read_bytes(), b'base image')
                    events.append('rebase')
                    if rebase_failure:
                        raise subprocess.CalledProcessError(1, argv)
            elif program == 'tar':
                Path(argv[2]).write_bytes(b'bundle')
            elif program == 'ssh':
                guest_command = argv[-1]
                events.append(guest_command)
                readiness_failed = ((failure == 'initial' and boots[0] == 0) or
                                    (failure == 'reboot' and boots[0] == 2))
                if guest_command == 'systemctl reboot':
                    boots[0] += 1
                elif guest_command.startswith('tar -cf'):
                    if archive_timeout:
                        raise subprocess.TimeoutExpired(argv, 30)
                    if readiness_failed or archive_status:
                        return subprocess.CompletedProcess(argv, archive_status or 255, b'', b'SSH unreachable')
                    kwargs['stdout'].write(b'guest archive')
                elif guest_command.startswith('test '):
                    if readiness_failed:
                        clock[0] += 1501
                        return subprocess.CompletedProcess(argv, 255, b'', b'SSH unreachable')
                elif guest_command == 'cat /proc/sys/kernel/random/boot_id':
                    return subprocess.CompletedProcess(argv, 0, b'boot-id', b'')
                elif hasattr(kwargs.get('stdout'), 'write'):
                    kwargs['stdout'].write(b'guest diagnostics')
            return subprocess.CompletedProcess(argv, 0, b'', b'')

        args = VM.parse_arguments(['--platform', platform, '--arch', arch,
                                   '--resource-profile', 'adaptive'])
        caught = None
        with contextlib.ExitStack() as stack:
            for target, replacement in (
                    ('ROOT', root), ('parse_arguments', lambda: args),
                    ('subprocess.run', command), ('subprocess.Popen', popen),
                    ('urllib.request.urlretrieve', lambda url, path: path.write_bytes(b'base image')),
                    ('time.monotonic', lambda: clock[0]), ('time.sleep', lambda seconds: None),
                    ('os.access', lambda *args: kvm)):
                owner = VM
                parts = target.split('.')
                for part in parts[:-1]:
                    owner = getattr(owner, part)
                stack.enter_context(patch.object(owner, parts[-1], replacement))
            stack.enter_context(contextlib.redirect_stdout(io.StringIO()))
            try:
                VM.main()
            except Exception as error:
                caught = error
        self.assertTrue(stopped[0])
        self.assertEqual((evidence / 'serial.log').read_bytes(), b'guest serial evidence\n')
        return work, events, caught

    def test_pauth_emulation_change_is_limited_to_ubuntu2604_arm_tcg(self):
        for platform, arch, kvm, cpu in (
                ('ubuntu2604', 'arm64', False, 'max,pauth=off'),
                ('ubuntu2604', 'arm64', True, 'host'),
                ('ubuntu2604', 'amd64', False, 'qemu64'),
                ('debian13', 'arm64', False, 'max')):
            with self.subTest(platform=platform, arch=arch, kvm=kvm):
                work, events, error = self.exercise(platform=platform, arch=arch, kvm=kvm)
                self.assertIsNone(error)
                argv = next(event[1] for event in events if isinstance(event, tuple) and event[0] == 'qemu')
                self.assertEqual(argv[argv.index('-cpu') + 1], cpu)
                self.assertEqual(argv[argv.index('-accel') + 1], 'kvm' if kvm else 'tcg')
                self.assertEqual(argv[argv.index('-smp') + 1], '4' if kvm else '2')
                self.assertEqual(argv[argv.index('-m') + 1], '4096' if kvm else '1536')
                self.assertEqual(json.loads((work / 'evidence/hypervisor.json').read_text())['cpu'], cpu)

    def test_final_archive_nonzero_retains_disk_and_fails_after_success(self):
        work, events, error = self.exercise(archive_status=255)
        self.assertIsInstance(error, subprocess.CalledProcessError)
        self.assertEqual(error.returncode, 255)
        evidence = work / 'evidence'
        self.assertFalse((evidence / 'COMPLETED').exists())
        self.assertTrue((evidence / 'failed-guest/disk.qcow2').exists())
        self.assertEqual(json.loads((evidence / 'guest-evidence.json').read_text())['returncode'], 255)
        self.assertLess(events.index('stopped'), events.index('rebase'))

    def test_initial_timeout_retains_portable_disk_chain_and_original_failure(self):
        work, events, error = self.exercise('initial', archive_timeout=True)
        self.assertIsInstance(error, TimeoutError)
        self.assertIn('guest readiness timeout', str(error))
        self.assertFalse((work / 'evidence/COMPLETED').exists())
        self.assertEqual((work / 'evidence/failed-guest/disk.qcow2').read_bytes(), b'guest disk')
        self.assertEqual((work / 'evidence/failed-guest/base.qcow2').read_bytes(), b'base image')
        self.assertLess(events.index('stopped'), events.index('rebase'))
        timeout = json.loads((work / 'evidence/readiness-timeout.json').read_text())
        self.assertEqual(timeout['timeout_seconds'], 1500)
        self.assertEqual(timeout['last_ssh_error'], 'SSH unreachable')
        self.assertEqual(json.loads((work / 'evidence/guest-evidence.json').read_text())['error'],
                         'TimeoutExpired')
        self.assertTrue((work / 'client').exists())
        self.assertFalse((work / 'evidence/failed-guest/client').exists())

    def test_second_reboot_timeout_keeps_both_pre_reboot_archives(self):
        work, events, error = self.exercise('reboot')
        self.assertIsInstance(error, TimeoutError)
        evidence = work / 'evidence'
        for index in (1, 2):
            self.assertEqual((evidence / f'before-reboot-{index}.tar').read_bytes(), b'guest archive')
            self.assertTrue((evidence / f'before-reboot-{index}-boot.log').is_file())
        self.assertTrue((evidence / 'failed-guest/disk.qcow2').exists())
        self.assertNotIn('bash /root/dvt-bundle/tests/platform-guest.sh after-rollback-reboot', events)
        self.assertFalse((evidence / 'COMPLETED').exists())
        self.assertEqual(json.loads((evidence / 'readiness-timeout.json').read_text())['timeout_seconds'], 600)
        self.assertEqual(json.loads((evidence / 'guest-evidence.json').read_text())['returncode'], 255)

    def test_success_keeps_original_shutdown_and_work_disks(self):
        work, events, error = self.exercise()
        self.assertIsNone(error)
        self.assertTrue((work / 'evidence/COMPLETED').exists())
        self.assertTrue((work / 'disk.qcow2').exists())
        self.assertTrue((work / 'base.qcow2').exists())
        self.assertFalse((work / 'evidence/failed-guest').exists())
        self.assertEqual(events.count('terminate'), 1)
        self.assertEqual(events.count('stopped'), 1)
        self.assertNotIn('rebase', events)

    def test_rebase_error_still_keeps_raw_disks_and_original_timeout(self):
        work, events, error = self.exercise('initial', rebase_failure=True, force_kill=True)
        self.assertIsInstance(error, TimeoutError)
        self.assertIn('kill', events)
        disk = work / 'evidence/failed-guest'
        self.assertTrue((disk / 'disk.qcow2').exists())
        self.assertTrue((disk / 'base.qcow2').exists())
        self.assertIn('CalledProcessError', (disk / 'preservation.json').read_text())

    def test_final_archive_timeout_after_success_still_fails_and_stops_vm(self):
        work, events, error = self.exercise(archive_timeout=True)
        self.assertIsInstance(error, subprocess.TimeoutExpired)
        self.assertFalse((work / 'evidence/COMPLETED').exists())
        self.assertTrue((work / 'evidence/failed-guest/disk.qcow2').exists())
        self.assertEqual(events.count('stopped'), 1)

    def test_overlay_move_failure_keeps_original_backing_chain_together(self):
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            evidence = work / 'evidence'
            evidence.mkdir()
            (work / 'disk.qcow2').write_bytes(b'overlay')
            (work / 'base.qcow2').write_bytes(b'base')
            rename = Path.rename

            def fail_overlay(path, target):
                if path.name == 'disk.qcow2':
                    raise OSError('injected overlay move failure')
                return rename(path, target)

            with patch.object(Path, 'rename', fail_overlay), patch.object(VM, 'run') as run:
                VM.preserve_failed_guest(work, evidence, TimeoutError('original failure'))
            self.assertEqual((work / 'disk.qcow2').read_bytes(), b'overlay')
            self.assertEqual((work / 'base.qcow2').read_bytes(), b'base')
            self.assertFalse((evidence / 'failed-guest/base.qcow2').exists())
            run.assert_not_called()
            status = json.loads((evidence / 'failed-guest/preservation.json').read_text())
            self.assertFalse(status['relative_backing_ready'])
            self.assertIn('injected overlay move failure', status['errors'][0])

    def test_base_move_failure_returns_overlay_to_original_backing_chain(self):
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            evidence = work / 'evidence'
            evidence.mkdir()
            (work / 'disk.qcow2').write_bytes(b'overlay')
            (work / 'base.qcow2').write_bytes(b'base')
            rename = Path.rename

            def fail_base(path, target):
                if path.name == 'base.qcow2':
                    raise OSError('injected base move failure')
                return rename(path, target)

            with patch.object(Path, 'rename', fail_base), patch.object(VM, 'run') as run:
                VM.preserve_failed_guest(work, evidence, TimeoutError('original failure'))
            self.assertEqual((work / 'disk.qcow2').read_bytes(), b'overlay')
            self.assertEqual((work / 'base.qcow2').read_bytes(), b'base')
            self.assertFalse((evidence / 'failed-guest/disk.qcow2').exists())
            run.assert_not_called()
            status = json.loads((evidence / 'failed-guest/preservation.json').read_text())
            self.assertFalse(status['relative_backing_ready'])
            self.assertIn('injected base move failure', status['errors'][0])

    @unittest.skipUnless(shutil.which('qemu-img') and shutil.which('qemu-io'),
                         'requires qemu-img and qemu-io for real qcow2 relocation')
    def test_real_qcow2_chain_remains_readable_after_artifact_relocation(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            work = root / 'work'
            evidence = work / 'evidence'
            evidence.mkdir(parents=True)

            def run(argv):
                return subprocess.run(argv, check=True, capture_output=True, timeout=30)

            base, disk = work / 'base.qcow2', work / 'disk.qcow2'
            run(['qemu-img', 'create', '-f', 'qcow2', str(base), '8M'])
            run(['qemu-io', '-f', 'qcow2', '-c', 'write -P 0x5a 0 4096', str(base)])
            run(['qemu-img', 'create', '-f', 'qcow2', '-F', 'qcow2', '-b', str(base), str(disk)])
            run(['qemu-io', '-f', 'qcow2', '-c', 'write -P 0xa5 4096 4096', str(disk)])
            expected = root / 'expected.raw'
            run(['qemu-img', 'convert', '-f', 'qcow2', '-O', 'raw', str(disk), str(expected)])
            base_hash = hashlib.sha256(base.read_bytes()).digest()
            VM.preserve_failed_guest(work, evidence, TimeoutError('injected readiness timeout'))
            exported = root / 'downloaded-artifact'
            evidence.rename(exported)
            retained = exported / 'failed-guest'
            status = json.loads((retained / 'preservation.json').read_text())
            self.assertTrue(status['relative_backing_ready'], status)
            self.assertEqual(status['errors'], [])
            self.assertEqual(hashlib.sha256((retained / 'base.qcow2').read_bytes()).digest(), base_hash)
            run(['qemu-img', 'check', '-f', 'qcow2', str(retained / 'disk.qcow2')])
            run(['qemu-img', 'compare', '-f', 'raw', '-F', 'qcow2', str(expected),
                 str(retained / 'disk.qcow2')])


if __name__ == '__main__':
    unittest.main()
