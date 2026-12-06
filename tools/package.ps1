<#
  Makes a folder ready to play from a release build of this repository:

    <Out>\Clancy.cmd, launcher.ps1       the launcher (launcher\)
    <Out>\bin\clancy.exe                 target\release\clancy.exe
    <Out>\bin\shader-replace\            target\shader-replace (both heap sizes)
    <Out>\bin\D3D12\                     to fill: the Agility SDK (below)
    <Out>\bin\fsr\                       optional: AMD FidelityFX (below)
    <Out>\README.txt

  Nothing from the game and no third-party binary is copied: the two folders
  to fill get a note of where their files come from.

  Usage:  cargo build --release -p clancy
          powershell -ExecutionPolicy Bypass -File tools\package.ps1 -Out C:\Games\Clancy
#>
param([Parameter(Mandatory = $true)][string]$Out)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$exe = Join-Path $repo 'target\release\clancy.exe'
$replace = Join-Path $repo 'target\shader-replace'
if (-not (Test-Path -LiteralPath $exe)) { throw "no ${exe}: run 'cargo build --release -p clancy' first" }
if (-not (Test-Path -LiteralPath $replace)) { throw "no ${replace}: the release build makes it" }

$bin = Join-Path $Out 'bin'
New-Item -ItemType Directory -Force $bin, (Join-Path $bin 'D3D12'), (Join-Path $bin 'fsr') | Out-Null
Copy-Item -LiteralPath $exe -Destination $bin -Force
$target = Join-Path $bin 'shader-replace'
if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
Copy-Item -LiteralPath $replace -Destination $target -Recurse
$launcherFiles = 'Clancy.cmd', 'launcher.ps1', 'install-deps.cmd', 'install-deps.ps1' | ForEach-Object { Join-Path $repo "launcher\$_" }
Copy-Item -LiteralPath $launcherFiles -Destination $Out -Force
# The license (GPL-3.0-or-later) and where the code came from, with every copy.
Copy-Item -LiteralPath (Join-Path $repo 'LICENSE'), (Join-Path $repo 'NOTICE') -Destination $Out -Force

$agility = @'
install-deps.cmd (in the folder above) puts them here: it downloads them from
nuget.org and checks their SHA-256 and Microsoft's signature. By hand:
D3D12Core.dll and d3d12SDKLayers.dll of Microsoft's Agility SDK
1.620.2: the NuGet package Microsoft.Direct3D.D3D12, version 1.620.2
(https://www.nuget.org/packages/Microsoft.Direct3D.D3D12/1.620.2), folder
build\native\bin\x64 inside the .nupkg (a zip). Without them no device is made.
'@
$fsr = @'
Optional. install-deps.cmd (in the folder above) puts them here: it downloads
them from AMD's GitHub and checks their SHA-256 and AMD's signature. By hand,
for FSR as anti-aliasing: amd_fidelityfx_loader_dx12.dll and
amd_fidelityfx_upscaler_dx12.dll (and amd_fidelityfx_framegeneration_dx12.dll
for its frame generation) from AMD's FidelityFX SDK, folder
Kits\FidelityFX\signedbin (https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK).
Without them the game's own anti-aliasing is used.
'@
[IO.File]::WriteAllText((Join-Path $bin 'D3D12\WHAT-GOES-HERE.txt'), $agility)
[IO.File]::WriteAllText((Join-Path $bin 'fsr\WHAT-GOES-HERE.txt'), $fsr)

$readme = @'
Clancy - ready to play

1. Double-click install-deps.cmd: it downloads the DirectX 12 Agility SDK
   (required) and AMD FSR (optional) from Microsoft's and AMD's own servers
   into bin\D3D12 and bin\fsr, and checks every file (or use the launcher's
   Get it buttons).
2. Double-click Clancy.cmd, pick the folder of your own copy of the game
   (the one with game_scarlett_master.exe), choose the options, Play.
3. The first start translates every shader: input is held until the counter
   at the top of the window reaches 100%. Later starts read the cache.

Saves and settings go to data\, the shader cache to cache\, the log to
logs\play.log. F10 opens the settings menu, F9 the performance panel.
No game files are included or needed beyond your own copy.
'@
[IO.File]::WriteAllText((Join-Path $Out 'README.txt'), $readme)
"Ready: $Out (run install-deps.cmd there before playing)"
