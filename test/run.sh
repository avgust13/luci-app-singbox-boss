#!/bin/sh
# Offline test harness — runs INSIDE the openwrt/rootfs container, repo at /app.
#   docker run --rm -v "<repo>:/app" openwrt/rootfs:x86-64-24.10.7 sh /app/test/run.sh
#
# Prefers the opkg sing-box (musl build from the OpenWrt feed — same one the
# router would install), so config validation matches the target version.
cd /app
rc=0

echo "######## ensure sing-box (opkg feed build) ########"
mkdir -p /var/lock /var/run 2>/dev/null
if ! command -v sing-box >/dev/null 2>&1; then
	opkg update >/tmp/oupd 2>&1 || { echo "opkg update failed:"; tail -5 /tmp/oupd; }
	opkg install sing-box >/tmp/oinst 2>&1 || { echo "opkg install failed:"; tail -8 /tmp/oinst; }
fi
SB="$(command -v sing-box 2>/dev/null || echo /app/test/.bin/sing-box)"
echo "using: $SB"
"$SB" version | head -1 || { echo "cannot run sing-box"; exit 1; }

echo
echo "######## generate configs (lib.uc generateConfig) ########"
ucode -R /app/test/gen.uc || { echo "FATAL: generator crashed"; exit 1; }

echo
echo "######## sing-box check each scenario ########"
for j in /tmp/sbb-out/*.json; do
	[ -f "$j" ] || continue
	name=$(basename "$j" .json)
	if "$SB" check -c "$j" >/tmp/cerr 2>&1; then
		echo "  PASS  $name"
	else
		echo "  FAIL  $name"
		sed 's/^/          /' /tmp/cerr | head -6
		rc=1
	fi
done

echo
echo "######## rpcd backend load (best effort) ########"
cp -a /app/root/. / 2>/dev/null
if ucode -R /usr/share/rpcd/ucode/luci.singbox-boss >/tmp/rerr 2>&1; then
	echo "  PASS  luci.singbox-boss top-level loads"
else
	echo "  note  did not load in this minimal env:"
	sed 's/^/          /' /tmp/rerr | head -6
fi

echo
[ $rc -eq 0 ] && echo "==> GENERATOR + CHECK: ALL PASS" || echo "==> SOME CHECKS FAILED (rc=$rc)"
exit $rc
