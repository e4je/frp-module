#!/system/bin/sh
set -u
umask 077
MODDIR=$(CDPATH= cd "$(dirname "$0")" && pwd) || exit 1
. "$MODDIR/config.sh"
. "$MODDIR/release.sh"
case "${1:-}" in ''|--apply) ;; *) echo "Usage: update.sh [--apply]" >&2; exit 2;; esac
select_binary || exit 1
target="$MODDIR/system/bin/$binary"
stage=$(mktemp -d "$MODDIR/.update.XXXXXX") || exit 1
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
current=$("$target" --version) || current=unavailable
echo "Installed $binary: $current"
download https://api.github.com/repos/fatedier/frp/releases/latest "$stage/release" || exit 1
latest=$(sed -n 's/^[[:space:]]*"tag_name":[[:space:]]*"v\([0-9.]*\)".*/\1/p' "$stage/release")
valid_version "$latest" || { fail "Invalid official stable tag"; exit 1; }
echo "Official stable: $latest"
[ "${1:-}" = --apply ] && [ "$latest" != "$current" ] || exit 0
fetch_binary "$latest" "$binary" "$stage" || exit 1
(
  flock -x 9 || exit 1
  if [ -e "$target" ]; then
    current=$("$target" --version) || exit 1
    [ "$latest" != "$current" ] || exit 0
    cp -p "$target" "$stage/backup" && mv -f "$stage/backup" "$target.bak" || exit 1
  fi
  mv -f "$stage/$binary" "$target" || exit 1
  echo "Installed $binary $latest. Reboot to use the replacement."
) 9>"$MODDIR/.update.lock"
