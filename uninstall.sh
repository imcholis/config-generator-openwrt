#!/bin/sh
# Config Generator - OpenWrt LuCI uninstaller
# Usage:
#   wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/uninstall.sh | sh
# Purge data (/etc/openclash/generator):
#   wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/uninstall.sh | sh -s -- --purge

if [ "$(id -u)" != "0" ]; then
  echo "Jalankan sebagai root (ssh root@router)." >&2
  exit 1
fi

PURGE=0
[ "$1" = "--purge" ] && PURGE=1

for f in \
  usr/lib/lua/luci/model/generator_core.lua \
  usr/lib/lua/luci/controller/generator.lua \
  usr/lib/lua/luci/view/generator/index.htm; do
  rm -f "/$f"
  echo "[ok] hapus /$f"
done
rmdir /usr/lib/lua/luci/view/generator 2>/dev/null

HOOK=/etc/openclash/custom/openclash_custom_overwrite.sh
if [ -f "$HOOK" ] && grep -q '# >>> config-generator' "$HOOK"; then
  awk '
    /# >>> config-generator/ { skip = 1; next }
    /# <<< config-generator/ { skip = 0; next }
    !skip { print }
  ' "$HOOK" > "$HOOK.tmp" && mv "$HOOK.tmp" "$HOOK"
  chmod 755 "$HOOK"
  echo "[ok] hook dibersihkan"
fi

if [ "$PURGE" = "1" ]; then
  rm -rf /etc/openclash/generator
  echo "[ok] data /etc/openclash/generator dihapus"
fi

rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
echo "Uninstall selesai. Refresh LuCI."
