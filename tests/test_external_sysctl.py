"""外部 sysctl 核心的隔离文件与故障测试，不调宿主内核。

Windows 的事务测试显式模拟 Linux 元数据、目录 fsync 和 inode 操作；
Linux root 使用真实元数据/文件同步，依赖命令只替代运行值与包数据库。
实际属性准入另由 NativeMetadata 测试，不能用 Windows 结果替代。
"""
import copy
import hashlib
import importlib.util
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('external_sysctl_under_test', ROOT / 'tools/external_sysctl.py')
e = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(e)
SOURCE = '/etc/sysctl.d/99-bbr-network.conf'
BASELINE_PATH = '/usr/lib/sysctl.d/50-default.conf'
BASELINE = {'path': BASELINE_PATH, 'key': 'net.core.default_qdisc', 'value': 'fq_codel',
            'package': 'linux-sysctl-defaults', 'action': 'preserve'}
SAMPLE = '''net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
# vm.swappiness=15 — light swap pressure (15 = mildly prefer keeping
# pages in RAM but allow occasional swap to free memory under
# pressure). 0 = "never swap until OOM" is fine on host-class
# hardware but causes thrashing on smaller cloud VMs that hit the
# memory limit unexpectedly. 15 is a widely-recommended balance for
# database / mixed workloads.
vm.swappiness = 15
# kernel.panic=-1 — on a panic, reboot IMMEDIATELY (no wait). A PVE
# template has no live operator to read the panic message anyway; the
# faster the VM recovers, the lower the customer's downtime. Positive
# values delay N seconds; 0 = halt forever; -1 = no delay.
kernel.panic = -1
# IPv6 Router Advertisements: accept and add default route on all
# interfaces (=2 keeps RA processing even when forwarding is on,
# which is the right default for cloud VMs that may NAT containers).
net.ipv6.conf.all.accept_ra = 2
net.ipv6.conf.default.accept_ra = 2
net.ipv6.conf.all.autoconf = 1
'''.encode()


class Interrupted(RuntimeError):
    pass


