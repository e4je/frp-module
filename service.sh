#!/system/bin/sh
MODDIR=$(CDPATH= cd "$(dirname "$0")" && pwd) || exit 1
umask 077
export LC_ALL=C
. "$MODDIR/config.sh"
. "$MODDIR/release.sh"
select_binary || exit 1
log="$MODDIR/frp.log"
limit=1048576

write_lines() {
  size=$(wc -c < "$log") || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    bytes=$((${#line} + 1))
    if [ "$bytes" -gt "$limit" ]; then
      line="[oversized log line omitted]"
      bytes=$((${#line} + 1))
    fi
    if [ $((size + bytes)) -gt "$limit" ]; then
      : > "$log" || return 1
      size=0
    fi
    printf '%s\n' "$line" >> "$log" || return 1
    size=$((size + bytes))
  done
}

network_ready() {
  route_tool=ip
  [ ! -x /system/bin/ip ] || route_tool=/system/bin/ip
  for family in -4 -6; do
    "$route_tool" "$family" route show table all 2>/dev/null | grep -q '^default .*dev ' && return 0
  done
  return 1
}

supervise() {
  flock -n 9 || return
  touch "$log" || return 1
  [ "$(wc -c < "$log")" -le "$limit" ] || : > "$log"
  fifo="$MODDIR/.frp-output"
  rm -f "$fifo"
  mkfifo "$fifo" || return 1
  child=
  logger=
  trap 'exit 0' HUP INT TERM
  trap '[ -z "$child" ] || kill "$child" 2>/dev/null; [ -z "$logger" ] || kill "$logger" 2>/dev/null; rm -f "$fifo"' EXIT
  while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done
  delay=2
  while :; do
    while ! network_ready; do sleep 5; done
    printf '%s Starting %s\n' "$(date)" "$binary" | write_lines
    started=$(cut -d. -f1 /proc/uptime)
    write_lines < "$fifo" 9>&- &
    logger=$!
    "$MODDIR/system/bin/$binary" -c "$FRP_CONFIG" > "$fifo" 2>&1 &
    child=$!
    wait "$child"
    status=$?
    child=
    wait "$logger"
    logger=
    ended=$(cut -d. -f1 /proc/uptime)
    [ $((ended - started)) -lt 300 ] || delay=2
    printf '%s %s exited (%s), retry in %ss\n' "$(date)" "$binary" "$status" "$delay" | write_lines
    sleep "$delay"
    delay=$((delay * 2))
    [ "$delay" -le 60 ] || delay=60
  done
}
supervise 9>"$MODDIR/.service.lock" </dev/null &
