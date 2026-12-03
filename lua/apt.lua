-- Monta a linha "Updates" do widget:
--   "12 pendentes  |  ult. apt 2d"
-- Fontes (via container apt-status no servidor):
--   mAptPending : numero de atualizacoes pendentes (arquivo updates-available)
--   mAptStamp   : data do ultimo "apt update" (mtime de update-success-stamp, em GMT)
-- Cor do valor: verde se nao ha pendentes e o apt update tem ate 7 dias;
-- ambar caso contrario; cinza se ainda nao ha dados.

local MAX_AGE = 7 * 86400
local MONTHS  = { Jan=1, Feb=2, Mar=3, Apr=4, May=5, Jun=6,
                  Jul=7, Aug=8, Sep=9, Oct=10, Nov=11, Dec=12 }

local pend, stamp
local corOk, corAviso, corNeutro
local lastColor = ''

-- Dias desde 1970-01-01 para uma data civil (algoritmo de H. Hinnant)
local function days_from_civil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp  = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

-- "Wed, 25 Nov 2026 12:45:10 GMT" -> segundos desde 1970 (UTC)
local function parse_http_date(s)
    local d, mon, y, hh, mm, ss = s:match('(%d+)%s+(%a+)%s+(%d+)%s+(%d+):(%d+):(%d+)')
    if not d then return nil end
    local m = MONTHS[mon]
    if not m then return nil end
    return days_from_civil(tonumber(y), m, tonumber(d)) * 86400
         + tonumber(hh) * 3600 + tonumber(mm) * 60 + tonumber(ss)
end

local function set_color(c)
    if c ~= lastColor then
        lastColor = c
        SKIN:Bang('!SetOption', 'ValUpdates', 'FontColor', c)
        SKIN:Bang('!UpdateMeter', 'ValUpdates')
        SKIN:Bang('!Redraw')
    end
end

function Initialize()
    pend      = SKIN:GetMeasure('mAptPending')
    stamp     = SKIN:GetMeasure('mAptStamp')
    corOk     = SKIN:GetVariable('CorOk',     '90,200,130,255')
    corAviso  = SKIN:GetVariable('CorAviso',  '255,190,80,255')
    corNeutro = SKIN:GetVariable('CorNeutro', '140,140,140,255')
end

function Update()
    local ps = pend  and (pend:GetStringValue()  or '') or ''
    local ss = stamp and (stamp:GetStringValue() or '') or ''

    local p = tonumber(ps:match('%d+'))
    local t = parse_http_date(ss)
    local age = nil
    if t then
        age = os.time() - t
        if age < 0 then age = 0 end
    end

    if p == nil and age == nil then
        set_color(corNeutro)
        return '--'
    end

    local left
    if p == nil then
        left = '?'
    elseif p == 0 then
        left = 'em dia'
    elseif p == 1 then
        left = '1 pendente'
    else
        left = p .. ' pendentes'
    end

    local right
    if age == nil then
        right = 'ult. apt --'
    elseif age < 3600 then
        right = 'ult. apt agora'
    elseif age < 86400 then
        right = 'ult. apt ' .. math.floor(age / 3600) .. 'h'
    else
        right = 'ult. apt ' .. math.floor(age / 86400) .. 'd'
    end

    if p == 0 and age ~= nil and age <= MAX_AGE then
        set_color(corOk)
    else
        set_color(corAviso)
    end

    return left .. '  |  ' .. right
end
