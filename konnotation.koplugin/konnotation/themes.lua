--[[--
"Temas de cores": dez tons prontos para as dez cores do plugin, cada tema inspirado num livro em domínio público.

É um ajuste da pessoa: vale para todos os presets e livros, e não entra no arquivo do preset nem no livro.
Quem muda as cores de um tema (aqui, no ZenOS, no Appearance ou no Aleph) passa a usar o "Tema personalizado": ele vale
enquanto estiver em uso e não entra na lista. Escolher um tema pronto troca as cores dele.
O Wonderland são as cores do plugin. Sem troca, nada é imposto: uma cor de um patch ou do Zen continua valendo.

Os textos ficam em lang/ (th_<id>_style, _good, _care, _text e _names, os dez nomes separados por vírgula). No trecho, [texto|n] é uma marca na cor n
da lista KEYS (contando do zero).

Color themes: ten ready-made tones for the ten plugin colors. No KOReader modules here, so it can be tested alone.
--]]

local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local Symbols = require("konnotation/symbols")

local Themes = {
    KEY = "konnotation_color_theme",            -- o tema em uso (nada: Wonderland)
    KEY_ORDER = "konnotation_color_theme_order", -- { tema = { dez números } }
    KEY_NAMES = "konnotation_color_theme_names", -- { tema = { [número do tom] = nome dado pela pessoa } }
    MAX_NAME = Preset.MAX_LABEL, -- o nome da cor vira rótulo quando a cor não tem um: vale o mesmo limite
    -- { colors = { dez tons }, from = { de onde veio o nome de cada um: { tema, número } }, base = o tema de partida }
    KEY_CUSTOM = "konnotation_color_theme_custom",
    CUSTOM = "custom",
    DEFAULT = "wonderland",
    rev = 0, -- muda a cada mudança de tema, cor ou nome (veja colorsync)
}

-- A ordem em que as cores aparecem nas telas de temas.
Themes.KEYS = { "red", "orange", "yellow", "green", "turquoise", "blue", "lilac", "pink", "brown", "gray" }
local N = #Themes.KEYS

-- Os nomes são iguais em todos os idiomas.
Themes.list = {
    { id = "wonderland", name = "Wonderland", author = "Lewis Carroll" }, -- as cores do plugin (veja colors)
    { id = "emma", name = "Emma", author = "Jane Austen",
        "#7A1A40", "#FA2E3C", "#FF9270", "#FCC591", "#FE54AB", "#FF08CE", "#E1A3E1", "#852785", "#A66E77", "#FAE5EA" },
    { id = "dorian", name = "Dorian Gray", author = "Oscar Wilde",
        "#151E39", "#86032B", "#7E0DA0", "#104432", "#87C411", "#B280D8", "#F3B027", "#CE7E81", "#BCC5EC", "#898A8D" },
    { id = "oz", name = "Oz", author = "L. Frank Baum",
        "#FF2E63", "#FF8A3D", "#F9F871", "#39FF88", "#19E3E3", "#2D7DFF", "#8B3DFF", "#FF4FD8", "#5B2A86", "#A9B4D9" },
    { id = "wuthering", name = "Wuthering Heights", author = "Emily Brontë",
        "#6E1F2B", "#B5622B", "#C9A24B", "#4F5B2E", "#2F5D5A", "#2F4266", "#5B3A5E", "#C08C86", "#4A3426", "#D9CBAE" },
    { id = "quixote", name = "Don Quixote", author = "Miguel de Cervantes",
        "#D9432F", "#F07F23", "#F2B829", "#7D8F2B", "#2C9C8E", "#5AA9C9", "#8E4B8A", "#F0A08F", "#8C5226", "#EBDCB9" },
    { id = "moby", name = "Moby Dick", author = "Herman Melville",
        "#232B62", "#055768", "#1BC7AB", "#1AEEFC", "#5FCBFC", "#095DF9", "#5A1FD0", "#CDB4FB", "#668399", "#E8F2F3" },
    { id = "walden", name = "Walden", author = "Henry David Thoreau",
        "#B98A80", "#CBA58A", "#D8CC9F", "#A3AD8E", "#93AFA9", "#92A3B8", "#A79BB3", "#D9B8B4", "#8A7867", "#C6C6C3" },
    { id = "garden", name = "Secret Garden", author = "Frances H. Burnett",
        "#F2A7A7", "#FFD0A8", "#FBF0B0", "#CDE6A8", "#B5E3CC", "#B4D4F0", "#CFC2F2", "#F9C6E0", "#D8B48F", "#DDE3D3" },
}

local by_id = {}
for _i, t in ipairs(Themes.list) do by_id[t.id] = t end

--- As cores do tema personalizado, se houver um guardado e inteiro.
function Themes.custom()
    local c = G_reader_settings:readSetting(Themes.KEY_CUSTOM)
    if type(c) ~= "table" or type(c.colors) ~= "table" then return end
    for i = 1, N do
        if type(c.colors[i]) ~= "string" or not c.colors[i]:match("^#%x%x%x%x%x%x$") then return end
    end
    return c