class FilesystemFixture(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.engine = e.Takeover(self.root)
        self.runtime = {key: ('4096 65536 16777216' if key.endswith(('tcp_rmem', 'tcp_wmem'))
                            else e.ALLOWED.get(key, '7')) for key in e.KEYS}
        self.runtime['vm.swappiness'] = '15'
        self.context = {'target': {'script_version': e.VERSION, 'script_sha256': 'a' * 64,
            'os_id': 'debian', 'os_version': '13', 'profile_id': 'debian13-1c1g',
            'boot_id': '12345678-1234-1234-1234-123456789abc'},
            'apply_intent': {'port_mbps': 500, 'target_rtt_ms': 100, 'buffer_mode': 'auto',
                'buffer_max_bytes': 16777216, 'swap_enabled': False, 'swap_mib': None,
                'proxy_units': [], 'proxy_units_explicit': False, 'require_proxy_service': False}}
        for directory in (*e.DIRECTORIES, '/var/lib/proxy-vps-tuning', '/var/lib/dpkg/alternatives'):
            self.engine.path(directory).mkdir(parents=True, exist_ok=True, mode=0o700)
        self.put(SOURCE, SAMPLE)
        self.state_path = self.engine.path('/var/lib/proxy-vps-tuning/state.json')
        self.state_path.write_bytes(e.canonical({'schema_version': 4, 'script_version': e.VERSION,
            'state': 'PREPARED', 'provider_sysctl_transfer': {'required': False, 'state': 'NOT_REQUIRED'},
            'swap': {'created_by_script': False, 'active': False, 'fstab_entry_created': False,
                     'creation_pending': False, 'size_mib': 0},
            'original_sysctls': dict(self.runtime), 'external_sysctl_takeover': None}))
        self.state_path.with_name('qdisc-original.json').write_bytes(b'{}\n')

    def put(self, logical, data):
        path = self.engine.path(logical)
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        path.write_bytes(data)
        path.chmod(0o644)
        return path

    def state(self):
        return e.loads(self.state_path.read_text())

    def set_state(self, state):
        self.state_path.write_bytes(e.canonical(state))

    def command(self, *args):
        if args[0] == 'sysctl':
            return subprocess.CompletedProcess(args, 0, self.runtime[args[-1]] + '\n', '')
        if args[0] == 'lsattr':
            return subprocess.CompletedProcess(args, 0, '--------------e------- ' + args[-1], '')
        if args[0] == 'findmnt':
            return subprocess.CompletedProcess(args, 0, 'ext4\n', '')
        if args[0] == 'dpkg-query':
            if args[1] == '--control-show':
                self.assertEqual(tuple(args[2:]), ('linux-sysctl-defaults', 'md5sums'))
                return subprocess.CompletedProcess(args, getattr(self, 'baseline_control_status', 0),
                    getattr(self, 'baseline_md5sums', ''), getattr(self, 'baseline_control_error', ''))
            if args[1] == '-S' and args[-1] in (BASELINE_PATH, str(self.engine.path(BASELINE_PATH))):
                owner = getattr(self, 'baseline_owner', 'linux-sysctl-defaults')
                return subprocess.CompletedProcess(args, getattr(self, 'baseline_owner_status', 0),
                    owner + ': ' + BASELINE_PATH + '\n', getattr(self, 'baseline_owner_error', ''))
            return subprocess.CompletedProcess(args, 1, '', 'dpkg-query: no path found matching pattern ' + args[-1])
        if args[0] == 'dpkg-divert':
            return subprocess.CompletedProcess(args, 0, '', '')
        raise AssertionError('unexpected host command: ' + repr(args))

    def install_baseline(self, data=b'# package default\n-net.core.default_qdisc = fq_codel\nkernel.panic = -1\n'):
        self.put(BASELINE_PATH, data)
        self.baseline_owner = 'linux-sysctl-defaults'
        self.baseline_md5sums = hashlib.md5(data).hexdigest() + '  usr/lib/sysctl.d/50-default.conf\n'
        return self.engine.path(BASELINE_PATH)


class ScannerTests(FilesystemFixture):
    def test_helper_and_profile_have_same_exact_seventeen_managed_keys(self):
        source = (ROOT / 'tools/profile-template.sh.in').read_text(encoding='utf-8')
        profile_keys = re.search(r'PROFILE_SYSCTL_KEYS=\((.*?)\n\)', source, re.S)[1].split()
        self.assertEqual(len(e.KEYS), 17)
        self.assertEqual(len(profile_keys), 17)
        self.assertEqual(set(e.KEYS), set(profile_keys))

    def test_exact_transform_keeps_all_unselected_bytes_and_final_newline(self):
        for raw in (SAMPLE, SAMPLE.rstrip(b'\n')):
            self.put(SOURCE, raw)
            keys, _, baselines = self.engine.selected(SOURCE, raw)
            self.assertEqual(baselines, [])
            actual = self.engine.transform(raw, keys)
            lines = raw.splitlines(keepends=True)
            expected = b''.join((e.PREFIX if line.rstrip(b'\n') in (
                b'net.core.default_qdisc = fq', b'net.ipv4.tcp_congestion_control = bbr',
                b'vm.swappiness = 15') else b'') + line for line in lines)
            self.assertEqual(actual, expected)
            self.assertEqual(actual.endswith(b'\n'), raw.endswith(b'\n'))
            self.assertIn(b'kernel.panic = -1\n# IPv6 Router Advertisements:', actual)
            self.assertEqual(next(x for x in keys if x['key'] == 'vm.swappiness')['target_value'], '20')

    def test_slash_minus_glob_inline_comment_and_duplicate_rejected(self):
        for line in (b'net/core/default_qdisc = fq', b'-net.core.default_qdisc = fq',
                     b'net.core.default_* = fq', b'net.core.default_qdisc = fq # inline',
                     b'net.core.default_qdisc = fq\nnet.core.default_qdisc = fq'):
            with self.subTest(line=line):
                self.put(SOURCE, line + b'\n')
                with self.assertRaises(e.Conflict):
                    self.engine.selected(SOURCE, line + b'\n')

    def test_other_file_managed_definition_rejected_even_for_different_key(self):
        for line in (b'vm.swappiness = 15\n', b'net.ipv4.tcp_rmem = 1 2 3\n',
                     b'net/ipv4/tcp_rmem = 1 2 3\n', b'net.ipv4.tcp_* = 1\n'):
            self.put('/run/sysctl.d/another.conf', line)
            with self.assertRaises(e.Conflict):
                self.engine.selected(SOURCE, SAMPLE)

    def test_slash_prefixed_competitors_cannot_bypass_inventory(self):
        for key in ('/vm/swappiness', '//vm/swappiness', 'vm//swappiness', 'vm..swappiness',
                    '-/vm/swappiness', '/[v]m/swappiness'):
            self.put('/run/sysctl.d/competitor.conf', (key + ' = 17\n').encode())
            with self.subTest(key=key), self.assertRaises(e.Conflict):
                self.engine.selected(SOURCE, SAMPLE)
        self.put('/run/sysctl.d/competitor.conf', b'kernel/panic = -1\n')
        self.assertEqual(len(self.engine.selected(SOURCE, SAMPLE)[0]), 3)

    def test_inventory_rejects_special_configuration_before_reading_it(self):
        special = self.put('/run/sysctl.d/special.conf', b'')
        real_stat, real_read = Path.stat, Path.read_bytes
        for kind in (stat.S_IFIFO, stat.S_IFCHR, stat.S_IFBLK, stat.S_IFSOCK, stat.S_IFDIR):
            def attributes(path, *args, **kwargs):
                item = real_stat(path, *args, **kwargs)
                if path == special:
                    values = list(item)
                    values[0] = kind | 0o644
                    return os.stat_result(values)
                return item
            def read(path):
                if path == special:
                    self.fail('inventory opened a special configuration object')
                return real_read(path)
            with self.subTest(kind=kind), patch.object(Path, 'stat', attributes), \
                 patch.object(Path, 'read_bytes', read):
                with self.assertRaisesRegex(e.Conflict, 'special sysctl configuration'):
                    self.engine.inventory(SOURCE)

    @unittest.skipIf(os.name == 'nt', 'requires native /dev/null and symlinks')
    def test_inventory_preserves_dev_null_mask_without_opening_it(self):
        mask = self.engine.path('/etc/sysctl.d/masked.conf')
        mask.symlink_to('/dev/null')
        self.put('/usr/lib/sysctl.d/masked.conf', b'vm.swappiness = 99\n')
        real_read = Path.read_bytes
        def read(path):
            if path == mask:
                self.fail('inventory opened the /dev/null mask')
            return real_read(path)
        with patch.object(Path, 'read_bytes', read):
            records, active = self.engine.inventory(SOURCE)
        hidden = next(item for item in records if item['logical'] == '/usr/lib/sysctl.d/masked.conf')
        self.assertEqual(hidden['loaders'], [])
        self.assertEqual(len(active), 3)

    @unittest.skipUnless(hasattr(os, 'mkfifo'), 'requires native FIFO')
    def test_inventory_refuses_native_fifo_without_opening_it(self):
        fifo = self.engine.path('/run/sysctl.d/pipe.conf')
        os.mkfifo(fifo)
        real_read = Path.read_bytes
        def read(path):
            if path == fifo:
                self.fail('inventory opened a FIFO')
            return real_read(path)
        with patch.object(Path, 'read_bytes', read), \
             self.assertRaisesRegex(e.Conflict, 'special sysctl configuration'):
            self.engine.inventory(SOURCE)

    def test_same_basename_shadow_stays_shadowed_and_is_recorded(self):
        self.put('/usr/lib/sysctl.d/99-bbr-network.conf', b'vm.swappiness = 99\n')
        selected, _, baselines = self.engine.selected(SOURCE, SAMPLE)
        self.assertEqual(len(selected), 3)
        self.assertEqual(baselines, [])
        records, _ = self.engine.inventory(SOURCE)
        hidden = next(x for x in records if x['logical'].startswith('/usr/lib/'))
        self.assertEqual(hidden['loaders'], [])
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)

    def test_unrelated_other_file_comments_do_not_change_digest(self):
        self.put('/run/sysctl.d/unrelated.conf', b'# one\nkernel.panic = -1\n')
        before = self.engine.selected(SOURCE, SAMPLE)[1]
        self.put('/run/sysctl.d/unrelated.conf', b'# changed\n# two\nkernel.panic = 0\n')
        self.assertEqual(before, self.engine.selected(SOURCE, SAMPLE)[1])

    def test_comment_added_before_shadowed_definition_does_not_change_digest(self):
        hidden = '/usr/lib/sysctl.d/99-bbr-network.conf'
        self.put(hidden, b'vm.swappiness = 99\n')
        before = self.engine.selected(SOURCE, SAMPLE)[1]
        self.put(hidden, b'# unrelated comment added\nvm.swappiness = 99\n')
        self.assertEqual(before, self.engine.selected(SOURCE, SAMPLE)[1])

    def test_unicode_line_separator_inside_comment_does_not_shift_lf_line_numbers(self):
        comment = '# comment with U+2028 \u2028 net.core.default_qdisc = pfifo_fast\n'.encode()
        raw = comment + b'net.core.default_qdisc = fq\nnet.ipv4.tcp_congestion_control = bbr\nvm.swappiness = 15'
        self.put(SOURCE, raw)
        keys, _, baselines = self.engine.selected(SOURCE, raw)
        self.assertEqual(baselines, [])
        self.assertEqual({item['line_number'] for item in keys}, {2, 3, 4})
        expected = comment + e.PREFIX + b'net.core.default_qdisc = fq\n' + e.PREFIX + b'net.ipv4.tcp_congestion_control = bbr\n' + e.PREFIX + b'vm.swappiness = 15'
        self.assertEqual(self.engine.transform(raw, keys), expected)

    @unittest.skipIf(os.name == 'nt', 'requires native directory symlinks')
    def test_lib_alias_deduplicates_one_physical_declaration(self):
        self.engine.path('/lib/sysctl.d').rmdir()
        self.engine.path('/lib/sysctl.d').symlink_to(self.engine.path('/usr/lib/sysctl.d'), target_is_directory=True)
        self.put('/usr/lib/sysctl.d/99-bbr-network.conf', b'vm.swappiness = 99\n')
        _, active = self.engine.inventory(SOURCE)
        self.assertEqual(len(active), 3)

    def test_source_path_is_restricted(self):
        for source in ('/tmp/a.conf', '/etc/sysctl.d/../a.conf', '/etc/sysctl.d/a/b.conf',
                       '/etc/sysctl.d/90-proxy-vps.conf', '/etc/sysctl.d/a.conf\n', '/etc/sysctl.d/a'):
            with self.subTest(source=source), self.assertRaises(e.Conflict):
                self.engine.source_path(source)

    def test_strict_json_rejects_duplicate_members(self):
        with self.assertRaises(e.Conflict):
            e.loads('{"phase":"PREPARED","phase":"TRANSFERRED"}')


