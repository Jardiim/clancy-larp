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
  Windows PowerShell 5.1: this file is UTF-8 with a byte order mark (its
  Portuguese text), which 5.1 needs to read it as UTF-8.
#>
param([switch]$DryRun, [string]$Screenshot, [string]$Lang)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$ini = Join-Path $root 'launcher.ini'
$repoUrl = 'https://github.com/ka1qux/clancy-larp'
$agilityUrl = 'https://www.nuget.org/packages/Microsoft.Direct3D.D3D12/1.620.2'
$fsrUrl = 'https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/main/Kits/FidelityFX/signedbin'

# --- the launcher's own text, in English and Portuguese -------------------------------
$texts = @{
    en = @{
        subtitle = 'Xbox Series compatibility layer for Windows (Direct3D 12)'
        ready = 'Ready to play'; missing = 'Something is missing - see Game'
        tab_game = 'Game'; tab_display = 'Display'; tab_quality = 'Quality'; tab_controls = 'Controls'; tab_advanced = 'Advanced'; tab_tools = 'Tools'
        grp_game = 'Game'; grp_status = 'Status'; grp_window = 'Window and picture'; grp_frame = 'Frames and light'
        grp_aa = 'Anti-aliasing and upscaling'; grp_memory = 'Card memory'; grp_input = 'Input'; grp_pad = 'Gamepad'
        grp_debug = 'Diagnostics'; grp_pipelines = 'Shaders and pipelines'; grp_extra = 'More variables'
        game_folder = 'Game folder'; browse = 'Browse...'; browse_desc = 'The folder with game_scarlett_master.exe (your own copy of the game)'
        console = 'Console'; console_note = 'Series S: less memory, lower settings'
        game_language = 'Game menus language'; game_language_note = 'the layer''s menus (F10)'
        skip_intro = 'Skip the intro movie'
        st_layer = 'Layer (clancy.exe)'; st_agility = 'Direct3D 12 Agility SDK'; st_fsr = 'AMD FidelityFX (FSR), optional'; st_game = 'Game folder'; st_cache = 'Shader cache'
        found = 'found'; not_found = 'not found'; agility_missing = 'missing (required)'; fsr_missing = 'not there: the game''s own AA'
        game_ok = 'game_scarlett_master.exe found'; game_wrong = 'no game_scarlett_master.exe'; game_none = 'not chosen'
        cache_mb = '{0} MB (later starts are quick)'; cache_empty = 'empty (the first start compiles)'; get_it = 'Get it'
        window = 'Window'; window_note = 'Alt+Enter switches while playing'
        resolution = 'Render resolution'; resolution_note = 'default: the title''s own'
        screen = 'Picture at the size of the screen (sharper below 4K)'
        rate = 'Frame rate cap'; rate_note = 'the console''s own steps'
        hdr = 'HDR10 output, Rec.2100 PQ (needs HDR on in Windows; off: SDR, gamma 2.4)'; exposure = 'Exposure (EV)'
        live_note = 'These are written into the game''s settings: F10 in the game still changes them; F9 shows the performance panel.'
        upscaler = 'Anti-aliasing / upscaler'; upscaler_note = 'native: FSR as anti-aliasing'
        fsr_version = 'FSR version'; fsr_version_note = 'newest: FSR 4 where the card has it'
        sharpening = 'Sharpening'; sharpening_note = 'FSR''s own'
        framegen = 'Frame generation'; framegen_note = 'smoother, a little more latency'
        texture = 'Texture detail'; texture_note = 'lower: for cards of 8-10 GB'
        budget = 'Streaming budget (MB)'; budget_note = 'lower: for small cards'
        no_fsr = 'No FSR DLLs in bin\fsr: the game''s own anti-aliasing is used (see Game).'
        upscaling_note = 'Upscaling renders below the output size: faster, a little softer.'
        input = 'Input'; input_note = 'mnk: mouse and keyboard'
        mouse_camera = 'Mouse camera 1:1 (F6 lets the mouse go, [ and ] sensitivity)'
        sens = 'Mouse sensitivity'; invert = 'Invert the mouse''s vertical axis'
        prompts = 'Button icons'; prompts_note = 'xbox: the game''s own; auto: by the pad'; triggers = 'DualSense adaptive triggers'; first_person = 'First-person view at the start (F7 switches)'
        pad_note = 'Close Steam and DS4Windows so they do not take a PlayStation pad.'
        perf = 'Show the performance panel from the start (F9 toggles it)'
        metrics = 'Record frame times and memory to logs\metrics-<time>.csv'
        all_pipes = 'Make every known pipeline at the start (fewer hitches; slower start, more memory)'
        wait = 'Pipeline wait per frame (ms)'; wait_note = 'a new pipeline may show a frame late'
        extra = 'CLANCY_NAME=value; separated by ;  (docs\environment-variables.md)'
        t_logs = 'Open the logs folder'; t_logs_note = 'play.log is the last run''s log'
        t_zip = 'Make a zip of the logs'; t_zip_note = 'for a bug report; your Windows user name is taken out'
        t_saves = 'Open the saves folder'; t_saves_note = 'saves and settings.ini'
        t_cache = 'Clear the shader cache'; t_cache_note = 'only after an update that breaks it'
        t_page = 'Project page'; t_page_note = 'source, issues, documentation'
        close_on_play = 'Close this window when the game starts'; play = 'PLAY'
        m_no_layer = 'clancy.exe was not found.'; m_no_zip = 'No zip was made (no logs yet?).'
        m_close_game = 'Close the game first.'
        m_clear = 'Delete the shader cache ({0} MB)? The next start compiles every shader again (10 minutes or more).'
        m_folder = 'Choose the folder of your copy of the game (the one with game_scarlett_master.exe).'
        m_agility = 'bin\D3D12 has no D3D12Core.dll: no device can be made. Start anyway?'
        m_running = 'The game is already running. Start another?'; m_failed = 'Could not start: {0}'
    }
    pt = @{
        subtitle = 'Camada de compatibilidade Xbox Series para Windows (Direct3D 12)'
        ready = 'Pronto para jogar'; missing = 'Falta algo - veja Jogo'
        tab_game = 'Jogo'; tab_display = 'Tela'; tab_quality = 'Qualidade'; tab_controls = 'Controles'; tab_advanced = 'Avançado'; tab_tools = 'Ferramentas'
        grp_game = 'Jogo'; grp_status = 'Status'; grp_window = 'Janela e imagem'; grp_frame = 'Quadros e luz'
        grp_aa = 'Antialiasing e upscaling'; grp_memory = 'Memória da placa'; grp_input = 'Entrada'; grp_pad = 'Controle'
        grp_debug = 'Diagnóstico'; grp_pipelines = 'Shaders e pipelines'; grp_extra = 'Mais variáveis'
        game_folder = 'Pasta do jogo'; browse = 'Procurar...'; browse_desc = 'A pasta com o game_scarlett_master.exe (a sua cópia do jogo)'
        console = 'Console'; console_note = 'Series S: menos memória, ajustes menores'
        game_language = 'Idioma dos menus'; game_language_note = 'menus da camada (F10)'
        skip_intro = 'Pular o vídeo de abertura'
        st_layer = 'Camada (clancy.exe)'; st_agility = 'Direct3D 12 Agility SDK'; st_fsr = 'AMD FidelityFX (FSR), opcional'; st_game = 'Pasta do jogo'; st_cache = 'Cache de shaders'
        found = 'encontrado'; not_found = 'não encontrado'; agility_missing = 'faltando (obrigatório)'; fsr_missing = 'ausente: AA do próprio jogo'
        game_ok = 'game_scarlett_master.exe encontrado'; game_wrong = 'sem game_scarlett_master.exe'; game_none = 'não escolhida'
        cache_mb = '{0} MB (as próximas aberturas são rápidas)'; cache_empty = 'vazio (a primeira abertura compila)'; get_it = 'Baixar'
        window = 'Janela'; window_note = 'Alt+Enter alterna durante o jogo'
        resolution = 'Resolução de render'; resolution_note = 'padrão: a do próprio jogo'
        screen = 'Imagem no tamanho da tela (mais nítida abaixo de 4K)'
        rate = 'Limite de FPS'; rate_note = 'os passos do próprio console'
        hdr = 'Saída HDR10, Rec.2100 PQ (precisa do HDR ligado no Windows; desligado: SDR, gama 2,4)'; exposure = 'Exposição (EV)'
        live_note = 'Estes vão para os ajustes do jogo: no jogo, o F10 ainda os muda; o F9 mostra o painel de desempenho.'
        upscaler = 'Antialiasing / upscaler'; upscaler_note = 'nativo: FSR só como antialiasing'
        fsr_version = 'Versão do FSR'; fsr_version_note = 'mais nova: FSR 4 onde a placa tem'
        sharpening = 'Nitidez'; sharpening_note = 'a do próprio FSR'
        framegen = 'Frame generation'; framegen_note = 'mais fluido, um pouco mais de atraso'
        texture = 'Detalhe de textura'; texture_note = 'menor: para placas de 8-10 GB'
        budget = 'Orçamento de streaming (MB)'; budget_note = 'menor: para placas pequenas'
        no_fsr = 'Sem as DLLs do FSR em bin\fsr: usa o antialiasing do próprio jogo (veja Jogo).'
        upscaling_note = 'O upscaling renderiza abaixo da saída: mais rápido, um pouco mais suave.'
        input = 'Entrada'; input_note = 'mnk: mouse e teclado'
        mouse_camera = 'Câmera 1:1 com o mouse (F6 solta o mouse, [ e ] sensibilidade)'
        sens = 'Sensibilidade do mouse'; invert = 'Inverter o eixo vertical do mouse'
        prompts = 'Ícones dos botões'; prompts_note = 'xbox: os do jogo; auto: pelo controle'; triggers = 'Gatilhos adaptativos do DualSense'; first_person = 'Primeira pessoa ao abrir (F7 alterna)'
        pad_note = 'Feche o Steam e o DS4Windows para não pegarem o controle de PlayStation.'
        perf = 'Mostrar o painel de desempenho desde o início (F9 alterna)'
        metrics = 'Gravar tempos de frame e memória em logs\metrics-<hora>.csv'
        all_pipes = 'Criar todos os pipelines conhecidos na abertura (menos engasgos; abre mais devagar, mais memória)'
        wait = 'Espera por pipeline por frame (ms)'; wait_note = 'um pipeline novo pode aparecer um frame depois'
        extra = 'CLANCY_NOME=valor; separados por ;  (docs\environment-variables.md)'
        t_logs = 'Abrir a pasta de logs'; t_logs_note = 'play.log é o log da última sessão'
        t_zip = 'Gerar zip dos logs'; t_zip_note = 'para relatar um bug; o seu usuário do Windows é removido'
        t_saves = 'Abrir a pasta de saves'; t_saves_note = 'saves e settings.ini'
        t_cache = 'Limpar o cache de shaders'; t_cache_note = 'só depois de uma atualização que o quebre'
        t_page = 'Página do projeto'; t_page_note = 'código, issues, documentação'
        close_on_play = 'Fechar esta janela quando o jogo abrir'; play = 'JOGAR'
        m_no_layer = 'O clancy.exe não foi encontrado.'; m_no_zip = 'Nenhum zip foi gerado (ainda não há logs?).'
        m_close_game = 'Feche o jogo primeiro.'
        m_clear = 'Apagar o cache de shaders ({0} MB)? A próxima abertura compila todos os shaders de novo (10 minutos ou mais).'
        m_folder = 'Escolha a pasta da sua cópia do jogo (a que tem o game_scarlett_master.exe).'
        m_agility = 'bin\D3D12 não tem o D3D12Core.dll: nenhum dispositivo pode ser criado. Abrir mesmo assim?'
        m_running = 'O jogo já está aberto. Abrir outro?'; m_failed = 'Não foi possível abrir: {0}'
    }
}

