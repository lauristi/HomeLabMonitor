-- Extrai o nome da distribuicao Linux da resposta de /api/4/system do Glances.
-- Prefere "linux_distro" (ex.: "Ubuntu 24.04.5 LTS"); sem ele, usa "hr_name" ou "os_name".
-- ATENCAO: para mostrar o SO do host (e nao do container), o Glances precisa montar /etc/os-release.

local raw
local last = '--'

function Initialize()
    raw = SKIN:GetMeasure('mSysRaw')
end

function Update()
    local s = raw and (raw:GetStringValue() or '') or ''

    local name = s:match('"linux_distro"%s*:%s*"([^"]+)"')
    if not name then
        local hr = s:match('"hr_name"%s*:%s*"([^"]+)"')
        if hr then name = (hr:gsub('%s+%d+bit.*$', '')) end
    end
    if not name then
        name = s:match('"os_name"%s*:%s*"([^"]+)"')
    end

    if name and name ~= '' then last = name end
    return last
end
