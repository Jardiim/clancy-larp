<#
  Clancy launcher: one window to pick the game folder and a few options, then
  start the layer. Settings are kept in launcher.ini beside this script.

  Layout it looks for (the folder tools\package.ps1 makes):
    <root>\Clancy.cmd, launcher.ps1, launcher.ini
    <root>\bin\clancy.exe, bin\D3D12\ (Agility SDK), bin\shader-replace\,
    <root>\bin\fsr\ (optional, AMD FidelityFX DLLs)
    <root>\data\ (saves, settings), cache\, logs\
  Run from a clone of the repository instead, it uses target\release\clancy.exe
  and target\shader-replace.

  -DryRun prints what would be started instead of starting it.
#>
param([switch]$DryRun)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$ini = Join-Path $root 'launcher.ini'

# --- where the layer is -------------------------------------------------------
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

# --- settings -------------------------------------------------------------------
$defaults = [ordered]@{
    game_dir = ''
    console = 'series-x'
    frame_rate = '60'
    anti_aliasing = 'fsr'
    screen_size = 'on'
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

# --- start ----------------------------------------------------------------------
function Start-Layer($s, $layer) {
    $fsrDir = Join-Path $layer.Bin 'fsr'
    $fsrThere = Test-Path -LiteralPath (Join-Path $fsrDir 'amd_fidelityfx_loader_dx12.dll')
    foreach ($d in 'data', 'cache', 'logs') { New-Item -ItemType Directory -Force (Join-Path $layer.Home $d) | Out-Null }

    $env:CLANCY_GAME_DIR = $s.game_dir
    $env:CLANCY_DATA_DIR = Join-Path $layer.Home 'data'
    $env:CLANCY_CACHE_DIR = Join-Path $layer.Home 'cache'
    $env:CLANCY_FRAME_RATE = $s.frame_rate
    if ($layer.Replace) { $env:CLANCY_SHADER_REPLACE = $layer.Replace }
    if ($s.screen_size -eq 'on') { $env:CLANCY_DISPLAY_SIZE = 'host' } else { Remove-Item Env:CLANCY_DISPLAY_SIZE -ErrorAction SilentlyContinue }
    if ($s.anti_aliasing -eq 'fsr' -and $fsrThere) {
        # FSR at the render size: anti-aliasing alone, no upscaling.
        $env:CLANCY_FSR_PATH = $fsrDir
        $env:CLANCY_UPSCALER = 'fsr'
        $env:CLANCY_UPSCALER_SCALE = '1'
    } else {
        foreach ($v in 'CLANCY_FSR_PATH', 'CLANCY_UPSCALER', 'CLANCY_UPSCALER_SCALE') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
        $env:CLANCY_UPSCALER = 'off'
    }

    $arguments = @('run', ('"{0}"' -f (Join-Path $s.game_dir 'game_scarlett_master.exe')), '--execute', '--console', $s.console)
    $log = Join-Path $layer.Home 'logs\play.log'
    if ($DryRun) {
        Get-ChildItem Env:CLANCY_* | Sort-Object Name | ForEach-Object { "{0}={1}" -f $_.Name, $_.Value }
        "{0} {1}" -f $layer.Exe, ($arguments -join ' ')
        "log: $log"
        return
    }
    Start-Process -FilePath $layer.Exe -ArgumentList $arguments -WorkingDirectory $layer.Home `
        -RedirectStandardError $log -RedirectStandardOutput (Join-Path $layer.Home 'logs\play-out.log') | Out-Null
}

# --- the window -------------------------------------------------------------------
$settings = Read-Settings
$layer = Find-Layer

if ($DryRun) {
    if (-not $layer) { 'clancy.exe not found (bin\clancy.exe or ..\target\release\clancy.exe)'; exit 1 }
    if (-not (Test-GameDir $settings.game_dir)) { "game folder not set or wrong in $ini"; exit 1 }
    Start-Layer $settings $layer
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object Windows.Forms.Form
$form.Text = 'Clancy'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object Drawing.Size(520, 300)
$form.Font = New-Object Drawing.Font('Segoe UI', 9)

function Add-Label([string]$text, [int]$y) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point(16, ($y + 3)); $l.AutoSize = $true
    $form.Controls.Add($l)
}
function Add-Choice([string[]]$items, [string]$value, [int]$y) {
    $c = New-Object Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'; $c.Location = New-Object Drawing.Point(150, $y); $c.Width = 170
    [void]$c.Items.AddRange($items)
    $c.SelectedItem = if ($items -contains $value) { $value } else { $items[0] }
    $form.Controls.Add($c)
    return $c
}

Add-Label 'Game folder' 16
$gameBox = New-Object Windows.Forms.TextBox
$gameBox.Location = New-Object Drawing.Point(150, 16); $gameBox.Width = 270; $gameBox.Text = $settings.game_dir
$form.Controls.Add($gameBox)
$browse = New-Object Windows.Forms.Button
$browse.Text = 'Browse...'; $browse.Location = New-Object Drawing.Point(428, 15); $browse.Width = 76
$browse.Add_Click({
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'The folder with game_scarlett_master.exe'
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -eq 'OK') { $gameBox.Text = $dlg.SelectedPath.TrimEnd('\') }
})
$form.Controls.Add($browse)

Add-Label 'Console' 56
$consoleBox = Add-Choice @('series-x', 'series-s') $settings.console 56
Add-Label 'Frame rate cap' 92
$rateBox = Add-Choice @('30', '40', '60') $settings.frame_rate 92
Add-Label 'Anti-aliasing' 128
$aaBox = Add-Choice @('fsr', 'game') $settings.anti_aliasing 128

$fsrThere = $layer -and (Test-Path -LiteralPath (Join-Path $layer.Bin 'fsr\amd_fidelityfx_loader_dx12.dll'))
$aaNote = New-Object Windows.Forms.Label
$aaNote.Location = New-Object Drawing.Point(330, 131); $aaNote.AutoSize = $true; $aaNote.ForeColor = [Drawing.Color]::DimGray
$aaNote.Text = if ($fsrThere) { 'FSR at native size' } else { 'no bin\fsr: the game''s own' }
$form.Controls.Add($aaNote)

$screenBox = New-Object Windows.Forms.CheckBox
$screenBox.Text = 'Picture at the size of the screen (sharper on a monitor below 4K)'
$screenBox.Location = New-Object Drawing.Point(150, 164); $screenBox.AutoSize = $true
$screenBox.Checked = $settings.screen_size -eq 'on'
$form.Controls.Add($screenBox)

$status = New-Object Windows.Forms.Label
$status.Location = New-Object Drawing.Point(16, 200); $status.Size = New-Object Drawing.Size(488, 36)
$status.ForeColor = [Drawing.Color]::DimGray
$status.Text = if ($layer) { "Layer: $($layer.Exe)" } else { 'clancy.exe not found: put it in bin\ (tools\package.ps1 makes that folder).' }
$form.Controls.Add($status)

$play = New-Object Windows.Forms.Button
$play.Text = 'Play'; $play.Location = New-Object Drawing.Point(404, 250); $play.Size = New-Object Drawing.Size(100, 32)
$play.Enabled = [bool]$layer
$form.AcceptButton = $play
$play.Add_Click({
    if (-not (Test-GameDir $gameBox.Text)) {
        [void][Windows.Forms.MessageBox]::Show('game_scarlett_master.exe is not in that folder.', 'Clancy', 'OK', 'Warning')
        return
    }
    $settings.game_dir = $gameBox.Text
    $settings.console = $consoleBox.SelectedItem
    $settings.frame_rate = $rateBox.SelectedItem
    $settings.anti_aliasing = $aaBox.SelectedItem
    $settings.screen_size = if ($screenBox.Checked) { 'on' } else { 'off' }
    Write-Settings $settings
    try {
        Start-Layer $settings $layer
        $form.Close()
    } catch {
        [void][Windows.Forms.MessageBox]::Show("Could not start: $($_.Exception.Message)", 'Clancy', 'OK', 'Error')
    }
})
$form.Controls.Add($play)

$logs = New-Object Windows.Forms.Button
$logs.Text = 'Open logs'; $logs.Location = New-Object Drawing.Point(16, 250); $logs.Size = New-Object Drawing.Size(100, 32)
$logs.Enabled = [bool]$layer
$logs.Add_Click({
    $dir = Join-Path $layer.Home 'logs'
    New-Item -ItemType Directory -Force $dir | Out-Null
    Start-Process explorer.exe $dir
})
$form.Controls.Add($logs)

[void]$form.ShowDialog()
