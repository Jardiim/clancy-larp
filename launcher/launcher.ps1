<#
  Clancy launcher: a window to pick the game folder and the options, then
  start the layer. Settings are kept in launcher.ini beside this script.

  Layout it looks for (the folder tools\package.ps1 makes):
    <root>\Clancy.cmd, launcher.ps1, launcher.ini
    <root>\bin\clancy.exe, bin\D3D12\ (Agility SDK), bin\shader-replace\,
    <root>\bin\fsr\ (optional, AMD FidelityFX DLLs)
    <root>\data\ (saves, settings), cache\, logs\
  Run from a clone of the repository instead, it uses target\release\clancy.exe
  and target\shader-replace, and keeps data, cache and logs in target\play.

  -DryRun prints what would be started instead of starting it.
  -Screenshot <folder> saves a picture of each tab there and closes (docs).
  Windows PowerShell 5.1; ASCII only (5.1 reads a file without a BOM as ANSI).
#>
param([switch]$DryRun, [string]$Screenshot)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$ini = Join-Path $root 'launcher.ini'
$repoUrl = 'https://github.com/ka1qux/clancy-larp'
$agilityUrl = 'https://www.nuget.org/packages/Microsoft.Direct3D.D3D12/1.620.2'
$fsrUrl = 'https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/main/Kits/FidelityFX/signedbin'

# --- where the layer is -----------------------------------------------------------
function Find-Layer {
    $packaged = Join-Path $root 'bin\clancy.exe'
    if (Test-Path -LiteralPath $packaged) {
        return @{ Exe = $packaged; Bin = (Join-Path $root 'bin'); Replace = $null; Home = $root }
    }
    $repo = Split-Path -Parent $root
    $built = Join-Path $repo 'target\release\clancy.exe'
    if (Test-Path -LiteralPath $built) {
        return @{
            Exe = $built
            Bin = (Join-Path $repo 'target\release')
            Replace = (Join-Path $repo 'target\shader-replace')
            Home = (Join-Path $repo 'target\play')
        }
    }
    return $null
}

# --- settings: key, default ----------------------------------------------------------
$defaults = [ordered]@{
    game_dir = ''
    console = 'series-x'
    language = 'auto'
    skip_intro = 'off'
    window_mode = 'borderless'
    resolution = 'default'
    screen_size = 'on'
    frame_rate = '60'
    hdr = 'off'
    exposure = '0'
    upscaler = 'fsr native'
    fsr_version = 'newest'
    sharpening = 'default'
    frame_generation = 'off'
    texture_detail = 'full'
    stream_budget = 'default'
    input = 'auto'
    darner_mouse = 'on'
    mouse_sens = '1.0'
    invert_y = 'off'
    prompts = 'auto'
    ds_triggers = 'off'
    first_person = 'off'
    perf_panel = 'off'
    metrics = 'off'
    pipelines_all = 'off'
    pipeline_wait = 'off'
    extra = ''
    close_on_play = 'on'
}
function Read-Settings {
    $s = [ordered]@{}
    foreach ($k in $defaults.Keys) { $s[$k] = $defaults[$k] }
    if (Test-Path -LiteralPath $ini) {
        foreach ($line in Get-Content -LiteralPath $ini -Encoding UTF8) {
            if ($line -match '^\s*([a-z_]+)\s*=\s*(.*?)\s*$' -and $s.Contains($Matches[1])) {
                $s[$Matches[1]] = $Matches[2]
            }
        }
    }
    return $s
}
function Write-Settings($s) {
    $lines = @('; Clancy launcher settings (written by launcher.ps1)')
    foreach ($k in $s.Keys) { $lines += "$k = $($s[$k])" }
    [IO.File]::WriteAllLines($ini, $lines, [Text.UTF8Encoding]::new($false))
}

