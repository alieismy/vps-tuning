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

VERSION = "0.3.2-rc.1"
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
