--[[
O que o plugin lembra de cada livro, fora da pasta do livro.

Apagar um livro no KOReader apaga também a pasta dele. O BookOrbit devolve os destaques e as notas,
mas não conhece três coisas: o lugar da figurinha (`kn_sticker`), a cor marrom (volta amarela) e o
preset escolhido só para aquele livro. Elas ficam guardadas em koreader/konnotation/memoria.lua e
são devolvidas quando o livro reaparece.

Também guarda a cor de cada destaque (`colors`), para devolver se ela se perder.

Formato: books[md5] = { title, preset, colors = { [data|começo] = cor }, items = { { dt, pos, text, brown, sticker }, ... } }
Um destaque é o mesmo quando a data de criação é igual e o começo ou o texto também.
]]
local Memory = {}
Memory.__index = Memory

Memory.BROWN = "kn_brown"
Memory.SENT_AS = "yellow"               -- como o BookOrbit devolve o marrom
Memory.KEY_KNOWN = "konnotation_memory" -- na pasta do livro: esta pasta já foi vista

--- settings: um LuaSettings (ou algo com readSetting, saveSetting e flush).
function Memory.new(settings)
    local books = settings:readSetting("books")
    return setmetatable({ settings = settings, books = type(books) == "table" and books or {} }, Memory)
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local function equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function find(items, a)
    for i, r in ipairs(items or {}) do
        if r.dt == a.datetime and ((type(a.pos0) == "string" and r.pos == a.pos0) or (a.text and r.text == a.text)) then
            return i, r
        end
    end
end

--- O livro, pelo conteúdo do arquivo; se o arquivo mudou, pelo título com o autor.
function Memory:book(md5, title)
    local b = md5 and self.books[md5]
    if b then return b end
    if not title then return nil end
    for _k, other in pairs(self.books) do
        if other.title == title then return other end
    end
end

--- Anota como está um destaque agora. Só guarda o que o BookOrbit não devolve.
local function note_item(items, a)
    if type(a) ~= "table" or not a.drawer or not a.datetime then return false end
    local i, old = find(items, a)
    local sticker = type(a.kn_sticker) == "table" and copy(a.kn_sticker) or nil
    local brown = a.color == Memory.BROWN or nil
    if not sticker and not brown then
        if i then table.remove(items, i) end
        return i ~= nil
    end
    local new = { dt = a.datetime, pos = type(a.pos0) == "string" and a.pos0 or nil, text = a.text,
        brown = brown, sticker = sticker }
    if equal(old, new) then return false end
    items[i or #items + 1] = new
    return true
end

-- Cores que o plugin conhece. Um destaque com outra coisa no lugar da cor aparece cinza e sem rótulo.
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local function known_color(c) return type(c) == "string" and (Palette.byId(c) ~= nil or Preset.isWord(c)) end

local function color_key(a)
    if type(a) ~= "table" or not a.drawer or not a.datetime then return end
    return a.datetime .. "|" .. (type(a.pos0) == "string" and a.pos0 or "")
end

--- Guarda a cor de cada destaque do livro (só as que mudaram contam como mudança).
local function note_colors(b, annotations)
    local new, any = {}, false
    for _i, a in ipairs(annotations or {}) do
        local k = color_key(a)
        if k then
            any = true
            new[k] = known_color(a.color) and a.color or (b.colors and b.colors[k])
        end
    end
    if not any or equal(b.colors, new) then return false end -- livro vazio: continua o que já se sabia
    b.colors = new
    return true
end

--- Quantos destaques estão com uma cor que ninguém reconhece.
function Memory.unknownColors(annotations)
    local n = 0
    for _i, a in ipairs(annotations or {}) do
        if type(a) == "table" and a.drawer and not known_color(a.color) then n = n + 1 end
    end
    return n
end

--- Guarda o estado do livro. Destaques que não estão mais no livro continuam guardados: um livro
-- que acabou de ser baixado de novo abre vazio, antes de o BookOrbit devolver tudo.
function Memory:remember(md5, title, preset, annotations)
    if not md5 then return false end
    local b = self.books[md5]
    local changed = false
    if not b then
        local same = self:book(md5, title)
        b = same and copy(same) or { items = {} }
        changed = true
    end
    b.items = b.items or {}
    if b.title ~= title or b.preset ~= preset then changed = true end
    b.title, b.preset = title, preset
    for _i, a in ipairs(annotations or {}) do
        if note_item(b.items, a) then changed = true end
    end
    if note_colors(b, annotations) then changed = true end
    self.books[md5] = b
    if changed then self.dirty = true end
    return changed
end

--- A pessoa mudou um destaque: vale já, sem esperar o livro ser gravado.
function Memory:update(md5, a)
    local b = self.books[md5]
    if b and b.items and note_item(b.items, a) then self.dirty = true end
    local k = b and color_key(a)
    if k and known_color(a.color) then
        b.colors = b.colors or {}
        if b.colors[k] ~= a.color then
            b.colors[k] = a.color
            self.dirty = true
        end
    end
end

--- Devolve a um destaque o que ele perdeu. true se mudou alguma coisa.
-- has_sticker(note): a nota ainda tem uma figurinha?
function Memory:restoreItem(b, a, has_sticker)
    if not b or type(a) ~= "table" or not a.drawer then return false end
    local changed = false
    -- A cor se perdeu (veio vazia ou com um nome que não existe): volta a última conhecida.
    if not known_color(a.color) then
        local c = b.colors and b.colors[color_key(a) or ""]
        if c then a.color = c; changed = true end
    end
    -- Palavra guardada: como o marrom, a cor dela só existe aqui, e o BookOrbit devolve amarelo.
    if a.color == Memory.SENT_AS and a.drawer == Preset.WORD.drawer then
        local c = b.colors and b.colors[color_key(a) or ""]
        if Preset.isWord(c) then a.color = c; changed = true end
    end
    local _i, r = find(b.items, a)
    if not r then return changed end
    if r.brown and a.color == Memory.SENT_AS then a.color = Memory.BROWN; changed = true end
    if r.sticker and a.kn_sticker == nil and has_sticker(a.note) then
        a.kn_sticker = copy(r.sticker)
        changed = true
    end
    return changed
end

--- Grava o arquivo, só se algo mudou desde a última vez: ele guarda todos os livros e pode ser grande.
function Memory:save()
    if not self.dirty then return end
    self.settings:saveSetting("books", self.books)
    self.settings:flush()
    self.dirty = false
end

return Memory
