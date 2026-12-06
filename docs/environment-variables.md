# CLI Commands & Environment Variables Reference

---

## 1. CLI Subcommands (`clancy.exe`)

| Command | Description |
|---|---|
| `clancy.exe run "<game_exe>" --execute [--console series-x\|series-s] [--stream-budget <MB>]` | Runs the title (normally invoked via `series-s.cmd` / `series-x.cmd`). |
| `clancy.exe nv-profile` | Shows the current NVIDIA driver shader heap (`0x001ABC0F`) setting for `clancy.exe` (no Admin needed). |
| `clancy.exe nv-profile --mb 2048` *(or `1024`)* | Creates/updates the `"Clancy (shader heap)"` NVIDIA driver profile (run from **Administrator** PowerShell/CMD). |
| `clancy.exe nv-profile --remove` | Removes the `"Clancy (shader heap)"` NVIDIA profile (requires Administrator). |
| `clancy.exe zip-logs` | Bundles `logs/*.log`, `options.ini`, `controls.ini`, `crashes.log`, and `settings.ini` into `Clancy\logs\clancy-logs-<timestamp>.zip` with your Windows username stripped out. |
| `clancy.exe config` | Displays active `CLANCY_GAME_DIR`, `CLANCY_CACHE_DIR`, and `CLANCY_DATA_DIR` paths. |

---

## 2. Environment Variables (`CLANCY_*`)

Set these in `Clancy\bin\launch.ps1` (or in your shell before running `clancy.exe run`):

### Input, Mouse & DualSense
| Variable | Values | Default | Description |
|---|---|---|---|
| `CLANCY_CONTROLS` | `auto`, `mnk`, `pad` | `auto` | `mnk` forces PC Mouse & Keyboard mode; `pad` disables Raw Input mouse capture; `auto` uses KB+M until a gamepad is used. |
| `CLANCY_MOUSE_SENS` | float (e.g. `1.0`, `1.5`) | `1.0` | Mouse look sensitivity multiplier (can also be set in `controls.ini`). |
| `CLANCY_MOUSE_INVERT_Y` | `0`, `1` | `0` | Inverts vertical mouse look when `1`. |
| `CLANCY_WHEEL_SCROLL_INVERT` | `0`, `1` | `0` | Inverts scroll-wheel weapon/radio cycling direction. |
| `CLANCY_VEHICLE_AUTO_CENTER` | `0`, `1` | `1` | Set `0` to disable camera auto-center nudge behavior. |
| `CLANCY_PROMPTS` | `auto`, `playstation`, `keys`, `xbox` | `auto` | In-game button icon style (`auto` = PlayStation symbols if DualSense/DS4 connected; `keys` = PC keyboard key caps). |
| `CLANCY_DS_TRIGGERS` | `0`, `1` | `0` (`1` in `launch.ps1`) | Enables DualSense adaptive triggers over USB & Bluetooth. |
| `CLANCY_DS_TRIGGER_RUMBLE` | `0`, `1` | `0` | Mirrors controller rumble onto DualSense triggers. |
| `CLANCY_DS_LIGHTBAR` | `RRGGBB` hex or `off` | blue | Custom DualSense LED lightbar color (e.g. `FF0080`) or `off`. |

