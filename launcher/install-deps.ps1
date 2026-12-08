<#
  Fetches the third-party DLLs Clancy needs from their official
  sources, checks each file against its SHA-256 and its digital signature, and
  puts it where clancy.exe looks:

    <bin>\D3D12\  D3D12Core.dll, d3d12SDKLayers.dll   Microsoft DirectX 12 Agility SDK 1.620.2
                  (the Microsoft.Direct3D.D3D12 package on nuget.org; Microsoft's license,
                  LICENSE.txt in the package)
    <bin>\fsr\    amd_fidelityfx_loader_dx12.dll, amd_fidelityfx_upscaler_dx12.dll,
                  amd_fidelityfx_framegeneration_dx12.dll   AMD FidelityFX SDK v2.4.0
                  (signedbin on AMD's GitHub; MIT license)
    <bin>\dlss\   nvngx_dlss.dll, nvngx_dlssg.dll   NVIDIA DLSS v310.9.16, only on a PC with
                  an NVIDIA card (NVIDIA/DLSS on GitHub; NVIDIA's RTX SDK license,
                  LICENSE.txt there)

  Nothing of them is in Clancy's repository: each player's copy comes from
  Microsoft's, AMD's and NVIDIA's own servers.

  <bin> is the folder beside this script's (a packaged Clancy: bin\clancy.exe),
  else ..\target\release in a clone of the repository; -Bin names another.
  -Only agility|fsr|dlss fetches one set (dlss also on a PC with no NVIDIA card). A file already in place with the right
  SHA-256 is kept. Windows PowerShell 5.1; ASCII only.
#>
param([string]$Bin, [ValidateSet('', 'agility', 'fsr', 'dlss')][string]$Only = '')

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

if (-not $Bin) {
    $packaged = Join-Path $root 'bin'
    if (Test-Path -LiteralPath (Join-Path $packaged 'clancy.exe')) { $Bin = $packaged }
    else { $Bin = Join-Path (Split-Path -Parent $root) 'target\release' }
}
New-Item -ItemType Directory -Force $Bin | Out-Null

# What is fetched, and the SHA-256 each file must have.
$agility = @{
    Url = 'https://www.nuget.org/api/v2/package/Microsoft.Direct3D.D3D12/1.620.2'
    Sha = '70489669C2BBEAF318B62D72B0AC3E753D521387BFC848C9763791C4E920BFCC'
    Files = @(
        @{ Name = 'D3D12Core.dll'; Sha = '70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0' }
        @{ Name = 'd3d12SDKLayers.dll'; Sha = '3140822F550003D322B0A0681E0C40AF7364C561296A1D7EEB96B3258C9CD32D' }
    )
    Signer = 'Microsoft Corporation'
}
$fsrBase = 'https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/v2.4.0/Kits/FidelityFX/signedbin/'
$fsr = @(
    @{ Name = 'amd_fidelityfx_loader_dx12.dll'; Sha = 'E2191D3C0828BE45EB8AFFD4E3EC0378F2293ADC345B772A7170EDCF3B021ECB' }
    @{ Name = 'amd_fidelityfx_upscaler_dx12.dll'; Sha = 'AAD4FCCCCB29084A655F9A4F9F613BD22C8C03FB4A0F8840148CC6543B4CCACE' }
    @{ Name = 'amd_fidelityfx_framegeneration_dx12.dll'; Sha = 'E6843252F58B0341A0D80F6A20BC0D840643EE95BC48C22CAC08745344577BB6' }
)

$dlssBase = 'https://raw.githubusercontent.com/NVIDIA/DLSS/v310.9.16/lib/Windows_x86_64/rel/'
$dlss = @(
    @{ Name = 'nvngx_dlss.dll'; Sha = 'D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E' }
    @{ Name = 'nvngx_dlssg.dll'; Sha = '8D59D49B36410DD6B62FEF2503A5871D347415BD85D943FA0848563A95DD50C7' }
)

function Get-Sha([string]$path) { return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }

function Test-Signed([string]$path, [string]$signer) {
    $s = Get-AuthenticodeSignature -LiteralPath $path
    return $s.Status -eq 'Valid' -and $s.SignerCertificate.Subject -match [regex]::Escape($signer)
}

# The downloads and the package's files come through clancy.exe (`fetch`, `unzip`): a script
# that downloads and unpacks by itself is what antivirus heuristics take for a downloader.
function Get-ClancyExe {
    $exe = Join-Path $Bin 'clancy.exe'
    if (-not (Test-Path -LiteralPath $exe)) { throw "clancy.exe is not in $Bin" }
    return $exe
}

function Save-Checked([string]$url, [string]$to, [string]$sha) {
    $part = "$to.part"
    $said = & (Get-ClancyExe) 'fetch' $url $part 2>&1
    if ($LASTEXITCODE -ne 0) { throw "download of $url failed: $said" }
    $got = Get-Sha $part
    if ($got -ne $sha) {
        Remove-Item -LiteralPath $part -Force
        throw "SHA-256 of $url is $got, not ${sha}; not installed"
    }
    Move-Item -LiteralPath $part -Destination $to -Force
}

$temp = Join-Path ([IO.Path]::GetTempPath()) 'clancy-deps'
New-Item -ItemType Directory -Force $temp | Out-Null
$failed = 0

if ($Only -eq '' -or $Only -eq 'agility') {
    $dir = Join-Path $Bin 'D3D12'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $missing = $agility.Files | Where-Object { -not ((Test-Path -LiteralPath (Join-Path $dir $_.Name)) -and (Get-Sha (Join-Path $dir $_.Name)) -eq $_.Sha) }
    if (-not $missing) {
        Write-Output "Agility SDK: already in $dir"
    } else {
        try {
            Write-Output 'Agility SDK: downloading Microsoft.Direct3D.D3D12 1.620.2 from nuget.org...'
            $pkg = Join-Path $temp 'Microsoft.Direct3D.D3D12.1.620.2.nupkg'
            Save-Checked $agility.Url $pkg $agility.Sha
            $x = Join-Path $temp 'agility'
            Remove-Item -LiteralPath $x -Recurse -Force -ErrorAction SilentlyContinue
            $members = @($agility.Files | ForEach-Object { "build/native/bin/x64/$($_.Name)" })
            $said = & (Get-ClancyExe) 'unzip' $pkg $x @members 2>&1
            if ($LASTEXITCODE -ne 0) { throw "the package could not be opened: $said" }
            foreach ($f in $agility.Files) {
                $from = Join-Path $x ("build\native\bin\x64\" + $f.Name)
                if (-not (Test-Path -LiteralPath $from)) { throw "$($f.Name) is not in the package" }
                $to = Join-Path $dir $f.Name
                Copy-Item -LiteralPath $from -Destination $to -Force
                if ((Get-Sha $to) -ne $f.Sha -or -not (Test-Signed $to $agility.Signer)) {
                    Remove-Item -LiteralPath $to -Force
                    throw "$($f.Name) failed its SHA-256 or signature check"
                }
            }
            Remove-Item -LiteralPath $x -Recurse -Force -ErrorAction SilentlyContinue
            Write-Output "Agility SDK: installed in $dir (signed by Microsoft, SHA-256 checked)"
        } catch {
            $failed++
            Write-Output "Agility SDK: FAILED - $($_.Exception.Message)"
        }
    }
}

if ($Only -eq '' -or $Only -eq 'fsr') {
    $dir = Join-Path $Bin 'fsr'
    New-Item -ItemType Directory -Force $dir | Out-Null
    foreach ($f in $fsr) {
        $to = Join-Path $dir $f.Name
        if ((Test-Path -LiteralPath $to) -and (Get-Sha $to) -eq $f.Sha) { Write-Output "FSR: $($f.Name) already in place"; continue }
        try {
            Write-Output "FSR: downloading $($f.Name) from AMD's GitHub (FidelityFX SDK v2.4.0)..."
            Save-Checked ($fsrBase + $f.Name) $to $f.Sha
            if (-not (Test-Signed $to 'Advanced Micro Devices')) {
                Remove-Item -LiteralPath $to -Force
                throw "$($f.Name) is not signed by AMD"
            }
            Write-Output "FSR: $($f.Name) installed (signed by AMD, SHA-256 checked)"
        } catch {
            $failed++
            Write-Output "FSR: FAILED - $($_.Exception.Message)"
        }
    }
}

# DLSS: NVIDIA's cards only (asked for by -Only dlss, or an NVIDIA card in this PC).
$nvidia = $false
try { $nvidia = [bool](Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -match 'NVIDIA' -or $_.AdapterCompatibility -match 'NVIDIA' }) } catch { }
if ($Only -eq 'dlss' -or ($Only -eq '' -and $nvidia)) {
    $dir = Join-Path $Bin 'dlss'
    New-Item -ItemType Directory -Force $dir | Out-Null
    foreach ($f in $dlss) {
        $to = Join-Path $dir $f.Name
        if ((Test-Path -LiteralPath $to) -and (Get-Sha $to) -eq $f.Sha) { Write-Output "DLSS: $($f.Name) already in place"; continue }
        try {
            Write-Output "DLSS: downloading $($f.Name) from NVIDIA's GitHub (DLSS v310.9.16)..."
            Save-Checked ($dlssBase + $f.Name) $to $f.Sha
            if (-not (Test-Signed $to 'NVIDIA Corporation')) {
                Remove-Item -LiteralPath $to -Force
                throw "$($f.Name) is not signed by NVIDIA"
            }
            Write-Output "DLSS: $($f.Name) installed (signed by NVIDIA, SHA-256 checked)"
        } catch {
            $failed++
            Write-Output "DLSS: FAILED - $($_.Exception.Message)"
        }
    }
} elseif ($Only -eq '') {
    Write-Output 'DLSS: no NVIDIA card in this PC; not needed'
}

Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
if ($failed) { Write-Output "$failed failed; nothing half-written was left in place."; exit 1 }
Write-Output 'Done.'
exit 0