end

function Themes.get(id)
    if id ~= Themes.CUSTOM then return by_id[id] end
    local c = Themes.custom()
    if not c then return end
    local t = { id = id, name = I18n.tr("themes_custom"), author = "", base = by_id[c.base] and c.base or Themes.DEFAULT }
    for i = 1, N do t[i] = c.colors[i] end
    return t
end

--- O tema em uso.
function Themes.current()
    return Themes.get(G_reader_settings:readSetting(Themes.KEY) or "") or by_id[Themes.DEFAULT]
end

--- Uma ordem vale se tem os números de 1 a 10, uma vez cada.
function Themes.validOrder(o)
    if type(o) ~= "table" then return false end
    local seen = {}
    for i = 1, N do
        local v = o[i]
        if type(v) ~= "number" or v % 1 ~= 0 or v < 1 or v > N or seen[v] then return false end
        seen[v] = true
    end
    return true
end

function Themes.plainOrder()
    local o = {}
    for i = 1, N do o[i] = i end
    return o
end

function Themes.isPlain(o)
    for i = 1, N do if o[i] ~= i then return false end end
    return true
end

--- A ordem guardada de um tema (uma cópia), ou a de fábrica.
function Themes.order(id)
    local all = G_reader_settings:readSetting(Themes.KEY_ORDER)
    local o = type(all) == "table" and all[id]
    if not Themes.validOrder(o) then return Themes.plainOrder() end
    local copy = {}
    for i = 1, N do copy[i] = o[i] end
    return copy
end

--- Usar este tema. Com duas cores trocadas de lugar, ele vira o personalizado.
-- @param base  a cor sem tema, como em Themes.colors
function Themes.choose(id, order, base)
    if not Themes.get(id) then return end
    if Themes.validOrder(order) and not Themes.isPlain(order) then
        local names, from = {}, {}
        for i = 1, N do
            local name, own = Themes.nameAt(id, i, order)
            if own then names[i] = name end
            from[i] = Themes.origin(id, order[i])
        end
        return Themes.setColors(Themes.colors(id, order, base), base, from, names, id)
    end
    Themes.rev = Themes.rev + 1
    local all = G_reader_settings:readSetting(Themes.KEY_ORDER)
    local new = {}
    if type(all) == "table" then for k, v in pairs(all) do new[k] = v end end
    new[id] = nil
    if next(new) then G_reader_settings:saveSetting(Themes.KEY_ORDER, new) else G_reader_settings:delSetting(Themes.KEY_ORDER) end
    if id == Themes.DEFAULT then G_reader_settings:delSetting(Themes.KEY) else G_reader_settings:saveSetting(Themes.KEY, id) end
    if id ~= Themes.CUSTOM then
        G_reader_settings:delSetting(Themes.KEY_CUSTOM)
        Themes.setNames(Themes.CUSTOM, nil)
    end
end

--- De qual tema pronto, e de qual tom dele, vem o nome de uma cor.
function Themes.origin(id, at)
    if id ~= Themes.CUSTOM then return { id, at } end
    local c = Themes.custom()
    local f = c and type(c.from) == "table" and c.from[at]
    if type(f) == "table" and by_id[f[1]] and Themes.KEYS[f[2]] then return { f[1], f[2] } end
    return { Themes.DEFAULT, at }
end

--- Estes dez tons passam a valer: um tema pronto, se forem os dele; senão, o personalizado.
-- @param from, names, id  de onde vem cada nome, os que a pessoa deu e o tema de partida; sem eles, valem os do tema em uso
function Themes.setColors(colors, base, from, names, id)
    local now = Themes.get(id) or Themes.current()
    for _i, t in ipairs(Themes.list) do
        local equal = true
        for i, hex in ipairs(Themes.colors(t.id, Themes.plainOrder(), base)) do
            if hex:upper() ~= colors[i]:upper() then equal = false break end
        end
        if equal then return Themes.choose(t.id) end
    end
    if not from then
        from, names = {}, {}
        local order = Themes.order(now.id)
        for i = 1, N do
            local name, own = Themes.nameAt(now.id, i, order)
            if own then names[i] = name end
            from[i] = Themes.origin(now.id, order[i])
        end
    end
    local copy = {}
    for i = 1, N do copy[i] = colors[i]:upper() end
    G_reader_settings:saveSetting(Themes.KEY_CUSTOM, { colors = copy, from = from, base = now.base or now.id })
    Themes.setNames(Themes.CUSTOM, names)
    Themes.choose(Themes.CUSTOM)
end

--- Um tema com cores trocadas, guardado por uma versão antiga: vira o personalizado.
function Themes.settle(base)
    local id = Themes.current().id
    local order = Themes.order(id)
    if Themes.isPlain(order) then return end
    Themes.choose(id, order, base)
    local all, new = G_reader_settings:readSetting(Themes.KEY_ORDER), {}
    for k, v in pairs(type(all) == "table" and all or {}) do if k ~= id then new[k] = v end end
    if next(new) then G_reader_settings:saveSetting(Themes.KEY_ORDER, new) else G_reader_settings:delSetting(Themes.KEY_ORDER) end
