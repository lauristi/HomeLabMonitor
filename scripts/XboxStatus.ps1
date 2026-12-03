# Monitora o controle Xbox via XInput (conexao) + Windows.Gaming.Input (bateria).
#
# Modos de uso:
#   1) Watcher orientado a eventos (usado pelo Rainmeter em segundo plano, ~0% CPU em idle):
#      powershell -ExecutionPolicy Bypass -File ".\scripts\XboxStatus.ps1" -Watch -Rainmeter "C:\Program Files\Rainmeter\Rainmeter.exe" -Config "HomelabMonitor"
#   2) Leitura unica (Refresh manual / clique na linha do controle):
#      powershell -ExecutionPolicy Bypass -File ".\scripts\XboxStatus.ps1" [-Rainmeter ... -Config ...]
#   3) Diagnostico completo no terminal:
#      powershell -ExecutionPolicy Bypass -File ".\scripts\XboxStatus.ps1" -Probe
#
# As chamadas nativas do XInput e a ponte de eventos WinRT sao geradas em memoria (Reflection.Emit):
# nada e compilado nem gravado em disco.

param(
    [switch]$Probe,
    [switch]$Watch,
    [string]$Rainmeter = '',
    [string]$Config    = '',
    [int]$BatteryIntervalSec = 30
)

$ErrorActionPreference = 'Stop'

function Get-XInputApi {
    $asmName  = New-Object System.Reflection.AssemblyName 'XInputNative'
    $asm      = [System.AppDomain]::CurrentDomain.DefineDynamicAssembly($asmName, [System.Reflection.Emit.AssemblyBuilderAccess]::Run)
    $mod      = $asm.DefineDynamicModule('XInputNative')
    $tb       = $mod.DefineType('XInputNative.Api', [System.Reflection.TypeAttributes]'Public, Class')

    $attrs    = [System.Reflection.MethodAttributes]'Public, Static, PinvokeImpl'
    $conv     = [System.Reflection.CallingConventions]::Standard
    $native   = [System.Runtime.InteropServices.CallingConvention]::Winapi
    $charset  = [System.Runtime.InteropServices.CharSet]::Auto
    $preserve = [System.Reflection.MethodImplAttributes]::PreserveSig

    # DWORD XInputGetState(DWORD userIndex, XINPUT_STATE* state) (16 bytes)
    $m1 = $tb.DefinePInvokeMethod('XInputGetState', 'xinput1_4.dll', $attrs, $conv, [uint32], [Type[]]@([uint32], [byte[]]), $native, $charset)
    $m1.SetImplementationFlags($preserve)

    # DWORD XInputGetBatteryInformation(DWORD userIndex, BYTE devType, XINPUT_BATTERY_INFORMATION* info) (2 bytes)
    $m2 = $tb.DefinePInvokeMethod('XInputGetBatteryInformation', 'xinput1_4.dll', $attrs, $conv, [uint32], [Type[]]@([uint32], [byte], [byte[]]), $native, $charset)
    $m2.SetImplementationFlags($preserve)

    return $tb.CreateType()
}

function New-GamepadEventHandler([System.Threading.EventWaitHandle]$Signal) {
    [void][Windows.Gaming.Input.Gamepad, Windows.Gaming.Input, ContentType = WindowsRuntime]

    # Ponte IL estatica (4 instrucoes) para receber eventos WinRT em thread externa sem Runspace
    $asmName = New-Object System.Reflection.AssemblyName 'XboxEvBridge'
    $asm     = [System.AppDomain]::CurrentDomain.DefineDynamicAssembly($asmName, [System.Reflection.Emit.AssemblyBuilderAccess]::Run)
    $mod     = $asm.DefineDynamicModule('XboxEvBridge')
    $tb      = $mod.DefineType('XboxEvBridge.Signal', [System.Reflection.TypeAttributes]'Public, Class')
    $fld     = $tb.DefineField('Target', [System.Threading.EventWaitHandle], [System.Reflection.FieldAttributes]'Public, Static')
    $m       = $tb.DefineMethod('OnChanged', [System.Reflection.MethodAttributes]'Public, Static', [void], [Type[]]@([object], [Windows.Gaming.Input.Gamepad]))
    $il      = $m.GetILGenerator()
    $il.Emit([System.Reflection.Emit.OpCodes]::Ldsfld, $fld)
    $il.Emit([System.Reflection.Emit.OpCodes]::Callvirt, [System.Threading.EventWaitHandle].GetMethod('Set'))
    $il.Emit([System.Reflection.Emit.OpCodes]::Pop)
    $il.Emit([System.Reflection.Emit.OpCodes]::Ret)

    $bridgeType = $tb.CreateType()
    $bridgeType::Target = $Signal
    return [Delegate]::CreateDelegate([System.EventHandler[Windows.Gaming.Input.Gamepad]], $bridgeType.GetMethod('OnChanged'))
}

