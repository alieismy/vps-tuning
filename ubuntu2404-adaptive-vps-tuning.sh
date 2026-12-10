#!/usr/bin/env bash
# Generated from tools/profile-template.sh.in. Do not edit generated profiles directly.
# Ubuntu 24.04 LTS / adaptive / 3X-UI-first conservative VPS tuning.

set -Eeuo pipefail
IFS=$'\n\t'
PATH='/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin'
export PATH

SCRIPT_VERSION='0.3.3'
STATE_SCHEMA_VERSION=4
LEGACY_STATE_SCHEMA_VERSION=3
NAMESPACE='proxy-vps'
MANAGED_MARKER='# Managed by debian-vps-tuning; namespace=proxy-vps'

TARGET_DEBIAN_VERSION=''
TARGET_OS_ID='ubuntu'
TARGET_OS_VERSION='24.04'
PROFILE_RESOURCE_POLICY='adaptive'
PROFILE_ID='ubuntu2404-adaptive'
PROFILE_LABEL='Ubuntu 24.04 LTS / adaptive'
PROFILE_CPU_MIN=1
PROFILE_CPU_MAX=0
PROFILE_RAM_MIN_MIB=384
PROFILE_RAM_MAX_MIB=0
SWAP_MAX_MIB=4096
SWAP_CREATE_RESERVE_MIB=1024
JOURNAL_SYSTEM_MAX_USE='128M'
JOURNAL_SYSTEM_KEEP_FREE='1G'
JOURNAL_RUNTIME_MAX_USE='64M'

DEFAULT_PORT_SPEED_MBPS=200
DEFAULT_BUFFER_TARGET_RTT_MS=200
BUFFER_TARGET_NUMERATOR=1
BUFFER_TARGET_DENOMINATOR=1
DEFAULT_SWAP_MB=1024
MIN_BUF_MAX=262144
MAX_BUF_MAX=268435456
SWAP_FILE='/swapfile-proxy'
FSTAB_FILE='/etc/fstab'

PORT_SPEED_MBPS_INPUT="${PORT_SPEED_MBPS:-}"
BUFFER_TARGET_RTT_MS_INPUT="${BUFFER_TARGET_RTT_MS:-}"
BUF_MAX_ENV_WAS_SET="${BUF_MAX+x}"
BUF_MAX_INPUT="${BUF_MAX:-auto}"
ENABLE_SWAP="${ENABLE_SWAP:-0}"
SWAP_MB_INPUT="${SWAP_MB:-$DEFAULT_SWAP_MB}"
PURGE_CREATED_SWAP="${PURGE_CREATED_SWAP:-0}"
ALLOW_EMPTY_STATE_RECOVERY="${ALLOW_EMPTY_STATE_RECOVERY:-0}"
PROXY_SERVICE_UNITS_INPUT="${PROXY_SERVICE_UNITS:-}"
REQUIRE_PROXY_SERVICE="${REQUIRE_PROXY_SERVICE:-0}"
DIAG_INTERVAL_SECONDS="${DIAG_INTERVAL_SECONDS:-5}"
DIAG_INCLUDE_SOCKET_DETAILS="${DIAG_INCLUDE_SOCKET_DETAILS:-0}"
UPDATE_PREFLIGHT="${UPDATE_PREFLIGHT:-0}"
DVT_SYSCTL_TAKEOVER_PATH="${DVT_SYSCTL_TAKEOVER_PATH:-}"
DVT_SYSCTL_TAKEOVER_ACCEPT="${DVT_SYSCTL_TAKEOVER_ACCEPT:-}"
EXTERNAL_SYSCTL_PLAN=''

PORT_SPEED_MBPS=''
BUFFER_TARGET_RTT_MS=''
BUF_MAX=''
BUF_MAX_MODE=''
BUFFER_BDP_BYTES=''
BUFFER_TARGET_BYTES=''
BUFFER_COVERAGE_MS=''
BUFFER_CLAMPED=0
ROOT_FS_TYPE=''
SWAP_CREATE_ALLOWED='1'
SWAP_SKIP_REASON=''
STATE_DIR_CREATED=0
INITIAL_STATE_STAGING_DIR=''
QDISC_MATCH_REASON=''
POLICY_ROUTING_IPV4_STATE='unavailable'
POLICY_ROUTING_IPV6_STATE='unavailable'
BENCHMARK_ACTIVE_CHILD_PID=''
BENCHMARK_ACTIVE_CHILD_PGID=''
BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS=5

SYSCTL_FILE="/etc/sysctl.d/90-${NAMESPACE}.conf"
SYSCTL_SCAN_ROOT='/etc'
JOURNAL_FILE="/etc/systemd/journald.conf.d/90-${NAMESPACE}.conf"
FQ_HELPER="/usr/local/sbin/${NAMESPACE}-fq"
FQ_SERVICE_NAME="${NAMESPACE}-fq.service"
FQ_SERVICE="/etc/systemd/system/${FQ_SERVICE_NAME}"
XUI_DROPIN_DIR='/etc/systemd/system/x-ui.service.d'
XUI_DROPIN="${XUI_DROPIN_DIR}/90-${NAMESPACE}.conf"
XUI_NOFILE_LIMIT=65536
STATE_DIR="/var/lib/${NAMESPACE}-tuning"
STATE_FILE="${STATE_DIR}/state.json"
QDISC_STATE_FILE="${STATE_DIR}/qdisc-original.json"
RECONFIGURE_STATE_BACKUP="${STATE_DIR}/reconfigure-state.previous.json"
RECONFIGURE_SYSCTL_BACKUP="${STATE_DIR}/reconfigure-sysctl.previous.conf"
RECONFIGURE_FAILURE_EVIDENCE="${STATE_DIR}/reconfigure-last-failure.json"
LOCK_FILE="/run/lock/${NAMESPACE}-tuning.lock"

EXIT_USAGE=2
EXIT_UNSUPPORTED=3
EXIT_CONFLICT=4
EXIT_VERIFY=5
EXIT_ROLLBACK=6
WARNINGS=0
APPLY_ACTIVE=0
RECONFIGURE_ACTIVE=0
RECONFIGURE_STATE_BACKUP_SHA256=''
RECONFIGURE_SYSCTL_BACKUP_SHA256=''
PROVIDER_SYSCTL_TRANSFER_REQUIRED=0

PROFILE_SYSCTL_KEYS=(
  net.core.default_qdisc
  net.ipv4.tcp_congestion_control
  net.core.rmem_max
  net.core.wmem_max
  net.core.rmem_default
  net.core.wmem_default
  net.ipv4.tcp_rmem
  net.ipv4.tcp_wmem
  net.core.netdev_max_backlog
  net.core.somaxconn
  net.ipv4.tcp_max_syn_backlog
  net.ipv4.tcp_fastopen
  net.ipv4.tcp_mtu_probing
  net.ipv4.tcp_keepalive_time
  net.ipv4.tcp_keepalive_intvl
  net.ipv4.tcp_keepalive_probes
  vm.swappiness
)

DEFAULT_PROXY_SERVICE_UNITS=(
  x-ui.service
  xray.service
  s-ui.service
  sing-box.service
  3x-ui.service
  v2ray.service
  hysteria-server.service
  hysteria.service
  tuic-server.service
  tuic.service
  naive.service
)

info() { printf '[+] %s\n' "$*"; }
warn() { printf '[!] %s\n' "$*" >&2; WARNINGS=$((WARNINGS + 1)); }
error() { printf '[x] %s\n' "$*" >&2; }
die() { local code="$1"; shift; error "$*"; exit "$code"; }

need_root() {
  [ "${EUID}" -eq 0 ] || die "$EXIT_UNSUPPORTED" '必须以 root 权限运行。'
}

lock_process_start() {
  # comm 可包含空格和括号；移除到最后一个右括号后，starttime 是第 20 列。
  local stat_line
  IFS= read -r stat_line <"/proc/$1/stat" 2>/dev/null || return 1
  printf '%s\n' "${stat_line##*) }" | awk '{print $20}'
}

lock_uptime_seconds() {
  awk '{printf "%.0f\n", int($1)}' /proc/uptime 2>/dev/null
}

lock_conflict_details() {
  local pid start acquired extra current now
  IFS=' ' read -r pid start acquired extra <"$LOCK_FILE" || return 0
  [[ "$pid" =~ ^[1-9][0-9]*$ && "$start" =~ ^[0-9]+$ && "$acquired" =~ ^[0-9]+$ ]] || return 0
  [ -z "$extra" ] || return 0
  current="$(lock_process_start "$pid")" || return 0
  [ "$current" = "$start" ] || return 0
  now="$(lock_uptime_seconds)" || return 0
  [[ "$now" =~ ^[0-9]+$ ]] && [ "$now" -ge "$acquired" ] || return 0
  printf ' owner_pid=%s held_seconds=%s（观测值）' "$pid" "$((now - acquired))"
}

acquire_lock() {
  local start acquired owner_pid="$BASHPID"
  mkdir -p "$(dirname "$LOCK_FILE")"
  # 竞争者不能在获取锁之前截断持有者的诊断信息；flock 仍是唯一仲裁依据。
  exec 9>>"$LOCK_FILE"
  flock -n 9 || die "$EXIT_CONFLICT" "另一个 proxy-vps-tuning 进程正在运行。$(lock_conflict_details)"
  : >"$LOCK_FILE"
  start="$(lock_process_start "$owner_pid")" || start=''
  acquired="$(lock_uptime_seconds)" || acquired=''
  if [[ "$start" =~ ^[0-9]+$ && "$acquired" =~ ^[0-9]+$ ]]; then
    printf '%s %s %s\n' "$owner_pid" "$start" "$acquired" >"$LOCK_FILE"
  fi
}

is_bool() { [ "$1" = '0' ] || [ "$1" = '1' ]; }

