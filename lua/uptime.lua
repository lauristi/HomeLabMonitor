-- Converte a resposta de /api/4/uptime do Glances em texto curto (ex.: "5d 3h").
-- Trata os dois formatos usados entre versoes do Glances:
--   "3 days, 11:31:17"   (string)
--   {"seconds": 304277}  (objeto JSON)

local raw
local last = '--'

function Initialize()
    raw = SKIN:GetMeasure('mUptimeRaw')
end

function Update()
    local s = raw and (raw:GetStringValue() or '') or ''
    local secs = nil

    local n = s:match('"seconds"%s*:%s*(%d+)')
    if n then
        secs = tonumber(n)
    else
        local d, h, m = s:match('(%d+)%s+days?,%s*(%d+):(%d+)')
        if d then
            secs = tonumber(d) * 86400 + tonumber(h) * 3600 + tonumber(m) * 60
        else
            h, m = s:match('(%d+):(%d+):%d+')
            if h then
                secs = tonumber(h) * 3600 + tonumber(m) * 60
            end
        end
    end

    if not secs then return last end

    local days  = math.floor(secs / 86400)
    local hours = math.floor((secs % 86400) / 3600)
    local mins  = math.floor((secs % 3600) / 60)

    if days > 0 then
        last = days .. 'd ' .. hours .. 'h'
    elseif hours > 0 then
        last = hours .. 'h ' .. mins .. 'm'
    else
        last = mins .. 'm'
    end
    return last
end
