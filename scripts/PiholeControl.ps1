# Controla o bloqueio DNS do Pi-hole (API v6) a partir do widget Rainmeter.
# Le PiholeUrl, PiholePassword e PiholeDisableSeconds de Config.inc (na raiz da skin).
# Uso manual para teste:
#   powershell -ExecutionPolicy Bypass -File ".\scripts\PiholeControl.ps1" -Action status

param(
    [ValidateSet('toggle', 'status')][string]$Action = 'status',
    [string]$Rainmeter = '',
    [string]$Config    = '',
    [string]$CorOk     = '90,200,130,255',
    [string]$CorCrit   = '255,85,85,255',
    [string]$CorAviso  = '255,190,80,255'
)

$ErrorActionPreference = 'Stop'

function Read-IniConfig([string]$Path) {
    $map = @{}
    if (-not (Test-Path $Path)) { return $map }
    foreach ($rawLine in Get-Content -Path $Path -Encoding UTF8) {
        $line = $rawLine.Trim()
        if ($line -eq '' -or $line.StartsWith(';') -or $line.StartsWith('#') -or $line.StartsWith('[')) {
            continue
        }
        $idx = $line.IndexOf('=')
        if ($idx -gt 0) {
            $k = $line.Substring(0, $idx).Trim()
            $v = $line.Substring($idx + 1).Trim()
            $map[$k] = $v
        }
    }
    return $map
}

function Get-BlockingEnabled([string]$Url, [hashtable]$Headers) {
    $r = Invoke-RestMethod -Uri "$Url/api/dns/blocking" -Headers $Headers -TimeoutSec 6
    return (([string]$r.blocking) -in @('enabled', 'True'))
}

function Update-Widget([string]$RmExe, [string]$SkinCfg, [string]$Text, [string]$Color, [string]$ErrMsg) {
    if ($RmExe -and $SkinCfg) {
        & $RmExe '!SetVariable' 'PiText'  $Text  $SkinCfg
        & $RmExe '!SetVariable' 'PiColor' $Color $SkinCfg
        & $RmExe '!UpdateMeter' 'BtnPi'   $SkinCfg
        & $RmExe '!UpdateMeter' 'TxtPi'   $SkinCfg
        & $RmExe '!UpdateMeter' 'IcoPi'   $SkinCfg
        & $RmExe '!Redraw'      $SkinCfg
    } else {
        Write-Host "Estado: $Text"
        if ($ErrMsg) { Write-Host "Erro: $ErrMsg" }
    }
}

$PiholeUrl      = ''
$AppPassword    = ''
$DisableSeconds = 0

if ($PSScriptRoot) {
    $SkinRoot = Split-Path $PSScriptRoot -Parent
    $iniCfg   = Read-IniConfig (Join-Path $SkinRoot 'Config.inc')
    if ($iniCfg.ContainsKey('PiholeUrl'))            { $PiholeUrl      = $iniCfg['PiholeUrl'].TrimEnd('/') }
    if ($iniCfg.ContainsKey('PiholePassword'))       { $AppPassword    = $iniCfg['PiholePassword'] }
    if ($iniCfg.ContainsKey('PiholeDisableSeconds')) { $DisableSeconds = [int]$iniCfg['PiholeDisableSeconds'] }

    # Fallback legado caso o usuario mantenha um PiholeControl.config.ps1
    $legacyCfg = Join-Path $SkinRoot 'PiholeControl.config.ps1'
    if ((-not $PiholeUrl -or -not $AppPassword) -and (Test-Path $legacyCfg)) {
        . $legacyCfg
        if ($PiholeUrl) { $PiholeUrl = $PiholeUrl.TrimEnd('/') }
    }
}

if (-not $PiholeUrl -or -not $AppPassword -or $AppPassword -eq 'SUA_SENHA_DE_APLICATIVO') {
    Update-Widget $Rainmeter $Config 'CONFIG' $CorAviso 'Configure PiholeUrl e PiholePassword em Config.inc.'
    exit 0
}

$sid   = $null
$err   = $null
$text  = 'ERRO'
$color = $CorAviso

# Evita execucoes simultaneas (consulta no carregamento x clique no botao)
$mutex = New-Object System.Threading.Mutex($false, 'PiholeControlRainmeterMutex')
$got   = $false

try {
    try { $got = $mutex.WaitOne(10000) }
    catch [System.Threading.AbandonedMutexException] { $got = $true }
    if (-not $got) { exit 0 }

    try {
        # 1) Login (gera sessao temporaria na API v6)
        $auth = Invoke-RestMethod -Method Post -Uri "$PiholeUrl/api/auth" `
            -ContentType 'application/json' `
            -Body (@{ password = $AppPassword } | ConvertTo-Json) -TimeoutSec 6
        $sid = $auth.session.sid
        $headers = @{ sid = $sid }

        # 2) Estado atual
        $enabled = Get-BlockingEnabled $PiholeUrl $headers

        # 3) Clique no botao: alterna bloqueio e le o novo estado direto da resposta
        if ($Action -eq 'toggle') {
            if ($enabled) {
                $timer = if ($DisableSeconds -gt 0) { $DisableSeconds } else { $null }
                $body  = @{ blocking = $false; timer = $timer } | ConvertTo-Json
            } else {
                $body  = @{ blocking = $true; timer = $null } | ConvertTo-Json
            }
            $resp = Invoke-RestMethod -Method Post -Uri "$PiholeUrl/api/dns/blocking" -Headers $headers `
                -ContentType 'application/json' -Body $body -TimeoutSec 6
            if ($null -ne $resp -and $null -ne $resp.blocking) {
                $enabled = (([string]$resp.blocking) -in @('enabled', 'True'))
            } else {
                $enabled = Get-BlockingEnabled $PiholeUrl $headers
            }
        }

        if ($enabled) { $text = 'ATIVO';   $color = $CorOk   }
        else          { $text = 'PAUSADO'; $color = $CorCrit }

        # Atualiza a UI imediatamente antes do logout
        Update-Widget $Rainmeter $Config $text $color $null
    }
    catch {
        $err = $_.Exception.Message
        Update-Widget $Rainmeter $Config $text $color $err
    }
    finally {
        # 4) Logout em segundo plano (nao deixa sessoes abertas no Pi-hole)
        if ($sid) {
            try {
                Invoke-RestMethod -Method Delete -Uri "$PiholeUrl/api/auth" -Headers @{ sid = $sid } -TimeoutSec 4 | Out-Null
            } catch { }
        }
    }
}
finally {
    if ($got) {
        try { $mutex.ReleaseMutex() } catch { }
    }
    $mutex.Dispose()
}
