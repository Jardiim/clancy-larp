# Clancy

A compatibility layer that runs an Xbox Series title natively on Windows from
files the user supplies. Where the code came from is in [NOTICE](NOTICE).

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's developer
or publisher.

## Building

Windows 10/11 x64, the Rust toolchain named in `rust-toolchain.toml`, Visual
Studio 2022 C++ build tools and a Windows SDK (its `dxc.exe` compiles the
replacement shaders).

```powershell
cargo build --release -p clancy
```

Beside `target\release\clancy.exe` the program needs `D3D12\` with
`D3D12Core.dll` and `d3d12SDKLayers.dll` of the Agility SDK 1.620.2 (package
`Microsoft.Direct3D.D3D12` on nuget.org, `build/native/bin/x64`). The
replacement shaders are compiled by the build into `target\shader-replace`;
`CLANCY_SHADER_REPLACE` names that folder when the program runs elsewhere.

## Playing (the launcher)

`launcher\Clancy.cmd` opens a small window: the folder of your own copy of the
game, the console (Series X or S), the frame-rate cap, the anti-aliasing (the
game's own, or FSR at the render size when its DLLs are there) and whether the
picture is made at the screen's size. Its choices are kept in
`launcher\launcher.ini`. Run from this repository it uses
`target\release\clancy.exe`; `tools\package.ps1 -Out <folder>` makes a folder
ready to play from a release build (the layer, the replacement shaders, the
launcher, and notes on the two folders of third-party DLLs to fill).

## Running

```powershell
$env:CLANCY_DATA_DIR = '<folder for saves and settings>'
$env:CLANCY_CACHE_DIR = '<folder for the shader cache>'
clancy.exe run '<game folder>\game_scarlett_master.exe' --execute
```

The first start translates every shader; input is held until the pipeline
counter at the top of the window reaches 100%. Later starts read the cache.
`F10` opens the settings menu (frame-rate cap 30/40/60 and more). Every switch
is in [docs/environment-variables.md](docs/environment-variables.md).
