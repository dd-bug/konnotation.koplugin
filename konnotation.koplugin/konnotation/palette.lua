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
    { key = "red",       id = "red",      name = { en = "red",       pt = "vermelho" }, hex = "#FF7A7A" },
    { key = "orange",    id = "orange",   name = { en = "orange",    pt = "laranja" }, hex = "#FFB57D" },
    { key = "lilac",     id = "purple",   name = { en = "purple",    pt = "roxo" }, hex = "#C59CFF" },
    { key = "yellow",    id = "yellow",   name = { en = "yellow",    pt = "amarelo" }, hex = "#FCE762" },
    { key = "green",     id = "green",    name = { en = "green",     pt = "verde" }, hex = "#88FF77" },
    { key = "pink",      id = "olive",    name = { en = "pink",      pt = "rosa" }, hex = "#FFA1D9" },
    { key = "blue",      id = "blue",     name = { en = "blue",      pt = "azul" }, hex = "#86B9F7" },
    { key = "turquoise", id = "cyan",     name = { en = "turquoise", pt = "turquesa" }, hex = "#00FFEE" },
    { key = "brown",     id = "kn_brown", name = { en = "brown",     pt = "marrom" }, hex = "#DEC1A3", custom = true },
    { key = "gray",      id = "gray",     name = { en = "gray",      pt = "cinza" } },
}

local by_key, by_id = {}, {}
for i, s in ipairs(Palette.slots) do
    s.index = i
    by_key[s.key] = s
    by_id[s.id] = s
end

--- Slot pela chave do preset ("lilac").
function Palette.byKey(key) return by_key[key] end

--- Slot pelo id guardado no livro ("purple").
function Palette.byId(id) return by_id[id] end

--- Id do KOReader para uma chave do preset.
function Palette.idFor(key)
    local s = by_key[key]
    return s and s.id
end

return Palette
