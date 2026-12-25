--[[--
As 10 cores dos presets, sempre nesta ordem, e o nome que cada uma tem no KOReader.

Um preset usa só as chaves daqui ("red", "lilac"...). O livro guarda o id do KOReader.
Nove cores são nativas do KOReader. A 10ª (marrom) é registrada pelo plugin:
sem o plugin, os destaques nessa cor aparecem cinza.

A cor "olive" do KOReader é usada como rosa.

Os tons são mais suaves que os do KOReader (os do patch
2-customize-highlight-colors, de ImSoRight, que inspirou o plugin: https://github.com/ImSoRight/KOReader.patches).
O cinza continua o do KOReader. Se outro patch ou plugin mudar um tom depois, vale o dele.

The 10 preset colors, in order, and the KOReader id each one maps to.
--]]

local Palette = {}

Palette.slots = {
    { key = "red",       id = "red",      name = { en = "red",       pt = "vermelho", es = "rojo", fr = "rouge", it = "rosso" }, hex = "#FF7A7A" },
    { key = "orange",    id = "orange",   name = { en = "orange",    pt = "laranja", es = "naranja", fr = "orange", it = "arancione" }, hex = "#FFB57D" },
    { key = "lilac",     id = "purple",   name = { en = "purple",    pt = "roxo", es = "morado", fr = "violet", it = "viola" }, hex = "#C59CFF" },
    { key = "yellow",    id = "yellow",   name = { en = "yellow",    pt = "amarelo", es = "amarillo", fr = "jaune", it = "giallo" }, hex = "#FCE762" },
    { key = "green",     id = "green",    name = { en = "green",     pt = "verde", es = "verde", fr = "vert", it = "verde" }, hex = "#88FF77" },
    { key = "pink",      id = "olive",    name = { en = "pink",      pt = "rosa", es = "rosa", fr = "rose", it = "rosa" }, hex = "#FFA1D9" },
    { key = "blue",      id = "blue",     name = { en = "blue",      pt = "azul", es = "azul", fr = "bleu", it = "blu" }, hex = "#86B9F7" },
    { key = "turquoise", id = "cyan",     name = { en = "turquoise", pt = "turquesa", es = "turquesa", fr = "turquoise", it = "turchese" }, hex = "#00FFEE" },
    { key = "brown",     id = "kn_brown", name = { en = "brown",     pt = "marrom", es = "marrón", fr = "marron", it = "marrone" }, hex = "#DEC1A3", custom = true },
    { key = "gray",      id = "gray",     name = { en = "gray",      pt = "cinza", es = "gris", fr = "gris", it = "grigio" } },
}

local by_key, by_id = {}, {}
for i, s in ipairs(Palette.slots) do
    s.index = i
    by_key[s.key] = s
    by_id[s.id] = s
end

-- O patch 2-customize-highlight-colors, de ImSoRight, tem um rosa com outro nome. É o mesmo rosa.
Palette.ALIAS = { pink = "olive" }
for alias, id in pairs(Palette.ALIAS) do by_id[alias] = by_id[id] end

--- Slot pela chave do preset ("lilac").
function Palette.byKey(key) return by_key[key] end

--- Slot pelo id guardado no livro ("purple").
function Palette.byId(id) return by_id[id] end

--- Id do KOReader para uma chave do preset.
function Palette.idFor(key)
    local s = by_key[key]
    return s and s.id
end

-- Os códigos de fábrica do KOReader.
local FACTORY = { red = "#FF3300", orange = "#FF8800", yellow = "#FFFF33", green = "#00AA66", olive = "#88FF77",
    cyan = "#00FFEE", blue = "#0066FF", purple = "#EE00FF" }

--- O código de fábrica do KOReader (nil no cinza, que ele desenha sem código).
function Palette.factory(id) return FACTORY[id] end
function Palette.isFactory(id, hex) return type(hex) == "string" and hex:upper() == FACTORY[id] end

--- Este código foi escolhido pela pessoa (num patch, por exemplo)? Aí o plugin não troca.
function Palette.isCustom(s, hex)
    if type(hex) ~= "string" then return false end
    hex = hex:upper()
    return hex ~= FACTORY[s.id] and hex ~= s.hex
end

return Palette