@unittest.skipUnless(shutil.which('bash'), 'requires Bash')
class ProfileConflictScannerTests(FilesystemFixture):
    def report(self, setup=''):
        template = (ROOT / 'tools/profile-template.sh.in').read_text(encoding='utf-8')
        function = re.search(r'^report_sysctl_conflicts\(\) \{.*?^\}', template, re.M | re.S)[0]
        function = re.search(r'^sysctl_declaration_count\(\) \{.*?^\}', template, re.M | re.S)[0] + '\n' + function
        baseline = re.search(r'^ubuntu2404_qdisc_baseline_is_valid\(\) \{.*?^\}', template, re.M | re.S)
        script = ('set -Eeuo pipefail\nSYSCTL_SCAN_ROOT="$FIXTURE/etc"\n'
            'SYSCTL_FILE="$FIXTURE/etc/sysctl.d/99-bbr-network.conf"\n'
            'warn() { :; }; error() { :; }; stat() { echo 0; }\n'
            'PROFILE_SYSCTL_KEYS=(' + ' '.join(e.KEYS) + ')\n' + setup + '\n' +
            (baseline[0] if baseline else '') + '\n' + function + '\nreport_sysctl_conflicts\n')
        return subprocess.run(['bash'], input=script, text=True, capture_output=True,
            env={**os.environ, 'FIXTURE': self.root.as_posix()}, timeout=15)

    def noble_bufferbloat(self):
        # Ubuntu noble procps 2:4.0.4-4ubuntu3.2 的原始源码内容；不是实际 CI guest 的文件快照。
        # https://launchpad.net/ubuntu/+source/procps/2:4.0.4-4ubuntu3.2
        # debian.tar.xz SHA-256: 519e5cd39f4a8401dfd892134f3c5ccf5221f23fe32174393ce81cc45526f05e
        content = b'''# The Fair Queue CoDel packet scheduler is an across the board improvement to
# the default pfifo_fast qdisc. It reduces bottleneck delays, provides accurate
# RTT estimates to elephant TCP flows, and still allows shorter (sparser) flows
# like DNS, ARP, SYN, routing, etc packets priority access. For technical
# details, refer to https://www.bufferbloat.net/projects/codel/wiki/
#
# To fight bufferbloat, set it as the default qdisc in Ubuntu.
-net.core.default_qdisc = fq_codel
'''
        self.assertEqual(hashlib.sha256(content).hexdigest(),
                         '763c2e237645fb7c3fecf16a54479e49c39aab229c2a646a42f16c83b9dd2974')
        return content

    def noble_setup(self, content):
        return r'''
TARGET_OS_ID=ubuntu; TARGET_OS_VERSION=24.04
SYSCTL_FILE="$FIXTURE/etc/sysctl.d/90-proxy-vps.conf"
query_owner=procps; query_rc=0; query_flags=''; fixture_stat=0:1
stat() { printf '%s\n' "$fixture_stat"; }
dpkg-query() {
  case "$1" in
    -S) printf '%s: /etc/sysctl.d/10-bufferbloat.conf\n' "$query_owner" ;;
    -W) printf ' /etc/sysctl.d/10-bufferbloat.conf %s%s\n' "$query_md5" "$query_flags" ;;
    *) return 2 ;;
  esac
  return "$query_rc"
}
query_md5=''' + hashlib.md5(content).hexdigest() + '\n'

    def test_rollback_ownership_uses_the_preflight_declaration_forms(self):
        template = (ROOT / 'tools/profile-template.sh.in').read_text(encoding='utf-8')
        helper = re.search(r'^sysctl_declaration_count\(\) \{.*?^\}', template, re.M | re.S)[0]
        elsewhere = re.search(r'^sysctl_defined_elsewhere\(\) \{.*?^\}', template, re.M | re.S)[0]
        self.assertIn('sysctl_declaration_count "$key" "$file"', elsewhere)
        path = self.put('/etc/sysctl.d/99-provider.conf',
                        b'-net.core.somaxconn = 4096\n/net/ipv4//tcp_fastopen=3\nnet.core.[rw]mem_max = 1\n'
                        b'# net.ipv4.tcp_mtu_probing = 1\nvm.swappiness')
        script = (helper + '\nfor key in net.core.somaxconn net.ipv4.tcp_fastopen net.core.rmem_max '
                  'net.ipv4.tcp_mtu_probing vm.swappiness; do sysctl_declaration_count "$key" "$FIXTURE_FILE"; done\n')
        result = subprocess.run(['bash'], input=script, text=True, capture_output=True, timeout=15,
                                env={**os.environ, 'FIXTURE_FILE': path.as_posix()})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.split(), ['1', '1', '1', '0', '0'])

    def test_report_recognizes_official_noble_procps_bufferbloat_assignment(self):
        content = self.noble_bufferbloat()
        path = self.put('/etc/sysctl.d/10-bufferbloat.conf', content)
        self.assertEqual(self.report().returncode, 1)
        self.assertEqual(path.read_bytes(), content)
        self.put('/etc/sysctl.d/10-bufferbloat.conf', content.rsplit(b'-net.core.default_qdisc', 1)[0])
        self.assertEqual(self.report().returncode, 0)

    def test_official_noble_baseline_is_preserved_with_exact_package_registration(self):
        content = self.noble_bufferbloat()
        self.engine.source_path(SOURCE).unlink()
        path = self.put('/etc/sysctl.d/10-bufferbloat.conf', content)
        before = {str(p): p.read_bytes() for p in self.root.rglob('*') if p.is_file()}
        result = self.report(self.noble_setup(content))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(path.read_bytes(), content)
        self.assertEqual({str(p): p.read_bytes() for p in self.root.rglob('*') if p.is_file()}, before)

    def test_noble_baseline_refuses_registration_metadata_and_platform_drift(self):
        content = self.noble_bufferbloat()
        self.engine.source_path(SOURCE).unlink()
        path = self.put('/etc/sysctl.d/10-bufferbloat.conf', content)
        for drift in ('query_owner=another-package', 'query_rc=2', 'query_md5=' + '0' * 32,
                      "query_flags=' obsolete'", 'fixture_stat=1000:1', 'fixture_stat=0:2',
                      'TARGET_OS_ID=debian', 'TARGET_OS_VERSION=26.04',
                      'SYSCTL_FILE="$FIXTURE/etc/sysctl.d/05-proxy-vps.conf"'):
            with self.subTest(drift=drift):
                result = self.report(self.noble_setup(content) + drift + '\n')
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual(path.read_bytes(), content)
        path.write_bytes(content + b'# local comment edit\n')
        self.assertEqual(self.report(self.noble_setup(content)).returncode, 1)
        self.assertEqual(path.read_bytes(), content + b'# local comment edit\n')

    def test_noble_baseline_does_not_allow_other_sources_or_related_definitions(self):
        content = self.noble_bufferbloat()
        self.engine.source_path(SOURCE).unlink()
        path = self.put('/etc/sysctl.d/10-bufferbloat.conf', content)
        for changed in (content.replace(b'-net.core.default_qdisc', b'net.core.default_qdisc'),
                        content.replace(b'-net.core.default_qdisc', b'-net/core/default_qdisc'),
                        content + b'-net.core.default_qdisc = fq_codel\n',
                        content + b'vm.swappiness = 15\n'):
            path.write_bytes(changed)
            with self.subTest(content=changed[-60:]):
                self.assertEqual(self.report(self.noble_setup(changed)).returncode, 1)
                self.assertEqual(path.read_bytes(), changed)
        path.unlink()
        self.put('/etc/sysctl.d/11-bufferbloat.conf', content)
        self.assertEqual(self.report(self.noble_setup(content)).returncode, 1)

    @unittest.skipIf(os.name == 'nt', 'requires native symlinks')
    def test_noble_baseline_refuses_symlink_even_with_matching_package_content(self):
        content = self.noble_bufferbloat()
        self.engine.source_path(SOURCE).unlink()
        target = self.put('/etc/sysctl.d/11-bufferbloat.conf', content)
        self.engine.path('/etc/sysctl.d/10-bufferbloat.conf').symlink_to(target)
        self.assertEqual(self.report(self.noble_setup(content)).returncode, 1)

    def test_noble_late_alias_canonical_dedup_cannot_bypass_conflict(self):
        content = self.noble_bufferbloat()
        self.engine.source_path(SOURCE).unlink()
        self.put('/etc/sysctl.d/10-bufferbloat.conf', content)
        self.put('/etc/sysctl.d/99-bufferbloat.conf', content)
        # Portable readlink boundary fixture; the native test below uses a real symlink.
        setup = self.noble_setup(content) + r'''
readlink() {
  if [ "${@: -1}" = "$FIXTURE/etc/sysctl.d/99-bufferbloat.conf" ]; then
    command readlink -f "$FIXTURE/etc/sysctl.d/10-bufferbloat.conf"
  else command readlink "$@"; fi
}
'''
        self.assertEqual(self.report(setup).returncode, 1)

    def test_nonexempt_canonical_alias_keeps_single_conflict_diagnostic(self):
        content = b'net.core.default_qdisc = fq\n'
        self.put('/etc/sysctl.d/00-external.conf', content)
        self.put('/etc/sysctl.d/01-external-alias.conf', content)
        result = self.report(r'''
error() { printf '%s\n' "$*" >&2; }
readlink() {
  if [ "${@: -1}" = "$FIXTURE/etc/sysctl.d/01-external-alias.conf" ]; then
    command readlink -f "$FIXTURE/etc/sysctl.d/00-external.conf"
  else command readlink "$@"; fi
}
''')
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr.count('net.core.default_qdisc 已在'), 1)

    @unittest.skipIf(os.name == 'nt', 'requires native symlinks')
    def test_noble_late_alias_real_symlink_cannot_bypass_conflict(self):
        content = self.noble_bufferbloat()
        self.engine.source_path(SOURCE).unlink()
        target = self.put('/etc/sysctl.d/10-bufferbloat.conf', content)
        self.engine.path('/etc/sysctl.d/99-bufferbloat.conf').symlink_to(target)
        self.assertEqual(self.report(self.noble_setup(content)).returncode, 1)

    def test_report_refuses_managed_slash_and_glob_aliases(self):
        for key in ('vm.swappiness', 'vm/swappiness', '/vm/swappiness', '//vm/swappiness',
                    'vm//swappiness', 'vm..swappiness',
                    '-vm.swappiness', '[v]m.swappiness', '/[v]m/swappiness'):
            self.put('/etc/sysctl.d/competitor.conf', (key + ' = 17\n').encode())
            result = self.report()
            with self.subTest(key=key):
                self.assertEqual(result.returncode, 1, result.stderr)
        self.put('/etc/sysctl.d/competitor.conf', b'kernel/panic = -1\n')
        self.assertEqual(self.report().returncode, 0)

    def test_report_preserves_only_exact_dotted_provider_exception(self):
        for key, expected in (('net.core.default_qdisc', 0), ('net/core/default_qdisc', 1),
                              ('/net/core/default_qdisc', 1), ('net.[c]ore.default_qdisc', 1)):
            self.put('/etc/sysctl.conf', (key + ' = fq\n').encode())
            result = self.report()
            with self.subTest(key=key):
                self.assertEqual(result.returncode, expected, result.stderr)


