#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Remove the raw-file install. Run ON THE ROUTER.
#   sh uninstall.sh            keep /etc/config/singbox-boss
#   sh uninstall.sh --purge    also delete the config

rm -rf /www/luci-static/resources/view/singbox-boss
rm -f  /www/luci-static/resources/singbox-boss/api.js
rmdir  /www/luci-static/resources/singbox-boss 2>/dev/null || true
rm -f  /usr/share/rpcd/ucode/luci.singbox-boss
rm -rf /usr/share/ucode/singbox-boss
rm -rf /usr/share/singbox-boss
rm -f  /usr/share/luci/menu.d/luci-app-singbox-boss.json
rm -f  /usr/share/rpcd/acl.d/luci-app-singbox-boss.json

# remove kill-switch firewall include if present
if [ -f /etc/nftables.d/30-singbox-boss-ks.nft ]; then
	rm -f /etc/nftables.d/30-singbox-boss-ks.nft
	/sbin/fw4 reload 2>/dev/null || true
fi

[ "$1" = "--purge" ] && rm -f /etc/config/singbox-boss

rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null || true
/etc/init.d/rpcd reload

echo "Uninstalled luci-app-singbox-boss. (The sing-box package itself was left intact.)"
