#!/usr/bin/env python3
"""临时 ARM 冷启动定点栈取证；复用原门禁，观测结果不作为验收。"""
import hashlib
import importlib.util
import json
import re
import stat
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / '.tmp/platform-vm'
EVIDENCE = WORK / 'evidence'
DEVICE = '/dev/nbd0'
PARTITION = DEVICE + 'p13'
ROOT_PARTITION = DEVICE + 'p1'
GRUB_PATH = '/grub/grub.cfg'
UNIT = '''[Unit]
Description=Bounded cold boot stack observation (diagnostic only)
DefaultDependencies=no
After=systemd-remount-fs.service
ConditionPathExists=!/var/log/dvt-coldboot-stacks.once

[Service]
Type=simple
ExecStart=/bin/bash /root/dvt-coldboot-stacks-guest.sh
'''


def digest(path):
    with path.open('rb') as source:
        return hashlib.file_digest(source, 'sha256').hexdigest()


def add_initcall_debug(original):
    """保留配置其余字节，每条原 linux 命令仅追加一个内核参数。"""
    lines = original.decode('utf-8').splitlines(keepends=True)
    count = 0
    changed = []
    for line in lines:
        if re.match(r'^\s*linux(?:efi)?\s+', line):
            body = line.rstrip('\r\n')
            assert not re.search(r'(^|\s)initcall_debug(?:=\S*)?(\s|$)', body), 'already instrumented kernel command'
            changed.append(body + ' initcall_debug' + line[len(body):])
            count += 1
        else:
            changed.append(line)
    assert count > 0, 'no GRUB linux command found'
    return ''.join(changed).encode('utf-8'), count