@unittest.skipUnless(os.name == 'nt' or (hasattr(os, 'geteuid') and os.geteuid() == 0),
                     'transaction metadata requires Linux root or explicit Windows simulation')
class TransactionTests(FilesystemFixture):
    def setUp(self):
        super().setUp()
        self.addCleanup(patch.stopall)
        patch.object(e, 'command', side_effect=self.command).start()
        if os.name == 'nt':
            # Python/NTFS 无 Linux uid/mode、O_NOFOLLOW、fchown 和目录 fsync。
            # 这些替身只用于状态机/真实字节 IO；NativeMetadata 才证明 Linux 属性准入。
            original_lstat = Path.lstat
            def lstat(path, *args, **kwargs):
                item = original_lstat(path, *args, **kwargs)
                if path.name == 'external-sysctl.original':
                    values = list(item)
                    values[0] = stat.S_IFREG | 0o600
                    values[4] = values[5] = 0
                    return os.stat_result(values)
                return item
            patch.object(Path, 'lstat', lstat).start()
            def metadata(path):
                item = original_lstat(path)
                return {'uid': 0, 'gid': 0, 'mode': '644', 'size': item.st_size,
                        'device': item.st_dev, 'inode': item.st_ino}
            patch.object(self.engine, 'metadata', side_effect=metadata).start()
            patch.object(e.os, 'O_NOFOLLOW', 0, create=True).start()
            patch.object(e.os, 'fchown', lambda *args: None, create=True).start()
            patch.object(e.os, 'fchmod', lambda *args: None, create=True).start()
            patch.object(e.os, 'statvfs', lambda *args: SimpleNamespace(f_flag=0), create=True).start()
            patch.object(e.os, 'ST_RDONLY', 1, create=True).start()
            patch.object(e.os, 'listxattr', lambda *args, **kwargs: [], create=True).start()
            patch.object(e, 'fsync_path', lambda path: None).start()

    def prepared(self):
        plan = self.engine.plan(SOURCE, copy.deepcopy(self.context))
        self.engine.prepare(self.state_path, plan, self.state_path.parent)
        return plan

    def applying(self):
        self.prepared()
        state = self.state()
        state['state'] = 'APPLYING'
        self.set_state(state)

    def snapshots(self):
        return {str(path.relative_to(self.root)): path.read_bytes()
                for path in self.root.rglob('*') if path.is_file()}

    def test_source_directory_default_acl_is_refused_before_preparation(self):
        parent = self.engine.source_path(SOURCE).parent
        def attributes(path, **kwargs):
            return ['system.posix_acl_default'] if Path(path) == parent else []
        before = self.snapshots()
        with patch.object(e.os, 'listxattr', side_effect=attributes, create=True):
            with self.assertRaisesRegex(e.Conflict, 'source directory default ACL'):
                self.engine.plan(SOURCE, copy.deepcopy(self.context))
        self.assertEqual(self.snapshots(), before)
        self.assertIsNone(self.state()['external_sysctl_takeover'])
        self.assertFalse(self.state_path.with_name('external-sysctl.original').exists())

    def test_source_directory_acl_change_blocks_transfer_and_restore_without_writes(self):
        self.applying()
        parent = self.engine.source_path(SOURCE).parent
        before = self.snapshots()
        with patch.object(e.os, 'listxattr',
                          side_effect=lambda path, **kwargs: ['system.posix_acl_default'] if Path(path) == parent else [],
                          create=True):
            for purpose in ('transfer', 'restore'):
                with self.subTest(purpose=purpose), self.assertRaisesRegex(e.Conflict, 'source directory default ACL'):
                    self.engine.replace_source(self.state_path, purpose)
                self.assertEqual(self.snapshots(), before)
        self.assertFalse(list(parent.glob('.dvt-sysctl-*.tmp')))

    def test_distribution_baseline_plan_transfer_restore_preserves_package_bytes_and_metadata(self):
        baseline = self.install_baseline()
        original, metadata = baseline.read_bytes(), self.engine.metadata(baseline)
        selected, _, baselines = self.engine.selected(SOURCE, SAMPLE)
        self.assertEqual(len(selected), 3)
        self.assertEqual(baselines, [BASELINE])
        plan = self.engine.plan(SOURCE, copy.deepcopy(self.context))
        self.assertEqual(plan['plan']['distribution_baselines'], [BASELINE])
        self.engine.prepare(self.state_path, plan, self.state_path.parent)
        state = self.state(); state['state'] = 'APPLYING'; self.set_state(state)
        self.assertNotIn('distribution_baselines', state)
        self.assertNotIn('distribution_baselines', state['external_sysctl_takeover'])
        self.engine.replace_source(self.state_path, 'transfer')
        state = self.state(); state['state'] = 'VERIFIED'; self.set_state(state)
        self.engine.guard(state, self.state_path.parent, 'verify')
        self.engine.repeated_intent(state, self.state_path.parent, copy.deepcopy(self.context))
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)
        self.assertEqual(baseline.read_bytes(), original)
        self.assertEqual(self.engine.metadata(baseline), metadata)

    def test_distribution_baseline_allows_only_one_plain_or_minus_prefixed_fq_codel(self):
        for data in (b'net.core.default_qdisc = fq_codel\n',
                     b' \t-net.core.default_qdisc\t=\tfq_codel \t\n'):
            self.install_baseline(data)
            self.assertEqual(self.engine.plan(SOURCE, self.context)['plan']['distribution_baselines'], [BASELINE])
        for data in (b'net.core.default_qdisc = fq\n', b'net.core.default_qdisc = cake\n',
                     b'--net.core.default_qdisc = fq_codel\n', b'net/core/default_qdisc = fq_codel\n',
                     b'net.core.default_* = fq_codel\n', b'net.core.default_qdisc = fq_codel # inline\n',
                     b'net.core.default_qdisc = fq_codel\n-net.core.default_qdisc = fq_codel\n',
                     b'-net.core.default_qdisc = fq_codel\nnet.ipv4.tcp_rmem = 1 2 3\n'):
            self.install_baseline(data)
            before = self.snapshots()
            with self.subTest(data=data), self.assertRaises(e.Conflict):
                self.engine.plan(SOURCE, self.context)
            self.assertEqual(before, self.snapshots())

    def test_distribution_baseline_requires_exact_package_owner_and_complete_query_result(self):
        self.install_baseline()
        for owner, status, error in (('another-package', 0, ''), ('linux-sysctl-defaults:amd64', 0, ''),
                                     ('linux-sysctl-defaults', 2, 'database failure'),
                                     ('linux-sysctl-defaults', 1, 'no owner'),
                                     ('linux-sysctl-defaults', 0, 'unexpected diagnostic')):
            self.baseline_owner, self.baseline_owner_status, self.baseline_owner_error = owner, status, error
            before = self.snapshots()
            with self.subTest(owner=owner, status=status, error=error), self.assertRaises(e.Conflict):
                self.engine.plan(SOURCE, self.context)
            self.assertEqual(before, self.snapshots())

    def test_distribution_baseline_md5sums_query_absence_duplicates_mismatch_and_errors_reject(self):
        self.install_baseline()
        valid = self.baseline_md5sums
        cases = (('', 0, ''), (valid + valid, 0, ''), ('0' * 32 + '  usr/lib/sysctl.d/50-default.conf\n', 0, ''),
                 (valid.replace('50-default.conf', '51-default.conf'), 0, ''),
                 (valid, 2, 'database failure'), (valid, 0, 'unexpected diagnostic'))
        for text, status, error in cases:
            self.baseline_md5sums, self.baseline_control_status, self.baseline_control_error = text, status, error
            before = self.snapshots()
            with self.subTest(text=text[:45], status=status, error=error), self.assertRaises(e.Conflict):
                self.engine.plan(SOURCE, self.context)
            self.assertEqual(before, self.snapshots())

    def test_distribution_baseline_requires_fixed_path_source_fq_and_earlier_filename(self):
        baseline = self.install_baseline()
        raw = baseline.read_bytes(); baseline.unlink()
        wrong = self.put('/usr/lib/sysctl.d/51-default.conf', raw)
        with self.assertRaises(e.Conflict): self.engine.plan(SOURCE, self.context)
        wrong.unlink(); self.install_baseline()
        self.put(SOURCE, b'vm.swappiness = 15\n')
        with self.assertRaises(e.Conflict): self.engine.plan(SOURCE, self.context)
        self.engine.source_path(SOURCE).unlink()
        earlier = '/etc/sysctl.d/40-vendor.conf'; self.put(earlier, SAMPLE)
        with self.assertRaises(e.Conflict): self.engine.plan(earlier, self.context)

    def test_distribution_baseline_shadowed_in_both_loaders_uses_existing_inactive_rule(self):
        self.install_baseline()
        self.baseline_owner = 'not-the-approved-package'
        self.put('/etc/sysctl.d/50-default.conf', b'kernel.panic = 0\n')
        plan = self.engine.plan(SOURCE, self.context)
        self.assertEqual(plan['plan']['distribution_baselines'], [])
        self.assertEqual(len(plan['plan']['keys']), 3)

    def test_distribution_baseline_late_symlink_alias_is_rejected(self):
        baseline = self.install_baseline()
        alias = self.engine.path('/etc/sysctl.d/zz-qdisc.conf')
        if os.name == 'nt':
            # Windows 不要求符号链接权限；只模拟该别名的 resolve，保留真实字节 IO。
            alias.write_bytes(baseline.read_bytes())
            original_resolve = Path.resolve
            def resolve(path, *args, **kwargs):
                return original_resolve(baseline if path == alias else path, *args, **kwargs)
            with patch.object(Path, 'resolve', resolve):
                before = self.snapshots()
                with self.assertRaises(e.Conflict): self.engine.plan(SOURCE, self.context)
                self.assertEqual(before, self.snapshots())
        else:
            alias.symlink_to(baseline)
            before = self.snapshots()
            with self.assertRaises(e.Conflict): self.engine.plan(SOURCE, self.context)
            self.assertEqual(before, self.snapshots())

    def test_distribution_baseline_same_basename_lib_alias_remains_one_baseline(self):
        baseline = self.install_baseline()
        alias = self.engine.path('/lib/sysctl.d/50-default.conf')
        if os.name == 'nt':
            # 与晚到别名反例使用同一明确的 Windows resolve 替身。
            alias.write_bytes(baseline.read_bytes())
            original_resolve = Path.resolve
            def resolve(path, *args, **kwargs):
                return original_resolve(baseline if path == alias else path, *args, **kwargs)
            with patch.object(Path, 'resolve', resolve):
                self.assertEqual(self.engine.plan(SOURCE, self.context)['plan']['distribution_baselines'], [BASELINE])
        else:
            alias.parent.rmdir()
            alias.parent.symlink_to(baseline.parent, target_is_directory=True)
            self.assertEqual(self.engine.plan(SOURCE, self.context)['plan']['distribution_baselines'], [BASELINE])

    def test_distribution_baseline_gid_and_original_metadata_admissibility_are_checked(self):
        baseline = self.install_baseline()
        original_metadata = self.engine.metadata
        def wrong_group(path):
            value = original_metadata(path)
            if path == baseline: value['gid'] = 65534
            return value
        with patch.object(self.engine, 'metadata', side_effect=wrong_group), self.assertRaises(e.Conflict):
            self.engine.plan(SOURCE, self.context)
        def unreadable_metadata(path):
            if path == baseline: raise e.Conflict('isolated baseline metadata enumeration failure')
            return original_metadata(path)
        with patch.object(self.engine, 'metadata', side_effect=unreadable_metadata), self.assertRaises(e.Conflict):
            self.engine.plan(SOURCE, self.context)
        self.install_baseline(b'#' * 1048577 + b'\n-net.core.default_qdisc = fq_codel\n')
        with self.assertRaises(e.Conflict): self.engine.plan(SOURCE, self.context)

    def test_distribution_baseline_changes_block_restore_before_any_write(self):
        baseline = self.install_baseline()
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        original = baseline.read_bytes(); metadata_record = self.baseline_md5sums
        for mutation in ('content-without-package-update', 'wrong-owner', 'wrong-value-with-package-update'):
            baseline.write_bytes(original); self.baseline_owner = 'linux-sysctl-defaults'; self.baseline_md5sums = metadata_record
            if mutation == 'content-without-package-update': baseline.write_bytes(original + b'# local edit\n')
            elif mutation == 'wrong-owner': self.baseline_owner = 'another-package'
            else:
                changed = original.replace(b'fq_codel', b'cake')
                baseline.write_bytes(changed)
                self.baseline_md5sums = hashlib.md5(changed).hexdigest() + '  usr/lib/sysctl.d/50-default.conf\n'
            before = self.snapshots()
            with self.subTest(mutation=mutation), self.assertRaises(e.Conflict):
                self.engine.replace_source(self.state_path, 'restore')
            self.assertEqual(before, self.snapshots())

    def test_distribution_baseline_valid_package_comment_update_retains_inventory_and_repeat_intent(self):
        baseline = self.install_baseline()
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        state = self.state(); state['state'] = 'VERIFIED'; self.set_state(state)
        updated = b'# package comment update only\n' + baseline.read_bytes()
        baseline.write_bytes(updated)
        self.baseline_md5sums = hashlib.md5(updated).hexdigest() + '  usr/lib/sysctl.d/50-default.conf\n'
        before = self.snapshots()
        self.engine.guard(state, self.state_path.parent, 'verify')
        self.engine.repeated_intent(state, self.state_path.parent, copy.deepcopy(self.context))
        self.assertEqual(before, self.snapshots())

    def test_distribution_baseline_new_after_confirmation_is_not_adopted_on_repeat_or_restore(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        state = self.state(); state['state'] = 'VERIFIED'; self.set_state(state)
        self.install_baseline()
        before = self.snapshots()
        with self.assertRaises(e.Conflict):
            self.engine.repeated_intent(state, self.state_path.parent, copy.deepcopy(self.context))
        with self.assertRaises(e.Conflict): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())

    def test_plan_binds_runtime_intent_boot_and_source(self):
        initial = self.engine.plan(SOURCE, copy.deepcopy(self.context))
        self.assertEqual(initial, self.engine.plan(SOURCE, copy.deepcopy(self.context)))
        changes = (('apply_intent', 'port_mbps', 1000), ('target', 'boot_id', 'abcdefab-1234-1234-1234-123456789abc'))
        for section, name, value in changes:
            context = copy.deepcopy(self.context)
            context[section][name] = value
            self.assertNotEqual(initial['sha256'], self.engine.plan(SOURCE, context)['sha256'])
        self.runtime['vm.swappiness'] = '16'
        self.assertNotEqual(initial['sha256'], self.engine.plan(SOURCE, self.context)['sha256'])
        self.put(SOURCE, SAMPLE + b'# changed\n')
        with self.assertRaises(e.Conflict):
            self.engine.prepare(self.state_path, initial, self.state_path.parent)
        self.assertFalse(self.state_path.with_name('external-sysctl.original').exists())

    def test_runtime_baseline_mismatch_prevents_backup_creation(self):
        plan = self.engine.plan(SOURCE, self.context)
        state = self.state(); state['original_sysctls']['vm.swappiness'] = '100'; self.set_state(state)
        with self.assertRaises(e.Conflict):
            self.engine.prepare(self.state_path, plan, self.state_path.parent)
        self.assertFalse(self.state_path.with_name('external-sysctl.original').exists())

    def test_source_content_limits_and_package_queries_fail_closed(self):
        for data in (SAMPLE.replace(b'\n', b'\r\n'), SAMPLE + b'\0', b'#' * 1048577):
            self.put(SOURCE, data)
            with self.subTest(content=data[:20]), self.assertRaises(e.Conflict):
                self.engine.plan(SOURCE, self.context)
        self.put(SOURCE, SAMPLE)
        for executable, result in (
            ('dpkg-query', subprocess.CompletedProcess([], 0, 'package: ' + SOURCE, '')),
            ('dpkg-query', subprocess.CompletedProcess([], 2, '', 'database error')),
            ('dpkg-divert', subprocess.CompletedProcess([], 0, 'diversion of ' + SOURCE, ''))):
            def command(*args):
                return result if args[0] == executable else self.command(*args)
            with self.subTest(executable=executable, returncode=result.returncode):
                with patch.object(e, 'command', side_effect=command), self.assertRaises(e.Conflict):
                    self.engine.plan(SOURCE, self.context)
        registry = self.engine.path('/var/lib/dpkg/alternatives/test')
        registry.write_text('auto\n' + SOURCE + '\n')
        with self.assertRaises(e.Conflict): self.engine.plan(SOURCE, self.context)

    def assert_source_registration_drift_refused(self, operation):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        state = self.state(); state['state'] = 'VERIFIED'; self.set_state(state)
        registry = self.engine.path('/var/lib/dpkg/alternatives')
        alternative = registry / 'source-registration-drift'
        original_iterdir = Path.iterdir
        for drift in ('package-owner', 'package-query-fault', 'diversion', 'diversion-query-fault',
                      'alternatives-registration', 'alternatives-query-fault', 'alternatives-missing'):
            with self.subTest(operation=operation, drift=drift):
                if drift == 'alternatives-registration': alternative.write_text('auto\n' + SOURCE + '\n')
                if drift == 'alternatives-missing': registry.rmdir()
                def command(*args):
                    if args[:2] == ('dpkg-query', '-S') and args[-1] == SOURCE:
                        if drift == 'package-owner':
                            return subprocess.CompletedProcess(args, 0, 'new-owner: ' + SOURCE + '\n', '')
                        if drift == 'package-query-fault':
                            return subprocess.CompletedProcess(args, 2, '', 'isolated package database failure')
                    if args[:2] == ('dpkg-divert', '--list'):
                        if drift == 'diversion':
                            return subprocess.CompletedProcess(args, 0, 'local diversion of ' + SOURCE + '\n', '')
                        if drift == 'diversion-query-fault':
                            return subprocess.CompletedProcess(args, 2, '', 'isolated diversion database failure')
                    return self.command(*args)
                def iterdir(path):
                    if drift == 'alternatives-query-fault' and path == registry:
                        raise PermissionError('isolated alternatives registry read failure')
                    return original_iterdir(path)
                before = self.snapshots()
                try:
                    with patch.object(e, 'command', side_effect=command), patch.object(Path, 'iterdir', iterdir):
                        with self.assertRaises((e.Conflict, OSError)):
                            if operation == 'repeat':
                                self.engine.repeated_intent(self.state(), self.state_path.parent, copy.deepcopy(self.context))
                            elif operation == 'verify':
                                self.engine.guard(self.state(), self.state_path.parent, 'verify')
                            else:
                                self.engine.replace_source(self.state_path, 'restore')
                    self.assertEqual(before, self.snapshots())
                finally:
                    if alternative.exists(): alternative.unlink()
                    if not registry.exists(): registry.mkdir(mode=0o700)

    def test_source_registration_drift_blocks_verify_without_writes(self):
        self.assert_source_registration_drift_refused('verify')

    def test_source_registration_drift_blocks_repeated_apply_without_writes(self):
        self.assert_source_registration_drift_refused('repeat')

    def test_source_registration_drift_blocks_restore_without_writes(self):
        self.assert_source_registration_drift_refused('restore')

    def test_package_queries_preserve_literal_backslash_and_glob_characters(self):
        source = r'/etc/sysctl.d/a\b[*?].conf'
        expected = r'/etc/sysctl.d/a\\b[[][*][?]].conf'
        with patch.object(e, 'command', side_effect=self.command) as query:
            self.engine.package_check(source)
        self.assertEqual([call.args for call in query.call_args_list], [
            ('dpkg-query', '-S', expected), ('dpkg-divert', '--list', expected)])

    def test_prepare_commit_failure_preserves_original_and_completed_backup(self):
        plan = self.engine.plan(SOURCE, self.context)
        with patch.object(e, 'commit', side_effect=Interrupted('before-state-publication')):
            with self.assertRaises(Interrupted):
                self.engine.prepare(self.state_path, plan, self.state_path.parent)
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)
        self.assertEqual(self.state_path.with_name('external-sysctl.original').read_bytes(), SAMPLE)
        self.assertIsNone(self.state()['external_sysctl_takeover'])
        with self.assertRaises(FileExistsError):
            self.engine.prepare(self.state_path, plan, self.state_path.parent)

    def test_extension_schema_and_phase_combinations(self):
        self.prepared()
        good = self.state()
        self.engine.validate(good, self.state_path.parent)
        for change in ('missing', 'format', 'version', 'schema', 'phase', 'two-owners', 'pending', 'cleanup'):
            state = copy.deepcopy(good); extension = state['external_sysctl_takeover']
            if change == 'missing': del state['external_sysctl_takeover']
            elif change == 'format': extension['format_version'] = 2
            elif change == 'version': state['script_version'] = '0.3.1'
            elif change == 'schema': state['schema_version'] = 5
            elif change == 'phase': state['state'] = 'VERIFIED'
            elif change == 'two-owners': state['provider_sysctl_transfer']['required'] = True
            elif change == 'pending': extension['phase'] = 'TRANSFER_PENDING'; state['state'] = 'APPLYING'
            elif change == 'cleanup': state['rollback_cleanup_ready'] = True
            with self.subTest(change=change), self.assertRaises(e.Conflict):
                self.engine.validate(state, self.state_path.parent)

    def test_incomplete_original_snapshot_rejects_before_restore(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        good = self.state()
        for change in ('missing', 'blank', 'non-string', 'extra'):
            state = copy.deepcopy(good)
            if change == 'missing': del state['original_sysctls']['net.core.somaxconn']
            elif change == 'blank': state['original_sysctls']['net.core.somaxconn'] = ' '
            elif change == 'non-string': state['original_sysctls']['net.core.somaxconn'] = 7
            else: state['original_sysctls']['kernel.panic'] = '-1'
            self.set_state(state); before = self.snapshots()
            with self.subTest(change=change), self.assertRaises(e.Conflict):
                self.engine.replace_source(self.state_path, 'restore')
            self.assertEqual(before, self.snapshots())

    def test_full_file_lifecycle_keeps_backup_and_restores_exact_original(self):
        self.applying()
        self.engine.replace_source(self.state_path, 'transfer')
        state = self.state()
        self.assertEqual(state['external_sysctl_takeover']['phase'], 'TRANSFERRED')
        self.engine.guard(state, self.state_path.parent, 'verify')
        self.assertEqual(self.state_path.with_name('external-sysctl.original').read_bytes(), SAMPLE)
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)
        self.assertEqual(self.state()['state'], 'ROLLBACK_PENDING')
        self.assertEqual(self.state()['external_sysctl_takeover']['phase'], 'RESTORE_PENDING')
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)

    def test_one_mib_source_can_verify_and_restore_registered_prefix_expansion(self):
        original = SAMPLE + b'#' + b'x' * (1048576 - len(SAMPLE) - 1)
        self.put(SOURCE, original)
        self.applying()
        self.engine.replace_source(self.state_path, 'transfer')
        transferred = self.engine.source_path(SOURCE).read_bytes()
        self.assertGreater(len(transferred), 1048576)
        self.engine.guard(self.state(), self.state_path.parent, 'verify')
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), original)

    def test_one_byte_above_one_mib_source_is_refused_without_writes(self):
        self.put(SOURCE, SAMPLE + b'#' + b'x' * (1048576 - len(SAMPLE)))
        before = self.snapshots()
        with self.assertRaisesRegex(e.Conflict, 'source exceeds 1 MiB'):
            self.engine.plan(SOURCE, copy.deepcopy(self.context))
        self.assertEqual(self.snapshots(), before)

    def test_registered_expansion_still_requires_exact_size_and_approved_digest(self):
        original = SAMPLE + b'#' + b'x' * (1048576 - len(SAMPLE) - 1)
        source = self.put(SOURCE, original)
        self.applying()
        self.engine.replace_source(self.state_path, 'transfer')
        transferred = source.read_bytes()
        for edited in (transferred + b'x', transferred[:-1] + b'y'):
            source.write_bytes(edited)
            before = self.snapshots()
            with self.subTest(size=len(edited)), self.assertRaises(e.Conflict):
                self.engine.guard(self.state(), self.state_path.parent, 'verify')
            self.assertEqual(self.snapshots(), before)
        source.write_bytes(transferred)
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(source.read_bytes(), original)

    def test_repeated_apply_binds_complete_original_intent_and_allows_new_boot(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        state = self.state(); state['state'] = 'VERIFIED'; self.set_state(state)
        before = self.snapshots()
        context = copy.deepcopy(self.context)
        context['target']['boot_id'] = 'abcdefab-1234-1234-1234-123456789abc'
        self.runtime['vm.swappiness'] = '20'  # apply 后的运行值不覆盖已确认的原始基线。
        self.engine.repeated_intent(state, self.state_path.parent, context)
        for name, changed in (('port_mbps', 1000), ('target_rtt_ms', 200),
                ('buffer_mode', 'explicit'), ('buffer_max_bytes', 33554432),
                ('swap_enabled', True), ('swap_mib', 1024),
                ('proxy_units', ['x-ui.service']), ('proxy_units_explicit', True),
                ('require_proxy_service', True)):
            changed_context = copy.deepcopy(self.context)
            changed_context['apply_intent'][name] = changed
            with self.subTest(name=name), self.assertRaisesRegex(e.Conflict, 'repeated apply intent'):
                self.engine.repeated_intent(state, self.state_path.parent, changed_context)
        changed_context = copy.deepcopy(self.context)
        changed_context['target']['script_sha256'] = 'b' * 64
        with self.assertRaises(e.Conflict):
            self.engine.repeated_intent(state, self.state_path.parent, changed_context)
        self.assertEqual(before, self.snapshots())

    def test_transfer_failures_reconcile_source_old_or_new_without_repeated_comment(self):
        initial = self.state()
        real_commit, real_replace = e.commit, e.durable_replace
        for fault in ('pending-before', 'pending-after', 'source-before', 'source-after', 'final-before'):
            # 每个故障使用重新确认的独立生命周期；不沿用已换 inode 的源身份。
            for path in list(self.root.rglob('*')):
                if path.is_file(): path.unlink()
            self.put(SOURCE, SAMPLE)
            self.set_state(initial)
            self.state_path.with_name('qdisc-original.json').write_bytes(b'{}\n')
            self.applying()
            calls = 0
            def commit(path, value):
                nonlocal calls
                calls += 1
                if (fault == 'pending-before' and calls == 1) or (fault == 'final-before' and calls == 2):
                    raise Interrupted(fault)
                real_commit(path, value)
                if fault == 'pending-after' and calls == 1: raise Interrupted(fault)
            def replace(temp, destination):
                if destination == self.engine.source_path(SOURCE):
                    if fault == 'source-before': raise Interrupted(fault)
                    real_replace(temp, destination)
                    if fault == 'source-after': raise Interrupted(fault)
                else: real_replace(temp, destination)
            with self.subTest(fault=fault):
                with patch.object(e, 'commit', side_effect=commit), patch.object(e, 'durable_replace', side_effect=replace):
                    with self.assertRaises(Interrupted): self.engine.replace_source(self.state_path, 'transfer')
                self.assertIn(self.engine.source_path(SOURCE).read_bytes(), (SAMPLE, self.engine.transform(SAMPLE, self.state()['external_sysctl_takeover']['keys'])))
                self.engine.replace_source(self.state_path, 'restore')
                self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)
                self.assertEqual(self.state_path.with_name('external-sysctl.original').read_bytes(), SAMPLE)

    def test_partial_pending_file_is_preserved_and_blocks_recovery(self):
        self.applying()
        real_commit = e.commit
        def interrupt_after_pending(path, value):
            real_commit(path, value)
            raise Interrupted('registered-before-file-create')
        with patch.object(e, 'commit', side_effect=interrupt_after_pending):
            with self.assertRaises(Interrupted): self.engine.replace_source(self.state_path, 'transfer')
        pending = self.state()['external_sysctl_takeover']['pending_file']
        self.engine.path(pending['path']).write_bytes(b'partial')
        before = self.snapshots()
        with self.assertRaisesRegex(e.Conflict, 'partial/unknown'):
            self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())

    def test_new_competitor_or_source_edit_blocks_restore_before_any_write(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        competing = self.put('/run/sysctl.d/new.conf', b'net.ipv4.tcp_keepalive_time = 5\n')
        before = self.snapshots()
        with self.assertRaises(e.Conflict): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())
        competing.unlink()
        self.engine.source_path(SOURCE).write_bytes(self.engine.source_path(SOURCE).read_bytes() + b'# external edit\n')
        before = self.snapshots()
        with self.assertRaises(e.Conflict): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())

    def test_restore_after_source_rename_interruption_reconciles_original(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        real_replace = e.durable_replace
        def interrupt(temp, destination):
            real_replace(temp, destination)
            if destination == self.engine.source_path(SOURCE): raise Interrupted('restored-before-state')
        with patch.object(e, 'durable_replace', side_effect=interrupt):
            with self.assertRaises(Interrupted): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)
        self.assertIsNone(self.state()['external_sysctl_takeover']['pending_file'])

    def test_restore_retry_requires_source_directory_sync_before_clearing_pending(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        source = self.engine.source_path(SOURCE)
        real_sync = e.fsync_path
        def fail_source_directory(path):
            if Path(path) == source.parent:
                raise Interrupted('source-directory-sync-failed')
            real_sync(path)
        with patch.object(e, 'fsync_path', side_effect=fail_source_directory):
            with self.assertRaises(Interrupted):
                self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(source.read_bytes(), SAMPLE)
        self.assertIsNotNone(self.state()['external_sysctl_takeover']['pending_file'])
        before, inode = self.snapshots(), source.stat().st_ino
        with patch.object(e, 'fsync_path', side_effect=fail_source_directory):
            with self.assertRaises(Interrupted):
                self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.snapshots(), before)
        synchronized = []
        def sync(path):
            if Path(path) == source.parent:
                synchronized.append(path)
            real_sync(path)
        with patch.object(e, 'fsync_path', side_effect=sync):
            self.engine.replace_source(self.state_path, 'restore')
        self.assertTrue(synchronized)
        self.assertEqual(source.stat().st_ino, inode)
        self.assertEqual(source.read_bytes(), SAMPLE)
        self.assertIsNone(self.state()['external_sysctl_takeover']['pending_file'])

    def test_restore_retry_syncs_absent_temp_before_clearing_its_registration(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        source = self.engine.source_path(SOURCE)
        transferred = source.read_bytes()
        real_replace = e.durable_replace
        def fail_before_rename(temporary, destination):
            if destination == source:
                raise Interrupted('restore-before-rename')
            real_replace(temporary, destination)
        with patch.object(e, 'durable_replace', side_effect=fail_before_rename), self.assertRaises(Interrupted):
            self.engine.replace_source(self.state_path, 'restore')
        registered = self.state()['external_sysctl_takeover']['pending_file']
        temporary = self.engine.path(registered['path'])
        self.assertTrue(temporary.exists())
        real_sync = e.fsync_path
        def fail_directory_sync(path):
            if Path(path) == source.parent:
                raise Interrupted('restore-temp-unlink-not-durable')
            real_sync(path)
        with patch.object(e, 'fsync_path', side_effect=fail_directory_sync), self.assertRaises(Interrupted):
            self.engine.replace_source(self.state_path, 'restore')
        self.assertFalse(temporary.exists())
        before = self.state_path.read_bytes()
        with patch.object(e, 'fsync_path', side_effect=fail_directory_sync), self.assertRaises(Interrupted):
            self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.state()['external_sysctl_takeover']['pending_file'], registered)
        self.assertEqual(self.state_path.read_bytes(), before)
        self.assertEqual(source.read_bytes(), transferred)
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(source.read_bytes(), SAMPLE)
        self.assertIsNone(self.state()['external_sysctl_takeover']['pending_file'])

    def test_restore_rename_failure_preserves_transferred_source_and_can_resume(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        transferred = self.engine.source_path(SOURCE).read_bytes()
        real_replace = e.durable_replace
        def interrupt(temp, destination):
            if destination == self.engine.source_path(SOURCE): raise Interrupted('restore-rename-failed')
            real_replace(temp, destination)
        with patch.object(e, 'durable_replace', side_effect=interrupt):
            with self.assertRaises(Interrupted): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), transferred)
        self.assertEqual(self.state()['external_sysctl_takeover']['phase'], 'RESTORE_PENDING')
        self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(self.engine.source_path(SOURCE).read_bytes(), SAMPLE)

    def test_corrupt_backup_blocks_recovery_without_mutation(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        self.state_path.with_name('external-sysctl.original').write_bytes(b'corrupt')
        before = self.snapshots()
        with self.assertRaises(e.Conflict): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())

    def test_restored_checkpoint_requires_original_source_and_absent_dvt_file(self):
        self.applying(); self.engine.replace_source(self.state_path, 'transfer')
        transferred = self.engine.source_path(SOURCE).read_bytes()
        self.engine.replace_source(self.state_path, 'restore')
        state = self.state(); state['external_sysctl_takeover']['phase'] = 'RESTORED'; self.set_state(state)
        self.engine.guard(state, self.state_path.parent)
        self.engine.source_path(SOURCE).write_bytes(transferred)
        before = self.snapshots()
        with self.assertRaises(e.Conflict): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())
        self.engine.source_path(SOURCE).write_bytes(SAMPLE)
        self.put(self.engine.managed, b'# managed file unexpectedly present\n')
        before = self.snapshots()
        with self.assertRaises(e.Conflict): self.engine.replace_source(self.state_path, 'restore')
        self.assertEqual(before, self.snapshots())