validate_inputs() {
  if [ "${PROFILE_RESOURCE_POLICY:-fixed}" = adaptive ]; then configure_resource_policy; fi
  BUFFER_CLAMPED=0
  PORT_SPEED_MBPS="${PORT_SPEED_MBPS_INPUT:-$DEFAULT_PORT_SPEED_MBPS}"
  BUFFER_TARGET_RTT_MS="${BUFFER_TARGET_RTT_MS_INPUT:-$DEFAULT_BUFFER_TARGET_RTT_MS}"

  [[ "$PORT_SPEED_MBPS" =~ ^[0-9]{1,5}$ ]] ||
    die "$EXIT_USAGE" 'PORT_SPEED_MBPS 必须是 1–10000 的整数。'
  PORT_SPEED_MBPS=$((10#$PORT_SPEED_MBPS))
  if [ "$PORT_SPEED_MBPS" -lt 1 ] || [ "$PORT_SPEED_MBPS" -gt 10000 ]; then
    die "$EXIT_USAGE" 'PORT_SPEED_MBPS 必须在 1–10000 之间。'
  fi

  [[ "$BUFFER_TARGET_RTT_MS" =~ ^[0-9]{2,3}$ ]] ||
    die "$EXIT_USAGE" 'BUFFER_TARGET_RTT_MS 必须是 20–500 的整数。'
  BUFFER_TARGET_RTT_MS=$((10#$BUFFER_TARGET_RTT_MS))
  if [ "$BUFFER_TARGET_RTT_MS" -lt 20 ] || [ "$BUFFER_TARGET_RTT_MS" -gt 500 ]; then
    die "$EXIT_USAGE" 'BUFFER_TARGET_RTT_MS 必须在 20–500 之间。'
  fi

  BUFFER_BDP_BYTES=$((PORT_SPEED_MBPS * 125 * BUFFER_TARGET_RTT_MS))
  BUFFER_TARGET_BYTES=$(((BUFFER_BDP_BYTES * BUFFER_TARGET_NUMERATOR + BUFFER_TARGET_DENOMINATOR - 1) / BUFFER_TARGET_DENOMINATOR))
  if [ "$BUF_MAX_INPUT" = 'auto' ]; then
    BUF_MAX_MODE='auto'
    if [ "${PROFILE_RESOURCE_POLICY:-fixed}" = adaptive ]; then
      BUF_MAX=16777216
      while [ "$BUF_MAX" -lt "$BUFFER_TARGET_BYTES" ] && [ "$BUF_MAX" -lt 268435456 ]; do
        BUF_MAX=$((BUF_MAX * 2))
      done
    elif [ "$BUFFER_TARGET_BYTES" -le 16777216 ]; then
      BUF_MAX=16777216
    elif [ "$BUFFER_TARGET_BYTES" -le 33554432 ]; then
      BUF_MAX=33554432
    else
      BUF_MAX=67108864
    fi
    if [ "$BUF_MAX" -gt "$MAX_BUF_MAX" ]; then
      BUF_MAX="$MAX_BUF_MAX"
      BUF_MAX_MODE='auto-clamped'
      BUFFER_CLAMPED=1
    fi
    if [ "$BUF_MAX" -lt "$BUFFER_TARGET_BYTES" ]; then
      BUF_MAX_MODE='auto-clamped'
      BUFFER_CLAMPED=1
    fi
  else
    [[ "$BUF_MAX_INPUT" =~ ^[0-9]{6,9}$ ]] ||
      die "$EXIT_USAGE" 'BUF_MAX 必须为 auto 或允许范围内的整数字节数。'
    BUF_MAX=$((10#$BUF_MAX_INPUT))
    BUF_MAX_MODE='explicit'
  fi
  if [ "$BUF_MAX" -lt "$MIN_BUF_MAX" ] || [ "$BUF_MAX" -gt "$MAX_BUF_MAX" ]; then
    die "$EXIT_USAGE" "BUF_MAX 必须在 ${MIN_BUF_MAX}–${MAX_BUF_MAX} 字节之间。"
  fi
  BUFFER_COVERAGE_MS=$((BUF_MAX * 8 / (PORT_SPEED_MBPS * 1000)))
  if [ "$BUFFER_CLAMPED" -eq 1 ]; then
    if [ "$BUF_MAX" -lt "$BUFFER_TARGET_BYTES" ]; then
      warn "按 ${PROFILE_LABEL} 的内存预算将自动 socket 上限限制为 $((MAX_BUF_MAX / 1048576)) MiB；约覆盖 ${BUFFER_COVERAGE_MS} ms，未达到 ${BUFFER_TARGET_NUMERATOR}/${BUFFER_TARGET_DENOMINATOR}×BDP 性能目标。"
    else
      warn "按 ${PROFILE_LABEL} 的内存预算将自动 socket 上限限制为 $((MAX_BUF_MAX / 1048576)) MiB；约覆盖 ${BUFFER_COVERAGE_MS} ms，仍覆盖 ${BUFFER_TARGET_NUMERATOR}/${BUFFER_TARGET_DENOMINATOR}×BDP 目标。"
    fi
  fi

  is_bool "$ENABLE_SWAP" || die "$EXIT_USAGE" 'ENABLE_SWAP 只能为 0 或 1。'
  is_bool "$PURGE_CREATED_SWAP" || die "$EXIT_USAGE" 'PURGE_CREATED_SWAP 只能为 0 或 1。'
  is_bool "$REQUIRE_PROXY_SERVICE" || die "$EXIT_USAGE" 'REQUIRE_PROXY_SERVICE 只能为 0 或 1。'
  is_bool "$UPDATE_PREFLIGHT" || die "$EXIT_USAGE" 'UPDATE_PREFLIGHT 只能为 0 或 1。'
  [[ "$SWAP_MB_INPUT" =~ ^[0-9]{3,4}$ ]] ||
    die "$EXIT_USAGE" "SWAP_MB 必须是 512–${SWAP_MAX_MIB} 的整数。"
  SWAP_MB=$((10#$SWAP_MB_INPUT))
  if [ "$SWAP_MB" -lt 512 ] || [ "$SWAP_MB" -gt "$SWAP_MAX_MIB" ]; then
    die "$EXIT_USAGE" "SWAP_MB 必须在 512–${SWAP_MAX_MIB} MiB 之间。"
  fi
}

missing_commands() {
  local cmd
  for cmd in awk grep sed sysctl ip tc ss modprobe modinfo systemctl swapon swapoff mkswap findmnt find flock sha256sum pgrep ps jq stat readlink install nproc date tee sort dirname sync; do
    command -v "$cmd" >/dev/null 2>&1 || printf '%s\n' "$cmd"
  done
}

ensure_required_tools() {
  local missing
  missing="$(missing_commands)"
  if [ -n "$missing" ]; then
    error '缺少必要命令：'
    printf '%s\n' "$missing" >&2
    error '请先执行：apt install -y iproute2 procps kmod util-linux jq'
    exit "$EXIT_UNSUPPORTED"
  fi
}

check_supported_os() {
  [ -r /etc/os-release ] || die "$EXIT_UNSUPPORTED" '/etc/os-release 不可读。'
  # shellcheck disable=SC1091
  . /etc/os-release
  if [ "${ID:-}" != "$TARGET_OS_ID" ] || [ "${VERSION_ID:-}" != "$TARGET_OS_VERSION" ]; then
    die "$EXIT_UNSUPPORTED" "本脚本仅支持 ${TARGET_OS_ID} ${TARGET_OS_VERSION}。"
  fi
  case "$(uname -m)" in
    x86_64 | aarch64) ;;
    *) die "$EXIT_UNSUPPORTED" '本版本支持 x86_64/amd64 和 aarch64/ARM64。' ;;
  esac

  local kernel
  kernel="$(uname -r)"
  case "$TARGET_OS_ID:$TARGET_OS_VERSION:$kernel" in
    debian:12:6.1.* | debian:13:6.12.* | ubuntu:24.04:6.8.* | ubuntu:26.04:7.0.*) ;;
    *) warn "内核 ${kernel} 不属于当前验证基线；将继续按实际 BBR/fq 能力判断。" ;;
  esac
}

memory_mib() { awk '/^MemTotal:/ {print int($2 / 1024); exit}' /proc/meminfo; }

configure_resource_policy() {
  local mem
  mem="$(memory_mib)"
  [[ "$mem" =~ ^[0-9]{1,12}$ ]] && [ "$mem" -ge 384 ] ||
    die "$EXIT_UNSUPPORTED" '自适应配置需要至少 384 MiB 可识别物理内存。'
  # socket 上限按字节计算，不修改按页计量的 tcp_mem，也不随核数线性放大。
  if [ "$mem" -ge 8192 ]; then MAX_BUF_MAX=268435456
  else MAX_BUF_MAX=$((mem * 1048576 / 32)); fi
  [ "$MAX_BUF_MAX" -ge 16777216 ] || MAX_BUF_MAX=16777216
}

check_resource_profile() {
  local mem cpus
  cpus="$(nproc 2>/dev/null || true)"
  mem="$(memory_mib)"
  [[ "$cpus" =~ ^[1-9][0-9]*$ ]] || die "$EXIT_UNSUPPORTED" '无法读取可用逻辑 CPU 数。'
  [[ "$mem" =~ ^[0-9]+$ ]] || die "$EXIT_UNSUPPORTED" '无法读取物理内存。'
  if [ "${PROFILE_RESOURCE_POLICY:-fixed}" = adaptive ]; then configure_resource_policy; fi
  if [ "$cpus" -lt "$PROFILE_CPU_MIN" ] || { [ "$PROFILE_CPU_MAX" -gt 0 ] && [ "$cpus" -gt "$PROFILE_CPU_MAX" ]; }; then
    die "$EXIT_UNSUPPORTED" "检测到 ${cpus} vCPU，不符合 ${PROFILE_LABEL} 的 ${PROFILE_CPU_MIN}–${PROFILE_CPU_MAX} vCPU 范围。"
  fi
  if [ "$mem" -lt "$PROFILE_RAM_MIN_MIB" ] || { [ "$PROFILE_RAM_MAX_MIB" -gt 0 ] && [ "$mem" -gt "$PROFILE_RAM_MAX_MIB" ]; }; then
    die "$EXIT_UNSUPPORTED" "检测到 ${mem} MiB RAM，不符合 ${PROFILE_LABEL} 的 ${PROFILE_RAM_MIN_MIB}–${PROFILE_RAM_MAX_MIB} MiB 范围。"
  fi
}

state_exists() { [ -f "$STATE_FILE" ]; }

external_sysctl_python() {
  command -v python3 >/dev/null 2>&1 || { error '外部 sysctl 接管/恢复需要 python3；未自动安装。'; return 1; }
  python3 - "$@" <<'PY_EXTERNAL_SYSCTL'
#!/usr/bin/env python3
"""有限 sysctl 接管；由生成器嵌入 profile，不是独立安装资产。

仅本模块负责外部文件的字节、元数据、登记替换和持久化。Bash 仍负责
既有 apply/rollback 生命周期与 17 项运行值，不加载整个外部配置。
"""
from __future__ import annotations

import datetime
import fnmatch
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import secrets
import stat
import subprocess
import sys

VERSION = "0.3.3"
ALLOWED = {"net.core.default_qdisc": "fq",
           "net.ipv4.tcp_congestion_control": "bbr", "vm.swappiness": "20"}
KEYS = tuple(ALLOWED) + (
    "net.core.rmem_max", "net.core.wmem_max", "net.core.rmem_default",
    "net.core.wmem_default", "net.ipv4.tcp_rmem", "net.ipv4.tcp_wmem",
    "net.core.netdev_max_backlog", "net.core.somaxconn", "net.ipv4.tcp_max_syn_backlog",
    "net.ipv4.tcp_fastopen", "net.ipv4.tcp_mtu_probing",
    "net.ipv4.tcp_keepalive_time", "net.ipv4.tcp_keepalive_intvl", "net.ipv4.tcp_keepalive_probes")
DIRECTORIES = ("/etc/sysctl.d", "/run/sysctl.d", "/usr/local/lib/sysctl.d",
               "/usr/lib/sysctl.d", "/lib/sysctl.d")
PREFIX = b"# DVT ownership transferred: "
HEX = re.compile(r"[0-9a-f]{64}\Z")
DISTRIBUTION_BASELINE = {"path": "/usr/lib/sysctl.d/50-default.conf",
                         "key": "net.core.default_qdisc", "value": "fq_codel",
                         "package": "linux-sysctl-defaults", "action": "preserve"}


class Conflict(ValueError):
    def __init__(self, reason, code="TAKEOVER_SOURCE_UNSUPPORTED"):
        super().__init__(reason)
        self.code = code


def require(condition, reason, code="TAKEOVER_SOURCE_UNSUPPORTED"):
    if not condition:
        raise Conflict(reason, code)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON member: " + key)
        result[key] = value
    return result


def loads(text):
    return json.loads(text, object_pairs_hook=unique_object)


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()


def digest(data):
    return hashlib.sha256(data).hexdigest()


def utc():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def fields(value, names):
    require(isinstance(value, dict) and set(value) == set(names.split()), "invalid object fields")


def integer(value, minimum=0):
    return type(value) is int and value >= minimum


def fsync_path(path):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def durable_replace(temporary, destination):
    fsync_path(temporary)
    os.replace(temporary, destination)
    fsync_path(Path(destination).parent)


def commit(path, value):
    temporary = Path(str(path) + ".tmp." + secrets.token_hex(16))
    # 已发布的 JSON 即使目录 fsync 失败也保留，调用者必须重新对账。
    fd = os.open(temporary, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "wb") as stream:
            os.fchown(stream.fileno(), 0, 0)
            os.fchmod(stream.fileno(), 0o600)
            stream.write(canonical(value) + b"\n")
            stream.flush()
            os.fsync(stream.fileno())
        durable_replace(temporary, path)
    except BaseException:
        # 仅清理本调用排他创建的 JSON 临时文件；不扫描其他临时路径。
        if temporary.exists():
            temporary.unlink()
        raise


def command(*args):
    result = subprocess.run(args, capture_output=True, text=True,
                            env={**os.environ, "LC_ALL": "C"}, check=False)
    return result


class Takeover:
    def __init__(self, root=Path("/")):
        # root 只供单元测试构造隔离文件树；CLI 没有测试根目录或绕过开关。
        self.root = Path(root)
        self.managed = "/etc/sysctl.d/90-proxy-vps.conf"

    def path(self, logical):
        return self.root / logical.lstrip("/")

    def source_path(self, value):
        require(isinstance(value, str) and value.startswith("/etc/sysctl.d/"), "source path outside sysctl.d")
        require(str(PurePosixPath(value)) == value and PurePosixPath(value).parent == PurePosixPath("/etc/sysctl.d")
                and PurePosixPath(value).suffix == ".conf" and value != self.managed
                and not any(ord(c) < 32 or ord(c) == 127 for c in value), "invalid source path")
        return self.path(value)

    def metadata(self, path):
        current = path
        while current != self.root:
            item = current.lstat()
            require(not stat.S_ISLNK(item.st_mode) and item.st_uid == 0
                    and not item.st_mode & 0o022, "unsafe path ownership/mode: " + str(current))
            if current != path:
                require(stat.S_ISDIR(item.st_mode), "non-directory path component")
            current = current.parent
        item = path.lstat()
        require(stat.S_ISREG(item.st_mode) and item.st_nlink == 1, "source is not a single-link regular file")
        require(not os.listxattr(path, follow_symlinks=False), "xattr/ACL is unsupported")
        result = command("lsattr", "-d", "--", str(path))
        require(result.returncode == 0 and result.stdout.split()
                and set(result.stdout.split()[0]) <= set("-e"), "unsupported/unreadable inode flags")
        return {"uid": item.st_uid, "gid": item.st_gid, "mode": format(stat.S_IMODE(item.st_mode), "03o"),
                "size": item.st_size, "device": item.st_dev, "inode": item.st_ino}

    def local_storage(self, path):
        require(not os.statvfs(path).f_flag & os.ST_RDONLY, "read-only storage is unsupported")
        result = command("findmnt", "-n", "-o", "FSTYPE", "--target", str(path))
        require(result.returncode == 0 and result.stdout.strip() in
                {"ext2", "ext3", "ext4", "xfs", "btrfs", "f2fs", "zfs"},
                "takeover requires supported persistent local storage")
        fsync_path(path if path.is_dir() else path.parent)

    def package_check(self, source):
        # dpkg-query 接受 glob；转义模式字符，随后还要明确区分 no-match 与故障。
        pattern = "".join({"\\": "\\\\", "[": "[[]", "*": "[*]", "?": "[?]"}.get(c, c) for c in source)
        result = command("dpkg-query", "-S", pattern)
        require(result.returncode == 1 and not result.stdout and
                result.stderr.startswith("dpkg-query: no path found matching pattern"),
                "package-owned source or package query failed")
        result = command("dpkg-divert", "--list", pattern)
        require(result.returncode == 0 and not result.stdout.strip() and not result.stderr.strip(),
                "diverted source or diversion query failed")
        registry = self.path("/var/lib/dpkg/alternatives")
        require(registry.is_dir(), "alternatives registry is unavailable")
        for record in registry.iterdir():
            require(record.is_file() and not record.is_symlink(), "unreadable alternatives registry")
            require(source not in record.read_text().split("\n"), "source belongs to alternatives")

    def read_source(self, logical, *, max_bytes=1048576):
        path = self.source_path(logical)
        metadata = self.metadata(path)
        require("system.posix_acl_default" not in os.listxattr(path.parent, follow_symlinks=False),
                "source directory default ACL is unsupported")
        require(metadata["size"] <= max_bytes,
                "source exceeds 1 MiB" if max_bytes == 1048576 else "source exceeds registered transformation size")
        data = path.read_bytes()
        require(len(data) == metadata["size"] and b"\x00" not in data and b"\r" not in data,
                "source must be complete LF text without NUL/CR")
        data.decode("utf-8")
        return data, metadata

    @staticmethod
    def declarations(data):
        result = []
        for number, line in enumerate(data.decode("utf-8").split("\n"), 1):
            stripped = line.strip()
            if not stripped or stripped.startswith(("#", ";")):
                continue
            token = re.split(r"[\s=]", stripped, maxsplit=1)[0]
            normalized = re.sub(r"[./]+", ".", token.lstrip("-/"))
            relevant = [key for key in KEYS if fnmatch.fnmatchcase(key, normalized)]
            require(token and re.fullmatch(r"[-A-Za-z0-9_./*?\[\]!]+", token), "unrecognized sysctl syntax")
            if not relevant:
                continue
            match = re.fullmatch(r"[ \t]*([a-z0-9_.]+)[ \t]*=[ \t]*([^\s#;]+(?:[ \t]+[^\s#;]+)*)[ \t]*", line)
            for key in relevant:
                result.append({"key": key, "line_number": number, "text": line,
                               "value": match.group(2).strip() if match else None,
                               "simple": bool(match and token == key)})
        return result

    def inventory(self, source, original=None, owned=False):
        files = []
        for directory in DIRECTORIES:
            parent = self.path(directory)
            if not parent.exists():
                require(not parent.is_symlink(), "broken sysctl directory")
                continue
            require(parent.is_dir(), "invalid sysctl directory")
            for path in sorted(parent.iterdir()):
                if path.name.endswith(".conf"):
                    files.append((directory, str(PurePosixPath(directory) / path.name), path))
        sysconf = self.path("/etc/sysctl.conf")
        if sysconf.exists() or sysconf.is_symlink():
            files.append(("legacy", "/etc/sysctl.conf", sysconf))
        winners = {"systemd": {}, "procps": {}}
        for directory, logical, path in files:
            if directory == "legacy":
                continue
            for loader in winners:
                if loader == "systemd" and directory == "/lib/sysctl.d":
                    continue
                winners[loader].setdefault(path.name, str(path.resolve()))
        records, active = [], []
        seen = set()
        for directory, logical, path in files:
            real = str(path.resolve(strict=True))
            # /dev/null 遮蔽仍参与 basename 优先级；不打开设备或其他特殊对象。
            if path.is_symlink() and real == "/dev/null":
                continue
            require(stat.S_ISREG(path.stat().st_mode), "special sysctl configuration is unsupported")
            # 已验证的 DVT 文件不参与外部所有者判断；仍参与 basename 遮蔽。
            is_source = real == str(self.source_path(source).resolve())
            data = original if is_source and original is not None else path.read_bytes()
            declarations = [] if owned and logical == self.managed else self.declarations(data)
            if not declarations:
                continue
            loaders = [loader for loader in winners if
                       (directory == "legacy" and loader == "procps") or
                       (directory != "legacy" and winners[loader].get(path.name) == real)]
            records.append({"logical": logical, "real": real, "loaders": loaders,
                            "declarations": declarations if is_source else
                            [{k: v for k, v in d.items() if k != "line_number"} for d in declarations]})
            for declaration in declarations:
                identity = (real, declaration["line_number"], declaration["key"])
                if loaders and identity not in seen:
                    active.append({**declaration, "path": real})
                    seen.add(identity)
        return records, active

    def distribution_baseline(self, entry, source, records, active):
        baseline = DISTRIBUTION_BASELINE
        path = self.path(baseline["path"])
        require(entry["key"] == baseline["key"] and
                re.fullmatch(r"[ \t]*-?net\.core\.default_qdisc[ \t]*=[ \t]*fq_codel[ \t]*", entry["text"]),
                "unsupported distribution baseline: " + entry["path"], "TAKEOVER_MULTIPLE_OWNERS")
        source_path = str(self.source_path(source))
        require(any(item["path"] == source_path and item["key"] == baseline["key"]
                    and item["simple"] and item["value"] == "fq" for item in active),
                "distribution baseline requires an explicit selected fq definition", "TAKEOVER_MULTIPLE_OWNERS")
        require(path.name < PurePosixPath(source).name and path.name < PurePosixPath(self.managed).name,
                "distribution baseline must precede source and DVT", "TAKEOVER_MULTIPLE_OWNERS")
        # realpath 去重不能隐藏另一个更晚加载的文件名；只认可发行版同名 /lib 别名。
        require(all(row["logical"] in {baseline["path"], "/lib/sysctl.d/50-default.conf"}
                    for row in records if row["real"] == str(path) and row["loaders"]),
                "distribution baseline has an unsupported loading alias", "TAKEOVER_MULTIPLE_OWNERS")
        for real in (str(path), source_path):
            loaders = {loader for row in records if row["real"] == real for loader in row["loaders"]}
            require(loaders == {"systemd", "procps"}, "distribution baseline loading relationship is ambiguous")
        metadata = self.metadata(path)
        require(metadata["gid"] == 0 and metadata["size"] <= 1048576, "unsafe distribution baseline metadata")
        data = path.read_bytes()
        require(len(data) == metadata["size"] and b"\x00" not in data and b"\r" not in data,
                "invalid distribution baseline text")
        declarations = self.declarations(data)
        require(len(declarations) == 1 and declarations[0]["key"] == entry["key"]
                and declarations[0]["text"] == entry["text"], "distribution baseline definition changed",
                "TAKEOVER_MULTIPLE_OWNERS")
        owner = command("dpkg-query", "-S", baseline["path"])
        require(owner.returncode == 0 and not owner.stderr.strip() and
                owner.stdout.strip() == baseline["package"] + ": " + baseline["path"],
                "distribution baseline package ownership is unconfirmed")
        checksum = command("dpkg-query", "--control-show", baseline["package"], "md5sums")
        require(checksum.returncode == 0 and not checksum.stderr.strip(), "distribution package checksum query failed")
        matches = [parts[0] for line in checksum.stdout.split("\n")
                   if len(parts := line.split()) == 2 and parts[1] == baseline["path"].lstrip("/")]
        # 本地包数据库一致性检查；不把 MD5 描述为发行版身份认证。
        require(len(matches) == 1 and re.fullmatch(r"[0-9a-f]{32}", matches[0]) and
                hashlib.md5(data, usedforsecurity=False).hexdigest() == matches[0],
                "distribution baseline differs from installed package")
        return dict(baseline)

    def selected(self, source, data, owned=False):
        records, active = self.inventory(source, data, owned)
        selected, seen, baselines = [], set(), []
        for entry in active:
            if entry["path"] == str(self.path(DISTRIBUTION_BASELINE["path"])):
                baselines.append(self.distribution_baseline(entry, source, records, active))
                continue
            require(entry["simple"], "unsupported relevant sysctl syntax: " + entry["path"] + ":" + entry["key"], "TAKEOVER_SYNTAX_UNSUPPORTED")
            require(entry["path"] == str(self.source_path(source)) and entry["key"] in ALLOWED,
                    "competing managed sysctl definition: " + entry["key"], "TAKEOVER_MULTIPLE_OWNERS")
            key, value = entry["key"], entry["value"]
            require(key not in seen, "duplicate sysctl definition", "TAKEOVER_MULTIPLE_OWNERS")
            seen.add(key)
            if key == "vm.swappiness":
                require(re.fullmatch(r"[0-9]{1,3}", value) and int(value) <= 200, "invalid swappiness")
            else:
                require(value == ALLOWED[key], "unsupported algorithm")
            selected.append({"key": key, "line_number": entry["line_number"],
                             "persisted_value": value, "target_value": ALLOWED[key]})
        require(1 <= len(selected) <= 3, "no eligible active assignments")
        require(len(baselines) <= 1, "multiple distribution baselines", "TAKEOVER_MULTIPLE_OWNERS")
        inventory = records + ([{"distribution_baselines": baselines}] if baselines else [])
        return sorted(selected, key=lambda item: item["key"]), digest(canonical(inventory)), baselines

    @staticmethod
    def transform(data, keys):
        numbers = {entry["line_number"] for entry in keys}
        return b"\n".join((PREFIX if i in numbers else b"") + line
                         for i, line in enumerate(data.split(b"\n"), 1))

    def plan(self, source, context):
        data, metadata = self.read_source(source)
        self.package_check(source)
        self.local_storage(self.source_path(source))
        self.local_storage(self.path("/var/lib"))
        keys, inventory, baselines = self.selected(source, data)
        for entry in keys:
            result = command("sysctl", "-n", entry["key"])
            require(result.returncode == 0 and result.stdout.strip(), "runtime sysctl read failed")
            entry["runtime_value"] = result.stdout.strip()
        plan = {"plan_version": 1, "target": context["target"],
                "source": {"path": source, "sha256": digest(data), "metadata": metadata,
                           "transferred_sha256": digest(self.transform(data, keys))},
                "inventory_sha256": inventory, "keys": keys, "distribution_baselines": baselines,
                "apply_intent": context["apply_intent"],
                "source_attestation": "operator-attested-static"}
        return {"plan": plan, "sha256": digest(canonical(plan))}

    def validate(self, state, state_dir):
        require("external_sysctl_takeover" in state, "missing version-scoped extension")
        e = state["external_sysctl_takeover"]
        if e is None:
            return
        require(state["schema_version"] == 4 and state["script_version"] == VERSION, "wrong extension version")
        originals = state["original_sysctls"]
        require(isinstance(originals, dict) and set(originals) == set(KEYS)
                and all(isinstance(value, str) and value.strip() for value in originals.values()),
                "incomplete original sysctl snapshot")
        pending_swap = state["swap"]["creation_pending"]
        require(type(pending_swap) is bool, "invalid swap creation intent")
        if pending_swap:
            require(state["state"] in {"APPLYING", "DEGRADED"} and state["swap"]["created_by_script"] is False
                    and state["swap"]["active"] is False and state["swap"]["fstab_entry_created"] is False
                    and integer(state["swap"]["size_mib"], 512) and state["swap"]["size_mib"] <= 4096,
                    "invalid pending swap phase/ownership")
        fields(e, "format_version phase plan_sha256 inventory_sha256 source_path backup_path original_sha256 transferred_sha256 original_metadata keys authorization pending_file last_error")
        require(type(e["format_version"]) is int and e["format_version"] == 1, "unknown extension format")
        self.source_path(e["source_path"])
        require(e["backup_path"] == str(Path(state_dir) / "external-sysctl.original"), "invalid backup path")
        for name in ("plan_sha256", "inventory_sha256", "original_sha256", "transferred_sha256"):
            require(isinstance(e[name], str) and HEX.fullmatch(e[name]), "invalid digest")
        metadata = e["original_metadata"]
        fields(metadata, "uid gid mode size device inode")
        require(all(integer(metadata[k]) for k in ("uid", "gid", "size", "device", "inode"))
                and metadata["uid"] == 0 and metadata["size"] <= 1048576
                and isinstance(metadata["mode"], str) and re.fullmatch(r"[0-7]{3,4}", metadata["mode"])
                and not int(metadata["mode"], 8) & 0o022, "invalid original metadata")
        keys = e["keys"]
        require(isinstance(keys, list) and 1 <= len(keys) <= 3, "invalid keys")
        seen = []
        for item in keys:
            fields(item, "key line_number persisted_value target_value")
            key, value = item["key"], item["persisted_value"]
            require(key in ALLOWED and item["target_value"] == ALLOWED[key] and
                    integer(item["line_number"], 1) and isinstance(value, str), "invalid selected key")
            require((key == "vm.swappiness" and re.fullmatch(r"[0-9]{1,3}", value) and int(value) <= 200)
                    or (key != "vm.swappiness" and value == ALLOWED[key]), "invalid persisted value")
            seen.append(key)
        require(seen == sorted(set(seen)) and len({k["line_number"] for k in keys}) == len(keys), "duplicate keys/lines")
        a = e["authorization"]
        fields(a, "method accepted_plan_sha256 accepted_boot_id accepted_at source_attestation")
        require(a["method"] == "plan-digest" and a["accepted_plan_sha256"] == e["plan_sha256"]
                and a["source_attestation"] == "operator-attested-static"
                and re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", a["accepted_boot_id"])
                and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", a["accepted_at"]), "invalid authorization")
        allowed = {"PREPARED": {"PREPARED"}, "APPLYING": {"PREPARED", "TRANSFER_PENDING", "TRANSFERRED"},
                   "APPLIED": {"TRANSFERRED"}, "VERIFIED": {"TRANSFERRED"},
                   "RECONFIGURING": {"TRANSFERRED"}, "ROLLBACK_PENDING": {"RESTORE_PENDING", "RESTORED"},
                   "DEGRADED": {"PREPARED", "TRANSFER_PENDING", "TRANSFERRED", "RESTORE_PENDING", "RESTORED"},
                   "SWAP_RETAINED": {"RESTORED"}}
        require(e["phase"] in allowed.get(state["state"], set()), "illegal global/child phase pair")
        require(state["provider_sysctl_transfer"]["required"] is False and
                state["provider_sysctl_transfer"]["state"] == "NOT_REQUIRED", "two external owners")
        require(state.get("rollback_cleanup_ready") is not True or
                (state["state"] == "ROLLBACK_PENDING" and e["phase"] == "RESTORED" and e["pending_file"] is None),
                "invalid cleanup checkpoint")
        pending = e["pending_file"]
        if pending is not None:
            fields(pending, "purpose path expected_sha256 expected_uid expected_gid expected_mode")
            require(pending["purpose"] in ("transfer", "restore") and
                    re.fullmatch(r"/etc/sysctl.d/\.dvt-sysctl-[0-9a-f]{32}\.tmp", pending["path"]), "invalid pending path")
            expected_phase = "TRANSFER_PENDING" if pending["purpose"] == "transfer" else "RESTORE_PENDING"
            require(e["phase"] == expected_phase and
                    pending["expected_sha256"] == e["transferred_sha256" if pending["purpose"] == "transfer" else "original_sha256"]
                    and all(pending["expected_" + k] == metadata[k] for k in ("uid", "gid", "mode")), "invalid pending intent")
        require(e["phase"] != "TRANSFER_PENDING" or pending is not None, "missing transfer registration")
        if e["last_error"] is not None:
            error = e["last_error"]
            fields(error, "reason_code operation observed_phase at")
            require(error["reason_code"] in {"TAKEOVER_BACKUP_INVALID", "TAKEOVER_SOURCE_CHANGED", "TAKEOVER_RECOVERY_REQUIRED"}
                    and error["operation"] in {"transfer", "restore", "rollback"}
                    and error["observed_phase"] in set().union(*allowed.values())
                    and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", error["at"]), "invalid error record")

    def prepare(self, state_path, envelope, final_dir):
        plan = envelope["plan"]
        require(digest(canonical(plan)) == envelope["sha256"], "invalid plan envelope")
        state = loads(state_path.read_text())
        source = plan["source"]
        data, metadata = self.read_source(source["path"])
        require(digest(data) == source["sha256"] and metadata == source["metadata"], "source changed after confirmation")
        require(all(state["original_sysctls"][k["key"]].strip() == k["runtime_value"] for k in plan["keys"]), "runtime baseline changed")
        keys = [{k: v for k, v in item.items() if k != "runtime_value"} for item in plan["keys"]]
        backup = state_path.parent / "external-sysctl.original"
        fd = os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "wb") as stream:
            os.fchown(stream.fileno(), 0, 0)
            os.fchmod(stream.fileno(), 0o600)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        require(digest(backup.read_bytes()) == source["sha256"], "backup verification failed")
        state["external_sysctl_takeover"] = {
            "format_version": 1, "phase": "PREPARED", "plan_sha256": envelope["sha256"],
            "inventory_sha256": plan["inventory_sha256"], "source_path": source["path"],
            "backup_path": str(Path(final_dir) / backup.name), "original_sha256": source["sha256"],
            "transferred_sha256": source["transferred_sha256"], "original_metadata": metadata,
            "keys": keys, "authorization": {"method": "plan-digest", "accepted_plan_sha256": envelope["sha256"],
                "accepted_boot_id": plan["target"]["boot_id"], "accepted_at": utc(),
                "source_attestation": "operator-attested-static"}, "pending_file": None, "last_error": None}
        state["swap"]["creation_pending"] = False
        self.validate(state, final_dir)
        commit(state_path, state)
        fsync_path(state_path.parent / "qdisc-original.json")
        fsync_path(state_path.parent)

    def repeated_intent(self, state, state_dir, context):
        self.validate(state, state_dir)
        e = state["external_sysctl_takeover"]
        # 摘要不代替当前维护权：接管后新增的包、diversion 或 alternatives 登记必须阻断。
        self.package_check(e["source_path"])
        original = Path(e["backup_path"]).read_bytes()
        require(digest(original) == e["original_sha256"], "backup/content binding failed", "TAKEOVER_BACKUP_INVALID")
        selected, inventory, baselines = self.selected(e["source_path"], original, owned=True)
        require(selected == e["keys"] and inventory == e["inventory_sha256"], "relevant configuration inventory changed")
        context["target"]["boot_id"] = e["authorization"]["accepted_boot_id"]
        plan = {"plan_version": 1, "target": context["target"],
                "source": {"path": e["source_path"], "sha256": e["original_sha256"],
                           "metadata": e["original_metadata"], "transferred_sha256": e["transferred_sha256"]},
                "inventory_sha256": e["inventory_sha256"],
                "distribution_baselines": baselines,
                "keys": [{**k, "runtime_value": state["original_sysctls"][k["key"]].strip()} for k in e["keys"]],
                "apply_intent": context["apply_intent"], "source_attestation": "operator-attested-static"}
        require(digest(canonical(plan)) == e["plan_sha256"], "repeated apply intent differs from accepted plan", "TAKEOVER_PLAN_CHANGED")

    def guard(self, state, state_dir, mode="restore"):
        self.validate(state, state_dir)
        e = state["external_sysctl_takeover"]
        backup = Path(e["backup_path"])
        item = backup.lstat()
        require(stat.S_ISREG(item.st_mode) and item.st_nlink == 1 and item.st_uid == item.st_gid == 0
                and stat.S_IMODE(item.st_mode) == 0o600, "unsafe backup")
        original = backup.read_bytes()
        transferred = self.transform(original, e["keys"])
        require(digest(original) == e["original_sha256"] and
                digest(transferred) == e["transferred_sha256"], "backup/content binding failed", "TAKEOVER_BACKUP_INVALID")
        # 仅已登记且摘要绑定的注释前缀可以扩展读取上限；原文件准入仍是 1 MiB。
        data, metadata = self.read_source(e["source_path"], max_bytes=len(transferred))
        require(all(metadata[k] == e["original_metadata"][k] for k in ("uid", "gid", "mode")), "source metadata drift")
        observed = digest(data)
        require(observed in {e["original_sha256"], e["transferred_sha256"]}, "external source edited; preserving evidence", "TAKEOVER_SOURCE_CHANGED")
        if e["phase"] == "RESTORED":
            require(observed == e["original_sha256"] and
                    not self.path(self.managed).exists() and not self.path(self.managed).is_symlink(),
                    "RESTORED checkpoint no longer matches source/DVT file")
        if mode == "verify":
            require(e["phase"] == "TRANSFERRED" and observed == e["transferred_sha256"], "takeover is not transferred")
        if mode == "transfer":
            require(observed == e["original_sha256"] and metadata == e["original_metadata"], "source identity changed")
            for key in e["keys"]:
                result = command("sysctl", "-n", key["key"])
                require(result.returncode == 0 and result.stdout.strip() == state["original_sysctls"][key["key"]].strip(), "runtime changed before transfer")
        self.package_check(e["source_path"])
        selected, inventory, _ = self.selected(e["source_path"], original, owned=True)
        require(selected == e["keys"] and inventory == e["inventory_sha256"], "relevant configuration inventory changed")
        pending = e["pending_file"]
        if pending:
            path = self.path(pending["path"])
            if path.exists() or path.is_symlink():
                attrs = self.metadata(path)
                require(all(attrs[k] == pending["expected_" + k] for k in ("uid", "gid", "mode"))
                        and digest(path.read_bytes()) == pending["expected_sha256"],
                        "partial/unknown pending file; manual reconciliation required", "TAKEOVER_RECOVERY_REQUIRED")
        return original, observed

    def replace_source(self, state_path, purpose):
        state = loads(state_path.read_text())
        original, observed = self.guard(state, state_path.parent, purpose)
        e = state["external_sysctl_takeover"]
        if purpose == "restore" and observed == e["original_sha256"]:
            # rename 后目录同步失败时，原字节已可见；重试必须先确认持久化再清意图。
            fsync_path(self.source_path(e["source_path"]).parent)
        pending = e["pending_file"]
        if pending:
            path = self.path(pending["path"])
            if path.exists():
                path.unlink()
            fsync_path(path.parent)
            # 旧意图先清除；不让第二条随机路径覆盖尚未对账的证据。
            e["pending_file"] = None
        desired = e["transferred_sha256" if purpose == "transfer" else "original_sha256"]
        if purpose == "restore":
            state["state"] = "ROLLBACK_PENDING"
            e["phase"] = "RESTORE_PENDING"
            self.validate(state, state_path.parent)
            commit(state_path, state)
        if observed != desired:
            path = self.path("/etc/sysctl.d/.dvt-sysctl-" + secrets.token_hex(16) + ".tmp")
            e["pending_file"] = {"purpose": purpose, "path": "/etc/sysctl.d/" + path.name,
                "expected_sha256": desired, **{"expected_" + k: e["original_metadata"][k] for k in ("uid", "gid", "mode")}}
            e["phase"] = "TRANSFER_PENDING" if purpose == "transfer" else "RESTORE_PENDING"
            self.validate(state, state_path.parent)
            commit(state_path, state)
            data = self.transform(original, e["keys"]) if purpose == "transfer" else original
            fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_WRONLY, 0o600)
            with os.fdopen(fd, "wb") as stream:
                stream.write(data)
                stream.flush()
                os.fchown(stream.fileno(), e["original_metadata"]["uid"], e["original_metadata"]["gid"])
                os.fchmod(stream.fileno(), int(e["original_metadata"]["mode"], 8))
                os.fsync(stream.fileno())
            self.guard(state, state_path.parent, purpose)
            durable_replace(path, self.source_path(e["source_path"]))
            require(digest(self.source_path(e["source_path"]).read_bytes()) == desired, "source replacement verification failed")
        e["pending_file"] = None
        e["last_error"] = None
        if purpose == "transfer":
            e["phase"] = "TRANSFERRED"
        # RESTORE_PENDING 保持到 Bash 已移除 DVT sysctl 并同步目录。
        self.validate(state, state_path.parent)
        commit(state_path, state)


def main(argv):
    operation, *args = argv
    engine = Takeover()
    if operation == "plan":
        print(canonical(engine.plan(args[0], loads(args[1]))).decode())
    elif operation == "validate":
        state = loads(Path(args[0]).read_text())
        engine.validate(state, args[1])
    elif operation == "prepare":
        engine.prepare(Path(args[0]), loads(args[1]), args[2])
    elif operation == "repeat":
        path = Path(args[0])
        engine.repeated_intent(loads(path.read_text()), path.parent, loads(args[1]))
    elif operation in ("transfer", "restore"):
        engine.replace_source(Path(args[0]), operation)
    elif operation in ("guard", "verify", "original"):
        path = Path(args[0])
        state = loads(path.read_text())
        _, observed = engine.guard(state, path.parent, "verify" if operation == "verify" else "restore")
        if operation == "original":
            require(observed == state["external_sysctl_takeover"]["original_sha256"] and
                    state["external_sysctl_takeover"]["pending_file"] is None, "source not fully restored")
    elif operation == "restored":
        path = Path(args[0])
        state = loads(path.read_text())
        require(not engine.path(engine.managed).exists(), "DVT sysctl still exists")
        state["external_sysctl_takeover"]["phase"] = "RESTORED"
        engine.validate(state, path.parent)
        commit(path, state)
    elif operation == "failure":
        path = Path(args[0])
        state = loads(path.read_text())
        engine.validate(state, path.parent)
        e = state["external_sysctl_takeover"]
        require(not state.get("rollback_cleanup_ready") and state["state"] != "SWAP_RETAINED", "cleanup state cannot reenter recovery")
        e["last_error"] = {"reason_code": "TAKEOVER_RECOVERY_REQUIRED", "operation": args[1],
                           "observed_phase": e["phase"], "at": utc()}
        state["state"] = "DEGRADED"
        engine.validate(state, path.parent)
        commit(path, state)
    elif operation == "commit":
        temporary, target = map(Path, args)
        state = loads(temporary.read_text())
        engine.validate(state, target.parent)
        os.chmod(temporary, 0o600)
        os.chown(temporary, 0, 0)
        durable_replace(temporary, target)
    elif operation == "sync":
        for path in args:
            fsync_path(Path(path))
    else:
        raise Conflict("unknown takeover operation")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (Conflict, OSError, ValueError, KeyError, TypeError) as exc:
        print("[x] " + getattr(exc, "code", "TAKEOVER_RECOVERY_REQUIRED") +
              " operation=" + (sys.argv[1] if len(sys.argv) > 1 else "unknown") + ": " + str(exc), file=sys.stderr)
        sys.exit(4)
PY_EXTERNAL_SYSCTL
}

external_sysctl_active() {
  [ -f "${STATE_FILE:-}" ] && jq -e '.external_sysctl_takeover | type == "object"' "$STATE_FILE" >/dev/null 2>&1
}

external_sysctl_plan() {
  local context path
  [ "$TARGET_OS_ID:$TARGET_OS_VERSION" = 'debian:13' ] ||
    die "$EXIT_UNSUPPORTED" '本候选仅在 Debian 13 开放新的外部 sysctl 接管；其他平台保留既有路径。'
  [ "$UPDATE_PREFLIGHT" = '0' ] || die "$EXIT_USAGE" '升级预检不能启动外部 sysctl 接管。'
  [ ! -e "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] || die "$EXIT_CONFLICT" '新接管仅接受无状态的首次 apply。'
  for path in "${STATE_DIR}.init."*; do
    [ ! -e "$path" ] && [ ! -L "$path" ] || die "$EXIT_CONFLICT" '发现初始事务暂存材料，请先核对归属。'
  done
  [ ! -e /var/lib/debian-vps-tuning-migrations/active ] && [ ! -L /var/lib/debian-vps-tuning-migrations/active ] ||
    die "$EXIT_CONFLICT" '存在迁移登记；不能开始新接管。'
  context="$(external_sysctl_context)" || return 1
  EXTERNAL_SYSCTL_PLAN="$(external_sysctl_python plan "$DVT_SYSCTL_TAKEOVER_PATH" "$context")" ||
    die "$EXIT_CONFLICT" '外部 sysctl 接管检查失败；未修改配置。'
}

external_sysctl_context() {
  local units units_explicit=false
  [ -z "$PROXY_SERVICE_UNITS_INPUT" ] || units_explicit=true
  units="$(profile_service_units | LC_ALL=C sort -u | jq -Rsc 'split("\n") | map(select(length>0))')" || return 1
  jq -cn --arg version "$SCRIPT_VERSION" --arg hash "$(sha256sum "${BASH_SOURCE[0]}" | awk '{print $1}')" \
    --arg os "$TARGET_OS_ID" --arg osv "$TARGET_OS_VERSION" --arg profile "$PROFILE_ID" \
    --arg boot "$(cat /proc/sys/kernel/random/boot_id)" --argjson port "$PORT_SPEED_MBPS" \
    --argjson rtt "$BUFFER_TARGET_RTT_MS" --arg mode "$BUF_MAX_MODE" --argjson buf "$BUF_MAX" \
    --argjson swap "$ENABLE_SWAP" --argjson size "$SWAP_MB" --argjson units "$units" --argjson explicit "$units_explicit" --argjson require "$REQUIRE_PROXY_SERVICE" \
    '{target:{script_version:$version,script_sha256:$hash,os_id:$os,os_version:$osv,profile_id:$profile,boot_id:$boot},
      apply_intent:{port_mbps:$port,target_rtt_ms:$rtt,buffer_mode:$mode,buffer_max_bytes:$buf,
         swap_enabled:($swap==1),swap_mib:(if $swap==1 then $size else null end),proxy_units:$units,proxy_units_explicit:$explicit,require_proxy_service:($require==1)}}'
}

external_sysctl_show_plan() {
  printf '%s\n' "$EXTERNAL_SYSCTL_PLAN" | jq -r '.plan.keys[] | "[takeover] \(.key): persisted=\(.persisted_value) runtime=\(.runtime_value) target=\(.target_value)"'
  printf '%s\n' "$EXTERNAL_SYSCTL_PLAN" | jq -r '.plan.distribution_baselines[] | "[baseline] \(.path): \(.key)=\(.value) package=\(.package)（发行版基线，保留不改）"'
  info '只接管列出的行，保留其他内容；确认即声明该文件由操作者负责且无持续生成者。'
  printf 'takeover_plan_sha256=%s\n' "$(jq -r '.sha256' <<<"$EXTERNAL_SYSCTL_PLAN")"
  printf 'DVT_SYSCTL_TAKEOVER_PLAN_V1=%s\n' "$EXTERNAL_SYSCTL_PLAN"
}

state_file_path_is_valid() {
  local candidate="$1" result saved_version
  [ -f "$candidate" ] && [ ! -L "$candidate" ] || return 1
  [ "$(stat -c '%u' "$candidate" 2>/dev/null || true)" = '0' ] || return 1
  [ -s "$candidate" ] || return 1
  result="$(jq -c -e -s --argjson schema "$STATE_SCHEMA_VERSION" \
    --argjson legacy_schema "$LEGACY_STATE_SCHEMA_VERSION" --argjson update_preflight "$UPDATE_PREFLIGHT" \
    --arg version "$SCRIPT_VERSION" --arg profile "$PROFILE_ID" \
    --arg provider_file "${SYSCTL_SCAN_ROOT}/sysctl.conf" \
    --arg provider_backup "${STATE_DIR}/provider-sysctl.conf.original" '
    length == 1 and
    (.[0] |
      type == "object" and
      ((.schema_version == $schema) or ($update_preflight == 1 and .schema_version == $legacy_schema)) and
      (.script_version | type == "string") and
      .profile.id == $profile and
      (.state | type == "string") and
      (.network | type == "object") and
      (.original_sysctls | type == "object") and
      (.qdisc.file | type == "string") and
      (.qdisc.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
      (.swap | type == "object") and
      ((.swap | has("fstab_entry_created") | not) or (.swap.fstab_entry_created | type == "boolean")) and
      (.managed_files | type == "array") and
      (.timestamps | type == "object") and
      ((has("rollback_cleanup_ready") | not) or (.rollback_cleanup_ready | type == "boolean")) and
      (if .schema_version == $schema then
        (.script_version == $version or
          ($update_preflight == 1 and
            (.script_version | test("^(0\\.1\\.0-rc\\.([1-9]|1[0-9])|0\\.2\\.0-rc\\.[23456]|0\\.3\\.0-rc\\.2|0\\.3\\.0|0\\.3\\.1-rc\\.1|0\\.3\\.1|0\\.3\\.2-rc\\.1|0\\.3\\.2)$")))) and
        (.provider_sysctl_transfer | type == "object") and
        (.provider_sysctl_transfer.required | type == "boolean") and
        (.provider_sysctl_transfer.source_path == $provider_file) and
        (.provider_sysctl_transfer.backup_path == $provider_backup) and
        (.provider_sysctl_transfer.keys | type == "array") and
        (.provider_sysctl_transfer.state | IN("NOT_REQUIRED", "DETECTED", "PLANNED", "TRANSFERRED", "RESTORED")) and
        (if .provider_sysctl_transfer.required then
          (.provider_sysctl_transfer.original_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
          (.provider_sysctl_transfer.original_uid | type == "number") and
          (.provider_sysctl_transfer.original_gid | type == "number") and
          (.provider_sysctl_transfer.original_mode | type == "string" and test("^[0-7]{3,4}$")) and
          (.provider_sysctl_transfer.keys | length > 0 and length <= 2) and
          (all(.provider_sysctl_transfer.keys[];
            (.key == "net.core.default_qdisc" and .value == "fq") or
            (.key == "net.ipv4.tcp_congestion_control" and .value == "bbr"))) and
          (([.provider_sysctl_transfer.keys[].key] | unique | length) == (.provider_sysctl_transfer.keys | length)) and
          (if .provider_sysctl_transfer.state == "PLANNED" or .provider_sysctl_transfer.state == "TRANSFERRED" then
            (.provider_sysctl_transfer.backup_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
            (.provider_sysctl_transfer.transferred_sha256 | type == "string" and test("^[0-9a-f]{64}$"))
          elif .provider_sysctl_transfer.state == "DETECTED" then
            .provider_sysctl_transfer.backup_sha256 == null and .provider_sysctl_transfer.transferred_sha256 == null
          else true end)
        else
          .provider_sysctl_transfer.state == "NOT_REQUIRED" and
          .provider_sysctl_transfer.original_sha256 == null and
          .provider_sysctl_transfer.backup_sha256 == null and
          .provider_sysctl_transfer.transferred_sha256 == null and
          ((.provider_sysctl_transfer.original_uid == null and
            .provider_sysctl_transfer.original_gid == null and
            .provider_sysctl_transfer.original_mode == null) or
           (.provider_sysctl_transfer.original_uid == 0 and
            .provider_sysctl_transfer.original_gid == 0 and
            .provider_sysctl_transfer.original_mode == "000")) and
          (.provider_sysctl_transfer.keys | length == 0)
        end)
      else (.script_version | test("^0\\.1\\.0-rc\\.([1-9]|1[01])$")) end))
  ' "$candidate" 2>/dev/null)" || return 1
  [ "$result" = 'true' ] || return 1
  saved_version="$(jq -r '.script_version' "$candidate")" || return 1
  if [ "$saved_version" = "$SCRIPT_VERSION" ] || [ "$saved_version" = '0.3.2-rc.1' ] || [ "$saved_version" = '0.3.2' ]; then
    jq -e 'has("external_sysctl_takeover")' "$candidate" >/dev/null || return 1
    if jq -e '.external_sysctl_takeover != null' "$candidate" >/dev/null; then
      # 旧版本的接管责任由其固定 Release 恢复；目标预检不把它解释为自己的状态。
      [ "$saved_version" = "$SCRIPT_VERSION" ] || return 1
      external_sysctl_python validate "$candidate" "$STATE_DIR" || return 1
    else
      [ ! -e "${STATE_DIR}/external-sysctl.original" ] && [ ! -L "${STATE_DIR}/external-sysctl.original" ] || return 1
      # jq 默认以后出现的成员为准；不能让第二个 null 隐藏已登记的接管责任。
      # 显式消费流，避免 jq 1.7 的 stream+slurp 在 EOF 再产生空批次。
      jq --stream -n -e '[inputs | select(length == 2 and .[0][0] == "external_sysctl_takeover")] ==
        [[["external_sysctl_takeover"],null]]' "$candidate" >/dev/null || return 1
    fi
  else
    jq -e 'has("external_sysctl_takeover") | not' "$candidate" >/dev/null || return 1
  fi
}

state_file_is_valid() { state_file_path_is_valid "$STATE_FILE"; }

validate_state_file() {
  local saved_version=''
  state_exists || return 0
  state_file_is_valid && return 0
  if [ "$UPDATE_PREFLIGHT" = '0' ] && [ ! -L "$STATE_FILE" ] &&
    [ "$(stat -c '%u' "$STATE_FILE" 2>/dev/null || true)" = '0' ]; then
    saved_version="$(jq -er -s --arg profile "$PROFILE_ID" --argjson schema "$STATE_SCHEMA_VERSION" '
      select(length == 1) | .[0] |
      select(.schema_version == $schema and .profile.id == $profile) |
      .script_version | select(type == "string" and test("^[0-9]+\\.[0-9]+\\.[0-9]+(-rc\\.[0-9]+)?$"))
    ' "$STATE_FILE" 2>/dev/null || true)"
    if [ -n "$saved_version" ] && [ "$saved_version" != "$SCRIPT_VERSION" ]; then
      die "$EXIT_CONFLICT" "状态属于版本 ${saved_version}，当前脚本为 ${SCRIPT_VERSION}；请使用固定目标总控执行 update 只读升级检查，保留旧状态并使用对应来源版本处理恢复。"
    fi
  fi
  die "$EXIT_CONFLICT" "状态文件为空、损坏、包含多份 JSON 或 schema/profile/版本不匹配：${STATE_FILE}。不要继续 apply；只有确认它来自 rc.2 首次系统写入前的失败，才可使用 ALLOW_EMPTY_STATE_RECOVERY=1 执行 recover。"
}

state_get() { jq -er "$1" "$STATE_FILE"; }

atomic_json_commit() {
  local target="$1" tmp="$2"
  if jq -e '.external_sysctl_takeover | type == "object"' "$tmp" >/dev/null 2>&1; then
    external_sysctl_python commit "$tmp" "$target"
    return $?
  fi
  if [ ! -f "$tmp" ] || [ -L "$tmp" ] || [ ! -s "$tmp" ] ||
    ! jq -e -s 'length == 1 and (.[0] | type == "object")' "$tmp" >/dev/null ||
    ! chmod 0600 "$tmp" || ! chown root:root "$tmp" || ! mv -f -- "$tmp" "$target"; then
    rm -f -- "$tmp"
    return 1
  fi
}

state_set_phase() {
  local phase="$1" tmp
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --arg phase "$phase" --arg now "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
    '.state=$phase | .timestamps.last_update=$now' "$STATE_FILE" >"$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    error "无法原子更新事务状态为 ${phase}；原状态文件保持不变。"
    return 1
  fi
  state_file_is_valid || { error "事务状态 ${phase} 写入后校验失败。"; return 1; }
}

state_managed_hash() {
  local path="$1"
  jq -er --arg path "$path" '.managed_files[] | select(.path == $path) | .sha256' "$STATE_FILE" 2>/dev/null || true
}

is_marker_managed_file() {
  local path="$1"
  [ -f "$path" ] && [ ! -L "$path" ] && [ "$(stat -c '%u' "$path")" = '0' ] && grep -Fq "$MANAGED_MARKER" "$path"
}

assert_owned_file() {
  local path="$1" expected actual phase=''
  is_marker_managed_file "$path" || die "$EXIT_CONFLICT" "拒绝操作非本项目文件：${path}"
  expected="$(state_managed_hash "$path")"
  if [ -z "$expected" ]; then
    phase="$(state_get '.state' 2>/dev/null || true)"
    case "$phase" in
      PREPARED | DEGRADED | ROLLBACK_PENDING) return 0 ;;
      *) die "$EXIT_CONFLICT" "状态中没有文件所有权记录：${path}" ;;
    esac
  fi
  actual="$(sha256sum "$path" | awk '{print $1}')"
  [ "$actual" = "$expected" ] || die "$EXIT_CONFLICT" "管理文件已被外部修改：${path}"
}

check_managed_paths() {
  local path
  if state_exists; then
    validate_state_file
    for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
      if [ -e "$path" ] || [ -L "$path" ]; then
        assert_owned_file "$path"
      fi
    done
  else
    if [ -e "$STATE_DIR" ] || [ -L "$STATE_DIR" ]; then
      die "$EXIT_CONFLICT" "状态目录存在但没有有效状态：${STATE_DIR}"
    fi
    for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
      if [ -e "$path" ] || [ -L "$path" ]; then
        die "$EXIT_CONFLICT" "目标路径已存在且不属于本项目：${path}"
      fi
    done
  fi
  if { [ -e "$SWAP_FILE" ] || [ -L "$SWAP_FILE" ]; } && ! state_exists; then
    die "$EXIT_CONFLICT" "${SWAP_FILE} 已存在；脚本不会接管或覆盖。"
  fi
}

check_preflight_state() {
  state_exists || return 0
  local phase
  phase="$(state_get '.state')"
  if [ "$UPDATE_PREFLIGHT" = '1' ]; then
    case "$phase" in
      VERIFIED | APPLIED)
        info "检测到现有管理状态 ${phase}；进入只读 update-preflight，不执行任何系统写入。"
        return 0
        ;;
      *)
        die "$EXIT_CONFLICT" "update-preflight 只接受 VERIFIED/APPLIED；当前状态 ${phase} 必须先按现有版本处理。"
        ;;
    esac
  fi
  case "$phase" in
    VERIFIED | APPLIED)
      die "$EXIT_CONFLICT" "检测到现有管理状态 ${phase}；已安装配置请执行 verify。仅变更服务商端口带宽时请使用 reconfigure；其他参数仍需用 PURGE_CREATED_SWAP=1 执行 rollback，重启后再用新参数执行 preflight/apply。"
      ;;
    SWAP_RETAINED)
      die "$EXIT_CONFLICT" '检测到 SWAP_RETAINED；重新应用前请用 PURGE_CREATED_SWAP=1 执行 rollback。'
      ;;
    RECONFIGURING)
      die "$EXIT_CONFLICT" '检测到未完成的带宽重配置事务；请先执行 recover，不要直接 apply。'
      ;;
    DEGRADED)
      if jq -e '.reconfigure | type == "object"' "$STATE_FILE" >/dev/null 2>&1; then
        die "$EXIT_CONFLICT" '检测到带宽重配置恢复失败后的 DEGRADED 状态；请先执行 recover，不要直接 apply。'
      fi
      die "$EXIT_CONFLICT" '检测到 DEGRADED；请先按现有版本执行 rollback，不要直接 apply。'
      ;;
    *)
      die "$EXIT_CONFLICT" "检测到未完成的事务状态 ${phase}；请先执行 rollback，不要直接 apply。"
      ;;
  esac
}

ubuntu2404_qdisc_baseline_is_valid() {
  local file="$1" logical=/etc/sysctl.d/10-bufferbloat.conf owner records expected actual LC_ALL=C
  [ "$file" = "${SYSCTL_SCAN_ROOT}/sysctl.d/10-bufferbloat.conf" ] || return 1
  [ "$SYSCTL_FILE" = "${SYSCTL_SCAN_ROOT}/sysctl.d/90-proxy-vps.conf" ] || return 1
  [[ "${file##*/}" < "${SYSCTL_FILE##*/}" ]] || return 1
  [ -f "$file" ] && [ ! -L "$file" ] && [ "$(stat -c '%u:%h' "$file" 2>/dev/null)" = 0:1 ] || return 1
  owner="$(dpkg-query -S "$logical" 2>/dev/null)" || return 1
  [ "$owner" = "procps: $logical" ] || return 1
  records="$(dpkg-query -W -f='${Conffiles}\n' procps 2>/dev/null)" || return 1
  expected="$(awk -v path="$logical" '
    $1==path {count++; if(NF!=2 || length($2)!=32 || $2 !~ /^[0-9a-f]+$/) bad=1; hash=$2}
    END {if(count!=1 || bad) exit 1; print hash}
  ' <<<"$records")" || return 1
  actual="$(md5sum -- "$file")" || return 1
  [ "${actual%% *}" = "$expected" ] || return 1
  # report 已要求该键只有一条相关赋值；其他受管键继续按通常规则逐一拒绝。
  grep -Eq '^[[:space:]]*-net\.core\.default_qdisc[[:space:]]*=[[:space:]]*fq_codel[[:space:]]*$' "$file"
}