def instrument_overlay():
    base = WORK / 'base.qcow2'
    disk = WORK / 'disk.qcow2'
    record = {'diagnostic_only': True, 'acceptance_evidence': False,
              'change': 'append initcall_debug and install bounded root-guest observer in work overlay',
              'partition': 13, 'grub_path': GRUB_PATH, 'commands': [], 'errors': []}
    receipt = EVIDENCE / 'coldboot-instrumentation.json'
    original_error = None
    connection_attempted = False

    def command(argv, name):
        with (EVIDENCE / name).open('wb') as log:
            result = subprocess.run(argv, stdout=log, stderr=subprocess.STDOUT, timeout=60)
        record['commands'].append({'log': name, 'returncode': result.returncode})
        result.check_returncode()

    def debugfs(operation, name, write=False, partition=PARTITION):
        argv = ['sudo', 'debugfs'] + (['-w'] if write else [])
        command(argv + ['-R', operation, partition], name)

    def quoted(path):
        return '"' + str(path).replace('\\', '\\\\').replace('"', '\\"') + '"'

    try:
        assert base.is_file() and disk.is_file()
        assert not Path('/sys/block/nbd0/pid').exists(), 'diagnostic NBD device is already connected'
        record['base_sha256_before'] = digest(base)
        record['overlay_sha256_before'] = digest(disk)
        # 超时可能发生在连接已建立之后；finally 仍尝试断开本次独占设备。
        connection_attempted = True
        command(['sudo', 'qemu-nbd', '--format=qcow2', '--connect=' + DEVICE, str(disk)], 'coldboot-nbd-connect.log')
        deadline = time.monotonic() + 15
        while not Path(PARTITION).exists() and time.monotonic() < deadline:
            time.sleep(0.1)
        assert Path(PARTITION).exists(), 'expected boot partition 13 is absent'
        command(['sudo', 'blkid', '-p', '-s', 'TYPE', '-o', 'value', PARTITION], 'coldboot-partition-type.log')
        assert (EVIDENCE / 'coldboot-partition-type.log').read_text().strip() == 'ext4'
        debugfs('stat ' + GRUB_PATH, 'coldboot-grub-stat-before.log')
        metadata = (EVIDENCE / 'coldboot-grub-stat-before.log').read_text()
        mode = re.search(r'Type:\s+regular\s+Mode:\s+([0-7]+)', metadata)
        owner = re.search(r'User:\s+(\d+)\s+Group:\s+(\d+)', metadata)
        assert mode and owner, 'GRUB file must be a regular file with known ownership'
        before = EVIDENCE / 'coldboot-grub-before.cfg'
        debugfs('dump ' + GRUB_PATH + ' ' + quoted(before), 'coldboot-grub-dump-before.log')
        original = before.read_bytes()
        modified, count = add_initcall_debug(original)
        candidate = WORK / 'grub-initcall-debug.cfg'
        candidate.write_bytes(modified)
        record.update(kernel_commands=count, original_mode=mode[1], original_uid=int(owner[1]), original_gid=int(owner[2]),
                      grub_sha256_before=hashlib.sha256(original).hexdigest(),
                      grub_sha256_expected=hashlib.sha256(modified).hexdigest())
        debugfs('rm ' + GRUB_PATH, 'coldboot-grub-remove.log', write=True)
        debugfs('write ' + quoted(candidate) + ' ' + GRUB_PATH, 'coldboot-grub-write.log', write=True)
        for field, value in [('mode', '0' + format(stat.S_IFREG | int(mode[1], 8), 'o')),
                             ('uid', owner[1]), ('gid', owner[2])]:
            debugfs('set_inode_field ' + GRUB_PATH + ' ' + field + ' ' + value,
                    'coldboot-grub-restore-' + field + '.log', write=True)
        after = EVIDENCE / 'coldboot-grub-after.cfg'
        debugfs('dump ' + GRUB_PATH + ' ' + quoted(after), 'coldboot-grub-dump-after.log')
        assert after.read_bytes() == modified, 'GRUB readback differs from diagnostic candidate'
        debugfs('stat ' + GRUB_PATH, 'coldboot-grub-stat-after.log')
        after_metadata = (EVIDENCE / 'coldboot-grub-stat-after.log').read_text()
        assert re.search(r'Type:\s+regular\s+Mode:\s+([0-7]+)', after_metadata)[1] == mode[1]
        assert re.search(r'User:\s+(\d+)\s+Group:\s+(\d+)', after_metadata).groups() == owner.groups()
        record['grub_sha256_after'] = digest(after)
        command(['sudo', 'blkid', '-p', '-s', 'TYPE', '-o', 'value', ROOT_PARTITION],
                'coldboot-root-partition-type.log')
        assert (EVIDENCE / 'coldboot-root-partition-type.log').read_text().strip() == 'ext4'
        unit_source = WORK / 'dvt-coldboot-stacks.service'
        unit_source.write_text(UNIT)
        record['observer_files'] = []
        for source, target, mode in [
                (ROOT / 'tests/arm-coldboot-stacks-guest.sh', '/root/dvt-coldboot-stacks-guest.sh', '0100700'),
                (unit_source, '/etc/systemd/system/dvt-coldboot-stacks.service', '0100644')]:
            label = source.name
            debugfs('stat ' + target, 'observer-before-' + label + '.log', partition=ROOT_PARTITION)
            assert 'File not found' in (EVIDENCE / ('observer-before-' + label + '.log')).read_text(), target
            debugfs('write ' + quoted(source) + ' ' + target, 'observer-write-' + label + '.log',
                    write=True, partition=ROOT_PARTITION)
            for field, value in [('mode', mode), ('uid', '0'), ('gid', '0')]:
                debugfs('set_inode_field ' + target + ' ' + field + ' ' + value,
                        'observer-' + field + '-' + label + '.log', write=True, partition=ROOT_PARTITION)
            readback = EVIDENCE / ('observer-readback-' + label)
            debugfs('dump ' + target + ' ' + quoted(readback), 'observer-dump-' + label + '.log',
                    partition=ROOT_PARTITION)
            assert readback.read_bytes() == source.read_bytes(), target
            debugfs('stat ' + target, 'observer-after-' + label + '.log', partition=ROOT_PARTITION)
            metadata = (EVIDENCE / ('observer-after-' + label + '.log')).read_text()
            assert re.search(r'Type:\s+regular\s+Mode:\s+([0-7]+)', metadata)[1] == mode[-4:]
            assert re.search(r'User:\s+(\d+)\s+Group:\s+(\d+)', metadata).groups() == ('0', '0')
            record['observer_files'].append({'path': target, 'sha256': digest(readback), 'mode': mode})
        link = '/etc/systemd/system/sysinit.target.wants/dvt-coldboot-stacks.service'
        debugfs('stat ' + link, 'observer-link-before.log', partition=ROOT_PARTITION)
        assert 'File not found' in (EVIDENCE / 'observer-link-before.log').read_text()
        debugfs('symlink ' + link + ' ../dvt-coldboot-stacks.service', 'observer-link-write.log',
                write=True, partition=ROOT_PARTITION)
        debugfs('stat ' + link, 'observer-link-after.log', partition=ROOT_PARTITION)
        assert 'Fast link dest: "../dvt-coldboot-stacks.service"' in (EVIDENCE / 'observer-link-after.log').read_text()
    except BaseException as error:
        original_error = error
        record['errors'].append(type(error).__name__ + ': ' + str(error))
        raise
    finally:
        try:
            if connection_attempted:
                command(['sudo', 'qemu-nbd', '--disconnect', DEVICE], 'coldboot-nbd-disconnect.log')
                assert not Path('/sys/block/nbd0/pid').exists(), 'diagnostic NBD device remains connected'
            record['base_sha256_after'] = digest(base)
            assert record['base_sha256_after'] == record['base_sha256_before'], 'base image changed'
            record['overlay_sha256_after'] = digest(disk)
        except BaseException as cleanup_error:
            record['errors'].append(type(cleanup_error).__name__ + ': ' + str(cleanup_error))
            if original_error is None:
                raise
        finally:
            receipt.write_text(json.dumps(record, indent=2))


