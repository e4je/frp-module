# FRP Module

Magisk, KernelSU and APatch boot service for frpc. Install the module ZIP with your manager. The default installation retrieves frp 0.72.0 from the official fatedier/frp GitHub Release and verifies the archive against its SHA256 manifest.

## Android prerequisites

Installation and updates require a TLS-capable Android curl in the manager shell's PATH or at `/data/adb/frp-tools/curl` (preferred if present). Provision a compatible curl and its CA bundle from a trusted source. Keep the helper and its parent directory root-owned and writable only by root. A curl installed inside an app may require that app's runtime libraries. BusyBox wget is not used. curl follows HTTPS redirects to GitHub's asset delivery hosts, rejects HTTP errors and retries failed transfers up to three times total. Check both the installer and the root update shell on your device.

## Configuration

Edit `/data/adb/modules/frp/frpc.toml` as root. On first install the module creates it from `frpc.toml.example`. Upgrades retain the existing TOML. For an earlier INI installation, copy the settings into TOML and review them before rebooting. Replace each angle-bracket placeholder.

```toml
serverAddr = "<SERVER_ADDRESS>"
serverPort = 7000
auth.method = "token"
auth.token = "<AUTH_TOKEN>"

[[proxies]]
name = "tcp-service"
type = "tcp"
localIP = "<LOCAL_ADDRESS>"
localPort = 8080
remotePort = 18080

[[proxies]]
name = "private-service"
type = "stcp"
secretKey = "<STCP_SECRET>"
localIP = "<LOCAL_ADDRESS>"
localPort = 8081
```

The TCP service listens on the server's remote port. For STCP, configure another frpc as a visitor with the matching server name and secret. Set `FRP_CONFIG` in `config.sh` to use another path. For optional server mode, select `FRP_MODE=server`, point `FRP_CONFIG` at your frps TOML and run the updater with `--apply` to install frps.

## Operation

Reboot after configuration. The supervisor waits for boot completion and a default IPv4 or IPv6 route, then starts the module-local binary. It retries exits with a 2–60 second backoff. Check `/data/adb/modules/frp/frp.log` for connection errors. Console output is capped at 1 MiB. Use console logging in frp to send its output there.

In a root shell with manager BusyBox applets available (including flock), run:

```sh
cd /data/adb/modules/frp
./update.sh           # show installed and official stable versions
./update.sh --apply   # verify and install the resolved stable version
```

With KernelSU you can explicitly invoke its shell, e.g. `ASH_STANDALONE=1 /data/adb/ksu/bin/busybox sh ./update.sh --apply`. After replacement, reboot to activate the new version. To roll back a client update as root, run `mv -f /data/adb/modules/frp/system/bin/frpc.bak /data/adb/modules/frp/system/bin/frpc` and reboot.

## WebUI

Open **Modules → FRP Module → WebUI** in KernelSU or APatch Manager. In Magisk, edit `/data/adb/modules/frp/frpc.toml` as root. The page uses only bundled files and the manager shell bridge.

Form mode edits the server and one unambiguous STCP proxy in place. Use raw TOML mode for complex syntax, missing fields or multiple STCP proxies. Both modes edit the module-local frpc.toml. Keep FRP_CONFIG pointed there to apply edits to the running client. Saving creates a private timestamped .bak alongside the configuration and verifies the written bytes. Reopen the page if another writer has changed the file.

Use **重启 frpc** to activate the saved configuration. **刷新状态** shows module-owned PIDs and recent connection results from frp.log.

## License

Original module by [Lehmaning](https://github.com/Lehmaning/frp-module). This project is licensed under the MIT License.