# --- where the layer is -----------------------------------------------------------------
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

# --- settings -----------------------------------------------------------------------------
$defaults = [ordered]@{
    ui_language = ''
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
    prompts = 'xbox'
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

# --- what a choice sets -----------------------------------------------------------------------
# A choice the F10 menu also offers is written into the title's own files
# (settings.ini and menu_style.ini under data\<title id>), so the menu can
# still change it while playing; a variable would lock it there. The rest
# are variables.
function Get-TitleId([string]$gameDir) {
    $config = Join-Path $gameDir 'MicrosoftGame.config'
    if (-not (Test-Path -LiteralPath $config)) { return $null }
    $m = [regex]::Match((Get-Content -LiteralPath $config -Raw), '<TitleId>\s*([0-9A-Fa-f]{8})\s*</TitleId>')
    if ($m.Success) { return $m.Groups[1].Value.ToUpperInvariant() }
    return $null
}

function Get-MenuChoices($s, $layer) {
    $file = [ordered]@{}
    $menu = [ordered]@{}
    if ($s.language -eq 'auto') { $file.language = 'default' } else { $file.language = $s.language }
    $file.resolution = $s.resolution
    $file.frame_rate = $s.frame_rate
    $modes = @{ 'fsr native' = 'native'; 'fsr quality' = 'quality'; 'fsr balanced' = 'balanced'; 'fsr performance' = 'performance' }
    if ($modes.ContainsKey($s.upscaler) -and (Test-Fsr $layer)) {
        $file.upscaler = 'fsr'
        $file.upscaler_mode = $modes[$s.upscaler]
        $file.upscaler_sharpening = $s.sharpening
        switch ($s.frame_generation) {
            'fsr 2x' { $file.frame_generator = 'fsr'; $file.frame_generation = '2x' }
            'mvfg 2x' { $file.frame_generator = 'mvfg'; $file.frame_generation = '2x' }
            'mvfg 3x' { $file.frame_generator = 'mvfg'; $file.frame_generation = '3x' }
            'mvfg 4x' { $file.frame_generator = 'mvfg'; $file.frame_generation = '4x' }
            default { $file.frame_generation = 'off' }
        }
    } else {
        $file.upscaler = 'off'
        $file.frame_generation = 'off'
    }
    # The menu's exposure steps; the slider's value goes to the nearest.
    $steps = @(-2.0, -1.5, -1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0)
    $ev = [double]::Parse($s.exposure, [Globalization.CultureInfo]::InvariantCulture)
    $near = $steps | Sort-Object { [math]::Abs($_ - $ev) } | Select-Object -First 1
    if ($near -eq 0) { $file.exposure = 'default' } else { $file.exposure = $near.ToString('+0.0#;-0.0#', [Globalization.CultureInfo]::InvariantCulture) }
    $file.texture_detail = $s.texture_detail
    $file.first_person = $s.first_person

    if ($s.window_mode -ne 'fullscreen') { $menu.display_mode = $s.window_mode }
    if ($s.hdr -eq 'on') { $menu.output = '1' } else { $menu.output = '0' }
    $menu.prompts = $s.prompts
    $menu.controls = $s.input
    if ($s.ds_triggers -eq 'on') { $menu.ds_triggers = '1' } else { $menu.ds_triggers = '0' }
    if ($s.perf_panel -eq 'on') { $menu.perf_overlay = '1' } else { $menu.perf_overlay = '0' }
    return @{ File = $file; Menu = $menu }
}

# Sets key = value lines in an ini file, keeping every other line.
function Set-IniValues([string]$path, $values) {
    $lines = New-Object Collections.Generic.List[string]
    if (Test-Path -LiteralPath $path) { foreach ($l in [IO.File]::ReadAllLines($path)) { $lines.Add($l) } }
    foreach ($k in $values.Keys) {
        $line = '{0} = {1}' -f $k, $values[$k]
        $at = -1
        for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match ('^\s*' + [regex]::Escape($k) + '\s*=')) { $at = $i } }
        if ($at -ge 0) { $lines[$at] = $line } else { $lines.Add($line) }
    }
    New-Item -ItemType Directory -Force (Split-Path -Parent $path) | Out-Null
    [IO.File]::WriteAllLines($path, $lines, [Text.UTF8Encoding]::new($false))
}

