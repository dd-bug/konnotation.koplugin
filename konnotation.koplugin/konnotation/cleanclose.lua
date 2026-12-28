--[[--
Limpa a tela de tinta depois que uma janela do plugin fecha: o lugar dela pisca uma vez, e só ele.

Quando uma janela leva a outra (escolher a figurinha, depois o lugar dela), a limpeza espera a última fechar e
vale para todas.

Clears the shadow a window leaves on an e-ink screen: only the area it covered blinks, once.
--]]

local UIManager = require("ui/uimanager")

local Clean = {
    KEY_CLEAN = "konnotation_clean_close", -- ligado, se a pessoa nunca escolheu
    WAIT = 0.3, -- um instante depois: junto com a página que está sendo redesenhada, piscaria tudo
}
local areas = {}

function Clean.isOn()
    return G_reader_settings:readSetting(Clean.KEY_CLEAN) ~= false
end

--- Marca os lugares que a janela ocupava, para limpar.
-- @param list lista de áreas (Geom)
-- @param anywhere limpa mesmo com outra janela na tela (o seletor de emoji abre por cima da nota)
function Clean.wipe(list, anywhere)
    if not Clean.isOn() then return end
    for _i, a in ipairs(list) do areas[#areas + 1] = a:copy() end
    UIManager:scheduleIn(Clean.WAIT, function()
        local top = UIManager:getTopmostVisibleWidget()
        if not anywhere and not (top and top.name == "ReaderUI") then return end
        local now = areas
        areas = {}
        for _i, a in ipairs(now) do UIManager:setDirty(nil, "flashui", a) end
    end)
end

return Clean
