#!/usr/bin/env bash
# 仅构建 Ubuntu 26.04 ARM 隔离测试使用的 QEMU；不安装到宿主。
set -Eeuo pipefail
umask 077
export LC_ALL=C

fail() { printf 'QEMU SETM build: %s\n' "$*" >&2; exit 1; }
[ "$#" = 0 ] || fail 'this fixed build entry takes no arguments'
[ "$(uname -s):$(uname -m)" = Linux:aarch64 ] || fail 'requires a Linux ARM64 CI runner'
for tool in curl sha256sum dpkg-source patch tar xz cc make ninja meson pkg-config realpath date wc getconf grep; do
  command -v "$tool" >/dev/null || fail "missing required tool: $tool"
done
python=/usr/bin/python3
[ -x "$python" ] || fail 'missing /usr/bin/python3'
"$python" -c 'import mesonbuild, venv' || fail 'install system meson and python3-venv before this build'
pkg-config --exists 'glib-2.0 >= 2.56' 'pixman-1 >= 0.21.8' 'slirp >= 4.1.0' ||
  fail 'missing system libglib2.0-dev, libpixman-1-dev or libslirp-dev'
[ -r /usr/include/libfdt.h ] || fail 'missing system libfdt-dev'

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$root/.tmp/qemu-arm-setm"
[ ! -e "$work" ] && [ ! -L "$work" ] || fail "refusing pre-existing build directory: $work"
mkdir -p -- "$root/.tmp"
mkdir -- "$work"
evidence="$work/evidence"
mkdir -- "$evidence" "$work/downloads" "$work/build"
patch_file="$root/tests/qemu-arm-setm.patch"
[ -f "$patch_file" ] && [ ! -L "$patch_file" ] || fail 'missing fixed SETM patch'
started="$(date -u +%FT%TZ)"
stage=download

# 失败时也留下精确来源、阶段和已生成二进制的回执，不发布不完整 PATH。
receipt() {
  local result=$?
  trap - EXIT
  "$python" - "$work" "$patch_file" "$started" "$stage" "$result" <<'PY'
import hashlib,json,pathlib,sys,time
work,patch,started,stage,result=sys.argv[1:]
work=pathlib.Path(work); binary=work/'build/qemu-system-aarch64'
def digest(p):
    return hashlib.file_digest(p.open('rb'),'sha256').hexdigest() if p.is_file() else None
data={'source_version':'1:8.2.2+ds-0ubuntu1.20', 'started_at':started,
      'finished_at':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),
      'stage':stage,'exit_code':int(result),'build_path':str(work/'build'),
      'upstream_fix':'0c826be9969433abb6045240d17eb031c755bf24',
      'source_sha256':{p.name:digest(p) for p in sorted((work/'downloads').iterdir())},
      'patch_sha256':digest(pathlib.Path(patch)), 'binary_sha256':digest(binary)}
for name in ('patch-audit.json','configure-arguments.json'):
    p=work/'evidence'/name
    if p.is_file(): data[name]=json.loads(p.read_text())
data['build_log_files']=[str(p.relative_to(work/'evidence')) for p in (work/'evidence').glob('*.log')]
(work/'evidence/build-receipt.json').write_text(json.dumps(data,indent=2)+'\n')
PY
  exit "$result"
}
trap receipt EXIT

download() {
  local name=$1 expected=$2 size=$3 path="$work/downloads/$1"
  curl --fail --location --proto '=https' --tlsv1.2 --connect-timeout 20 --max-time 180 \
    "https://ports.ubuntu.com/ubuntu-ports/pool/main/q/qemu/$name" -o "$path" >>"$evidence/download.log" 2>&1
  printf '%s  %s\n' "$expected" "$path" | sha256sum --check >>"$evidence/download.log" 2>&1
  [ "$(wc -c <"$path")" = "$size" ] || fail "source size mismatch: $name"
}
download qemu_8.2.2+ds-0ubuntu1.20.dsc b11e4054fcce83578e3304bf5df1dfd9c936fcdb17ea98f8fad45ca70d3d17f4 9272
download qemu_8.2.2+ds.orig.tar.xz 5e692dd20950a819ff6550cd3974e00319a93f47c0a15f808c58df1a9e4d2478 39678456
download qemu_8.2.2+ds-0ubuntu1.20.debian.tar.xz 482280f654165f8738c7d259bffb184309735bd48a39af5cfff132f3510752e3 273728

