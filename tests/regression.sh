set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
mkdir "$d/mod"
cp *.sh frpc.toml.example "$d/mod/"
mod="$d/mod"
for f in "$mod"/*.sh; do sh -n "$f"; done
mkdir -p "$d/tools" "$mod/system/bin"
export PATH="$d/tools:$PATH"
cat > "$d/tools/curl" <<'EOF'
#!/bin/sh
while [ "$1" != --output ]; do shift; done
case "$3" in
*/latest) echo '{"x":1,
  "tag_name": "v0.72.0",
  "draft":false}' > "$2";;
*/frp_sha256_checksums.txt) printf '%064d  frp_0.72.0_android_arm64.tar.gz\n' 0 > "$2";;
*) echo corrupt > "$2";;
esac
EOF
printf '#!/bin/sh\necho aarch64\n' > "$d/tools/uname"
chmod +x "$d/tools/"*
printf '#!/bin/sh\necho 0.71.0\n' > "$mod/system/bin/frpc"
chmod +x "$mod/system/bin/frpc"
before=$(sha256sum "$mod/system/bin/frpc")
if ( MODPATH=$mod; abort(){ exit 1; }; . "$mod/customize.sh" ) >"$d/install" 2>&1; then exit 1; fi
grep 'SHA256 verification failed' "$d/install"
echo PASS-install
if sh "$mod/update.sh" --apply >"$d/update" 2>&1; then exit 1; fi
grep 'SHA256 verification failed' "$d/update"
test "$before" = "$(sha256sum "$mod/system/bin/frpc")"
test "$("$mod/system/bin/frpc" --version)" = 0.71.0
test ! -e "$mod/system/bin/frpc.bak"
echo PASS-update
printf '#!/bin/sh\necho 1\n' > "$d/tools/getprop"
printf '#!/bin/sh\necho "default dev test0"\n' > "$d/tools/ip"
printf '#!/bin/sh\necho "$$" >> "%s/starts"\nsleep 4\n' "$d" > "$mod/system/bin/frpc"
chmod +x "$d/tools/"*
setsid sh "$mod/service.sh" &
leader=$!
wait "$leader"
setsid sh "$mod/service.sh" &
second=$!
wait "$second"
sleep 1
test "$(wc -l < "$d/starts")" -eq 1
pid=$(cat "$d/starts")
group=$(ps -o pgid= -p "$pid" | tr -d ' ')
case "$group" in "$leader"|"$second") kill -TERM -- "-$group";; *) exit 1;; esac
echo PASS-single-instance

