--[[--
As cores e os nomes delas são os mesmos aqui e nos plugins que também deixam escolher: ZenOS, Appearance e Aleph.

O último valor visto em cada um fica guardado. Quem mudou desde então leva os outros junto: uma cor trocada lá vira o
"Tema personalizado" daqui, e um tema escolhido aqui aparece lá. Com o Wonderland, que são as cores do plugin, nada é
escrito lá; se já havia algo escrito, volta ao original.
Com os símbolos das cores ligados, valem as cores do plugin, e nada muda nos outros.

Um plugin que mudou por dentro, e não tem mais o que é esperado aqui, fica de fora.

Keeps highlight colors and names in step with ZenOS, Appearance and Aleph.
--]]

local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Symbols = require("konnotation/symbols")
local Themes = require("konnotation/themes")

local ColorSync = { SEEN = "konnotation_seen_colors" }

-- As nove cores que os outros conhecem (o marrom é só daqui): { posição na lista de temas, id do KOReader }.
local IDS = {}
for i, key in ipairs(Themes.KEYS) do
    local s = Palette.byKey(key)
    if not s.custom then IDS[#IDS + 1] = { i, s.id } end
end

local function hex_of(v)
    if type(v) == "string" and v:match("^#%x%x%x%x%x%x$") then return v:upper() end
end
local function name_of(v)
    v = type(v) == "string" and v:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "") or ""
    return v ~= "" and v or nil
end
local function highlight_class() return require("apps/reader/modules/readerhighlight") end

-- Cada lugar: find() -> o que precisa, ou nil; read(o, id) -> cor, nome (nil: a de fábrica); write(o, cores, nomes, ui).
local SOURCES = {}

SOURCES[1] = { id = "zen",
    find = function()
        local z = rawget(_G, "__ZEN_UI_PLUGIN") or rawget(highlight_class(), "_zen_ui_highlight_names_plugin")
        if type(z) ~= "table" or type(z.config) ~= "table" or type(z.saveConfig) ~= "function" then return end
        local ok, apply = pcall(require, "modules/reader/patches/highlight_names")
        if ok and type(apply) == "function" then return { plugin = z, apply = apply } end
    end,
    read = function(o, id)
        local c = o.plugin.config.highlight_lookup
        if type(c) ~= "table" then return end
        return type(c.color_codes) == "table" and c.color_codes[id], type(c.color_names) == "table" and c.color_names[id]
    end,
    write = function(o, hex, names)
        local conf = o.plugin.config
        if type(conf.highlight_lookup) ~= "table" then conf.highlight_lookup = {} end
        local c = conf.highlight_lookup
        if type(c.color_codes) ~= "table" then c.color_codes = {} end
        if type(c.color_names) ~= "table" then c.color_names = {} end
        for _i, e in ipairs(IDS) do
            c.color_codes[e[2]] = hex[e[2]] and hex[e[2]]:lower()
            c.color_names[e[2]] = names[e[2]]
        end
        o.plugin:saveConfig()
        o.apply(o.plugin)
    end,
}

local APPEARANCE_NAMES = { red = "Red", orange = "Orange", yellow = "Yellow", green = "Green", olive = "Olive",
    cyan = "Cyan", blue = "Blue", purple = "Purple", gray = "Gray" }
local function appearance_name(id) return require("gettext")(APPEARANCE_NAMES[id]) end
SOURCES[2] = { id = "appearance",
    find = function()
        local s = package.loaded["lib/settings"]
        if type(s) ~= "table" or not tostring(s.settings_file):match("/appearance%.lua$") then return end
        local colors = type(s.settings) == "table" and s.settings:readSetting("book_highlight_colors")
        if type(colors) ~= "table" then return end
        for _i, e in ipairs(IDS) do if type(colors[e[2]]) ~= "table" then return end end
        return { file = s, colors = colors }
    end,
    read = function(o, id)
        local hex, name = o.colors[id][2], o.colors[id][1]
        if Palette.isFactory(id, hex) then hex = nil end
        if name == appearance_name(id) then name = nil end
        return hex, name
    end,
    write = function(o, hex, names, ui)
        local C = require("ffi/blitbuffer").HIGHLIGHT_COLORS
        for _i, e in ipairs(IDS) do
            local id = e[2]
            o.colors[id][1] = names[id] or appearance_name(id)
            o.colors[id][2] = hex[id] or Palette.factory(id)
            C[id] = o.colors[id][2]
        end
        o.file.settings:saveSetting("book_highlight_colors", o.colors)
        o.file.updated = true
        for _i, e in ipairs(ui and ui.highlight and ui.highlight.highlight_colors or {}) do
            if o.colors[e[2]] then e[1] = o.colors[e[2]][1] end
        end
    end,
}

SOURCES[3] = { id = "aleph",
    find = function()
        local h = package.loaded["aleph_highlight"]
        local p = type(h) == "table" and h.palette
        if type(p) ~= "table" or type(p.apply) ~= "function" then return end
        local s = G_reader_settings:readSetting("aleph")
        return { palette = p, saved = type(s) == "table" and s or {} }
    end,
    read = function(o, id)
        local mine = type(o.saved.highlight_palette) == "table" and o.saved.highlight_palette[id]
        if type(mine) == "table" then return mine.hex, mine.name end
    end,
    write = function(o, hex, names)
        o.saved.highlight_palette = type(o.saved.highlight_palette) == "table" and o.saved.highlight_palette or {}
        for _i, e in ipairs(IDS) do
            local id = e[2]
            o.saved.highlight_palette[id] = (hex[id] or names[id]) and { hex = hex[id], name = names[id] } or nil
        end
        G_reader_settings:saveSetting("aleph", o.saved)
        o.palette.apply(highlight_class())
    end,
}
ColorSync.SOURCES = SOURCES

