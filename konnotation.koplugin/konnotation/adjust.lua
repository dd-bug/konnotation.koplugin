--[[--
Ajustar trecho: muda o começo e o fim de um destaque que já existe, uma palavra por toque.

  categoria › rótulo
  …palavras antes **o trecho marcado** palavras depois…
  [◀] Início [▶]      [◀] Fim [▶]
  Cancelar · Pronto

As mudanças aparecem na página na hora. Cancelar devolve o trecho como estava.
Usa o ReaderHighlight:updateHighlight do próprio KOReader (o mesmo das setas dele).

Adjust the start and end of an existing highlight, one word per tap.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local UIFont = require("konnotation/uifont")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local IconWidget = require("ui/widget/iconwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local util = require("util")
local Screen = Device.screen

local I18n = require("konnotation/i18n")

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end
local tr = I18n.tr

local CONTEXT_WORDS = 4
local FONT = 20

local function plugin_dir()
    local src = debug.getinfo(1, "S").source or ""
    return (src:gsub("^@", ""):match("^(.*)/konnotation/[^/]+$")) or "."
end

local Adjust = InputContainer:extend{
    name = "konnotation_adjust",
    highlight = nil, -- ReaderHighlight
    item = nil,      -- o destaque
    title = "",
    on_done = nil,
}

function Adjust:init()
    local full = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = full } },
        Hold = { GestureRange:new{ ges = "hold", range = full } },
    }
    if Device:hasKeys() and Device.input and Device.input.group and Device.input.group.Back then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.original = util.tableDeepCopy(self.item)
    self.face = UIFont.face(FONT)
    self.face_bold = UIFont.face(FONT)
    self.face_small = UIFont.face(FONT - 4)
    self._w = {}
    local dir = plugin_dir() .. "/icons/"
    self.icon_file = { left = dir .. "ui-chevron-left.svg", right = dir .. "ui-chevron-right.svg" }
    self:layout()
end