# 预检冲突和回滚归属共用同一识别口径：忽略失败前缀 '-'、接受斜杠路径写法和 glob 声明。
sysctl_declaration_count() {
  local key="$1" file="$2" declaration token normalized count=0
  while IFS= read -r declaration || [ -n "$declaration" ]; do
    [[ "$declaration" = *'='* ]] || continue
    token="${declaration%%=*}"
    token="${token#"${token%%[![:space:]]*}"}"
    token="${token%%[[:space:]]*}"
    case "$token" in '' | \#* | \;*) continue ;; esac
    normalized="${token#-}"
    while [[ "$normalized" = /* ]]; do normalized="${normalized#/}"; done
    normalized="${normalized//\//.}"
    while [[ "$normalized" = *..* ]]; do normalized="${normalized//../.}"; done
    # RHS 保持 glob 模式，识别会命中受管键的括号、星号和问号声明。
    # shellcheck disable=SC2053
    if [[ "$key" = $normalized ]]; then count=$((count + 1)); fi
  done <"$file"
  printf '%s\n' "$count"
}

report_sysctl_conflicts() {
  local key file found=0 escaped canonical managed_canonical provider_file expected count
  local -a files=()
  declare -A seen=()

  PROVIDER_SYSCTL_TRANSFER_REQUIRED=0
  provider_file="${SYSCTL_SCAN_ROOT}/sysctl.conf"

  shopt -s nullglob
  files=("${SYSCTL_SCAN_ROOT}/sysctl.conf" "${SYSCTL_SCAN_ROOT}/sysctl.d/"*.conf)
  shopt -u nullglob

  managed_canonical="$(readlink -f "$SYSCTL_FILE" 2>/dev/null || printf '%s' "$SYSCTL_FILE")"
  for file in "${files[@]}"; do
    [ -f "$file" ] || continue
    canonical="$(readlink -f "$file" 2>/dev/null || printf '%s' "$file")"
    [ "$file" = "$SYSCTL_FILE" ] && continue
    [ "$canonical" = "$managed_canonical" ] && continue
    [ -z "${seen[$canonical]:-}" ] || continue
    seen["$canonical"]=1
    for key in "${PROFILE_SYSCTL_KEYS[@]}"; do
      escaped="${key//./\\.}"
      count="$(sysctl_declaration_count "$key" "$file")"
      if [ "$count" -gt 0 ]; then
        if [ "${TARGET_OS_ID:-}:${TARGET_OS_VERSION:-}" = ubuntu:24.04 ] &&
          [ "$key" = net.core.default_qdisc ] && [ "$count" -eq 1 ] &&
          ubuntu2404_qdisc_baseline_is_valid "$file"; then
          # 豁免只属于这个加载名；其后加载别名仍须作为竞争定义检查。
          seen["$canonical"]=''
          continue
        fi
        expected=''
        case "$key" in
          net.core.default_qdisc) expected='fq' ;;
          net.ipv4.tcp_congestion_control) expected='bbr' ;;
        esac
        if [ "$file" = "$provider_file" ] && [ -n "$expected" ] && [ "$count" -eq 1 ] &&
          [ ! -L "$file" ] && [ "$(stat -c '%u' "$file" 2>/dev/null || true)" = '0' ] &&
          grep -Eq "^[[:space:]]*${escaped}[[:space:]]*=[[:space:]]*${expected}[[:space:]]*$" "$file"; then
          PROVIDER_SYSCTL_TRANSFER_REQUIRED=1
          warn "检测到可迁移的厂商 sysctl 基线：${key} = ${expected}（${file}）。"
        else
          error "sysctl 冲突：${key} 已在 ${file} 中定义；仅 /etc/sysctl.conf 中唯一且值严格为 fq/bbr 的厂商基线可由 apply 事务化迁移。"
          found=1
        fi
      fi
    done
  done
  if [ "$found" -eq 0 ] && [ "$PROVIDER_SYSCTL_TRANSFER_REQUIRED" -eq 1 ]; then
    warn "preflight 保持只读；apply 将完整备份 ${provider_file}，再把上述配置归属迁移到 ${SYSCTL_FILE}。"
  fi
  [ "$found" -eq 0 ]
}

scan_sysctl_conflicts() {
  if ! report_sysctl_conflicts; then
    if [ "${TARGET_OS_ID:-}:${TARGET_OS_VERSION:-}" = debian:13 ] && [ ! -e "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ]; then
      warn '首次安装可用 dvt preflight --takeover-sysctl /etc/sysctl.d/文件.conf 只读评估单文件有限接管；评估通过仍须确认准确计划，不会自动修改。'
    fi
    die "$EXIT_CONFLICT" '存在不能安全自动迁移的重复 sysctl 定义；请人工确认其归属和目标值。'
  fi
}

default_route_ifaces() {
  {
    ip -o -4 route show default 2>/dev/null || true
    ip -o -6 route show default 2>/dev/null || true
  } | awk '{for(i=1;i<=NF;i++) if($i=="dev" && (i+1)<=NF) print $(i+1)}' | awk 'NF && !seen[$0]++'
}

policy_rule_state() {
  local family="$1" rules
  if ! rules="$(ip "-${family}" rule show 2>/dev/null)"; then
    printf '%s\n' unavailable
    return 0
  fi
  if awk '
    {
      line=$0
      sub(/^[[:space:]]+/, "", line)
      sub(/[[:space:]]+$/, "", line)
      if (line ~ /^0:[[:space:]]+from all lookup (local|255)([[:space:]]+proto kernel)?$/) next
      if (line ~ /^32766:[[:space:]]+from all lookup (main|254)([[:space:]]+proto kernel)?$/) next
      if (line ~ /^32767:[[:space:]]+from all lookup (default|253)([[:space:]]+proto kernel)?$/) next
      if (line != "") custom=1
    }
    END {exit custom ? 0 : 1}
  ' <<<"$rules"; then
    printf '%s\n' true
  else
    printf '%s\n' false
  fi
}

detect_policy_routing() {
  POLICY_ROUTING_IPV4_STATE="$(policy_rule_state 4)"
  POLICY_ROUTING_IPV6_STATE="$(policy_rule_state 6)"
}

show_policy_routing_evidence() {
  printf '[policy-routing-ipv4-rules]\n'
  ip -4 rule show 2>/dev/null || printf '%s\n' 'unavailable'
  printf '[policy-routing-ipv6-rules]\n'
  ip -6 rule show 2>/dev/null || printf '%s\n' 'unavailable'
  if [ "$POLICY_ROUTING_IPV4_STATE" = true ]; then
    printf '[policy-routing-ipv4-routes-all]\n'
    ip -4 route show table all 2>/dev/null || printf '%s\n' 'unavailable'
  fi
  if [ "$POLICY_ROUTING_IPV6_STATE" = true ]; then
    printf '[policy-routing-ipv6-routes-all]\n'
    ip -6 route show table all 2>/dev/null || printf '%s\n' 'unavailable'
  fi
  printf '[policy-routing-summary] custom_ipv4=%s custom_ipv6=%s interface_discovery=conventional-default-routes-only\n' \
    "$POLICY_ROUTING_IPV4_STATE" "$POLICY_ROUTING_IPV6_STATE"
  if [ "$POLICY_ROUTING_IPV4_STATE" = true ] || [ "$POLICY_ROUTING_IPV6_STATE" = true ]; then
    warn '检测到自定义策略路由规则；本项目只按常规默认路由发现网卡，当前证据不证明该拓扑可安全 apply。'
  elif [ "$POLICY_ROUTING_IPV4_STATE" = unavailable ] || [ "$POLICY_ROUTING_IPV6_STATE" = unavailable ]; then
    warn '至少一个地址族的策略路由规则不可读；不能确认是否只有内核默认规则。'
  fi
  return 0
}

kernel_feature_available() {
  local module="$1" config_key="$2"
  [ -d "/sys/module/${module}" ] || modinfo "$module" >/dev/null 2>&1 ||
    grep -Eq "^${config_key}=[ym]$" "/boot/config-$(uname -r)" 2>/dev/null
}

check_bbr_fq_capability() {
  local available current_qdisc
  available="$(sysctl -n net.ipv4.tcp_available_congestion_control 2>/dev/null || true)"
  if [[ " $available " != *' bbr '* ]] && ! kernel_feature_available tcp_bbr CONFIG_TCP_CONG_BBR; then
    die "$EXIT_UNSUPPORTED" '当前内核没有暴露或提供 tcp_bbr。'
  fi
  current_qdisc="$(sysctl -n net.core.default_qdisc 2>/dev/null || true)"
  if [ "$current_qdisc" != 'fq' ] && ! kernel_feature_available sch_fq CONFIG_NET_SCH_FQ; then
    die "$EXIT_UNSUPPORTED" '当前内核没有暴露或提供 sch_fq。'
  fi
}

qdisc_snapshot_for_iface() {
  local iface="$1"
  tc -j qdisc show dev "$iface" | jq --arg iface "$iface" '{interface:$iface,qdiscs:.}'
}

mq_root_handle_from_snapshot() {
  local snapshot="$1"
  jq -er '
    def qdiscs: if type == "array" then . else .qdiscs end;
    [qdiscs[] | select(.root == true and .kind == "mq")] as $roots |
    if ($roots | length) == 1 then ($roots[0].handle // "")
    else error("expected exactly one mq root") end
  ' <<<"$snapshot"
}

mq_root_major_from_snapshot() {
  local snapshot="$1" handle major
  handle="$(mq_root_handle_from_snapshot "$snapshot")" || return 1
  case "$handle" in
    '' | '0:') printf '0\n' ;;
    *:)
      major="${handle%:}"
      [[ "$major" =~ ^[0-9A-Fa-f]+$ ]] || return 1
      printf '%s\n' "${major,,}"
      ;;
    *) return 1 ;;
  esac
}

mq_parent_minor() {
  local root_major="$1" parent="$2" minor
  if [ "$root_major" = '0' ]; then
    if [[ "$parent" =~ ^:([0-9A-Fa-f]+)$ ]] || [[ "$parent" =~ ^0:([0-9A-Fa-f]+)$ ]]; then
      minor="${BASH_REMATCH[1]}"
    else
      return 1
    fi
  elif [[ "$parent" =~ ^${root_major}:([0-9A-Fa-f]+)$ ]]; then
    minor="${BASH_REMATCH[1]}"
  else
    return 1
  fi
  printf '%s\n' "${minor,,}"
}

mq_leaf_rows_from_snapshot() {
  local snapshot="$1" root_major="$2" kind parent minor
  while IFS=$'\t' read -r kind parent; do
    kind="${kind%$'\r'}"
    parent="${parent%$'\r'}"
    [ -n "$kind" ] && [ -n "$parent" ] || continue
    if minor="$(mq_parent_minor "$root_major" "$parent")"; then
      printf '%s\t%s\t%s\n' "$minor" "$kind" "$parent"
    fi
  done < <(jq -r '
    def qdiscs: if type == "array" then . else .qdiscs end;
    qdiscs[] | select(has("parent")) | [(.kind // ""), (.parent // "")] | @tsv
  ' <<<"$snapshot")
}

mq_leaf_minors_from_rows() {
  jq -Rsc '[splits("\n") | select(length > 0) | split("\t")[0]] | sort' <<<"$1"
}

mq_leaf_rows_are_supported() {
  local rows="$1"
  [ -n "$rows" ] || return 1
  awk -F '\t' '
    NF >= 3 {
      count++
      if (seen[$1]++) duplicate=1
      if ($2 != "fq" && $2 != "fq_codel") unsupported=1
    }
    END {exit !(count > 0 && !duplicate && !unsupported)}
  ' <<<"$rows"
}

mq_select_free_major_from_snapshot() {
  local snapshot="$1" candidate
  for candidate in 1 2 3 4 5 6 7 8 d18 d19 d1a d1b; do
    if ! jq -e --arg handle "${candidate}:" '
      def qdiscs: if type == "array" then . else .qdiscs end;
      any(qdiscs[]; (.handle // "") == $handle)
    ' <<<"$snapshot" >/dev/null; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

ensure_addressable_mq_root() {
  local iface="$1" expected_minors="$2" snapshot root_major selected rows current_minors
  snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
  root_major="$(mq_root_major_from_snapshot "$snapshot")" || return 1
  if [ "$root_major" != '0' ]; then
    printf '%s\n' "$root_major"
    return 0
  fi
  selected="$(mq_select_free_major_from_snapshot "$snapshot")" || {
    error "${iface}: 无法为 mq 选择无冲突的非零 root handle。"
    return 1
  }
  # 内核自建 mq 0: 的 :N parent 可显示但不可可靠寻址；重建 root 会重建叶子，
  # 所以调用方必须先限定可无损处理的拓扑，并在下方重新读取和核对队列集合。
  if ! tc qdisc replace dev "$iface" root handle "${selected}:" mq; then
    error "${iface}: 无法把内核自建 mq 0: 转换为可寻址的 mq ${selected}:。"
    return 1
  fi
  snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
  root_major="$(mq_root_major_from_snapshot "$snapshot")" || return 1
  [ "$root_major" = "$selected" ] || {
    error "${iface}: mq root handle 规范化后不是预期的 ${selected}:。"
    return 1
  }
  rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
  mq_leaf_rows_are_supported "$rows" || {
    error "${iface}: mq root handle 规范化后叶子缺失、重复或类型不受支持。"
    return 1
  }
  current_minors="$(mq_leaf_minors_from_rows "$rows")"
  [ "$current_minors" = "$expected_minors" ] || {
    error "${iface}: mq root handle 规范化改变了发送队列 minor 集合。"
    return 1
  }
  printf '%s\n' "$root_major"
}

is_conventional_pfifo_fast_snapshot() {
  jq -e '
    (.qdiscs | length) == 1 and
    (.qdiscs[0].root == true) and
    (.qdiscs[0].kind == "pfifo_fast") and
    ((.qdiscs[0].options // {}) |
      ((keys - ["bands", "multiqueue", "priomap"]) | length) == 0 and
      ((.bands // 3) == 3) and
      ((.multiqueue // false) == false) and
      ((has("priomap") | not) or
       .priomap == [1,2,2,2,1,2,0,0,1,1,1,1,1,1,1,1]))
  ' <<<"$1" >/dev/null 2>&1
}

validate_qdisc_topology() {
  local iface snapshot root_kind root_major rows unsupported leaf_count unknown_options
  local fq_count fq_codel_count parent options
  mapfile -t IFACES < <(default_route_ifaces)
  [ "${#IFACES[@]}" -gt 0 ] || die "$EXIT_UNSUPPORTED" '没有发现常规 IPv4 或 IPv6 默认路由网卡。'

  for iface in "${IFACES[@]}"; do
    snapshot="$(qdisc_snapshot_for_iface "$iface")" || die "$EXIT_UNSUPPORTED" "无法读取 ${iface} 的 qdisc。"
    root_kind="$(jq -r '.qdiscs[] | select(.root == true) | .kind' <<<"$snapshot" | head -n1)"
    case "$root_kind" in
      fq) info "${iface}: 根 qdisc 已是 fq。" ;;
      fq_codel)
        unknown_options="$(jq -r '[.qdiscs[] | select(.root == true and .kind == "fq_codel") | .options // {} | keys[] | select(. != "limit" and . != "flows" and . != "quantum" and . != "target" and . != "interval" and . != "memory_limit" and . != "ecn" and . != "ce_threshold" and . != "drop_batch")] | unique | join(",")' <<<"$snapshot")"
        [ -z "$unknown_options" ] || die "$EXIT_UNSUPPORTED" "${iface}: fq_codel 含有无法可靠恢复的选项：${unknown_options}"
        info "${iface}: 支持从根 fq_codel 切换到 fq。"
        ;;
      pfifo_fast)
        is_conventional_pfifo_fast_snapshot "$snapshot" ||
          die "$EXIT_UNSUPPORTED" "${iface}: pfifo_fast 不是可无损恢复的常规默认拓扑。"
        info "${iface}: 支持从常规根 pfifo_fast 切换到 fq，并在 rollback 时恢复。"
        ;;
      noqueue) warn "${iface}: 根 qdisc 为 noqueue，将跳过即时替换。" ;;
      mq)
        root_major="$(mq_root_major_from_snapshot "$snapshot")" ||
          die "$EXIT_UNSUPPORTED" "${iface}: mq root handle 无法解析。"
        rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
        mq_leaf_rows_are_supported "$rows" ||
          die "$EXIT_UNSUPPORTED" "${iface}: mq 叶子缺失、重复、父句柄不匹配或类型不受支持。"
        leaf_count="$(awk -F '\t' 'NF >= 3 {count++} END {print count+0}' <<<"$rows")"
        [ "$leaf_count" -gt 0 ] || die "$EXIT_UNSUPPORTED" "${iface}: mq 没有可识别的叶子 qdisc。"
        unsupported="$(awk -F '\t' '$2 != "fq" && $2 != "fq_codel" {print $2}' <<<"$rows" | sort -u)"
        [ -z "$unsupported" ] || die "$EXIT_UNSUPPORTED" "${iface}: mq 包含不支持的叶子 qdisc：${unsupported}"
        fq_count="$(awk -F '\t' '$2 == "fq" {count++} END {print count+0}' <<<"$rows")"
        fq_codel_count="$(awk -F '\t' '$2 == "fq_codel" {count++} END {print count+0}' <<<"$rows")"
        if [ "$root_major" = '0' ] && [ "$fq_count" -gt 0 ] && [ "$fq_codel_count" -gt 0 ]; then
          die "$EXIT_UNSUPPORTED" "${iface}: mq 0: 混合 fq/fq_codel；规范化 root 会重建叶子，无法证明既有 fq 参数可无损保留。"
        fi
        unknown_options=''
        while IFS=$'\t' read -r _ kind parent; do
          [ "$kind" = 'fq_codel' ] || continue
          options="$(jq -r --arg parent "$parent" '
            [.qdiscs[] | select(.parent == $parent and .kind == "fq_codel") |
             (.options // {}) | keys[] |
             select(. != "limit" and . != "flows" and . != "quantum" and
                    . != "target" and . != "interval" and . != "memory_limit" and
                    . != "ecn" and . != "ce_threshold" and . != "drop_batch")] |
            unique | join(",")
          ' <<<"$snapshot")"
          [ -z "$options" ] || unknown_options="${unknown_options}${unknown_options:+,}${options}"
        done <<<"$rows"
        [ -z "$unknown_options" ] || die "$EXIT_UNSUPPORTED" "${iface}: mq 叶子含有无法可靠恢复的选项：${unknown_options}"
        if [ "$root_major" = '0' ] && [ "$fq_codel_count" -gt 0 ]; then
          mq_select_free_major_from_snapshot "$snapshot" >/dev/null ||
            die "$EXIT_UNSUPPORTED" "${iface}: mq 0: 没有可用的非零 root handle。"
          info "${iface}: apply 将先把 mq 0: 规范化为可寻址的非零 handle，再应用 fq 叶子。"
        else
          info "${iface}: 将保留 mq 根，仅对需要的叶子应用 fq。"
        fi
        ;;
      '') die "$EXIT_UNSUPPORTED" "${iface}: 无法识别根 qdisc。" ;;
      *) die "$EXIT_UNSUPPORTED" "${iface}: 不支持自动修改复杂根 qdisc ${root_kind}。" ;;
    esac
  done
}

check_swap_preconditions() {
  local swaps
  [ "$ENABLE_SWAP" = '1' ] || return 0
  swaps="$(swapon --show=NAME --noheadings)" || die "$EXIT_UNSUPPORTED" '无法查询活动 swap；不能把查询失败当作没有 swap。'
  if grep '[^[:space:]]' <<<"$swaps" >/dev/null; then
    info '系统已有活动 swap，不会创建新的 swap。'
    return 0
  fi

  ROOT_FS_TYPE="$(findmnt -n -o FSTYPE / 2>/dev/null || true)"
  [ -n "$ROOT_FS_TYPE" ] || ROOT_FS_TYPE='unknown'
  case "$ROOT_FS_TYPE" in
    ext2 | ext3 | ext4 | xfs)
      info "根文件系统为 ${ROOT_FS_TYPE}，允许创建普通 swap 文件。"
      ;;
    btrfs | zfs | overlay | overlayfs | nfs | nfs4 | fuse | fuse.*)
      SWAP_CREATE_ALLOWED='0'
      SWAP_SKIP_REASON="根文件系统 ${ROOT_FS_TYPE} 需要专用或不适合通用 swap-file 流程"
      warn "${SWAP_SKIP_REASON}；将跳过自动创建 swap。"
      return 0
      ;;
    *)
      SWAP_CREATE_ALLOWED='0'
      SWAP_SKIP_REASON="根文件系统 ${ROOT_FS_TYPE} 未经本项目验证"
      warn "${SWAP_SKIP_REASON}；将跳过自动创建 swap。"
      return 0
      ;;
  esac

  [ ! -e "$SWAP_FILE" ] || state_exists || die "$EXIT_CONFLICT" "${SWAP_FILE} 已存在且所有权未知。"
  local available_kib required_kib
  available_kib="$(df -Pk / | awk 'NR==2 {print $4}')"
  required_kib=$(((SWAP_MB + SWAP_CREATE_RESERVE_MIB) * 1024))
  [ "$available_kib" -ge "$required_kib" ] ||
    die "$EXIT_UNSUPPORTED" "剩余空间不足以创建 ${SWAP_MB} MiB swap 并保留 ${SWAP_CREATE_RESERVE_MIB} MiB。"
}

show_environment() {
  local mem cpus
  cpus="$(nproc 2>/dev/null || printf '?')"
  mem="$(memory_mib)"
  info "脚本版本：${SCRIPT_VERSION}"
  info "配置档位：${PROFILE_ID} (${PROFILE_LABEL})"
  info "系统：${PRETTY_NAME:-unknown}"
  info "内核：$(uname -r)"
  info "CPU：${cpus} vCPU"
  info "内存：${mem} MiB"
  info "端口上限：${PORT_SPEED_MBPS} Mbps；目标 RTT：${BUFFER_TARGET_RTT_MS} ms"
  info "理论 BDP：${BUFFER_BDP_BYTES} 字节；${BUFFER_TARGET_NUMERATOR}/${BUFFER_TARGET_DENOMINATOR}×BDP 目标：${BUFFER_TARGET_BYTES} 字节"
  info "BUF_MAX：${BUF_MAX} 字节 (${BUF_MAX_MODE})"
  info "所选缓冲上限的理论线路覆盖：${BUFFER_COVERAGE_MS} ms"
  info "默认路由网卡：$(default_route_ifaces | paste -sd, -)"
  if command -v ufw >/dev/null 2>&1; then
    ufw status 2>/dev/null | sed 's/^/[ufw] /' || true
  else
    warn '未安装 ufw；调优脚本不会自动安装或配置防火墙。'
  fi
}

run_preflight() {
  local context="${1:-standalone}"
  ensure_required_tools
  check_supported_os
  validate_inputs
  check_resource_profile
  check_managed_paths
  [ "$context" = 'apply' ] || check_preflight_state
  if [ -n "${DVT_SYSCTL_TAKEOVER_PATH:-}" ] && ! state_exists; then
    external_sysctl_plan
  elif external_sysctl_active; then
    external_sysctl_python verify "$STATE_FILE" || die "$EXIT_CONFLICT" '接管状态核验失败；请先完成 rollback。'
    if [ "$context" = 'apply' ]; then
      external_sysctl_python repeat "$STATE_FILE" "$(external_sysctl_context)" ||
        die "$EXIT_CONFLICT" '重复 apply 的完整意图与首次确认不匹配；本次未写入，请使用 verify 或明确的 reconfigure。'
    fi
    if [ -n "${DVT_SYSCTL_TAKEOVER_PATH:-}" ]; then
      [ "$DVT_SYSCTL_TAKEOVER_PATH" = "$(state_get '.external_sysctl_takeover.source_path')" ] &&
        [ "$DVT_SYSCTL_TAKEOVER_ACCEPT" = "$(state_get '.external_sysctl_takeover.plan_sha256')" ] ||
        die "$EXIT_CONFLICT" '重复 apply 的接管参数不匹配。'
    fi
  else
    [ -z "${DVT_SYSCTL_TAKEOVER_PATH:-}" ] || die "$EXIT_CONFLICT" '不能向既有状态追加接管。'
    scan_sysctl_conflicts
  fi
  check_bbr_fq_capability
  validate_qdisc_topology
  check_swap_preconditions
  show_environment
  if [ -n "${EXTERNAL_SYSCTL_PLAN:-}" ]; then
    external_sysctl_show_plan
    info 'PASS_WITH_EXTERNAL_SYSCTL_TAKEOVER_CONFIRMATION_REQUIRED'
  elif [ "$PROVIDER_SYSCTL_TRANSFER_REQUIRED" -eq 1 ]; then
    info "预检通过（PASS_WITH_PROVIDER_SYSCTL_TRANSFER）；apply 将在事务保护下迁移厂商 sysctl 配置归属；警告数：${WARNINGS}。"
  else
    info "预检通过；警告数：${WARNINGS}。"
  fi
}

write_qdisc_snapshot() {
  local snapshot_iface tmp interfaces
  [ "${#IFACES[@]}" -gt 0 ] || return 1
  interfaces="$(printf '%s\n' "${IFACES[@]}" | jq -Rsc 'split("\n")[:-1]')" || return 1
  tmp="$(mktemp)" || return 1
  if ! {
    for snapshot_iface in "${IFACES[@]}"; do
      qdisc_snapshot_for_iface "$snapshot_iface" || return 1
    done | jq -s . >"$tmp"
  } || [ ! -s "$tmp" ] ||
    ! jq -e --argjson interfaces "$interfaces" 'type == "array" and
      ($interfaces | length) == ($interfaces | unique | length) and
      (map(.interface) | sort) == ($interfaces | sort) and all(.[];
      (.interface | type == "string") and (.interface | length > 0) and
      (.qdiscs | type == "array") and (.qdiscs | length > 0) and
      ([.qdiscs[] | select(.root == true)] | length == 1))' "$tmp" >/dev/null ||
    ! install -o root -g root -m 0600 "$tmp" "$QDISC_STATE_FILE"; then
    rm -f -- "$tmp"
    return 1
  fi
  rm -f -- "$tmp"
}

original_sysctls_json() {
  local key value
  for key in "${PROFILE_SYSCTL_KEYS[@]}"; do
    value="$(sysctl -n "$key")" || return 1
    printf '%s\t%s\n' "$key" "$value"
  done | jq -Rn '[inputs | split("\t") | {(.[0]): (.[1:] | join("\t"))}] | add'
}

write_initial_state_files() {
  local final_state_dir="$1" final_qdisc_file="$2"
  local original qhash now tmp provider_file provider_backup provider_hash='' provider_uid=0 provider_gid=0 provider_mode='000'
  local provider_required=false provider_state='NOT_REQUIRED' provider_keys='[]'
  write_qdisc_snapshot || return 1
  if ! original="$(original_sysctls_json)"; then
    error '无法采集原始 sysctl 状态。'
    return 1
  fi
  qhash="$(sha256sum "$QDISC_STATE_FILE" | awk '{print $1}')"
  now="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  provider_file="${SYSCTL_SCAN_ROOT}/sysctl.conf"
  provider_backup="${final_state_dir}/provider-sysctl.conf.original"
  if [ "$PROVIDER_SYSCTL_TRANSFER_REQUIRED" -eq 1 ]; then
    [ -f "$provider_file" ] && [ ! -L "$provider_file" ] || return 1
    provider_hash="$(sha256sum "$provider_file" | awk '{print $1}')" || return 1
    provider_uid="$(stat -c '%u' "$provider_file")" || return 1
    provider_gid="$(stat -c '%g' "$provider_file")" || return 1
    provider_mode="$(stat -c '%a' "$provider_file")" || return 1
    provider_required=true
    provider_state='DETECTED'
    if grep -Eq '^[[:space:]]*net\.core\.default_qdisc[[:space:]]*=[[:space:]]*fq[[:space:]]*$' "$provider_file"; then
      provider_keys="$(jq -c '. + [{key:"net.core.default_qdisc",value:"fq"}]' <<<"$provider_keys")" || return 1
    fi
    if grep -Eq '^[[:space:]]*net\.ipv4\.tcp_congestion_control[[:space:]]*=[[:space:]]*bbr[[:space:]]*$' "$provider_file"; then
      provider_keys="$(jq -c '. + [{key:"net.ipv4.tcp_congestion_control",value:"bbr"}]' <<<"$provider_keys")" || return 1
    fi
    [ "$(jq 'length' <<<"$provider_keys")" -gt 0 ] || return 1
  fi
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq -n \
    --argjson schema "$STATE_SCHEMA_VERSION" --arg version "$SCRIPT_VERSION" \
    --arg profile "$PROFILE_ID" --arg profile_label "$PROFILE_LABEL" \
    --arg debian "$TARGET_DEBIAN_VERSION" --arg arch "$(uname -m)" \
    --arg os_id "$TARGET_OS_ID" --arg os_version "$TARGET_OS_VERSION" \
    --arg kernel "$(uname -r)" --argjson mem "$(memory_mib)" \
    --argjson port "$PORT_SPEED_MBPS" --argjson rtt "$BUFFER_TARGET_RTT_MS" \
    --argjson buf "$BUF_MAX" --arg mode "$BUF_MAX_MODE" \
    --argjson target_numerator "$BUFFER_TARGET_NUMERATOR" \
    --argjson target_denominator "$BUFFER_TARGET_DENOMINATOR" \
    --arg qfile "$final_qdisc_file" --arg qhash "$qhash" --arg now "$now" \
    --argjson original "$original" --argjson provider_required "$provider_required" \
    --arg provider_file "$provider_file" --arg provider_backup "$provider_backup" \
    --arg provider_hash "$provider_hash" --argjson provider_uid "$provider_uid" \
    --argjson provider_gid "$provider_gid" --arg provider_mode "$provider_mode" \
    --arg provider_state "$provider_state" --argjson provider_keys "$provider_keys" \
    '{schema_version:$schema,script_version:$version,state:"PREPARED",
      profile:{id:$profile,label:$profile_label,os_id:$os_id,os_version:$os_version,debian_version:(if $os_id=="debian" then $debian else null end),architecture:$arch,kernel_release:$kernel,memory_mib:$mem},
       network:{port_speed_mbps:$port,target_rtt_ms:$rtt,buffer_target_numerator:$target_numerator,buffer_target_denominator:$target_denominator,buffer_max_bytes:$buf,buffer_mode:$mode},
       original_sysctls:$original,qdisc:{file:$qfile,sha256:$qhash},
       swap:{created_by_script:false,path:"/swapfile-proxy",size_mib:0,device:0,inode:0,active:false,fstab_entry_created:false},
       provider_sysctl_transfer:{required:$provider_required,source_path:$provider_file,backup_path:$provider_backup,
         original_sha256:(if $provider_required then $provider_hash else null end),backup_sha256:null,transferred_sha256:null,
          original_uid:(if $provider_required then $provider_uid else null end),
          original_gid:(if $provider_required then $provider_gid else null end),
          original_mode:(if $provider_required then $provider_mode else null end),
          keys:$provider_keys,state:$provider_state},
       external_sysctl_takeover:null,
       managed_files:[],timestamps:{prepared:$now,last_update:$now}}' >"$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    error '无法创建有效的初始事务状态；未提交空状态文件。'
    return 1
  fi
  if [ -n "${EXTERNAL_SYSCTL_PLAN:-}" ]; then
    external_sysctl_python prepare "$STATE_FILE" "$EXTERNAL_SYSCTL_PLAN" "$final_state_dir" || return 1
  fi
  # 构造发生在暂存目录，持久引用和验证合同始终绑定最终目录。
  ( STATE_DIR="$final_state_dir" state_file_is_valid ) || {
    error '初始事务状态写入后校验失败。'; return 1; }
}

write_initial_state() {
  local staging_dir final_state_dir="$STATE_DIR" final_qdisc_file="$QDISC_STATE_FILE"
  [ ! -e "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] || return 1
  staging_dir="$(mktemp -d "${STATE_DIR}.init.XXXXXX")" || return 1
  INITIAL_STATE_STAGING_DIR="$staging_dir"
  # 同一文件系统完成所有只读采集和状态校验后再发布目录；强杀留下的
  # staging 保留作证据，不占用最终路径，也不据此删除其他未知目录。
  if ! (
    STATE_DIR="$staging_dir" \
    STATE_FILE="${staging_dir}/state.json" \
    QDISC_STATE_FILE="${staging_dir}/qdisc-original.json" \
    write_initial_state_files "$final_state_dir" "$final_qdisc_file"
  ); then
    rm -f -- "${staging_dir}/qdisc-original.json" "${staging_dir}/state.json" "${staging_dir}/state.json.tmp."*
    if rmdir -- "$staging_dir"; then
      INITIAL_STATE_STAGING_DIR=''
    else
      error "初始事务暂存材料已保留：${staging_dir}"
    fi
    return 1
  fi
  if [ -e "$STATE_DIR" ] || [ -L "$STATE_DIR" ] ||
    ! mv -nT -- "$staging_dir" "$STATE_DIR" || [ -e "$staging_dir" ]; then
    error "初始状态目录发布失败；暂存材料已保留：${staging_dir}；不覆盖已有目标。"
    return 1
  fi
  STATE_DIR_CREATED=1
  INITIAL_STATE_STAGING_DIR=''
  if [ -n "${EXTERNAL_SYSCTL_PLAN:-}" ]; then
    external_sysctl_python sync "$(dirname "$STATE_DIR")" || return 1
  fi
  state_file_is_valid || return 1
}

set_provider_sysctl_transfer_state() {
  local phase="$1" backup_hash="$2" transferred_hash="$3" tmp
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --arg phase "$phase" --arg backup_hash "$backup_hash" --arg transferred_hash "$transferred_hash" \
    --arg now "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" '
      .provider_sysctl_transfer.state=$phase |
      .provider_sysctl_transfer.backup_sha256=(if $backup_hash == "" then null else $backup_hash end) |
      .provider_sysctl_transfer.transferred_sha256=(if $transferred_hash == "" then null else $transferred_hash end) |
      .timestamps.last_update=$now
    ' "$STATE_FILE" >"$tmp" || ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    error "无法记录厂商 sysctl 归属迁移状态 ${phase}。"
    return 1
  fi
  state_file_is_valid || { error "厂商 sysctl 归属迁移状态 ${phase} 校验失败。"; return 1; }
}

transfer_provider_sysctl_ownership() {
  state_get '.provider_sysctl_transfer.required' | grep -qx true || return 0
  local source backup original_hash current_hash backup_hash transferred_hash uid gid mode tmp
  source="$(state_get '.provider_sysctl_transfer.source_path')"
  backup="$(state_get '.provider_sysctl_transfer.backup_path')"
  original_hash="$(state_get '.provider_sysctl_transfer.original_sha256')"
  uid="$(state_get '.provider_sysctl_transfer.original_uid')"
  gid="$(state_get '.provider_sysctl_transfer.original_gid')"
  mode="$(state_get '.provider_sysctl_transfer.original_mode')"

  [ -f "$source" ] && [ ! -L "$source" ] || { error "厂商 sysctl 文件类型已变化：${source}"; return 1; }
  current_hash="$(sha256sum "$source" | awk '{print $1}')" || return 1
  [ "$current_hash" = "$original_hash" ] || { error "${source} 在 preflight 后发生变化，拒绝迁移。"; return 1; }
  [ ! -e "$backup" ] && [ ! -L "$backup" ] || { error "厂商 sysctl 备份路径已存在：${backup}"; return 1; }
  install -o root -g root -m 0600 "$source" "$backup" || return 1
  backup_hash="$(sha256sum "$backup" | awk '{print $1}')" || return 1
  [ "$backup_hash" = "$original_hash" ] || { error '厂商 sysctl 备份哈希与原文件不一致。'; return 1; }

  tmp="$(mktemp "${source}.proxy-vps.tmp.XXXXXX")" || return 1
  if ! awk '
    /^[[:space:]]*net\.core\.default_qdisc[[:space:]]*=[[:space:]]*fq[[:space:]]*$/ {
      print "# proxy-vps-tuning: ownership transferred to /etc/sysctl.d/90-proxy-vps.conf"
      print "# original: " $0
      next
    }
    /^[[:space:]]*net\.ipv4\.tcp_congestion_control[[:space:]]*=[[:space:]]*bbr[[:space:]]*$/ {
      print "# proxy-vps-tuning: ownership transferred to /etc/sysctl.d/90-proxy-vps.conf"
      print "# original: " $0
      next
    }
    { print }
  ' "$source" >"$tmp" || ! chmod "$mode" "$tmp" || ! chown "${uid}:${gid}" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  transferred_hash="$(sha256sum "$tmp" | awk '{print $1}')" || { rm -f -- "$tmp"; return 1; }
  [ "$transferred_hash" != "$original_hash" ] || { rm -f -- "$tmp"; error '厂商 sysctl 迁移没有产生预期变更。'; return 1; }

  set_provider_sysctl_transfer_state 'PLANNED' "$backup_hash" "$transferred_hash" || { rm -f -- "$tmp"; return 1; }
  mv -f -- "$tmp" "$source" || { rm -f -- "$tmp"; return 1; }
  current_hash="$(sha256sum "$source" | awk '{print $1}')" || return 1
  [ "$current_hash" = "$transferred_hash" ] || { error '厂商 sysctl 迁移后哈希不匹配。'; return 1; }
  set_provider_sysctl_transfer_state 'TRANSFERRED' "$backup_hash" "$transferred_hash" || return 1
  info "已备份并迁移厂商 sysctl 配置归属：${source}；备份：${backup}。"
}

cleanup_uncommitted_state() {
  if [ -n "${INITIAL_STATE_STAGING_DIR:-}" ] &&
    { [ -e "$INITIAL_STATE_STAGING_DIR" ] || [ -L "$INITIAL_STATE_STAGING_DIR" ]; }; then
    return 1
  fi
  if [ "$STATE_DIR_CREATED" -ne 1 ]; then
    [ ! -e "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ]
    return
  fi
  [ ! -e "$STATE_FILE" ] && [ ! -L "$STATE_FILE" ] || return 1
  rm -f -- "$QDISC_STATE_FILE" "${STATE_FILE}.tmp."*
  rmdir -- "$STATE_DIR"
}

write_managed_file() {
  local path="$1" mode="$2" dir
  dir="$(dirname "$path")"
  mkdir -p "$dir" || return 1
  local tmp hash state_tmp phase
  tmp="$(mktemp "${path}.tmp.XXXXXX")"
  if ! cat >"$tmp" || ! chmod "$mode" "$tmp" || ! chown root:root "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  # 首次发布前登记预期内容，使发布后中断仍可按哈希确认所有权。
  # 重配置已有独立的前镜像与恢复事务，继续使用其原有提交顺序。
  phase="$(state_get '.state')" || { rm -f -- "$tmp"; return 1; }
  if [ "$phase" = 'APPLYING' ]; then
    hash="$(sha256sum "$tmp" | awk '{print $1}')" || { rm -f -- "$tmp"; return 1; }
    state_tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || { rm -f -- "$tmp"; return 1; }
    if ! jq --arg path "$path" --arg hash "$hash" \
      '.managed_files = ([.managed_files[] | select(.path != $path)] + [{path:$path,sha256:$hash}])' \
      "$STATE_FILE" >"$state_tmp" || ! atomic_json_commit "$STATE_FILE" "$state_tmp"; then
      rm -f -- "$tmp" "$state_tmp"
      return 1
    fi
  fi
  if external_sysctl_active && ! external_sysctl_python sync "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if ! mv -f -- "$tmp" "$path"; then
    rm -f -- "$tmp"
    return 1
  fi
  if external_sysctl_active; then external_sysctl_python sync "$path" "$dir" || return 1; fi
}

refresh_managed_files() {
  local path json='[]' hash tmp
  for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
    [ -f "$path" ] || continue
    hash="$(sha256sum "$path" | awk '{print $1}')"
    if ! json="$(jq -c --arg path "$path" --arg hash "$hash" '. + [{path:$path,sha256:$hash}]' <<<"$json")"; then
      error '无法构造 managed_files 状态。'
      return 1
    fi
  done
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --argjson files "$json" '.managed_files=$files' "$STATE_FILE" >"$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    error '无法原子更新 managed_files；原状态文件保持不变。'
    return 1
  fi
  state_file_is_valid || { error 'managed_files 更新后状态校验失败。'; return 1; }
}

render_sysctl_profile() {
  cat <<EOF_SYSCTL
${MANAGED_MARKER}
# ${PROFILE_LABEL}; provider cap ${PORT_SPEED_MBPS} Mbps; target RTT ${BUFFER_TARGET_RTT_MS} ms.
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = ${BUF_MAX}
net.core.wmem_max = ${BUF_MAX}
net.core.rmem_default = 262144
net.core.wmem_default = 262144
net.ipv4.tcp_rmem = 4096 131072 ${BUF_MAX}
net.ipv4.tcp_wmem = 4096 65536 ${BUF_MAX}
net.core.netdev_max_backlog = 4096
net.core.somaxconn = 4096
net.ipv4.tcp_max_syn_backlog = 4096
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_keepalive_time = 300
net.ipv4.tcp_keepalive_intvl = 30
net.ipv4.tcp_keepalive_probes = 5
vm.swappiness = 20
EOF_SYSCTL
}

write_sysctl_profile() {
  render_sysctl_profile | write_managed_file "$SYSCTL_FILE" 0644
}

write_journal_profile() {
  write_managed_file "$JOURNAL_FILE" 0644 <<EOF_JOURNAL || return 1
${MANAGED_MARKER}
[Journal]
SystemMaxUse=${JOURNAL_SYSTEM_MAX_USE}
SystemKeepFree=${JOURNAL_SYSTEM_KEEP_FREE}
RuntimeMaxUse=${JOURNAL_RUNTIME_MAX_USE}
EOF_JOURNAL
}

write_xui_dropin() {
  write_managed_file "$XUI_DROPIN" 0644 <<EOF_XUI || return 1
${MANAGED_MARKER}
[Service]
LimitNOFILE=${XUI_NOFILE_LIMIT}
EOF_XUI
}

write_fq_helper() {
  write_managed_file "$FQ_HELPER" 0755 <<'EOF_HELPER' || return 1
#!/usr/bin/env bash
# Managed by debian-vps-tuning; namespace=proxy-vps
set -Eeuo pipefail
PATH='/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin'
fq_error() { printf '[proxy-vps-fq] %s\n' "$*" >&2; }
qdisc_snapshot_for_iface() {
  local iface="$1"
  tc -j qdisc show dev "$iface" | jq --arg iface "$iface" '{interface:$iface,qdiscs:.}'
}
mq_root_handle_from_snapshot() {
  local snapshot="$1"
  jq -er '
    def qdiscs: if type == "array" then . else .qdiscs end;
    [qdiscs[] | select(.root == true and .kind == "mq")] as $roots |
    if ($roots | length) == 1 then ($roots[0].handle // "")
    else error("expected exactly one mq root") end
  ' <<<"$snapshot"
}
mq_root_major_from_snapshot() {
  local snapshot="$1" handle major
  handle="$(mq_root_handle_from_snapshot "$snapshot")" || return 1
  case "$handle" in
    '' | '0:') printf '0\n' ;;
    *:)
      major="${handle%:}"
      [[ "$major" =~ ^[0-9A-Fa-f]+$ ]] || return 1
      printf '%s\n' "${major,,}"
      ;;
    *) return 1 ;;
  esac
}
mq_parent_minor() {
  local root_major="$1" parent="$2" minor
  if [ "$root_major" = '0' ]; then
    if [[ "$parent" =~ ^:([0-9A-Fa-f]+)$ ]] || [[ "$parent" =~ ^0:([0-9A-Fa-f]+)$ ]]; then
      minor="${BASH_REMATCH[1]}"
    else
      return 1
    fi
  elif [[ "$parent" =~ ^${root_major}:([0-9A-Fa-f]+)$ ]]; then
    minor="${BASH_REMATCH[1]}"
  else
    return 1
  fi
  printf '%s\n' "${minor,,}"
}
mq_leaf_rows_from_snapshot() {
  local snapshot="$1" root_major="$2" kind parent minor
  while IFS=$'\t' read -r kind parent; do
    kind="${kind%$'\r'}"
    parent="${parent%$'\r'}"
    [ -n "$kind" ] && [ -n "$parent" ] || continue
    if minor="$(mq_parent_minor "$root_major" "$parent")"; then
      printf '%s\t%s\t%s\n' "$minor" "$kind" "$parent"
    fi
  done < <(jq -r '
    def qdiscs: if type == "array" then . else .qdiscs end;
    qdiscs[] | select(has("parent")) | [(.kind // ""), (.parent // "")] | @tsv
  ' <<<"$snapshot")
}
mq_leaf_minors_from_rows() {
  jq -Rsc '[splits("\n") | select(length > 0) | split("\t")[0]] | sort' <<<"$1"
}
mq_leaf_rows_are_supported() {
  local rows="$1"
  [ -n "$rows" ] || return 1
  awk -F '\t' '
    NF >= 3 {
      count++
      if (seen[$1]++) duplicate=1
      if ($2 != "fq" && $2 != "fq_codel") unsupported=1
    }
    END {exit !(count > 0 && !duplicate && !unsupported)}
  ' <<<"$rows"
}
mq_select_free_major_from_snapshot() {
  local snapshot="$1" candidate
  for candidate in 1 2 3 4 5 6 7 8 d18 d19 d1a d1b; do
    if ! jq -e --arg handle "${candidate}:" '
      def qdiscs: if type == "array" then . else .qdiscs end;
      any(qdiscs[]; (.handle // "") == $handle)
    ' <<<"$snapshot" >/dev/null; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}
ensure_addressable_mq_root() {
  local iface="$1" expected_minors="$2" snapshot root_major selected rows current_minors
  snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
  root_major="$(mq_root_major_from_snapshot "$snapshot")" || return 1
  if [ "$root_major" != '0' ]; then
    printf '%s\n' "$root_major"
    return 0
  fi
  selected="$(mq_select_free_major_from_snapshot "$snapshot")" || {
    fq_error "${iface}: cannot select a collision-free mq root handle"
    return 1
  }
  # Kernel-created mq 0: parents are printable but not reliably addressable.
  # Replacing the root recreates leaves, so callers constrain scope and we re-read minors below.
  if ! tc qdisc replace dev "$iface" root handle "${selected}:" mq; then
    fq_error "${iface}: failed to make kernel-created mq 0: addressable"
    return 1
  fi
  snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
  root_major="$(mq_root_major_from_snapshot "$snapshot")" || return 1
  [ "$root_major" = "$selected" ] || {
    fq_error "${iface}: mq root handle differs after normalization"
    return 1
  }
  rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
  mq_leaf_rows_are_supported "$rows" || {
    fq_error "${iface}: invalid mq leaves after root normalization"
    return 1
  }
  current_minors="$(mq_leaf_minors_from_rows "$rows")"
  [ "$current_minors" = "$expected_minors" ] || {
    fq_error "${iface}: mq queue minors changed during root normalization"
    return 1
  }
  printf '%s\n' "$root_major"
}
apply_fq_to_mq() {
  local iface="$1" snapshot root_major rows expected_minors fq_count fq_codel_count
  local _ kind parent final_rows final_minors
  snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
  root_major="$(mq_root_major_from_snapshot "$snapshot")" || return 1
  rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
  mq_leaf_rows_are_supported "$rows" || {
    fq_error "${iface}: mq leaves are missing, duplicated, mismatched, or unsupported"
    return 1
  }
  expected_minors="$(mq_leaf_minors_from_rows "$rows")"
  fq_count="$(awk -F '\t' '$2 == "fq" {count++} END {print count+0}' <<<"$rows")"
  fq_codel_count="$(awk -F '\t' '$2 == "fq_codel" {count++} END {print count+0}' <<<"$rows")"
  [ "$fq_codel_count" -gt 0 ] || return 0
  if [ "$root_major" = '0' ]; then
    if [ "$fq_count" -gt 0 ]; then
      fq_error "${iface}: refusing to rebuild mixed fq/fq_codel leaves under mq 0:"
      return 1
    fi
    root_major="$(ensure_addressable_mq_root "$iface" "$expected_minors")" || return 1
    snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
    rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
  fi
  while IFS=$'\t' read -r _ kind parent; do
    [ "$kind" = 'fq_codel' ] || continue
    tc qdisc replace dev "$iface" parent "$parent" fq || return 1
  done <<<"$rows"
  snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
  root_major="$(mq_root_major_from_snapshot "$snapshot")" || return 1
  final_rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
  mq_leaf_rows_are_supported "$final_rows" || return 1
  final_minors="$(mq_leaf_minors_from_rows "$final_rows")"
  [ "$final_minors" = "$expected_minors" ] || return 1
  if awk -F '\t' 'NF >= 3 && $2 != "fq" {exit 1}' <<<"$final_rows"; then
    :
  else
    fq_error "${iface}: one or more mq leaves are not fq after apply"
    return 1
  fi
}
ifaces="$({ ip -o -4 route show default 2>/dev/null || true; ip -o -6 route show default 2>/dev/null || true; } |
  awk '{for(i=1;i<=NF;i++) if($i=="dev" && (i+1)<=NF) print $(i+1)}' | awk 'NF && !seen[$0]++')"
[ -n "$ifaces" ] || exit 0
while IFS= read -r iface; do
  [ -n "$iface" ] || continue
  root_kind="$(tc -j qdisc show dev "$iface" | jq -r '.[] | select(.root == true) | .kind' | head -n1)"
  case "$root_kind" in
    fq) ;;
    noqueue) ;;
    mq) apply_fq_to_mq "$iface" ;;
    fq_codel | pfifo_fast) tc qdisc replace dev "$iface" root fq ;;
    *) printf '[proxy-vps-fq] unsupported qdisc on %s: %s\n' "$iface" "$root_kind" >&2; exit 1 ;;
  esac
done <<<"$ifaces"
EOF_HELPER
  refresh_managed_files || return 1

  write_managed_file "$FQ_SERVICE" 0644 <<EOF_SERVICE || return 1
${MANAGED_MARKER}
[Unit]
Description=Apply fq to conventional default-route interfaces
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=${FQ_HELPER}
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF_SERVICE
  refresh_managed_files || return 1
}

apply_kernel_settings() {
  modprobe tcp_bbr >/dev/null 2>&1 || true
  modprobe sch_fq >/dev/null 2>&1 || true
  if ! sysctl -p "$SYSCTL_FILE" >/dev/null; then
    error "无法应用 ${SYSCTL_FILE}。"
    return 1
  fi
  if ! systemctl daemon-reload; then
    error 'systemctl daemon-reload 失败。'
    return 1
  fi
  if ! systemctl enable --now "$FQ_SERVICE_NAME" >/dev/null; then
    error "无法启用或运行 ${FQ_SERVICE_NAME}。"
    return 1
  fi
  if ! systemctl try-restart systemd-journald.service >/dev/null 2>&1; then
    warn 'systemd-journald 未能立即重启；配置将在服务下次启动时生效。'
  fi
}

state_set_swap_created() {
  local active="${1:-true}" device inode tmp
  device="$(stat -c '%d' "$SWAP_FILE")" || return 1
  inode="$(stat -c '%i' "$SWAP_FILE")" || return 1
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --argjson size "$SWAP_MB" --argjson device "$device" --argjson inode "$inode" --argjson active "$active" \
    '.swap.created_by_script=true | .swap.size_mib=$size | .swap.device=$device | .swap.inode=$inode | .swap.active=$active |
      if .external_sysctl_takeover != null then .swap.creation_pending=false else . end' "$STATE_FILE" >"$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    error '无法原子记录 swap 所有权；原状态文件保持不变。'
    return 1
  fi
  state_file_is_valid || { error 'swap 所有权更新后状态校验失败。'; return 1; }
}

external_sysctl_register_swap() {
  local tmp
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --argjson size "$SWAP_MB" '.swap.creation_pending=true | .swap.size_mib=$size' "$STATE_FILE" >"$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

external_sysctl_reconcile_swap() {
  local swaps tmp references
  jq -e '.swap.creation_pending == true' "$STATE_FILE" >/dev/null || return 0
  [ "$(state_get '.swap.path')" = "$SWAP_FILE" ] || return 1
  swaps="$(swapon --show=NAME --noheadings)" || return 1
  if awk '{$1=$1;print}' <<<"$swaps" | grep -Fx -- "$SWAP_FILE" >/dev/null; then return 1; fi
  # 创建意图不能证明 inode 归属：排他创建可能败给其他 root 进程。
  references="$(awk -v path="$SWAP_FILE" '
    /^[[:space:]]*#/ {next}
    {sub(/[[:space:]]+#.*/, "")}
    $1 == path || $2 == path {print "referenced"}
  ' "$FSTAB_FILE")" || return 1
  [ -z "$references" ] || return 1
  if [ -e "$SWAP_FILE" ] || [ -L "$SWAP_FILE" ]; then
    error 'swap 路径存在但尚未持久登记 inode；即使是 root 空文件也不能证明归属，请保留并人工对账。'
    return 1
  else
    tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
    if ! jq '.swap.creation_pending=false' "$STATE_FILE" >"$tmp" || ! atomic_json_commit "$STATE_FILE" "$tmp"; then
      rm -f -- "$tmp"
      return 1
    fi
  fi
}