function Get-Environment($s, $layer, [bool]$filesWritten) {
    $e = [ordered]@{}
    $e.CLANCY_GAME_DIR = $s.game_dir
    $e.CLANCY_DATA_DIR = Join-Path $layer.Home 'data'
    $e.CLANCY_CACHE_DIR = Join-Path $layer.Home 'cache'
    if ($layer.Replace) { $e.CLANCY_SHADER_REPLACE = $layer.Replace }
    if ($s.skip_intro -eq 'on') { $e.CLANCY_SKIP_INTRO = '1' }
    if ($s.window_mode -eq 'fullscreen') { $e.CLANCY_DISPLAY_MODE = 'fullscreen' }
    if ($s.screen_size -eq 'on') { $e.CLANCY_DISPLAY_SIZE = 'host' }
    if (Test-Fsr $layer) {
        $e.CLANCY_FSR_PATH = Join-Path $layer.Bin 'fsr'
        if ($s.fsr_version -eq '3.1') { $e.CLANCY_FSR_VERSION = '3' }
    }
    if (-not $filesWritten) {
        # No title id (no MicrosoftGame.config): the menu's choices as variables.
        $c = Get-MenuChoices $s $layer
        $names = @{ language = 'CLANCY_LANGUAGE'; resolution = 'CLANCY_RESOLUTION'; upscaler = 'CLANCY_UPSCALER'; frame_rate = 'CLANCY_FRAME_RATE'; output = 'CLANCY_HDR'
            upscaler_sharpening = 'CLANCY_SHARPENING'; exposure = 'CLANCY_EXPOSURE'; frame_generation = 'CLANCY_FRAME_GENERATION'
            frame_generator = 'CLANCY_FRAME_GENERATOR'; texture_detail = 'CLANCY_TEXTURE_DETAIL'; first_person = 'CLANCY_FIRST_PERSON'
            display_mode = 'CLANCY_DISPLAY_MODE'; prompts = 'CLANCY_PROMPTS'; controls = 'CLANCY_CONTROLS'
            ds_triggers = 'CLANCY_DS_TRIGGERS'; perf_overlay = 'CLANCY_PERF_OVERLAY' }
        $scales = @{ native = '1'; quality = '0.667'; balanced = '0.58'; performance = '0.5' }
        foreach ($pair in @($c.File.GetEnumerator()) + @($c.Menu.GetEnumerator())) {
            if ($pair.Key -eq 'upscaler_mode') { $e.CLANCY_UPSCALER_SCALE = $scales[$pair.Value]; continue }
            if ($pair.Value -ne 'default' -and $names.ContainsKey($pair.Key)) { $e[$names[$pair.Key]] = $pair.Value }
        }
    }

    if ($s.darner_mouse -eq 'on') { $e.CLANCY_MNK = '1' } else { $e.CLANCY_MNK = '0' }
    if ($s.mouse_sens -ne '1.0') { $e.CLANCY_MOUSE_SENS = $s.mouse_sens }
    if ($s.invert_y -eq 'on') { $e.CLANCY_MOUSE_INVERT_Y = '1' }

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
    $id = Get-TitleId $s.game_dir
    $c = Get-MenuChoices $s $layer
    if ($id) {
        $folder = Join-Path (Join-Path $layer.Home 'data') $id
        $files = @(@((Join-Path $folder 'settings.ini'), $c.File), @((Join-Path $folder 'menu_style.ini'), $c.Menu))
        foreach ($f in $files) {
            if ($DryRun) { foreach ($k in $f[1].Keys) { "{0}: {1} = {2}" -f $f[0], $k, $f[1][$k] } }
            else { Set-IniValues $f[0] $f[1] }
        }
    }
    $e = Get-Environment $s $layer ([bool]$id)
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

# The launcher's language: -Lang, else launcher.ini, else Windows' own.
if ($Lang) { $settings.ui_language = $Lang }
if (-not $texts.ContainsKey($settings.ui_language)) {
    if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'pt') { $settings.ui_language = 'pt' } else { $settings.ui_language = 'en' }
}
$T = $texts[$settings.ui_language]