def main():
    assert len(sys.argv) == 1, 'fixed diagnostic entry takes no arguments'
    spec = importlib.util.spec_from_file_location('arm_coldboot_platform_vm', ROOT / 'tests/platform-vm.py')
    runner = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(runner)
    parse_arguments = runner.parse_arguments
    runner.parse_arguments = lambda: parse_arguments([
        '--platform', 'ubuntu2604', '--arch', 'arm64', '--resource-profile', 'adaptive'])
    original_collect = runner.collect_guest_evidence
    observer_collected = False

    def collect_with_journal(evidence, ssh, name):
        nonlocal observer_collected
        status = {'diagnostic_only': True}
        try:
            with (evidence / (name + '-journal.jsonl')).open('wb') as output, \
                    (evidence / (name + '-journal-ssh.log')).open('wb') as errors:
                result = subprocess.run(ssh + ['journalctl -b --no-pager -o json'],
                                        stdout=output, stderr=errors, timeout=30)
            status['returncode'] = result.returncode
        except (subprocess.SubprocessError, OSError) as error:
            status.update(error=type(error).__name__, message=str(error))
        try:
            (evidence / (name + '-journal-status.json')).write_text(json.dumps(status, indent=2))
        except OSError as error:
            print('Diagnostic journal status incomplete:', error, flush=True)
        if not observer_collected:
            observer_status = {'diagnostic_only': True}
            try:
                with (evidence / 'coldboot-guest-observer.tar').open('wb') as output, \
                        (evidence / 'coldboot-guest-observer-ssh.log').open('wb') as errors:
                    command = ('set -- dvt-coldboot-stacks.log dvt-coldboot-stacks.once; '
                               'for f in dvt-coldboot-kallsyms.log dvt-coldboot-modules.log; do '
                               'if test -f "/var/log/$f"; then set -- "$@" "$f"; fi; done; '
                               'tar -cf - -C /var/log "$@"')
                    result = subprocess.run(ssh + [command], stdout=output, stderr=errors, timeout=30)
                observer_status['returncode'] = result.returncode
                observer_collected = result.returncode == 0
            except (subprocess.SubprocessError, OSError) as error:
                observer_status.update(error=type(error).__name__, message=str(error))
            try:
                (evidence / 'coldboot-guest-observer-status.json').write_text(json.dumps(observer_status, indent=2))
            except OSError as error:
                print('Diagnostic observer status incomplete:', error, flush=True)
        return original_collect(evidence, ssh, name)

    launched = False
    stop = threading.Event()
    observer = None
    host_spec = importlib.util.spec_from_file_location('coldboot_stack_host', ROOT / 'tests/arm-coldboot-stacks-host.py')
    host = importlib.util.module_from_spec(host_spec)
    host_spec.loader.exec_module(host)

    class DiagnosticSubprocess:
        def __getattr__(self, name):
            return getattr(subprocess, name)

        def Popen(self, argv, **kwargs):
            nonlocal launched, observer
            assert not launched, 'unexpected additional QEMU launch'
            assert Path(argv[0]).name == 'qemu-system-aarch64'
            assert f'file={WORK / "disk.qcow2"},if=virtio,format=qcow2' in argv
            instrument_overlay()
            # 仅为宿主观察器标出两条 TCG 线程，便于在真实等待期间触发 GDB。
            vm = subprocess.Popen([*argv, '-name', 'debug-threads=on'], **kwargs)
            launched = True
            observer = threading.Thread(target=host.observe, args=(vm, EVIDENCE / 'serial.log', EVIDENCE, stop), daemon=True)
            try:
                observer.start()
            except RuntimeError as error:
                print('Diagnostic host observer could not start:', error, flush=True)
                observer = None
            return vm

    runner.collect_guest_evidence = collect_with_journal
    runner.subprocess = DiagnosticSubprocess()
    print('DIAGNOSTIC ONLY: original lifecycle with bounded guest/host stacks; not release acceptance', flush=True)
    try:
        runner.main()
    except BaseException as error:
        # 原 runner 在 Popen 之前尚未进入取证 finally；保留准备失败的工作磁盘。
        if not launched and not Path('/sys/block/nbd0/pid').exists() and \
                (WORK / 'disk.qcow2').is_file() and (WORK / 'base.qcow2').is_file():
            runner.preserve_failed_guest(WORK, EVIDENCE, error)
        raise
    finally:
        stop.set()
        if observer is not None:
            observer.join(timeout=15)
            if observer.is_alive():
                try:
                    (EVIDENCE / 'observer-stop-error.txt').write_text('Host observer did not stop within 15 seconds; inspect sampler status.\n')
                except OSError as error:
                    print('Diagnostic observer stop status incomplete:', error, flush=True)


if __name__ == '__main__':
    main()
