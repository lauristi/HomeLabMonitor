-- Converte a resposta de /api/4/mem do Glances em texto ("3.5 GB / 31.9 GB")
-- e atualiza o percentual da barra BarRam a partir da mesma requisicao (eliminando /mem/percent).
-- Usa o mesmo criterio da RAM do Windows: usado = total - disponivel, em GiB (1024^3).

local GIB = 1024 * 1024 * 1024

local raw
local lastText = '--'
local lastRaw  = ''
local lastPct  = -1

function Initialize()
    raw = SKIN:GetMeasure('mMemRaw')
end

function Update()
    local s = ''
    if raw then s = raw:GetStringValue() or '' end
    if s == '' or s == lastRaw then return lastText end
    lastRaw = s

    local total = tonumber(s:match('"total"%s*:%s*([%d%.]+)'))
    local avail = tonumber(s:match('"available"%s*:%s*([%d%.]+)'))

    if total and avail and total > 0 then
        local used = total - avail
        lastText = string.format('%.1f GB / %.1f GB', used / GIB, total / GIB)

        local pct = tonumber(s:match('"percent"%s*:%s*([%d%.]+)'))
        if not pct then
            pct = (used / total) * 100
        end
        local pctInt = math.floor(pct + 0.5)
        if pctInt ~= lastPct then
            lastPct = pctInt
            SKIN:Bang('!SetVariable', 'HomeRamPct', tostring(pctInt))
            SKIN:Bang('!UpdateMeasure', 'mRamPct')
            SKIN:Bang('!UpdateMeter', 'BarRam')
        end
    end

    return lastText
end
