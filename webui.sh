#!/system/bin/sh
set -eu
umask 077
root=/data/adb/modules/frp
die() { echo "$*" >&2; exit 1; }
cd "$root"
[ "$(pwd -P)" = "$root" ] || die "模块路径异常"
cfg=frpc.toml
regular() { [ -f "$1" ] && [ ! -L "$1" ] || die "文件类型异常: $1"; }
filehash() { sha256sum "$1" | cut -d ' ' -f 1; }
regular "$cfg"
pids() {
  for pid in $(pidof frpc || :); do
    exe=$(readlink "/proc/$pid/exe" 2>/dev/null) || continue
    case "$exe" in "$root/system/bin/frpc"|"$root/system/bin/frpc (deleted)") echo "$pid";; esac
  done
}
upload() {
  case "$1" in .edit.??????) ;; *) die "无效会话";; esac
  case "$1" in *[!a-zA-Z0-9.]*) die "无效会话";; esac
  [ -d "$1" ] && [ ! -L "$1" ] || die "会话已过期"
  regular "$1/data"
}
commit_locked() {
  flock -x 9
  upload "$1"
  regular "$cfg"
  [ "$(filehash "$cfg")" = "$2" ] || die "文件已变化，请重新载入后再保存"
  size=$3
  expected=$4
  check() { [ "$(wc -c < "$1" | tr -d ' ')" = "$size" ] && [ "$(filehash "$1")" = "$expected" ]; }
  check "$1/data" || die "传输校验失败"
  backup=$(mktemp "frpc.toml.$(date +%Y%m%d-%H%M%S).XXXXXX")
  cat "$cfg" > "$backup" && chmod 600 "$backup" && [ "$(filehash "$backup")" = "$2" ] || die "备份失败"
  mv "$backup" "$backup.bak"
  chmod 600 "$1/data"
  mv "$1/data" "$cfg"
  rmdir "$1"
  check "$cfg" || die "回读校验失败，原文件已备份"
  echo "$backup.bak"
}
case "$1" in
  read) base64 "$cfg";;
  begin)
    dir=$(mktemp -d .edit.XXXXXX)
    : > "$dir/data"
    echo "$dir";;
  append)
    upload "$2"
    printf '%s' "$3" | base64 -d >> "$2/data";;
  cancel)
    upload "$2"
    rm -f "$2/data"
    rmdir "$2";;
  commit) commit_locked "$2" "$3" "$4" "$5" 9>>.webui.lock;;
  status)
    echo "PID $(pids | tr '\n' ' ')"
    if [ -f frp.log ]; then
      regular frp.log
      tail -n 160 frp.log | grep -Ei 'login|start proxy|error|failed|refused|timeout|\[E\]' | tail -n 5 | base64
    fi;;
  restart)
    MODDIR=$root
    . ./config.sh
    [ "$FRP_MODE" = client ] || die "模块当前配置为服务端"
    ids=$(pids)
    if [ -n "$ids" ]; then
      for pid in $ids; do kill -TERM "$pid"; done
    else
      sh "$root/service.sh" </dev/null >/dev/null 2>&1
    fi
    echo "$ids";;
  *) die "未知操作";;
esac
