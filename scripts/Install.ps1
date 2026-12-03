# Instala ou atualiza a skin HomelabMonitor na pasta de skins do Rainmeter.
# Preserva Config.inc e Estado.inc ja existentes no destino (ideal para reimplantacao pos-formatacao).
# Uso:
#   powershell -ExecutionPolicy Bypass -File ".\scripts\Install.ps1"

param(
    [string]$Destination = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Rainmeter\Skins\HomelabMonitor'),
    [switch]$ForceConfig
)

$ErrorActionPreference = 'Stop'

$SourceRoot = Split-Path $PSScriptRoot -Parent
Write-Host "Origem : $SourceRoot"
Write-Host "Destino: $Destination"

# Encerra eventual watcher do controle Xbox em execucao antes de atualizar os scripts
try {
    $stopEv = [System.Threading.EventWaitHandle]::OpenExisting('Local\HomeLabMonitorXboxStop')
    [void]$stopEv.Set()
    $stopEv.Dispose()
    Start-Sleep -Milliseconds 300
} catch { }

New-Item -ItemType Directory -Path $Destination -Force | Out-Null

# Copia arquivos principais e pastas padronizadas
Copy-Item -Path (Join-Path $SourceRoot 'HomelabMonitor.ini') -Destination $Destination -Force
Copy-Item -Path (Join-Path $SourceRoot 'Config.example.inc') -Destination $Destination -Force

foreach ($dir in @('images', 'lua', 'scripts')) {
    $srcDir = Join-Path $SourceRoot $dir
    $dstDir = Join-Path $Destination $dir
    if (Test-Path $dstDir) { Remove-Item -Path $dstDir -Recurse -Force }
    Copy-Item -Path $srcDir -Destination $dstDir -Recurse -Force
}

# Remove arquivos legados da raiz do destino (versoes anteriores sem subpastas)
$legacyFiles = @(
    'apt.lua', 'gpu.lua', 'mem.lua', 'os.lua', 'uptime.lua', 'winver.lua', 'xbox.lua',
    'PiholeToggle.ps1', 'PiholeToggle.config.example.ps1', 'PiholeControl.config.example.ps1',
    'XboxStatus.ps1', 'XboxProbe.ps1'
)
foreach ($f in $legacyFiles) {
    $p = Join-Path $Destination $f
    if (Test-Path $p) { Remove-Item -Path $p -Force }
}

# Preserva Estado.inc existente no destino; cria na primeira instalacao
$dstEstado = Join-Path $Destination 'Estado.inc'
if (-not (Test-Path $dstEstado)) {
    Copy-Item -Path (Join-Path $SourceRoot 'Estado.inc') -Destination $dstEstado
}

# Preserva Config.inc existente no destino; se nao existir, usa o local ou o Config.example.inc
$dstConfig = Join-Path $Destination 'Config.inc'
$srcConfig = Join-Path $SourceRoot 'Config.inc'
if ($ForceConfig -or -not (Test-Path $dstConfig)) {
    if (Test-Path $srcConfig) {
        Copy-Item -Path $srcConfig -Destination $dstConfig -Force
        Write-Host 'Config.inc copiado da origem.'
    } else {
        Copy-Item -Path (Join-Path $SourceRoot 'Config.example.inc') -Destination $dstConfig -Force
        Write-Warning "Config.inc criado a partir do exemplo. Edite $dstConfig com seu IP e senha do Pi-hole."
    }
} else {
    Write-Host 'Config.inc existente preservado.'
}

# Recarrega o Rainmeter se estiver em execucao
$rmProc = Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($rmProc -and $rmProc.Path) {
    & $rmProc.Path '!RefreshApp'
    Write-Host 'Rainmeter recarregado.'
} else {
    Write-Host 'Instalacao concluida. Abra o Rainmeter e carregue HomelabMonitor\HomelabMonitor.ini.'
}
