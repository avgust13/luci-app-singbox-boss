#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Raw-file installer. Run ON THE ROUTER from the unpacked source dir, e.g.:
#   sh /tmp/singbox-boss-src/scripts/install.sh
set -e

SRC="$(cd "$(dirname "$0")/.." && pwd)"
echo "Installing luci-app-singbox-boss from $SRC"

# 1. copy the root/ tree into /
cp -a "$SRC/root/." /

# 2. copy the web assets
mkdir -p /www/luci-static
cp -a "$SRC/htdocs/luci-static/." /www/luci-static/

# 3. strip any CR line-endings from interpreted files (safety on Windows-edited trees)
for f in \
	/usr/share/singbox-boss/*.sh \
	/usr/share/ucode/singbox-boss/*.uc \
	/usr/share/rpcd/ucode/luci.singbox-boss \
	/etc/uci-defaults/90-luci-app-singbox-boss ; do
	[ -f "$f" ] && sed -i 's/\r$//' "$f"
done

# 4. permissions
chmod 0755 /usr/share/singbox-boss/*.sh 2>/dev/null || true
chmod 0755 /usr/share/rpcd/ucode/luci.singbox-boss 2>/dev/null || true
mkdir -p /etc/sing-box

# 5. default config if missing
[ -f /etc/config/singbox-boss ] || cp "$SRC/root/etc/config/singbox-boss" /etc/config/singbox-boss

# 6. clear LuCI cache + reload rpcd so the new ubus object registers
rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null || true
/etc/init.d/rpcd reload

echo
echo "Done. Open LuCI -> Services -> Sing-Box Boss"
echo "If the menu is missing, hard-refresh the browser (cache)."
