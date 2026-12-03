-- Interpreta a saida do nvidia-smi ("54.49, 12") capturada pelo RunCommand mGpuRun.
-- Ativo apenas quando XboxConnected=1 (economia de energia / dGPU em D3cold fora de jogos).
-- Atualiza ValGpu, ValGameSum e a cor da barra BarGpu; retorna o percentual de uso para BarGpu.

local run
local corGpu, corAviso, corCrit, corNeutro, corTexto
local tempWarn, tempCrit
local lastTemp = nil
local lastLoad = nil
local lastKey  = ''

local function apply(valText, sumText, textColor, barColor)
    local key = valText .. '|' .. sumText .. '|' .. textColor .. '|' .. barColor
    if key == lastKey then return end
    lastKey = key
    SKIN:Bang('!SetVariable', 'GpuText', valText)
    SKIN:Bang('!SetVariable', 'GpuSumText', sumText)
    SKIN:Bang('!SetOption', 'ValGpu', 'FontColor', textColor)
    SKIN:Bang('!SetOption', 'ValGameSum', 'FontColor', textColor)
    SKIN:Bang('!SetOption', 'BarGpu', 'BarColor', barColor)
    SKIN:Bang('!UpdateMeter', 'ValGpu')
    SKIN:Bang('!UpdateMeter', 'ValGameSum')
    SKIN:Bang('!UpdateMeter', 'BarGpu')
    SKIN:Bang('!Redraw')
end

function Initialize()
    run       = SKIN:GetMeasure('mGpuRun')
    corGpu    = SKIN:GetVariable('CorGpu',    '118,185,0,255')
    corAviso  = SKIN:GetVariable('CorAviso',  '255,190,80,255')
    corCrit   = SKIN:GetVariable('CorCrit',   '255,85,85,255')
    corNeutro = SKIN:GetVariable('CorNeutro', '140,140,140,255')
    corTexto  = SKIN:GetVariable('Cor',       '255,255,255,230')
    tempWarn  = tonumber(SKIN:GetVariable('TempWarn', '70')) or 70
    tempCrit  = tonumber(SKIN:GetVariable('TempCrit', '85')) or 85
end

function Update()
    local active = (SKIN:GetVariable('XboxConnected', '0') == '1')
    if not active then
        lastTemp = nil
        lastLoad = nil
        apply('Standby', 'Standby', corNeutro, corGpu)
        return 0
    end

    local s = ''
    if run then s = run:GetStringValue() or '' end

    local tStr, uStr = s:match('([%d%.]+)%s*,%s*([%d%.]+)')
    if tStr and uStr then
        lastTemp = math.floor(tonumber(tStr) + 0.5)
        lastLoad = math.floor(tonumber(uStr) + 0.5)
    end

    if lastTemp == nil then
        apply('Consultando...', '--', corNeutro, corGpu)
        return 0
    end

    local barColor = corGpu
    if lastTemp >= tempCrit then
        barColor = corCrit
    elseif lastTemp >= tempWarn then
        barColor = corAviso
    end

    local valText = string.format('%d%%  |  %d C', lastLoad, lastTemp)
    local sumText = string.format('%d C', lastTemp)
    apply(valText, sumText, corTexto, barColor)
    return lastLoad
end