function Test-GameDir([string]$dir) {
    return $dir -and (Test-Path -LiteralPath (Join-Path $dir 'game_scarlett_master.exe'))
}
function Test-Fsr($layer) {
    return $layer -and (Test-Path -LiteralPath (Join-Path $layer.Bin 'fsr\amd_fidelityfx_loader_dx12.dll'))
}
function Test-Agility($layer) {
    return $layer -and (Test-Path -LiteralPath (Join-Path $layer.Bin 'D3D12\D3D12Core.dll'))
}
function Get-FolderMb([string]$dir) {
    if (-not (Test-Path -LiteralPath $dir)) { return 0 }
    $sum = (Get-ChildItem -LiteralPath $dir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if (-not $sum) { return 0 }
    return [math]::Round($sum / 1MB)
}

# --- the variables a choice sets ------------------------------------------------------------
function Get-Environment($s, $layer) {
    $e = [ordered]@{}
    $e.CLANCY_GAME_DIR = $s.game_dir
    $e.CLANCY_DATA_DIR = Join-Path $layer.Home 'data'
    $e.CLANCY_CACHE_DIR = Join-Path $layer.Home 'cache'
    if ($layer.Replace) { $e.CLANCY_SHADER_REPLACE = $layer.Replace }
    if ($s.language -ne 'auto') { $e.CLANCY_LANGUAGE = $s.language }
    if ($s.skip_intro -eq 'on') { $e.CLANCY_SKIP_INTRO = '1' }
    $e.CLANCY_DISPLAY_MODE = $s.window_mode
    if ($s.resolution -ne 'default') { $e.CLANCY_RESOLUTION = $s.resolution }
    if ($s.screen_size -eq 'on') { $e.CLANCY_DISPLAY_SIZE = 'host' }
    $e.CLANCY_FRAME_RATE = $s.frame_rate
    if ($s.hdr -eq 'on') { $e.CLANCY_HDR = '1' }
    if ($s.exposure -ne '0') { $e.CLANCY_EXPOSURE = $s.exposure }

    $scales = @{ 'fsr native' = '1'; 'fsr quality' = '0.667'; 'fsr balanced' = '0.58'; 'fsr performance' = '0.5' }
    if ($scales.ContainsKey($s.upscaler) -and (Test-Fsr $layer)) {
        $e.CLANCY_FSR_PATH = Join-Path $layer.Bin 'fsr'
        $e.CLANCY_UPSCALER = 'fsr'
        $e.CLANCY_UPSCALER_SCALE = $scales[$s.upscaler]
        if ($s.fsr_version -eq '3.1') { $e.CLANCY_FSR_VERSION = '3' }
        if ($s.sharpening -ne 'default') { $e.CLANCY_SHARPENING = $s.sharpening }
        switch ($s.frame_generation) {
            'fsr 2x' { $e.CLANCY_FRAME_GENERATOR = 'fsr'; $e.CLANCY_FRAME_GENERATION = '2x' }
            'mvfg 2x' { $e.CLANCY_FRAME_GENERATOR = 'mvfg'; $e.CLANCY_FRAME_GENERATION = '2x' }
            'mvfg 3x' { $e.CLANCY_FRAME_GENERATOR = 'mvfg'; $e.CLANCY_FRAME_GENERATION = '3x' }
            'mvfg 4x' { $e.CLANCY_FRAME_GENERATOR = 'mvfg'; $e.CLANCY_FRAME_GENERATION = '4x' }
            default { $e.CLANCY_FRAME_GENERATION = 'off' }
        }
    } else {
        $e.CLANCY_UPSCALER = 'off'
    }
    switch ($s.texture_detail) {
        '1 level down' { $e.CLANCY_TEXTURE_DETAIL = '1' }
        '2 levels down' { $e.CLANCY_TEXTURE_DETAIL = '2' }
    }

    $e.CLANCY_CONTROLS = $s.input
    if ($s.darner_mouse -eq 'on') { $e.CLANCY_MNK = '1' } else { $e.CLANCY_MNK = '0' }
    if ($s.mouse_sens -ne '1.0') { $e.CLANCY_MOUSE_SENS = $s.mouse_sens }
    if ($s.invert_y -eq 'on') { $e.CLANCY_MOUSE_INVERT_Y = '1' }
    if ($s.prompts -ne 'auto') { $e.CLANCY_PROMPTS = $s.prompts }
    if ($s.ds_triggers -eq 'on') { $e.CLANCY_DS_TRIGGERS = '1' }
    if ($s.first_person -eq 'on') { $e.CLANCY_FIRST_PERSON = '1' }

    if ($s.perf_panel -eq 'on') { $e.CLANCY_PERF_OVERLAY = '1' }
    if ($s.metrics -eq 'on') {
        $e.CLANCY_METRICS = Join-Path $layer.Home ('logs\metrics-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    }
    if ($s.pipelines_all -eq 'on') { $e.CLANCY_PIPELINES_ALL = '1' }
    if ($s.pipeline_wait -ne 'off') { $e.CLANCY_PIPELINE_WAIT_MS = $s.pipeline_wait }
    foreach ($pair in ($s.extra -split ';')) {
        if ($pair -match '^\s*(CLANCY_[A-Z0-9_]+)\s*=\s*(.*?)\s*$') { $e[$Matches[1]] = $Matches[2] }
    }
    return $e
}

function Start-Layer($s, $layer) {
    foreach ($d in 'data', 'cache', 'logs') { New-Item -ItemType Directory -Force (Join-Path $layer.Home $d) | Out-Null }
    Get-ChildItem Env:CLANCY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
    $e = Get-Environment $s $layer
    foreach ($k in $e.Keys) { Set-Item "Env:$k" $e[$k] }
    $arguments = @('run', ('"{0}"' -f (Join-Path $s.game_dir 'game_scarlett_master.exe')), '--execute', '--console', $s.console)
    if ($s.stream_budget -ne 'default') { $arguments += @('--stream-budget', $s.stream_budget) }
    $log = Join-Path $layer.Home 'logs\play.log'
    if ($DryRun) {
        foreach ($k in $e.Keys) { "{0}={1}" -f $k, $e[$k] }
        "{0} {1}" -f $layer.Exe, ($arguments -join ' ')
        "log: $log"
        return
    }
    Start-Process -FilePath $layer.Exe -ArgumentList $arguments -WorkingDirectory $layer.Home `
        -RedirectStandardError $log -RedirectStandardOutput (Join-Path $layer.Home 'logs\play-out.log') | Out-Null
}

$settings = Read-Settings
$layer = Find-Layer

if ($DryRun) {
    if (-not $layer) { 'clancy.exe not found (bin\clancy.exe or ..\target\release\clancy.exe)'; exit 1 }
    if (-not (Test-GameDir $settings.game_dir)) { "game folder not set or wrong in $ini"; exit 1 }
    Start-Layer $settings $layer
    exit 0
}

# --- the window -------------------------------------------------------------------------
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$accent = [Drawing.Color]::FromArgb(255, 64, 156, 255)
$dark = [Drawing.Color]::FromArgb(255, 22, 24, 32)
$muted = [Drawing.Color]::FromArgb(255, 150, 156, 170)
$good = [Drawing.Color]::FromArgb(255, 46, 160, 90)
$bad = [Drawing.Color]::FromArgb(255, 200, 70, 60)

$form = New-Object Windows.Forms.Form
$form.Text = 'Clancy'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object Drawing.Size(640, 560)
$form.Font = New-Object Drawing.Font('Segoe UI', 9)

# Header
$header = New-Object Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 70; $header.BackColor = $dark
$title = New-Object Windows.Forms.Label
$title.Text = 'CLANCY'; $title.ForeColor = [Drawing.Color]::White
$title.Font = New-Object Drawing.Font('Segoe UI Semibold', 20)
$title.Location = New-Object Drawing.Point(16, 8); $title.AutoSize = $true
$subtitle = New-Object Windows.Forms.Label
$subtitle.Text = 'Xbox Series compatibility layer - D3D12'; $subtitle.ForeColor = $muted
$subtitle.Location = New-Object Drawing.Point(19, 46); $subtitle.AutoSize = $true
$headerStatus = New-Object Windows.Forms.Label
$headerStatus.ForeColor = $muted; $headerStatus.TextAlign = 'MiddleRight'
$headerStatus.Location = New-Object Drawing.Point(300, 24); $headerStatus.Size = New-Object Drawing.Size(324, 22)
$header.Controls.AddRange(@($title, $subtitle, $headerStatus))

$tabs = New-Object Windows.Forms.TabControl
$tabs.Location = New-Object Drawing.Point(12, 82); $tabs.Size = New-Object Drawing.Size(616, 408)

function New-Tab([string]$name) {
    $t = New-Object Windows.Forms.TabPage
    $t.Text = $name; $t.Padding = New-Object Windows.Forms.Padding(8)
    [void]$tabs.TabPages.Add($t)
    return $t
}
function Add-Label($page, [string]$text, [int]$y, [int]$x = 14) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, ($y + 3)); $l.AutoSize = $true
    $page.Controls.Add($l)
    return $l
}
function Add-Note($page, [string]$text, [int]$y, [int]$x = 360) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, ($y + 3)); $l.AutoSize = $true; $l.ForeColor = $muted
    $page.Controls.Add($l)
    return $l
}
function Add-Choice($page, [string]$label, [string[]]$items, [string]$value, [int]$y, [string]$note = '') {
    [void](Add-Label $page $label $y)
    $c = New-Object Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'; $c.Location = New-Object Drawing.Point(180, $y); $c.Width = 170
    [void]$c.Items.AddRange($items)
    if ($items -contains $value) { $c.SelectedItem = $value } else { $c.SelectedItem = $items[0] }
    $page.Controls.Add($c)
    if ($note) { [void](Add-Note $page $note $y) }
    return $c
}
function Add-Check($page, [string]$text, [string]$value, [int]$y, [int]$x = 180) {
    $c = New-Object Windows.Forms.CheckBox
    $c.Text = $text; $c.Location = New-Object Drawing.Point($x, $y); $c.AutoSize = $true
    $c.Checked = $value -eq 'on'
    $page.Controls.Add($c)
    return $c
}
function Add-Button($page, [string]$text, [int]$x, [int]$y, [int]$w, [scriptblock]$onClick) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, 28)
    $b.Add_Click($onClick)
    $page.Controls.Add($b)
    return $b
}
function OnOff([bool]$b) { if ($b) { return 'on' } return 'off' }

# --- Game ------------------------------------------------------------------------------
$tGame = New-Tab 'Game'
[void](Add-Label $tGame 'Game folder' 16)
$gameBox = New-Object Windows.Forms.TextBox
$gameBox.Location = New-Object Drawing.Point(180, 16); $gameBox.Width = 320; $gameBox.Text = $settings.game_dir
$tGame.Controls.Add($gameBox)
[void](Add-Button $tGame 'Browse...' 506 14 84 {
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'The folder with game_scarlett_master.exe (your own copy of the game)'
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -eq 'OK') { $gameBox.Text = $dlg.SelectedPath.TrimEnd('\') }
})
$cConsole = Add-Choice $tGame 'Console' @('series-x', 'series-s') $settings.console 52 'Series S: less memory, lower settings'
$cLanguage = Add-Choice $tGame 'Language' @('auto', 'en', 'pt-BR', 'es', 'de', 'fr', 'pl', 'tr', 'zh-CN', 'zh-TW') $settings.language 88 'menus of the layer'
$cSkip = Add-Check $tGame 'Skip the intro movie' $settings.skip_intro 124

$statusBox = New-Object Windows.Forms.GroupBox
$statusBox.Text = 'Status'; $statusBox.Location = New-Object Drawing.Point(14, 160); $statusBox.Size = New-Object Drawing.Size(576, 200)
$tGame.Controls.Add($statusBox)
$statusRows = @{}
$rowY = 26
foreach ($name in 'Layer (clancy.exe)', 'Direct3D 12 Agility SDK (bin\D3D12)', 'AMD FidelityFX / FSR (bin\fsr, optional)', 'Game folder', 'Shader cache') {
    $n = New-Object Windows.Forms.Label
    $n.Text = $name; $n.Location = New-Object Drawing.Point(14, $rowY); $n.AutoSize = $true
    $v = New-Object Windows.Forms.Label
    $v.Location = New-Object Drawing.Point(290, $rowY); $v.Size = New-Object Drawing.Size(180, 20)
    $statusBox.Controls.AddRange(@($n, $v))
    $statusRows[$name] = $v
    $rowY += 30
}
$getAgility = New-Object Windows.Forms.Button
$getAgility.Text = 'Get it'; $getAgility.Location = New-Object Drawing.Point(480, 50); $getAgility.Size = New-Object Drawing.Size(80, 24)
$getAgility.Add_Click({ Start-Process $agilityUrl })
$getFsr = New-Object Windows.Forms.Button
$getFsr.Text = 'Get it'; $getFsr.Location = New-Object Drawing.Point(480, 80); $getFsr.Size = New-Object Drawing.Size(80, 24)
$getFsr.Add_Click({ Start-Process $fsrUrl })
$statusBox.Controls.AddRange(@($getAgility, $getFsr))

function Set-Row([string]$name, [bool]$ok, [string]$text) {
    $statusRows[$name].Text = $text
    if ($ok) { $statusRows[$name].ForeColor = $good } else { $statusRows[$name].ForeColor = $bad }
}
function Update-Status {
    Set-Row 'Layer (clancy.exe)' ([bool]$layer) ($(if ($layer) { 'found' } else { 'not found' }))
    $ag = Test-Agility $layer
    Set-Row 'Direct3D 12 Agility SDK (bin\D3D12)' $ag ($(if ($ag) { 'found' } else { 'missing (required)' }))
    $getAgility.Visible = -not $ag
    $fs = Test-Fsr $layer
    Set-Row 'AMD FidelityFX / FSR (bin\fsr, optional)' $fs ($(if ($fs) { 'found' } else { 'not there: the game''s own AA' }))
    $getFsr.Visible = -not $fs
    $gd = Test-GameDir $gameBox.Text
    Set-Row 'Game folder' $gd ($(if ($gd) { 'game_scarlett_master.exe found' } elseif ($gameBox.Text) { 'no game_scarlett_master.exe' } else { 'not chosen' }))
    if ($layer) {
        $mb = Get-FolderMb (Join-Path $layer.Home 'cache')
        Set-Row 'Shader cache' $true ($(if ($mb -gt 0) { "$mb MB (later starts are quick)" } else { 'empty (the first start compiles)' }))
    } else {
        Set-Row 'Shader cache' $false '-'
    }
    if ($layer -and $ag -and $gd) {
        $headerStatus.Text = 'Ready to play'; $headerStatus.ForeColor = $good
    } else {
        $headerStatus.Text = 'Something is missing (Game tab)'; $headerStatus.ForeColor = $bad
    }
}
$gameBox.Add_TextChanged({ Update-Status })

# --- Display -------------------------------------------------------------------------------
$tDisplay = New-Tab 'Display'
$cWindow = Add-Choice $tDisplay 'Window' @('borderless', 'fullscreen', 'windowed') $settings.window_mode 16 'Alt+Enter switches while playing'
$cRes = Add-Choice $tDisplay 'Render resolution' @('default', '3840x2160', '2560x1440', '1920x1080', '1664x936', '1280x720') $settings.resolution 52 'default: the title''s own'
$cScreen = Add-Check $tDisplay 'Picture at the size of the screen (sharper below 4K)' $settings.screen_size 88
$cRate = Add-Choice $tDisplay 'Frame rate cap' @('30', '40', '60') $settings.frame_rate 124 'the console''s own steps'
$cHdr = Add-Check $tDisplay 'HDR10 output (an HDR screen with HDR on in Windows)' $settings.hdr 160
[void](Add-Label $tDisplay 'Exposure (EV)' 196)
$expBar = New-Object Windows.Forms.TrackBar
$expBar.Location = New-Object Drawing.Point(176, 192); $expBar.Width = 260
$expBar.Minimum = -20; $expBar.Maximum = 20; $expBar.TickFrequency = 5; $expBar.SmallChange = 1; $expBar.LargeChange = 5
$expBar.Value = [int]([double]::Parse($settings.exposure, [Globalization.CultureInfo]::InvariantCulture) * 10)
$tDisplay.Controls.Add($expBar)
$expNote = Add-Note $tDisplay '' 196 450
$expBar.Add_ValueChanged({ $expNote.Text = ('{0:+0.0;-0.0;0.0}' -f ($expBar.Value / 10.0)) })
$expNote.Text = ('{0:+0.0;-0.0;0.0}' -f ($expBar.Value / 10.0))
[void](Add-Note $tDisplay 'F10 in the game changes these live; F9 shows the performance panel.' 250 14)

# --- Quality --------------------------------------------------------------------------------
$tQuality = New-Tab 'Quality'
$cUp = Add-Choice $tQuality 'Anti-aliasing / upscaler' @('fsr native', 'fsr quality', 'fsr balanced', 'fsr performance', 'game taa') $settings.upscaler 16 'native: FSR as anti-aliasing'
$cFsrV = Add-Choice $tQuality 'FSR version' @('newest', '3.1') $settings.fsr_version 52 'newest: FSR 4 where the card has it'
$cSharp = Add-Choice $tQuality 'Sharpening' @('default', 'off', '0.2', '0.4', '0.6', '0.8', '1') $settings.sharpening 88 'FSR''s own'
$cFg = Add-Choice $tQuality 'Frame generation' @('off', 'fsr 2x', 'mvfg 2x', 'mvfg 3x', 'mvfg 4x') $settings.frame_generation 124 'smoother, a little more latency'
$cTex = Add-Choice $tQuality 'Texture detail' @('full', '1 level down', '2 levels down') $settings.texture_detail 160 'down: for cards of 8-10 GB'
$cBudget = Add-Choice $tQuality 'Streaming budget (MB)' @('default', '3000', '2500', '2000', '1500') $settings.stream_budget 196 'lower: for small cards'
$fsrHint = Add-Note $tQuality '' 250 14
function Update-Quality {
    $fs = Test-Fsr $layer
    $usesFsr = $fs -and ($cUp.SelectedItem -ne 'game taa')
    $cFsrV.Enabled = $usesFsr; $cSharp.Enabled = $usesFsr; $cFg.Enabled = $usesFsr
    if (-not $fs) { $fsrHint.Text = 'No FSR DLLs in bin\fsr: the game''s own anti-aliasing is used (see the Game tab).' }
    elseif ($cUp.SelectedItem -ne 'fsr native' -and $cUp.SelectedItem -ne 'game taa') { $fsrHint.Text = 'Upscaling renders below the output size: faster, a little softer.' }
    else { $fsrHint.Text = '' }
}
$cUp.Add_SelectedIndexChanged({ Update-Quality })

# --- Controls --------------------------------------------------------------------------------
$tControls = New-Tab 'Controls'
$cInput = Add-Choice $tControls 'Input' @('auto', 'mnk', 'pad') $settings.input 16 'mnk: mouse and keyboard'
$cDarner = Add-Check $tControls 'Mouse camera 1:1 (F6 lets the mouse go, [ and ] sensitivity)' $settings.darner_mouse 52
$cSens = Add-Choice $tControls 'Mouse sensitivity' @('0.5', '0.75', '1.0', '1.25', '1.5', '2.0') $settings.mouse_sens 88
$cInvert = Add-Check $tControls 'Invert the mouse''s vertical axis' $settings.invert_y 124
$cPrompts = Add-Choice $tControls 'Button prompts' @('auto', 'xbox', 'playstation', 'keys') $settings.prompts 160
$cTrig = Add-Check $tControls 'DualSense adaptive triggers' $settings.ds_triggers 196
$cFirst = Add-Check $tControls 'First-person view at the start (F7 switches)' $settings.first_person 232
[void](Add-Note $tControls 'Close Steam and DS4Windows so they do not take a PlayStation pad.' 280 14)

# --- Advanced --------------------------------------------------------------------------------
$tAdv = New-Tab 'Advanced'
$cPerf = Add-Check $tAdv 'Show the performance panel from the start (F9 toggles it)' $settings.perf_panel 16 14
$cMetrics = Add-Check $tAdv 'Record frame times and memory to logs\metrics-<time>.csv' $settings.metrics 48 14
$cAll = Add-Check $tAdv 'Make every known pipeline at the start (fewer hitches; ~1 min longer start, +1 GB VRAM, +5 GB RAM)' $settings.pipelines_all 80 14
$cWait = Add-Choice $tAdv 'Pipeline wait per frame' @('off', '4', '8', '16') $settings.pipeline_wait 116 'ms; a new pipeline may show a frame late'
[void](Add-Label $tAdv 'Extra variables' 160)
$extraBox = New-Object Windows.Forms.TextBox
$extraBox.Location = New-Object Drawing.Point(180, 160); $extraBox.Width = 410; $extraBox.Text = $settings.extra
$tAdv.Controls.Add($extraBox)
[void](Add-Note $tAdv 'CLANCY_NAME=value; separated by ;  (docs\environment-variables.md)' 186 180)

# --- Tools ------------------------------------------------------------------------------------
$tTools = New-Tab 'Tools'
function Need-Layer { if (-not $layer) { [void][Windows.Forms.MessageBox]::Show('clancy.exe was not found.', 'Clancy', 'OK', 'Warning'); return $false } return $true }
[void](Add-Button $tTools 'Open the logs folder' 14 16 200 {
    if (Need-Layer) { $d = Join-Path $layer.Home 'logs'; New-Item -ItemType Directory -Force $d | Out-Null; Start-Process explorer.exe $d }
})
[void](Add-Note $tTools 'play.log is the last run''s log' 20 230)
[void](Add-Button $tTools 'Make a zip of the logs' 14 56 200 {
    if (-not (Need-Layer)) { return }
    $env:CLANCY_DATA_DIR = Join-Path $layer.Home 'data'
    Start-Process -FilePath $layer.Exe -ArgumentList 'zip-logs' -WorkingDirectory $layer.Home -WindowStyle Hidden -Wait
    $zip = Get-ChildItem -LiteralPath (Join-Path $layer.Home 'logs') -Filter '*.zip' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($zip) { Start-Process explorer.exe ('/select,"{0}"' -f $zip.FullName) }
    else { [void][Windows.Forms.MessageBox]::Show('No zip was made (no logs yet?).', 'Clancy', 'OK', 'Information') }
})
[void](Add-Note $tTools 'for a bug report; your Windows user name is taken out' 60 230)
[void](Add-Button $tTools 'Open the saves folder' 14 96 200 {
    if (Need-Layer) { $d = Join-Path $layer.Home 'data'; New-Item -ItemType Directory -Force $d | Out-Null; Start-Process explorer.exe $d }
})
[void](Add-Note $tTools 'saves, settings.ini' 100 230)
[void](Add-Button $tTools 'Clear the shader cache' 14 136 200 {
    if (-not (Need-Layer)) { return }
    if (Get-Process clancy -ErrorAction SilentlyContinue) {
        [void][Windows.Forms.MessageBox]::Show('Close the game first.', 'Clancy', 'OK', 'Warning'); return
    }
    $d = Join-Path $layer.Home 'cache'
    $mb = Get-FolderMb $d
    $answer = [Windows.Forms.MessageBox]::Show("Delete the shader cache ($mb MB)? The next start compiles every shader again (10 minutes or more).", 'Clancy', 'YesNo', 'Question')
    if ($answer -eq 'Yes') {
        Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        Update-Status
    }
})
[void](Add-Note $tTools 'only after an update that breaks it; never needed otherwise' 140 230)
[void](Add-Button $tTools 'Project page' 14 176 200 { Start-Process $repoUrl })
[void](Add-Note $tTools 'source, issues, environment variables' 180 230)

# --- bottom bar ------------------------------------------------------------------------------
$cClose = New-Object Windows.Forms.CheckBox
$cClose.Text = 'Close this window when the game starts'; $cClose.AutoSize = $true
$cClose.Location = New-Object Drawing.Point(16, 510); $cClose.Checked = $settings.close_on_play -eq 'on'
$form.Controls.Add($cClose)

$play = New-Object Windows.Forms.Button
$play.Text = 'PLAY'; $play.Font = New-Object Drawing.Font('Segoe UI Semibold', 11)
$play.Location = New-Object Drawing.Point(488, 500); $play.Size = New-Object Drawing.Size(140, 44)
$play.BackColor = $accent; $play.ForeColor = [Drawing.Color]::White; $play.FlatStyle = 'Flat'; $play.FlatAppearance.BorderSize = 0
$play.Enabled = [bool]$layer
$form.AcceptButton = $play

function Collect-Settings {
    $settings.game_dir = $gameBox.Text.Trim()
    $settings.console = $cConsole.SelectedItem
    $settings.language = $cLanguage.SelectedItem
    $settings.skip_intro = OnOff $cSkip.Checked
    $settings.window_mode = $cWindow.SelectedItem
    $settings.resolution = $cRes.SelectedItem
    $settings.screen_size = OnOff $cScreen.Checked
    $settings.frame_rate = $cRate.SelectedItem
    $settings.hdr = OnOff $cHdr.Checked
    $settings.exposure = ($expBar.Value / 10.0).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture)
    if ($settings.exposure -eq '0.0') { $settings.exposure = '0' }
    $settings.upscaler = $cUp.SelectedItem
    $settings.fsr_version = $cFsrV.SelectedItem
    $settings.sharpening = $cSharp.SelectedItem
    $settings.frame_generation = $cFg.SelectedItem
    $settings.texture_detail = $cTex.SelectedItem
    $settings.stream_budget = $cBudget.SelectedItem
    $settings.input = $cInput.SelectedItem
    $settings.darner_mouse = OnOff $cDarner.Checked
    $settings.mouse_sens = $cSens.SelectedItem
    $settings.invert_y = OnOff $cInvert.Checked
    $settings.prompts = $cPrompts.SelectedItem
    $settings.ds_triggers = OnOff $cTrig.Checked
    $settings.first_person = OnOff $cFirst.Checked
    $settings.perf_panel = OnOff $cPerf.Checked
    $settings.metrics = OnOff $cMetrics.Checked
    $settings.pipelines_all = OnOff $cAll.Checked
    $settings.pipeline_wait = $cWait.SelectedItem
    $settings.extra = $extraBox.Text.Trim()
    $settings.close_on_play = OnOff $cClose.Checked
}

$play.Add_Click({
    if (-not (Test-GameDir $gameBox.Text.Trim())) {
        $tabs.SelectedTab = $tGame
        [void][Windows.Forms.MessageBox]::Show('Choose the folder of your copy of the game (the one with game_scarlett_master.exe).', 'Clancy', 'OK', 'Warning')
        return
    }
    if (-not (Test-Agility $layer)) {
        $tabs.SelectedTab = $tGame
        $answer = [Windows.Forms.MessageBox]::Show('bin\D3D12 has no D3D12Core.dll: no device can be made. Start anyway?', 'Clancy', 'YesNo', 'Warning')
        if ($answer -ne 'Yes') { return }
    }
    if (Get-Process clancy -ErrorAction SilentlyContinue) {
        $answer = [Windows.Forms.MessageBox]::Show('The game is already running. Start another?', 'Clancy', 'YesNo', 'Warning')
        if ($answer -ne 'Yes') { return }
    }
    Collect-Settings
    Write-Settings $settings
    try {
        Start-Layer $settings $layer
        if ($cClose.Checked) { $form.Close() }
    } catch {
        [void][Windows.Forms.MessageBox]::Show("Could not start: $($_.Exception.Message)", 'Clancy', 'OK', 'Error')
    }
})
$form.Controls.Add($play)

$form.Controls.Add($tabs)
$form.Controls.Add($header)
$form.Add_FormClosing({ Collect-Settings; Write-Settings $settings })
Update-Status
Update-Quality
if ($Screenshot) {
    New-Item -ItemType Directory -Force $Screenshot | Out-Null
    $form.Show()
    foreach ($page in $tabs.TabPages) {
        $tabs.SelectedTab = $page
        [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 300; [Windows.Forms.Application]::DoEvents()
        $bmp = New-Object Drawing.Bitmap($form.Width, $form.Height)
        $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
        $bmp.Save((Join-Path $Screenshot ('launcher-{0}.png' -f $page.Text.ToLower())), [Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
    }
    $form.Hide()
    exit 0
}
[void]$form.ShowDialog()
