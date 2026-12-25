--[[--
O trecho marcado com algumas palavras antes e depois, para o painel e a ficha mostrarem
o que muda quando a pessoa toca nas setas de Início e Fim.

The marked passage with a few words around it, shown while its start and end are adjusted.
--]]

local TextWidget = require("ui/widget/textwidget")
local util = require("util")
local Screen = require("device").screen

local floor = math.floor
local function S(v) return Screen:scaleBySize(v) end

local CONTEXT_WORDS = 4
local FONT = 20

local Adjust = {}

--- O trecho com algumas palavras antes e depois (só em EPUB e parecidos).
function Adjust:context()
    local h, it = self.highlight, self.item
    local doc = h.ui.document
    local before, after = "", ""
    if h.ui.rolling and it.pos0 and it.pos1 then
        local ok = pcall(function()
            local p = it.pos0
            for _i = 1, CONTEXT_WORDS do
                local q = doc:getPrevVisibleWordStart(p)
                if not q then break end
                p = q
            end
            if p ~= it.pos0 then before = doc:getTextFromXPointers(p, it.pos0) or "" end
            local e = it.pos1
            for _i = 1, CONTEXT_WORDS do
                local q = doc:getNextVisibleWordEnd(e)
                if not q then break end
                e = q
            end
            if e ~= it.pos1 then after = doc:getTextFromXPointers(it.pos1, e) or "" end
        end)
        if not ok then before, after = "", "" end
    end
    -- getTextFromXPointers inclui a primeira letra do trecho em "antes" e a última em "depois":
    -- os pedaços de fora ficam só com o que sobra.
    local text = util.cleanupSelectedText(it.text or "")
    local t1 = text:sub(1, 1)
    if before ~= "" and before:sub(-#t1) == t1 then before = before:sub(1, -#t1 - 1) end
    local t2 = text:sub(-1)
    if after ~= "" and after:sub(1, #t2) == t2 then after = after:sub(#t2 + 1) end
    -- Só o parágrafo do trecho, para o título do capítulo não entrar pela metade.
    -- Se o trecho já começa (ou termina) o parágrafo, ficam as palavras do vizinho.
    local b, a = before:match("[^\n]*$"), after:match("^[^\n]*")
    if b:find("%S") then before = b end
    if a:find("%S") then after = a end
    before = before:gsub("%s+", " ")
    after = after:gsub("%s+", " ")
    return before, text, after
end

--- Escreve as palavras uma a uma, quebrando as linhas: as de fora em cinza, as do trecho em negrito.
-- Trecho comprido: o começo e o fim, com "…" no meio (o que se ajusta são as pontas).
function Adjust:flow(items, x0, y, width)
    local before, text, after = self:context()
    local function words(s)
        local out = {}
        for w in s:gmatch("%S+") do out[#out + 1] = w end
        return out
    end
    local tokens = {}
    local bw = words(before)
    if #bw > 0 then tokens[#tokens + 1] = { "…", false } end
    for _i, w in ipairs(bw) do tokens[#tokens + 1] = { w, false } end
    local tw_ = words(text)
    local KEEP = 6
    if #tw_ > 2 * KEEP then
        for i = 1, KEEP do tokens[#tokens + 1] = { tw_[i], true } end
        tokens[#tokens + 1] = { "[…]", false }
        for i = #tw_ - KEEP + 1, #tw_ do tokens[#tokens + 1] = { tw_[i], true } end
    else
        for _i, w in ipairs(tw_) do tokens[#tokens + 1] = { w, true } end
    end
    local aw = words(after)
    for _i, w in ipairs(aw) do tokens[#tokens + 1] = { w, false } end
    if #aw > 0 then tokens[#tokens + 1] = { "…", false } end
    local space = self:keep(TextWidget:new{ text = " ", face = self.face }):getSize().w
    local lh = floor(S(FONT) * 1.35)
    local x = 0
    for _i, t in ipairs(tokens) do
        local w = self:keep(TextWidget:new{ text = t[1], face = self.face, bold = t[2], max_width = width })
        local ww = w:getSize().w
        if x > 0 and x + space + ww > width then
            x = 0
            y = y + lh
        end
        if x > 0 then x = x + space end
        items[#items + 1] = { kind = "text", tw = w, x = x0 + x, y = y, gray = not t[2] }
        x = x + ww
    end
    return y + lh
end

return Adjust
