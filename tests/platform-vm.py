#!/usr/bin/env python3
"""在 CI runner 内创建隔离 QEMU 客体，验证原生平台与两次真实重启。"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
TAKEOVER_PROFILES = {
    ('debian13', 'amd64', 'legacy'): ('debian13-1c1g', 1),
    ('debian13', 'arm64', 'adaptive'): ('debian13-adaptive', 0),
}


def run(argv, **kwargs):
    return subprocess.run(argv, check=True, **kwargs)


def parse_arguments(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('--platform', choices=['debian12', 'debian13', 'ubuntu2404', 'ubuntu2604'], required=True)
    parser.add_argument('--arch', choices=['amd64', 'arm64'], required=True)
    parser.add_argument('--resource-profile', choices=['adaptive', 'legacy'], default='adaptive')
    parser.add_argument('--migration-source', choices=['0.2.0-rc.4', '0.2.0-rc.5', '0.3.0-rc.2', '0.3.0', '0.3.1-rc.1', '0.3.1', '0.3.2-rc.1', '0.3.2'])
    parser.add_argument('--ubuntu-release-upgrade-source', choices=['0.3.0-rc.2', '0.3.0', '0.3.1-rc.1', '0.3.1', '0.3.2-rc.1', '0.3.2'],
                        help='verify old-version restore and fresh target apply on the same Ubuntu release')
    parser.add_argument('--takeover-release-upgrade-source', choices=['0.3.2-rc.1', '0.3.2'],
                        help='verify pinned 0.3.2-series takeover rollback and fresh, explicitly authorized target takeover')
    parser.add_argument('--frozen-stable020-exit-source', action='store_true',
                        help='verify only frozen 0.2.0 Debian 13 amd64 adaptive/no-swap exit and fresh apply')
    parser.add_argument('--verify-public-release', action='store_true',
                        help='verify the checkout-pinned public installer in a supported source guest')
    parser.add_argument('--sysctl-takeover', action='store_true',
                        help='verify takeover on Debian 13 amd64 legacy with 1024 MiB swap or arm64 adaptive without swap')
    args = parser.parse_args(argv)
    if args.sysctl_takeover:
        if args.migration_source or args.ubuntu_release_upgrade_source or args.frozen_stable020_exit_source or args.takeover_release_upgrade_source or args.verify_public_release:
            parser.error('sysctl takeover cannot be combined with a migration or public-release mode')
        if (args.platform, args.arch, args.resource_profile) not in TAKEOVER_PROFILES:
            parser.error('sysctl takeover requires Debian 13 amd64 legacy or arm64 adaptive')
    if args.verify_public_release and not (args.migration_source or args.ubuntu_release_upgrade_source or args.takeover_release_upgrade_source):
        parser.error('public release verification requires a supported source mode')
    if args.migration_source:
        if args.platform not in ('debian12', 'debian13') or args.arch != 'amd64':
            parser.error('migration fixture requires Debian amd64')
        if args.resource_profile == 'adaptive' and (args.platform != 'debian13' or args.migration_source not in ('0.2.0-rc.4', '0.3.0')):
            parser.error('adaptive no-swap migration fixture requires Debian 13 rc.4 or 0.3.0')
    if args.ubuntu_release_upgrade_source:
        if args.migration_source or args.takeover_release_upgrade_source:
            parser.error('Ubuntu restore/fresh-apply is separate from checkpoint migration')
        if args.platform not in ('ubuntu2404', 'ubuntu2604') or args.resource_profile != 'adaptive':
            parser.error('Ubuntu restore/fresh-apply requires an Ubuntu adaptive profile')
    if args.frozen_stable020_exit_source:
        if args.migration_source or args.ubuntu_release_upgrade_source or args.takeover_release_upgrade_source or args.verify_public_release:
            parser.error('frozen 0.2.0 exit/fresh-apply cannot be combined with another source mode')
        if (args.platform, args.arch, args.resource_profile) != ('debian13', 'amd64', 'adaptive'):
            parser.error('frozen 0.2.0 exit/fresh-apply requires Debian 13 amd64 adaptive')
    if args.takeover_release_upgrade_source:
        if args.migration_source or args.ubuntu_release_upgrade_source or args.frozen_stable020_exit_source or args.sysctl_takeover:
            parser.error('takeover restore/fresh-apply cannot be combined with another source mode')
        if (args.platform, args.arch, args.resource_profile) != ('debian13', 'amd64', 'legacy'):
            parser.error('takeover restore/fresh-apply requires Debian 13 amd64 legacy')
    return args


def guest_phase_command(args, phase):
    script = ('takeover-release-upgrade-guest.sh' if args.takeover_release_upgrade_source else
              'external-sysctl-guest.sh' if args.sysctl_takeover else
              'stable020-release-upgrade-guest.sh' if args.frozen_stable020_exit_source else
              'migration-guest.sh' if args.migration_source else
              'ubuntu-release-upgrade-guest.sh' if args.ubuntu_release_upgrade_source else
              'platform-guest.sh')
    command = 'bash /root/dvt-bundle/tests/' + script + ' ' + phase
    if args.sysctl_takeover:
        _, swap = TAKEOVER_PROFILES[(args.platform, args.arch, args.resource_profile)]
        command = 'ENABLE_SWAP=' + str(swap) + (' SWAP_MB=1024 ' if swap else ' ') + command
        command += ' ' + ' '.join((args.platform, args.arch, args.resource_profile))
    elif args.migration_source:
        command += ' ' + args.resource_profile
    if args.verify_public_release:
        command += ' public-release'
    return command


def verify_takeover_contract(args, observed):
    profile, swap = TAKEOVER_PROFILES[(args.platform, args.arch, args.resource_profile)]
    expected = {'platform': args.platform, 'arch': args.arch, 'resource_profile': args.resource_profile,
                'profile_id': profile, 'enable_swap': swap, 'swap_size_mib': 1024 if swap else 0}
    assert type(observed) is dict and set(observed) == set(expected), 'guest takeover contract fields mismatch'
    assert all(type(observed[key]) is type(value) and observed[key] == value for key, value in expected.items()), \
        ('guest takeover contract mismatch', observed, expected)


def collect_guest_evidence(evidence, ssh, name):
    """归档失败单独记账；调用方决定是否传播异常，避免覆盖原始门禁。"""
    error = None
    with (evidence / (name + '.tar')).open('wb') as archive, \
            (evidence / (name + '-ssh.log')).open('wb') as log:
        try:
            result = subprocess.run(ssh + ['tar -cf - -C /root dvt-evidence'],
                                    stdout=archive, stderr=log, timeout=30)
            status = {'returncode': result.returncode}
            if result.returncode:
                error = subprocess.CalledProcessError(result.returncode, result.args)
        except (subprocess.SubprocessError, OSError) as caught:
            error = caught
            status = {'error': type(caught).__name__, 'message': str(caught)}
    (evidence / (name + '.json')).write_text(json.dumps(status, indent=2))
    return error


def preserve_failed_guest(work, evidence, error):
    """QEMU 停止后移动原始磁盘链；不复制 seed 或 SSH 客户端私钥。"""
    try:
        target = evidence / 'failed-guest'
        target.mkdir()
        status = {'failure': type(error).__name__, 'message': str(error),
                  'original_backing_file': str(work / 'base.qcow2'), 'errors': []}
        # 同一文件系统内移动，不要求额外一份 guest 磁盘的可用空间。
        for name in ('disk.qcow2', 'base.qcow2'):
            try:
                (work / name).rename(target / name)
            except OSError as caught:
                status['errors'].append(name + ': ' + str(caught))
                # base 搬移失败时撤回 overlay，保留原绝对 backing 链。
                if name == 'base.qcow2':
                    try:
                        (target / 'disk.qcow2').rename(work / 'disk.qcow2')
                    except OSError as restore_error:
                        status['errors'].append('return overlay: ' + str(restore_error))
                break
        # 只改 backing 路径元数据，内容仍指向同一份已校验 base；不做修复/挂载。
        status['relative_backing_ready'] = False
        try:
            if all((target / name).is_file() for name in ('disk.qcow2', 'base.qcow2')):
                with (target / 'rebase.log').open('wb') as log:
                    run(['qemu-img', 'rebase', '-u', '-f', 'qcow2', '-F', 'qcow2',
                         '-b', 'base.qcow2', str(target / 'disk.qcow2')],
                        stdout=log, stderr=subprocess.STDOUT, timeout=30)
                status['relative_backing_ready'] = True
        except (subprocess.SubprocessError, OSError) as caught:
            status['errors'].append(type(caught).__name__ + ': ' + str(caught))
        (target / 'preservation.json').write_text(json.dumps(status, indent=2))
    except Exception as caught:
        # 取证失败不能将生命周期失败替换为新的异常或成功。
        print('Failed to preserve guest disk:', caught, flush=True)


def main():
    args = parse_arguments()
    source_version = args.migration_source or args.ubuntu_release_upgrade_source or args.takeover_release_upgrade_source or ('0.2.0' if args.frozen_stable020_exit_source else None)
    work = ROOT / '.tmp/platform-vm'
    work.mkdir(parents=True, exist_ok=False)
    evidence = work / 'evidence'
    evidence.mkdir()
    os.chmod(work, 0o700)
    spec = json.loads((ROOT / 'tests/platform-images.json').read_text())[args.platform][args.arch]
    (evidence / 'image.json').write_text(json.dumps(spec, indent=2))
    image = work / 'base.qcow2'
    urllib.request.urlretrieve(spec['url'], image)
    with image.open('rb') as f:
        digest = hashlib.file_digest(f, spec['algorithm']).hexdigest()
    assert digest == spec['digest'], 'official image checksum mismatch'
    run(['qemu-img', 'create', '-f', 'qcow2', '-F', 'qcow2', '-b', str(image), str(work / 'disk.qcow2'), '12G'])
    for name in ('client', 'host'):
        run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(work / name)])
    user_data = {
        'disable_root': False, 'ssh_pwauth': False,
        'users': [{'name': 'root', 'lock_passwd': True,
                   'ssh_authorized_keys': [(work / 'client.pub').read_text().strip()]}],
        'ssh_keys': {'ed25519_private': (work / 'host').read_text(),
                     'ed25519_public': (work / 'host.pub').read_text().strip()},
        'package_update': True,
        'packages': ['jq', 'iproute2', 'procps', 'kmod', 'util-linux', 'python3', 'curl'],
        'runcmd': [['touch', '/root/dvt-cloud-ready']],
    }
    if args.sysctl_takeover:
        user_data['packages'].append('e2fsprogs')
    if args.platform == 'ubuntu2604':
        # 固定26.04镜像manifest已含全部依赖；验证镜像原生工具，不借用24.04包。
        user_data.update(package_update=False, package_upgrade=False, packages=[])
        user_data['runcmd'] = [['bash', '-ec', 'for tool in jq ip tc sysctl modprobe swapon python3 curl; do command -v "$tool"; done\ntouch /root/dvt-cloud-ready']]
    if args.platform == 'ubuntu2404' and args.arch == 'arm64':
        # Ubuntu 的 universe/翻译/DEP-11 索引在 TCG 下使准备阶段超过 25 分钟。
        # runner 与客体同为 Ubuntu 24.04 ARM64；仅提前取得 jq 的三个官方 deb，
        # 不替换客体内核、用户态或项目生命周期行为。
        runner_os = dict(line.split('=', 1) for line in Path('/etc/os-release').read_text().splitlines() if '=' in line)
        assert runner_os.get('ID', '').strip('"') == 'ubuntu'
        assert runner_os.get('VERSION_ID', '').strip('"') == '24.04'
        dependencies = work / 'guest-dependencies'
        dependencies.mkdir()
        try:
            run(['apt-get', 'download', 'jq:arm64', 'libjq1:arm64', 'libonig5:arm64'],
                cwd=dependencies, timeout=120)
        except subprocess.TimeoutExpired as error:
            raise RuntimeError('Ubuntu ARM guest dependency download exceeded 120 seconds') from error
        packages = sorted(dependencies.glob('*.deb'))
        assert len(packages) == 3, 'unexpected Ubuntu jq dependency set'
        records = []
        user_data.update(package_update=False, package_upgrade=False, packages=[], write_files=[])
        for package in packages:
            arch = subprocess.check_output(['dpkg-deb', '-f', str(package), 'Architecture'], text=True).strip()
            assert arch == 'arm64', 'guest dependency architecture mismatch'
            content = package.read_bytes()
            records.append({'file': package.name, 'arch': arch, 'sha256': hashlib.sha256(content).hexdigest()})
            user_data['write_files'].append({'path': '/root/dvt-dependencies/' + package.name,
                                             'permissions': '0600', 'encoding': 'b64',
                                             'content': base64.b64encode(content).decode('ascii')})
        (evidence / 'guest-dependencies.json').write_text(json.dumps(records, indent=2))
        user_data['runcmd'] = [['bash', '-ec', '''dpkg -i /root/dvt-dependencies/*.deb
for tool in jq ip tc sysctl modprobe swapon python3 curl; do command -v "$tool"; done
touch /root/dvt-cloud-ready''']]
    (work / 'user-data').write_text('#cloud-config\n' + json.dumps(user_data))
    (work / 'meta-data').write_text('instance-id: dvt-lifecycle\nlocal-hostname: dvt-ci\n')
    run(['cloud-localds', str(work / 'seed.img'), str(work / 'user-data'), str(work / 'meta-data')])
    (work / 'known-hosts').write_text('[127.0.0.1]:2222 ' + (work / 'host.pub').read_text())
    ssh = ['ssh', '-i', str(work / 'client'), '-o', 'BatchMode=yes', '-o', 'IdentitiesOnly=yes',
           '-o', 'StrictHostKeyChecking=yes', '-o', 'UserKnownHostsFile=' + str(work / 'known-hosts'),
           '-o', 'ConnectTimeout=5', '-p', '2222', 'root@127.0.0.1']
    qemu = ['qemu-system-' + ('x86_64' if args.arch == 'amd64' else 'aarch64')]
    kvm = os.access('/dev/kvm', os.R_OK | os.W_OK)
    cpu = 'host' if kvm else ('max' if args.arch == 'arm64' else 'qemu64')
    if not kvm and args.platform == 'ubuntu2404' and args.arch == 'arm64':
        # Ubuntu 的 PAC 指令在 TCG 默认 QARMA5 下使启动与生命周期超时。
        # 只在隔离功能客体使用 QEMU 的快速实现，保留 PAuth 能力和所有断言；
        # 不据此证明硬件性能或指针认证的密码强度。
        # https://github.com/qemu/qemu/blob/v8.2.2/docs/system/arm/cpu-features.rst
        cpu = 'max,pauth-impdef=on'
    elif not kvm and args.platform == 'ubuntu2604' and args.arch == 'arm64':
        # 26.04 失败磁盘副本对照中，关闭软件 PAC 缩短了 udev 设备就绪时间。
        # 隔离功能矩阵不验证 PAuth；仅关闭该模拟能力，保留其余 max 特性、
        # 客体资源、系统设备期限及全部生命周期断言。KVM 不受影响。
        cpu = 'max,pauth=off'
    qemu += ['-accel', 'kvm' if kvm else 'tcg', '-cpu', cpu]
    if args.arch == 'arm64':
        qemu += ['-machine', 'virt', '-bios', '/usr/share/qemu-efi-aarch64/QEMU_EFI.fd']
    # KVM 覆盖 4C4G；TCG 的 ARM 客体用 2C1.5G 降低软件模拟内存初始化开销。
    # 两者都超出旧组合表；更大 RAM 的封顶另有架构无关的边界回归。
    vcpus, ram_mib = (4, 4096) if kvm else (2, 1536)
    if args.resource_profile == 'legacy':
        vcpus, ram_mib = 1, 1024
    elif args.migration_source or args.frozen_stable020_exit_source:
        # 对应首台只读样本的 2C/约 1G adaptive + 无 swap；不模拟云厂商硬件。
        vcpus, ram_mib = 2, 1024
    qemu += ['-smp', str(vcpus), '-m', str(ram_mib), '-nographic',
             '-drive', f'file={work / "disk.qcow2"},if=virtio,format=qcow2',
             '-drive', f'file={work / "seed.img"},if=virtio,format=raw',
             '-nic', ('user,ipv6=off,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22'
                      if args.frozen_stable020_exit_source else
                      'user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22')]
    (evidence / 'hypervisor.json').write_text(json.dumps({'arch': args.arch, 'acceleration': 'kvm' if kvm else 'tcg',
                                                       'vcpus': vcpus, 'ram_mib': ram_mib,
                                                       'resource_profile': args.resource_profile, 'cpu': cpu,
                                                       'user_network_ipv6': not args.frozen_stable020_exit_source}))
    serial = (evidence / 'serial.log').open('wb')
    vm = subprocess.Popen(qemu, stdout=serial, stderr=subprocess.STDOUT)

    def wait_guest(command, timeout=1500):
        deadline = time.monotonic() + timeout
        last_error = ''
        while time.monotonic() < deadline:
            if vm.poll() is not None:
                raise RuntimeError('QEMU exited; see serial.log')
            try:
                result = subprocess.run(ssh + [command], stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=45)
            except subprocess.TimeoutExpired:
                # TCG 冷启动可能在建立连接后长时间等待 CPU；仍受整轮期限约束。
                last_error = 'SSH command exceeded 45 seconds'
                continue
            if b'REMOTE HOST IDENTIFICATION HAS CHANGED' in result.stderr:
                raise RuntimeError('guest host key mismatch')
            if result.returncode == 0:
                return result.stdout.decode().strip()
            last_error = result.stderr.decode(errors='replace')
            time.sleep(5)
        try:
            (evidence / 'readiness-timeout.json').write_text(json.dumps(
                {'command': command, 'timeout_seconds': timeout, 'last_ssh_error': last_error}, indent=2))
        except OSError as error:
            print('Readiness timeout evidence incomplete:', error, flush=True)
        raise TimeoutError('guest readiness timeout; see serial.log')

    def phase(name):
        print('START guest phase', name, flush=True)
        path = evidence / (name + '.log')
        try:
            with path.open('wb') as log:
                guest_command = guest_phase_command(args, name)
                run(ssh + [guest_command], stdout=log, stderr=subprocess.STDOUT, timeout=600)
            if args.sysctl_takeover:
                observed = json.loads(wait_guest('cat /root/dvt-evidence/takeover-contract.json'))
                verify_takeover_contract(args, observed)
                (evidence / 'takeover-contract.json').write_text(json.dumps(observed, indent=2))
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            print(path.read_text(errors='replace'), flush=True)
            raise
        print('PASS guest phase', name, flush=True)

    reboot_count = 0

    def reboot():
        nonlocal reboot_count
        old_boot = wait_guest('cat /proc/sys/kernel/random/boot_id')
        reboot_count += 1
        name = 'before-reboot-' + str(reboot_count)
        try:
            collect_guest_evidence(evidence, ssh, name)
            with (evidence / (name + '-boot.log')).open('wb') as log:
                subprocess.run(ssh + [
                    'cat /etc/fstab; lsblk -f; blkid; ls -l /dev/disk/by-label; '
                    'systemctl --failed --no-pager; '
                    'systemctl status boot.mount boot-efi.mount systemd-udevd.service --no-pager; '
                    'journalctl -b --no-pager -o short-monotonic'],
                    stdout=log, stderr=subprocess.STDOUT, timeout=30)
        except (subprocess.SubprocessError, OSError) as error:
            print('Pre-reboot evidence incomplete:', error, flush=True)
        run(ssh + ['systemctl reboot'], timeout=20)
        wait_guest('test "$(cat /proc/sys/kernel/random/boot_id)" != ' + old_boot + ' && systemctl is-active ssh', timeout=600)

    failure = None
    try:
        print('Waiting for cloud-init and required guest dependencies', flush=True)
        wait_guest('test -f /root/dvt-cloud-ready')
        print('PASS guest readiness', flush=True)
        # tar stdin 只传固定资产和客体用例，避免复制私有临时材料。
        names = [line.split('  ', 1)[1] for line in (ROOT / 'SHA256SUMS').read_text().splitlines()]
        bundle = work / 'bundle.tar'
        run(['tar', '-cf', str(bundle), 'install.sh', 'SHA256SUMS', 'tests/platform-guest.sh',
             'tests/platform-htb-native.py', 'tests/migration-guest.sh',
             'tests/ubuntu-release-upgrade-guest.sh', 'tests/stable020-release-upgrade-guest.sh',
             'tests/takeover-release-upgrade-guest.sh', 'tests/public-release-install.sh',
             'tests/external-sysctl-guest.sh', *names], cwd=ROOT)
        with bundle.open('rb') as f:
            run(ssh + ['mkdir /root/dvt-bundle && tar --no-same-owner -xf - -C /root/dvt-bundle'], stdin=f)
        if source_version:
            source_dir = work / 'source'
            source_dir.mkdir()
            if args.frozen_stable020_exit_source:
                frozen = json.loads((ROOT / 'tests/frozen-stable020-source.json').read_text())
                assert frozen['version'] == source_version and len(frozen['commit']) == 40
                pins = frozen['files']
                base_url = 'https://raw.githubusercontent.com/alieismy/vps-tuning/' + frozen['commit'] + '/'
                (evidence / 'frozen-source.json').write_text(json.dumps(frozen, indent=2))
            else:
                pins = json.loads((ROOT / 'tests/migration-sources.json').read_text())[source_version]
                base_url = 'https://github.com/alieismy/vps-tuning/releases/download/v' + source_version + '/'
            def download(name, expected):
                target = source_dir / name
                target.parent.mkdir(parents=True, exist_ok=True)
                url_name = name if args.frozen_stable020_exit_source else Path(name).name
                urllib.request.urlretrieve(base_url + url_name, target)
                assert hashlib.sha256(target.read_bytes()).hexdigest() == expected, ('source checksum', name)
            for name, digest in pins.items():
                download(name, digest)
            for line in (source_dir / 'SHA256SUMS').read_text().splitlines():
                digest, name = line.split('  ', 1)
                assert not Path(name).is_absolute() and '..' not in Path(name).parts
                download(name, digest)
            (source_dir / 'VERSION').write_text(source_version)
            (evidence / 'source-pins.json').write_text(json.dumps(pins, indent=2))
            source_bundle = work / 'source.tar'
            run(['tar', '-cf', str(source_bundle), '-C', str(source_dir), '.'])
            with source_bundle.open('rb') as f:
                run(ssh + ['mkdir /root/dvt-source && tar --no-same-owner -xf - -C /root/dvt-source'], stdin=f)
            phase('source-apply')
            reboot()
            phase('source-verified')
            reboot()
            phase('target-apply')
            reboot()
            phase('target-verified')
            if args.ubuntu_release_upgrade_source or args.frozen_stable020_exit_source or args.takeover_release_upgrade_source:
                reboot()
                phase('after-target-rollback-reboot')
                result_label = ('fixed 0.3.2-series takeover source restore/fresh authorized takeover' if args.takeover_release_upgrade_source else 'fixed frozen 0.2.0 Debian source restore/fresh target apply' if args.frozen_stable020_exit_source else 'fixed Ubuntu source restore/fresh target apply') + ', four real guest reboots and target rollback'
            else:
                result_label = 'fixed-source migration, three real guest reboots and target rollback'
        else:
            phase('apply')
            reboot()
            phase('after-reboot')
            reboot()
            phase('after-rollback-reboot')
            result_label = ('external sysctl takeover lifecycle, two real guest reboots'
                            if args.sysctl_takeover else 'native lifecycle, two real guest reboots')
    except BaseException as error:
        failure = error
        raise
    finally:
        try:
            error = collect_guest_evidence(evidence, ssh, 'guest-evidence')
            if error is not None and failure is None:
                raise error
        except Exception as error:
            if failure is None:
                failure = error
                raise
            print('Final guest evidence incomplete:', error, flush=True)
        finally:
            vm.terminate()
            try:
                vm.wait(timeout=20)
            except subprocess.TimeoutExpired:
                vm.kill()
                vm.wait()
            serial.close()
            if failure is not None:
                preserve_failed_guest(work, evidence, failure)
    (evidence / 'COMPLETED').write_text('PASS ' + result_label + '\n')
    print('PASS', args.platform, args.arch, result_label, flush=True)


if __name__ == '__main__':
    main()