--- O que um lugar tem agora: { hex = {...}, names = {...} }, só o que não é de fábrica.
local function read(s, o)
    local out = { hex = {}, names = {} }
    for _i, e in ipairs(IDS) do
        local hex, name = s.read(o, e[2])
        out.hex[e[2]], out.names[e[2]] = hex_of(hex), name_of(name)
    end
    return out
end

local function same(a, b)
    for _i, e in ipairs(IDS) do
        if a.hex[e[2]] ~= b.hex[e[2]] or a.names[e[2]] ~= b.names[e[2]] then return false end
    end
    return true
end

local function signature(list)
    local t = { Themes.current().id, I18n.lang(), tostring(Themes.rev) }
    for _i, x in ipairs(list) do
        for _j, e in ipairs(IDS) do
            t[#t + 1] = (x.now.hex[e[2]] or "") .. "=" .. (x.now.names[e[2]] or "")
        end
    end
    return table.concat(t, "|")
end

--- A cor sem tema e sem o que os outros escreveram: a do plugin, ou a de um patch.
local from_others = {}
function ColorSync.cleanBase(base)
    return function(id)
        local v = base(id)
        if v and (from_others[v:upper()] or Palette.isFactory(id, v)) then return Palette.byId(id).hex end
        return v
    end
end

local last
--- Deixa todos iguais. Devolve true se alguma cor ou nome mudou.
-- @param o.base   function(id) -> a cor sem tema
-- @param o.reset  function({ [id] = cor que estava lá ou true }): estas cores voltam à do plugin
-- @param o.ui     o livro aberto, se houver
function ColorSync.run(o)
    if Symbols.current() then return false end
    local list = {}
    for _i, s in ipairs(SOURCES) do
        local ok, found = pcall(s.find)
        if ok and found then
            local ok_r, now = pcall(read, s, found)
            if ok_r then list[#list + 1] = { s = s, o = found, now = now } end
        end
    end
    if #list == 0 or signature(list) == last then return false end

    local all = G_reader_settings:readSetting(ColorSync.SEEN)
    local seen = {}
    if type(all) == "table" then for k, v in pairs(all) do seen[k] = v end end
    from_others = {}
    for _i, x in ipairs(list) do
        x.seen = type(seen[x.s.id]) == "table" and type(seen[x.s.id].hex) == "table" and type(seen[x.s.id].names) == "table"
            and seen[x.s.id] or nil
        for _j, side in ipairs({ x.now, x.seen or x.now }) do
            for _k, v in pairs(side.hex) do from_others[v] = true end
        end
    end
    local base = ColorSync.cleanBase(o.base)

    -- 1) Quem mudou desde a última vez traz a mudança para cá. Na primeira vez, só se aqui não há tema escolhido.
    local hex, names, moved = {}, {}, false
    local plain = Themes.current().id == Themes.DEFAULT
    for _i, x in ipairs(list) do
        for _j, e in ipairs(IDS) do
            local i, id = e[1], e[2]
            local h, n = x.now.hex[id], x.now.names[id]
            if x.seen and h ~= x.seen.hex[id] or not x.seen and plain and h then hex[i], moved = h or false, true end
            if x.seen and n ~= x.seen.names[id] or not x.seen and plain and n then names[i], moved = n or false, true end
        end
    end
    if next(hex) then
        local colors = Themes.colors(Themes.current().id, nil, base)
        for i, h in pairs(hex) do colors[i] = h or base(Palette.idFor(Themes.KEYS[i])) or "#CCCCCC" end
        -- As nove voltaram ao original: o marrom, que os outros não conhecem, volta junto.
        local original = Themes.colors(Themes.DEFAULT, Themes.plainOrder(), base)
        local equal = true
        for _i, e in ipairs(IDS) do equal = equal and colors[e[1]]:upper() == original[e[1]]:upper() end
        Themes.setColors(equal and original or colors, base)
    end
    for i, n in pairs(names) do Themes.rename(Themes.current().id, i, Themes.order(Themes.current().id), n or "") end

    -- 2) O que vale aqui vai para todos.
    local want = { hex = {}, names = {} }
    local now = Themes.current().id
    local colors = Themes.colors(now, nil, base)
    for _i, e in ipairs(IDS) do
        local name, own = Themes.nameAt(now, e[1])
        if now ~= Themes.DEFAULT then want.hex[e[2]] = colors[e[1]]:upper() end
        if own or now ~= Themes.DEFAULT then want.names[e[2]] = name end
    end
    local back = {}
    for _i, x in ipairs(list) do
        if now == Themes.DEFAULT then
            for _j, e in ipairs(IDS) do
                local old = x.now.hex[e[2]] or x.seen and x.seen.hex[e[2]]
                back[e[2]] = old or back[e[2]] or true
            end
        end
        if not same(x.now, want) then
            moved = true
            if pcall(x.s.write, x.o, want.hex, want.names, o.ui) then
                local ok, after = pcall(read, x.s, x.o)
                if ok then
                    x.now = after
                    -- O que acabou de ir para lá também não é a cor original (a lista de temas mostra a do Wonderland).
                    for _k, v in pairs(after.hex) do from_others[v] = true end
                end
            end
        end
        if not x.seen or not same(x.now, x.seen) then seen[x.s.id] = x.now; all = nil end
    end
    if all == nil then G_reader_settings:saveSetting(ColorSync.SEEN, seen) end
    if next(back) and o.reset then o.reset(back) end
    last = signature(list)
    return moved
end

return ColorSync
