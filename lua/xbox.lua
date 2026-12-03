-- Interpreta a variavel XboxRaw enviada por scripts\XboxStatus.ps1 (-Watch ou leitura pontual)
-- e atualiza a linha do controle Xbox, o icone de bateria e o monitoramento sob demanda da GPU.
--   "0,0,0,100,1" -> controle 0 | XInput tipo 0 nivel 0 | WGI 100% status 1
--   "none"        -> desconectado     "error" -> sem leitura
--
-- FONTE DA BATERIA: Windows.Gaming.Input (percentual = restante / carga total). Quando WGI
-- retorna percentual valido (pct >= 0 e status != 0), o nivel e exibido imediatamente (0 s de espera).
-- O XInput entra como reserva (com janela de estabilizacao XbSettle/XbStable).
-- Percentual -> 3 barras: >= 80% = 3 | >= 45% = 2 | >= 15% = 1 (ambar) | < 15% = 0 (vermelho).
-- Status WGI: 0 ausente, 1 descarregando, 2 ocioso, 3 carregando ("Carregando", em azul).

local NONE = '0,0,0,0'

local corOk, corAviso, corCrit, corNeutro, corAzul, corDim, corOutline, corTexto, corGameAtivo
local settleSec, stableSec
local levels = {}

local connectedSince = nil
local pendLevel      = nil
local pendSince      = 0
local shown          = nil
local lastText       = '--'
local lastRaw        = ''
local lastConnected  = nil
local cache          = ''
local tag            = ''

local function set_connected(connected)
    if connected == lastConnected then return end
    lastConnected = connected

    if connected then
        SKIN:Bang('!SetVariable', 'XboxConnected', '1')
        SKIN:Bang('!SetOption', 'TituloGame', 'FontColor', corGameAtivo)
        SKIN:Bang('!UpdateMeter', 'TituloGame')
        SKIN:Bang('!EnableMeasure', 'mGpuTick')
        SKIN:Bang('!CommandMeasure', 'mGpuRun', 'Run')
        SKIN:Bang('!UpdateMeasure', 'mGpu')
        SKIN:Bang('!UpdateMeasure', 'mGameIconVis')
        SKIN:Bang('!Redraw')
    else
        SKIN:Bang('!SetVariable', 'XboxConnected', '0')
        SKIN:Bang('!SetOption', 'TituloGame', 'FontColor', corTexto)
        SKIN:Bang('!UpdateMeter', 'TituloGame')
        SKIN:Bang('!DisableMeasure', 'mGpuTick')
        SKIN:Bang('!UpdateMeasure', 'mGpu')
        SKIN:Bang('!UpdateMeasure', 'mGameIconVis')
        SKIN:Bang('!Redraw')
    end
end

-- Atualiza cor/posicao do texto e o icone de bateria somente quando o estado muda
local function apply(text, color, textX, outline, s1, s2, s3)
    local key = text .. '|' .. color .. '|' .. textX .. '|' .. outline .. '|' .. s1 .. '|' .. s2 .. '|' .. s3
    if key == cache then return end
    cache = key
    SKIN:Bang('!SetVariable', 'XbTextX', tostring(textX))
    SKIN:Bang('!SetVariable', 'XbOutline', outline)
    SKIN:Bang('!SetVariable', 'XbSeg1', s1)
    SKIN:Bang('!SetVariable', 'XbSeg2', s2)
    SKIN:Bang('!SetVariable', 'XbSeg3', s3)
    SKIN:Bang('!SetOption', 'ValXbox', 'FontColor', color)
    SKIN:Bang('!UpdateMeter', 'ValXbox')
    SKIN:Bang('!UpdateMeter', 'BatXbox')
    SKIN:Bang('!Redraw')
end

local function plain(text, color)
    lastText = text .. tag
    apply(lastText, color, 245, NONE, NONE, NONE, NONE)
    return lastText
end

local function level_from_percent(p)
    if p >= 80 then return 3 end
    if p >= 45 then return 2 end
    if p >= 15 then return 1 end
    return 0
end