state_set_fstab_swap_owned() {
  local tmp
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq '.swap.fstab_entry_created=true' "$STATE_FILE" >"$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  state_file_is_valid
}

ensure_fstab_swap_line() {
  local line="${SWAP_FILE} none swap sw 0 0" last_byte separator='' count
  [ -f "$FSTAB_FILE" ] && [ ! -L "$FSTAB_FILE" ] || return 1
  count="$(grep -Fxc "$line" "$FSTAB_FILE")" || [ "$count" = 0 ] || return 1
  case "$count" in
    1) return 0 ;;
    0) ;;
    *) return 1 ;;
  esac
  # 文件所有权不代表 fstab 行所有权。仅对原来不存在的行预登记计划，
  # 发布后中断仍可清理；已有管理员行从不登记为本项目创建。
  state_set_fstab_swap_owned || return 1
  last_byte="$(tail -c 1 -- "$FSTAB_FILE")" || return 1
  [ -z "$last_byte" ] || separator=$'\n'
  # 原 inode 上一次追加保留访问 ACL，也不会覆盖其他写入者新增的行。
  printf '%s%s\n' "$separator" "$line" >>"$FSTAB_FILE" || return 1
  [ "$(grep -Fxc "$line" "$FSTAB_FILE")" -eq 1 ]
}

create_swap_if_needed() {
  local swaps
  [ "$ENABLE_SWAP" = '1' ] || return 0
  if [ "$SWAP_CREATE_ALLOWED" != '1' ]; then
    info "跳过自动创建 swap：${SWAP_SKIP_REASON:-根文件系统不在支持范围内}。"
    return 0
  fi
  swaps="$(swapon --show=NAME --noheadings)" || die "$EXIT_CONFLICT" '无法查询活动 swap；停止创建并保留恢复状态。'
  if grep '[^[:space:]]' <<<"$swaps" >/dev/null; then return 0; fi
  [ ! -e "$SWAP_FILE" ] && [ ! -L "$SWAP_FILE" ] || die "$EXIT_CONFLICT" "${SWAP_FILE} 已存在，拒绝覆盖。"
  if external_sysctl_active; then external_sysctl_register_swap || return 1; fi
  # 在分配/初始化/激活之前绑定 inode；之后的重试不删除并重建文件。
  # 旧路径保留未知文件；新接管已登记空文件意图，可对账后绑定 inode。
  (umask 077; set -o noclobber; : >"$SWAP_FILE") || die "$EXIT_CONFLICT" '无法排他创建 swap 文件。'
  state_set_swap_created false || die 1 '无法持久记录 swap 所有权；未激活，保留路径和状态供检查。'
  if external_sysctl_active; then external_sysctl_python sync "$SWAP_FILE" "$(dirname "$SWAP_FILE")" || return 1; fi
  info "创建 ${SWAP_MB} MiB 应急 swap：${SWAP_FILE}"
  if command -v fallocate >/dev/null 2>&1 && fallocate -l "${SWAP_MB}M" "$SWAP_FILE"; then :; else
    if ! dd if=/dev/zero of="$SWAP_FILE" bs=1M count="$SWAP_MB" status=none conv=fsync; then
      die 1 'swap 文件分配失败。'
    fi
  fi
  if ! chmod 0600 "$SWAP_FILE" || ! mkswap "$SWAP_FILE" >/dev/null; then
    die 1 'swap 初始化失败。'
  fi
  if ! swapon "$SWAP_FILE"; then
    warn 'fallocate 创建的 swap 未被文件系统接受，将使用 dd 重试。'
    # 激活命令失败后先确认外部结果；查询失败或实际上已激活时不能截断。
    swaps="$(swapon --show=NAME --noheadings)" || die 1 'swap 激活结果未知；保留文件和恢复状态。'
    if awk '{$1=$1;print}' <<<"$swaps" | grep -Fx -- "$SWAP_FILE" >/dev/null; then
      die 1 'swapon 返回失败但文件已激活；停止重试，交由回滚处理。'
    fi
    if ! dd if=/dev/zero of="$SWAP_FILE" bs=1M count="$SWAP_MB" status=none conv=fsync ||
      ! chmod 0600 "$SWAP_FILE" || ! mkswap "$SWAP_FILE" >/dev/null || ! swapon "$SWAP_FILE"; then
      die 1 '使用 dd 重试 swap 仍失败。'
    fi
  fi
  if ! state_set_swap_created; then
    die 1 '无法记录 swap 激活完成；已保留所有权，交由回滚处理。'
  fi
  if ! ensure_fstab_swap_line; then
    die 1 '无法可靠写入 /etc/fstab；保留 swap 和所有权，交由回滚处理。'
  fi
  if external_sysctl_active; then external_sysctl_python sync "$FSTAB_FILE" || return 1; fi
}

profile_service_units() {
  local unit
  if [ -n "$PROXY_SERVICE_UNITS_INPUT" ]; then
    [[ "$PROXY_SERVICE_UNITS_INPUT" != *$'\n'* ]] || die "$EXIT_USAGE" 'PROXY_SERVICE_UNITS 必须是单行、空格分隔的 unit 列表。'
    IFS=' ' read -r -a units <<<"$PROXY_SERVICE_UNITS_INPUT"
    [ "${#units[@]}" -gt 0 ] || die "$EXIT_USAGE" '显式代理服务列表不能为空白。'
    for unit in "${units[@]}"; do
      [[ "$unit" =~ ^[A-Za-z0-9_.@-]+\.service$ ]] || die "$EXIT_USAGE" "非法 systemd unit：${unit}"
      printf '%s\n' "$unit"
    done
  else
    printf '%s\n' "${DEFAULT_PROXY_SERVICE_UNITS[@]}"
  fi
}

read_nofile_limits() {
  local limits_file="$1"
  awk '$1 == "Max" && $2 == "open" && $3 == "files" {printf "%s\t%s\n", $4, $5; exit}' "$limits_file"
}

verify_runtime_nofile() {
  local unit="$1" process_label="$2" limits_file="$3" runtime_strict="$4" soft='' hard=''
  IFS=$'\t' read -r soft hard < <(read_nofile_limits "$limits_file")
  printf '[service] %s %s NOFILE soft=%s hard=%s\n' "$unit" "$process_label" "$soft" "$hard"
  if ! [[ "$soft" =~ ^[0-9]+$ ]] || [ "$soft" -lt "$XUI_NOFILE_LIMIT" ] ||
    ! [[ "$hard" =~ ^[0-9]+$ ]] || [ "$hard" -lt "$XUI_NOFILE_LIMIT" ]; then
    if [ "$unit" = 'x-ui.service' ] && [ "$runtime_strict" -eq 1 ]; then
      error "${unit} 的 ${process_label} 运行时 NOFILE soft/hard limit 未达到 ${XUI_NOFILE_LIMIT}。"
      return 1
    fi
    warn "${unit} 的 ${process_label} 运行时 NOFILE soft/hard limit 低于 ${XUI_NOFILE_LIMIT}；重启服务或主机后再验证。"
  fi
}

verify_proxy_services() {
  local unit loaded=0 active_count=0 active main_pid child strict=0 runtime_strict=0 failures=0 configured_soft configured_hard core_count executable unit_list
  [ -z "$PROXY_SERVICE_UNITS_INPUT" ] || strict=1
  if [ "$strict" -eq 1 ] || [ "$REQUIRE_PROXY_SERVICE" = '1' ]; then runtime_strict=1; fi
  unit_list="$(profile_service_units)" || return 1
  if [ "$strict" -eq 1 ] && [ -z "$unit_list" ]; then
    error '显式代理服务列表为空，无法核验。'
    return 1
  fi
  while IFS= read -r unit; do
    [ -n "$unit" ] || continue
    if [ "$(systemctl show -p LoadState --value "$unit" 2>/dev/null || true)" != 'loaded' ]; then
      if [ "$strict" -eq 1 ]; then error "指定的服务未加载：${unit}"; failures=$((failures + 1)); fi
      continue
    fi
    loaded=$((loaded + 1))
    active="$(systemctl show -p ActiveState --value "$unit" 2>/dev/null || true)"
    main_pid="$(systemctl show -p MainPID --value "$unit" 2>/dev/null || true)"
    printf '[service] %s ActiveState=%s MainPID=%s\n' "$unit" "$active" "${main_pid:-0}"
    if [ "$unit" = 'x-ui.service' ]; then
      configured_soft="$(systemctl show -p LimitNOFILESoft --value "$unit" 2>/dev/null || true)"
      configured_hard="$(systemctl show -p LimitNOFILE --value "$unit" 2>/dev/null || true)"
      printf '[service] %s configured NOFILE soft=%s hard=%s\n' "$unit" "${configured_soft:-unknown}" "${configured_hard:-unknown}"
      if ! [[ "$configured_soft" =~ ^[0-9]+$ ]] || [ "$configured_soft" -lt "$XUI_NOFILE_LIMIT" ] ||
        ! [[ "$configured_hard" =~ ^[0-9]+$ ]] || [ "$configured_hard" -lt "$XUI_NOFILE_LIMIT" ]; then
        error "x-ui.service 的 systemd LimitNOFILE 未达到 ${XUI_NOFILE_LIMIT}。"
        failures=$((failures + 1))
      fi
    fi
    if [ "$active" != 'active' ]; then
      if [ "$strict" -eq 1 ]; then error "指定的服务未运行：${unit}"; failures=$((failures + 1)); else warn "检测到未运行的兼容服务：${unit}"; fi
      continue
    fi
    active_count=$((active_count + 1))
    core_count=0
    if [[ "$main_pid" =~ ^[1-9][0-9]*$ ]] && [ -r "/proc/${main_pid}/limits" ]; then
      verify_runtime_nofile "$unit" MainPID "/proc/${main_pid}/limits" "$runtime_strict" || failures=$((failures + 1))
      while IFS= read -r child; do
        [ -n "$child" ] || continue
        if [ ! -r "/proc/${child}/limits" ]; then
          if [ "$runtime_strict" -eq 1 ]; then error "无法核验 ${unit} 子进程 ${child} 的运行时限额。"; failures=$((failures + 1)); fi
          continue
        fi
        verify_runtime_nofile "$unit" "child=${child}" "/proc/${child}/limits" "$runtime_strict" || failures=$((failures + 1))
        executable="$(readlink "/proc/${child}/exe" 2>/dev/null || true)"
        executable="${executable% (deleted)}"
        case "${executable##*/}" in xray | xray-* ) core_count=$((core_count + 1)) ;; esac
      done < <(pgrep -P "$main_pid" 2>/dev/null || true)
    elif [ "$runtime_strict" -eq 1 ]; then
      error "无法核验 ${unit} 的 MainPID 运行时限额。"
      failures=$((failures + 1))
    fi
    if [ "$unit" = 'x-ui.service' ] && [ "$REQUIRE_PROXY_SERVICE" = '1' ] && [ "$core_count" -eq 0 ]; then
      error '未确认 x-ui.service 的直接 Xray 子进程；已要求代理业务运行，请检查核心状态。'
      failures=$((failures + 1))
    fi
  done <<<"$unit_list"
  if [ "$loaded" -eq 0 ]; then
    if [ "$REQUIRE_PROXY_SERVICE" = '1' ]; then error '没有发现要求的代理服务。'; return 1; fi
    info '尚未安装代理服务；x-ui.service 的 LimitNOFILE drop-in 已预置，安装 3X-UI 后请重新 verify。'
  fi
  if [ "$REQUIRE_PROXY_SERVICE" = '1' ] && [ "$active_count" -eq 0 ]; then error '没有发现活动的目标代理服务。'; failures=$((failures + 1)); fi
  [ "$failures" -eq 0 ]
}

normalize_sysctl_value() {
  awk '{$1=$1; print}' <<<"$1"
}

managed_sysctl_value() {
  local key="$1"
  awk -F= -v k="$key" '{
    name=$1
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
    if (name == k) {
      value=$2
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
      print value
      exit
    }
  }' "$SYSCTL_FILE"
}

verify_current_qdiscs() {
  local iface snapshot root_kind root_major rows bad failures=0 checked=0
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    checked=$((checked + 1))
    snapshot="$(qdisc_snapshot_for_iface "$iface")" || { error "${iface}: 无法读取 qdisc。"; failures=$((failures + 1)); continue; }
    root_kind="$(jq -r '.qdiscs[] | select(.root == true) | .kind' <<<"$snapshot" | head -n1)"
    case "$root_kind" in
      fq) ;;
      noqueue) warn "${iface}: noqueue，未执行即时 fq 替换。" ;;
      mq)
        root_major="$(mq_root_major_from_snapshot "$snapshot")" || {
          error "${iface}: mq root handle 无法解析。"; failures=$((failures + 1)); continue; }
        rows="$(mq_leaf_rows_from_snapshot "$snapshot" "$root_major")"
        if ! mq_leaf_rows_are_supported "$rows"; then
          error "${iface}: mq 叶子缺失、重复、父句柄不匹配或类型不受支持。"
          failures=$((failures + 1))
          continue
        fi
        bad="$(awk -F '\t' '$2 != "fq" && !seen[$2]++ {values=(values ? values "," : "") $2} END {print values}' <<<"$rows")"
        if [ -n "$bad" ]; then error "${iface}: mq 叶子不是 fq：${bad}"; failures=$((failures + 1)); fi
        ;;
      *) error "${iface}: 实际根 qdisc 不是 fq：${root_kind:-missing}"; failures=$((failures + 1)) ;;
    esac
  done < <(default_route_ifaces)
  [ "$checked" -gt 0 ] || { error '没有可核验的默认路由接口，无法确认出口 qdisc。'; return 1; }
  [ "$failures" -eq 0 ]
}

verify_provider_sysctl_transfer() {
  local required phase source backup expected actual key escaped failures=0
  required="$(state_get '.provider_sysctl_transfer.required')"
  phase="$(state_get '.provider_sysctl_transfer.state')"
  if [ "$required" != 'true' ]; then
    [ "$phase" = 'NOT_REQUIRED' ] || { error "厂商 sysctl 迁移状态异常：${phase}"; return 1; }
    return 0
  fi
  [ "$phase" = 'TRANSFERRED' ] || { error "厂商 sysctl 迁移尚未完成：${phase}"; return 1; }
  source="$(state_get '.provider_sysctl_transfer.source_path')"
  backup="$(state_get '.provider_sysctl_transfer.backup_path')"
  [ -f "$source" ] && [ ! -L "$source" ] || { error "厂商 sysctl 文件缺失或类型异常：${source}"; failures=$((failures + 1)); }
  [ -f "$backup" ] && [ ! -L "$backup" ] && [ "$(stat -c '%u' "$backup" 2>/dev/null || true)" = '0' ] || {
    error "厂商 sysctl 原始备份缺失或所有权异常：${backup}"; failures=$((failures + 1)); }
  if [ -f "$source" ] && [ ! -L "$source" ]; then
    expected="$(state_get '.provider_sysctl_transfer.transferred_sha256')"
    actual="$(sha256sum "$source" | awk '{print $1}')"
    [ "$actual" = "$expected" ] || { error "厂商 sysctl 迁移后文件哈希不匹配：${source}"; failures=$((failures + 1)); }
  fi
  if [ -f "$backup" ] && [ ! -L "$backup" ]; then
    expected="$(state_get '.provider_sysctl_transfer.backup_sha256')"
    actual="$(sha256sum "$backup" | awk '{print $1}')"
    [ "$actual" = "$expected" ] || { error "厂商 sysctl 备份哈希不匹配：${backup}"; failures=$((failures + 1)); }
    [ "$actual" = "$(state_get '.provider_sysctl_transfer.original_sha256')" ] || {
      error '厂商 sysctl 备份与原始哈希不一致。'; failures=$((failures + 1)); }
  fi
  while IFS= read -r key; do
    escaped="${key//./\\.}"
    if [ -f "$source" ] && grep -Eq "^[[:space:]]*${escaped}[[:space:]]*=" "$source"; then
      error "厂商 sysctl 中仍有已迁移键的有效定义：${key}"
      failures=$((failures + 1))
    fi
  done < <(jq -r '.provider_sysctl_transfer.keys[].key' "$STATE_FILE")
  [ "$failures" -eq 0 ]
}

verify_fq_service() {
  if [ "$(systemctl is-enabled "$FQ_SERVICE_NAME" 2>/dev/null || true)" != enabled ] ||
     ! systemctl is-active --quiet "$FQ_SERVICE_NAME" ||
     [ "$(systemctl show -p Result --value "$FQ_SERVICE_NAME")" != success ] ||
     [ "$(systemctl show -p ExecMainStatus --value "$FQ_SERVICE_NAME")" != 0 ]; then
    error 'fq 启动服务未启用、未运行或执行失败。'
    return 1
  fi
}

verify_settings_common() {
  local failures=0 key expected actual qhash unit_path
  if external_sysctl_active; then
    external_sysctl_python verify "$STATE_FILE" || failures=$((failures + 1))
  fi
  verify_provider_sysctl_transfer || failures=$((failures + 1))
  if ! report_sysctl_conflicts; then
    error '检测到本项目以外的重复 sysctl 配置归属；verify 拒绝通过。'
    failures=$((failures + 1))
  fi
  for key in "${PROFILE_SYSCTL_KEYS[@]}"; do
    expected="$(managed_sysctl_value "$key")"
    actual="$(sysctl -n "$key" 2>/dev/null || true)"
    expected="$(normalize_sysctl_value "$expected")"
    actual="$(normalize_sysctl_value "$actual")"
    [ "$actual" = "$expected" ] || { error "${key}: expected '${expected}', got '${actual}'"; failures=$((failures + 1)); }
  done
  qhash="$(sha256sum "$QDISC_STATE_FILE" | awk '{print $1}')"
  [ "$qhash" = "$(state_get '.qdisc.sha256')" ] || { error 'qdisc 原始状态文件哈希不匹配。'; failures=$((failures + 1)); }
  for key in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do assert_owned_file "$key"; done
  unit_path="$(systemctl show -p FragmentPath --value "$FQ_SERVICE_NAME" 2>/dev/null || true)"
  [ "$(readlink -f "$unit_path" 2>/dev/null || true)" = "$(readlink -f "$FQ_SERVICE")" ] || {
    error 'fq helper 的 systemd FragmentPath 不匹配。'; failures=$((failures + 1)); }
  verify_fq_service || failures=$((failures + 1))
  verify_current_qdiscs || failures=$((failures + 1))
  if state_get '.swap.created_by_script' | grep -qx true; then
    [ "$(stat -c '%d' "$SWAP_FILE" 2>/dev/null || true)" = "$(state_get '.swap.device')" ] || { error 'swap 设备号与所有权状态不匹配。'; failures=$((failures + 1)); }
    [ "$(stat -c '%i' "$SWAP_FILE" 2>/dev/null || true)" = "$(state_get '.swap.inode')" ] || { error 'swap inode 与所有权状态不匹配。'; failures=$((failures + 1)); }
    swapon --show=NAME --noheadings | awk '{$1=$1;print}' | grep -Fx -- "$SWAP_FILE" >/dev/null || { error '脚本创建的 swap 未激活。'; failures=$((failures + 1)); }
    grep -Fqx "${SWAP_FILE} none swap sw 0 0" /etc/fstab || { error 'swap 的 fstab 行缺失。'; failures=$((failures + 1)); }
  fi
  verify_proxy_services || failures=$((failures + 1))
  show_xray_socket_options
  [ "$failures" -eq 0 ] || return 1
}

verify_settings() {
  local phase verify_state_file="${1:-$STATE_FILE}"
  local STATE_FILE="$verify_state_file"
  state_exists || { error '当前主机尚未安装本项目配置；请先执行 preflight，确认通过后再执行 apply。'; return 1; }
  validate_state_file || return 1
  phase="$(state_get '.state')"
  [ "$phase" = 'APPLIED' ] || [ "$phase" = 'VERIFIED' ] || {
    error "当前状态不允许 verify：${phase}"; return 1; }
  if jq -e '.reconfigure | type == "object"' "$STATE_FILE" >/dev/null 2>&1; then
    error '当前状态仍包含未完成的带宽重配置事务；请先执行 recover。'
    return 1
  fi
  verify_settings_common || return 1
  info "验证通过；警告数：${WARNINGS}。"
}

