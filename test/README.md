# Local testing on Windows (no router)

Both use Docker against the **same OpenWrt 24.10 + sing-box 1.12** your router runs, so what
passes here is what the router gets.

## 1. Config / generator harness  (fast, ~30 s)

Runs `lib.uc → generateConfig()` over many scenarios, validates each with real `sing-box check`,
and loads the rpcd backend to catch ucode errors.

```powershell
pwsh test\run.ps1
```

## 2. Full LuCI web UI in the browser

Runs the actual app UI so you can click through every page.

```powershell
pwsh test\ui.ps1
```

- Open **http://localhost:18080**  → login **root**, **empty password**
- Menu: **Services → Sing-Box Boss**
- Stop: `docker rm -f sbb-luci`

### Iterating on changes

Re-run `test\ui.ps1` (image layers are cached, rebuild is seconds). Or hot-copy without a rebuild:

```powershell
# UI (JS/CSS) — then hard-refresh the browser (Ctrl+F5):
docker cp htdocs/luci-static/resources sbb-luci:/www/luci-static/

# ucode backend — then restart rpcd:
docker cp root/usr/share/ucode/singbox-boss/lib.uc sbb-luci:/usr/share/ucode/singbox-boss/lib.uc
docker cp root/usr/share/rpcd/ucode/luci.singbox-boss sbb-luci:/usr/share/rpcd/ucode/
docker exec sbb-luci /etc/init.d/rpcd restart
```

### Notes / limits

- **"Validate"** works fully (real `sing-box check`). **"Apply" / "Start"** tries to launch
  sing-box with a TUN device; that needs `--privileged --device /dev/net/tun` and won't actually
  route traffic in a container — fine for exercising the UI, but live routing / kill-switch are only
  meaningful on the router.
- Networking trick: procd run as PID 1 flushes `eth0` and breaks Docker's port mapping, so the
  container starts the daemons by hand (`ubusd`, `rpcd`, `uhttpd`) and runs **procd as a plain
  daemon** just to provide the `system` ubus object LuCI's templates need. See `test/entrypoint.sh`.
- Image is x86-64; the router is aarch64. ucode / JS / UCI / config are arch-independent, so this is
  a faithful test of everything except the final on-device binary.
```
