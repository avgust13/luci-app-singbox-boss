# luci-app-singbox-boss

A lightweight **LuCI app** for GL.iNet MT3000 / Beryl AX (OpenWrt 24.x) that configures and
operates a **sing-box** proxy chain without hand-editing JSON:

```
LAN/Wi-Fi client → MT3000 (sing-box, transparent TUN) → BlancVPN → VLESS/Reality → Internet
```

It generates the sing-box config from UCI, validates it with `sing-box check`, restarts the service
with **backup + 60-second emergency rollback**, and manages DNS, per-domain routing, and a firewall
kill switch — all from the LuCI UI under **Services → Sing-Box Boss**.

## How the chain works

Both hops are sing-box outbounds. The chain is built with sing-box's **`detour`**: the VLESS/Reality
outbound is dialed *through* the BlancVPN outbound.

```
Mode         Outbounds emitted        route.final     VLESS detour
direct       (none)                   direct          —
blancvpn     blancvpn                 blancvpn        —
vless        vless-active             vless-active    —
full_chain   blancvpn + vless-active  vless-active    blancvpn   ← target
```

Targets **sing-box ≥ 1.11** schema idioms: `block` → route `action:reject`, `dns` →
`action:hijack-dns`, inbound sniff → `action:sniff`. WireGuard is *not* used (both hops are proxies).

## Layout

```
Makefile                                            OpenWrt/LuCI package (include luci.mk)
htdocs/luci-static/resources/
  singbox-boss/api.js                               shared rpc.declare() wrappers
  view/singbox-boss/*.js                            dashboard, chain, blancvpn, servers, rules, dns, killswitch, logs
root/usr/share/rpcd/ucode/luci.singbox-boss         rpcd backend (ubus object luci.singbox-boss)
root/usr/share/ucode/singbox-boss/lib.uc            config generator + outbound builders + share-link parsers
root/usr/share/singbox-boss/rollback-timer.sh       detached 60s emergency-rollback watcher
root/usr/share/luci/menu.d/…                         menu entries
root/usr/share/rpcd/acl.d/…                          ACL
root/etc/config/singbox-boss                        UCI defaults / data model
root/etc/uci-defaults/90-luci-app-singbox-boss      first-run setup
scripts/{install,uninstall,deploy}.sh               raw-file deploy helpers (dev loop)
docs/recon.md                                        Milestone-1 on-device checklist + Milestone-2 manual proof
docs/config.full-chain.example.json                 hand-written target config (what the generator emits)
```

## Backend (ubus object `luci.singbox-boss`)

`get_status`, `preview_config`, `validate`, `apply`, `confirm`, `rollback`,
`service_{start,stop,restart,reload}`, `get_logs`, `connectivity_check`, `public_ip`,
`killswitch_{enable,disable}`, `import_subscription`, `singbox_generate`.

Settings CRUD is handled directly by the LuCI form views over UCI (ACL grants `uci:[singbox-boss]`);
the backend exposes **actions** only. `apply` does: build → `sing-box check` → backup current →
install → restart → sync kill switch → connectivity probe → arm 60s rollback timer.

## Install

### A. Build a package (.ipk) — recommended for release

Requires an **OpenWrt 24.10 SDK** on Linux/WSL (LuCI apps need the SDK + luci feed).

```sh
# inside an OpenWrt SDK checkout
cp -r luci-app-singbox-boss package/luci-app-singbox-boss
./scripts/feeds update -a && ./scripts/feeds install -a
make package/luci-app-singbox-boss/compile V=s
# install the resulting .ipk from bin/packages/.../ via: opkg install <file>.ipk
```

### B. Raw-file deploy — fast dev loop (no compile)

JS / ucode / UCI are interpreted, so you can copy the files straight onto the router:

```sh
# from a shell on your dev box (edit ROUTER first):
scripts/deploy.sh root@192.168.8.1          # scp the tree to /tmp/singbox-boss-src
ssh root@192.168.8.1 'sh /tmp/singbox-boss-src/scripts/install.sh'
```

`install.sh` copies into place, strips any CR line-endings, fixes perms, clears the LuCI cache and
reloads rpcd. Then open **LuCI → Services → Sing-Box Boss**. Uninstall with `scripts/uninstall.sh`
(add `--purge` to also remove `/etc/config/singbox-boss`).

> Dependencies (installed automatically by the .ipk, install manually for raw deploy):
> `sing-box firewall4 kmod-tun rpcd-mod-ucode ucode-mod-fs ucode-mod-uci ucode-mod-ubus`.

## First run

1. **Recon** the device — see [docs/recon.md](docs/recon.md). Confirm sing-box version (**≥ 1.11**),
   that `/etc/init.d/sing-box` reads `/etc/sing-box/config.json`, LuCI is enabled, and the LAN bridge
   name (`br-lan`).
2. **Chain Builder** — pick `full_chain`, enable the chain.
3. **BlancVPN** — pick the protocol BlancVPN gave you and fill credentials.
4. **Servers** — add your VLESS/Reality server (or paste a `vless://` link / subscription URL).
   Select it as the active server on the Chain Builder.
5. **Dashboard → Apply chain** — validates, restarts, and starts a 60s countdown. Click **Keep
   changes** once you confirm you still have connectivity; otherwise it auto-rolls-back.
6. **Kill Switch** — enable it once the chain works.

## Security

- LuCI session auth + LAN-only binding are reused (no extra port, no custom auth). The ACL scopes the
  rpcd object and UCI to authenticated admin.
- Secrets (UUID / passwords / keys) are masked in the UI, stored only in root-only UCI, and written
  to `/etc/sing-box/config.json` with mode `600`. The kill-switch firewall include is dry-run checked
  (`fw4 check`) before it is ever loaded, so a bad rule cannot brick the firewall or lock you out.
- The kill switch never touches the router **input** path, so admin UI / SSH / DHCP / DNS-to-router
  stay reachable from LAN.

## Known caveats / things to verify on-device

- **sing-box 1.12+ DNS schema**: the generator emits the 1.11 `address`-string DNS server form, which
  still loads (deprecated) on 1.12. If `sing-box check` warns, the generator (`lib.uc → generateConfig`)
  needs the typed-server update. Run the Milestone-2 proof first.
- **Kill switch interface names**: defaults assume `br-lan` and `singbox0`. Adjust on the Kill Switch
  page if your LAN bridge differs. The forward-drop approach is validated by `fw4 check`, but confirm
  the no-leak behaviour on-device (stop sing-box, verify a LAN client loses WAN while admin stays up).
- **GL.iNet firmware**: ensure GL's own VPN/clash features are off to avoid routing conflicts, and
  that `/etc/init.d/sing-box` uses `/etc/sing-box/config.json` (some builds differ).
