#!/bin/sh
# Config Generator - OpenWrt LuCI installer
# Repo: https://github.com/imcholis/config-generator-openwrt
# Usage:
#   wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/install.sh | sh
# Fallback (if GitHub raw is blocked):
#   wget -qO- https://cdn.jsdelivr.net/gh/imcholis/config-generator-openwrt@main/install.sh | sh

REPO="imcholis/config-generator-openwrt"
BRANCH="main"
BASES="https://raw.githubusercontent.com/$REPO/$BRANCH/files https://cdn.jsdelivr.net/gh/$REPO@$BRANCH/files"
INSTALL_FILES="usr/lib/lua/luci/model/generator_core.lua usr/lib/lua/luci/controller/generator.lua usr/lib/lua/luci/view/generator/index.htm"

if [ "$(id -u)" != "0" ]; then
  echo "Jalankan sebagai root (ssh root@router)." >&2
  exit 1
fi

fetch() {
  url="$1"; out="$2"
  if command -v wget >/dev/null 2>&1; then
    wget -q -O "$out" "$url" 2>/dev/null && return 0
  fi
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL -o "$out" "$url" 2>/dev/null && return 0
  fi
  return 1
}

BASE=""
for b in $BASES; do
  if fetch "$b/usr/lib/lua/luci/model/generator_core.lua" "/tmp/cg-probe.$$"; then
    BASE="$b"
    rm -f "/tmp/cg-probe.$$"
    break
  fi
done
if [ -z "$BASE" ]; then
  echo "Gagal mengunduh file. Cek koneksi internet router (GitHub/jsDelivr)." >&2
  exit 1
fi

for f in $INSTALL_FILES; do
  dest="/$f"
  mkdir -p "$(dirname "$dest")"
  if ! fetch "$BASE/$f" "$dest"; then
    echo "Gagal download: $f" >&2
    exit 1
  fi
  chmod 644 "$dest"
  echo "[ok] /$f"
done

HOOK_BLOCK_TMP="/tmp/cg-hook.$$"
if ! fetch "$BASE/etc/openclash/custom/akun_overlay_block.sh" "$HOOK_BLOCK_TMP"; then
  echo "Gagal download blok hook." >&2
  exit 1
fi

HOOK_DIR="/etc/openclash/custom"
HOOK="$HOOK_DIR/openclash_custom_overwrite.sh"
mkdir -p "$HOOK_DIR"

if [ ! -f "$HOOK" ]; then
  {
    echo '#!/bin/sh'
    cat "$HOOK_BLOCK_TMP"
    echo 'exit 0'
  } > "$HOOK"
  chmod 755 "$HOOK"
  echo "[ok] hook dibuat: $HOOK"
elif grep -q '# >>> config-generator' "$HOOK"; then
  echo "[ok] hook sudah ada, dilewati"
else
  cp "$HOOK" "$HOOK.bak"
  awk -v block="$HOOK_BLOCK_TMP" '
    { lines[NR] = $0; if ($0 ~ /^[[:space:]]*exit[[:space:]]+0[[:space:]]*$/) last = NR }
    END {
      for (i = 1; i <= NR; i++) {
        if (last && i == last) { while ((getline l < block) > 0) print l }
        print lines[i]
      }
      if (!last) { while ((getline l < block) > 0) print l }
    }
  ' "$HOOK" > "$HOOK.tmp"
  mv "$HOOK.tmp" "$HOOK"
  chmod 755 "$HOOK"
  echo "[ok] hook dipatch: $HOOK (backup: $HOOK.bak)"
fi
rm -f "$HOOK_BLOCK_TMP"

rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache

IP="$(uci -q get network.lan.ipaddr 2>/dev/null)"
[ -z "$IP" ] && IP="192.168.1.1"
echo ""
echo "Config Generator terpasang."
echo "Buka   : http://$IP/cgi-bin/luci/admin/services/generator"
echo "Menu   : Services -> Config Generator (refresh LuCI jika belum muncul)"
echo "Uninst : wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/uninstall.sh | sh"
echo "For educational purposes only."
