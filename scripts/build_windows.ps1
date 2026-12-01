# Build the Windows packages: the Flutter Windows build with the bun backend, a bun runtime and
# the web version next to synetheon.exe (backend\, bun\bun.exe, web\), then
#   dist\synetheon-windows-x64.zip              portable
#   dist\Synetheon-Setup-<version>-x64.exe      installer (Inno Setup; skipped when iscc is missing)
#   dist\Synetheon-<version>-x64.msix           MSIX (Windows SDK makeappx + signtool; skipped without the SDK)
# The MSIX is signed with $env:WINDOWS_PFX (base64 of a .pfx) and $env:WINDOWS_PFX_PASSWORD when
# given; otherwise with a self-signed certificate, exported next to it as Synetheon-test.cer.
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

Write-Host "==> web version (served at /app/ by the backend)"
Push-Location $AppSrc
flutter build web --release --base-href /app/ --no-web-resources-cdn
if ($LASTEXITCODE -ne 0) { throw "flutter web build failed" }
Pop-Location
Copy-Item -Recurse (Join-Path $AppSrc "build\web") (Join-Path $Out "web")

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

# --- Version (pubspec: 1.2.3+4 → 1.2.3) ---
$Version = ((Select-String -Path (Join-Path $AppSrc "pubspec.yaml") -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value)

# --- Installer (Inno Setup) ---
$Iscc = (Get-Command iscc -ErrorAction SilentlyContinue).Source
if (-not $Iscc) { $Iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1 }
if ($Iscc) {
  Write-Host "==> installer"
  & $Iscc "/DAppVersion=$Version" "/DSourceDir=$Out" "/DOutputDir=$Dist" (Join-Path $PSScriptRoot "synetheon.iss")
  if ($LASTEXITCODE -ne 0) { throw "iscc failed" }
} else {
  Write-Host "==> installer skipped (Inno Setup not found)"
}

# --- MSIX ---
$Kits = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\makeappx.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
if ($Kits) {
  Write-Host "==> msix"
  $Bin = Split-Path $Kits.FullName
  $Layout = Join-Path $Dist "msix-layout"
  if (Test-Path $Layout) { Remove-Item -Recurse -Force $Layout }
  Copy-Item -Recurse $Out $Layout
  Copy-Item -Recurse (Join-Path $AppSrc "windows\msix\Assets") (Join-Path $Layout "Assets")

  # The certificate decides the publisher written into the manifest
  $Pfx = Join-Path $Dist "signing.pfx"
  if ($env:WINDOWS_PFX) {
    [IO.File]::WriteAllBytes($Pfx, [Convert]::FromBase64String($env:WINDOWS_PFX))
    $Password = $env:WINDOWS_PFX_PASSWORD
    $Cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($Pfx, $Password)
    $Publisher = $Cert.Subject
  } else {
    # A value with a comma ("Co., Ltd.") must be quoted in a distinguished name
    $Publisher = 'CN="Shanghai Punovia Technology Co., Ltd.", O="Shanghai Punovia Technology Co., Ltd.", C=CN'
    $Password = "synetheon-test"
    $Cert = New-SelfSignedCertificate -Type Custom -Subject $Publisher -KeyUsage DigitalSignature -FriendlyName "Synetheon test signing" `
      -CertStoreLocation "Cert:\CurrentUser\My" -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")
    Export-PfxCertificate -Cert $Cert -FilePath $Pfx -Password (ConvertTo-SecureString $Password -Force -AsPlainText) | Out-Null
    Export-Certificate -Cert $Cert -FilePath (Join-Path $Dist "Synetheon-test.cer") | Out-Null
  }
  $Manifest = (Get-Content (Join-Path $AppSrc "windows\msix\AppxManifest.xml") -Raw -Encoding UTF8) `
    -replace '__VERSION__', "$Version.0" -replace '__PUBLISHER__', [Security.SecurityElement]::Escape($Publisher)
  [IO.File]::WriteAllText((Join-Path $Layout "AppxManifest.xml"), $Manifest, (New-Object System.Text.UTF8Encoding $false))

  $Msix = Join-Path $Dist "Synetheon-$Version-x64.msix"
  if (Test-Path $Msix) { Remove-Item -Force $Msix }
  & (Join-Path $Bin "makeappx.exe") pack /d $Layout /p $Msix /o
  if ($LASTEXITCODE -ne 0) { throw "makeappx failed" }
  & (Join-Path $Bin "signtool.exe") sign /fd SHA256 /a /f $Pfx /p $Password /tr http://timestamp.digicert.com /td SHA256 $Msix
  if ($LASTEXITCODE -ne 0) { throw "signtool failed" }
  Remove-Item -Force $Pfx
  Remove-Item -Recurse -Force $Layout
  Write-Host "==> built $Msix"
} else {
  Write-Host "==> msix skipped (Windows SDK not found)"
}
