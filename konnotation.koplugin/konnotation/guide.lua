--[[--
Guia do preset: explica o preset em uso, montado a partir dos textos dele.

Aba "categorias": uma tabela das categorias (nome com o disfarce, como é guardada e a explicação).
Uma aba por categoria: a explicação dela e, por rótulo, a cor, o nome e o texto.

Usa o mesmo jeito de montar a tela da configuração rápida (lista de itens que rola).
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local UIFont = require("konnotation/uifont")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local IconWidget = require("ui/widget/iconwidget")
local Screen = Device.screen

local Draw = require("konnotation/draw")
local I18n = require("konnotation/i18n")
local Preset = require("konnotation/preset")
local Setup = require("konnotation/setup")

local tr = I18n.tr
local floor, max, min = math.floor, math.max, math.min
local H = Setup.h
local S, fill = H.S, H.fill
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE

local function face(path, size, fallback)
    local ok, f = pcall(Font.getFace, Font, path, size)
    return ok and f or fallback
end

local Guide = Setup:extend{
    name = "konnotation_guide",
    plugin = nil,
    preset = nil,       -- preset já normalizado
    highlight = nil,
    lang = "en",
    tab = 0,            -- 0 = apresentação; 1.. = tipos ligados, na ordem das abas
}

function Guide:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    -- Janela por cima do livro (como a configuração rápida), não a tela toda.
    self.W = min(floor(sw * 0.9), S(640))
    self.H = min(floor(sh * 0.96), S(1040))
    self.ox = floor((sw - self.W) / 2)
    self.oy = floor((sh - self.H) / 2)
    self.dimen = Geom:new{ x = self.ox, y = self.oy, w = self.W, h = self.H }
    local whole = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = whole } },
        Swipe = { GestureRange:new{ ges = "swipe", range = whole } },
        Hold = { GestureRange:new{ ges = "hold", range = whole } },
    }
    if Device:hasKeys() and Device.input and Device.input.group and Device.input.group.Back then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.f_title = UIFont.face(22, true)
    self.f_h2 = UIFont.face(16, true)
    self.f_body = UIFont.face(15)
    self.f_small = UIFont.face(12)
    self.f_serif = face("noto/NotoSerif-Italic.ttf", 14, self.f_body)
    self.types = Preset.enabledTypes(self.preset)
    self.tab = max(0, min(self.tab or 0, #self.types))
    self.scroll = 0
    self._widgets = {}
    self:loadColors()
    self:build()
end

function Guide:labelColor(l)
    return self:colorValue(l and (l.key or l.color) or "gray")
end

function Guide:typeColor(t)
    return self:labelColor(t and t.labels and t.labels[1])
end

function Guide:iconFile(name)
    if not self.plugin or not name then return nil end
    return Draw.iconFile(self.plugin.path, name)
end

function Guide:icon(name, size)
    local file = self:iconFile(name)
    if not file then return nil end
    local ok, w = pcall(IconWidget.new, IconWidget, { file = file, width = size, height = size, alpha = true })
    return ok and self:keep(w) or nil
end

-- Montagem ----------------------------------------------------------------------------------

function Guide:build()
    self:freeWidgets()
    self.items = {}
    self.pad = S(22)
    self.inner = self.W - 2 * self.pad
    self.y = S(4)
    self:tabs()
    if self.tab == 0 then self:introPage() else self:typePage(self.types[self.tab]) end
    self:gap(10)
    self.content_h = self.y
    self.header_h = S(62)
    self.footer_h = 0
    if self.content_h > self.H - self.header_h then self.footer_h = S(26) end
    self.max_scroll = max(0, self.content_h - (self.H - self.header_h - self.footer_h))
    self.scroll = max(0, min(self.scroll, self.max_scroll))
    -- Cabeçalho e rodapé.
    self.title_tw = self:textw(tr("guide"), self.f_title, self.inner - S(80))
    local pname = self:t(self.preset.name)
    if self.preset.modified then pname = pname .. " (" .. tr("modified") .. ")" end
    local credit = Preset.credit(self.preset)
    if credit then pname = pname .. " · " .. tr("by_author", credit) end
    self.sub_tw = self:textw(pname, self.f_small, self.inner - S(80), H.GRAY_TEXT())
    self.sub_icon = self.preset.icon and self:icon(self.preset.icon, S(16)) or nil
    self.close_tw = self:textw("✕", self.f_title, S(60))
    self.edit_tw = self.editable and self:textw("✎", self.f_title, S(60)) or nil
    self.more_tw = self:textw(tr("s_more_below"), self.f_small, self.inner, H.GRAY_TEXT())
end

function Guide:go(tab)
    tab = max(0, min(#self.types, tab))
    if tab == self.tab then return end
    self.tab = tab
    self.scroll = 0
    self:build()
    self:repaint()
end

--- Linha de abas: "apresentação" + um por tipo. A largura acompanha o tamanho de cada nome.
function Guide:tabs()
    local texts = { tr("intro_tab") }
    for _i, t in ipairs(self.types) do texts[#texts + 1] = self:t(t.name) end
    local pad_x = S(10)
    local f = self.f_body
    local function natural(fc)
        local total, ws = 0, {}
        for i, text in ipairs(texts) do
            local tw = self:textw(text, fc, self.inner)
            ws[i] = tw:getSize().w + 2 * pad_x
            total = total + ws[i]
        end
        return total, ws
    end
    local total, ws = natural(f)
    if total > self.inner then f = self.f_small; total, ws = natural(f) end
    local extra = self.inner - total
    local h = S(40)
    local outer = S(4)
    -- Fundo cinza da linha inteira.
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, x, y)
        fill(bb, x, y, self.inner, h, H.GRAY_E(), S(10))
    end }
    local x = self.pad
    for i, text in ipairs(texts) do
        local w = extra >= 0 and (ws[i] + floor(extra / #texts)) or floor(self.inner / #texts)
        if i == #texts then w = self.pad + self.inner - x end
        local tw = self:textw(text, f, w - S(6))
        local selected = (i - 1) == self.tab
        local idx = i - 1
        self:add{ x = x, y = self.y, w = w, h = h, tap = function() self:go(idx) end, draw = function(bb, ax, ay)
            if selected then
                fill(bb, ax + outer, ay + outer, w - 2 * outer, h - 2 * outer, WHITE, S(8))
                H.border(bb, ax + outer, ay + outer, w - 2 * outer, h - 2 * outer, H.strong(), BLACK, S(8))
            end
            tw:paintTo(bb, ax + floor((w - tw:getSize().w) / 2), ay + floor((h - tw:getSize().h) / 2))
        end }
        x = x + w
    end
    self.y = self.y + h + S(14)
end

--- Tabela de duas colunas. Cada linha: { name, mask, color, under = {textos cinza},
--- icon, right = { {text, face, color}, ... }, tap }. À esquerda, o nome já com o disfarce
--- (na cor dele) e, embaixo, os textos cinza; à direita, os textos da linha.
function Guide:rowsTable(rows, o)
    o = o or {}
    local pad = S(o.pad or 10)
    local left_w = floor(self.inner * (o.left or 0.32))
    local right_w = self.inner - left_w - 2 * pad
    local table_y = self.y
    local frame = { x = self.pad, y = table_y, w = self.inner, h = 0 }
    frame.draw = function(bb, x, y, it)
        fill(bb, x, y, it.w, it.h, WHITE, S(10))
        H.border(bb, x, y, it.w, it.h, H.lw(), H.GRAY_D(), S(10))
    end
    self:add(frame)
    local n = #rows
    for i, r in ipairs(rows) do
        local row_y = self.y
        local shift = r.mask == "sidebar" and S(12) or 0
        local name = self:textw(r.name, r.face or self.f_h2, left_w - pad - shift)
        local nsz = name:getSize()
        local unders = {}
        local left_h = pad + nsz.h
        for k, text in ipairs(r.under or {}) do
            local max_w = left_w - pad - ((k == 1 and r.icon) and S(22) or 0)
            local w = self:textw(text, self.f_small, left_w * 2, H.GRAY_TEXT())
            if w:getSize().w > max_w then w = self:boxw(text, self.f_small, max_w, H.GRAY_TEXT()) end
            unders[k] = w
            left_h = left_h + S(k == 1 and 4 or 0) + w:getSize().h
        end
        left_h = left_h + pad
        local parts = {}
        local right_h = pad
        for _k, part in ipairs(r.right or {}) do
            if part.text and part.text ~= "" then
                local w = self:boxw(part.text, part.face or self.f_small, right_w, part.color)
                parts[#parts + 1] = w
                right_h = right_h + w:getSize().h + (#parts > 1 and S(2) or 0)
            end
        end
        right_h = right_h + pad
        local h = max(left_h, right_h)
        self:add{ x = self.pad, y = row_y, w = self.inner, h = h, tap = r.tap, draw = function(bb, x, y)
            local lx = x + pad
            self:paintSample(bb, name, lx + shift, y + pad, r.mask, r.color)
            local uy = y + pad + nsz.h + S(4)
            for k, w in ipairs(unders) do
                w:paintTo(bb, lx, uy)
                if k == 1 and r.icon then
                    local ws = w:getSize()
                    r.icon:paintTo(bb, lx + min(ws.w, left_w - pad - S(22)) + S(2), uy + ws.h - S(17))
                end
                uy = uy + w:getSize().h
            end
            bb:paintRect(x + left_w, y, H.lw(), h, H.GRAY_D())
            local ry = y + pad
            for _k, w in ipairs(parts) do
                w:paintTo(bb, x + left_w + pad, ry)
                ry = ry + w:getSize().h + S(2)
            end
            if i < n then bb:paintRect(x, y + h - H.lw(), self.inner, H.lw(), H.GRAY_D()) end
        end }
        self.y = row_y + h
    end
    frame.h = self.y - table_y
    self.y = self.y + S(10)
end

local STYLES = { "style_lighten", "style_underscore", "style_strikeout", "style_invert" }

--- Tabela das categorias: nome com o disfarce; embaixo, o disfarce e como o livro grava;
--- à direita, a explicação. Tocar numa linha abre a aba dela.
function Guide:typeTable()
    local rows = {}
    for i, t in ipairs(self.types) do
        local m = t.margin or { kind = "none" }
        local how = tr("d_" .. t.mask):lower() .. (m.kind ~= "none" and " + " or "") .. (m.kind == "tag" and m.text or "")
        local idx = i
        rows[#rows + 1] = {
            name = self:t(t.name), mask = t.mask, color = self:typeColor(t),
            under = { how, tr("s5_stored_as", tr(STYLES[t.slot] or "style_lighten"):lower()) },
            icon = m.kind == "icon" and self:icon(m.icon, S(16)) or nil,
            right = { { text = self:t(t.explanation) } },
            tap = function() self:go(idx) end,
        }
    end
    self:rowsTable(rows)
end

-- Aba "categorias": só a tabela das categorias (o que é leitura ativa já foi explicado na configuração rápida)
function Guide:introPage()
    self:typeTable()
end

-- Aba de uma categoria: só os rótulos (o resto já está na aba Categorias). Cada rótulo já
-- aparece com o disfarce da categoria, na cor dele; à direita, o texto dele.
function Guide:typePage(t)
    local rows = {}
    for _i, l in ipairs(t.labels) do
        local label = self:t(l.label)
        if label ~= "" then
            rows[#rows + 1] = {
                name = label, face = self.f_body, mask = t.mask, color = self:labelColor(l),
                right = { { text = self:t(l.support) } },
            }
        end
    end
    if #rows == 0 then
        self:para(tr("g_no_labels"), { color = H.GRAY_TEXT() })
        return
    end
    self:rowsTable(rows, { pad = 4, left = 0.27 })
end

-- Desenho do cabeçalho e do rodapé ----------------------------------------------------------

function Guide:paintHeader(bb, x, y)
    local tw = self.title_tw
    tw:paintTo(bb, x + floor((self.W - tw:getSize().w) / 2), y + S(8))
    local sub, icon = self.sub_tw, self.sub_icon
    local iw = icon and (icon:getSize().w + S(6)) or 0
    local sx = x + floor((self.W - sub:getSize().w - iw) / 2)
    local sy = y + S(8) + tw:getSize().h
    if icon then
        icon:paintTo(bb, sx, sy + floor((sub:getSize().h - icon:getSize().h) / 2))
    end
    sub:paintTo(bb, sx + iw, sy)
    local c = self.close_tw
    local cx = x + self.W - self.pad - c:getSize().w
    c:paintTo(bb, cx, y + S(12))
    -- Área do ✕, em coordenadas da janela.
    self.close_box = { x = cx - x - S(24), y = 0, w = self.W - (cx - x) + S(24), h = self.header_h }
    -- ✎ à esquerda: editar os textos de apoio desta aba.
    self.edit_box = nil
    if self.edit_tw then
        self.edit_tw:paintTo(bb, x + self.pad, y + S(8))
        self.edit_box = { x = 0, y = 0, w = self.pad + self.edit_tw:getSize().w + S(24), h = self.header_h }
    end
end

function Guide:paintFooter(bb, x, y)
    if self.max_scroll > 0 and self.scroll < self.max_scroll then
        local more = self.more_tw
        more:paintTo(bb, x + floor((self.W - more:getSize().w) / 2), y + floor((self.footer_h - more:getSize().h) / 2))
    end
end

-- Toques e gestos ---------------------------------------------------------------------------

local function inside(pos, b) return pos.x >= b.x and pos.x < b.x + b.w and pos.y >= b.y and pos.y < b.y + b.h end

function Guide:onTap(_arg, ges)
    if not (ges and ges.pos) then return true end
    local pos = self:localPos(ges)
    -- Tocar fora da janela fecha o guia (ele só mostra, não tem nada pra perder).
    if not pos then self:close() return true end
    if pos.y < self.header_h then
        if self.close_box and inside(pos, self.close_box) then self:close()
        elseif self.edit_box and inside(pos, self.edit_box) and self.plugin and self.plugin.openSupportTexts then
            local t = self.types[self.tab]
            local tab = self.tab
            self:close()
            self.plugin:openSupportTexts(t and t.slot, tab)
        end
        return true
    end
    if self.footer_h > 0 and pos.y >= self.H - self.footer_h then return true end
    local cy = pos.y - self.header_h + self.scroll
    for i = #self.items, 1, -1 do
        local it = self.items[i]
        if it.tap and pos.x >= it.x and pos.x < it.x + it.w and cy >= it.y and cy < it.y + it.h then
            it.tap()
            return true
        end
    end
    return true
end

function Guide:onSwipe(_arg, ges)
    local dir = ges and ges.direction
    local step = floor((self.H - self.header_h - self.footer_h) * 0.7)
    if dir == "north" and self.scroll < self.max_scroll then
        self.scroll = min(self.max_scroll, self.scroll + step)
        self:repaint()
    elseif dir == "south" and self.scroll > 0 then
        self.scroll = max(0, self.scroll - step)
        self:repaint()
    elseif dir == "west" then
        self:go(self.tab + 1)
    elseif dir == "east" then
        self:go(self.tab - 1)
    end
    return true
end

return Guide
