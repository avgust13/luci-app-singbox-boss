# Build + run the local LuCI test container, then open the browser.
#   pwsh test\ui.ps1
# Login: root, empty password.  Stop: docker rm -f sbb-luci
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$port = 18080
Push-Location $repo
try {
	Write-Host "Building image (first build pulls packages, ~2 min)..."
	docker build -f test/Dockerfile -t sbb-luci .
	docker rm -f sbb-luci 2>$null | Out-Null
	docker run -d --name sbb-luci -p "127.0.0.1:${port}:80" sbb-luci | Out-Null
	Write-Host "Waiting for LuCI to come up..."
	$ok = $false
	for ($i = 0; $i -lt 30; $i++) {
		Start-Sleep -Seconds 2
		$code = (curl.exe -s -m 5 -o NUL -w "%{http_code}" "http://127.0.0.1:${port}/cgi-bin/luci/" 2>$null)
		if ($code -eq '200' -or $code -eq '403') { $ok = $true; break }
	}
	if ($ok) {
		Write-Host "LuCI is up: http://localhost:${port}/   (login: root, empty password)"
		Write-Host "App menu: Services -> Sing-Box Boss"
		Start-Process "http://localhost:${port}/cgi-bin/luci/admin/services/singbox-boss"
	} else {
		Write-Host "LuCI did not respond in time. Check: docker logs sbb-luci"
	}
	Write-Host "Stop with: docker rm -f sbb-luci"
} finally {
	Pop-Location
}
