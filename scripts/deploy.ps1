# SPDX-License-Identifier: GPL-2.0-only
#
# Dev-host helper (Windows / PowerShell): copy the source tree to the router
# over SSH, run install.sh remotely, then verify the rpcd backend registered.
#
# Mirrors scripts/deploy.sh. Uses the OpenSSH client (ssh.exe) and tar.exe that
# ship with Windows 10/11. Copies via a tar stream over ssh rather than scp,
# because Windows scp speaks SFTP and OpenWrt/dropbear has no sftp-server.
#
# Usage:
#   .\scripts\deploy.ps1                       # default root@192.168.8.1
#   .\scripts\deploy.ps1 root@192.168.8.1
#   .\scripts\deploy.ps1 -Target root@10.0.0.1
#
# You will be prompted for the router password ~2 times (copy, then install).
# Set up an SSH key (see the note at the bottom of this file) to avoid prompts.

[CmdletBinding()]
param(
    [string]$Target = "root@192.168.8.1"
)

$ErrorActionPreference = "Stop"

# Fail early if the OpenSSH client isn't available.
foreach ($exe in 'ssh', 'tar') {
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) {
        throw "'$exe' not found on PATH. It ships with Windows 10/11; for ssh " +
              "enable Settings -> System -> Optional features -> OpenSSH Client."
    }
}

# Repo root = parent of this script's directory.
$Src  = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Dest = "/tmp/singbox-boss-src"

Write-Host "Deploying $Src -> ${Target}:$Dest" -ForegroundColor Cyan

# 1. Copy the source tree to the router as a tar stream over ssh.
#
#    Why not scp? Windows' bundled scp speaks the SFTP protocol, but
#    OpenWrt/dropbear ships no sftp-server, so scp dies with
#    "/usr/libexec/sftp-server: not found". A tar stream needs only ssh on
#    this side and busybox tar on the router (already present).
#
#    The pipeline is written to a temp .cmd and run by cmd.exe so that cmd
#    pipes RAW BYTES between tar and ssh -- a PowerShell pipe would corrupt
#    the binary tar stream by re-encoding it as text -- and so we sidestep
#    PowerShell's nested-quote mangling.
$copyLines = @(
    '@echo off',
    ("tar --format=ustar -cf - -C `"$Src`" root htdocs scripts | " +
     "ssh $Target `"rm -rf $Dest && mkdir -p $Dest && tar -xf - -C $Dest`"")
)
$batFile = Join-Path $env:TEMP "sbb-deploy-$PID.cmd"
Set-Content -LiteralPath $batFile -Value $copyLines -Encoding ASCII
try {
    & $batFile
    if ($LASTEXITCODE -ne 0) { throw "tar-over-ssh copy failed with exit code $LASTEXITCODE" }
}
finally {
    Remove-Item -LiteralPath $batFile -ErrorAction SilentlyContinue
}

# 3. Run the installer and immediately verify the ubus object registered,
#    all in one SSH session (one password prompt).
$remote = @'
sh /tmp/singbox-boss-src/scripts/install.sh || exit 1
echo
echo "--- get_status ---"
ubus call luci.singbox-boss get_status 2>/dev/null || true
'@
# Strip any CR so the remote ash shell never sees a stray '\r' (in case this
# file was saved with Windows CRLF line endings).
$remote = $remote -replace "`r", ""
ssh $Target $remote
if ($LASTEXITCODE -ne 0) { throw "remote install/verify failed with exit code $LASTEXITCODE" }

Write-Host ""
Write-Host "Done. Reload LuCI -> Services -> Sing-Box Boss and try Import again." -ForegroundColor Green

# --- Optional: passwordless deploys ------------------------------------------
# Generate a key once (if you don't have one) and copy it to the router:
#
#   ssh-keygen -t ed25519                 # accept defaults
#   type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh root@192.168.8.1 `
#       "mkdir -p /etc/dropbear && cat >> /etc/dropbear/authorized_keys"
#
# After that, ssh/scp authenticate with the key and won't prompt.
