# Run the offline test harness in an OpenWrt container.
# Usage:  pwsh test\run.ps1   (or right-click > Run with PowerShell)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$image = 'openwrt/rootfs:x86-64-24.10.7'
docker run --rm -v "${repo}:/app" $image sh /app/test/run.sh
