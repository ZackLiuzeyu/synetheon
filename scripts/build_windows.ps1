# Build dist\synetheon-windows-x64.zip: the Flutter Windows build with the bun backend and a
# bun runtime next to synetheon.exe (backend\, bun\bun.exe), so it runs on its own.
#
#   powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
# Needs: flutter, bun, Visual Studio 2022 with "Desktop development with C++".
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$AppSrc = Join-Path $Root "app"
$Backend = Join-Path $Root "backend"
$Dist = Join-Path $Root "dist"

$Bun = if ($env:BUN) { $env:BUN } else { (Get-Command bun -ErrorAction Stop).Source }
Write-Host "==> bun: $Bun ($(& $Bun --version))"

Push-Location $Backend
& $Bun install --frozen-lockfile --production
if ($LASTEXITCODE -ne 0) { throw "bun install failed" }
Pop-Location

Write-Host "==> flutter build windows --release"
Push-Location $AppSrc
flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw "flutter build failed" }
Pop-Location

$Built = Join-Path $AppSrc "build\windows\x64\runner\Release"
$Out = Join-Path $Dist "synetheon-windows-x64"
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
New-Item -ItemType Directory -Force -Path $Dist | Out-Null
Copy-Item -Recurse $Built $Out

Write-Host "==> embedding backend"
$Exclude = @(".git", ".github", "tests", ".multiagents")
robocopy $Backend (Join-Path $Out "backend") /E /NFL /NDL /NJH /NJS /XD $Exclude /XF "*.bak" | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }
$global:LASTEXITCODE = 0
New-Item -ItemType Directory -Force -Path (Join-Path $Out "bun") | Out-Null
Copy-Item $Bun (Join-Path $Out "bun\bun.exe")
Copy-Item (Join-Path $AppSrc "assets\licenses\bun-LICENSE.md") (Join-Path $Out "bun\LICENSE.md")
Copy-Item (Join-Path $Root "LICENSE"), (Join-Path $Root "NOTICE.md") $Out

$Zip = Join-Path $Dist "synetheon-windows-x64.zip"
if (Test-Path $Zip) { Remove-Item -Force $Zip }
Compress-Archive -Path $Out -DestinationPath $Zip
Write-Host "==> built $Zip (run synetheon.exe inside)"
