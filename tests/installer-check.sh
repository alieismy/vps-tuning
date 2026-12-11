#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
test_root="$(mktemp -d)"
prefix="${test_root}/usr/local"
trap 'rm -rf -- "$test_root"' EXIT

[ "$(id -u)" -eq 0 ] || { printf 'installer check requires root\n' >&2; exit 1; }

bash "${repo_root}/install.sh" --source-dir "$repo_root" --prefix "$prefix" --no-launch
test -x "${prefix}/bin/dvt"
test -L "${prefix}/lib/debian-vps-tuning/current"
test "$(readlink -f "${prefix}/lib/debian-vps-tuning/current")" = \
  "${prefix}/lib/debian-vps-tuning/0.3.3"
test "$("${prefix}/bin/dvt" --version)" = 'controller=0.3.3 release=v0.3.3'
(
  cd "${prefix}/lib/debian-vps-tuning/current"
  sha256sum -c SHA256SUMS >/dev/null
)

# An identical reinstall must be idempotent.
bash "${repo_root}/install.sh" --source-dir "$repo_root" --prefix "$prefix" --no-launch >/dev/null

# An altered immutable version asset must be rejected rather than overwritten.
printf '\n# tamper fixture\n' >>"${prefix}/lib/debian-vps-tuning/0.3.3/dvt-probe.sh"
if bash "${repo_root}/install.sh" --source-dir "$repo_root" --prefix "$prefix" --no-launch >/dev/null 2>&1; then
  printf 'installer accepted a modified existing version directory\n' >&2
  exit 1
fi
grep -Fq '# tamper fixture' "${prefix}/lib/debian-vps-tuning/0.3.3/dvt-probe.sh"

# A self-consistent local bundle whose manifest is not the pinned release must be refused.
altered_bundle="${test_root}/altered-bundle"
altered_prefix="${test_root}/altered/usr/local"
while IFS=' ' read -r _ logical; do
  install -D -m 0755 "${repo_root}/${logical}" "${altered_bundle}/${logical}"
done <"${repo_root}/SHA256SUMS"
printf '\n# altered local bundle\n' >>"${altered_bundle}/dvt-probe.sh"
(
  cd "$altered_bundle"
  while IFS=' ' read -r _ logical; do sha256sum -- "$logical"; done <"${repo_root}/SHA256SUMS" >SHA256SUMS
  sha256sum -c SHA256SUMS >/dev/null
)
if bash "${repo_root}/install.sh" --source-dir "$altered_bundle" --prefix "$altered_prefix" --no-launch \
  >"${test_root}/altered.log" 2>&1; then
  printf 'installer accepted a local bundle outside the pinned manifest\n' >&2
  exit 1
fi
grep -Fq '内置固定摘要校验' "${test_root}/altered.log"
test ! -e "${altered_prefix}/lib/debian-vps-tuning/0.3.3"

# Reuse requires every existing version directory component to remain root-controlled.
owned_prefix="${test_root}/owned/usr/local"
bash "${repo_root}/install.sh" --source-dir "$repo_root" --prefix "$owned_prefix" --no-launch >/dev/null
chown nobody "${owned_prefix}/lib/debian-vps-tuning/0.3.3/experiments/htb-aggregate"
if bash "${repo_root}/install.sh" --source-dir "$repo_root" --prefix "$owned_prefix" --no-launch \
  >"${test_root}/owned.log" 2>&1; then
  printf 'installer reused a version directory with a non-root asset directory\n' >&2
  exit 1
fi
grep -Fq '现有资产目录不是 root 独占控制' "${test_root}/owned.log"

# Exercise the real remote-install path with deterministic download responses.
# No network or host installation is needed; every request must pin this tag.
remote_fixture() (
  local fixture="$1" request_log="$2"
  # shellcheck source=install.sh
  source "${repo_root}/install.sh"
  download_file() {
    local url="$1" output="$2" name logical
    printf '%s\n' "$url" >>"$request_log"
    [[ "$url" = "https://github.com/alieismy/debian-vps-tuning/releases/download/v0.3.3/"* ]] || return 1
    name="${url##*/}"
    [ "$fixture" != unavailable ] || return 22
    if [ "$name" = SHA256SUMS ]; then
      cp -- "${repo_root}/SHA256SUMS" "$output"
      if [ "$fixture" = bad-manifest ]; then printf '\n' >>"$output"; fi
      return 0
    fi
    for logical in "${assets[@]}"; do
      if [ "${logical##*/}" = "$name" ]; then
        cp -- "${repo_root}/${logical}" "$output"
        if [ "$fixture" = bad-asset ]; then printf '\n# tamper\n' >>"$output"; fi
        return 0
      fi
    done
    return 1
  }
  main --prefix "${test_root}/${fixture}" --no-launch
)

remote_fixture valid "${test_root}/valid.requests" >/dev/null
test "$(wc -l <"${test_root}/valid.requests")" -eq 26
test "$("${test_root}/valid/bin/dvt" --version)" = 'controller=0.3.3 release=v0.3.3'
for fixture in unavailable bad-manifest bad-asset; do
  if remote_fixture "$fixture" "${test_root}/${fixture}.requests" >"${test_root}/${fixture}.log" 2>&1; then
    printf 'installer accepted %s remote fixture\n' "$fixture" >&2
    exit 1
  fi
  test ! -e "${test_root}/${fixture}/bin/dvt"
  expected_requests=1
  if [ "$fixture" = bad-asset ]; then expected_requests=2; fi
  test "$(wc -l <"${test_root}/${fixture}.requests")" -eq "$expected_requests"
done
grep -Fq '没有回退到分支或 latest' "${test_root}/unavailable.log"
grep -Fq '内置固定摘要校验' "${test_root}/bad-manifest.log"
grep -Fq '资产未通过 SHA-256 校验' "${test_root}/bad-asset.log"

printf 'installer checks passed\n'
