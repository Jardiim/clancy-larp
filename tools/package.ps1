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
$launcherFiles = 'Clancy.cmd', 'launcher.ps1', 'install-deps.cmd', 'install-deps.ps1', 'nvidia-shader-heap.cmd' | ForEach-Object { Join-Path $repo "launcher\$_" }
Copy-Item -LiteralPath $launcherFiles -Destination $Out -Force
# The license (GPL-3.0-or-later) and where the code came from, with every copy.
Copy-Item -LiteralPath (Join-Path $repo 'LICENSE'), (Join-Path $repo 'NOTICE'), (Join-Path $repo 'VERSION') -Destination $Out -Force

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
Clancy - how to install and play   (em portugues: LEIA-ME.txt)
================================

Clancy runs the Xbox Series game on Windows, using YOUR copy of the game
(the folder with game_scarlett_master.exe). The game is not included.

1. Double-click  install-deps.cmd
   It downloads DirectX 12 (from Microsoft) and FSR (from AMD) and checks the
   files are the genuine ones. When it says "Done.", press a key.
   You only do this once.

2. NVIDIA cards only (GeForce GTX / RTX) - DO NOT SKIP:
   right-click  nvidia-shader-heap.cmd  > Run as administrator, once.
   It raises the driver's shader heap for clancy.exe to 2048 MB. Without it
   the game closes after a while with "Device Lost" (0x887A0005).
   AMD and Intel cards skip this step.

3. Double-click  Clancy.cmd
   On the "Game" page, press "Browse..." and pick the folder of your copy of
   the game. In the "Status" panel every dot should turn green.

4. Press  PLAY

   The first time takes 10 to 30 minutes: Clancy prepares the game's shaders
   for your graphics card (a counter shows at the top of the window). This
   happens only once; afterwards the game starts in seconds.

If Windows says "Windows protected your PC": click "More info", then
"Run anyway".

In the game: F10 opens Clancy's menu, F9 shows the performance panel.
Your saves stay in the data\ folder here.

Full guide and help: https://github.com/ka1qux/clancy-larp#install-and-play
'@
[IO.File]::WriteAllText((Join-Path $Out 'README.txt'), $readme)
# The same in Portuguese, UTF-8 with a byte-order mark so Notepad shows its accents.
$leia = [IO.File]::ReadAllText((Join-Path $repo 'launcher\LEIA-ME.txt'), [Text.Encoding]::UTF8)
[IO.File]::WriteAllText((Join-Path $Out 'LEIA-ME.txt'), $leia, [Text.UTF8Encoding]::new($true))
"Ready: $Out (run install-deps.cmd there before playing)"
