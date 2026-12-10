"""执行安装器的本地发布路径；仅模拟 root 元数据，不修改宿主安装。"""
from pathlib import Path
import shutil
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which('bash'), 'Bash is required')
class InstallerPublicationTest(unittest.TestCase):
    def run_installer(self, body):
        script = r'''set -Eeuo pipefail
case_root="$(mktemp -d)"
trap 'command rm -rf -- "$case_root"' EXIT
(
source ./install.sh
source_dir="$case_root/bundle"; prefix="$case_root/prefix"; launch=0
mkdir "$source_dir"
printf "#!/usr/bin/env bash\nCONTROLLER_VERSION='%s'\n# requested bundle\n" "$INSTALLER_VERSION" >"$source_dir/debian-vps-tuning.sh"
(cd "$source_dir"; sha256sum --text debian-vps-tuning.sh >SHA256SUMS)
# 合成 bundle 不是本版本 Release；仅在夹具内把固定摘要换成该清单。
EXPECTED_MANIFEST_SHA256="$(sha256sum "$source_dir/SHA256SUMS" | awk '{print $1}')"
# 发布事务只需一个真实校验的资产；完整资产集合由 installer-check.sh 验证。
assets=(debian-vps-tuning.sh)
# MSYS 无原生符号链接权限时 ln 会复制目录；本例只验证发布 rename。
# Linux 继续使用真实 ln/readlink，完整权限与入口由 root 安装门禁验证。
case "$(uname -s)" in
  MINGW*|MSYS*) ln() { [ "$1" = -s ]; printf '%s\n' "$2" >"$3"; } ;;
esac
current_target() { if [ -L "$1" ]; then command readlink "$1"; else cat "$1"; fi; }
id() { printf '0\n'; }
stat() { if [ "$1" = -c ] && [ "$2" = %u ]; then printf '0\n'; else command stat "$@"; fi; }
install() {
  local mode=0755 directories=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      -d) directories=1; shift;; -o|-g) shift 2;; -m) mode="$2"; shift 2;; *) break;;
    esac
  done
  if [ "$directories" = 1 ]; then command mkdir -p -- "$@"; command chmod "$mode" "$@";
  else command cp -- "$1" "$2"; command chmod "$mode" "$2"; fi
}
lib_root="$prefix/lib/debian-vps-tuning"
final="$lib_root/$INSTALLER_VERSION"
''' + body + '\n)\n'
        result = subprocess.run([shutil.which('bash')], input=script.encode(),
                                cwd=ROOT, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr.decode(errors='replace') +
                         result.stdout.decode(errors='replace'))

    def test_same_version_reinstall_and_conflicting_content(self):
        self.run_installer(r'''
(main --source-dir "$source_dir" --prefix "$prefix" --no-launch)
(main --source-dir "$source_dir" --prefix "$prefix" --no-launch)
cmp "$source_dir/debian-vps-tuning.sh" "$final/debian-vps-tuning.sh"
[ "$(find "$final" -maxdepth 1 -type d -name '*.stage.*' | wc -l)" = 0 ]
printf '# modified existing version\n' >>"$final/debian-vps-tuning.sh"
before="$(sha256sum "$final/debian-vps-tuning.sh")"
(main --source-dir "$source_dir" --prefix "$prefix" --no-launch) >"$case_root/conflict.log" 2>&1 &
pid=$!
if wait "$pid"; then cat "$case_root/conflict.log"; exit 1; fi
[ "$(sha256sum "$final/debian-vps-tuning.sh")" = "$before" ]
''')

    def test_concurrent_publisher_cannot_redirect_verified_install(self):
        self.run_installer(r'''
mkdir -p "$lib_root/previous"
ln -s "$lib_root/previous" "$lib_root/current"
mv() {
  local src="${@: -2:1}" dst="${@: -1}"
  if [[ "$src" = *'.stage.'* ]]; then
    # 另一个安装器恰在目录不存在检查之后，先发布同版本不同内容。
    command mkdir "$dst"
    command cp -a "$src/." "$dst/"
    printf '# competing bundle\n' >>"$dst/debian-vps-tuning.sh"
    (cd "$dst"; sha256sum --text debian-vps-tuning.sh >SHA256SUMS)
  fi
  command mv "$@"
}
(main --source-dir "$source_dir" --prefix "$prefix" --no-launch) >"$case_root/race.log" 2>&1 &
pid=$!
if wait "$pid"; then cat "$case_root/race.log"; exit 1; fi
[ "$(current_target "$lib_root/current")" = "$lib_root/previous" ]
grep -Fq '# competing bundle' "$final/debian-vps-tuning.sh"
[ "$(find "$final" -maxdepth 1 -type d -name '*.stage.*' | wc -l)" = 0 ]
# 发布失败后本进程的暂存目录也要清除，不能在版本根目录逐次堆积。
[ "$(find "$lib_root" -maxdepth 1 -name '.*.stage.*' | wc -l)" = 0 ]
[ ! -e "$prefix/bin/dvt" ]
''')


if __name__ == '__main__':
    unittest.main()
