--[[--
O painel de destaque, em duas formas:

  marcar     abas (categorias) · pílulas (rótulos) · "Escrever nota" · "▸ Mais"
  consultar  "categoria › rótulo  ▾ trocar" · a nota, grande, pra ler · "Editar nota" · "▸ Mais"

A terceira forma, anotar, é a janela de nota (main.lua), com "categoria › rótulo" em cima.

"▸ Mais" fica fechado e guarda o que se usa pouco (ajustar trecho, fixar, apagar, outros
plugins). Segurar uma aba ou uma pílula mostra o texto dela (on_hold).
Tocar fora fecha. Quem abre o painel decide o que fazer (callbacks).

The highlight panel widget. It only draws and reports taps; main.lua decides what they do.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local UIFont = require("konnotation/uifont")
local NoteStyle = require("konnotation/notestyle")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local IconWidget = require("ui/widget/iconwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("konnotation/draw")
local Preset = require("konnotation/preset")
local I18n = require("konnotation/i18n")

local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local function S(v) return Screen:scaleBySize(v) end

-- Medidas (em pontos, escaladas para a tela).
-- Um tamanho só, pro dedo e pra caneta: o toque no vão entre os botões vale pro mais perto.
local M = {
    width = 520, pad = 8, radius = 10,
    gap = 6,
    tab_h = 30,
    pill_h = 28, pill_pad = 3, pill_gap = 5,
    button_h = 30, icon = 18, tab_icon = 15,
    note_lines = 4,
    font = 17,
}
local MENU_FONT = M.font

local REFRESH = "ui"

local function night() return Screen.night_mode == true end
-- Tinta que fica por cima de uma cor (as cores já vêm pré-invertidas no modo noturno).
local function ink_on_color() return night() and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK end

local function fill(bb, x, y, w, h, c, r)
    if w <= 0 or h <= 0 then return end
    r = min(r or 0, floor(h / 2), floor(w / 2))
    if Blitbuffer.isColor8(c) then bb:paintRoundedRect(x, y, w, h, c, r)
    else bb:paintRoundedRectRGB32(x, y, w, h, c, r) end
end

local function bar(bb, x, y, w, h, c)
    if w <= 0 or h <= 0 then return end
    if Blitbuffer.isColor8(c) then bb:paintRect(x, y, w, h, c)
    else bb:paintRectRGB32(x, y, w, h, c) end
end

local function border(bb, x, y, w, h, bw, c, r)
    r = min(r or 0, floor(h / 2), floor(w / 2))
    bb:paintBorder(x, y, w, h, bw, c, r)
end

local function ring(bb, x, y, w, h, gap, bw, c, r)
    border(bb, x - gap, y - gap, w + 2 * gap, h + 2 * gap, bw, c, (r or floor(h / 2)) + gap)
end

--- Do símbolo até o nome da aba: o disfarce avança um pouco para fora das letras, e a barra mais ainda.
-- O respiro até o que está pintado é o mesmo para todos.
local function symbol_gap(mask) return mask == "sidebar" and S(16) or S(12) end

-- Nome da categoria desenhado com uma amostra do disfarce dela.
-- `box` (opcional) = { y0, y1 }: o fundo e a moldura da amostra não passam desses limites
-- (com letras de linha alta, como a Noto Sans, o fundo cobria a borda da aba escolhida).
local function paint_sample(bb, tw, tx, ty, s, mask, box)
    local ink = Blitbuffer.COLOR_BLACK
    local line = Blitbuffer.COLOR_DARK_GRAY
    local base = type(tw.getBaseline) == "function" and tw:getBaseline() or floor(s.h * 0.75)
    local under = min(ty + base + S(3), ty + s.h - S(2))
    local y0, y1 = ty + S(2), ty + s.h - S(2)
    if box then
        y0, y1 = max(y0, box[1]), min(y1, box[2])
        under = min(under, box[2] - S(2))
    end
    if mask == "highlighter" then
        fill(bb, tx - S(4), y0, s.w + S(8), y1 - y0, Blitbuffer.COLOR_GRAY_D or Blitbuffer.COLOR_LIGHT_GRAY, S(3))
    elseif mask == "invert" then
        fill(bb, tx - S(4), y0, s.w + S(8), y1 - y0, Blitbuffer.COLOR_BLACK, S(3))
        ink = Blitbuffer.COLOR_WHITE
    elseif mask == "outline" then
        border(bb, tx - S(4), y0, s.w + S(8), y1 - y0, S(1), line, S(3))
    elseif mask == "frame" then
        border(bb, tx - S(4), y0, s.w + S(8), y1 - y0, S(2), line, S(3))
    elseif Draw.FILLS[mask] then
        Draw.fillPattern(bb, tx - S(4), y0, s.w + S(8), y1 - y0, Blitbuffer.COLOR_LIGHT_GRAY, mask, 0,
            Blitbuffer.COLOR_GRAY_B or Blitbuffer.COLOR_LIGHT_GRAY)
    elseif mask == "sidebar" then
        bar(bb, tx - S(8), y0 + S(1), S(3), y1 - y0 - S(2), line)
    end
    tw.fgcolor = ink
    tw:paintTo(bb, tx, ty)
    local th = max(1, S(2))
    if mask == "underline" then
        bar(bb, tx, under, s.w, th, line)
    elseif mask == "thin" then
        bar(bb, tx, under, s.w, max(1, S(1)), line)
    elseif mask == "thick" then
        bar(bb, tx, under - S(1), s.w, S(3), line)
    elseif mask == "double" then
        bar(bb, tx, under - S(2), s.w, max(1, S(1)), line)
        bar(bb, tx, under + S(1), s.w, max(1, S(1)), line)
    elseif mask == "strike" then
        bar(bb, tx, ty + floor(base * 0.62), s.w, th, line)
    elseif mask == "dashed" or mask == "dotted" or mask == "wavy" or mask == "zigzag" then
        -- O mesmo desenho da página, para a aba mostrar exatamente o que vai aparecer no livro.
        Draw.pattern(bb, tx, under, s.w, line, mask)
    end
end

local Panel = InputContainer:extend{
    name = "konnotation_panel",
    highlight = nil,     -- ReaderHighlight
    preset = nil,
    lang = "en",
    plugin_path = nil,   -- pra achar os ícones da margem (ícone da categoria nas abas)
    form = "mark",       -- "mark" (marcar) ou "view" (consultar)
    choice = nil,        -- { slot = 1, color = "red" } o que está marcado
    tab = nil,           -- aba aberta
    note = nil,          -- texto da nota
    more = nil,          -- botões do "▸ Mais": { { id =, text =, icon = spec } }
    note_button = nil,
    sticker_button = nil, -- { id =, text =, icon = } figurinhas (por enquanto só um lugar reservado)   -- { id =, text =, icon = spec } o botão de nota
    show_icons = true,   -- ícones nos botões e nas abas
    trash_icon = nil,    -- { file = } a lixeira no canto da linha das categorias (nil = sem lixeira)
    anchor = nil,        -- seleção ou caixas do destaque, para posicionar o painel
    on_choose = nil,     -- function(slot, color)
    on_unchoose = nil,   -- function() tocar na cor já marcada tira a cor (só antes de existir nota)
    on_button = nil,     -- function(id)
    on_hold = nil,       -- function(kind, slot, color) segurar uma aba ("tab") ou pílula ("pill")
    on_dismiss = nil,    -- function() toque fora ou botão voltar
    on_close = nil,      -- function() sempre que o painel fecha
}

function Panel:init()
    local full = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = full } },
        Hold = { GestureRange:new{ ges = "hold", range = full } },
    }
    if Device:hasKeys() and Device.input and Device.input.group and Device.input.group.Back then
        self.key_events = self.key_events or {}
        self.key_events.Close = { { Device.input.group.Back } }
    end
    self._texts = {}
    self._icons = {}
    self.face_tab = UIFont.face(MENU_FONT)
    self.face_button = UIFont.face(MENU_FONT - 2)
    self.face_head = UIFont.face(MENU_FONT)
    self.face_note = NoteStyle.face(MENU_FONT)
    self.face_link = UIFont.face(MENU_FONT - 4)
    self.types = Preset.enabledTypes(self.preset)
    if not self.tab then
        self.tab = self.choice and self.choice.slot or (self.types[1] and self.types[1].slot)
    end
    self.picking = self.form ~= "view" -- abas e pílulas à mostra
    self.more_open = false
    self:loadColors()
    self:layout()
