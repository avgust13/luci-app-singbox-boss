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

# 3. strip any CR line-endings from interpreted files (safety on Windows-edited trees).
#    Use tr, not `sed 's/\r$//'`: busybox sed treats \r as a literal 'r' and would
#    leave the CRs in place, which breaks ucode/shell parsing.
for f in \
	/usr/share/singbox-boss/*.sh \
	/usr/share/ucode/singbox-boss/*.uc \
	/usr/share/rpcd/ucode/luci.singbox-boss \
	/etc/uci-defaults/90-luci-app-singbox-boss ; do
	[ -f "$f" ] && { tr -d '\r' < "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }
done

# 4. permissions
chmod 0755 /usr/share/singbox-boss/*.sh 2>/dev/null || true
chmod 0755 /usr/share/rpcd/ucode/luci.singbox-boss 2>/dev/null || true
mkdir -p /etc/sing-box

# 5. default config if missing
[ -f /etc/config/singbox-boss ] || cp "$SRC/root/etc/config/singbox-boss" /etc/config/singbox-boss

# 6. run first-run setup: data-model migration, subscription cron, LuCI cache
#    clear, and rpcd restart (so the luci.singbox-boss ubus object registers).
sh /etc/uci-defaults/90-luci-app-singbox-boss || true

# 7. self-check: confirm the backend compiles and the ubus object registered,
#    so a broken deploy fails here instead of as a -32000 "Object not found" in the UI.
echo
echo "=== verify: rpcd backend ==="
if ! ucode -R /usr/share/rpcd/ucode/luci.singbox-boss >/tmp/sbb-compile.err 2>&1; then
	echo "FAIL  /usr/share/rpcd/ucode/luci.singbox-boss does not compile:"
	cat /tmp/sbb-compile.err
	exit 1
fi
i=0
while [ $i -lt 5 ]; do
	ubus list | grep -q '^luci.singbox-boss$' && break
	sleep 1
	i=$((i + 1))
done
if ubus list | grep -q '^luci.singbox-boss$'; then
	echo "OK  luci.singbox-boss is registered"
else
	echo "FAIL  luci.singbox-boss did not register; check: logread | grep -i ucode"
	exit 1
fi

echo
echo "Done. Open LuCI -> Services -> Sing-Box Boss"
echo "If the menu is missing, hard-refresh the browser (cache)."
