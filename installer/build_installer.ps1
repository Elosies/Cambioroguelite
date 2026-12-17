<#
.SYNOPSIS
  Exports the Cambio demo from Godot and packages it with Inno Setup.

.EXAMPLE
  .\installer\build_installer.ps1 -Godot "C:\Tools\Godot\Godot_v4.8-stable_win64.exe" -Version 0.1.0
#>
param(
    [string]$Godot = $env:GODOT,
    [string]$Iscc = $env:ISCC,
    [string]$Version = "0.1.0"
)

$ErrorActionPreference = "Stop"
$projectDir = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $projectDir "build"
$exportDir = Join-Path $buildDir "windows"

if (-not $Godot) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    throw "Godot executable not found. Pass -Godot <path> or set the GODOT environment variable."
}

if (-not $Iscc) {
    $candidates = @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    )
    $Iscc = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Iscc -or -not (Test-Path $Iscc)) {
    throw "Inno Setup compiler (ISCC.exe) not found. Install Inno Setup 6, pass -Iscc <path>, or set the ISCC environment variable."
}

if (Test-Path $exportDir) { Remove-Item $exportDir -Recurse -Force }
New-Item -ItemType Directory -Path $exportDir -Force | Out-Null
# Keep Godot from importing the exported files back into the project.
New-Item -ItemType File -Path (Join-Path $buildDir ".gdignore") -Force | Out-Null

Write-Host "Exporting game with Godot..."
& $Godot --headless --path $projectDir --export-release "CambioWindows" (Join-Path $exportDir "Cambio.exe")
if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $exportDir "Cambio.exe"))) {
    throw "Godot export failed. Make sure the Windows export templates for your Godot version are installed."
}

Write-Host "Compiling installer with Inno Setup..."
& $Iscc "/DAppVersion=$Version" (Join-Path $PSScriptRoot "cambio.iss")
if ($LASTEXITCODE -ne 0) { throw "Inno Setup compilation failed." }

Write-Host "Installer created in $(Join-Path $buildDir 'installer')"
