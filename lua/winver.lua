-- Monta "Windows 11 Pro 24H2" a partir das medidas Registry do .ini (lido uma unica vez).
-- O Windows 11 ainda grava "Windows 10" em ProductName; a build (>= 22000) corrige o nome.

local prod, disp, build
local last = '--'

function Initialize()
    prod  = SKIN:GetMeasure('mWinProd')
    disp  = SKIN:GetMeasure('mWinDisp')
    build = SKIN:GetMeasure('mWinBuild')
end

function Update()
    local name = prod  and (prod:GetStringValue()  or '') or ''
    local ver  = disp  and (disp:GetStringValue()  or '') or ''
    local b    = build and tonumber(build:GetStringValue()) or nil

    -- Leitura que falhou no registro volta como "0"
    if name == '0' then name = '' end
    if ver  == '0' then ver  = '' end

    if b and b >= 22000 then
        name = (name:gsub('Windows 10', 'Windows 11'))
    end

    local out = name
    if ver ~= '' then
        if out ~= '' then out = out .. ' ' end
        out = out .. ver
    end

    if out ~= '' then last = out end
    return last
end