function Adjust:keep(w) self._w[#self._w + 1] = w; return w end

function Adjust:freeAll()
    for _i, w in ipairs(self._w) do pcall(w.free, w) end
    self._w = {}
end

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
    before = before:gsub("%s+", " ")
    after = after:gsub("%s+", " ")
    local t1 = text:sub(1, 1)
    if before ~= "" and before:sub(-#t1) == t1 then before = before:sub(1, -#t1 - 1) end
    local t2 = text:sub(-1)
    if after ~= "" and after:sub(1, #t2) == t2 then after = after:sub(#t2 + 1) end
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

function Adjust:layout()
    self:freeAll()
    local sw = Screen:getWidth()
    local W = min(sw - 2 * S(10), S(560))
    local pad = S(12)
    local inner = W - 2 * pad
    local items = {}
    local y = pad

    local title = self:keep(TextWidget:new{ text = self.title or "", face = self.face_small, max_width = inner })
    items[#items + 1] = { kind = "text", tw = title, x = pad, y = y, gray = true }
    y = y + title:getSize().h + S(4)

    -- O trecho em negrito, com as palavras de antes e depois em cinza.
    y = self:flow(items, pad, y, inner) + S(8)

    -- Início e Fim, cada um com ◀ e ▶.
    local bsz = S(42)
    local isz = S(26)
    local half = floor((inner - S(16)) / 2)
    for i, side in ipairs({ { 0, tr("trim_start") }, { 1, tr("trim_end") } }) do
        local gx = pad + (i - 1) * (half + S(16))
        local lt = self:keep(TextWidget:new{ text = side[2], face = self.face, max_width = half - 2 * bsz })
        items[#items + 1] = { kind = "group", x = gx, y = y, w = half, h = bsz, tw = lt }
        for j, dir in ipairs({ -1, 1 }) do
            local icon = self:keep(IconWidget:new{ file = self.icon_file[dir < 0 and "left" or "right"],
                width = isz, height = isz, alpha = true })
            items[#items + 1] = { kind = "arrow", side = side[1], dir = dir, icon = icon, isz = isz,
                x = (j == 1) and gx or (gx + half - bsz), y = y, w = bsz, h = bsz }
        end
    end
    y = y + bsz + S(10)

    local bh = S(38)
    local bw = floor((inner - S(10)) / 2)
    for i, b in ipairs({ { "cancel", tr("cancel") }, { "done", tr("trim_done") } }) do
        local tw = self:keep(TextWidget:new{ text = b[2], face = self.face, max_width = bw - S(10) })
        items[#items + 1] = { kind = "button", id = b[1], tw = tw, x = pad + (i - 1) * (bw + S(10)), y = y, w = bw, h = bh }
    end
    y = y + bh + pad

    self.items, self.W, self.H = items, W, y
    self:place()
end

-- Do lado da tela oposto ao trecho, pra ver a mudança na página.
function Adjust:place()
    local sh = Screen:getHeight()
    local y_mid
    local h = self.highlight
    local ok, boxes = pcall(h.getHighlightVisibleBoxes, h, self:index())
    if ok and type(boxes) == "table" and boxes[1] then
        local b = boxes[1]
        if h.ui.paging and self.item.pos0 and self.item.pos0.page then
            b = h.view:pageToScreenTransform(self.item.pos0.page, b) or b
        end
        y_mid = b.y
    end
    local margin = S(12)
    local y = (y_mid and y_mid < sh / 2) and (sh - self.H - margin) or margin
    self.px = floor((Screen:getWidth() - self.W) / 2)
    self.py = max(0, y)
    self.dimen = Geom:new{ x = self.px, y = self.py, w = self.W, h = self.H }
end

function Adjust:index()
    for i, a in ipairs(self.highlight.ui.annotation.annotations) do
        if a == self.item then return i end
    end
end

function Adjust:paintTo(bb, x, y)
    local ox, oy = self.px + (x or 0), self.py + (y or 0)
    local line = max(1, floor(S(1) + 0.5))
    bb:paintRoundedRect(ox, oy, self.W, self.H, Blitbuffer.COLOR_WHITE, S(14))
    bb:paintBorder(ox, oy, self.W, self.H, line, Blitbuffer.COLOR_BLACK, S(14))
    for _i, it in ipairs(self.items) do
        local ax, ay = ox + it.x, oy + it.y
        if it.kind == "text" then
            it.tw.fgcolor = it.gray and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_BLACK
            it.tw:paintTo(bb, ax, ay)
        elseif it.kind == "group" then
            local s = it.tw:getSize()
            it.tw.fgcolor = Blitbuffer.COLOR_BLACK
            it.tw:paintTo(bb, ax + floor((it.w - s.w) / 2), ay + floor((it.h - s.h) / 2))
        elseif it.kind == "arrow" then
            bb:paintBorder(ax, ay, it.w, it.h, line, Blitbuffer.COLOR_DARK_GRAY, S(10))
            it.icon:paintTo(bb, ax + floor((it.w - it.isz) / 2), ay + floor((it.h - it.isz) / 2))
        elseif it.kind == "button" then
            bb:paintBorder(ax, ay, it.w, it.h, line, Blitbuffer.COLOR_DARK_GRAY, S(10))
            local s = it.tw:getSize()
            it.tw.fgcolor = Blitbuffer.COLOR_BLACK
            it.tw:paintTo(bb, ax + floor((it.w - s.w) / 2), ay + floor((it.h - s.h) / 2))
        end
    end
end

function Adjust:inside(pos)
    return pos and pos.x >= self.px and pos.x < self.px + self.W and pos.y >= self.py and pos.y < self.py + self.H
end

function Adjust:hit(pos)
    for _i, it in ipairs(self.items) do
        if (it.kind == "arrow" or it.kind == "button")
                and pos.x >= self.px + it.x and pos.x < self.px + it.x + it.w
                and pos.y >= self.py + it.y and pos.y < self.py + it.y + it.h then
            return it
        end
    end
end

function Adjust:refresh()
    local old = self.dimen
    self:layout()
    UIManager:setDirty("all", "ui", old:combine(self.dimen))
end

function Adjust:move(side, dir)
    local i = self:index()
    if not i then return end
    local h = self.highlight
    local ok, err = pcall(h.updateHighlight, h, i, side, dir, false)
    if not ok then logger.warn("[konnotation] ajustar trecho:", err) end
    if h.view and type(h.view.resetHighlightBoxesCache) == "function" then pcall(h.view.resetHighlightBoxesCache, h.view) end
    self:refresh()
end

function Adjust:cancel()
    local h, it, orig = self.highlight, self.item, self.original
    local before = util.tableDeepCopy(it)
    for k in pairs(it) do if orig[k] == nil then it[k] = nil end end
    for k, v in pairs(orig) do it[k] = v end
    pcall(h.writePdfAnnotation, h, "delete", before)
    pcall(h.writePdfAnnotation, h, "save", it)
    h.ui:handleEvent(Event:new("AnnotationsModified", { it, before }))
    if h.view and type(h.view.resetHighlightBoxesCache) == "function" then pcall(h.view.resetHighlightBoxesCache, h.view) end
    self:close()
end

function Adjust:close()
    if self.closed then return end
    self.closed = true
    UIManager:close(self, "ui")
    UIManager:setDirty(self.highlight.dialog, "ui")
    if self.on_done then pcall(self.on_done) end
end

function Adjust:onTap(_arg, ges)
    local pos = ges and ges.pos
    if not self:inside(pos) then
        self:close()
        return true
    end
    local it = self:hit(pos)
    if not it then return true end
    if it.kind == "arrow" then
        self:move(it.side, it.dir)
    elseif it.id == "cancel" then
        self:cancel()
    elseif it.id == "done" then
        self:close()
    end
    return true
end

function Adjust:onHold() return true end

function Adjust:onShow()
    UIManager:setDirty(self, "ui", self.dimen)
    return true
end

function Adjust:onClose()
    self:close()
    return true
end

function Adjust:onCloseWidget()
    self.closed = true
    self:freeAll()
end

return Adjust