reconfigure_source_state_is_valid() {
  jq -e --arg path "$SYSCTL_FILE" --argjson min_buf "$MIN_BUF_MAX" --argjson max_buf "$MAX_BUF_MAX" \
    --argjson numerator "$BUFFER_TARGET_NUMERATOR" --argjson denominator "$BUFFER_TARGET_DENOMINATOR" '
    def valid_integer($minimum; $maximum):
      type == "number" and . == floor and . >= $minimum and . <= $maximum;
    .state == "VERIFIED" and
    ((.reconfigure? // null) == null) and
    (.network | type == "object") and
    (.network.port_speed_mbps | valid_integer(1; 10000)) and
    (.network.target_rtt_ms | valid_integer(20; 500)) and
    (.network.buffer_target_numerator == $numerator) and
    (.network.buffer_target_denominator == $denominator) and
    (.network.buffer_max_bytes | valid_integer($min_buf; $max_buf)) and
    (.network.buffer_mode | IN("auto", "auto-clamped", "explicit")) and
    ([.managed_files[] | select(.path == $path)] | length == 1)
  ' "$STATE_FILE" >/dev/null
}

sysctl_profile_matches_network() {
  local port="$1" rtt="$2" buf="$3"
  grep -Fqx "# ${PROFILE_LABEL}; provider cap ${port} Mbps; target RTT ${rtt} ms." "$SYSCTL_FILE" || return 1
  [ "$(normalize_sysctl_value "$(managed_sysctl_value net.core.rmem_max)")" = "$buf" ] || return 1
  [ "$(normalize_sysctl_value "$(managed_sysctl_value net.core.wmem_max)")" = "$buf" ] || return 1
  [ "$(normalize_sysctl_value "$(managed_sysctl_value net.ipv4.tcp_rmem)")" = "4096 131072 ${buf}" ] || return 1
  [ "$(normalize_sysctl_value "$(managed_sysctl_value net.ipv4.tcp_wmem)")" = "4096 65536 ${buf}" ] || return 1
}

reconfigure_metadata_file_is_valid() {
  local candidate="$1"
  jq -e --arg state_backup "$RECONFIGURE_STATE_BACKUP" \
    --arg sysctl_backup "$RECONFIGURE_SYSCTL_BACKUP" --arg sysctl_path "$SYSCTL_FILE" \
    --argjson min_buf "$MIN_BUF_MAX" --argjson max_buf "$MAX_BUF_MAX" \
    --argjson numerator "$BUFFER_TARGET_NUMERATOR" --argjson denominator "$BUFFER_TARGET_DENOMINATOR" '
    def valid_hash: type == "string" and test("^[0-9a-f]{64}$");
    def valid_integer($minimum; $maximum):
      type == "number" and . == floor and . >= $minimum and . <= $maximum;
    def valid_network:
      type == "object" and
      (.port_speed_mbps | valid_integer(1; 10000)) and
      (.target_rtt_ms | valid_integer(20; 500)) and
      (.buffer_target_numerator == $numerator) and
      (.buffer_target_denominator == $denominator) and
      (.buffer_max_bytes | valid_integer($min_buf; $max_buf)) and
      (.buffer_mode | IN("auto", "auto-clamped", "explicit"));
    (.state | IN("RECONFIGURING", "DEGRADED")) and
    (.reconfigure | type == "object") and
    (.reconfigure.schema_version == 1) and
    (.reconfigure.old_network | valid_network) and
    (.reconfigure.target_network | valid_network) and
    (.reconfigure.old_network.port_speed_mbps != .reconfigure.target_network.port_speed_mbps) and
    (.reconfigure.old_network.target_rtt_ms == .reconfigure.target_network.target_rtt_ms) and
    (.reconfigure.old_network.buffer_target_numerator == .reconfigure.target_network.buffer_target_numerator) and
    (.reconfigure.old_network.buffer_target_denominator == .reconfigure.target_network.buffer_target_denominator) and
    (.reconfigure.sysctl_values_changed ==
      (.reconfigure.old_network.buffer_max_bytes != .reconfigure.target_network.buffer_max_bytes)) and
    (.reconfigure.state_backup_path == $state_backup) and
    (.reconfigure.sysctl_backup_path == $sysctl_backup) and
    (.reconfigure.state_backup_sha256 | valid_hash) and
    (.reconfigure.sysctl_backup_sha256 | valid_hash) and
    ((.reconfigure.candidate_sysctl_sha256 == null) or
      (.reconfigure.candidate_sysctl_sha256 | valid_hash)) and
    (.reconfigure.started_at | type == "string" and length > 0) and
    ([.managed_files[] | select(.path == $sysctl_path)] | length == 1) and
    (if .reconfigure.candidate_sysctl_sha256 == null then
      .network == .reconfigure.old_network and
      ([.managed_files[] | select(.path == $sysctl_path)][0].sha256 == .reconfigure.sysctl_backup_sha256)
    else
      .network == .reconfigure.target_network and
      ([.managed_files[] | select(.path == $sysctl_path)][0].sha256 == .reconfigure.candidate_sysctl_sha256)
    end)
  ' "$candidate" >/dev/null
}

reconfigure_candidate_is_valid() {
  local expected actual
  reconfigure_metadata_file_is_valid "$STATE_FILE" || return 1
  expected="$(jq -er '.reconfigure.candidate_sysctl_sha256 | select(type == "string")' "$STATE_FILE")" || return 1
  actual="$(sha256sum "$SYSCTL_FILE" | awk '{print $1}')" || return 1
  [ "$actual" = "$expected" ]
}

prepare_reconfigure_backups() {
  local state_hash sysctl_hash path
  for path in "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP"; do
    if [ -e "$path" ] || [ -L "$path" ]; then
      error "带宽重配置备份路径已存在：${path}"
      return 1
    fi
  done
  if ! install -o root -g root -m 0600 "$STATE_FILE" "$RECONFIGURE_STATE_BACKUP"; then
    return 1
  fi
  if ! install -o root -g root -m 0600 "$SYSCTL_FILE" "$RECONFIGURE_SYSCTL_BACKUP"; then
    rm -f -- "$RECONFIGURE_STATE_BACKUP"
    return 1
  fi
  if ! state_hash="$(sha256sum "$RECONFIGURE_STATE_BACKUP" | awk '{print $1}')" ||
    ! sysctl_hash="$(sha256sum "$RECONFIGURE_SYSCTL_BACKUP" | awk '{print $1}')"; then
    rm -f -- "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP"
    return 1
  fi
  if [ "$state_hash" != "$(sha256sum "$STATE_FILE" | awk '{print $1}')" ] ||
    [ "$sysctl_hash" != "$(sha256sum "$SYSCTL_FILE" | awk '{print $1}')" ]; then
    error '带宽重配置备份哈希与原文件不一致。'
    rm -f -- "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP"
    return 1
  fi
  RECONFIGURE_STATE_BACKUP_SHA256="$state_hash"
  RECONFIGURE_SYSCTL_BACKUP_SHA256="$sysctl_hash"
  if external_sysctl_active; then
    external_sysctl_python sync "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP" "$STATE_DIR" || return 1
  fi
}

cleanup_reconfigure_backups() {
  local path
  for path in "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP"; do
    [ -e "$path" ] || [ -L "$path" ] || continue
    [ -f "$path" ] && [ ! -L "$path" ] &&
      [ "$(stat -c '%u' "$path" 2>/dev/null || true)" = '0' ] || {
        error "拒绝清理类型或所有权异常的带宽重配置备份：${path}"
        return 1
      }
  done
  rm -f -- "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP"
}

begin_reconfigure_transaction() {
  local target_network="$1" values_changed="$2" tmp now
  now="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --argjson target "$target_network" --argjson values_changed "$values_changed" \
    --arg state_backup "$RECONFIGURE_STATE_BACKUP" --arg sysctl_backup "$RECONFIGURE_SYSCTL_BACKUP" \
    --arg state_hash "$RECONFIGURE_STATE_BACKUP_SHA256" --arg sysctl_hash "$RECONFIGURE_SYSCTL_BACKUP_SHA256" \
    --arg now "$now" '
      .state="RECONFIGURING" |
      .reconfigure={schema_version:1,old_network:.network,target_network:$target,
        sysctl_values_changed:$values_changed,state_backup_path:$state_backup,
        sysctl_backup_path:$sysctl_backup,state_backup_sha256:$state_hash,
        sysctl_backup_sha256:$sysctl_hash,candidate_sysctl_sha256:null,started_at:$now} |
      .timestamps.last_update=$now
    ' "$STATE_FILE" >"$tmp" || ! chmod 0600 "$tmp" || ! chown root:root "$tmp" ||
    ! state_file_path_is_valid "$tmp" || ! reconfigure_metadata_file_is_valid "$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

update_reconfigure_candidate_state() {
  local sysctl_hash tmp now
  sysctl_hash="$(sha256sum "$SYSCTL_FILE" | awk '{print $1}')" || return 1
  now="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --arg path "$SYSCTL_FILE" --arg hash "$sysctl_hash" --arg now "$now" '
      .network=.reconfigure.target_network |
      .managed_files=(.managed_files | map(if .path == $path then .sha256=$hash else . end)) |
      .reconfigure.candidate_sysctl_sha256=$hash |
      .timestamps.last_update=$now
    ' "$STATE_FILE" >"$tmp" || ! chmod 0600 "$tmp" || ! chown root:root "$tmp" ||
    ! state_file_path_is_valid "$tmp" || ! reconfigure_metadata_file_is_valid "$tmp" ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

finalize_reconfigure_state() {
  local tmp now
  now="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --arg now "$now" '
      .state="VERIFIED" |
      .timestamps.last_reconfigured=$now |
      .timestamps.last_update=$now |
      del(.reconfigure)
    ' "$STATE_FILE" >"$tmp" || ! chmod 0600 "$tmp" || ! chown root:root "$tmp" ||
    ! state_file_path_is_valid "$tmp" ||
    ! jq -e '.state == "VERIFIED" and ((.reconfigure? // null) == null)' "$tmp" >/dev/null ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

write_reconfigure_failure_evidence() {
  local transaction_json="$1" trigger="$2" original_rc="$3" recovered="$4" stage="$5" tmp
  tmp="$(mktemp "${RECONFIGURE_FAILURE_EVIDENCE}.tmp.XXXXXX")" || return 1
  if ! jq -n --arg trigger "$trigger" --arg stage "$stage" --arg now "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
    --argjson original_rc "$original_rc" --argjson recovered "$recovered" --argjson transaction "$transaction_json" '
      {schema_version:1,trigger:$trigger,stage:$stage,original_exit_code:$original_rc,
       recovered:$recovered,recorded_at:$now,reconfigure:$transaction}
    ' >"$tmp" || ! atomic_json_commit "$RECONFIGURE_FAILURE_EVIDENCE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

restore_reconfigure_sysctl_backup() {
  local tmp
  tmp="$(mktemp "${SYSCTL_FILE}.reconfigure-restore.XXXXXX")" || return 1
  if ! install -o root -g root -m 0644 "$RECONFIGURE_SYSCTL_BACKUP" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if external_sysctl_active && ! external_sysctl_python sync "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if ! mv -f -- "$tmp" "$SYSCTL_FILE"; then
    rm -f -- "$tmp"
    return 1
  fi
  if external_sysctl_active; then
    external_sysctl_python sync "$SYSCTL_FILE" "$(dirname "$SYSCTL_FILE")" || return 1
  fi
}

restore_reconfigure_state_backup() {
  local tmp
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! cp -- "$RECONFIGURE_STATE_BACKUP" "$tmp" || ! chmod 0600 "$tmp" || ! chown root:root "$tmp" ||
    ! state_file_path_is_valid "$tmp" || ! jq -e '.state == "VERIFIED" and ((.reconfigure? // null) == null)' "$tmp" >/dev/null ||
    ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

reconfigure_backups_are_valid() {
  local state_hash sysctl_hash path
  reconfigure_metadata_file_is_valid "$STATE_FILE" || return 1
  for path in "$RECONFIGURE_STATE_BACKUP" "$RECONFIGURE_SYSCTL_BACKUP"; do
    [ -f "$path" ] && [ ! -L "$path" ] || return 1
    [ "$(stat -c '%u' "$path" 2>/dev/null || true)" = '0' ] || return 1
    [ "$(stat -c '%a' "$path" 2>/dev/null || true)" = '600' ] || return 1
  done
  state_hash="$(sha256sum "$RECONFIGURE_STATE_BACKUP" | awk '{print $1}')" || return 1
  sysctl_hash="$(sha256sum "$RECONFIGURE_SYSCTL_BACKUP" | awk '{print $1}')" || return 1
  [ "$state_hash" = "$(jq -r '.reconfigure.state_backup_sha256' "$STATE_FILE")" ] || return 1
  [ "$sysctl_hash" = "$(jq -r '.reconfigure.sysctl_backup_sha256' "$STATE_FILE")" ] || return 1
  state_file_path_is_valid "$RECONFIGURE_STATE_BACKUP" || return 1
  jq -e --arg path "$SYSCTL_FILE" --arg sysctl_hash "$sysctl_hash" --slurpfile current "$STATE_FILE" '
    .state == "VERIFIED" and
    ((.reconfigure? // null) == null) and
    .network == $current[0].reconfigure.old_network and
    ([.managed_files[] | select(.path == $path and .sha256 == $sysctl_hash)] | length == 1)
  ' "$RECONFIGURE_STATE_BACKUP" >/dev/null || return 1
  grep -Fq "$MANAGED_MARKER" "$RECONFIGURE_SYSCTL_BACKUP"
}

record_reconfigure_recovery_failure() {
  local transaction_json="$1" trigger="$2" original_rc="$3" stage="$4"
  state_set_phase 'DEGRADED' || error '无法把失败的带宽重配置事务标记为 DEGRADED。'
  write_reconfigure_failure_evidence "$transaction_json" "$trigger" "$original_rc" false "$stage" ||
    error "无法写入带宽重配置失败证据：${RECONFIGURE_FAILURE_EVIDENCE}"
  return 0
}

reconfigure_external_guard() {
  external_sysctl_active || return 0
  # 重配置不恢复外部原件；源必须仍是 TRANSFERRED，不能追认人为恢复的原始字节。
  external_sysctl_python verify "$STATE_FILE" || return 1
  [ -f "$SYSCTL_FILE" ] && [ ! -L "$SYSCTL_FILE" ] &&
    [ "$(stat -c '%u:%g:%a:%h' "$SYSCTL_FILE")" = '0:0:644:1' ] || return 1
  local actual previous target PORT_SPEED_MBPS BUFFER_TARGET_RTT_MS BUF_MAX
  actual="$(sha256sum "$SYSCTL_FILE" | awk '{print $1}')" || return 1
  previous="$(state_get '.reconfigure.sysctl_backup_sha256')" || return 1
  [ "$actual" != "$previous" ] || return 0
  # candidate 发布与状态登记之间也可能中断；只接受已登记目标能准确重建的字节。
  PORT_SPEED_MBPS="$(state_get '.reconfigure.target_network.port_speed_mbps')" || return 1
  BUFFER_TARGET_RTT_MS="$(state_get '.reconfigure.target_network.target_rtt_ms')" || return 1
  BUF_MAX="$(state_get '.reconfigure.target_network.buffer_max_bytes')" || return 1
  target="$(render_sysctl_profile | sha256sum | awk '{print $1}')" || return 1
  [ "$actual" = "$target" ]
}

confirm_published_reconfigure_state() {
  external_sysctl_active || return 1
  state_file_is_valid && reconfigure_source_state_is_valid || return 1
  local port rtt buf mode path
  local PORT_SPEED_MBPS_INPUT BUFFER_TARGET_RTT_MS_INPUT BUF_MAX_INPUT
  local PORT_SPEED_MBPS BUFFER_TARGET_RTT_MS BUF_MAX BUF_MAX_MODE
  port="$(state_get '.network.port_speed_mbps')" || return 1
  rtt="$(state_get '.network.target_rtt_ms')" || return 1
  buf="$(state_get '.network.buffer_max_bytes')" || return 1
  mode="$(state_get '.network.buffer_mode')" || return 1
  PORT_SPEED_MBPS_INPUT="$port"; BUFFER_TARGET_RTT_MS_INPUT="$rtt"
  if [ "$mode" = explicit ]; then BUF_MAX_INPUT="$buf"; else BUF_MAX_INPUT=auto; fi
  validate_inputs || return 1
  [ "$PORT_SPEED_MBPS:$BUFFER_TARGET_RTT_MS:$BUF_MAX:$BUF_MAX_MODE" = "$port:$rtt:$buf:$mode" ] || return 1
  # VERIFIED 已发布但目录同步可能中断；只核验当前配置并确认持久化，不猜测旧事务或删除恢复材料。
  verify_settings || return 1
  sysctl_profile_matches_network "$port" "$rtt" "$buf" || return 1
  for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
    external_sysctl_python sync "$path" "$(dirname "$path")" || return 1
  done
  external_sysctl_python sync "$STATE_FILE" "$STATE_DIR" || return 1
  info '已确认当前 VERIFIED 提交；未改写配置或清理恢复材料。'
}

recover_incomplete_reconfigure() {
  local trigger="${1:-manual-recover}" original_rc="${2:-0}" phase transaction_json stage='metadata-validation'
  local restored_state_hash restored_backup_hash
  state_exists || { error '没有需要恢复的带宽重配置事务。'; return 1; }
  state_file_is_valid || { error 'state.json 无法通过当前版本校验；拒绝猜测恢复。'; return 1; }
  phase="$(state_get '.state')"
  if [ "$phase" = VERIFIED ] && external_sysctl_active &&
    jq -e '(.reconfigure? // null) == null' "$STATE_FILE" >/dev/null; then
    confirm_published_reconfigure_state
    return $?
  fi
  case "$phase" in RECONFIGURING | DEGRADED) ;; *) error "当前状态 ${phase} 不是可恢复的带宽重配置事务。"; return 1 ;; esac
  transaction_json="$(jq -c '.reconfigure | select(type == "object")' "$STATE_FILE" 2>/dev/null || true)"
  [ -n "$transaction_json" ] || { error '状态中缺少带宽重配置恢复元数据。'; return 1; }
  if ! reconfigure_backups_are_valid; then
    error '带宽重配置备份或其哈希无效；拒绝覆盖当前配置。'
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi

  stage='external-ownership-validation'
  if ! reconfigure_external_guard; then
    error '重配置恢复前的外部来源或受管文件归属核验失败；未修改系统配置或运行值。'
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi
  stage='restore-sysctl-file'
  if ! restore_reconfigure_sysctl_backup; then
    error '无法原子恢复重配置前的 sysctl 管理文件。'
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi
  stage='apply-restored-sysctl'
  if ! reconfigure_external_guard; then
    error '加载恢复配置前的归属复查失败；未写入内核参数，恢复材料保留。'
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi
  if ! sysctl -p "$SYSCTL_FILE" >/dev/null; then
    error '已恢复旧 sysctl 文件，但无法重新应用其参数。'
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi
  stage='verify-restored-configuration'
  if ! verify_settings "$RECONFIGURE_STATE_BACKUP" >/dev/null; then
    error '旧 sysctl 已恢复，但按旧状态执行完整验证失败。'
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi
  stage='restore-state'
  if ! restore_reconfigure_state_backup; then
    error '旧配置验证通过，但无法原子恢复旧 state.json。'
    if external_sysctl_active && state_file_is_valid &&
      jq -e '.state == "VERIFIED" and ((.reconfigure? // null) == null)' "$STATE_FILE" >/dev/null &&
      restored_state_hash="$(sha256sum "$STATE_FILE" | awk '{print $1}')" &&
      restored_backup_hash="$(sha256sum "$RECONFIGURE_STATE_BACKUP" | awk '{print $1}')" &&
      [ "$restored_state_hash" = "$restored_backup_hash" ]; then
      error '旧 VERIFIED 已发布但同步未确认；保留状态及备份，请使用 recover 重试完成确认。'
      return 1
    fi
    record_reconfigure_recovery_failure "$transaction_json" "$trigger" "$original_rc" "$stage"
    return 1
  fi
  write_reconfigure_failure_evidence "$transaction_json" "$trigger" "$original_rc" true 'recovered' ||
    warn "旧配置已恢复，但无法写入失败证据：${RECONFIGURE_FAILURE_EVIDENCE}"
  cleanup_reconfigure_backups || warn '旧配置已恢复，但事务备份未能清理；后续重配置会先拒绝覆盖这些路径。'
  info '带宽重配置失败事务已恢复到原 VERIFIED 配置。'
}

verify_reconfigure_candidate() {
  local target_port target_rtt target_buf
  state_exists || { error '带宽重配置候选缺少管理状态。'; return 1; }
  validate_state_file || return 1
  [ "$(state_get '.state')" = 'RECONFIGURING' ] || {
    error "当前状态不是 RECONFIGURING：$(state_get '.state')"; return 1; }
  reconfigure_candidate_is_valid || { error '带宽重配置候选状态、管理文件或哈希不一致。'; return 1; }
  target_port="$(state_get '.network.port_speed_mbps')"
  target_rtt="$(state_get '.network.target_rtt_ms')"
  target_buf="$(state_get '.network.buffer_max_bytes')"
  sysctl_profile_matches_network "$target_port" "$target_rtt" "$target_buf" || {
    error '带宽重配置候选 sysctl 文件与目标端口、RTT 或 buffer 语义不一致。'
    return 1
  }
  verify_settings_common || return 1
  info "带宽重配置候选验证通过；警告数：${WARNINGS}。"
}

restore_fq_codel() {
  local iface="$1" scope="$2" parent="$3" json="$4" value
  local cmd=(tc qdisc replace dev "$iface")
  if [ "$scope" = 'root' ]; then cmd+=(root); else cmd+=(parent "$parent"); fi
  value="$(jq -r '.handle // empty' <<<"$json")"
  if [ -n "$value" ] && [ "$value" != '0:' ]; then cmd+=(handle "$value"); fi
  cmd+=(fq_codel)
  value="$(jq -r '.options.limit // empty' <<<"$json")"; [ -z "$value" ] || cmd+=(limit "$value")
  value="$(jq -r '.options.flows // empty' <<<"$json")"; [ -z "$value" ] || cmd+=(flows "$value")
  value="$(jq -r '.options.quantum // empty' <<<"$json")"; [ -z "$value" ] || cmd+=(quantum "$value")
  value="$(jq -r '.options.target // empty' <<<"$json")"; if [ -n "$value" ]; then [[ "$value" =~ ^[0-9]+$ ]] && value="${value}us"; cmd+=(target "$value"); fi
  value="$(jq -r '.options.interval // empty' <<<"$json")"; if [ -n "$value" ]; then [[ "$value" =~ ^[0-9]+$ ]] && value="${value}us"; cmd+=(interval "$value"); fi
  value="$(jq -r '.options.memory_limit // empty' <<<"$json")"; [ -z "$value" ] || cmd+=(memory_limit "$value")
  value="$(jq -r '.options.drop_batch // empty' <<<"$json")"; [ -z "$value" ] || cmd+=(drop_batch "$value")
  value="$(jq -r '.options.ce_threshold // empty' <<<"$json")"; if [ -n "$value" ]; then [[ "$value" =~ ^[0-9]+$ ]] && value="${value}us"; cmd+=(ce_threshold "$value"); fi
  if jq -e '.options | has("ecn")' <<<"$json" >/dev/null 2>&1; then
    if jq -e '.options.ecn == true' <<<"$json" >/dev/null 2>&1; then cmd+=(ecn); else cmd+=(noecn); fi
  fi
  if ! "${cmd[@]}"; then
    printf '[x] fq_codel 恢复命令失败：' >&2
    printf '%q ' "${cmd[@]}" >&2
    printf '\n' >&2
    return 1
  fi
}

restore_qdiscs() {
  [ -f "$QDISC_STATE_FILE" ] || { error "qdisc 原始快照不存在：${QDISC_STATE_FILE}"; return 1; }
  local expected_hash actual_hash
  expected_hash="$(state_get '.qdisc.sha256')"
  actual_hash="$(sha256sum "$QDISC_STATE_FILE" | awk '{print $1}')"
  [ "$actual_hash" = "$expected_hash" ] || {
    error "qdisc 原始快照哈希不匹配：expected=${expected_hash} actual=${actual_hash}"
    return 1
  }
  local count i iface root_json root_kind leaf_json parent kind
  local saved_snapshot saved_root_major saved_rows saved_minors current_snapshot current_root_major
  local current_rows current_minors fq_codel_count minor
  count="$(jq 'length' "$QDISC_STATE_FILE")"
  for ((i=0; i<count; i++)); do
    iface="$(jq -r ".[$i].interface" "$QDISC_STATE_FILE")"
    root_json="$(jq -c ".[$i].qdiscs[] | select(.root == true)" "$QDISC_STATE_FILE" | head -n1)"
    root_kind="$(jq -r '.kind' <<<"$root_json")"
    case "$root_kind" in
      fq) : ;;
      fq_codel) restore_fq_codel "$iface" root '' "$root_json" || return 1 ;;
      pfifo_fast) tc qdisc replace dev "$iface" root pfifo_fast || return 1 ;;
      noqueue) ;;
      mq)
        saved_snapshot="$(jq -c ".[$i]" "$QDISC_STATE_FILE")" || return 1
        saved_root_major="$(mq_root_major_from_snapshot "$saved_snapshot")" || return 1
        saved_rows="$(mq_leaf_rows_from_snapshot "$saved_snapshot" "$saved_root_major")"
        mq_leaf_rows_are_supported "$saved_rows" || return 1
        saved_minors="$(mq_leaf_minors_from_rows "$saved_rows")"
        current_snapshot="$(qdisc_snapshot_for_iface "$iface")" || return 1
        [ "$(jq -r '.qdiscs[] | select(.root == true) | .kind' <<<"$current_snapshot" | head -n1)" = 'mq' ] || return 1
        current_root_major="$(mq_root_major_from_snapshot "$current_snapshot")" || return 1
        if [ "$saved_root_major" != '0' ] && [ "$current_root_major" != "$saved_root_major" ]; then
          error "${iface}: 当前 mq root handle 与原始显式 handle 不一致；拒绝恢复。"
          return 1
        fi
        current_rows="$(mq_leaf_rows_from_snapshot "$current_snapshot" "$current_root_major")"
        mq_leaf_rows_are_supported "$current_rows" || return 1
        current_minors="$(mq_leaf_minors_from_rows "$current_rows")"
        [ "$current_minors" = "$saved_minors" ] || {
          error "${iface}: 当前 mq 发送队列 minor 集合与原始快照不一致；拒绝恢复。"
          return 1
        }
        fq_codel_count="$(awk -F '\t' '$2 == "fq_codel" {count++} END {print count+0}' <<<"$saved_rows")"
        if [ "$current_root_major" = '0' ] && [ "$fq_codel_count" -gt 0 ]; then
          current_root_major="$(ensure_addressable_mq_root "$iface" "$saved_minors")" || return 1
        fi
        while IFS=$'\t' read -r minor kind parent; do
          minor="${minor%$'\r'}"
          kind="${kind%$'\r'}"
          parent="${parent%$'\r'}"
          leaf_json="$(jq -c --arg parent "$parent" '.qdiscs[] | select(.parent == $parent)' <<<"$saved_snapshot" | head -n1)"
          [ -n "$minor" ] && [ -n "$kind" ] && [ -n "$leaf_json" ] || return 1
          # 保存的 :N/0:N 只提供队列 minor；恢复命令必须使用当前可寻址的 root major。
          parent="${current_root_major}:${minor}"
          case "$kind" in fq) : ;; fq_codel) restore_fq_codel "$iface" leaf "$parent" "$leaf_json" || return 1 ;; *) return 1 ;; esac
        done <<<"$saved_rows"
        ;;
      *) return 1 ;;
    esac
  done
}

remove_fstab_swap_line() {
  local fstab_file="$FSTAB_FILE" line="${SWAP_FILE} none swap sw 0 0" tmp grep_rc
  [ -f "$fstab_file" ] && [ ! -L "$fstab_file" ] || return 1
  if grep -Fqx "$line" "$fstab_file"; then
    :
  else
    grep_rc=$?
    [ "$grep_rc" -eq 1 ] || return 1
    if external_sysctl_active; then external_sysctl_python sync "$(dirname "$fstab_file")" || return 1; fi
    return 0
  fi
  tmp="$(mktemp "${fstab_file}.proxy-vps-tuning.XXXXXX")" || return 1
  if ! awk -v wanted="$line" '$0 != wanted' "$fstab_file" >"$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if [ ! -s "$tmp" ] && grep -Fvxq "$line" "$fstab_file"; then
    rm -f -- "$tmp"
    return 1
  fi
  if grep -Fqx "$line" "$tmp" ||
    ! cp --attributes-only --preserve=mode,ownership -- "$fstab_file" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if external_sysctl_active && ! external_sysctl_python sync "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if ! mv -fT -- "$tmp" "$fstab_file"; then
    rm -f -- "$tmp"
    return 1
  fi
  if external_sysctl_active; then external_sysctl_python sync "$(dirname "$fstab_file")" || return 1; fi
}

purge_owned_swap() {
  local owned swaps fstab_owned
  owned="$(jq -r '.swap.created_by_script' "$STATE_FILE")" || return 1
  case "$owned" in
    true) ;;
    false)
      if [ -e "$SWAP_FILE" ] || [ -L "$SWAP_FILE" ]; then
        error 'swap 路径存在但没有持久所有权；保留文件与事务，不能自动删除。'
        return 1
      fi
      return 0 ;;
    *) return 1 ;;
  esac
  [ "$(state_get '.swap.path')" = "$SWAP_FILE" ] || return 1
  fstab_owned="$(jq -r '
    if (.swap | has("fstab_entry_created")) then
      .swap.fstab_entry_created | if type == "boolean" then . else error("invalid fstab ownership") end
    else false end
  ' "$STATE_FILE")" || return 1
  case "$fstab_owned" in true | false) ;; *) return 1 ;; esac
  swaps="$(swapon --show=NAME --noheadings)" || { error '无法查询活动 swap；拒绝删除。'; return 1; }
  if [ ! -e "$SWAP_FILE" ]; then
    [ ! -L "$SWAP_FILE" ] || return 1
    if awk '{$1=$1;print}' <<<"$swaps" | grep -Fx -- "$SWAP_FILE" >/dev/null; then return 1; fi
    if [ "$fstab_owned" = true ]; then
      remove_fstab_swap_line || return 1
    fi
    if external_sysctl_active; then external_sysctl_python sync "$(dirname "$SWAP_FILE")" || return 1; fi
    return 0
  fi
  [ -f "$SWAP_FILE" ] && [ ! -L "$SWAP_FILE" ] || return 1
  [ "$(stat -c '%d' "$SWAP_FILE")" = "$(state_get '.swap.device')" ] || return 1
  [ "$(stat -c '%i' "$SWAP_FILE")" = "$(state_get '.swap.inode')" ] || return 1
  if awk '{$1=$1;print}' <<<"$swaps" | grep -Fx -- "$SWAP_FILE" >/dev/null; then
    swapoff "$SWAP_FILE" || return 1
  fi
  if [ "$fstab_owned" = true ]; then
    remove_fstab_swap_line || return 1
  fi
  rm -f -- "$SWAP_FILE" || return 1
  if external_sysctl_active; then external_sysctl_python sync "$(dirname "$SWAP_FILE")" || return 1; fi
}

cleanup_uninitialized_owned_swap() {
  # 只有已持久登记身份的空文件可自动清理；已初始化 swap 保持既有保留契约。
  jq -e '.swap.created_by_script == true and .swap.active == false and .swap.fstab_entry_created == false' \
    "$STATE_FILE" >/dev/null || return 0
  { [ ! -e "$SWAP_FILE" ] && [ ! -L "$SWAP_FILE" ]; } ||
    { [ -f "$SWAP_FILE" ] && [ ! -L "$SWAP_FILE" ] && [ ! -s "$SWAP_FILE" ]; } || return 0
  local swaps references
  swaps="$(swapon --show=NAME --noheadings)" || return 1
  if awk '{$1=$1;print}' <<<"$swaps" | grep -Fx -- "$SWAP_FILE" >/dev/null; then
    error '登记的未初始化 swap 被实际激活；保留现场。'; return 1
  fi
  references="$(awk -v path="$SWAP_FILE" '
    /^[[:space:]]*#/ {next}
    {sub(/[[:space:]]+#.*/, "")}
    $1 == path || $2 == path {print "referenced"}
  ' "$FSTAB_FILE")" || return 1
  [ -z "$references" ] || { error '未初始化 swap 存在 fstab 引用；保留现场。'; return 1; }
  purge_owned_swap
}

sysctl_defined_elsewhere() {
  local key="$1" file
  shopt -s nullglob
  for file in /etc/sysctl.conf /etc/sysctl.d/*.conf /run/sysctl.d/*.conf /usr/local/lib/sysctl.d/*.conf /usr/lib/sysctl.d/*.conf; do
    [ "$file" = "$SYSCTL_FILE" ] && continue
    [ -f "$file" ] || continue
    if [ "$(sysctl_declaration_count "$key" "$file")" -gt 0 ]; then shopt -u nullglob; return 0; fi
  done
  shopt -u nullglob
  return 1
}

provider_sysctl_key_was_transferred() {
  local key="$1"
  jq -e --arg key "$key" '
    .provider_sysctl_transfer.required == true and
    any(.provider_sysctl_transfer.keys[]; .key == $key)
  ' "$STATE_FILE" >/dev/null 2>&1
}

original_sysctl_vectors_are_complete() {
  # 旧快照可能只保存三元组首项；写入单值会被内核接受但不能恢复后两项。
  jq -e '.original_sysctls | all(."net.ipv4.tcp_rmem", ."net.ipv4.tcp_wmem";
    type == "string" and test("^[0-9]+[\\t ]+[0-9]+[\\t ]+[0-9]+$"))' "$STATE_FILE" >/dev/null || {
    error '原始 TCP buffer 三元组不完整；保留状态并停止回滚，不能猜测缺失的原始值。'
    return 1
  }
}

restore_original_sysctls() {
  local key value failures=0
  if external_sysctl_active; then external_sysctl_python guard "$STATE_FILE" || return 1; fi
  for key in "${PROFILE_SYSCTL_KEYS[@]}"; do
    if ! external_sysctl_active && ! provider_sysctl_key_was_transferred "$key" && sysctl_defined_elsewhere "$key"; then
      continue
    fi
    value="$(jq -r --arg key "$key" '.original_sysctls[$key] // empty' "$STATE_FILE")"
    [ -n "$value" ] || continue
    if ! sysctl -q -w "${key}=${value}"; then
      error "回滚步骤失败：无法恢复 sysctl ${key}。"
      failures=$((failures + 1))
    fi
  done
  [ "$failures" -eq 0 ]
}

project_managed_files_exist() {
  local path
  for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
    if [ -e "$path" ] || [ -L "$path" ]; then return 0; fi
  done
  return 1
}

qdisc_snapshot_file_is_valid() {
  [ -f "$QDISC_STATE_FILE" ] && [ ! -L "$QDISC_STATE_FILE" ] || return 1
  [ "$(stat -c '%u' "$QDISC_STATE_FILE" 2>/dev/null || true)" = '0' ] || return 1
  [ -s "$QDISC_STATE_FILE" ] || return 1
  jq -e -s '
    length == 1 and
    (.[0] | type == "array" and length > 0) and
    all(.[0][];
      (.interface | type == "string") and (.interface | length > 0) and
      (.qdiscs | type == "array") and (.qdiscs | length > 0) and
      ([.qdiscs[] | select(.root == true)] | length == 1))
  ' "$QDISC_STATE_FILE" >/dev/null 2>&1
}

qdisc_snapshot_semantically_matches_current() {
  QDISC_MATCH_REASON=''
  qdisc_snapshot_file_is_valid || { QDISC_MATCH_REASON="快照缺失、为空、所有权异常或结构无效：${QDISC_STATE_FILE}"; return 1; }
  local count i iface saved current filter
  # jq variables must remain literal until jq evaluates this filter.
  # shellcheck disable=SC2016
  filter='
    . as $qdiscs |
    ([ $qdiscs[] | select(.root == true and .kind == "mq") ][0].handle // "") as $mq_handle |
    ($mq_handle | rtrimstr(":") | ascii_downcase) as $mq_major |
    map(
      ((.parent // "") as $parent |
       ($parent | ascii_downcase) as $parent_lower |
       if $parent == "" or $mq_handle == "" then $parent
       elif ($mq_major == "0" and ($parent_lower | test("^(:|0:)[0-9a-f]+$"))) then
         "mq-queue:" + ($parent_lower | sub("^(:|0:)"; ""))
       elif ($mq_major != "0" and ($parent_lower | startswith($mq_major + ":")) and
             (($parent_lower | ltrimstr($mq_major + ":")) | test("^[0-9a-f]+$"))) then
         "mq-queue:" + ($parent_lower | ltrimstr($mq_major + ":"))
       else $parent end) as $canonical_parent |
      {base:{kind,parent:$canonical_parent,root:(.root // false),options:((.options // {}) | del(.target,.interval,.ce_threshold))},handle:(.handle // ""),times:{target:(.options.target // null),interval:(.options.interval // null),ce_threshold:(.options.ce_threshold // null)}}
    ) | sort_by([.base.root,.base.parent,.base.kind])
  '
  count="$(jq 'length' "$QDISC_STATE_FILE")"
  for ((i=0; i<count; i++)); do
    iface="$(jq -r ".[$i].interface" "$QDISC_STATE_FILE")"
    saved="$(jq -cS ".[$i].qdiscs | ${filter}" "$QDISC_STATE_FILE")" || {
      QDISC_MATCH_REASON="无法解析 ${iface} 的原始快照"; return 1;
    }
    current="$(tc -j qdisc show dev "$iface" | jq -cS "$filter")" || {
      QDISC_MATCH_REASON="无法读取 ${iface} 的当前 qdisc"; return 1;
    }
    if ! jq -en --argjson saved "$saved" --argjson current "$current" '
      def close_time($a; $b):
        ($a == $b) or
        (($a | type) == "number" and ($b | type) == "number" and
         (($a - $b) >= -1 and ($a - $b) <= 1));
      def handle_matches($saved_handle; $current_handle):
        ($saved_handle == "" or $saved_handle == "0:" or
         $saved_handle == $current_handle);
      ($saved | length) == ($current | length) and
      all(range(0; $saved | length);
        $saved[.].base == $current[.].base and
        handle_matches($saved[.].handle; $current[.].handle) and
        close_time($saved[.].times.target; $current[.].times.target) and
        close_time($saved[.].times.interval; $current[.].times.interval) and
        close_time($saved[.].times.ce_threshold; $current[.].times.ce_threshold))
    ' >/dev/null; then
      QDISC_MATCH_REASON="${iface} 语义不一致：saved=${saved} current=${current}"
      return 1
    fi
  done
}

qdisc_snapshot_matches_current() {
  QDISC_MATCH_REASON=''
  local expected_hash actual_hash
  expected_hash="$(state_get '.qdisc.sha256')" || { QDISC_MATCH_REASON='状态中缺少 qdisc.sha256'; return 1; }
  actual_hash="$(sha256sum "$QDISC_STATE_FILE" 2>/dev/null | awk '{print $1}')"
  if [ -z "$expected_hash" ] || [ "$actual_hash" != "$expected_hash" ]; then
    QDISC_MATCH_REASON="快照哈希不匹配：expected=${expected_hash:-missing} actual=${actual_hash:-missing}"
    return 1
  fi
  qdisc_snapshot_semantically_matches_current
}

provider_sysctl_transfer_matches_original() {
  state_get '.provider_sysctl_transfer.required' | grep -qx true || return 0
  local source expected actual
  source="$(state_get '.provider_sysctl_transfer.source_path')"
  expected="$(state_get '.provider_sysctl_transfer.original_sha256')"
  [ -f "$source" ] && [ ! -L "$source" ] || return 1
  actual="$(sha256sum "$source" 2>/dev/null | awk '{print $1}')"
  [ "$actual" = "$expected" ]
}

provider_sysctl_transfer_is_restorable() {
  state_get '.provider_sysctl_transfer.required' | grep -qx true || return 0
  local phase source backup original_hash backup_hash transferred_hash current_hash
  phase="$(state_get '.provider_sysctl_transfer.state')"
  source="$(state_get '.provider_sysctl_transfer.source_path')"
  backup="$(state_get '.provider_sysctl_transfer.backup_path')"
  original_hash="$(state_get '.provider_sysctl_transfer.original_sha256')"
  backup_hash="$(jq -r '.provider_sysctl_transfer.backup_sha256 // empty' "$STATE_FILE")"
  transferred_hash="$(jq -r '.provider_sysctl_transfer.transferred_sha256 // empty' "$STATE_FILE")"
  [ -f "$source" ] && [ ! -L "$source" ] || return 1
  current_hash="$(sha256sum "$source" 2>/dev/null | awk '{print $1}')"
  [ "$current_hash" = "$original_hash" ] && return 0
  case "$phase" in PLANNED | TRANSFERRED) ;; *) return 1 ;; esac
  [ -n "$transferred_hash" ] && [ "$current_hash" = "$transferred_hash" ] || return 1
  [ -f "$backup" ] && [ ! -L "$backup" ] && [ "$(stat -c '%u' "$backup" 2>/dev/null || true)" = '0' ] || return 1
  [ -n "$backup_hash" ] && [ "$backup_hash" = "$original_hash" ] || return 1
  [ "$(sha256sum "$backup" 2>/dev/null | awk '{print $1}')" = "$original_hash" ]
}

restore_provider_sysctl_ownership() {
  state_get '.provider_sysctl_transfer.required' | grep -qx true || return 0
  local phase source backup original_hash backup_hash transferred_hash current_hash uid gid mode tmp
  phase="$(state_get '.provider_sysctl_transfer.state')"
  source="$(state_get '.provider_sysctl_transfer.source_path')"
  backup="$(state_get '.provider_sysctl_transfer.backup_path')"
  original_hash="$(state_get '.provider_sysctl_transfer.original_sha256')"
  backup_hash="$(jq -r '.provider_sysctl_transfer.backup_sha256 // empty' "$STATE_FILE")"
  transferred_hash="$(jq -r '.provider_sysctl_transfer.transferred_sha256 // empty' "$STATE_FILE")"
  uid="$(state_get '.provider_sysctl_transfer.original_uid')"
  gid="$(state_get '.provider_sysctl_transfer.original_gid')"
  mode="$(state_get '.provider_sysctl_transfer.original_mode')"
  [ -f "$source" ] && [ ! -L "$source" ] || { error "无法恢复厂商 sysctl：源文件缺失或类型异常：${source}"; return 1; }
  current_hash="$(sha256sum "$source" | awk '{print $1}')" || return 1

  if [ "$current_hash" = "$original_hash" ]; then
    set_provider_sysctl_transfer_state 'RESTORED' "$backup_hash" "$transferred_hash"
    return $?
  fi
  case "$phase" in
    PLANNED | TRANSFERRED)
      [ -n "$transferred_hash" ] && [ "$current_hash" = "$transferred_hash" ] || {
        error "${source} 在 apply 后发生外部修改；为避免覆盖管理员变更，拒绝恢复。"
        return 1
      }
      ;;
    *)
      error "厂商 sysctl 迁移状态 ${phase} 与当前文件不一致，拒绝恢复。"
      return 1
      ;;
  esac
  [ -f "$backup" ] && [ ! -L "$backup" ] && [ "$(stat -c '%u' "$backup" 2>/dev/null || true)" = '0' ] || {
    error "厂商 sysctl 原始备份缺失或所有权异常：${backup}"; return 1; }
  [ "$(sha256sum "$backup" | awk '{print $1}')" = "$original_hash" ] || {
    error '厂商 sysctl 原始备份哈希不匹配。'; return 1; }
  [ "$backup_hash" = "$original_hash" ] || { error '状态中的厂商 sysctl 备份哈希不匹配。'; return 1; }

  tmp="$(mktemp "${source}.proxy-vps.restore.XXXXXX")" || return 1
  if ! cp -- "$backup" "$tmp" || ! chmod "$mode" "$tmp" || ! chown "${uid}:${gid}" "$tmp" || ! mv -f -- "$tmp" "$source"; then
    rm -f -- "$tmp"
    return 1
  fi
  [ "$(sha256sum "$source" | awk '{print $1}')" = "$original_hash" ] || {
    error '厂商 sysctl 恢复后哈希不匹配。'; return 1; }
  set_provider_sysctl_transfer_state 'RESTORED' "$backup_hash" "$transferred_hash" || return 1
  info "已恢复厂商原始 sysctl 文件：${source}。"
}

original_sysctls_match_current() {
  local key expected actual
  for key in "${PROFILE_SYSCTL_KEYS[@]}"; do
    if ! external_sysctl_active && ! provider_sysctl_key_was_transferred "$key" && sysctl_defined_elsewhere "$key"; then
      continue
    fi
    expected="$(jq -r --arg key "$key" '.original_sysctls[$key] // empty' "$STATE_FILE")"
    [ -n "$expected" ] || continue
    actual="$(sysctl -n "$key" 2>/dev/null || true)"
    [ "$(normalize_sysctl_value "$actual")" = "$(normalize_sysctl_value "$expected")" ] || return 1
  done
}

ensure_fq_service_stopped() {
  local attempt query_rc fields load_state active_state
  for attempt in 1 2; do
    query_rc=0
    fields="$(systemctl show -p LoadState -p ActiveState "$FQ_SERVICE_NAME" 2>/dev/null)" || query_rc=$?
    load_state="$(awk -F= '$1=="LoadState" {n++; value=$2} END {if(n!=1) exit 1; print value}' <<<"$fields")" || return 1
    active_state="$(awk -F= '$1=="ActiveState" {n++; value=$2} END {if(n!=1) exit 1; print value}' <<<"$fields")" || return 1
    case "$query_rc:$load_state:$active_state" in
      0:loaded:inactive | 0:not-found:inactive | 4:not-found:inactive) return 0 ;;
      0:loaded:active | 0:loaded:activating | 0:loaded:deactivating | 0:loaded:reloading | 0:loaded:failed)
        [ "$attempt" = 1 ] || return 1
        # unit 文件可能已在上次回滚中移除；stop 仍能停止 systemd 已加载的实例。
        systemctl stop "$FQ_SERVICE_NAME" || return 1 ;;
      *) error '无法确认 fq 服务已停止；保留恢复状态。'; return 1 ;;
    esac
  done
  return 1
}

rollback_already_restored() {
  if external_sysctl_active; then external_sysctl_python original "$STATE_FILE" || return 1; fi
  project_managed_files_exist && return 1
  [ ! -e "$SWAP_FILE" ] && [ ! -L "$SWAP_FILE" ] || return 1
  jq -e '.swap.created_by_script == false' "$STATE_FILE" >/dev/null || return 1
  provider_sysctl_transfer_matches_original || return 1
  qdisc_snapshot_matches_current || return 1
  original_sysctls_match_current
}

recover_empty_legacy_state() {
  [ "$ALLOW_EMPTY_STATE_RECOVERY" = '1' ] ||
    die "$EXIT_CONFLICT" 'recover 只用于已确认的 rc.2 首次系统写入前空状态；确认历史证据后设置 ALLOW_EMPTY_STATE_RECOVERY=1。'
  state_exists || die "$EXIT_CONFLICT" '没有需要恢复的 state.json。'
  [ ! -e "${STATE_DIR}/external-sysctl.original" ] && [ ! -L "${STATE_DIR}/external-sysctl.original" ] ||
    die "$EXIT_CONFLICT" '存在新接管原件，不能使用旧空状态恢复；请保留原位置和材料，人工核对接管责任。'
  state_file_is_valid && die "$EXIT_CONFLICT" 'state.json 有效；请使用 rollback，不得使用 recover。'
  if [ ! -d "$STATE_DIR" ] || [ -L "$STATE_DIR" ] ||
    [ "$(stat -c '%u' "$STATE_DIR" 2>/dev/null || true)" != '0' ]; then
    die "$EXIT_CONFLICT" "状态目录所有权或类型异常：${STATE_DIR}"
  fi
  if ! jq -e -s 'length == 0' "$STATE_FILE" >/dev/null 2>&1; then
    die "$EXIT_CONFLICT" 'state.json 不是空 JSON 流；拒绝把一般损坏状态当作 rc.2 遗留状态恢复。'
  fi
  project_managed_files_exist &&
    die "$EXIT_CONFLICT" '仍存在项目管理文件；无法证明 rc.2 在首次系统写入前失败。'
  if [ -e "$SWAP_FILE" ] || [ -L "$SWAP_FILE" ]; then
    die "$EXIT_CONFLICT" "检测到 ${SWAP_FILE}；空状态无法证明 swap 所有权，拒绝恢复。"
  fi
  grep -Fqx "${SWAP_FILE} none swap sw 0 0" /etc/fstab 2>/dev/null &&
    die "$EXIT_CONFLICT" "检测到 ${SWAP_FILE} 的 fstab 行；拒绝恢复。"
  if systemctl is-active --quiet "$FQ_SERVICE_NAME" 2>/dev/null; then
    die "$EXIT_CONFLICT" "${FQ_SERVICE_NAME} 仍在运行；拒绝恢复。"
  fi
  if ! qdisc_snapshot_semantically_matches_current; then
    die "$EXIT_CONFLICT" "当前 qdisc 与 rc.2 快照不一致；拒绝恢复：${QDISC_MATCH_REASON}"
  fi
  local quarantine
  quarantine="${STATE_DIR}.recovered-$(date -u +'%Y%m%dT%H%M%SZ')"
  [ ! -e "$quarantine" ] || die "$EXIT_CONFLICT" "恢复证据目录已存在：${quarantine}"
  mv -- "$STATE_DIR" "$quarantine" || die "$EXIT_CONFLICT" '无法隔离空状态目录。'
  info "已隔离 rc.2 空状态；没有删除证据：${quarantine}"
  info 'State: UNMANAGED。现在可重新执行 preflight。'
}

prepare_rollback_cleanup() {
  local tmp
  jq -e '.state == "ROLLBACK_PENDING" and .rollback_cleanup_ready == true' "$STATE_FILE" >/dev/null 2>&1 && return 0
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")" || return 1
  if ! jq --arg now "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
    '.state="ROLLBACK_PENDING" | .rollback_cleanup_ready=true | .timestamps.last_update=$now' \
    "$STATE_FILE" >"$tmp" || ! atomic_json_commit "$STATE_FILE" "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
}

remove_managed_state() {
  local path
  local -a owned_paths=()
  if [ -e "$SWAP_FILE" ] || [ -L "$SWAP_FILE" ]; then
    error 'swap 路径仍存在；不能清理事务所有权或未知结果的证据。'
    return 1
  fi
  # 清理前发现未知内容时保留现场；删除集合固定为本轮确认的普通文件。
  for path in "$STATE_DIR"/* "$STATE_DIR"/.[!.]* "$STATE_DIR"/..?*; do
    [ -e "$path" ] || [ -L "$path" ] || continue
    case "${path##*/}" in
      state.json | qdisc-original.json | provider-sysctl.conf.original | external-sysctl.original | reconfigure-state.previous.json | reconfigure-sysctl.previous.conf | reconfigure-last-failure.json)
        if [ -f "$path" ] && [ ! -L "$path" ]; then
          if external_sysctl_active; then
            [ "$(stat -c '%u:%g:%a:%h' "$path")" = '0:0:600:1' ] || {
              error "清理材料属性异常，保留：${path}"; return 1;
            }
            case "${path##*/}" in
              external-sysctl.original)
                [ "$(sha256sum "$path" | awk '{print $1}')" = "$(state_get '.external_sysctl_takeover.original_sha256')" ] || return 1 ;;
              qdisc-original.json)
                [ "$(sha256sum "$path" | awk '{print $1}')" = "$(state_get '.qdisc.sha256')" ] || return 1 ;;
              provider-sysctl.conf.original) error '新接管状态出现未归属的旧厂商备份；保留现场。'; return 1 ;;
            esac
          fi
          owned_paths+=("$path")
          continue
        fi ;;
    esac
    error "状态目录含未归属内容，已保留全部状态。请先迁出并确认账本或其他数据，再重试 rollback：${path}"
    return 1
  done
  prepare_rollback_cleanup || { error '无法记录已恢复且可清理的状态；尚未删除事务材料。'; return 1; }
  for path in "${owned_paths[@]}"; do
    [ "$path" = "$STATE_FILE" ] || rm -f -- "$path" || return 1
  done
  local durable_cleanup=0
  if external_sysctl_active; then
    durable_cleanup=1
    external_sysctl_python sync "$STATE_DIR" || return 1
  fi
  rm -f -- "$STATE_FILE" || return 1
  if [ "$durable_cleanup" -eq 1 ]; then external_sysctl_python sync "$STATE_DIR" || return 1; fi
  if ! rmdir -- "$STATE_DIR"; then
    error "系统配置已完成回滚，状态目录清理失败。事务文件可能已移除，请保全剩余内容并检查目录：${STATE_DIR}"
    return 1
  fi
  if [ "$durable_cleanup" -eq 1 ]; then external_sysctl_python sync "$(dirname "$STATE_DIR")" || return 1; fi
}

