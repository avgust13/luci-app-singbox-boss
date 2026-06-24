# On-device recon (Milestone 1) + manual chain proof (Milestone 2)

Run these on the MT3000 over SSH **before** relying on the app. They confirm the assumptions the
generator and kill switch are built on.

## Milestone 1 — recon

```sh
# OpenWrt base + board
cat /etc/openwrt_release ; ubus call system board ; uname -a

# sing-box: present? which version? (MUST be >= 1.11 for the schema this app emits)
which sing-box ; sing-box version
opkg list-installed | grep -i sing-box

# how is the service wired? confirm it reads /etc/sing-box/config.json
ls -l /etc/init.d/sing-box ; head -40 /etc/init.d/sing-box
uci show sing-box 2>/dev/null            # some packages keep conffile path here
ls -l /etc/sing-box/ 2>/dev/null

# firewall + kernel bits we depend on
which fw4 ; fw4 --version 2>/dev/null
ls -l /etc/nftables.d/ 2>/dev/null
[ -e /dev/net/tun ] && echo "TUN ok" || echo "TUN MISSING (install kmod-tun)"

# ucode runtime for the rpcd backend
which ucode ; opkg list-installed | grep -E 'rpcd-mod-ucode|ucode-mod-(fs|uci|ubus)'

# LAN bridge name (the kill switch defaults to br-lan) and the WAN device
ip -o link show | awk -F': ' '{print $2}'
uci show network.lan ; uci show network.wan

# is LuCI enabled on this GL firmware? (the app lives in LuCI)
opkg list-installed | grep -i luci-base ; ls /www/luci-static/ 2>/dev/null

# space / RAM
df -h ; free -m
```

Confirm / decide:
- [ ] `sing-box version` ≥ 1.11. If 1.12+, watch for **DNS schema** deprecation warnings in step below.
- [ ] `/etc/init.d/sing-box` (or its UCI) points at `/etc/sing-box/config.json`. If not, note the real path.
- [ ] `fw4` present (firewall4 / nftables), `/etc/nftables.d/` auto-included.
- [ ] `/dev/net/tun` exists (else `opkg install kmod-tun`).
- [ ] `rpcd-mod-ucode` + `ucode-mod-fs/uci/ubus` installed (else `opkg install` them).
- [ ] LAN bridge device name (set it on the Kill Switch page if not `br-lan`).
- [ ] LuCI reachable.

## Milestone 2 — manual chain proof

Validate the **target config shape** by hand before trusting the generator. Edit
`docs/config.full-chain.example.json` with real BlancVPN + VLESS/Reality credentials, then:

```sh
# copy your edited example into place (back up anything existing first)
cp /etc/sing-box/config.json /etc/sing-box/config.json.bak 2>/dev/null
cp config.full-chain.example.json /etc/sing-box/config.json

# 1) structural validation — must pass
sing-box check -c /etc/sing-box/config.json

# 2) run it
/etc/init.d/sing-box restart
logread -e sing-box | tail -n 50

# 3) chain works? the egress IP should be the VLESS exit, not your ISP
uclient-fetch -qO- https://icanhazip.com ; echo

# 4) DNS does not leak (run a leak test from a LAN client; expect only the chain's resolver)

# 5) kill-switch sanity (after enabling it in the app):
#    stop sing-box, confirm a LAN client loses WAN but router admin/SSH still work
/etc/init.d/sing-box stop
#    ... test from a client ...
/etc/init.d/sing-box start
```

If `sing-box check` reports DNS-server deprecation on 1.12+, update
`root/usr/share/ucode/singbox-boss/lib.uc → generateConfig()` to emit the typed DNS-server form
(`{ "type": "https", "server": "1.1.1.1", "detour": "vless-active" }`) instead of the `address` string.

The example mirrors exactly what `generateConfig()` produces for `full_chain` mode, so a passing
manual proof means the generator's output will pass too.