# --- the window -----------------------------------------------------------------------------------
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$accent = [Drawing.Color]::FromArgb(255, 56, 132, 255)
$accentHover = [Drawing.Color]::FromArgb(255, 86, 154, 255)
$dark = [Drawing.Color]::FromArgb(255, 18, 20, 28)
$panel = [Drawing.Color]::FromArgb(255, 248, 249, 251)
$muted = [Drawing.Color]::FromArgb(255, 120, 128, 142)
$good = [Drawing.Color]::FromArgb(255, 38, 150, 84)
$bad = [Drawing.Color]::FromArgb(255, 196, 64, 56)

$form = New-Object Windows.Forms.Form
$form.Text = 'Clancy'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object Drawing.Size(680, 600)
$form.Font = New-Object Drawing.Font('Segoe UI', 9.5)
$form.BackColor = $panel
if ($layer) { try { $form.Icon = [Drawing.Icon]::ExtractAssociatedIcon($layer.Exe) } catch { } }

# Header: name, line under it, the status pill, the language.
$header = New-Object Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 84; $header.BackColor = $dark
$stripe = New-Object Windows.Forms.Panel
$stripe.Dock = 'Bottom'; $stripe.Height = 3; $stripe.BackColor = $accent
$title = New-Object Windows.Forms.Label
$title.Text = 'CLANCY'; $title.ForeColor = [Drawing.Color]::White
$title.Font = New-Object Drawing.Font('Segoe UI Semibold', 22)
$title.Location = New-Object Drawing.Point(18, 8); $title.AutoSize = $true
$subtitle = New-Object Windows.Forms.Label
$subtitle.Text = $T.subtitle; $subtitle.ForeColor = [Drawing.Color]::FromArgb(255, 160, 168, 184)
$subtitle.Location = New-Object Drawing.Point(21, 52); $subtitle.AutoSize = $true
$pill = New-Object Windows.Forms.Label
$pill.ForeColor = [Drawing.Color]::White; $pill.TextAlign = 'MiddleCenter'
$pill.Font = New-Object Drawing.Font('Segoe UI Semibold', 9)
$pill.Location = New-Object Drawing.Point(440, 48); $pill.Size = New-Object Drawing.Size(222, 24)
$langBox = New-Object Windows.Forms.ComboBox
$langBox.DropDownStyle = 'DropDownList'; $langBox.Location = New-Object Drawing.Point(540, 14); $langBox.Width = 122
[void]$langBox.Items.AddRange(@('English', 'Português'))
if ($settings.ui_language -eq 'pt') { $langBox.SelectedIndex = 1 } else { $langBox.SelectedIndex = 0 }
$header.Controls.AddRange(@($stripe, $title, $subtitle, $pill, $langBox))

