-- Processa a resposta unica de /api/4/fs do Glances para os 4 discos configurados.
-- Substitui 4 requisicoes HTTP duplicadas por 1, evita vazamento entre objetos JSON,
-- trata corretamente discos com menos de 1 GiB livre e padroniza valores em GiB (1024^3).

local GIB = 1024 * 1024 * 1024

local raw
local corOk, corAviso, corCrit
local warnPct, critPct, mediaWarnGb, mediaCritGb
local disks = {}
local cache = {}
local lastRaw = ''

local function pick_color(mode, pctInt, freeGiB)
    if mode == 'gb' then
        if freeGiB <= mediaCritGb then return corCrit end
        if freeGiB <= mediaWarnGb then return corAviso end
        return corOk
    end
    if pctInt >= critPct then return corCrit end
    if pctInt >= warnPct then return corAviso end
    return corOk
end

function Initialize()
    raw = SKIN:GetMeasure('mFsRaw')

    corOk       = SKIN:GetVariable('CorOk',    '90,200,130,255')
    corAviso    = SKIN:GetVariable('CorAviso', '255,190,80,255')
    corCrit     = SKIN:GetVariable('CorCrit',  '255,85,85,255')
    warnPct     = tonumber(SKIN:GetVariable('Warn',      '70')) or 70
    critPct     = tonumber(SKIN:GetVariable('Crit',      '85')) or 85
    mediaWarnGb = tonumber(SKIN:GetVariable('MediaWarn', '50')) or 50
    mediaCritGb = tonumber(SKIN:GetVariable('MediaCrit', '20')) or 20

    disks = {
        { idx = 1, mount = SKIN:GetVariable('Disk1Mount', '/rootfs'),          mode = 'pct', txtVar = 'FsTxt1', pctVar = 'FsPct1', pctMeasure = 'mRootPct',   valMeter = 'ValRoot',   barMeter = 'BarRoot'   },
        { idx = 2, mount = SKIN:GetVariable('Disk2Mount', '/mnt/docker-data'), mode = 'pct', txtVar = 'FsTxt2', pctVar = 'FsPct2', pctMeasure = 'mDockerPct', valMeter = 'ValDocker', barMeter = 'BarDocker' },
        { idx = 3, mount = SKIN:GetVariable('Disk3Mount', '/mnt/xs1000'),      mode = 'gb',  txtVar = 'FsTxt3', pctVar = 'FsPct3', pctMeasure = 'mXs1Pct',    valMeter = 'ValXs1',    barMeter = 'BarXs1'    },
        { idx = 4, mount = SKIN:GetVariable('Disk4Mount', '/mnt/xs2000'),      mode = 'gb',  txtVar = 'FsTxt4', pctVar = 'FsPct4', pctMeasure = 'mXs2Pct',    valMeter = 'ValXs2',    barMeter = 'BarXs2'    },
    }
end

function Update()
    local s = ''
    if raw then s = raw:GetStringValue() or '' end
    if s == '' or s == lastRaw then return 0 end
    lastRaw = s

    local found = {}
    for obj in s:gmatch('%b{}') do
        local mnt  = obj:match('"mnt_point"%s*:%s*"([^"]+)"')
        local free = tonumber(obj:match('"free"%s*:%s*([%d%.]+)'))
        local pct  = tonumber(obj:match('"percent"%s*:%s*([%d%.]+)'))
        if mnt and free and pct then
            found[mnt] = { free = free, pct = pct }
        end
    end

    local changed = false
    for _, d in ipairs(disks) do
        local info = found[d.mount]
        if info then
            local freeGiB = info.free / GIB
            local pctInt  = math.floor(info.pct + 0.5)
            local freeTxt
            if freeGiB < 10 then
                freeTxt = string.format('%.1f', freeGiB)
            else
                freeTxt = tostring(math.floor(freeGiB + 0.5))
            end

            local text  = string.format('%d%%  |  %s GB livres', pctInt, freeTxt)
            local color = pick_color(d.mode, pctInt, freeGiB)
            local sig   = text .. '|' .. color .. '|' .. pctInt

            if sig ~= cache[d.idx] then
                cache[d.idx] = sig
                SKIN:Bang('!SetVariable', d.txtVar, text)
                SKIN:Bang('!SetVariable', d.pctVar, tostring(pctInt))
                SKIN:Bang('!UpdateMeasure', d.pctMeasure)
                SKIN:Bang('!SetOption', d.barMeter, 'BarColor', color)
                SKIN:Bang('!UpdateMeter', d.valMeter)
                SKIN:Bang('!UpdateMeter', d.barMeter)
                changed = true
            end
        end
    end

    if changed then
        SKIN:Bang('!Redraw')
    end

    return 0
end