end

--- Os dez tons de um tema, na ordem de KEYS.
-- @param base  function(id) -> "#RRGGBB": a cor sem tema, para o Wonderland
function Themes.colors(id, order, base)
    local t = Themes.get(id) or by_id[Themes.DEFAULT]
    order = order or Themes.order(id)
    local out = {}
    for i = 1, N do
        local at = order[i]
        local slot = Palette.byKey(Themes.KEYS[at])
        out[i] = t[at] or (base and base(slot.id)) or slot.hex or "#CCCCCC"
    end
    return out
end

--- Os tons a impor agora: { id do KOReader = "#RRGGBB" }. nil: nenhum (Wonderland sem troca).
function Themes.tones(base)
    local t = Themes.current()
    local order = Themes.order(t.id)
    if t.id == Themes.DEFAULT and Themes.isPlain(order) then return nil end
    local out = {}
    for i, hex in ipairs(Themes.colors(t.id, order, base)) do out[Palette.idFor(Themes.KEYS[i])] = hex end
    return out
end

-- Os nomes das cores --------------------------------------------------------------------------
-- O nome é do tom: se duas cores trocam de lugar, o nome vai junto. Não tem relação com os rótulos.

--- O nome de fábrica de um tom.
local function factory_name(id, at)
    local o = Themes.origin(id, at)
    id, at = o[1], o[2]
    if id ~= Themes.DEFAULT then
        local n = 0
        for name in I18n.tr("th_" .. id .. "_names"):gmatch("[^,]+") do
            n = n + 1
            if n == at then return (name:gsub("^%s+", ""):gsub("%s+$", "")) end
        end
    end
    local name = Palette.byKey(Themes.KEYS[at]).name
    return name[I18n.lang()] or name.en
end

--- O nome da cor que está no lugar i de um tema.
function Themes.nameAt(id, i, order)
    local at = (order or Themes.order(id))[i]
    local all = G_reader_settings:readSetting(Themes.KEY_NAMES)
    local own = type(all) == "table" and type(all[id]) == "table" and all[id][at]
    return type(own) == "string" and own or factory_name(id, at), own and true or false
end

--- Os nomes que a pessoa deu às cores de um tema. nil ou vazio: nenhum.
function Themes.setNames(id, names)
    local all, new = G_reader_settings:readSetting(Themes.KEY_NAMES), {}
    if type(all) == "table" then for k, v in pairs(all) do new[k] = v end end
    if names == nil and new[id] == nil then return end
    new[id] = names and next(names) and names or nil
    Themes.rev = Themes.rev + 1
    if next(new) then G_reader_settings:saveSetting(Themes.KEY_NAMES, new) else G_reader_settings:delSetting(Themes.KEY_NAMES) end
end

--- A pessoa deu outro nome a uma cor. Vazio: volta o de fábrica.
function Themes.rename(id, i, order, name)
    local at = order[i]
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local all, mine = G_reader_settings:readSetting(Themes.KEY_NAMES), {}
    if type(all) == "table" and type(all[id]) == "table" then for k, v in pairs(all[id]) do mine[k] = v end end
    mine[at] = name ~= "" and name ~= factory_name(id, at) and name or nil
    Themes.setNames(id, mine)
end

--- O nome de uma cor, como ela aparece agora: o do tema em uso. key: a chave do preset ("lilac").
-- Com os símbolos ligados valem as cores do plugin, e os nomes também.
function Themes.colorName(key)
    if Symbols.current() then
        local c = Palette.byKey(key)
        return c and (c.name[I18n.lang()] or c.name.en) or key
    end
    for i, k in ipairs(Themes.KEYS) do
        if k == key then return (Themes.nameAt(Themes.current().id, i)) end
    end
    return key
end

-- Os rótulos sem nome próprio mostram o nome da cor no tema em uso (veja Preset.text).
function Preset.colorName(key, lang)
    if not rawget(_G, "G_reader_settings") or (lang and lang ~= I18n.lang()) then return end
    return Themes.colorName(key)
end

--- Um trecho marcado vira palavras: { { text, mark = n ou nil, glue = colada na anterior } }.
function Themes.words(text)
    local out, space = {}, true
    local function add(piece, mark)
        local at = 1
        while at <= #piece do
            local a, b = piece:find("^%s+", at)
            if a then
                space, at = true, b + 1
            else
                a, b = piece:find("^%S+", at)
                out[#out + 1] = { text = piece:sub(a, b), mark = mark, glue = not space }
                space, at = false, b + 1
            end
        end
    end
    local at = 1
    while true do
        local a, b, inner, n = text:find("%[([^%[%]|]+)|(%d)%]", at)
        if not a then break end
        add(text:sub(at, a - 1))
        add(inner, tonumber(n))
        at = b + 1
    end
    add(text:sub(at))
    return out
end

return Themes