end

-- Valor de cada cor, do jeito que o KOReader desenha (já respeita o modo noturno e os tons do usuário).
function Panel:loadColors()
    self.color_value = {}
    local h = self.highlight
    local ok, list = pcall(h.getHighlightColorList, h)
    if ok and type(list) == "table" then
        for _i, c in ipairs(list) do
            if type(c) == "table" and type(c[2]) == "string" then self.color_value[c[2]] = c[3] end
        end
    end
end

function Panel:colorValue(id)
    local v = self.color_value[id]
    if v then return v end
    local ok, c = pcall(self.highlight.getHighlightColor, self.highlight, id, nil, true)
    return ok and c or Blitbuffer.COLOR_LIGHT_GRAY
end

function Panel:typeBySlot(slot)
    for _i, t in ipairs(self.types) do if t.slot == slot then return t end end
end

function Panel:text(str, face, max_width, bold)
    local tw = TextWidget:new{ text = str, face = face, max_width = max_width, bold = bold }
    self._texts[#self._texts + 1] = tw
    return tw
end

function Panel:icon(spec, size)
    if not spec then return end
    local ok, w = pcall(IconWidget.new, IconWidget, { file = spec.file, icon = spec.icon, width = size, height = size, alpha = true })
    if not ok or not w then return end
    self._icons[#self._icons + 1] = w
    return w
end

function Panel:freeAll()
    for _i, w in ipairs(self._texts or {}) do w:free() end
    for _i, w in ipairs(self._icons or {}) do w:free() end
    self._texts, self._icons = {}, {}
end

--- Altura de uma linha numa letra (cada letra tem a sua: a Noto Sans é mais alta que a do KOReader).
function Panel:textHeight(face)
    local tw = TextWidget:new{ text = "Ág", face = face }
    local h = tw:getSize().h
    tw:free()
    return h
end

function Panel:panelWidth()
    local sw = Screen:getWidth()
    return min(sw - 2 * S(10), S(M.width))
end

-- Rótulo comprido demais fica com a letra um pouco menor (até 3 pontos) só na pílula dela.
Panel.shrink_long = true
local SHRINK_MAX = 3
function Panel:shrunk(text, avail, from)
    from = from or MENU_FONT
    for size = from - 1, max(12, from - SHRINK_MAX), -1 do
        local face = UIFont.face(size)
        local tw = TextWidget:new{ text = text, face = face }
        local w = tw:getSize().w
        tw:free()
        if w <= avail then return face end
    end
end

--- Pílulas todas do mesmo tamanho: a letra e o número de colunas que servem a todas as
-- categorias (o painel não muda ao trocar de aba).
function Panel:fit(inner)
    local key = table.concat({ inner, self.lang or "", tostring(self.preset) }, "|")
    if self._fit and self._fit.key == key then return self._fit end
    local gap, ppad = S(M.pill_gap), S(M.pill_pad)
    local most = 0
    for _j, t in ipairs(self.types) do most = max(most, #(t.labels or {})) end
    -- Primeiro tenta 5 colunas (10 rótulos em 2 linhas), da letra do menu até 4 pontos menor;
    -- depois 4 colunas; depois 3.
    -- Cada rótulo cabe numa linha; com shrink_long, um rótulo comprido pode ficar com a letra
    -- menor só na pílula dele (assim 10 rótulos cabem em 5 colunas, 2 linhas).
    local cache = {}
    local function fits(size, avail)
        local face = UIFont.face(size)
        for _j, t in ipairs(self.types) do
            for _i, l in ipairs(t.labels or {}) do
                local text = Preset.text(l.label, self.lang)
                local k = size .. "|" .. text
                if cache[k] == nil then
                    local tw = TextWidget:new{ text = text, face = face }
                    local w = tw:getSize().w
                    tw:free()
                    cache[k] = w
                end
                if cache[k] > avail and not (Panel.shrink_long and self:shrunk(text, avail, size)) then
                    return false
                end
            end
        end
        return true
    end
    local pick
    for cols = 5, 3, -1 do
        for _s, size in ipairs({ MENU_FONT, MENU_FONT - 2, MENU_FONT - 4, MENU_FONT - 5, MENU_FONT - 6 }) do
            local cell = floor((inner - (cols - 1) * gap) / cols)
            if fits(size, cell - 2 * ppad) then
                pick = { size = size, cols = cols }
                break
            end
        end
        if pick then break end
    end
    pick = pick or { size = MENU_FONT - 6, cols = 3 }
    -- Com 10 rótulos, 5 colunas fazem 2 linhas cheias; 4 fariam 4+4+2: melhor 5 se couber.
    pick.cols = min(pick.cols, max(1, most))
    pick.key = key
    self._fit = pick
    return pick
end

-- Um botão: borda arredondada e o texto inteiro no meio (sem ícone).
function Panel:button(items, id, label, _icon_spec, x, y, w, h, face)
    local tw = self:text(label, face or self.face_button)
    items[#items + 1] = { kind = "button", id = id, x = x, y = y, w = w, h = h, tw = tw, isz = 0 }
end

local function textWidth(str, face)
    local tw = TextWidget:new{ text = str, face = face }
    local w = tw:getSize().w
    tw:free()
    return w
end

--- Uma fileira de botões. Cada botão ganha a largura do texto dele mais uma sobra igual pra
-- todos; se não couber, a letra da fileira diminui (o texto nunca é cortado).
function Panel:buttonRow(items, list, x, y, w)
    local n = #list
    if n == 0 then return y end
    local gap = S(8)
    local inner_pad = S(10)
    local avail = w - (n - 1) * gap
    local size = MENU_FONT - 2
    local face, widths, total
    while true do
        face = UIFont.face(size)
        widths, total = {}, 0
        for i, b in ipairs(list) do
            widths[i] = textWidth(b.text, face) + 2 * inner_pad
            total = total + widths[i]
        end
        if total <= avail or size <= 12 then break end
        size = size - 1
    end
    local h = max(S(M.button_h), self:textHeight(face) + S(8))
    local extra = max(0, floor((avail - total) / n))
    local bx = x
    for i, b in ipairs(list) do
        local bw = (i == n) and (x + w - bx) or (widths[i] + extra)
        self:button(items, b.id, b.text, nil, bx, y, bw, h, face)
        bx = bx + bw + gap
    end
    return y + h
end

function Panel:layout()
    self:freeAll()
    local W = self:panelWidth()
    local pad = S(M.pad)
    local inner = W - 2 * pad
    local items = {}
    local y = pad
    local t = self:typeBySlot(self.tab)

    -- Consultar: "categoria › rótulo" e "▾ trocar".
    if self.form == "view" then
        local ct = self.choice and self:typeBySlot(self.choice.slot)
        local lab = ct and self.choice and ct.label_by_id[self.choice.color]
        local swap = self:text((self.picking and "▴ " or "▾ ") .. I18n.tr("panel_swap"), self.face_button)
        local sw = swap:getSize()
        -- A lixeira fica no canto direito desta linha (a das categorias só aparece ao trocar).
        local trash_w = 0
        local hh = max(S(24), S(M.pill_h) - S(8), self:textHeight(self.face_head) + S(4))
        if self.trash_icon and not self.picking then
            local tsz = floor((hh - S(2)) * 0.85) -- a lixeira, no mesmo lugar, um pouco menor
            trash_w = (hh - S(2)) + S(12)
            items[#items + 1] = { kind = "trash", id = "trash", x = pad + inner - trash_w, y = y, w = trash_w, h = hh,
                icon = self:icon(self.trash_icon, tsz), isz = tsz }
        end
        local avail = inner - sw.w - S(16) - trash_w
        local cat = self:text(ct and Preset.text(ct.name, self.lang) or "", self.face_head, floor(avail / 2))
        local dot = self:text(" › ", self.face_head)
        local lt = self:text(lab and Preset.text(lab.label, self.lang) or "", self.face_head,
            max(S(30), avail - cat:getSize().w - dot:getSize().w - S(20)))
        items[#items + 1] = { kind = "head", x = pad, y = y, w = inner, h = hh, cat = cat, dot = dot, lab = lt,
            mask = ct and ct.mask, color = self.choice and self.choice.color }
        items[#items + 1] = { kind = "swap", x = pad + inner - trash_w - sw.w - S(12), y = y, w = sw.w + S(12), h = hh, tw = swap }
        y = y + hh + S(M.gap)
    end

    if self.picking then
        -- Abas das categorias (um controle segmentado).
        if #self.types > 1 or self.trash_icon then
            local th = max(S(M.tab_h), self:textHeight(self.face_tab) + S(14))
            items[#items + 1] = { kind = "track", x = pad, y = y, w = inner, h = th }
            -- A lixeira, no canto direito da linha das categorias: apaga o destaque (ou desfaz a seleção).
            local tabs_w = inner
            if self.trash_icon then
                local tsz = floor((th - S(4)) * 0.85) -- a lixeira, no mesmo lugar, um pouco menor
                local tw_ = (th - S(4)) + S(12)
                tabs_w = inner - tw_
                items[#items + 1] = { kind = "trash", id = "trash", x = pad + tabs_w, y = y, w = tw_, h = th,
                    icon = self:icon(self.trash_icon, tsz), isz = tsz }
            end
            local n = #self.types
            local tpad = S(16)
            local isz = S(M.tab_icon)
            local nat, total, icons = {}, 0, {}
            for i, tt in ipairs(self.types) do
                local tw = self:text(Preset.text(tt.name, self.lang), self.face_tab, tabs_w)
                local m = tt.margin
                if self.show_icons and type(m) == "table" and m.kind == "icon" and m.icon then
                    icons[i] = self:icon({ file = Draw.iconFile(self.plugin_path, m.icon) }, isz)
                end
                -- Com a barra lateral, um respiro a mais entre o ícone e a barra (não encostam).
                local gap_i = symbol_gap(tt.mask)
                nat[i] = tw:getSize().w + tpad + (icons[i] and (isz + gap_i) or 0)
                total = total + nat[i]
            end
            local x = pad
            for i, tt in ipairs(self.types) do
                local w
                if total <= tabs_w then w = nat[i] + floor((tabs_w - total) / n) else w = floor(tabs_w / n) end
                if i == n then w = pad + tabs_w - x end
                local iw = icons[i] and (isz + symbol_gap(tt.mask)) or 0
                items[#items + 1] = { kind = "tab", slot = tt.slot, mask = tt.mask, x = x, y = y,
                    w = w, h = th, icon = icons[i], isz = isz,
                    tw = self:text(Preset.text(tt.name, self.lang), self.face_tab, max(S(20), w - tpad - iw)) }
                x = x + w
            end
            y = y + th + S(M.gap)
        end

        -- Pílulas: todas iguais, em grade.
        local labels = t and t.labels or {}
        if #labels == 0 then
            local tw = self:text(I18n.tr("no_labels"), self.face_button, inner)
            items[#items + 1] = { kind = "label", x = pad + floor((inner - tw:getSize().w) / 2), y = y,
                w = tw:getSize().w, h = tw:getSize().h, tw = tw }
            y = y + tw:getSize().h
        else
            local fit = self:fit(inner)
            local face = UIFont.face(fit.size)
            local gap, ph = S(M.pill_gap), max(S(M.pill_h), self:textHeight(face) + S(8))
            local cols = fit.cols
            local cell = floor((inner - (cols - 1) * gap) / cols)
            local rows = ceil(#labels / cols)
            for i, l in ipairs(labels) do
                local r, c = floor((i - 1) / cols), (i - 1) % cols
                -- A última linha, se incompleta, fica centralizada.
                local in_row = (r == rows - 1) and (#labels - r * cols) or cols
                local x0 = pad + floor((inner - (in_row * cell + (in_row - 1) * gap)) / 2)
                local marked = self.choice and self.choice.slot == self.tab and self.choice.color == l.id
                local text = Preset.text(l.label, self.lang)
                local avail = cell - 2 * S(M.pill_pad)
                local tw = self:text(text, face)
                if tw:getSize().w > avail then
                    -- palavra comprida: letra menor só nesta pílula (ou cortada com "…")
                    local small = Panel.shrink_long and self:shrunk(text, avail, fit.size)
                    tw = self:text(text, small or face, cell - S(8))
                end
                items[#items + 1] = { kind = "pill", id = l.id, x = x0 + c * (cell + gap), y = y + r * (ph + gap),
                    w = cell, h = ph, marked = marked, tw = tw }
            end
            y = y + rows * ph + (rows - 1) * gap
        end
        y = y + S(M.gap)
    end

    -- Consultar: a nota, grande, pra ler.
    local note_text, sticker = self.note, nil
    if self.form == "view" and self.note then
        local ok, text, st = pcall(function() return require("konnotation/stickernote").split(self.note) end)
        if ok and text then note_text, sticker = text, st end
    end
    if self.form == "view" and note_text and note_text ~= "" then
        local align, justified = NoteStyle.boxOptions()
        local box = TextBoxWidget:new{ text = note_text, face = self.face_note, width = inner,
            alignment = align, justified = justified }
        local max_lines = NoteStyle.lines(M.note_lines)
        local limit = max_lines * box:getLineHeight()
        -- Cortada só se tiver mais linhas que o limite (contar linhas não erra por um pixel).
        local n_lines = type(box.vertical_string_list) == "table" and #box.vertical_string_list
        if n_lines then self.note_cut = n_lines > max_lines
        else self.note_cut = box:getSize().h > limit + 1 end
        if self.note_cut then
            box:free()
            box = TextBoxWidget:new{ text = note_text, face = self.face_note, width = inner,
                alignment = align, justified = justified,
                height = floor(limit), height_overflow_show_ellipsis = true, height_adjust = true }
        end
        self._texts[#self._texts + 1] = box
        items[#items + 1] = { kind = "note", x = pad, y = y, w = inner, h = box:getSize().h, tw = box }
        y = y + box:getSize().h + S(M.gap)
        if self.note_cut then
            -- "Ver nota inteira" discreto, embaixo da nota, à direita
            local lt = self:text(I18n.tr("panel_read_note") .. " ›", self.face_link or self.face_button)
            local ls = lt:getSize()
            items[#items + 1] = { kind = "link", id = "read_note", x = pad + inner - ls.w - S(4), y = y - S(4),
                w = ls.w + S(4), h = ls.h, tw = lt }
            y = y - S(4) + ls.h + S(M.gap)
        end
    end
    if sticker then
        -- A figurinha, uma linha abaixo do texto. Tocar nela é como tocar no botão Figurinha.
        local SN = require("konnotation/stickernote")
        local box = SN.box(sticker, SN.lines(self.face_note, 3), inner)
        local sz = box:getSize()
        items[#items + 1] = { kind = "sticker", x = pad, y = y, w = sz.w, h = sz.h, tw = box }
        y = y + sz.h + S(M.gap)
    end

    -- Botões: a nota e o "▸ Mais".
    local row = {}
    if self.note_button then row[#row + 1] = self.note_button end
    if self.sticker_button then row[#row + 1] = self.sticker_button end
    if self.more and #self.more > 0 then
        row[#row + 1] = { id = "more_toggle", text = (self.more_open and "▾ " or "▸ ") .. I18n.tr("panel_more") }
    end
    y = self:buttonRow(items, row, pad, y, inner)
    if self.more_open and self.more then
        items[#items + 1] = { kind = "separator", x = pad, y = y + S(M.gap), w = inner, h = 1 }
        -- Dois por linha, pra caber o texto inteiro.
        y = y + 2 * S(M.gap)
        for i = 1, #self.more, 2 do
            if i > 1 then y = y + S(8) end
            y = self:buttonRow(items, { self.more[i], self.more[i + 1] }, pad, y, inner)
        end
    end

    self.items = items
    self.W, self.H = W, y + pad
    self:place()
end

-- Abaixo do trecho se couber; senão acima; senão no lado com mais espaço.
function Panel:place()
    local h = self.highlight
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local y0, y1
    local a = self.anchor
    local boxes = a and (a.sboxes or a.pboxes)
    if type(boxes) == "table" then
        local page = h.ui and h.ui.paging and a.pos0 and a.pos0.page
        for _i, box in ipairs(boxes) do
            if page then box = h.view:pageToScreenTransform(page, box) end
            if box then
                y0 = min(y0 or box.y, box.y)
                y1 = max(y1 or (box.y + box.h), box.y + box.h)
            end
        end
    end
    local margin = S(10)
    local x = floor((sw - self.W) / 2)
    local y
    -- Depois de aberto, o painel fica do mesmo lado do trecho (não pula ao trocar de aba).
    local side = self._side
    if side == "below" and y1 then y = y1 + margin
    elseif side == "above" and y0 then y = y0 - margin - self.H
    elseif y1 and y1 + margin + self.H <= sh then y, side = y1 + margin, "below"
    elseif y0 and y0 - margin - self.H >= 0 then y, side = y0 - margin - self.H, "above"
    elseif y0 and y1 and (y0 > sh - y1) then y, side = margin, "top"
    else y, side = sh - self.H - margin, "bottom" end
    self._side = side
    y = max(0, min(y, sh - self.H))
    self.px, self.py = x, y
    self.dimen = Geom:new{ x = x, y = y, w = self.W, h = self.H }
end

local function center(sz, it)
    return it.x + floor((it.w - sz.w) / 2), it.y + floor((it.h - sz.h) / 2)
end

function Panel:paintTo(bb, x, y)
    local ox, oy = self.px + (x or 0), self.py + (y or 0)
    local ok, err = pcall(function()
        local GRAY_E = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
        local GRAY_D = Blitbuffer.COLOR_GRAY_D or Blitbuffer.COLOR_LIGHT_GRAY
        local line = max(1, floor(S(1) + 0.5))
        local strong = max(3, floor(S(2) + 0.5))
        local R = S(M.radius)
        fill(bb, ox, oy, self.W, self.H, Blitbuffer.COLOR_WHITE, R)
        border(bb, ox, oy, self.W, self.H, line, Blitbuffer.COLOR_BLACK, R)
        for _i, it in ipairs(self.items) do
            local a = { x = ox + it.x, y = oy + it.y, w = it.w, h = it.h }
            if it.kind == "button" then
                border(bb, a.x, a.y, a.w, a.h, line, Blitbuffer.COLOR_DARK_GRAY, S(10))
                local s = it.tw:getSize()
                local iw = it.icon and (it.isz + S(8)) or 0
                local tx = a.x + floor((a.w - s.w - iw) / 2)
                if it.icon then
                    it.icon:paintTo(bb, tx, a.y + floor((a.h - it.isz) / 2))
                    tx = tx + iw
                end
                it.tw.fgcolor = Blitbuffer.COLOR_BLACK
                it.tw:paintTo(bb, tx, a.y + floor((a.h - s.h) / 2))
            elseif it.kind == "separator" then
                bb:paintRect(a.x, a.y, a.w, 1, GRAY_D)
            elseif it.kind == "track" then
                fill(bb, a.x, a.y, a.w, a.h, GRAY_E, S(10))
            elseif it.kind == "tab" then
                if it.slot == self.tab then
                    local inset = S(3)
                    fill(bb, a.x + inset, a.y + inset, a.w - 2 * inset, a.h - 2 * inset, Blitbuffer.COLOR_WHITE, S(8))
                    border(bb, a.x + inset, a.y + inset, a.w - 2 * inset, a.h - 2 * inset, line, Blitbuffer.COLOR_BLACK, S(8))
                end
                local s = it.tw:getSize()
                local iw = it.icon and (it.isz + (symbol_gap(it.mask))) or 0
                local tx = a.x + floor((a.w - s.w - iw) / 2)
                local ty = a.y + floor((a.h - s.h) / 2)
                if it.icon then
                    it.icon:paintTo(bb, tx, a.y + floor((a.h - it.isz) / 2))
                    tx = tx + iw
                end
                local inset = S(3) + line + S(1)
                paint_sample(bb, it.tw, tx, ty, s, it.mask, { a.y + inset, a.y + a.h - inset })
            elseif it.kind == "trash" then
                if it.icon then it.icon:paintTo(bb, a.x + floor((a.w - it.isz) / 2), a.y + floor((a.h - it.isz) / 2)) end
            elseif it.kind == "pill" then
                local r = S(10)
                fill(bb, a.x, a.y, a.w, a.h, self:colorValue(it.id), r)
                local s = it.tw:getSize()
                it.tw.fgcolor = ink_on_color()
                it.tw:paintTo(bb, a.x + floor((a.w - s.w) / 2), a.y + floor((a.h - s.h) / 2))
                if it.marked then
                    ring(bb, a.x, a.y, a.w, a.h, S(3), strong, Blitbuffer.COLOR_BLACK, r)
                end
            elseif it.kind == "head" then
                local cs, ds, ls = it.cat:getSize(), it.dot:getSize(), it.lab:getSize()
                -- A barra lateral fica à esquerda do nome: espaço pra ela não encostar na borda.
                local tx = a.x + ((it.mask == "sidebar") and S(14) or S(4))
                paint_sample(bb, it.cat, tx, a.y + floor((a.h - cs.h) / 2), cs, it.mask)
                tx = tx + cs.w
                it.dot.fgcolor = Blitbuffer.COLOR_BLACK
                it.dot:paintTo(bb, tx, a.y + floor((a.h - ds.h) / 2))
                tx = tx + ds.w
                -- O rótulo numa pílula pequena, na cor dele.
                fill(bb, tx, a.y, ls.w + S(20), a.h, self:colorValue(it.color), S(10))
                it.lab.fgcolor = ink_on_color()
                it.lab:paintTo(bb, tx + S(10), a.y + floor((a.h - ls.h) / 2))
            elseif it.kind == "swap" then
                local s = it.tw:getSize()
                it.tw.fgcolor = Blitbuffer.COLOR_DARK_GRAY
                it.tw:paintTo(bb, center(s, a))
            elseif it.kind == "link" then
                it.tw.fgcolor = Blitbuffer.COLOR_DARK_GRAY
                it.tw:paintTo(bb, a.x, a.y)
            elseif it.kind == "label" then
                it.tw.fgcolor = Blitbuffer.COLOR_BLACK
                it.tw:paintTo(bb, a.x, a.y)
            elseif it.kind == "note" or it.kind == "sticker" then
                it.tw:paintTo(bb, a.x, a.y)
            end
        end
    end)
    if not ok and not self.paint_failed then
        self.paint_failed = true
        require("logger").warn("[konnotation] o painel não conseguiu se desenhar:", err)
        UIManager:nextTick(function() self:dismiss() end)
    end
end

function Panel:inside(pos)
    return pos and pos.x >= self.px and pos.x < self.px + self.W and pos.y >= self.py and pos.y < self.py + self.H
end

local TAPPABLE = { link = true, button = true, tab = true, pill = true, swap = true, note = true, sticker = true, head = true, trash = true }

function Panel:hit(pos)
    if not pos then return end
    -- Fora de todos, vale o mais perto (menos a lixeira: apagar pede toque certeiro).
    local near, best = nil, S(M.gap)
    for _i, it in ipairs(self.items) do
        if TAPPABLE[it.kind] then
            local x, y = self.px + it.x, self.py + it.y
            local dx = max(x - pos.x, 0, pos.x - (x + it.w - 1))
            local dy = max(y - pos.y, 0, pos.y - (y + it.h - 1))
            if dx == 0 and dy == 0 then return it end
            local d = max(dx, dy)
            if it.kind ~= "trash" and d <= best and (not near or d < best) then near, best = it, d end
        end
    end
    return near
end

--- Redesenha só o painel; se mudou de tamanho, redesenha também o que ficou embaixo.
function Panel:relayout()
    if self.closed then return end
    local old = self.dimen
    self:layout()
    local new = self.dimen
    if old.x == new.x and old.y == new.y and old.w == new.w and old.h == new.h then
        UIManager:setDirty(self, REFRESH, new)
    else
        UIManager:setDirty("all", REFRESH, old:combine(new))
    end
end

--- Fecha o painel (uma vez só).
function Panel:close()
    if self.closed then return false end
    self.closed = true
    if self.on_close then pcall(self.on_close) end
    UIManager:close(self, REFRESH, self.dimen)
    return true
end

--- Toque fora ou botão voltar.
function Panel:dismiss()
    if self.closed then return end
    if self.on_dismiss then self.on_dismiss() end
    self:close()
end

function Panel:setChoice(slot, color)
    self.choice = slot and { slot = slot, color = color } or nil
    if slot then self.tab = slot end
    self:relayout()
end

function Panel:onTap(_arg, ges)
    local pos = ges and ges.pos
    if not self:inside(pos) then
        self:dismiss()
        return true
    end
    local it = self:hit(pos)
    if not it then return true end
    if it.kind == "button" then
        if it.id == "more_toggle" then
            self.more_open = not self.more_open
            self:relayout()
        elseif self.on_button then
            self.on_button(it.id)
        end
    elseif it.kind == "trash" then
        if self.on_button then self.on_button("trash") end
    elseif it.kind == "swap" or it.kind == "head" then
        self.picking = not self.picking
        self:relayout()
    elseif it.kind == "note" or it.kind == "link" then
        if self.on_button then self.on_button("read_note") end
    elseif it.kind == "sticker" then
        if self.on_button then self.on_button("sticker") end
    elseif it.kind == "tab" then
        if self.tab ~= it.slot then
            self.tab = it.slot
            self:relayout()
        end
    elseif it.kind == "pill" then
        if not (self.choice and self.choice.slot == self.tab and self.choice.color == it.id) then
            local slot = self.tab
            self:setChoice(slot, it.id)
            if self.on_choose then self.on_choose(slot, it.id) end
        elseif self.on_unchoose then
            -- A cor já marcada: tira a cor e volta a ser só uma seleção.
            self.choice = nil
            self:relayout()
            self.on_unchoose()
        end
    end
    return true
end

-- Segurar uma aba ou uma pílula: o texto dela.
function Panel:onHold(_arg, ges)
    local it = self:inside(ges and ges.pos) and self:hit(ges.pos)
    if it and self.on_hold then
        if it.kind == "tab" then self.on_hold("tab", it.slot)
        elseif it.kind == "pill" then self.on_hold("pill", self.tab, it.id) end
    end
    return true
end

function Panel:onClose()
    self:dismiss()
    return true
end

function Panel:onCloseWidget()
    self.closed = true
    self:freeAll()
end

return Panel
