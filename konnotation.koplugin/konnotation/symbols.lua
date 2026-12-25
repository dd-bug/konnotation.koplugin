--[[--
"Símbolos das cores": um símbolo fixo para cada COR, igual em todas as categorias e presets.
Serve para quem não diferencia bem as cores e para telas sem cor: o disfarce diz a categoria, o
símbolo diz a cor.

É um ajuste da pessoa, desligado por padrão. Não entra no arquivo do preset nem no livro. Enquanto
está ligado, o símbolo da cor ocupa o lugar do ícone da categoria, na margem e no painel.

Conjuntos: figuras e formas simples (Phosphor, MIT) e ColorSym (colorsym.com, CC BY-SA 4.0).

A fixed symbol for each color, the same in every category and preset.
--]]

local Palette = require("konnotation/palette")

local Symbols = { KEY = "konnotation_color_symbols" }

-- Na ordem do menu.
Symbols.SETS = { "figures", "shapes", "colorsym" }

local trial -- só durante Symbols.trying: o conjunto que a pessoa está experimentando (false = nenhum)

--- O conjunto em uso, ou nil (desligado).
function Symbols.current()
    if trial ~= nil then return trial or nil end
    local v = G_reader_settings:readSetting(Symbols.KEY)
    for _i, s in ipairs(Symbols.SETS) do if s == v then return s end end
end

--- Chama fn(...) como se o conjunto `set` estivesse em uso (nil ou false: nenhum). Não grava nada.
function Symbols.trying(set, fn, ...)
    local before = trial
    trial = set or false
    local ok, res = pcall(fn, ...)
    trial = before
    if not ok then error(res, 0) end
    return res
end

--- O nome do ícone de uma cor (o id guardado no livro). nil: desligado, ou não é uma cor do plugin.
function Symbols.icon(id, set)
    set = set or Symbols.current()
    local slot = set and Palette.byId(id)
    return slot and "color-" .. set .. "-" .. slot.key or nil
end

--- À noite, na margem, só as figuras levam o contorno e o fundo claros do painel. Nas formas e no ColorSym o
-- traço sozinho se reconhece melhor (o ponto viraria uma argola).
function Symbols.outlinedAtNight() return Symbols.current() == "figures" end

--- O que vai na margem de um destaque: com os símbolos ligados, o da cor; senão, o da categoria.
-- Ligados, um destaque sem cor do plugin (antigo, por exemplo) fica sem nada: o coração da categoria
-- pareceria o do vermelho.
function Symbols.margin(margin, id)
    if not Symbols.current() then return margin end
    local icon = Symbols.icon(id)
    return icon and { kind = "icon", icon = icon } or nil
end

return Symbols
