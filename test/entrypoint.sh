#!/bin/sh
# Manual OpenWrt service stack for LuCI in a container.
# Running procd as PID 1 flushes eth0 (breaks Docker networking), so instead we
# start the daemons by hand and launch procd as a *plain daemon* — that still
# registers the `system` ubus object (LuCI theme templates need board/version
# info) but skips the preinit network flush, so Docker's eth0 IP stays intact.
mkdir -p /var/lock /var/run /var/state /tmp/run

ubusd &
sleep 1
procd &
sleep 2
rpcd &
sleep 1

rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null
[ -f /etc/uci-defaults/90-luci-app-singbox-boss ] && \
	sh /etc/uci-defaults/90-luci-app-singbox-boss >/dev/null 2>&1

if ubus list | grep -q '^system$'; then echo "OK: system ubus object present"
else echo "WARN: system ubus object missing"; fi
echo "OK: backend -> $(ubus list | grep singbox-boss)"
echo "==> LuCI on http://localhost:18080  (login: root, empty password)"

# uhttpd in foreground keeps the container alive and serves LuCI
exec uhttpd -f \
	-h /www \
	-x /cgi-bin \
	-u /ubus \
	-E /cgi-bin/luci \
	-p 0.0.0.0:80 \
	-t 60 -T 30 -k 20