rollback_internal() {
  local force_purge="$1" path failures=0 phase child_phase
  validate_state_file || return 1
  phase="$(state_get '.state')"
  if [ "$phase" = 'RECONFIGURING' ] || jq -e '.reconfigure | type == "object"' "$STATE_FILE" >/dev/null 2>&1; then
    error '检测到未完成的带宽重配置事务；普通 rollback 不会越过该事务，请先执行 recover。'
    return 1
  fi
  if [ "$phase" = 'ROLLBACK_PENDING' ] && jq -e '.rollback_cleanup_ready == true' "$STATE_FILE" >/dev/null 2>&1; then
    remove_managed_state || return 1
    info '已确认恢复完成的清理任务已接续，管理状态已删除。'
    return 0
  fi
  if [ "$phase" = 'SWAP_RETAINED' ]; then
    if [ "$force_purge" = '1' ] || [ "$PURGE_CREATED_SWAP" = '1' ]; then
      purge_owned_swap || return 1
      remove_managed_state || return 1
      info '保留的应急 swap 已清理，管理状态已删除。'
    else
      info "系统配置已处于回滚状态；应急 swap 仍保留：${SWAP_FILE}"
    fi
    return 0
  fi
  original_sysctl_vectors_are_complete || return 1
  if external_sysctl_active; then
    if ! qdisc_snapshot_file_is_valid || [ "$(sha256sum "$QDISC_STATE_FILE" | awk '{print $1}')" != "$(state_get '.qdisc.sha256')" ]; then
      external_sysctl_python failure "$STATE_FILE" rollback || error '无法记录 DEGRADED；原状态保留。'
      return 1
    fi
    external_sysctl_python guard "$STATE_FILE" || {
      error '接管回滚前检查失败；未修改服务、队列、配置文件或内核参数。'
      external_sysctl_python failure "$STATE_FILE" rollback || error '无法记录 DEGRADED；原状态保留。'
      return 1
    }
    external_sysctl_reconcile_swap || {
      external_sysctl_python failure "$STATE_FILE" rollback || error '无法记录 DEGRADED；原状态保留。'
      return 1
    }
  fi
  case "$phase" in
    PREPARED | ROLLBACK_PENDING | DEGRADED)
      if rollback_already_restored; then
        if external_sysctl_active; then
          child_phase="$(state_get '.external_sysctl_takeover.phase')" || return 1
          external_sysctl_python restore "$STATE_FILE" || return 1
          external_sysctl_python restored "$STATE_FILE" || return 1
          for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
            [ ! -d "$(dirname "$path")" ] || external_sysctl_python sync "$(dirname "$path")" || return 1
          done
          case "$child_phase" in RESTORE_PENDING | RESTORED)
            ensure_fq_service_stopped || return 1
            systemctl daemon-reload || return 1
            systemctl try-restart systemd-journald.service >/dev/null 2>&1 || return 1 ;;
          esac
        fi
        remove_managed_state || return 1
        info "状态 ${phase} 未检测到仍生效的项目配置；已清理残留事务状态。"
        return 0
      fi
      if external_sysctl_active && [ "$(state_get '.external_sysctl_takeover.phase')" = PREPARED ]; then
        error '外部接管仍为 PREPARED，原基线已不匹配；禁止写回快照，请保留材料并检查外部变化。'
        return 1
      fi
      ;;
  esac
  for path in "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
    [ -e "$path" ] || [ -L "$path" ] || continue
    assert_owned_file "$path"
  done
  if ! provider_sysctl_transfer_is_restorable; then
    error '回滚前检查失败：厂商 sysctl 文件或备份已变化；未停止服务、未恢复 qdisc、未删除项目配置。'
    state_set_phase 'DEGRADED' || error '同时无法记录 DEGRADED；原状态文件已保留。'
    return 1
  fi
  if external_sysctl_active; then
    # 新接管必须先恢复外部原件，之后才可停服务、动队列或移除 DVT 配置。
    external_sysctl_python restore "$STATE_FILE" || {
      external_sysctl_python failure "$STATE_FILE" restore || error '无法记录 DEGRADED；原状态保留。'
      return 1
    }
    rm -f -- "$SYSCTL_FILE" || return 1
    external_sysctl_python sync "$(dirname "$SYSCTL_FILE")" || return 1
    external_sysctl_python restored "$STATE_FILE" || return 1
  else
    state_set_phase 'ROLLBACK_PENDING' || return 1
  fi
  if [ -e "$FQ_SERVICE" ]; then
    if ! systemctl disable --now "$FQ_SERVICE_NAME" >/dev/null 2>&1; then
      error "回滚步骤失败：无法停止或禁用 ${FQ_SERVICE_NAME}。"
      failures=$((failures + 1))
    fi
  fi
  if qdisc_snapshot_matches_current; then
    info '当前 qdisc 已与原始快照一致，无需重建。'
  else
    warn "当前 qdisc 与原始快照未判定为一致：${QDISC_MATCH_REASON}"
    if ! restore_qdiscs; then
      error '回滚步骤失败：无法恢复原始 qdisc。'
      failures=$((failures + 1))
    elif ! qdisc_snapshot_semantically_matches_current; then
      error "回滚步骤失败：qdisc 恢复后与原始快照不一致：${QDISC_MATCH_REASON}"
      failures=$((failures + 1))
    else
      info 'qdisc 已恢复并通过原始快照语义验证。'
    fi
  fi
  if ! restore_provider_sysctl_ownership; then
    error '回滚步骤失败：无法安全恢复厂商 sysctl 配置归属。'
    failures=$((failures + 1))
    state_set_phase 'DEGRADED' || error '同时无法记录 DEGRADED；原状态文件已保留。'
    return 1
  fi
  if ! rm -f -- "$SYSCTL_FILE" "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; then
    error '回滚步骤失败：无法删除一个或多个项目管理文件。'
    failures=$((failures + 1))
  fi
  if external_sysctl_active; then
    for path in "$JOURNAL_FILE" "$FQ_HELPER" "$FQ_SERVICE" "$XUI_DROPIN"; do
      [ ! -d "$(dirname "$path")" ] || external_sysctl_python sync "$(dirname "$path")" || failures=$((failures + 1))
    done
  fi
  rmdir -- "$XUI_DROPIN_DIR" >/dev/null 2>&1 || true
  if ! systemctl daemon-reload; then
    error '回滚步骤失败：systemctl daemon-reload。'
    failures=$((failures + 1))
  fi
  if ! external_sysctl_active && ! sysctl --system >/dev/null; then
    error '回滚步骤失败：sysctl --system；请检查上方内核参数错误。'
    failures=$((failures + 1))
  fi
  restore_original_sysctls || failures=$((failures + 1))
  if ! original_sysctls_match_current; then
    error '回滚步骤失败：sysctl 读回值与原始快照不一致。'
    failures=$((failures + 1))
  fi
  if ! systemctl try-restart systemd-journald.service >/dev/null 2>&1 && external_sysctl_active; then
    error '回滚步骤失败：systemd-journald 重启未完成。'
    failures=$((failures + 1))
  fi
  if external_sysctl_active && ! cleanup_uninitialized_owned_swap; then
    error '回滚步骤失败：无法安全清理未初始化的已登记 swap。'
    failures=$((failures + 1))
  elif [ "$force_purge" = '1' ] || [ "$PURGE_CREATED_SWAP" = '1' ]; then
    if ! purge_owned_swap; then
      error '回滚步骤失败：无法安全清理脚本创建的 swap。'
      failures=$((failures + 1))
    fi
  fi
  if [ "$failures" -ne 0 ]; then
    if external_sysctl_active; then
      external_sysctl_python failure "$STATE_FILE" rollback || error '同时无法记录 DEGRADED；原状态文件已保留。'
    else
      state_set_phase 'DEGRADED' || error '同时无法记录 DEGRADED；原状态文件已保留。'
    fi
    return 1
  fi
  if state_get '.swap.created_by_script' | grep -qx true && [ -e "$SWAP_FILE" ]; then
    state_set_phase 'SWAP_RETAINED' || return 1
    if ! external_sysctl_active; then rm -f -- "$QDISC_STATE_FILE"; fi
    info "系统配置已回滚；应急 swap 保留：${SWAP_FILE}"
  else
    remove_managed_state || return 1
    info '回滚完成，管理状态已清理。'
  fi
}

reconfigure_failure_handler() {
  local rc="$1"
  trap - EXIT ERR INT TERM
  [ "$RECONFIGURE_ACTIVE" -eq 1 ] || exit "$rc"
  error "带宽重配置中断或失败（exit=${rc}）。"
  if recover_incomplete_reconfigure 'automatic-failure' "$rc"; then
    if external_sysctl_active && [ "$(state_get '.state')" = VERIFIED ] &&
      [ "$(state_get '.network.port_speed_mbps')" = "$PORT_SPEED_MBPS" ]; then
      error '已确认当前 VERIFIED 提交。'
    else
      error '已自动恢复到重配置前的 VERIFIED 配置。'
    fi
  else
    error "自动恢复不完整；请保留 ${STATE_DIR} 并执行 status，再使用 recover 重试。"
  fi
  exit "$rc"
}

reconfigure_port_settings() {
  local requested_port old_port old_rtt old_buf old_mode target_network values_changed=false
  local takeover_reconfigure=0
  [ -n "$PORT_SPEED_MBPS_INPUT" ] ||
    die "$EXIT_USAGE" 'reconfigure 必须显式提供 PORT_SPEED_MBPS；通过总控请使用 dvt reconfigure --port <MBPS>。'
  [ -z "$BUFFER_TARGET_RTT_MS_INPUT" ] ||
    die "$EXIT_USAGE" 'reconfigure 只允许改变服务商端口带宽，不接受 BUFFER_TARGET_RTT_MS。'
  [ -z "$BUF_MAX_ENV_WAS_SET" ] ||
    die "$EXIT_USAGE" 'reconfigure 只允许改变服务商端口带宽，不接受 BUF_MAX；显式 buffer 将从现有状态保留。'
  [ "$UPDATE_PREFLIGHT" = '0' ] ||
    die "$EXIT_USAGE" 'reconfigure 不接受 UPDATE_PREFLIGHT=1；升级只读检查与带宽重配置是两个独立操作。'
  [[ "$PORT_SPEED_MBPS_INPUT" =~ ^[0-9]{1,5}$ ]] ||
    die "$EXIT_USAGE" 'PORT_SPEED_MBPS 必须是 1–10000 的整数。'
  requested_port=$((10#$PORT_SPEED_MBPS_INPUT))
  if [ "$requested_port" -lt 1 ] || [ "$requested_port" -gt 10000 ]; then
    die "$EXIT_USAGE" 'PORT_SPEED_MBPS 必须在 1–10000 之间。'
  fi

  ensure_required_tools
  check_supported_os
  check_resource_profile
  state_exists || die "$EXIT_CONFLICT" '当前主机没有本项目管理状态；请先执行 preflight/apply，而不是 reconfigure。'
  validate_state_file
  [ "$(state_get '.state')" = 'VERIFIED' ] || {
    if jq -e '.reconfigure | type == "object"' "$STATE_FILE" >/dev/null 2>&1; then
      die "$EXIT_CONFLICT" '检测到未完成的带宽重配置事务；请先执行 recover。'
    fi
    die "$EXIT_CONFLICT" "reconfigure 只接受 VERIFIED；当前状态为 $(state_get '.state')。"
  }
  reconfigure_source_state_is_valid ||
    die "$EXIT_CONFLICT" '现有 VERIFIED 状态缺少有效网络字段、sysctl 唯一所有权或当前 profile 的缓冲参数契约。'

  old_port="$(state_get '.network.port_speed_mbps')"
  old_rtt="$(state_get '.network.target_rtt_ms')"
  old_buf="$(state_get '.network.buffer_max_bytes')"
  old_mode="$(state_get '.network.buffer_mode')"

  PORT_SPEED_MBPS_INPUT="$old_port"
  BUFFER_TARGET_RTT_MS_INPUT="$old_rtt"
  if [ "$old_mode" = 'explicit' ]; then BUF_MAX_INPUT="$old_buf"; else BUF_MAX_INPUT='auto'; fi
  validate_inputs
  if [ "$PORT_SPEED_MBPS" != "$old_port" ] || [ "$BUFFER_TARGET_RTT_MS" != "$old_rtt" ] ||
    [ "$BUF_MAX" != "$old_buf" ] || [ "$BUF_MAX_MODE" != "$old_mode" ]; then
    die "$EXIT_CONFLICT" '现有状态中的自动/显式缓冲结果不符合当前 profile 推导规则；拒绝重配置。'
  fi
  verify_settings || die "$EXIT_VERIFY" '重配置前完整验证失败；没有写入任何配置。'
  sysctl_profile_matches_network "$old_port" "$old_rtt" "$old_buf" ||
    die "$EXIT_CONFLICT" '现有 sysctl 管理文件与状态中的端口、RTT 或 buffer 语义不一致；拒绝重配置。'

  if [ "$requested_port" -eq "$old_port" ]; then
    info "端口带宽已经是 ${old_port} Mbps；完整验证通过，无需写入。"
    return 0
  fi

  if [ -e "$RECONFIGURE_STATE_BACKUP" ] || [ -L "$RECONFIGURE_STATE_BACKUP" ] ||
    [ -e "$RECONFIGURE_SYSCTL_BACKUP" ] || [ -L "$RECONFIGURE_SYSCTL_BACKUP" ]; then
    cleanup_reconfigure_backups ||
      die "$EXIT_CONFLICT" '检测到无法安全清理的旧重配置备份；拒绝覆盖。'
    info '已清理上一笔成功事务遗留的固定重配置备份。'
  fi

  PORT_SPEED_MBPS_INPUT="$requested_port"
  BUFFER_TARGET_RTT_MS_INPUT="$old_rtt"
  if [ "$old_mode" = 'explicit' ]; then BUF_MAX_INPUT="$old_buf"; else BUF_MAX_INPUT='auto'; fi
  validate_inputs
  target_network="$(jq -cn --argjson port "$PORT_SPEED_MBPS" --argjson rtt "$BUFFER_TARGET_RTT_MS" \
    --argjson numerator "$BUFFER_TARGET_NUMERATOR" --argjson denominator "$BUFFER_TARGET_DENOMINATOR" \
    --argjson buf "$BUF_MAX" --arg mode "$BUF_MAX_MODE" \
    '{port_speed_mbps:$port,target_rtt_ms:$rtt,buffer_target_numerator:$numerator,
      buffer_target_denominator:$denominator,buffer_max_bytes:$buf,buffer_mode:$mode}')" ||
    die "$EXIT_CONFLICT" '无法构造带宽重配置目标状态。'
  if [ "$BUF_MAX" != "$old_buf" ]; then values_changed=true; fi

  prepare_reconfigure_backups || die "$EXIT_CONFLICT" '无法建立并校验带宽重配置备份。'
  if external_sysctl_active; then takeover_reconfigure=1; fi
  if ! begin_reconfigure_transaction "$target_network" "$values_changed"; then
    if [ "$takeover_reconfigure" -eq 1 ]; then
      # rename 后目录同步也可能失败；非零返回不能证明 RECONFIGURING 未发布。
      die "$EXIT_CONFLICT" '重配置状态提交未确认；状态与恢复备份已保留。请先检查 status，未完成事务用 recover 接续。'
    fi
    cleanup_reconfigure_backups || true
    die "$EXIT_CONFLICT" '无法原子记录 RECONFIGURING；原配置未写入。'
  fi
  RECONFIGURE_ACTIVE=1
  trap 'rc=$?; [ "$rc" -eq 0 ] || reconfigure_failure_handler "$rc"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  write_sysctl_profile || die "$EXIT_CONFLICT" '无法原子写入新的 sysctl 管理文件。'
  if [ "$values_changed" = true ]; then
    sysctl -p "$SYSCTL_FILE" >/dev/null || die "$EXIT_CONFLICT" '无法应用新的 socket buffer 参数。'
  fi
  update_reconfigure_candidate_state || die "$EXIT_CONFLICT" '无法记录带宽重配置候选状态和管理文件哈希。'
  verify_reconfigure_candidate || die "$EXIT_VERIFY" '带宽重配置候选完整验证失败。'
  finalize_reconfigure_state || die "$EXIT_CONFLICT" '候选验证通过，但无法原子提交 VERIFIED 状态。'

  RECONFIGURE_ACTIVE=0
  trap - EXIT ERR INT TERM
  cleanup_reconfigure_backups || warn '重配置已提交，但固定事务备份未能清理；下次重配置会先安全检查这些路径。'
  if [ "$values_changed" = true ]; then
    info "端口带宽已从 ${old_port} Mbps 重配置为 ${PORT_SPEED_MBPS} Mbps；socket buffer 已从 ${old_buf} 更新为 ${BUF_MAX} 字节。"
  else
    info "端口带宽已从 ${old_port} Mbps 重配置为 ${PORT_SPEED_MBPS} Mbps；有效 sysctl 值不变，未重写运行时参数。"
  fi
  info '未重建 qdisc、未修改 swap/journald/NOFILE。建议在后续维护窗口重启并再次执行 verify。'
}

apply_failure_handler() {
  local rc="$1"
  trap - EXIT ERR INT TERM
  [ "$APPLY_ACTIVE" -eq 1 ] || exit "$rc"
  error "应用中断或失败（exit=${rc}）。"
  if state_exists && rollback_internal 1; then
    error '自动回滚完成。'
  elif ! state_exists && cleanup_uncommitted_state; then
    error '事务状态尚未提交，未写入系统配置；不完整状态已清理。'
  elif [ -n "${INITIAL_STATE_STAGING_DIR:-}" ] &&
    { [ -e "$INITIAL_STATE_STAGING_DIR" ] || [ -L "$INITIAL_STATE_STAGING_DIR" ]; }; then
    error "初始事务未发布；请保留暂存材料：${INITIAL_STATE_STAGING_DIR}"
  else
    error "自动回滚不完整；请保留 ${STATE_DIR} 并执行 status。"
  fi
  exit "$rc"
}

apply_settings() {
  run_preflight apply
  if state_exists; then
    local state saved_version saved_port saved_rtt saved_buf saved_mode buffer_policy_matches=0
    state="$(state_get '.state')"
    saved_version="$(state_get '.script_version')"
    if [ "$saved_version" != "$SCRIPT_VERSION" ]; then
      die "$EXIT_CONFLICT" "已安装状态属于 ${saved_version}，当前脚本为 ${SCRIPT_VERSION}；verify 可继续只读核验，升级配置必须先 rollback。"
    fi
    saved_port="$(state_get '.network.port_speed_mbps')"; saved_rtt="$(state_get '.network.target_rtt_ms')"; saved_buf="$(state_get '.network.buffer_max_bytes')"
    saved_mode="$(state_get '.network.buffer_mode')" || die "$EXIT_CONFLICT" '无法读取已安装缓冲策略；保留状态。'
    if [ -z "$BUF_MAX_ENV_WAS_SET" ]; then
      buffer_policy_matches=1
    elif [ "$BUF_MAX_INPUT" = 'auto' ]; then
      case "$saved_mode" in auto | auto-clamped) buffer_policy_matches=1 ;; esac
    elif [ "$saved_mode" = 'explicit' ] && [ "$saved_buf" = "$BUF_MAX" ]; then
      buffer_policy_matches=1
    fi
    if [ "$saved_port" != "$PORT_SPEED_MBPS" ] || [ "$saved_rtt" != "$BUFFER_TARGET_RTT_MS" ] ||
      [ "$saved_buf" != "$BUF_MAX" ] || [ "$buffer_policy_matches" -ne 1 ]; then
      if [ "$state" = 'VERIFIED' ] && [ "$saved_port" != "$PORT_SPEED_MBPS" ] &&
        { [ -z "$BUFFER_TARGET_RTT_MS_INPUT" ] || [ "$saved_rtt" = "$BUFFER_TARGET_RTT_MS" ]; } &&
        [ "$buffer_policy_matches" -eq 1 ]; then
        die "$EXIT_CONFLICT" "仅改套餐带宽请先清除 BUFFER_TARGET_RTT_MS 和 BUF_MAX 环境变量，再执行 dvt reconfigure --port ${PORT_SPEED_MBPS}；此入口保留已安装 RTT 与缓冲策略（包括已保存的显式缓冲上限）。本次 apply 尚未写入配置。"
      fi
      die "$EXIT_CONFLICT" "已安装参数与当前参数不同：saved(port=${saved_port},rtt=${saved_rtt},buf=${saved_buf}) current(port=${PORT_SPEED_MBPS},rtt=${BUFFER_TARGET_RTT_MS},buf=${BUF_MAX})。本次 apply 尚未写入配置；若只是输入错误，请按已安装参数重试或直接执行 verify。确需改参时，请用 PURGE_CREATED_SWAP=1 执行 rollback，重启后再用新参数执行 preflight/apply。"
    fi
    if [ "$state" = 'VERIFIED' ]; then verify_settings || die "$EXIT_VERIFY" '已安装配置验证失败。'; info '配置已存在且验证通过，无需重复写入。'; return 0; fi
    die "$EXIT_CONFLICT" "存在状态 ${state}；重新应用前请先完成 rollback，保留 swap 时需显式 purge 后再 apply。"
  fi
  profile_service_units >/dev/null || die "$EXIT_USAGE" '代理服务列表无效；尚未开始写入配置。'
  if [ -n "${EXTERNAL_SYSCTL_PLAN:-}" ]; then
    [ "$DVT_SYSCTL_TAKEOVER_ACCEPT" = "$(jq -r '.sha256' <<<"$EXTERNAL_SYSCTL_PLAN")" ] ||
      die "$EXIT_CONFLICT" '缺少或过期的 --accept-sysctl-plan；请重新预检并确认准确计划。'
  fi
  APPLY_ACTIVE=1
  trap 'rc=$?; [ "$rc" -eq 0 ] || apply_failure_handler "$rc"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  write_initial_state || die "$EXIT_CONFLICT" '无法建立初始事务状态。'
  state_set_phase 'APPLYING' || die "$EXIT_CONFLICT" '无法记录 APPLYING。'
  if external_sysctl_active; then
    external_sysctl_python transfer "$STATE_FILE" || {
      external_sysctl_python failure "$STATE_FILE" transfer || error '无法记录 DEGRADED；原状态保留。'
      die "$EXIT_CONFLICT" '无法安全接管外部 sysctl。'
    }
  fi
  transfer_provider_sysctl_ownership || die "$EXIT_CONFLICT" '无法安全迁移厂商 sysctl 配置归属。'
  write_sysctl_profile || die "$EXIT_CONFLICT" '无法写入 sysctl 配置。'
  refresh_managed_files || die "$EXIT_CONFLICT" '无法记录 sysctl 文件所有权。'
  write_journal_profile || die "$EXIT_CONFLICT" '无法写入 journald 配置。'
  refresh_managed_files || die "$EXIT_CONFLICT" '无法记录 journald 文件所有权。'
  write_xui_dropin || die "$EXIT_CONFLICT" '无法预置 x-ui.service 的 LimitNOFILE drop-in。'
  refresh_managed_files || die "$EXIT_CONFLICT" '无法记录 x-ui.service drop-in 所有权。'
  write_fq_helper || die "$EXIT_CONFLICT" '无法写入或记录 fq helper。'
  apply_kernel_settings || die "$EXIT_CONFLICT" '无法应用内核或 systemd 配置。'
  create_swap_if_needed || die "$EXIT_CONFLICT" 'swap 处理失败。'
  state_set_phase 'APPLIED' || die "$EXIT_CONFLICT" '无法记录 APPLIED。'
  refresh_managed_files || die "$EXIT_CONFLICT" '无法刷新管理文件所有权。'
  if ! verify_settings; then
    die "$EXIT_VERIFY" '应用后验证失败。'
  fi
  state_set_phase 'VERIFIED' || die "$EXIT_CONFLICT" '无法记录 VERIFIED。'
  APPLY_ACTIVE=0
  trap - EXIT ERR INT TERM
  info '应用完成。建议重启后再次执行 verify。'
}

show_status() {
  ensure_required_tools
  check_supported_os
  if ! state_exists; then
    if [ -e "$STATE_DIR" ] || [ -L "$STATE_DIR" ]; then
      local remaining
      if [ -d "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] &&
        [ "$(stat -c '%u:%g:%a' "$STATE_DIR" 2>/dev/null)" = '0:0:700' ] &&
        remaining="$(find "$STATE_DIR" -mindepth 1 -print -quit)" && [ -z "$remaining" ]; then
        info 'State: CLEANUP_PENDING（残留空状态目录；使用 rollback 完成清理）'
      else
        warn 'State: INSPECTION_REQUIRED（无 state.json 但状态目录仍有内容或类型异常；请保留并检查）'
      fi
    else
      info 'State: UNMANAGED'
    fi
    return 0
  fi
  validate_state_file
  jq '{script_version,state,profile,network,reconfigure,swap,timestamps,managed_files,external_sysctl_takeover}' "$STATE_FILE"
  if external_sysctl_active; then
    case "$(state_get '.state')" in
      SWAP_RETAINED) ;;
      ROLLBACK_PENDING) jq -e '.rollback_cleanup_ready == true' "$STATE_FILE" >/dev/null || external_sysctl_python guard "$STATE_FILE" || return 1 ;;
      *) external_sysctl_python guard "$STATE_FILE" || return 1 ;;
    esac
  fi
  if [ -e "$RECONFIGURE_FAILURE_EVIDENCE" ] || [ -L "$RECONFIGURE_FAILURE_EVIDENCE" ]; then
    if [ -f "$RECONFIGURE_FAILURE_EVIDENCE" ] && [ ! -L "$RECONFIGURE_FAILURE_EVIDENCE" ] &&
      [ "$(stat -c '%u' "$RECONFIGURE_FAILURE_EVIDENCE" 2>/dev/null || true)" = '0' ] &&
      jq -e 'type == "object" and .schema_version == 1' "$RECONFIGURE_FAILURE_EVIDENCE" >/dev/null 2>&1; then
      jq '{last_reconfigure_failure:.}' "$RECONFIGURE_FAILURE_EVIDENCE"
    else
      warn "带宽重配置失败证据类型、所有权或 JSON 无效：${RECONFIGURE_FAILURE_EVIDENCE}"
    fi
  fi
  printf '[runtime] congestion_control=%s default_qdisc=%s\n' \
    "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || true)" \
    "$(sysctl -n net.core.default_qdisc 2>/dev/null || true)"
  tc qdisc show 2>/dev/null || true
  swapon --show 2>/dev/null || true
  ss -lntup 2>/dev/null || true
}

softnet_snapshot() {
  local source="${1:-/proc/net/softnet_stat}"
  local cpu=0 processed dropped squeezed
  while IFS=$' \t' read -r processed dropped squeezed _; do
    [ -n "$processed" ] || continue
    printf '%s\t%s\t%s\t%s\n' "$cpu" \
      "$((16#$processed))" "$((16#$dropped))" "$((16#$squeezed))"
    cpu=$((cpu + 1))
  done <"$source"
}

cpu_snapshot() {
  local source="${1:-/proc/stat}"
  awk '$1 == "cpu" {
    printf "user\t%s\nnice\t%s\nsystem\t%s\nidle\t%s\niowait\t%s\nirq\t%s\nsoftirq\t%s\nsteal\t%s\n", \
      $2+0, $3+0, $4+0, $5+0, $6+0, $7+0, $8+0, $9+0
    exit
  }' "$source"
}

show_cpu_delta() {
  local before="$1" after="$2" prefix="$3"
  awk -F '\t' -v prefix="$prefix" '
    NR == FNR {old[$1]=$2; next}
    {
      delta[$1]=$2-(old[$1]+0)
      total+=delta[$1]
    }
    END {
      printf "[%s] total_ticks=%d", prefix, total
      for (i=1; i<=8; i++) {
        key=(i==1 ? "user" : i==2 ? "nice" : i==3 ? "system" : i==4 ? "idle" : i==5 ? "iowait" : i==6 ? "irq" : i==7 ? "softirq" : "steal")
        pct=(total > 0 ? delta[key]*100/total : 0)
        printf " %s_ticks=%d %s_pct=%.2f", key, delta[key], key, pct
      }
      printf "\n"
    }
  ' "$before" "$after"
}

