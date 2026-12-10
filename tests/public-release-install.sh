#!/usr/bin/env bash
# 在已完成固定来源恢复的隔离客体中校验公开目标安装入口。
install_public_target() {
  local evidence="${1:?public evidence directory required}" release_tag installer_sha
  release_tag="$(sed -n "s/^RELEASE_TAG='\([^']*\)'$/\1/p" install.sh)"
  [[ "$release_tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]
  test ! -e /var/lib/proxy-vps-tuning/state.json
  test ! -L /var/lib/proxy-vps-tuning/state.json
  curl --fail --show-error --silent --location --proto '=https' --proto-redir '=https' \
    --connect-timeout 15 --max-time 120 --max-redirs 5 --remove-on-error \
    --output "$evidence/public-install.sh" \
    "https://github.com/alieismy/vps-tuning/releases/download/${release_tag}/install.sh"
  cmp install.sh "$evidence/public-install.sh"
  installer_sha="$(sha256sum install.sh | awk '{print $1}')"
  printf '%s  public-install.sh\n' "$installer_sha" >"$evidence/public-installer.sha256"
  bash "$evidence/public-install.sh" --no-launch
  cmp SHA256SUMS /usr/local/lib/debian-vps-tuning/current/SHA256SUMS
  cp /usr/local/lib/debian-vps-tuning/current/SHA256SUMS "$evidence/public-SHA256SUMS"
  (cd /usr/local/lib/debian-vps-tuning/current && sha256sum -c SHA256SUMS)
  dvt --version >"$evidence/public-version.txt"
  grep -Fxq "controller=${release_tag#v} release=${release_tag}" "$evidence/public-version.txt"
  printf '%s\n' "$release_tag" >"$evidence/public-release-tag"
}
