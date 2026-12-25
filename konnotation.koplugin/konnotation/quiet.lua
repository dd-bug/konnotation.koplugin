--[[--
Convivência com o patch 2-fancy-highlight-styles (de witnesscloser).

Ele abre uma janela de "espessura" quando o KOReader grava um destaque com um estilo diferente do
último. Quando quem gravou foi o plugin, a espessura é a do disfarce: a janela só atrapalharia.
Ela continua abrindo no menu do KOReader e ao trocar o estilo por lá.
--]]

local UIManager = require("ui/uimanager")

--- Chama f(...) sem deixar abrir janelas de escolher número. Devolve o mesmo que pcall.
return function(f, ...)
    local own, show = rawget(UIManager, "show"), UIManager.show
    UIManager.show = function(this, w, ...)
        if type(w) == "table" and w.value_step and w.value_max and w.title_text then return end
        return show(this, w, ...)
    end
    local ok, a, b = pcall(f, ...)
    UIManager.show = own
    return ok, a, b
end