@unittest.skipUnless(sys.platform.startswith('linux') and os.geteuid() == 0, 'requires native Linux root metadata')
class NativeMetadata(FilesystemFixture):
    def test_native_default_acl_on_source_directory_is_refused_before_plan_writes(self):
        source = self.engine.source_path(SOURCE)
        # Linux POSIX ACL xattr，含命名用户，确保新文件会继承扩展 access ACL。
        entries = ((1, 7, 0xffffffff), (2, 4, 65534), (4, 5, 0xffffffff),
                   (16, 5, 0xffffffff), (32, 0, 0xffffffff))
        acl = struct.pack('<I', 2) + b''.join(struct.pack('<HHI', *entry) for entry in entries)
        os.setxattr(source.parent, 'system.posix_acl_default', acl)
        self.addCleanup(os.removexattr, source.parent, 'system.posix_acl_default')
        self.assertNotIn('system.posix_acl_access', os.listxattr(source))
        with patch.object(e, 'command', side_effect=self.command), \
             self.assertRaisesRegex(e.Conflict, 'source directory default ACL'):
            self.engine.plan(SOURCE, copy.deepcopy(self.context))
        self.assertEqual(source.read_bytes(), SAMPLE)
        self.assertIsNone(self.state()['external_sysctl_takeover'])
        self.assertFalse(self.state_path.with_name('external-sysctl.original').exists())
        self.assertFalse(list(source.parent.glob('.dvt-sysctl-*.tmp')))

    def test_real_single_link_root_owned_file_and_unsafe_attributes(self):
        source = self.engine.source_path(SOURCE)
        metadata = self.engine.metadata(source)
        self.assertEqual(metadata['uid'], 0)
        self.assertEqual(metadata['mode'], '644')
        source.chmod(0o666)
        with self.assertRaises(e.Conflict): self.engine.metadata(source)
        source.chmod(0o644)
        linked = source.with_name('hardlink')
        os.link(source, linked)
        with self.assertRaises(e.Conflict): self.engine.metadata(source)
        linked.unlink()
        os.setxattr(source, 'user.dvt-test', b'1')
        with self.assertRaises(e.Conflict): self.engine.metadata(source)
        os.removexattr(source, 'user.dvt-test')

    def test_real_symlink_and_non_root_owner_are_rejected(self):
        source = self.engine.source_path(SOURCE)
        target = source.with_name('original')
        source.rename(target); source.symlink_to(target)
        with self.assertRaises(e.Conflict): self.engine.metadata(source)
        source.unlink(); target.rename(source)
        os.chown(source, 65534, 65534)
        with self.assertRaises(e.Conflict): self.engine.metadata(source)

    def test_prepare_and_commit_force_root_group_with_non_root_effective_gid(self):
        # 只改变当前测试进程的有效组，所有写入限定在 TemporaryDirectory。
        with patch.object(e, 'command', side_effect=self.command):
            plan = self.engine.plan(SOURCE, copy.deepcopy(self.context))
            previous_gid = os.getegid()
            previous_umask = os.umask(0o777)
            try:
                os.setegid(65534)
                self.engine.prepare(self.state_path, plan, self.state_path.parent)
                e.commit(self.state_path, self.state())
            finally:
                os.setegid(previous_gid)
                os.umask(previous_umask)
        for path in (self.state_path, self.state_path.with_name('external-sysctl.original')):
            metadata = path.stat()
            self.assertEqual((metadata.st_uid, metadata.st_gid, stat.S_IMODE(metadata.st_mode)), (0, 0, 0o600))