$tabs = New-Object Windows.Forms.TabControl
$tabs.Location = New-Object Drawing.Point(14, 98); $tabs.Size = New-Object Drawing.Size(652, 424)
$tabs.Padding = New-Object Drawing.Point(14, 5)

function New-Tab([string]$name) {
    $t = New-Object Windows.Forms.TabPage
    $t.Text = $name; $t.BackColor = [Drawing.Color]::White
    [void]$tabs.TabPages.Add($t)
    return $t
}
function New-Group($page, [string]$text, [int]$y, [int]$h) {
    $g = New-Object Windows.Forms.GroupBox
    $g.Text = $text; $g.Location = New-Object Drawing.Point(12, $y); $g.Size = New-Object Drawing.Size(612, $h)
    $g.Font = New-Object Drawing.Font('Segoe UI Semibold', 9.5)
    $page.Controls.Add($g)
    return $g
}
function Plain($c) { $c.Font = New-Object Drawing.Font('Segoe UI', 9.5); return $c }
function Add-Label($parent, [string]$text, [int]$y, [int]$x = 16) {
    $l = Plain (New-Object Windows.Forms.Label)
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, ($y + 3)); $l.AutoSize = $true
    $parent.Controls.Add($l)
    return $l
}
function Add-Note($parent, [string]$text, [int]$y, [int]$x = 384) {
    $l = Plain (New-Object Windows.Forms.Label)
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, ($y + 3)); $l.AutoSize = $true; $l.ForeColor = $muted
    $l.Font = New-Object Drawing.Font('Segoe UI', 8.5)
    $parent.Controls.Add($l)
    return $l
}
function Add-Choice($parent, [string]$label, [string[]]$items, [string]$value, [int]$y, [string]$note = '') {
    [void](Add-Label $parent $label $y)
    $c = Plain (New-Object Windows.Forms.ComboBox)
    $c.DropDownStyle = 'DropDownList'; $c.Location = New-Object Drawing.Point(206, $y); $c.Width = 170
    [void]$c.Items.AddRange($items)
    if ($items -contains $value) { $c.SelectedItem = $value } else { $c.SelectedItem = $items[0] }
    $parent.Controls.Add($c)
    if ($note) { [void](Add-Note $parent $note $y) }
    return $c
}
function Add-Check($parent, [string]$text, [string]$value, [int]$y, [int]$x = 206) {
    $c = Plain (New-Object Windows.Forms.CheckBox)
    $c.Text = $text; $c.Location = New-Object Drawing.Point($x, $y); $c.AutoSize = $true
    $c.Checked = $value -eq 'on'
    $parent.Controls.Add($c)
    return $c
}
function Style-Flat($b, [Drawing.Color]$back, [Drawing.Color]$hover, [Drawing.Color]$fore) {
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $back; $b.ForeColor = $fore; $b.Cursor = [Windows.Forms.Cursors]::Hand
    $b.FlatAppearance.MouseOverBackColor = $hover
}
function Add-Button($parent, [string]$text, [int]$x, [int]$y, [int]$w, [scriptblock]$onClick) {
    $b = Plain (New-Object Windows.Forms.Button)
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, 30)
    Style-Flat $b ([Drawing.Color]::FromArgb(255, 232, 236, 244)) ([Drawing.Color]::FromArgb(255, 214, 224, 242)) ([Drawing.Color]::FromArgb(255, 30, 36, 48))
    $b.Add_Click($onClick)
    $parent.Controls.Add($b)
    return $b
}
function OnOff([bool]$b) { if ($b) { return 'on' } return 'off' }