link_counter_snapshot() {
  local ifaces_file="$1" sys_class_root="${2:-/sys/class/net}" iface stat value
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    for stat in rx_bytes rx_packets rx_dropped rx_errors tx_bytes tx_packets tx_dropped tx_errors; do
      [ -r "${sys_class_root}/${iface}/statistics/${stat}" ] || continue
      IFS= read -r value <"${sys_class_root}/${iface}/statistics/${stat}" || continue
      [[ "$value" =~ ^[0-9]+$ ]] || continue
      printf '%s.%s\t%s\n' "$iface" "$stat" "$value"
    done
  done <"$ifaces_file"
}

ethtool_counter_snapshot() {
  local ifaces_file="$1" iface
  command -v ethtool >/dev/null 2>&1 || return 0
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    ethtool -S "$iface" 2>/dev/null | awk -v iface="$iface" '
      /^[[:space:]]*[A-Za-z0-9_.-]+:[[:space:]]*[0-9]+[[:space:]]*$/ {
        key=$1
        sub(/:$/, "", key)
        lower=tolower(key)
        if (lower ~ /(drop|discard|miss|error|timeout|no.?buffer|overrun)/) {
          print iface "." key "\t" $2
        }
      }
    '
  done <"$ifaces_file"
}

tcp_counter_snapshot() {
  local snmp_file="${1:-/proc/net/snmp}" netstat_file="${2:-/proc/net/netstat}"
  awk '
    FNR % 2 == 1 {
      prefix=$1
      sub(/:$/, "", prefix)
      for (i=2; i<=NF; i++) header[i]=$i
      next
    }
    {
      prefix=$1
      sub(/:$/, "", prefix)
      for (i=2; i<=NF; i++) {
        key=prefix header[i]
        if (key ~ /^(IpInDiscards|IpOutDiscards|TcpRetransSegs|TcpExtListenDrops|TcpExtListenOverflows|TcpExtTCPLostRetransmit|TcpExtTCPTimeouts|TcpExtTCPSpuriousRTOs|TcpExtTCPSynRetrans|TcpExtTCPFastOpenActive|TcpExtTCPFastOpenActiveFail|TcpExtTCPFastOpenPassive|TcpExtTCPFastOpenPassiveFail|TcpExtTCPFastOpenListenOverflow)$/) {
          print key "\t" $i
        }
      }
    }
  ' "$snmp_file" "$netstat_file" 2>/dev/null
}

show_counter_delta() {
  local before="$1" after="$2" prefix="$3"
  awk -F '\t' -v prefix="$prefix" '
    NR == FNR {old[$1]=$2; next}
    {delta=$2-(old[$1]+0); printf "[%s] %s=%d\n", prefix, $1, delta}
  ' "$before" "$after"
}

counter_delta_json() {
  local before="$1" after="$2"
  awk -F '\t' '
    function valid_row(key, value) {
      return key != "" && value ~ /^[0-9]+$/
    }
    FILENAME == ARGV[1] {
      if (!valid_row($1, $2) || ($1 in old)) exit 40
      old[$1]=$2
      old_count++
      next
    }
    {
      if (!valid_row($1, $2) || ($1 in seen_after)) exit 41
      if (!($1 in old)) exit 42
      seen_after[$1]=1
      after_count++
      delta=$2-old[$1]
      if (delta < 0) exit 43
      output[after_count]=$1 "\t" delta
    }
    END {
      if (old_count == 0 || after_count == 0 || old_count != after_count) exit 44
      for (key in old) if (!(key in seen_after)) exit 45
      for (i=1; i<=after_count; i++) print output[i]
    }
  ' "$before" "$after" |
    jq -Rn '[inputs | split("\t") | {key:.[0],value:(.[1] | tonumber)}] | from_entries'
}

link_total_delta() {
  local before="$1" after="$2" suffix="$3"
  local delta_json
  delta_json="$(counter_delta_json "$before" "$after")" || return "$EXIT_VERIFY"
  jq -er --arg suffix "$suffix" '
    [. | to_entries[] | select(.key | endswith($suffix)) | .value] |
    if length > 0 then add else error("required link counters are missing") end
  ' <<<"$delta_json"
}

qdisc_counter_snapshot() {
  local ifaces_file="$1" iface
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    tc -s -d qdisc show dev "$iface" 2>/dev/null |
      awk -v iface="$iface" '
        /^qdisc / {
          kind=$2
          handle=$3
          scope="other"
          parent=""
          for (header_index=4; header_index<=NF; header_index++) {
            if ($header_index == "root") scope="root"
            else if ($header_index == "parent" &&
                     ($(header_index+1) ~ /^:[0-9a-fA-F]+$/ ||
                      $(header_index+1) ~ /^[0-9a-fA-F]+:[0-9a-fA-F]+$/) &&
                     kind != "ingress" && kind != "clsact") {
              scope="leaf"
              parent=$(header_index+1)
            }
          }
          key=iface "." scope "." kind "." handle
          # mq 的多个叶子可以共用 handle 0:；保留 parent 区分计数身份及拓扑变化。
          if (scope == "leaf") key=key "." parent
          active=1
          next
        }
        active && /^[[:space:]]*Sent / {
          line=$0
          gsub(/[(),]/, "", line)
          count=split(line, field, /[[:space:]]+/)
          bytes=packets=dropped=overlimits=requeues=""
          for (i=1; i<=count; i++) {
            if (field[i] == "Sent") bytes=field[i+1]
            else if (field[i] == "bytes") packets=field[i+1]
            else if (field[i] == "dropped") dropped=field[i+1]
            else if (field[i] == "overlimits") overlimits=field[i+1]
            else if (field[i] == "requeues") requeues=field[i+1]
          }
          if (bytes !~ /^[0-9]+$/ || packets !~ /^[0-9]+$/ || dropped !~ /^[0-9]+$/ ||
              overlimits !~ /^[0-9]+$/ || requeues !~ /^[0-9]+$/) exit 46
          print key ".bytes\t" bytes
          print key ".packets\t" packets
          print key ".dropped\t" dropped
          print key ".overlimits\t" overlimits
          print key ".requeues\t" requeues
          active=0
          emitted++
        }
        END {if (emitted == 0) exit 47}
      ' || return 1
  done <"$ifaces_file"
}

benchmark_known_payload_bytes() {
  local directory="$1" file
  for file in "${directory}/upload.iperf3.json" "${directory}/download.iperf3.json"; do
    [ -f "$file" ] || continue
    jq -er '.end.sum_sent.bytes | select(type == "number" and . >= 0 and floor == .)' "$file" 2>/dev/null || true
  done | awk '{total += $1} END {printf "%.0f\n", total}'
}

build_benchmark_phase_summary() {
  local label="$1" reverse="$2" tmp_dir="$3"
  local iperf_json="${tmp_dir}/${label}.iperf3.json"
  local output_tmp="${tmp_dir}/${label}.summary.json.tmp"
  local output="${tmp_dir}/${label}.summary.json"
  local tcp_delta link_delta qdisc_delta tx_bytes rx_bytes
  tcp_delta="$(counter_delta_json "${tmp_dir}/${label}.tcp.before" "${tmp_dir}/${label}.tcp.after")" || return "$EXIT_VERIFY"
  link_delta="$(counter_delta_json "${tmp_dir}/${label}.link.before" "${tmp_dir}/${label}.link.after")" || return "$EXIT_VERIFY"
  qdisc_delta="$(counter_delta_json "${tmp_dir}/${label}.qdisc.before" "${tmp_dir}/${label}.qdisc.after")" || return "$EXIT_VERIFY"
  tx_bytes="$(link_total_delta "${tmp_dir}/${label}.link.before" "${tmp_dir}/${label}.link.after" '.tx_bytes')" || return "$EXIT_VERIFY"
  rx_bytes="$(link_total_delta "${tmp_dir}/${label}.link.before" "${tmp_dir}/${label}.link.after" '.rx_bytes')" || return "$EXIT_VERIFY"

  jq -e --arg phase_label "$label" --argjson reverse "$reverse" \
    --argjson expected_seconds "$BENCHMARK_SECONDS_RESOLVED" \
    --argjson tcp_delta "$tcp_delta" --argjson link_delta "$link_delta" \
    --argjson qdisc_delta "$qdisc_delta" --argjson host_tx_bytes "$tx_bytes" \
    --argjson host_rx_bytes "$rx_bytes" '
      def metric_total($entries; $suffix):
        [$entries[] | select(.key | endswith($suffix)) | .value] |
        if length > 0 then add else error("qdisc metric is missing: " + $suffix) end;
      def totals($entries):
        (metric_total($entries; ".bytes")) as $bytes |
        (metric_total($entries; ".packets")) as $packets |
        (metric_total($entries; ".dropped")) as $dropped |
        (metric_total($entries; ".overlimits")) as $overlimits |
        (metric_total($entries; ".requeues")) as $requeues |
        {
          bytes_delta:$bytes,
          packets_delta:$packets,
          dropped_delta:$dropped,
          overlimits_delta:$overlimits,
          requeues_delta:$requeues,
          dropped_per_gib:(if $bytes > 0 then ($dropped * 1073741824 / $bytes) else null end),
          overlimits_per_gib:(if $bytes > 0 then ($overlimits * 1073741824 / $bytes) else null end)
        };
      def qdisc_interfaces($entries; $scope; $kind):
        [$entries[] |
          select(.key | contains("." + $scope + "." + $kind + ".")) |
          (.key | split("." + $scope + "." + $kind + ".")[0])] | unique;
      def absolute: if . < 0 then -. else . end;
      def relative_error($reported; $computed):
        (($reported - $computed) | absolute) /
        ([$reported, $computed] | map(absolute) | max);
      (.end.sum_sent // null) as $sent |
      (.end.sum_received // null) as $received |
      ($qdisc_delta | to_entries | map(select(.key | contains(".root.")))) as $qdisc_root_entries |
      ($qdisc_delta | to_entries | map(select(.key | contains(".leaf.")))) as $qdisc_leaf_entries |
      ($qdisc_root_entries | length > 0) as $has_root |
      ($qdisc_leaf_entries | length > 0) as $has_leaf |
      ($qdisc_root_entries | any(.key | contains(".root.mq."))) as $root_is_mq |
      ($qdisc_root_entries | any(.key | contains(".root.htb."))) as $root_is_htb |
      (qdisc_interfaces($qdisc_root_entries; "root"; "htb")) as $htb_root_interfaces |
      (qdisc_interfaces($qdisc_leaf_entries; "leaf"; "fq")) as $fq_leaf_interfaces |
      (all($htb_root_interfaces[]; . as $iface | $fq_leaf_interfaces | index($iface) != null)) as $htb_fq_leaf_complete |
      if (.error? != null) then
        error("iperf3 JSON reports an error")
      elif ($sent | type) != "object" or ($received | type) != "object" then
        error("iperf3 JSON lacks end.sum_sent or end.sum_received")
      elif ($sent.bytes | type) != "number" or $sent.bytes <= 0 or
           ($sent.bits_per_second | type) != "number" or $sent.bits_per_second < 0 or
           ($sent.retransmits | type) != "number" or $sent.retransmits < 0 or
           ($sent.seconds | type) != "number" or $sent.seconds <= 0 or
           ($received.bytes | type) != "number" or $received.bytes <= 0 or
           ($received.bits_per_second | type) != "number" or $received.bits_per_second < 0 or
           ($received.seconds | type) != "number" or $received.seconds <= 0 then
        error("iperf3 JSON contains missing, non-numeric or invalid summary fields")
      elif ($has_root | not) then
        error("root qdisc counters are missing")
      elif $root_is_mq and ($has_leaf | not) then
        error("mq root exists but managed leaf qdisc counters are missing")
      elif $root_is_htb and (($has_leaf | not) or ($htb_fq_leaf_complete | not)) then
        error("htb root exists but its expected fq leaf qdisc counters are missing")
      else
        ($sent.bytes * 8 / $sent.seconds) as $sent_computed_bps |
        ($received.bytes * 8 / $received.seconds) as $received_computed_bps |
        (relative_error($sent.bits_per_second; $sent_computed_bps)) as $sent_bps_error |
        (relative_error($received.bits_per_second; $received_computed_bps)) as $received_bps_error |
        ([0.25, ($expected_seconds * 0.05)] | max) as $duration_tolerance |
        ([1048576, ($sent.bytes * 0.01)] | max) as $receiver_bytes_tolerance |
        ([
          if (($sent.seconds - $expected_seconds) | absolute) > $duration_tolerance
          then "sender-duration-mismatch" else empty end,
          if (($received.seconds - $expected_seconds) | absolute) > $duration_tolerance
          then "receiver-duration-mismatch" else empty end,
          if (($sent.seconds - $received.seconds) | absolute) > $duration_tolerance
          then "sender-receiver-window-mismatch" else empty end,
          if $sent_bps_error > 0.01 then "sender-bps-arithmetic-mismatch" else empty end,
          if $received_bps_error > 0.01 then "receiver-bps-arithmetic-mismatch" else empty end,
          if $received.bytes > ($sent.bytes + $receiver_bytes_tolerance)
          then "receiver-bytes-exceed-sender-tolerance" else empty end
        ]) as $measurement_issues |
        (totals($qdisc_root_entries)) as $root_totals |
        (if $has_leaf then totals($qdisc_leaf_entries) else null end) as $leaf_totals |
        (($root_totals.dropped_delta > 0) or
         ($root_totals.requeues_delta > 0) or
         ($leaf_totals != null and
          (($leaf_totals.dropped_delta > 0) or ($leaf_totals.requeues_delta > 0)))) as $qdisc_anomaly |
        {
          schema_version:3,
          direction:$phase_label,
          reverse:($reverse == 1),
          measurement_window:{
            status:(if ($measurement_issues | length) == 0 then "VALID" else "INVALID_MEASUREMENT_WINDOW" end),
            valid:(($measurement_issues | length) == 0),
            expected_seconds:$expected_seconds,
            duration_tolerance_seconds:$duration_tolerance,
            bitrate_relative_error_tolerance:0.01,
            receiver_bytes_tolerance:$receiver_bytes_tolerance,
            issues:$measurement_issues
          },
          sender:{
            bytes:$sent.bytes,
            seconds:$sent.seconds,
            bits_per_second:$sent.bits_per_second,
            computed_bits_per_second:$sent_computed_bps,
            bits_per_second_relative_error:$sent_bps_error,
            mbps:($sent.bits_per_second/1000000),
            retransmits:$sent.retransmits,
            retransmits_per_gib:($sent.retransmits * 1073741824 / $sent.bytes)
          },
          receiver:{
            bytes:$received.bytes,
            seconds:$received.seconds,
            bits_per_second:$received.bits_per_second,
            computed_bits_per_second:$received_computed_bps,
            bits_per_second_relative_error:$received_bps_error,
            mbps:($received.bits_per_second/1000000)
          },
          host:{tx_bytes_delta:$host_tx_bytes,rx_bytes_delta:$host_rx_bytes,tcp_delta:$tcp_delta,link_delta:$link_delta},
          qdisc_delta:$qdisc_delta,
          qdisc_coverage:{
            aggregation_source:(if $root_is_mq then "leaf" else "root" end),
            topology:(if $root_is_htb then "htb-fq" elif $root_is_mq then "mq-leaves" else "root-only" end),
            has_root:$has_root,has_leaf:$has_leaf,root_is_mq:$root_is_mq,root_is_htb:$root_is_htb,
            htb_root_interfaces:$htb_root_interfaces,fq_leaf_interfaces:$fq_leaf_interfaces,
            htb_fq_leaf_complete:$htb_fq_leaf_complete
          },
          qdisc_root_totals:$root_totals,
          qdisc_leaf_totals:$leaf_totals,
          qdisc_active_totals:(if $root_is_mq then totals($qdisc_leaf_entries) else totals($qdisc_root_entries) end),
          qdisc_health:{
            status:(if $qdisc_anomaly then "LOCAL_QUEUE_ANOMALY" else "NO_LOCAL_QUEUE_DROP_OR_REQUEUE" end),
            any_drop_or_requeue:$qdisc_anomaly,
            root:{dropped_delta:$root_totals.dropped_delta,requeues_delta:$root_totals.requeues_delta},
            leaf:(if $leaf_totals == null then null else
              {dropped_delta:$leaf_totals.dropped_delta,requeues_delta:$leaf_totals.requeues_delta} end)
          },
          interpretation:{
            iperf_sender_retransmits:"sender-side iperf3 statistic for this direction",
            host_tcp_delta:"host-wide counters; may include unrelated traffic",
            qdisc_active_totals:"leaf counters are used for mq traffic totals; otherwise root counters are used; root and leaf bytes are never added",
            qdisc_health:"root and leaf drops/requeues are checked independently; local qdisc health does not describe downstream or remote-path loss"
          }
        }
      end
    ' "$iperf_json" >"$output_tmp" || { rm -f -- "$output_tmp"; return "$EXIT_VERIFY"; }
  chmod 0600 "$output_tmp" || { rm -f -- "$output_tmp"; return "$EXIT_VERIFY"; }
  mv -f -- "$output_tmp" "$output" || return "$EXIT_VERIFY"
  printf '[benchmark-%s-summary] sender_mbps=%s sender_retransmits=%s sender_retransmits_per_gib=%s host_tcp_retrans_delta=%s host_tx_bytes_delta=%s qdisc_root_drop_delta=%s qdisc_leaf_drop_delta=%s qdisc_health=%s qdisc_source=%s\n' \
    "$label" \
    "$(jq -r '.sender.mbps // "null"' "$output")" \
    "$(jq -r '.sender.retransmits // "null"' "$output")" \
    "$(jq -r '.sender.retransmits_per_gib // "null"' "$output")" \
    "$(jq -r '.host.tcp_delta.TcpRetransSegs // "null"' "$output")" \
    "$(jq -r '.host.tx_bytes_delta' "$output")" \
    "$(jq -r '.qdisc_root_totals.dropped_delta' "$output")" \
    "$(jq -r '.qdisc_leaf_totals.dropped_delta // "null"' "$output")" \
    "$(jq -r '.qdisc_health.status' "$output")" \
    "$(jq -r '.qdisc_coverage.aggregation_source' "$output")"
}

show_softnet_delta() {
  local before="$1" after="$2"
  awk -F '\t' '
    NR == FNR {processed[$1]=$2; dropped[$1]=$3; squeezed[$1]=$4; next}
    {
      printf "[softnet-delta] cpu=%s processed=%d dropped=%d time_squeeze=%d\n",
        $1, $2-(processed[$1]+0), $3-(dropped[$1]+0), $4-(squeezed[$1]+0)
    }
  ' "$before" "$after"
}

show_proxy_process_evidence() {
  local phase="$1" unit active main_pid role pid fd_count row
  local -a pids=()
  while IFS= read -r unit; do
    [ -n "$unit" ] || continue
    [ "$(systemctl show -p LoadState --value "$unit" 2>/dev/null || true)" = 'loaded' ] || continue
    active="$(systemctl show -p ActiveState --value "$unit" 2>/dev/null || true)"
    main_pid="$(systemctl show -p MainPID --value "$unit" 2>/dev/null || true)"
    printf '[process-%s] unit=%s active=%s main_pid=%s\n' "$phase" "$unit" "${active:-unknown}" "${main_pid:-0}"
    [[ "$main_pid" =~ ^[1-9][0-9]*$ ]] || continue
    for role in main child; do
      if [ "$role" = 'main' ]; then
        pids=("$main_pid")
      else
        mapfile -t pids < <(pgrep -P "$main_pid" 2>/dev/null || true)
      fi
      for pid in "${pids[@]}"; do
        [ -r "/proc/${pid}/stat" ] || continue
        fd_count="$({ find "/proc/${pid}/fd" -mindepth 1 -maxdepth 1 2>/dev/null || true; } | wc -l)"
        row="$({ ps -p "$pid" -o pid=,ppid=,etimes=,time=,rss=,nlwp=,comm= 2>/dev/null || true; } | awk '{$1=$1; print; exit}')"
        [ -n "$row" ] || continue
        printf '[process-%s] unit=%s role=%s fd_count=%s ps=%s\n' "$phase" "$unit" "$role" "$fd_count" "$row"
      done
    done
  done < <(profile_service_units)
}

show_queue_cpu_evidence() {
  local iface="$1" queue file value
  for queue in "/sys/class/net/${iface}/queues"/rx-*; do
    [ -d "$queue" ] || continue
    printf '[queue] %s/%s' "$iface" "${queue##*/}"
    for file in rps_cpus rps_flow_cnt; do
      if [ -r "${queue}/${file}" ]; then
        IFS= read -r value <"${queue}/${file}" || value='unreadable'
        printf ' %s=%s' "$file" "$value"
      fi
    done
    printf '\n'
  done
  for queue in "/sys/class/net/${iface}/queues"/tx-*; do
    [ -d "$queue" ] || continue
    printf '[queue] %s/%s' "$iface" "${queue##*/}"
    for file in xps_cpus xps_rxqs; do
      if [ -r "${queue}/${file}" ]; then
        IFS= read -r value <"${queue}/${file}" || value='unreadable'
        printf ' %s=%s' "$file" "$value"
      fi
    done
    printf '\n'
  done
  awk -v iface="$iface" 'index($0, iface) {print "[interrupt] " $0}' /proc/interrupts 2>/dev/null || true
}

show_xray_socket_options() {
  local config='/usr/local/x-ui/bin/config.json' tfo keep_idle keep_interval
  printf '[xray] source=default-generated-path active_config=unverified\n'
  if [ ! -r "$config" ]; then
    printf '[xray] generated_config=%s status=not-readable-or-not-installed\n' "$config"
    return 0
  fi
  if ! jq -e 'type == "object"' "$config" >/dev/null 2>&1; then
    printf '[xray] generated_config=%s status=invalid-json\n' "$config"
    return 0
  fi
  tfo="$(jq -r '[.. | objects | select(has("tcpFastOpen")) | .tcpFastOpen] | unique | map(tostring) | join(",")' "$config")"
  keep_idle="$(jq -r '[.. | objects | select(has("tcpKeepAliveIdle")) | .tcpKeepAliveIdle] | unique | map(tostring) | join(",")' "$config")"
  keep_interval="$(jq -r '[.. | objects | select(has("tcpKeepAliveInterval")) | .tcpKeepAliveInterval] | unique | map(tostring) | join(",")' "$config")"
  if [ -n "$tfo" ]; then
    printf '[xray] tcpFastOpen=%s source=generated-config\n' "$tfo"
  else
    printf '[xray] tcpFastOpen=not-explicit; kernel net.ipv4.tcp_fastopen alone does not prove Xray listener TFO\n'
  fi
  printf '[xray] tcpKeepAliveIdle=%s tcpKeepAliveInterval=%s source=generated-config\n' \
    "${keep_idle:-not-explicit}" "${keep_interval:-not-explicit}"
}

show_readonly_tcp_settings() {
  local window_scaling moderate_rcvbuf slow_start_after_idle mtu_probing limit_output_bytes notsent_lowat

  window_scaling="$(sysctl -n net.ipv4.tcp_window_scaling 2>/dev/null || true)"
  moderate_rcvbuf="$(sysctl -n net.ipv4.tcp_moderate_rcvbuf 2>/dev/null || true)"
  slow_start_after_idle="$(sysctl -n net.ipv4.tcp_slow_start_after_idle 2>/dev/null || true)"
  mtu_probing="$(sysctl -n net.ipv4.tcp_mtu_probing 2>/dev/null || true)"
  limit_output_bytes="$(sysctl -n net.ipv4.tcp_limit_output_bytes 2>/dev/null || true)"
  notsent_lowat="$(sysctl -n net.ipv4.tcp_notsent_lowat 2>/dev/null || true)"

  printf '[tcp-readonly] window_scaling=%s moderate_rcvbuf=%s slow_start_after_idle=%s mtu_probing=%s limit_output_bytes=%s notsent_lowat=%s\n' \
    "$window_scaling" "$moderate_rcvbuf" "$slow_start_after_idle" "$mtu_probing" "$limit_output_bytes" "$notsent_lowat"

  if [ "$window_scaling" != '1' ]; then
    if [ -n "$window_scaling" ]; then
      warn "只读诊断：net.ipv4.tcp_window_scaling 当前值为 ${window_scaling}，预期值为 1；该键不受本项目管理，脚本不会自动修改。"
    else
      warn '只读诊断：无法确认 net.ipv4.tcp_window_scaling 当前值，预期值为 1；该键不受本项目管理，脚本不会自动修改。'
    fi
  fi
  if [ "$moderate_rcvbuf" != '1' ]; then
    if [ -n "$moderate_rcvbuf" ]; then
      warn "只读诊断：net.ipv4.tcp_moderate_rcvbuf 当前值为 ${moderate_rcvbuf}，预期值为 1；该键不受本项目管理，脚本不会自动修改。"
    else
      warn '只读诊断：无法确认 net.ipv4.tcp_moderate_rcvbuf 当前值，预期值为 1；该键不受本项目管理，脚本不会自动修改。'
    fi
  fi
}

show_diagnostics() {
  local diagnostic_state='UNMANAGED' iface tmp_dir
  ensure_required_tools
  check_supported_os
  if ! report_sysctl_conflicts; then
    warn '只读诊断发现重复 sysctl 配置归属；请先按文件归属合并或移除，再执行 verify/apply。'
  fi
  [[ "$DIAG_INTERVAL_SECONDS" =~ ^[0-9]{1,2}$ ]] ||
    die "$EXIT_USAGE" 'DIAG_INTERVAL_SECONDS 必须是 1–60 的整数。'
  DIAG_INTERVAL_SECONDS=$((10#$DIAG_INTERVAL_SECONDS))
  if [ "$DIAG_INTERVAL_SECONDS" -lt 1 ] || [ "$DIAG_INTERVAL_SECONDS" -gt 60 ]; then
    die "$EXIT_USAGE" 'DIAG_INTERVAL_SECONDS 必须在 1–60 之间。'
  fi
  is_bool "$DIAG_INCLUDE_SOCKET_DETAILS" ||
    die "$EXIT_USAGE" 'DIAG_INCLUDE_SOCKET_DETAILS 只能为 0 或 1。'
  umask 077
  tmp_dir="$(mktemp -d)" || die "$EXIT_UNSUPPORTED" '无法创建诊断临时目录。'
  trap 'rm -rf -- "$tmp_dir"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  default_route_ifaces >"${tmp_dir}/ifaces"
  softnet_snapshot '/proc/net/softnet_stat' >"${tmp_dir}/softnet.before"
  tcp_counter_snapshot '/proc/net/snmp' '/proc/net/netstat' >"${tmp_dir}/tcp.before"
  cpu_snapshot '/proc/stat' >"${tmp_dir}/cpu.before"
  link_counter_snapshot "${tmp_dir}/ifaces" >"${tmp_dir}/link.before"
  ethtool_counter_snapshot "${tmp_dir}/ifaces" >"${tmp_dir}/ethtool.before"
  if [ -e "$STATE_FILE" ] || [ -L "$STATE_FILE" ]; then
    diagnostic_state="$(jq -er '.state | select(type == "string")' "$STATE_FILE" 2>/dev/null || printf 'INVALID')"
  fi
  info '只读诊断：不会修改 sysctl、qdisc、systemd、swap 或代理服务。'
  printf '[system] version=%s profile=%s kernel=%s arch=%s cpu=%s memory_mib=%s\n' \
    "$SCRIPT_VERSION" "$PROFILE_ID" "$(uname -r)" "$(uname -m)" "$(nproc)" "$(memory_mib)"
  printf '[system] root_fs=%s state=%s\n' \
    "$(findmnt -n -o FSTYPE / 2>/dev/null || true)" \
    "$diagnostic_state"
  printf '[network] congestion_control=%s available_cc=%s default_qdisc=%s\n' \
    "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || true)" \
    "$(sysctl -n net.ipv4.tcp_available_congestion_control 2>/dev/null || true)" \
    "$(sysctl -n net.core.default_qdisc 2>/dev/null || true)"
  show_readonly_tcp_settings
  ip -br address show 2>/dev/null || true
  ip -4 route show default 2>/dev/null || true
  ip -6 route show default 2>/dev/null || true
  detect_policy_routing
  show_policy_routing_evidence
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    printf '[interface] %s rx_queues=%s tx_queues=%s\n' "$iface" \
      "$(find "/sys/class/net/${iface}/queues" -maxdepth 1 -type d -name 'rx-*' 2>/dev/null | wc -l)" \
      "$(find "/sys/class/net/${iface}/queues" -maxdepth 1 -type d -name 'tx-*' 2>/dev/null | wc -l)"
    ip -s link show dev "$iface" 2>/dev/null || true
    printf '[qdisc-before] interface=%s\n' "$iface"
    tc -s -d qdisc show dev "$iface" 2>/dev/null || true
    show_queue_cpu_evidence "$iface"
    if command -v ethtool >/dev/null 2>&1; then
      ethtool -k "$iface" 2>/dev/null | grep -E '^(receive-hashing|tcp-segmentation-offload|generic-segmentation-offload|generic-receive-offload):' || true
      ethtool -S "$iface" 2>/dev/null |
        grep -Ei 'drop|discard|miss|error|timeout|no.?buffer|overrun' || true
    fi
  done <"${tmp_dir}/ifaces"
  show_xray_socket_options
  show_proxy_process_evidence before
  ss -s 2>/dev/null || true
  if [ "$DIAG_INCLUDE_SOCKET_DETAILS" = '1' ]; then
    ss -tinp 2>/dev/null || true
  fi
  info "开始 ${DIAG_INTERVAL_SECONDS} 秒增量采样；期间可复现实际 VLESS + REALITY + TCP 负载。"
  sleep "$DIAG_INTERVAL_SECONDS"
  softnet_snapshot '/proc/net/softnet_stat' >"${tmp_dir}/softnet.after"
  tcp_counter_snapshot '/proc/net/snmp' '/proc/net/netstat' >"${tmp_dir}/tcp.after"
  cpu_snapshot '/proc/stat' >"${tmp_dir}/cpu.after"
  link_counter_snapshot "${tmp_dir}/ifaces" >"${tmp_dir}/link.after"
  ethtool_counter_snapshot "${tmp_dir}/ifaces" >"${tmp_dir}/ethtool.after"
  show_counter_delta "${tmp_dir}/tcp.before" "${tmp_dir}/tcp.after" 'tcp-delta'
  show_softnet_delta "${tmp_dir}/softnet.before" "${tmp_dir}/softnet.after"
  show_cpu_delta "${tmp_dir}/cpu.before" "${tmp_dir}/cpu.after" 'cpu-delta'
  show_counter_delta "${tmp_dir}/link.before" "${tmp_dir}/link.after" 'link-delta'
  show_counter_delta "${tmp_dir}/ethtool.before" "${tmp_dir}/ethtool.after" 'ethtool-delta'
  show_proxy_process_evidence after
  ip -4 route show default 2>/dev/null || true
  ip -6 route show default 2>/dev/null || true
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    printf '[qdisc-after] interface=%s\n' "$iface"
    tc -s -d qdisc show dev "$iface" 2>/dev/null || true
  done <"${tmp_dir}/ifaces"
  swapon --show 2>/dev/null || true
  rm -rf -- "$tmp_dir"
  trap - EXIT INT TERM
  info '诊断完成；增量计数是采样证据，不单独证明端到端业务性能。'
}

benchmark_reap_active_child() {
  local pid="${BENCHMARK_ACTIVE_CHILD_PID:-}" pgid="${BENCHMARK_ACTIVE_CHILD_PGID:-}" target='' attempt
  [ -n "$pid" ] || return 0
  if [[ "$pgid" =~ ^[0-9]+$ ]] && [ "$pgid" -gt 1 ] && [ "$pgid" = "$pid" ]; then
    if kill -0 -- "-${pgid}" 2>/dev/null; then
      target="-${pgid}"
    fi
  fi
  if [ -z "$target" ] && [[ "$pid" =~ ^[0-9]+$ ]] && [ "$pid" -gt 1 ] && kill -0 "$pid" 2>/dev/null; then
    target="$pid"
  fi
  if [ -n "$target" ]; then
    kill -TERM -- "$target" 2>/dev/null || true
    attempt=0
    while [ "$attempt" -lt "$BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS" ]; do
      kill -0 -- "$target" 2>/dev/null || break
      sleep 1
      attempt=$((attempt + 1))
    done
    if kill -0 -- "$target" 2>/dev/null; then
      kill -KILL -- "$target" 2>/dev/null || true
    fi
  fi
  wait "$pid" 2>/dev/null || true
  BENCHMARK_ACTIVE_CHILD_PID=''
  BENCHMARK_ACTIVE_CHILD_PGID=''
  return 0
}

benchmark_handle_signal() {
  local signal_name="$1" exit_code="$2"
  benchmark_failure_stage="signal-${signal_name}"
  benchmark_reap_active_child
  exit "$exit_code"
}

run_iperf3_with_timeout() {
  local output_file="$1"
  shift
  local rc=0 started_at="$SECONDS" elapsed=0
  BENCHMARK_ACTIVE_CHILD_PID=''
  BENCHMARK_ACTIVE_CHILD_PGID=''
  setsid timeout --foreground --signal=TERM \
    --kill-after="${BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS}s" \
    "${BENCHMARK_PHASE_TIMEOUT_RESOLVED}s" iperf3 "$@" >"$output_file" &
  BENCHMARK_ACTIVE_CHILD_PID=$!
  BENCHMARK_ACTIVE_CHILD_PGID="$BENCHMARK_ACTIVE_CHILD_PID"
  if wait "$BENCHMARK_ACTIVE_CHILD_PID"; then
    rc=0
  else
    rc=$?
  fi
  elapsed=$((SECONDS - started_at))
  if [ "$rc" -eq 0 ]; then
    BENCHMARK_ACTIVE_CHILD_PID=''
    BENCHMARK_ACTIVE_CHILD_PGID=''
  else
    benchmark_reap_active_child
  fi
  case "$rc" in
    124)
      warn "iperf3 超过 ${BENCHMARK_PHASE_TIMEOUT_RESOLVED} 秒硬上限；已终止隔离进程组并保留失败证据。"
      ;;
    137)
      if [ "$elapsed" -ge "$BENCHMARK_PHASE_TIMEOUT_RESOLVED" ]; then
        warn "iperf3 超过 ${BENCHMARK_PHASE_TIMEOUT_RESOLVED} 秒硬上限且 TERM 后仍未退出；已升级到 KILL、回收进程组并保留失败证据。"
      else
        warn 'iperf3 在硬上限前返回 137；进程可能收到外部 SIGKILL，已回收进程组并保留失败证据。'
      fi
      ;;
  esac
  return "$rc"
}

run_benchmark_phase() {
  local label="$1" reverse="$2" tmp_dir="$3" ifaces_file="$4"
  local current_rc=0 iface
  local -a rate_args=()
  if declare -p BENCHMARK_RATE_ARGS >/dev/null 2>&1; then
    rate_args=("${BENCHMARK_RATE_ARGS[@]}")
  fi
  softnet_snapshot '/proc/net/softnet_stat' >"${tmp_dir}/${label}.softnet.before" || return "$EXIT_VERIFY"
  tcp_counter_snapshot '/proc/net/snmp' '/proc/net/netstat' >"${tmp_dir}/${label}.tcp.before" || return "$EXIT_VERIFY"
  cpu_snapshot '/proc/stat' >"${tmp_dir}/${label}.cpu.before" || return "$EXIT_VERIFY"
  link_counter_snapshot "$ifaces_file" >"${tmp_dir}/${label}.link.before" || return "$EXIT_VERIFY"
  qdisc_counter_snapshot "$ifaces_file" >"${tmp_dir}/${label}.qdisc.before" || return "$EXIT_VERIFY"
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    printf '[benchmark-%s-qdisc-before] interface=%s\n' "$label" "$iface"
    tc -s -d qdisc show dev "$iface" 2>/dev/null | tee -a "${tmp_dir}/${label}.qdisc.raw.before" || true
  done <"$ifaces_file"

  if [ "$reverse" = '1' ]; then
    if run_iperf3_with_timeout "${tmp_dir}/${label}.iperf3.json" \
      --client "$BENCHMARK_HOST_RESOLVED" --port "$BENCHMARK_PORT_RESOLVED" \
      --time "$BENCHMARK_SECONDS_RESOLVED" --omit "$BENCHMARK_OMIT_RESOLVED" \
      --parallel "$BENCHMARK_PARALLEL_RESOLVED" "${BENCHMARK_FAMILY_ARGS[@]}" \
      "${rate_args[@]}" --reverse --json; then
      current_rc=0
    else
      current_rc=$?
    fi
  else
    if run_iperf3_with_timeout "${tmp_dir}/${label}.iperf3.json" \
      --client "$BENCHMARK_HOST_RESOLVED" --port "$BENCHMARK_PORT_RESOLVED" \
      --time "$BENCHMARK_SECONDS_RESOLVED" --omit "$BENCHMARK_OMIT_RESOLVED" \
      --parallel "$BENCHMARK_PARALLEL_RESOLVED" "${BENCHMARK_FAMILY_ARGS[@]}" \
      "${rate_args[@]}" --json; then
      current_rc=0
    else
      current_rc=$?
    fi
  fi
  cat "${tmp_dir}/${label}.iperf3.json" 2>/dev/null || true

  softnet_snapshot '/proc/net/softnet_stat' >"${tmp_dir}/${label}.softnet.after" || current_rc="$EXIT_VERIFY"
  tcp_counter_snapshot '/proc/net/snmp' '/proc/net/netstat' >"${tmp_dir}/${label}.tcp.after" || current_rc="$EXIT_VERIFY"
  cpu_snapshot '/proc/stat' >"${tmp_dir}/${label}.cpu.after" || current_rc="$EXIT_VERIFY"
  link_counter_snapshot "$ifaces_file" >"${tmp_dir}/${label}.link.after" || current_rc="$EXIT_VERIFY"
  qdisc_counter_snapshot "$ifaces_file" >"${tmp_dir}/${label}.qdisc.after" || current_rc="$EXIT_VERIFY"
  show_counter_delta "${tmp_dir}/${label}.tcp.before" "${tmp_dir}/${label}.tcp.after" "benchmark-${label}-tcp-delta" || current_rc="$EXIT_VERIFY"
  show_softnet_delta "${tmp_dir}/${label}.softnet.before" "${tmp_dir}/${label}.softnet.after" |
    sed "s/^\[softnet-delta\]/[benchmark-${label}-softnet-delta]/" || current_rc="$EXIT_VERIFY"
  show_cpu_delta "${tmp_dir}/${label}.cpu.before" "${tmp_dir}/${label}.cpu.after" "benchmark-${label}-cpu-delta" || current_rc="$EXIT_VERIFY"
  show_counter_delta "${tmp_dir}/${label}.link.before" "${tmp_dir}/${label}.link.after" "benchmark-${label}-link-delta" || current_rc="$EXIT_VERIFY"
  while IFS= read -r iface; do
    [ -n "$iface" ] || continue
    printf '[benchmark-%s-qdisc-after] interface=%s\n' "$label" "$iface"
    tc -s -d qdisc show dev "$iface" 2>/dev/null | tee -a "${tmp_dir}/${label}.qdisc.raw.after" || true
  done <"$ifaces_file"
  if [ "$current_rc" -eq 0 ]; then
    build_benchmark_phase_summary "$label" "$reverse" "$tmp_dir" || current_rc="$EXIT_VERIFY"
  fi
  return "$current_rc"
}

benchmark_traffic_estimate_json() {
  local cap_mbps="$1" cap_source="$2" seconds="$3" omit="$4" direction="$5"
  local direction_count per_direction_seconds total_seconds upper_bound_bytes reservation_bytes
  local phase_timeout="${6:-$((seconds + omit + 15))}" parallel="${7:-1}"
  case "$direction" in
    upload | download) direction_count=1 ;;
    both) direction_count=2 ;;
    *) return 1 ;;
  esac
  per_direction_seconds=$((seconds + omit))
  total_seconds=$((per_direction_seconds * direction_count))
  if [ -z "$cap_mbps" ]; then
    jq -nc \
      --arg source unavailable \
      --argjson direction_count "$direction_count" \
      --argjson per_direction_seconds "$per_direction_seconds" \
      --argjson total_seconds "$total_seconds" \
      '{available:false,cap_mbps:null,cap_source:$source,
        direction_count:$direction_count,per_direction_seconds:$per_direction_seconds,
        total_seconds:$total_seconds,payload_upper_bound_bytes:null,reservation_bytes:null,
        protocol_overhead_included:false}'
    return
  fi
  [[ "$cap_mbps" =~ ^[0-9]+$ ]] || return 1
  upper_bound_bytes=$((cap_mbps * 125000 * total_seconds))
  # 软件节拍预算覆盖整个硬超时及 TERM→KILL 宽限，并为每流留一个发送余量。
  reservation_bytes=$(((cap_mbps * 125000 * (phase_timeout + ${BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS:-5}) + parallel * 1048576) * direction_count))
  jq -nc \
    --argjson cap_mbps "$cap_mbps" \
    --arg source "$cap_source" \
    --argjson direction_count "$direction_count" \
    --argjson per_direction_seconds "$per_direction_seconds" \
    --argjson total_seconds "$total_seconds" \
    --argjson upper_bound_bytes "$upper_bound_bytes" \
    --argjson reservation_bytes "$reservation_bytes" \
    '{available:true,cap_mbps:$cap_mbps,cap_source:$source,
      direction_count:$direction_count,per_direction_seconds:$per_direction_seconds,
      total_seconds:$total_seconds,payload_upper_bound_bytes:$upper_bound_bytes,reservation_bytes:$reservation_bytes,
      payload_upper_bound_mib:($upper_bound_bytes/1048576),
      payload_upper_bound_gib:($upper_bound_bytes/1073741824),
      protocol_overhead_included:false}'
}