class DurablePrimitiveTests(unittest.TestCase):
    def test_replace_synchronizes_file_before_rename_then_parent(self):
        trace = []
        with patch.object(e, 'fsync_path', side_effect=lambda path: trace.append(('sync', str(path)))), \
             patch.object(e.os, 'replace', side_effect=lambda a, b: trace.append(('rename', str(a), str(b)))):
            e.durable_replace(Path('directory/temp'), Path('directory/state.json'))
        self.assertEqual(trace, [('sync', str(Path('directory/temp'))),
            ('rename', str(Path('directory/temp')), str(Path('directory/state.json'))),
            ('sync', str(Path('directory')))])

    @unittest.skipUnless(os.name == 'nt' or (hasattr(os, 'geteuid') and os.geteuid() == 0),
                         'root-owned commit requires Linux root or explicit Windows fchown simulation')
    def test_directory_sync_failure_preserves_published_state_for_reconciliation(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'state.json'
            path.write_bytes(b'{"old":true}')
            def sync(target):
                if Path(target) == path.parent: raise Interrupted('directory-sync-unknown-outcome')
            with patch.object(e.os, 'O_NOFOLLOW', getattr(os, 'O_NOFOLLOW', 0), create=True), \
                 patch.object(e.os, 'fchown', getattr(os, 'fchown', lambda *args: None), create=True), \
                 patch.object(e.os, 'fchmod', getattr(os, 'fchmod', lambda *args: None), create=True), \
                 patch.object(e, 'fsync_path', side_effect=sync):
                with self.assertRaises(Interrupted): e.commit(path, {'new': True})
            self.assertEqual(e.loads(path.read_text()), {'new': True})
            self.assertEqual(list(path.parent.iterdir()), [path])


if __name__ == '__main__':
    unittest.main()