stage=unpack
# --no-check 只跳过本机钥匙环签名检查；上方三个固定 SHA 均必须通过。
dpkg-source --no-check -x "$work/downloads/qemu_8.2.2+ds-0ubuntu1.20.dsc" "$work/source" \
  >"$evidence/unpack.log" 2>&1
"$python" - "$work/source" "$evidence" <<'PY'
import json,pathlib,sys
source,evidence=map(pathlib.Path,sys.argv[1:])
series=[line.split('#',1)[0].split()[0] for line in (source/'debian/patches/series').read_text().splitlines()
        if line.split('#',1)[0].strip()]
applied=(source/'.pc/applied-patches').read_text().splitlines()
assert len(series)==137 and applied==series, 'not all fixed Ubuntu patches were applied'
helper=source/'target/arm/tcg/helper-a64.c'
text=helper.read_text(); section=text.split('static void do_setm(',1)[1].split('\nvoid HELPER(setm)',1)[0]
old='step = stepfn(env, toaddr, setsize, data, memidx, &mtedesc, ra);'
assert section.count(old)==1 and 'step = stepfn(env, toaddr, stagesetsize,' not in section
(evidence/'helper-before.c').write_bytes(helper.read_bytes())
(evidence/'ubuntu-patches.json').write_text(json.dumps(series,indent=2)+'\n')
PY
stage='patch'
patch --batch --fuzz=0 --dry-run -p1 -d "$work/source" <"$patch_file" >"$evidence/patch.log" 2>&1
patch --batch --fuzz=0 -p1 -d "$work/source" <"$patch_file" >>"$evidence/patch.log" 2>&1
"$python" - "$work/source" "$evidence" <<'PY'
import hashlib,json,pathlib,sys
source,evidence=map(pathlib.Path,sys.argv[1:])
before=(evidence/'helper-before.c').read_bytes(); after=(source/'target/arm/tcg/helper-a64.c').read_bytes()
prefix,section=before.split(b'static void do_setm(',1); middle,suffix=section.split(b'\nvoid HELPER(setm)',1)
old=b'step = stepfn(env, toaddr, setsize, data, memidx, &mtedesc, ra);'
new=b'step = stepfn(env, toaddr, stagesetsize, data, memidx, &mtedesc, ra);'
assert middle.count(old)==1
expected=prefix+b'static void do_setm('+middle.replace(old,new,1)+b'\nvoid HELPER(setm)'+suffix
assert after==expected, 'SETM patch changed more than the approved line'
(evidence/'patch-audit.json').write_text(json.dumps({
    'before_sha256':hashlib.sha256(before).hexdigest(),
    'after_sha256':hashlib.sha256(after).hexdigest(), 'changed_lines':1,
    'ubuntu_patch_count':137},indent=2)+'\n')
PY

stage=configure
cd -- "$work/build"
# 禁止下载 Meson wrap/PyPI；只用预装系统依赖，保留发行版固件搜索路径。
configure_args=(
  --target-list=aarch64-softmmu --without-default-features --enable-tcg --enable-kvm
  --enable-slirp --enable-pixman --enable-fdt --disable-download --disable-docs
  --disable-tools --disable-guest-agent --disable-install-blobs --disable-relocatable
  --disable-werror --python=/usr/bin/python3 --ninja="$(command -v ninja)"
  --prefix="$work/unused-install"
  --firmwarepath=/usr/share/qemu:/usr/share/seabios:/usr/lib/ipxe/qemu
)
"$python" - "$evidence/configure-arguments.json" "${configure_args[@]}" <<'PY'
import json,pathlib,sys
pathlib.Path(sys.argv[1]).write_text(json.dumps(sys.argv[2:],indent=2)+'\n')
PY
"$work/source/configure" "${configure_args[@]}" >"$evidence/configure.log" 2>&1
stage=build
ninja -j "$(getconf _NPROCESSORS_ONLN)" qemu-system-aarch64 >"$evidence/build.log" 2>&1
stage=verify
[ -x "$work/build/qemu-system-aarch64" ] || fail 'built ARM64 QEMU binary is missing'
"$work/build/qemu-system-aarch64" --version >"$evidence/qemu-version.log" 2>&1
"$work/build/qemu-system-aarch64" -machine none -nic help >"$evidence/network-backends.log" 2>&1
grep -Fxq 'user' "$evidence/network-backends.log" || fail 'built QEMU has no user network backend'
printf '%s\n' "$work/build" >"$evidence/build-path.txt"
stage=complete
printf '%s\n' "$(realpath -- "$work/build")"