function Get-WgiGamepads([int]$Attempts = 10, [int]$DelayMs = 50) {
    [void][Windows.Gaming.Input.Gamepad, Windows.Gaming.Input, ContentType = WindowsRuntime]
    $pads = $null
    for ($t = 0; $t -lt $Attempts; $t++) {
        $pads = [Windows.Gaming.Input.Gamepad]::Gamepads
        if ($pads.Count -gt 0) { break }
        if ($DelayMs -gt 0) { Start-Sleep -Milliseconds $DelayMs }
    }
    return $pads
}

function Read-ControllerPayload($Api, [int]$WgiAttempts = 10, [int]$WgiDelayMs = 50) {
    for ($i = 0; $i -lt 4; $i++) {
        $state = New-Object byte[] 16
        if ($Api::XInputGetState([uint32]$i, $state) -eq 0) {
            $bat = New-Object byte[] 2
            $rb  = $Api::XInputGetBatteryInformation([uint32]$i, [byte]0, $bat)
            $bt  = 255; $bl = 255
            if ($rb -eq 0) { $bt = [int]$bat[0]; $bl = [int]$bat[1] }

            $pct = -1; $st = -1
            try {
                $pads = Get-WgiGamepads -Attempts $WgiAttempts -DelayMs $WgiDelayMs
                foreach ($p in $pads) {
                    $r = $p.TryGetBatteryReport()
                    if ($null -ne $r -and $null -ne $r.FullChargeCapacityInMilliwattHours -and $null -ne $r.RemainingCapacityInMilliwattHours) {
                        $full = [double]$r.FullChargeCapacityInMilliwattHours
                        $rem  = [double]$r.RemainingCapacityInMilliwattHours
                        if ($full -gt 0) { $pct = [int][Math]::Round(100.0 * $rem / $full) }
                        $st = [int]$r.Status
                        break
                    }
                }
            } catch { }

            return ('{0},{1},{2},{3},{4}' -f $i, $bt, $bl, $pct, $st)
        }
    }
    return 'none'
}

function Send-ToRainmeter([string]$Payload) {
    if ($Rainmeter -and $Config) {
        & $Rainmeter '!SetVariable'  'XboxRaw' $Payload $Config
        & $Rainmeter '!UpdateMeasure' 'mXbox'  $Config
        & $Rainmeter '!UpdateMeter'   'ValXbox' $Config
        & $Rainmeter '!UpdateMeter'   'BatXbox' $Config
        & $Rainmeter '!Redraw'        $Config
    } else {
        Write-Output $Payload
    }
}

# ======================================================================
# MODO DIAGNOSTICO (-Probe)
# ======================================================================
if ($Probe) {
    Write-Host '=== XInput (xinput1_4.dll) ==='
    try {
        $api   = Get-XInputApi
        $found = $false
        for ($i = 0; $i -lt 4; $i++) {
            $state = New-Object byte[] 16
            if ($api::XInputGetState([uint32]$i, $state) -eq 0) {
                $found = $true
                $bat   = New-Object byte[] 2
                $rc    = $api::XInputGetBatteryInformation([uint32]$i, [byte]0, $bat)
                Write-Host ("Controle {0}: retorno={1}  tipoBateria={2}  nivel={3}" -f $i, $rc, $bat[0], $bat[1])
                Write-Host '   (tipo: 0 sem dado, 1 cabo, 2 alcalina, 3 recarregavel, 255 desconhecido | nivel: 0 vazia, 1 baixa, 2 media, 3 cheia)'
            }
        }
        if (-not $found) { Write-Host 'Nenhum controle visivel ao XInput.' }
    } catch {
        Write-Host ('Erro XInput: ' + $_.Exception.Message)
    }

    Write-Host ''
    Write-Host '=== Windows.Gaming.Input (Gamepad) ==='
    try {
        $pads = Get-WgiGamepads -Attempts 15 -DelayMs 100
        Write-Host ('Controles encontrados: ' + $pads.Count)
        foreach ($p in $pads) {
            $r = $p.TryGetBatteryReport()
            if ($null -eq $r) { Write-Host '   Sem relatorio de bateria.'; continue }
            Write-Host ('   Status                : ' + $r.Status)
            Write-Host ('   Capacidade restante   : ' + $r.RemainingCapacityInMilliwattHours + ' mWh')
            Write-Host ('   Capacidade carga total: ' + $r.FullChargeCapacityInMilliwattHours + ' mWh')
            Write-Host ('   Capacidade de projeto : ' + $r.DesignCapacityInMilliwattHours + ' mWh')
            Write-Host ('   Taxa de carga         : ' + $r.ChargeRateInMilliwatts + ' mW')
            if ($null -ne $r.RemainingCapacityInMilliwattHours -and $null -ne $r.FullChargeCapacityInMilliwattHours -and $r.FullChargeCapacityInMilliwattHours -gt 0) {
                Write-Host ('   Percentual estimado   : {0:N0}%' -f (100.0 * $r.RemainingCapacityInMilliwattHours / $r.FullChargeCapacityInMilliwattHours))
            }
        }
    } catch {
        Write-Host ('Erro Windows.Gaming.Input: ' + $_.Exception.Message)
    }
    exit 0
}

