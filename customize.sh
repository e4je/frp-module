#!/system/bin/sh
# The manager extracts the module before sourcing this script. The archive
# ships only .example so extraction can never overwrite a live frpc.toml.
MODDIR=$MODPATH
. "$MODDIR/config.sh"
. "$MODDIR/release.sh"
select_binary || abort "! Invalid FRP mode"
stage=$(mktemp -d "$MODPATH/.install.XXXXXX") || abort "! Cannot create staging directory"
if ! fetch_binary "$FRP_VERSION" "$binary" "$stage"; then
  rm -rf "$stage"
  abort "! Installation stopped. See the FRP error above."
fi
mkdir -p "$MODPATH/system/bin" && mv "$stage/$binary" "$MODPATH/system/bin/$binary" || abort "! Cannot install $binary"
rm -rf "$stage"

target="$MODPATH/frpc.toml"
active="/data/adb/modules/frp/frpc.toml"
if [ -e "$target" ]; then
  ui_print "- Preserved existing frpc.toml"
elif [ -f "$active" ]; then
  cp -p "$active" "$target" || abort "! Cannot preserve existing frpc.toml"
  ui_print "- Preserved existing frpc.toml from active module"
else
  cp "$MODPATH/frpc.toml.example" "$target" || abort "! Cannot install configuration template"
  ui_print "- Created frpc.toml from template"
fi
set_perm "$MODPATH" 0 0 0755
set_perm_recursive "$MODPATH/system" 0 0 0755 0644
for file in module.prop config.sh release.sh webui.sh frpc.toml.example; do
  set_perm "$MODPATH/$file" 0 0 0644
done
for file in service.sh update.sh customize.sh "system/bin/$binary"; do
  set_perm "$MODPATH/$file" 0 0 0755
done
set_perm "$target" 0 0 0600
ui_print "- Installed $binary $FRP_VERSION"