# --- Game ------------------------------------------------------------------------------------------
$tGame = New-Tab $T.tab_game
$gGame = New-Group $tGame $T.grp_game 10 188
[void](Add-Label $gGame $T.game_folder 30)
$gameBox = Plain (New-Object Windows.Forms.TextBox)
$gameBox.Location = New-Object Drawing.Point(206, 30); $gameBox.Width = 290; $gameBox.Text = $settings.game_dir
$gGame.Controls.Add($gameBox)
[void](Add-Button $gGame $T.browse 504 28 94 {
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = $T.browse_desc
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -eq 'OK') { $gameBox.Text = $dlg.SelectedPath.TrimEnd('\') }
})
$cConsole = Add-Choice $gGame $T.console @('series-x', 'series-s') $settings.console 64 $T.console_note
$cLanguage = Add-Choice $gGame $T.game_language @('auto', 'en', 'pt-BR', 'es', 'de', 'fr', 'pl', 'tr', 'zh-CN', 'zh-TW') $settings.language 96 $T.game_language_note
$cPrompts = Add-Choice $gGame $T.prompts @('xbox', 'auto', 'playstation', 'keys') $settings.prompts 128 $T.prompts_note
$cSkip = Add-Check $gGame $T.skip_intro $settings.skip_intro 156

$gStatus = New-Group $tGame $T.grp_status 206 176
$statusRows = @{}
$rowY = 28
foreach ($key in 'st_layer', 'st_agility', 'st_fsr', 'st_game', 'st_cache') {
    $n = Add-Label $gStatus $T[$key] $rowY
    $dot = Plain (New-Object Windows.Forms.Label)
    $dot.Text = [char]0x25CF; $dot.Location = New-Object Drawing.Point(244, ($rowY + 2)); $dot.AutoSize = $true
    $v = Plain (New-Object Windows.Forms.Label)
    $v.Location = New-Object Drawing.Point(262, ($rowY + 3)); $v.Size = New-Object Drawing.Size(240, 20)
    $gStatus.Controls.AddRange(@($dot, $v))
    $statusRows[$key] = @($dot, $v)
    $rowY += 29
}
$getAgility = Add-Button $gStatus $T.get_it 508 54 90 { Start-Process $agilityUrl }
$getFsr = Add-Button $gStatus $T.get_it 508 83 90 { Start-Process $fsrUrl }

function Set-Row([string]$key, [bool]$ok, [string]$text) {
    $color = $bad; if ($ok) { $color = $good }
    $statusRows[$key][0].ForeColor = $color
    $statusRows[$key][1].Text = $text
}
function Update-Status {
    Set-Row 'st_layer' ([bool]$layer) ($(if ($layer) { $T.found } else { $T.not_found }))
    $ag = Test-Agility $layer
    Set-Row 'st_agility' $ag ($(if ($ag) { $T.found } else { $T.agility_missing }))
    $getAgility.Visible = -not $ag
    $fs = Test-Fsr $layer
    Set-Row 'st_fsr' $fs ($(if ($fs) { $T.found } else { $T.fsr_missing }))
    $getFsr.Visible = -not $fs
    $gd = Test-GameDir $gameBox.Text.Trim()
    Set-Row 'st_game' $gd ($(if ($gd) { $T.game_ok } elseif ($gameBox.Text) { $T.game_wrong } else { $T.game_none }))
    if ($layer) {
        $mb = Get-FolderMb (Join-Path $layer.Home 'cache')
        Set-Row 'st_cache' $true ($(if ($mb -gt 0) { $T.cache_mb -f $mb } else { $T.cache_empty }))
    } else {
        Set-Row 'st_cache' $false '-'
    }
    if ($layer -and $ag -and $gd) { $pill.Text = $T.ready; $pill.BackColor = $good }
    else { $pill.Text = $T.missing; $pill.BackColor = $bad }
}
$gameBox.Add_TextChanged({ Update-Status })

# --- Display -----------------------------------------------------------------------------------------
$tDisplay = New-Tab $T.tab_display
$gWin = New-Group $tDisplay $T.grp_window 10 140
$cWindow = Add-Choice $gWin $T.window @('borderless', 'fullscreen', 'windowed') $settings.window_mode 30 $T.window_note
$cRes = Add-Choice $gWin $T.resolution @('default', '3840x2160', '2560x1440', '1920x1080', '1664x936', '1280x720') $settings.resolution 64 $T.resolution_note
$cScreen = Add-Check $gWin $T.screen $settings.screen_size 100
$gFrame = New-Group $tDisplay $T.grp_frame 160 160
$cRate = Add-Choice $gFrame $T.rate @('30', '40', '60') $settings.frame_rate 30 $T.rate_note
$cHdr = Add-Check $gFrame $T.hdr $settings.hdr 66
[void](Add-Label $gFrame $T.exposure 104)
$expBar = New-Object Windows.Forms.TrackBar
$expBar.Location = New-Object Drawing.Point(200, 98); $expBar.Width = 260
$expBar.Minimum = -20; $expBar.Maximum = 20; $expBar.TickFrequency = 5; $expBar.SmallChange = 1; $expBar.LargeChange = 5
$expBar.Value = [int]([double]::Parse($settings.exposure, [Globalization.CultureInfo]::InvariantCulture) * 10)
$gFrame.Controls.Add($expBar)
$expNote = Add-Note $gFrame '' 104 470
$expBar.Add_ValueChanged({ $expNote.Text = ('{0:+0.0;-0.0;0.0}' -f ($expBar.Value / 10.0)) })
$expNote.Text = ('{0:+0.0;-0.0;0.0}' -f ($expBar.Value / 10.0))
[void](Add-Note $tDisplay $T.live_note 334 16)

# --- Quality ------------------------------------------------------------------------------------------
$tQuality = New-Tab $T.tab_quality
$gAa = New-Group $tQuality $T.grp_aa 10 196
$cUp = Add-Choice $gAa $T.upscaler @('fsr native', 'fsr quality', 'fsr balanced', 'fsr performance', 'game taa') $settings.upscaler 30 $T.upscaler_note
$cFsrV = Add-Choice $gAa $T.fsr_version @('newest', '3.1') $settings.fsr_version 64 $T.fsr_version_note
$cSharp = Add-Choice $gAa $T.sharpening @('default', 'off', '0.2', '0.4', '0.6', '0.8', '1') $settings.sharpening 98 $T.sharpening_note
$cFg = Add-Choice $gAa $T.framegen @('off', 'fsr 2x', 'mvfg 2x', 'mvfg 3x', 'mvfg 4x') $settings.frame_generation 132 $T.framegen_note
$fsrHint = Add-Note $gAa '' 166 16
$gMem = New-Group $tQuality $T.grp_memory 216 108
$cTex = Add-Choice $gMem $T.texture @('full', '1 level down', '2 levels down') $settings.texture_detail 30 $T.texture_note
$cBudget = Add-Choice $gMem $T.budget @('default', '3000', '2500', '2000', '1500') $settings.stream_budget 64 $T.budget_note
function Update-Quality {
    $fs = Test-Fsr $layer
    $usesFsr = $fs -and ($cUp.SelectedItem -ne 'game taa')
    $cFsrV.Enabled = $usesFsr; $cSharp.Enabled = $usesFsr; $cFg.Enabled = $usesFsr
    if (-not $fs) { $fsrHint.Text = $T.no_fsr }
    elseif ($cUp.SelectedItem -ne 'fsr native' -and $cUp.SelectedItem -ne 'game taa') { $fsrHint.Text = $T.upscaling_note }
    else { $fsrHint.Text = '' }
}
$cUp.Add_SelectedIndexChanged({ Update-Quality })

# --- Controls -----------------------------------------------------------------------------------------
$tControls = New-Tab $T.tab_controls
$gIn = New-Group $tControls $T.grp_input 10 168
$cInput = Add-Choice $gIn $T.input @('auto', 'mnk', 'pad') $settings.input 30 $T.input_note
$cDarner = Add-Check $gIn $T.mouse_camera $settings.darner_mouse 66
$cSens = Add-Choice $gIn $T.sens @('0.5', '0.75', '1.0', '1.25', '1.5', '2.0') $settings.mouse_sens 98
$cInvert = Add-Check $gIn $T.invert $settings.invert_y 132
$gPad = New-Group $tControls $T.grp_pad 188 120
$cTrig = Add-Check $gPad $T.triggers $settings.ds_triggers 30
$cFirst = Add-Check $gPad $T.first_person $settings.first_person 60
[void](Add-Note $gPad $T.pad_note 90 16)

# --- Advanced -----------------------------------------------------------------------------------------
$tAdv = New-Tab $T.tab_advanced
$gDbg = New-Group $tAdv $T.grp_debug 10 90
$cPerf = Add-Check $gDbg $T.perf $settings.perf_panel 28 16
$cMetrics = Add-Check $gDbg $T.metrics $settings.metrics 56 16
$gPipe = New-Group $tAdv $T.grp_pipelines 110 100
$cAll = Add-Check $gPipe $T.all_pipes $settings.pipelines_all 28 16
$cWait = Add-Choice $gPipe $T.wait @('off', '4', '8', '16') $settings.pipeline_wait 60 $T.wait_note
$gExtra = New-Group $tAdv $T.grp_extra 220 90
$extraBox = Plain (New-Object Windows.Forms.TextBox)
$extraBox.Location = New-Object Drawing.Point(16, 28); $extraBox.Width = 580; $extraBox.Text = $settings.extra
$gExtra.Controls.Add($extraBox)
[void](Add-Note $gExtra $T.extra 58 16)

# --- Tools --------------------------------------------------------------------------------------------
$tTools = New-Tab $T.tab_tools
function Need-Layer { if (-not $layer) { [void][Windows.Forms.MessageBox]::Show($T.m_no_layer, 'Clancy', 'OK', 'Warning'); return $false } return $true }
$toolY = 20
function Add-Tool([string]$text, [string]$note, [scriptblock]$onClick) {
    [void](Add-Button $tTools $text 16 $script:toolY 220 $onClick)
    [void](Add-Note $tTools $note ($script:toolY + 4) 250)
    $script:toolY += 46
}
Add-Tool $T.t_logs $T.t_logs_note {
    if (Need-Layer) { $d = Join-Path $layer.Home 'logs'; New-Item -ItemType Directory -Force $d | Out-Null; Start-Process explorer.exe $d }
}
Add-Tool $T.t_zip $T.t_zip_note {
    if (-not (Need-Layer)) { return }
    $env:CLANCY_DATA_DIR = Join-Path $layer.Home 'data'
    Start-Process -FilePath $layer.Exe -ArgumentList 'zip-logs' -WorkingDirectory $layer.Home -WindowStyle Hidden -Wait
    $zip = Get-ChildItem -LiteralPath (Join-Path $layer.Home 'logs') -Filter '*.zip' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($zip) { Start-Process explorer.exe ('/select,"{0}"' -f $zip.FullName) }
    else { [void][Windows.Forms.MessageBox]::Show($T.m_no_zip, 'Clancy', 'OK', 'Information') }
}
Add-Tool $T.t_saves $T.t_saves_note {
    if (Need-Layer) { $d = Join-Path $layer.Home 'data'; New-Item -ItemType Directory -Force $d | Out-Null; Start-Process explorer.exe $d }
}
Add-Tool $T.t_cache $T.t_cache_note {
    if (-not (Need-Layer)) { return }
    if (Get-Process clancy -ErrorAction SilentlyContinue) {
        [void][Windows.Forms.MessageBox]::Show($T.m_close_game, 'Clancy', 'OK', 'Warning'); return
    }
    $d = Join-Path $layer.Home 'cache'
    $answer = [Windows.Forms.MessageBox]::Show(($T.m_clear -f (Get-FolderMb $d)), 'Clancy', 'YesNo', 'Question')
    if ($answer -eq 'Yes') {
        Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        Update-Status
    }
}
Add-Tool $T.t_page $T.t_page_note { Start-Process $repoUrl }

# --- bottom bar ---------------------------------------------------------------------------------------
$cClose = Plain (New-Object Windows.Forms.CheckBox)
$cClose.Text = $T.close_on_play; $cClose.AutoSize = $true
$cClose.Location = New-Object Drawing.Point(18, 548); $cClose.Checked = $settings.close_on_play -eq 'on'
$form.Controls.Add($cClose)

$play = New-Object Windows.Forms.Button
$play.Text = $T.play; $play.Font = New-Object Drawing.Font('Segoe UI Semibold', 12)
$play.Location = New-Object Drawing.Point(506, 534); $play.Size = New-Object Drawing.Size(160, 48)
Style-Flat $play $accent $accentHover ([Drawing.Color]::White)
$play.Enabled = [bool]$layer
$form.AcceptButton = $play

function Collect-Settings {
    if ($langBox.SelectedIndex -eq 1) { $settings.ui_language = 'pt' } else { $settings.ui_language = 'en' }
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
        [void][Windows.Forms.MessageBox]::Show($T.m_folder, 'Clancy', 'OK', 'Warning')
        return
    }
    if (-not (Test-Agility $layer)) {
        $tabs.SelectedTab = $tGame
        if ([Windows.Forms.MessageBox]::Show($T.m_agility, 'Clancy', 'YesNo', 'Warning') -ne 'Yes') { return }
    }
    if (Get-Process clancy -ErrorAction SilentlyContinue) {
        if ([Windows.Forms.MessageBox]::Show($T.m_running, 'Clancy', 'YesNo', 'Warning') -ne 'Yes') { return }
    }
    Collect-Settings
    Write-Settings $settings
    try {
        Start-Layer $settings $layer
        if ($cClose.Checked) { $form.Close() }
    } catch {
        [void][Windows.Forms.MessageBox]::Show(($T.m_failed -f $_.Exception.Message), 'Clancy', 'OK', 'Error')
    }
})
$form.Controls.Add($play)

# A new language: the choices are kept and the window is made again in it.
$script:reopen = $false
$langBox.Add_SelectedIndexChanged({
    $want = 'en'; if ($langBox.SelectedIndex -eq 1) { $want = 'pt' }
    if ($want -ne $settings.ui_language) { $script:reopen = $true; $form.Close() }
})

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
        $bmp.Save((Join-Path $Screenshot ('launcher-{0}-{1}.png' -f $settings.ui_language, ($tabs.TabPages.IndexOf($page) + 1))), [Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
    }
    $form.Hide()
    exit 0
}
[void]$form.ShowDialog()
if ($script:reopen) {
    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f $MyInvocation.MyCommand.Path)) -WindowStyle Hidden
}