# ======================================================================
# MODO WATCHER ORIENTADO A EVENTOS (-Watch)
# ======================================================================
if ($Watch) {
    $mutex   = New-Object System.Threading.Mutex($false, 'Local\HomeLabMonitorXboxWatcher')
    $stopEv  = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\HomeLabMonitorXboxStop')
    $changeEv = New-Object System.Threading.AutoResetEvent($false)
    $gotMutex = $false
    $tokAdd   = $null
    $tokRem   = $null

    try {
        # Garante instancia unica: se ja houver um watcher antigo, pede para encerrar e assume o mutex
        try { $gotMutex = $mutex.WaitOne(0) }
        catch [System.Threading.AbandonedMutexException] { $gotMutex = $true }

        if (-not $gotMutex) {
            [void]$stopEv.Set()
            try { $gotMutex = $mutex.WaitOne(5000) }
            catch [System.Threading.AbandonedMutexException] { $gotMutex = $true }
            if (-not $gotMutex) { exit 0 }
        }
        [void]$stopEv.Reset()

        $api     = Get-XInputApi
        $handler = New-GamepadEventHandler $changeEv
        $tokAdd  = [Windows.Gaming.Input.Gamepad]::add_GamepadAdded($handler)
        $tokRem  = [Windows.Gaming.Input.Gamepad]::add_GamepadRemoved($handler)

        # Leitura inicial (warm-up curto de 150 ms para WinRT popular controles ja conectados)
        Start-Sleep -Milliseconds 150
        $payload  = Read-ControllerPayload -Api $api -WgiAttempts 6 -WgiDelayMs 50
        $lastSent = $payload
        Send-ToRainmeter $payload

        $handles      = [System.Threading.WaitHandle[]]@($stopEv, $changeEv)
        $fastRetries  = 0
        $intervalMs   = [Math]::Max(5, $BatteryIntervalSec) * 1000

        while ($true) {
            # Se acabou de conectar mas o pacote de bateria WGI ainda nao chegou, tenta rapido (1 s) ate 5 vezes
            $needsBattery = ($payload -ne 'none' -and $payload -ne 'error' -and $payload.EndsWith(',-1,-1'))
            if ($needsBattery -and $fastRetries -lt 5) {
                $waitMs = 1000
                $fastRetries++
            } else {
                $waitMs = $intervalMs
            }

            $signaled = [System.Threading.WaitHandle]::WaitAny($handles, $waitMs)
            if ($signaled -eq 0) { break }

            if ($signaled -eq 1) {
                # Evento GamepadAdded / GamepadRemoved: debounce curto para o pacote inicial do dongle
                Start-Sleep -Milliseconds 200
                $fastRetries = 0
            } elseif ($Rainmeter) {
                # Timeout periodico: encerra automaticamente se o Rainmeter foi fechado
                if (-not (Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue)) { break }
            }

            $payload = Read-ControllerPayload -Api $api -WgiAttempts 4 -WgiDelayMs 50
            if ($payload -ne $lastSent) {
                $lastSent = $payload
                Send-ToRainmeter $payload
            }
        }
    }
    catch {
        Send-ToRainmeter 'error'
    }
    finally {
        if ($null -ne $tokAdd) { try { [Windows.Gaming.Input.Gamepad]::remove_GamepadAdded($tokAdd) } catch { } }
        if ($null -ne $tokRem) { try { [Windows.Gaming.Input.Gamepad]::remove_GamepadRemoved($tokRem) } catch { } }
        $changeEv.Dispose()
        $stopEv.Dispose()
        if ($gotMutex) { try { $mutex.ReleaseMutex() } catch { } }
        $mutex.Dispose()
    }
    exit 0
}

# ======================================================================
# MODO LEITURA PONTUAL (padrao / clique manual / Refresh)
# ======================================================================
try {
    $api     = Get-XInputApi
    $payload = Read-ControllerPayload -Api $api -WgiAttempts 10 -WgiDelayMs 50
    Send-ToRainmeter $payload
}
catch {
    Send-ToRainmeter 'error'
}