function Initialize()
    corOk      = SKIN:GetVariable('CorOk',      '90,200,130,255')
    corAviso   = SKIN:GetVariable('CorAviso',   '255,190,80,255')
    corCrit    = SKIN:GetVariable('CorCrit',    '255,85,85,255')
    corNeutro  = SKIN:GetVariable('CorNeutro',  '140,140,140,255')
    corAzul    = SKIN:GetVariable('CorCpu',     '80,180,255,255')
    corDim       = SKIN:GetVariable('CorDim',       '255,255,255,45')
    corOutline   = SKIN:GetVariable('CorOutline',   '255,255,255,170')
    corTexto     = SKIN:GetVariable('Cor',          '255,255,255,230')
    corGameAtivo = SKIN:GetVariable('CorGameAtivo', '118,185,0,255')

    settleSec  = tonumber(SKIN:GetVariable('XbSettle', '10')) or 10
    stableSec  = tonumber(SKIN:GetVariable('XbStable', '5'))  or 5

    levels = {
        [0] = { bars = 0, color = corCrit  },
        [1] = { bars = 1, color = corAviso },
        [2] = { bars = 2, color = corOk    },
        [3] = { bars = 3, color = corOk    },
    }
end

function Update()
    local s = SKIN:GetVariable('XboxRaw', '') or ''
    s = (s:gsub('%s+', ''))
    if s == '' then return lastText end

    local dbg = (SKIN:GetVariable('XbDebug', '0') == '1')
    local now = os.time()
    tag = ''

    if dbg and s ~= lastRaw then
        lastRaw = s
        local el = connectedSince and (now - connectedSince) or 0
        SKIN:Bang('!Log', '"Xbox leitura bruta=' .. s .. ' (' .. el .. 's desde a conexao)"', 'Notice')
    end

    if s:find('none', 1, true) then
        connectedSince, pendLevel, shown = nil, nil, nil
        set_connected(false)
        return plain('Desconectado', corNeutro)
    end

    if s:find('error', 1, true) then
        set_connected(false)
        return plain('Sem leitura', corAviso)
    end

    local idx, bt, lv, pct, st = s:match('^(%d+),(%d+),(%d+),(%-?%d+),(%-?%d+)$')
    if not idx then
        idx, bt, lv = s:match('^(%d+),(%d+),(%d+)$')
        pct, st = '-1', '-1'
    end
    if not idx then return lastText end
    bt, lv, pct, st = tonumber(bt), tonumber(lv), tonumber(pct), tonumber(st)
    if dbg then tag = ' [L' .. lv .. ' T' .. bt .. ' W' .. pct .. ' S' .. st .. ']' end

    set_connected(true)

    if not connectedSince then
        connectedSince = now
        pendLevel, shown = nil, nil
    end

    local hasWgi = (pct >= 0 and st ~= 0)
    local level  = nil
    if hasWgi then
        level = level_from_percent(pct)
    elseif (bt == 2 or bt == 3) and levels[lv] then
        level = lv
    end
    local charging = (st == 3)

    if level == nil and bt == 1 then
        return plain('Conectado | Cabo', corAzul)
    end

    if hasWgi then
        -- WGI entrega capacidade real em mWh: exibe imediatamente sem janela de espera
        shown = level
    else
        if level ~= pendLevel then
            pendLevel = level
            pendSince = now
        end
        local stable  = now - pendSince
        local elapsed = now - connectedSince

        if level ~= nil then
            if shown == nil then
                if elapsed >= settleSec and stable >= stableSec then shown = level end
            elseif level ~= shown and stable >= stableSec then
                shown = level
            end
        elseif stable >= stableSec then
            shown = nil
        end
    end

    if shown == nil then
        if level == nil and (now - connectedSince) >= settleSec then
            return plain('Conectado | Bateria ?', corNeutro)
        end
        return plain('Conectado. Aguarde...', corAzul)
    end

    local lvl = levels[shown]
    local lit = charging and corAzul or lvl.color
    local segs = {}
    for i = 1, 3 do
        segs[i] = (i <= lvl.bars) and lit or corDim
    end
    local outline = (shown == 0) and lit or corOutline

    local text = charging and 'Carregando' or 'Conectado'
    lastText = text .. tag
    apply(lastText, lit, 217, outline, segs[1], segs[2], segs[3])
    return lastText
end
