# Sourced by customize.sh and update.sh. Callers own their staging directory.
fail() { echo "FRP: $*" >&2; return 1; }

download() {
  # Manager BusyBox wget builds differ in TLS verification and redirect support.
  # Use a CA-verifying curl with explicit HTTPS redirect handling in both paths.
  if [ -x /data/adb/frp-tools/curl ]; then
    downloader=/data/adb/frp-tools/curl
  else
    downloader=$(command -v curl) || { fail "Install a trusted Android curl in /data/adb/frp-tools/curl"; return 1; }
  fi
  attempt=1
  while [ "$attempt" -le 3 ]; do
    if "$downloader" -q --fail --silent --show-error --location --max-redirs 8 \
      --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 300 \
      --output "$2.part" "$1" && [ -s "$2.part" ]; then
      mv -f "$2.part" "$2"
      return $?
    fi
    echo "FRP: download failed ($attempt/3): $1" >&2
    rm -f "$2.part"
    [ "$attempt" -eq 3 ] || sleep "$attempt"
    attempt=$((attempt + 1))
  done
  fail "Download failed after 3 attempts: $1"
}

valid_version() {
  case "$1" in ''|*[!0-9.]*) return 1;; esac
  printf '%s\n' "$1" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'
}

fetch_binary() {
  version=$1
  binary=$2
  stage=$3
  valid_version "$version" || { fail "Invalid release version: $version"; return 1; }
  base="https://github.com/fatedier/frp/releases/download/v$version"
  download "$base/frp_sha256_checksums.txt" "$stage/sums" || return 1
  machine=$(uname -m)
  case "$machine" in
    aarch64|arm64)
      # The official checksum manifest lists release archives. Prefer Android;
      # confirm asset absence using release metadata before falling back.
      arches="android_arm64 linux_arm64";;
    armv7l|armv8l) arches=linux_arm;;
    *) fail "Unsupported architecture: $machine"; return 1;;
  esac
  for arch in $arches; do
    dir="frp_${version}_$arch"
    archive="$dir.tar.gz"
    digest=$(awk -v f="$archive" '$2==f {print $1}' "$stage/sums") || return 1
    [ -z "$digest" ] || break
    if [ "$arch" = android_arm64 ]; then
      download "https://api.github.com/repos/fatedier/frp/releases/tags/v$version" "$stage/assets" || return 1
      grep -Eq '"name":[[:space:]]*"frp_[^"]+_linux_arm64\.tar\.gz"' "$stage/assets" || { fail "Cannot confirm arm64 fallback asset"; return 1; }
      if grep -Fq "\"$archive\"" "$stage/assets"; then
        fail "Android asset exists but its SHA256 entry is missing"
        return 1
      fi
    fi
  done
  case "$digest" in ''|*[!a-fA-F0-9]*) fail "Missing or malformed SHA256 entry for $archive"; return 1;; esac
  [ "${#digest}" = 64 ] || { fail "Invalid SHA256 length for $archive"; return 1; }
  echo "FRP: fetching $archive"
  download "$base/$archive" "$stage/$archive" || return 1
  (cd "$stage" && printf '%s  %s\n' "$digest" "$archive" | sha256sum -c -) || { fail "SHA256 verification failed: $archive"; return 1; }
  tar -xzf "$stage/$archive" -C "$stage" "$dir/$binary" &&
    mv "$stage/$dir/$binary" "$stage/$binary" &&
    chmod 0755 "$stage/$binary" || { fail "Cannot extract $binary from $archive"; return 1; }
  actual=$("$stage/$binary" --version) && [ "$actual" = "$version" ] || { fail "$binary --version failed or version mismatch"; return 1; }
}

select_binary() {
  case "$FRP_MODE" in
    client) binary=frpc;;
    server) binary=frps;;
    *) fail "Invalid FRP_MODE: $FRP_MODE"; return 1;;
  esac
}