### Display, HDR, Upscaling & Frame Generation
| Variable | Values | Default | Description |
|---|---|---|---|
| `CLANCY_DISPLAY_MODE` | `windowed`, `borderless`, `fullscreen` | `windowed` | Automatically enters Borderless or Exclusive Fullscreen at startup. |
| `CLANCY_HEAP_MB` | `32`..`512` (multiples of 32) | `128` | Size of the heaps the layer cuts its placed buffers from (ray tracing structures and scratch, decoded inputs, upload and read-back buffers, indirect arguments). A heap goes back to the card only when every piece in it is free: smaller heaps hold less free space. |
| `CLANCY_TILE_HEAPS` | `0`, `1` | `1` | `1`: the tiles of reserved buffers (ray tracing's structure memory and positions' pool, streamed geometry) are taken from heaps of their own, not from the heaps shared with the buffers that come and go every frame, so a long-lived tile holds no heap the short-lived buffers left empty. |
| `CLANCY_TEXHEAP_MB` | `16`..`256` (powers of two) | `32` | Size of D3D12 Memory Allocator's heaps the streamed textures are cut from. A heap goes back only when every texture in it is gone: smaller heaps hold less free space after textures stream out. |
| `CLANCY_PIPELINES_ALL` | `0`, `1` | `0` | `1`: every graphics pipeline earlier runs listed is made (from its blob) and kept while the title is held at its menu, not at its first draw. Fewer hitches when a scene brings new pipelines, at a cost (measured, ~94,000 pipelines): the menu's hold about 1 minute longer, about 1 GB more card memory and 5.6 GB more committed memory in the world. |
| `CLANCY_VIEW_HEAP` | `auto`, `portable`, `uncapped` | `auto` | Size of the host's view heap. `auto`: 2,097,152 views where the card takes them and every replacement shader in use has its wide build (the title's slots past 606,782 are its views); else 1,000,000. `portable`: always 1,000,000 (the title's slots past 606,782 read a null view). `uncapped`: the larger heap whatever the replacements. Changing it recompiles every pipeline once. |
| `CLANCY_DISPLAY_SIZE` | `host`, `<w>x<h>` | `3840x2160` | The display size reported to the title, and the size of the window's back buffer (unset: the largest plane, and the title's interface plane is always 3840x2160). `host`: the primary display's mode, so a 2560x1440 picture on a 2560x1440 screen is shown 1:1 instead of stretched to 4K and shrunk back; the interface plane is drawn shrunk into it. |
| `CLANCY_DISPLAY_REFRESH` | `<Hz>` (`24..500`) | desktop | Target refresh rate when `CLANCY_DISPLAY_MODE=fullscreen`. |
| `CLANCY_DARK_TITLE` | `auto`, `1`, `0` | `auto` | Applies Windows 10/11 dark title bar (`auto` follows system theme). |
| `CLANCY_EXPOSURE` | `-2.0` .. `+2.0` | `0.0` | Live brightness offset in EV (also adjustable live in the `F10` menu). |
| `CLANCY_HDR` | `0`, `1` | `0` | Enables native HDR10 (`DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020`) when Windows HDR is on. |
| `CLANCY_HDR_MAX_NITS` | `200..10000` | EDID | Overrides display peak luminance reported to the title in HDR10 mode. |
| `CLANCY_HDR_PAPER_WHITE` | `80..500` | `150` | SDR HUD / UI brightness in nits when `CLANCY_HDR=1`. |
| `CLANCY_MFG_UNLOCKER` | `0`, `1` | `0` | Loads `winmm.dll` from `mfg\` before D3D12/NGX init to unlock DLSS Frame Gen on RTX 30-series GPUs. |
| `CLANCY_MFG_UNLOCKER_DLL` | `<path>` | unset | Explicit path to MFGUnlocker `winmm.dll`. |
| `CLANCY_CVV` | `0`, `1`, `off`, `on` | `0` (`off`) | Opt-in NVIDIA NVAPI CPU-Visible VRAM (CVV) for NVIDIA GPUs with Resizable BAR / expanded BAR1 (> 256 MiB) when D3D12 `GPU_UPLOAD` is unavailable (e.g. RTX 20 Turing or Windows 10 / pre-24H2 RTX 30/40/50; also toggleable in `F10` -> `nvapi_cvv`, applies on next start). |
| `CLANCY_FG_HUDLESS` | `0`, `off`, `false`, `no` to disable | on | Frame generation excludes the title's interface (DLSS-G `HUDLess` / FSR `HUDLessColor`) by capturing the frame before the UI composite. Set to `0` only if that capture misbehaves; frame generation then works as before it existed. |
| `CLANCY_MOUSE_CAMERA` | `direct`, `1`, `native` | unset (right stick) | Opt-in direct 1:1 mouse camera (no stick deadzone/smoothing) ported from Darner; `CLANCY_MOUSE_CAMERA_SENS` sets radians per mouse count (default `0.0015`). |
| `CLANCY_MAP_MOUSE` | `0` to disable | on (mouse & keyboard) | Mouse on the world map: click = waypoint, drag = pan, wheel = zoom, right click = back. |
| `CLANCY_FIRST_PERSON` | `0`, `1` | `0` | The title's own first-person view (also the `F10` `first_person` row and `F7` in game). Game build 1.0.2.1 only. |

### Mods, AMD Workarounds, Performance & Diagnostics
| Variable | Values | Default | Description |
|---|---|---|---|
| `CLANCY_NO_MODS` | `0`, `1` | `0` | Skips loading `.dll`/`.asi` files from `mods\` when `1`. |
| `CLANCY_HOST_NAME` | `<file name>` (e.g. `host.exe`) | unset | From the start of `run --execute` until the mods are loaded (a `winmm.dll` proxy beside `clancy.exe`, MFG Unlocker, `mods\`; a library loaded early, such as NVIDIA's, can pull the proxy in on its own), the process' main module goes by this file name, in the same folder, for mods that only start in a host program they know (`GetModuleFileNameW(NULL)` in their `DllMain`). Put back right after, so clancy's own path is unchanged. `winmm.dll` is delay-loaded, so a proxy beside `clancy.exe` is loaded by full path at that point instead of at process start; the log and the run summary name the `winmm.dll` in use. |
| `CLANCY_TRAINER` | `0`, `1` | `0` | Maps Z-ROX shared controller-hold page at `0x5A52_4F58_0000`. |
| `CLANCY_AMD_GLASS_PREPASS` | `0`, `1` | `0` | Keeps breakable-glass shader `cad3ecfdcdcf2a7d` on AMD GPUs when `1` (skipped by default on AMD to prevent `amdxc64` crash). |
| `CLANCY_LEAVE_OUT` | `<hash1>,<hash2>` | unset | Comma-separated 16-hex-char shader hashes whose pipelines should be skipped. |
| `CLANCY_PRELOAD_THREADS` | `low`, `medium`, `high`, `max`, `<1..32>` | `high` (75%) | Worker thread count for background shader/pipeline compilation. |
| `CLANCY_PIPELINE_WAIT_MS` | `<ms>` (e.g. `8`) | `0` (off) | Opt-in per-frame wait budget (ms) for non-lasting graphics pipelines to eliminate shader-compilation hitches while driving. |
| `CLANCY_LANGUAGE` | `auto`, `en`, `de`, `fr`, `es`, `pl`, `pt-BR`, `tr`, `zh-CN`, `zh-TW` | `auto` (OS UI) | UI/overlay/CLI language (also switchable live in the `F10` menu or via `--lang`). |
| `CLANCY_DSTORAGE_WORKERS` | `<1..64>` | logical cores | Worker thread count for DirectStorage decompression. |
| `CLANCY_DSTORAGE_STAGING_MB` | `<16..512>` | `32` | DirectStorage staging buffer size in MiB for fast NVMe drives. |
| `CLANCY_NO_ADVISOR` | `0`, `1` | `0` | Silences startup NVIDIA shader heap and XMP/EXPO RAM speed warnings. |
| `CLANCY_D3D12_DEBUG` | `0`, `1` | `0` | Enables the Windows D3D12 debug layer (requires Graphics Tools optional feature). |