benchmark_settle_on_exit() {
  [ "$budget_reserved" -eq 1 ] || return 0
  actual_payload="$(benchmark_known_payload_bytes "$tmp_dir")" || { warn '无法读取中断测量的已知流量；reservation 保持占用。'; return 0; }
  if bash "$budget_tool" fail --ledger "$budget_ledger" --reservation-id "$budget_reservation" \
    --known-bytes "$actual_payload" >/dev/null 2>&1; then
    budget_reserved=0
  else
    warn 'benchmark 中断且预算保守结算失败；reservation 保持占用。'
  fi
  return 0
}

run_network_benchmark() {
  local host="${BENCHMARK_HOST:-}" port="${BENCHMARK_PORT:-5201}"
  local seconds="${BENCHMARK_SECONDS:-10}" parallel="${BENCHMARK_PARALLEL:-1}"
  local omit="${BENCHMARK_OMIT_SECONDS:-3}" family="${BENCHMARK_IP_FAMILY:-auto}"
  local direction="${BENCHMARK_DIRECTION:-both}" run_id="${BENCHMARK_RUN_ID:-}" output_dir="${BENCHMARK_OUTPUT_DIR:-}"
  local cap_input="${BENCHMARK_RATE_CAP_MBPS:-}" cap_mbps='' cap_source='unavailable' traffic_estimate
  local enforce_rate_cap="${BENCHMARK_ENFORCE_RATE_CAP:-1}" rate_cap_enforced=false rate_cap_per_stream_bps=0
  local phase_timeout="${BENCHMARK_PHASE_TIMEOUT_SECONDS:-}" phase_timeout_default=0
  local tmp_dir rc=0 current_rc=0 persistent_output=0 result_tmp manifest_sha result_sha trap_rc=0
  local benchmark_failure_stage='initialization'
  local script_hash state_phase state_network iperf_version boot_id
  local budget_bypass="${DVT_TRAFFIC_BUDGET_BYPASS:-0}" budget_tool="${DVT_TRAFFIC_BUDGET_TOOL:-}"
  local budget_ledger="${DVT_TRAFFIC_LEDGER:-}" budget_window="${DVT_TRAFFIC_WINDOW_ID:-}"
  local budget_bytes="${DVT_TRAFFIC_BUDGET_BYTES:-}" budget_reservation="benchmark-${run_id:-pending}"
  local budget_reserved=0 planned_payload=0 actual_payload=0 budget_commit_action budget_bytes_option
  ensure_required_tools
  check_supported_os
  command -v iperf3 >/dev/null 2>&1 ||
    die "$EXIT_UNSUPPORTED" 'benchmark 需要已安装 iperf3；脚本不会自动安装软件包。'
  if ! command -v setsid >/dev/null 2>&1 || ! command -v timeout >/dev/null 2>&1; then
    die "$EXIT_UNSUPPORTED" 'benchmark 需要 util-linux setsid 和 GNU coreutils timeout。'
  fi
  [ -n "$host" ] || die "$EXIT_USAGE" 'benchmark 必须显式设置 BENCHMARK_HOST。'
  [[ "$host" =~ ^[A-Za-z0-9][A-Za-z0-9._:%-]*$ ]] ||
    die "$EXIT_USAGE" 'BENCHMARK_HOST 含不支持的字符。'
  [[ "$port" =~ ^[0-9]{1,5}$ ]] || die "$EXIT_USAGE" 'BENCHMARK_PORT 必须是 1–65535 的整数。'
  port=$((10#$port))
  if [ "$port" -lt 1 ] || [ "$port" -gt 65535 ]; then
    die "$EXIT_USAGE" 'BENCHMARK_PORT 必须在 1–65535 之间。'
  fi
  [[ "$seconds" =~ ^[0-9]{1,3}$ ]] || die "$EXIT_USAGE" 'BENCHMARK_SECONDS 必须是 5–120 的整数。'
  seconds=$((10#$seconds))
  if [ "$seconds" -lt 5 ] || [ "$seconds" -gt 120 ]; then
    die "$EXIT_USAGE" 'BENCHMARK_SECONDS 必须在 5–120 之间。'
  fi
  [[ "$parallel" =~ ^[0-9]$ ]] || die "$EXIT_USAGE" 'BENCHMARK_PARALLEL 必须是 1–4 的整数。'
  parallel=$((10#$parallel))
  if [ "$parallel" -lt 1 ] || [ "$parallel" -gt 4 ]; then
    die "$EXIT_USAGE" 'BENCHMARK_PARALLEL 必须在 1–4 之间。'
  fi
  [[ "$omit" =~ ^[0-9]{1,2}$ ]] || die "$EXIT_USAGE" 'BENCHMARK_OMIT_SECONDS 必须是 0–10 的整数。'
  omit=$((10#$omit))
  if [ "$omit" -lt 0 ] || [ "$omit" -gt 10 ]; then
    die "$EXIT_USAGE" 'BENCHMARK_OMIT_SECONDS 必须在 0–10 之间。'
  fi
  phase_timeout_default=$((seconds + omit + 15))
  if [ -z "$phase_timeout" ]; then
    phase_timeout="$phase_timeout_default"
  else
    [[ "$phase_timeout" =~ ^[0-9]{1,3}$ ]] ||
      die "$EXIT_USAGE" 'BENCHMARK_PHASE_TIMEOUT_SECONDS 必须是 1–300 的整数。'
    phase_timeout=$((10#$phase_timeout))
    [ "$phase_timeout" -ge 1 ] && [ "$phase_timeout" -le 300 ] ||
      die "$EXIT_USAGE" 'BENCHMARK_PHASE_TIMEOUT_SECONDS 必须在 1–300 之间。'
  fi
  BENCHMARK_FAMILY_ARGS=()
  case "$family" in
    auto) ;;
    4) BENCHMARK_FAMILY_ARGS=(--version4) ;;
    6) BENCHMARK_FAMILY_ARGS=(--version6) ;;
    *) die "$EXIT_USAGE" 'BENCHMARK_IP_FAMILY 只能为 auto、4 或 6。' ;;
  esac
  case "$direction" in upload | download | both) ;; *) die "$EXIT_USAGE" 'BENCHMARK_DIRECTION 只能为 upload、download 或 both。' ;; esac
  is_bool "$enforce_rate_cap" ||
    die "$EXIT_USAGE" 'BENCHMARK_ENFORCE_RATE_CAP 只能为 0 或 1。'
  if [ -n "$cap_input" ]; then
    [[ "$cap_input" =~ ^[0-9]{1,6}$ ]] ||
      die "$EXIT_USAGE" 'BENCHMARK_RATE_CAP_MBPS 必须是 1–100000 的整数。'
    cap_mbps=$((10#$cap_input))
    [ "$cap_mbps" -ge 1 ] && [ "$cap_mbps" -le 100000 ] ||
      die "$EXIT_USAGE" 'BENCHMARK_RATE_CAP_MBPS 必须在 1–100000 之间。'
    cap_source='explicit'
  fi
  [ "$enforce_rate_cap" = 1 ] ||
    die "$EXIT_USAGE" '有预算的 benchmark 必须启用 BENCHMARK_ENFORCE_RATE_CAP=1。'
  state_phase='UNMANAGED'
  state_network='{}'
  if [ -e "$STATE_FILE" ] || [ -L "$STATE_FILE" ]; then
    if state_file_is_valid; then
      state_phase="$(jq -r '.state' "$STATE_FILE")"
      state_network="$(jq -c '.network' "$STATE_FILE")"
      if [ -z "$cap_mbps" ]; then
        cap_mbps="$(jq -r 'if (.network.port_speed_mbps | type) == "number" and (.network.port_speed_mbps | floor) == .network.port_speed_mbps and .network.port_speed_mbps >= 1 and .network.port_speed_mbps <= 100000 then .network.port_speed_mbps else empty end' "$STATE_FILE")"
        [ -z "$cap_mbps" ] || cap_source='managed-state'
      fi
    else
      state_phase='INVALID'
    fi
  fi
  [ -n "$cap_mbps" ] ||
    die "$EXIT_USAGE" 'benchmark 需要显式 rate cap 或合法管理状态中的带宽。'
  rate_cap_per_stream_bps=$((cap_mbps * 1000000 / parallel))
  BENCHMARK_RATE_ARGS=(--bitrate "$rate_cap_per_stream_bps")
  rate_cap_enforced=true
  traffic_estimate="$(benchmark_traffic_estimate_json "$cap_mbps" "$cap_source" "$seconds" "$omit" "$direction" "$phase_timeout" "$parallel")" ||
    die "$EXIT_VERIFY" '无法计算 benchmark 流量估算。'
  if [ -n "$output_dir" ]; then
    [[ "$output_dir" = /* ]] || die "$EXIT_USAGE" 'BENCHMARK_OUTPUT_DIR 必须是绝对路径。'
    [ ! -e "$output_dir" ] && [ ! -L "$output_dir" ] ||
      die "$EXIT_CONFLICT" "BENCHMARK_OUTPUT_DIR 已存在，拒绝覆盖：${output_dir}"
    [ -d "$(dirname "$output_dir")" ] || die "$EXIT_USAGE" 'BENCHMARK_OUTPUT_DIR 的父目录不存在。'
  fi
  if [ -z "$run_id" ]; then
    run_id="${SCRIPT_VERSION}-${PROFILE_ID}-$(date -u +%Y%m%dT%H%M%SZ)-$$"
  fi
  [[ "$run_id" =~ ^[A-Za-z0-9._:-]{1,96}$ ]] ||
    die "$EXIT_USAGE" 'BENCHMARK_RUN_ID 只能包含字母、数字、点、下划线、冒号和连字符，长度 1–96。'

  BENCHMARK_HOST_RESOLVED="$host"
  BENCHMARK_PORT_RESOLVED="$port"
  BENCHMARK_SECONDS_RESOLVED="$seconds"
  BENCHMARK_OMIT_RESOLVED="$omit"
  BENCHMARK_PARALLEL_RESOLVED="$parallel"
  BENCHMARK_PHASE_TIMEOUT_RESOLVED="$phase_timeout"

  info 'benchmark 不修改系统配置，但会向用户指定的 iperf3 服务器产生高带宽 TCP 流量。'
  info '该测试测量 VPS 到 iperf3 服务端的直连 TCP，不等同于 VLESS + REALITY + TCP 业务链路。'
  info "每个 iperf3 方向使用独立进程组，硬超时为 ${phase_timeout} 秒，超时后最多 ${BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS} 秒升级到 KILL。"
  umask 077
  if [ -n "$output_dir" ]; then
    mkdir -m 0700 -- "$output_dir" || die "$EXIT_UNSUPPORTED" '无法创建 BENCHMARK_OUTPUT_DIR。'
    tmp_dir="$output_dir"
    persistent_output=1
    printf 'status=INCOMPLETE\nstage=%s\nrun_id=%s\nutc=%s\n' \
      "$benchmark_failure_stage" "$run_id" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"${tmp_dir}/INCOMPLETE"
    trap 'trap_rc=$?; benchmark_reap_active_child; benchmark_settle_on_exit; if [ -d "$tmp_dir" ] && [ ! -f "${tmp_dir}/COMPLETED" ]; then printf "status=INCOMPLETE\nstage=%s\nrun_id=%s\nexit_code=%s\nutc=%s\n" "$benchmark_failure_stage" "$run_id" "$trap_rc" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"${tmp_dir}/INCOMPLETE.tmp" 2>/dev/null && mv -f "${tmp_dir}/INCOMPLETE.tmp" "${tmp_dir}/INCOMPLETE" 2>/dev/null || true; fi; exit "$trap_rc"' EXIT
    trap 'benchmark_handle_signal INT 130' INT
    trap 'benchmark_handle_signal TERM 143' TERM
  else
    tmp_dir="$(mktemp -d)" || die "$EXIT_UNSUPPORTED" '无法创建 benchmark 临时目录。'
    trap 'trap_rc=$?; benchmark_reap_active_child; benchmark_settle_on_exit; rm -rf -- "$tmp_dir"; exit "$trap_rc"' EXIT
    trap 'benchmark_handle_signal INT 130' INT
    trap 'benchmark_handle_signal TERM 143' TERM
  fi
  benchmark_failure_stage='metadata'
  default_route_ifaces >"${tmp_dir}/ifaces"
  script_hash="$(sha256sum "${BASH_SOURCE[0]}" | awk '{print $1}')"
  iperf_version="$(iperf3 --version 2>&1 | awk 'NR == 1 {print; exit}')"
  boot_id="$(awk 'NR == 1 {print; exit}' /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
  if jq -e '.available == true' <<<"$traffic_estimate" >/dev/null; then
    info "benchmark 有效窗口及预热的名义 payload：$(jq -r '.payload_upper_bound_bytes' <<<"$traffic_estimate") 字节 ($(jq -r '.payload_upper_bound_gib | tostring' <<<"$traffic_estimate") GiB)，依据 $(jq -r '.cap_mbps' <<<"$traffic_estimate") Mbps / $(jq -r '.total_seconds' <<<"$traffic_estimate") 秒 / cap_source=$(jq -r '.cap_source' <<<"$traffic_estimate")。"
    info '软件节拍预算另覆盖硬超时、终止宽限和每流发送余量；它不能保证物理流量绝对上界，也不含协议和重传开销。'
    info "benchmark 保守预留：$(jq -r '.reservation_bytes' <<<"$traffic_estimate") 字节。"
  else
    die "$EXIT_USAGE" '未提供 BENCHMARK_RATE_CAP_MBPS，且管理状态中没有可信 port_speed_mbps；rc.16 拒绝无法量化并保留预算的测试。'
  fi
  planned_payload="$(jq -r '.reservation_bytes' <<<"$traffic_estimate")"
  budget_reservation="benchmark-${run_id}"
  if [ "$budget_bypass" != 1 ]; then
    [ -n "$budget_tool" ] && [[ "$budget_tool" = /* ]] && [ -f "$budget_tool" ] && [ ! -L "$budget_tool" ] ||
      die "$EXIT_USAGE" 'benchmark 必须通过 DVT_TRAFFIC_BUDGET_TOOL 指定经校验的绝对路径预算工具。'
    [ -n "$budget_ledger" ] && [ -n "$budget_window" ] && [ -n "$budget_bytes" ] ||
      die "$EXIT_USAGE" 'benchmark 必须设置 DVT_TRAFFIC_LEDGER、DVT_TRAFFIC_WINDOW_ID 和 DVT_TRAFFIC_BUDGET_BYTES。'
    bash "$budget_tool" reserve --ledger "$budget_ledger" --window-id "$budget_window" \
      --budget-bytes "$budget_bytes" --tool benchmark --run-id "$run_id" \
      --reservation-id "$budget_reservation" --planned-bytes "$planned_payload" >/dev/null ||
      die "$EXIT_CONFLICT" 'benchmark 未能保留共享流量预算；没有开始网络测试。'
    budget_reserved=1
  fi
  printf '[benchmark-meta] run_id=%s utc=%s script_version=%s profile=%s script_sha256=%s boot_id=%s state=%s\n' \
    "$run_id" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$SCRIPT_VERSION" "$PROFILE_ID" "$script_hash" "${boot_id:-unknown}" "$state_phase"
  printf '[benchmark-meta] host=%s port=%s family=%s direction=%s seconds=%s omit_seconds=%s parallel=%s iperf3=%s\n' \
    "$host" "$port" "$family" "$direction" "$seconds" "$omit" "$parallel" "$iperf_version"
  printf '[benchmark-meta] phase_timeout_seconds=%s terminate_grace_seconds=%s process_group_isolated=true\n' \
    "$phase_timeout" "$BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS"
  printf '[benchmark-meta] state_network=%s congestion_control=%s default_qdisc=%s\n' \
    "$state_network" "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || true)" \
    "$(sysctl -n net.core.default_qdisc 2>/dev/null || true)"
  ip -4 route show default 2>/dev/null || true
  ip -6 route show default 2>/dev/null || true
  detect_policy_routing
  show_policy_routing_evidence 2>&1 | tee "${tmp_dir}/policy-routing.txt"
  jq -n --arg run_id "$run_id" --arg utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg script_version "$SCRIPT_VERSION" --arg profile "$PROFILE_ID" --arg script_sha256 "$script_hash" \
    --arg boot_id "${boot_id:-unknown}" --arg state "$state_phase" --argjson state_network "$state_network" \
    --arg host "$host" --argjson port "$port" --arg family "$family" --arg direction "$direction" \
    --argjson seconds "$seconds" --argjson omit_seconds "$omit" --argjson parallel "$parallel" \
    --arg iperf3 "$iperf_version" --argjson phase_timeout_seconds "$phase_timeout" \
    --argjson terminate_grace_seconds "$BENCHMARK_TIMEOUT_TERMINATE_GRACE_SECONDS" \
    --arg policy_routing_ipv4 "$POLICY_ROUTING_IPV4_STATE" --arg policy_routing_ipv6 "$POLICY_ROUTING_IPV6_STATE" \
    --argjson traffic_estimate "$traffic_estimate" \
    --argjson rate_cap_enforced "$rate_cap_enforced" --argjson rate_cap_per_stream_bps "$rate_cap_per_stream_bps" \
    --arg budget_window "$budget_window" --arg budget_reservation "$budget_reservation" --argjson budget_bypass "$budget_bypass" \
    '{schema_version:1,run_id:$run_id,utc:$utc,script_version:$script_version,profile:$profile,script_sha256:$script_sha256,boot_id:$boot_id,state:$state,state_network:$state_network,benchmark:{host:$host,port:$port,family:$family,direction:$direction,seconds:$seconds,omit_seconds:$omit_seconds,parallel:$parallel,iperf3:$iperf3,phase_timeout_seconds:$phase_timeout_seconds,terminate_grace_seconds:$terminate_grace_seconds,process_group_isolated:true,traffic_estimate:$traffic_estimate,rate_cap_enforced:$rate_cap_enforced,rate_cap_method:(if $rate_cap_enforced then "iperf3-bitrate" else null end),rate_cap_scope:(if $rate_cap_enforced then "aggregate-target-divided-across-streams" else null end),rate_cap_per_stream_bps:(if $rate_cap_enforced then $rate_cap_per_stream_bps else null end)},policy_routing:{ipv4_custom_rule_state:$policy_routing_ipv4,ipv6_custom_rule_state:$policy_routing_ipv6,evidence_file:"policy-routing.txt",interface_discovery:"conventional-default-routes-only"},traffic_budget:{parent_reserved:($budget_bypass==1),window_id:(if $budget_window=="" then null else $budget_window end),reservation_id:(if $budget_bypass==1 then null else $budget_reservation end),planned_payload_bytes:$traffic_estimate.reservation_bytes,protocol_overhead_included:false}}' \
    >"${tmp_dir}/benchmark-meta.json"
  printf '%s\n' 'null' >"${tmp_dir}/upload.summary.json"
  printf '%s\n' 'null' >"${tmp_dir}/download.summary.json"

  benchmark_failure_stage='upload-phase'
  if [ "$direction" = 'upload' ] || [ "$direction" = 'both' ]; then
    run_benchmark_phase upload 0 "$tmp_dir" "${tmp_dir}/ifaces" || current_rc=$?
    [ "$current_rc" -eq 0 ] || rc="$current_rc"
    current_rc=0
  fi
  benchmark_failure_stage='download-phase'
  if [ "$direction" = 'download' ] || [ "$direction" = 'both' ]; then
    run_benchmark_phase download 1 "$tmp_dir" "${tmp_dir}/ifaces" || current_rc=$?
    [ "$current_rc" -eq 0 ] || rc="$current_rc"
  fi

  if [ "$persistent_output" -eq 1 ]; then
    benchmark_failure_stage='evidence-manifest'
    (
      cd "$tmp_dir" || exit "$EXIT_VERIFY"
      : >SHA256SUMS.tmp
      while IFS= read -r -d '' file; do
        sha256sum "${file#./}" >>SHA256SUMS.tmp || exit "$EXIT_VERIFY"
      done < <(find . -maxdepth 1 -type f \
        ! -name SHA256SUMS ! -name SHA256SUMS.tmp \
        ! -name benchmark-result.json ! -name 'benchmark-result.json.tmp' \
        ! -name INCOMPLETE ! -name INCOMPLETE.tmp \
        ! -name COMPLETED ! -name COMPLETED.tmp -print0 | sort -z)
      [ -s SHA256SUMS.tmp ] || exit "$EXIT_VERIFY"
      chmod 0600 SHA256SUMS.tmp || exit "$EXIT_VERIFY"
      mv -f SHA256SUMS.tmp SHA256SUMS || exit "$EXIT_VERIFY"
      sha256sum -c SHA256SUMS
    ) || rc="$EXIT_VERIFY"
  fi

  benchmark_failure_stage='final-result'
  manifest_sha=''
  if [ "$persistent_output" -eq 1 ] && [ -f "${tmp_dir}/SHA256SUMS" ]; then
    manifest_sha="$(sha256sum "${tmp_dir}/SHA256SUMS" | awk '{print $1}')" || rc="$EXIT_VERIFY"
  fi
  result_tmp="${tmp_dir}/benchmark-result.json.tmp"
  jq -n --slurpfile meta "${tmp_dir}/benchmark-meta.json" \
    --slurpfile upload "${tmp_dir}/upload.summary.json" \
    --slurpfile download "${tmp_dir}/download.summary.json" \
    --argjson exit_code "$rc" --arg evidence_manifest_sha256 "$manifest_sha" \
    '{schema_version:1,metadata:$meta[0],phases:{upload:($upload[0] // null),download:($download[0] // null)},evidence_manifest_sha256:(if $evidence_manifest_sha256 == "" then null else $evidence_manifest_sha256 end),exit_code:$exit_code,status:(if $exit_code == 0 then "PASS" else "FAIL" end)}' \
    >"$result_tmp" || rc="$EXIT_VERIFY"
  if [ -s "$result_tmp" ] && jq -e 'type == "object" and .schema_version == 1 and (.status == "PASS" or .status == "FAIL")' "$result_tmp" >/dev/null 2>&1; then
    chmod 0600 "$result_tmp" || rc="$EXIT_VERIFY"
    mv -f -- "$result_tmp" "${tmp_dir}/benchmark-result.json" || rc="$EXIT_VERIFY"
  else
    rm -f -- "$result_tmp"
    rc="$EXIT_VERIFY"
  fi

  benchmark_failure_stage='budget-commit'
  if [ "$budget_reserved" -eq 1 ]; then
    if [ "$rc" -eq 0 ]; then
      actual_payload="$(jq '[.phases.upload.sender.bytes?,.phases.download.sender.bytes?] | map(select(type=="number")) | add // 0' "${tmp_dir}/benchmark-result.json")"
      budget_commit_action=commit; budget_bytes_option=--actual-bytes
      if [ "$omit" -gt 0 ]; then
        budget_commit_action=commit-unknown; budget_bytes_option=--known-bytes
      fi
      if ! bash "$budget_tool" "$budget_commit_action" --ledger "$budget_ledger" --reservation-id "$budget_reservation" "$budget_bytes_option" "$actual_payload" >/dev/null; then
        warn 'benchmark 已完成采集，但预算 actual-byte 提交失败；reservation 保持占用。'
        rc="$EXIT_VERIFY"
      else
        budget_reserved=0
      fi
    else
      actual_payload="$(benchmark_known_payload_bytes "$tmp_dir")"
      if bash "$budget_tool" fail --ledger "$budget_ledger" --reservation-id "$budget_reservation" --known-bytes "$actual_payload" >/dev/null 2>&1; then
        budget_reserved=0
      else
        warn 'benchmark 失败且预算保守结算失败；reservation 保持占用。'
      fi
    fi
  fi

  if [ "$persistent_output" -eq 1 ] && [ "$rc" -eq 0 ]; then
    benchmark_failure_stage='completion-commit'
    result_sha="$(sha256sum "${tmp_dir}/benchmark-result.json" | awk '{print $1}')" || rc="$EXIT_VERIFY"
    if [ "$rc" -eq 0 ]; then
      printf 'status=COMPLETED\nrun_id=%s\nevidence_manifest_sha256=%s\nresult_sha256=%s\nutc=%s\n' \
        "$run_id" "$manifest_sha" "$result_sha" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"${tmp_dir}/COMPLETED.tmp" || rc="$EXIT_VERIFY"
    fi
    if [ "$rc" -eq 0 ]; then
      chmod 0600 "${tmp_dir}/COMPLETED.tmp" && mv -f "${tmp_dir}/COMPLETED.tmp" "${tmp_dir}/COMPLETED" && rm -f "${tmp_dir}/INCOMPLETE" || rc="$EXIT_VERIFY"
    fi
  fi

  if [ "$rc" -ne 0 ] && [ -f "${tmp_dir}/benchmark-result.json" ]; then
    benchmark_failure_stage='failure-result'
    jq --argjson exit_code "$EXIT_VERIFY" '.exit_code=$exit_code | .status="FAIL"' \
      "${tmp_dir}/benchmark-result.json" >"${tmp_dir}/benchmark-result.json.tmp" 2>/dev/null &&
      chmod 0600 "${tmp_dir}/benchmark-result.json.tmp" &&
      mv -f "${tmp_dir}/benchmark-result.json.tmp" "${tmp_dir}/benchmark-result.json" || true
    rm -f -- "${tmp_dir}/COMPLETED" "${tmp_dir}/COMPLETED.tmp"
  fi
  if [ "$persistent_output" -eq 1 ] && [ "$rc" -ne 0 ]; then
    printf 'status=INCOMPLETE\nstage=%s\nrun_id=%s\nexit_code=%s\nutc=%s\n' \
      "$benchmark_failure_stage" "$run_id" "$rc" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"${tmp_dir}/INCOMPLETE.tmp" 2>/dev/null &&
      mv -f "${tmp_dir}/INCOMPLETE.tmp" "${tmp_dir}/INCOMPLETE" 2>/dev/null || true
  fi
  [ -f "${tmp_dir}/benchmark-result.json" ] && cat "${tmp_dir}/benchmark-result.json"
  if [ "$persistent_output" -eq 0 ]; then
    rm -rf -- "$tmp_dir"
  fi
  trap - EXIT INT TERM
  [ "$rc" -eq 0 ] || die "$EXIT_VERIFY" "iperf3 benchmark 失败，退出码：${rc}。"
  info 'benchmark 完成；请结合业务流量下的 diagnose 和客户端指标判断。'
}

usage() {
  cat <<EOF_USAGE
Usage: $0 {preflight|apply|reconfigure|verify|status|diagnose|benchmark|rollback|recover}

Environment:
  PORT_SPEED_MBPS=1..10000       default 200; reconfigure requires an explicit value
  BUFFER_TARGET_RTT_MS=20..500    default 200
  BUF_MAX=auto|262144..${MAX_BUF_MAX}   default auto; profile memory cap
  ENABLE_SWAP=0|1                 default 0
  SWAP_MB=512..${SWAP_MAX_MIB}             default 1024
  PURGE_CREATED_SWAP=0|1          default 0
  ALLOW_EMPTY_STATE_RECOVERY=0|1  default 0; only for confirmed rc.2 pre-write empty state
  PROXY_SERVICE_UNITS='x-ui.service ...'
  REQUIRE_PROXY_SERVICE=0|1       default 0
  DIAG_INTERVAL_SECONDS=1..60     default 5
  DIAG_INCLUDE_SOCKET_DETAILS=0|1 default 0; 1 may expose peer addresses/processes
  BENCHMARK_HOST=host             required by benchmark; user-authorized iperf3 server
  BENCHMARK_PORT=1..65535         default 5201
  BENCHMARK_SECONDS=5..120        default 10
  BENCHMARK_OMIT_SECONDS=0..10    default 3; warm-up excluded from statistics
  BENCHMARK_PHASE_TIMEOUT_SECONDS=1..300 default seconds + omit + 15; per direction
  BENCHMARK_PARALLEL=1..4         default 1
  BENCHMARK_IP_FAMILY=auto|4|6    default auto
  BENCHMARK_DIRECTION=upload|download|both   default both
  BENCHMARK_RUN_ID=id             optional reproducibility label; safe characters only
  BENCHMARK_OUTPUT_DIR=/absolute/new/path   optional persistent JSON/evidence directory; must not exist
  BENCHMARK_RATE_CAP_MBPS=1..100000 optional aggregate sending cap; installed state is fallback
  BENCHMARK_ENFORCE_RATE_CAP=1 required; passes resolved cap to iperf3 --bitrate
EOF_USAGE
}

main() {
  local action="${1:-}"
  if [ -n "$DVT_SYSCTL_TAKEOVER_PATH$DVT_SYSCTL_TAKEOVER_ACCEPT" ]; then
    case "$action" in preflight | apply) ;; *) die "$EXIT_USAGE" '此动作不接受外部 sysctl 接管参数。' ;; esac
    [ -n "$DVT_SYSCTL_TAKEOVER_PATH" ] || die "$EXIT_USAGE" '确认摘要必须同时指定接管路径。'
    [[ "${DVT_SYSCTL_TAKEOVER_PATH%/*}" = /etc/sysctl.d && "$DVT_SYSCTL_TAKEOVER_PATH" = *.conf &&
       "${DVT_SYSCTL_TAKEOVER_PATH##*/}" != .conf && "$DVT_SYSCTL_TAKEOVER_PATH" != "$SYSCTL_FILE" &&
       ! "$DVT_SYSCTL_TAKEOVER_PATH" =~ [[:cntrl:]] ]] ||
      die "$EXIT_USAGE" '接管路径必须是 /etc/sysctl.d 下规范的非 DVT .conf 直接子文件。'
    [ -z "$DVT_SYSCTL_TAKEOVER_ACCEPT" ] || {
      [ "$action" = 'apply' ] && [[ "$DVT_SYSCTL_TAKEOVER_ACCEPT" =~ ^[0-9a-f]{64}$ ]] ||
        die "$EXIT_USAGE" '确认摘要仅用于 apply，必须为 64 位小写十六进制。'
    }
  fi
  # 旧状态兼容只服务只读预检；不能借环境变量进入其他动作。
  [ "$UPDATE_PREFLIGHT" = '0' ] || [ "$action" = 'preflight' ] ||
    die "$EXIT_USAGE" 'UPDATE_PREFLIGHT 只能用于 preflight，不能用于其他动作。'
  case "$action" in
    preflight)
      need_root; acquire_lock; run_preflight
      ;;
    apply)
      need_root; acquire_lock; apply_settings
      ;;
    reconfigure)
      need_root; acquire_lock; reconfigure_port_settings
      ;;
    verify)
      need_root; acquire_lock
      state_exists || die "$EXIT_VERIFY" '当前主机尚未安装本项目配置；请先执行 preflight，确认通过后再执行 apply。'
      ensure_required_tools; check_supported_os; validate_inputs
      validate_state_file
      verify_settings || die "$EXIT_VERIFY" '验证失败。'
      ;;
    status)
      need_root; acquire_lock; show_status
      ;;
    diagnose)
      need_root; acquire_lock; show_diagnostics
      ;;
    benchmark)
      need_root; acquire_lock; run_network_benchmark
      ;;
    rollback)
      need_root; acquire_lock; ensure_required_tools; check_supported_os
      if ! state_exists; then
        if [ -e "$STATE_DIR" ] || [ -L "$STATE_DIR" ]; then
          [ -d "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] &&
            [ "$(stat -c '%u:%g:%a' "$STATE_DIR")" = '0:0:700' ] &&
            [ -z "$(find "$STATE_DIR" -mindepth 1 -print -quit)" ] ||
            die "$EXIT_ROLLBACK" '无状态目录中仍有未知内容或属性异常；保留现场。'
          rmdir -- "$STATE_DIR" || die "$EXIT_ROLLBACK" '空状态目录清理失败。'
        fi
        # GNU coreutils sync 支持 shell-only 路径；目录已删除的重试仍须确认父文件系统持久化。
        sync -f "$(dirname "$STATE_DIR")" || die "$EXIT_ROLLBACK" '目录清理同步失败。'
        info '没有可回滚的管理状态。'; exit 0
      fi
      rollback_internal 0 || die "$EXIT_ROLLBACK" '回滚不完整；状态已保留。'
      ;;
    recover)
      need_root; acquire_lock; ensure_required_tools; check_supported_os
      if state_exists && state_file_is_valid; then
        if jq -e '(.state == "RECONFIGURING" or .state == "DEGRADED") and (.reconfigure | type == "object")' \
          "$STATE_FILE" >/dev/null 2>&1 ||
          { external_sysctl_active && jq -e '.state == "VERIFIED" and ((.reconfigure? // null) == null)' "$STATE_FILE" >/dev/null; }; then
          recover_incomplete_reconfigure || die "$EXIT_ROLLBACK" '带宽重配置恢复不完整；状态和备份已保留。'
        else
          die "$EXIT_CONFLICT" "有效状态 $(state_get '.state') 不属于 recover；普通配置回退请使用 rollback。"
        fi
      else
        recover_empty_legacy_state
      fi
      ;;
    -h | --help | help) usage ;;
    *) usage >&2; exit "$EXIT_USAGE" ;;
  esac
}

main "$@"
