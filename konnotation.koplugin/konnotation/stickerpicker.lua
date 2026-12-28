--[[--
Janela para escolher a figurinha. No alto: ☆ (recentes) e a capa de cada pacote; embaixo,
5 colunas × 4 linhas, só as imagens; ‹ 1 / 2 › quando há mais de uma página.
Segurar uma figurinha mostra o nome dela; segurar uma capa mostra os dados do pacote.

Sticker picker: recents, pack covers and a 5 × 4 grid.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local IconWidget = require("ui/widget/iconwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Clean = require("konnotation/cleanclose")
local I18n = require("konnotation/i18n")
local StickerImage = require("konnotation/stickerimage")
local Stickers = require("konnotation/stickers")
local UIFont = require("konnotation/uifont")

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local PageSwipe = require("konnotation/pageswipe")

local Picker = InputContainer:extend{
    name = "konnotation_stickerpicker",
    packs = nil,       -- pacotes que aparecem (sem os escondidos)
    recents = nil,     -- lista de { pack, item }: até uma fileira
    top = nil,         -- as mais usadas: até três fileiras
    start_pack = nil,  -- pacote aberto de início (o último usado)
    user_dir = nil,    -- onde a pessoa coloca as imagens (para explicar quando não há nenhum)
    star_file = nil,   -- ícone do ☆
    on_pick = nil,     -- on_pick(pack, item)
    on_cancel = nil,   -- fechou sem escolher
    on_tab = nil,      -- on_tab(pack): pacote que ficou aberto
    on_pack_info = nil, -- on_pack_info(pack)
    on_bad = nil,      -- on_bad({ { item, why }, ... }): imagens que não abriram
    COLS = 5,
    ROWS = 4,
    STRIP = 7,         -- lugares na fileira de cima (o ☆ é o primeiro)
}

-- Fileira de cima --------------------------------------------------------------------------

--- O que fica na fileira: { tab = 0 } é o ☆, { tab = i } um pacote, { move = ±1 } as setas.
-- Com mais pacotes do que cabem, entram setas e só uma parte dos pacotes aparece.
function Picker.strip(n_packs, first, slots)
    local out = { { tab = 0 } }
    local room = slots - 1
    if n_packs <= room then
        for i = 1, n_packs do out[#out + 1] = { tab = i } end
        return out, 1
    end
    room = room - 2
    first = max(1, min(first, n_packs - room + 1))
    out[#out + 1] = { move = -1, off = first == 1 }
    for i = first, first + room - 1 do out[#out + 1] = { tab = i } end
    out[#out + 1] = { move = 1, off = first + room > n_packs }
    return out, first
end

function Picker:init()
    self.packs, self.recents, self.top = self.packs or {}, self.recents or {}, self.top or {}
    self.tab, self.page, self.first = 1, 1, 1
    for i, p in ipairs(self.packs) do if p.key == self.start_pack then self.tab = i end end
    self:showTab()

    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = min(floor(sw * 0.94), S(560))
    self.tab_h, self.label_h, self.foot_h = S(56), S(26), S(46)
    self.pad = S(8)
    self.cell_w = (w - 2 * self.pad) / self.COLS
    local fixed = self.tab_h + self.label_h + self.foot_h + self.pad
    self.cell_h = min(floor(self.cell_w), floor((sh - 2 * S(10) - fixed) / self.ROWS))
    local h = fixed + self.ROWS * self.cell_h
    self.face_tab = UIFont.face(17, true)
    self.face_small = UIFont.face(14)
    self.face_text = UIFont.face(17)
    self.dimen = Geom:new{ x = floor((sw - w) / 2), y = floor((sh - h) / 2), w = w, h = h }
    self.dithered = true
    local range = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = range } },
        Hold = { GestureRange:new{ ges = "hold", range = range } },
    }
    for name, ev in pairs(PageSwipe.events(range)) do self.ges_events[name] = ev end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self:prepare()
end

--- Deixa o pacote aberto à vista na fileira.
function Picker:showTab()
    local room = self.STRIP - 3
    if #self.packs > self.STRIP - 1 and self.tab > 0 then
        if self.tab < self.first then self.first = self.tab end
        if self.tab > self.first + room - 1 then self.first = self.tab - room + 1 end
    end
end

--- As figurinhas da aba atual: lista de { pack, item }.
function Picker:list()
    if self.tab == 0 then
        -- Mais usados começa sempre na segunda fileira.
        local all = {}
        for i, e in ipairs(self.recents) do all[i] = e end
        for _i, e in ipairs(self.top) do all[#all + 1] = e end
        return all
    end
    local p = self.packs[self.tab]
    local out = {}
    for i, it in ipairs(p and p.items or {}) do out[i] = { pack = p, item = it } end
    return out
end

function Picker:pages()
    return max(1, math.ceil(#self:list() / (self.COLS * self.ROWS)))
end

--- Guarda uma imagem que não abriu. Todas as da mesma pintura saem num aviso só.
function Picker:noteBad(item, why)
    if not self.on_bad then return end
    if not self.bad then
        self.bad = {}
        UIManager:nextTick(function()
            local list = self.bad
            self.bad = nil
            self.on_bad(list)
        end)
    end
    self.bad[#self.bad + 1] = { item = item, why = why }
end

--- Abre as imagens da página. As que não abrem saem da lista (e são avisadas uma vez só).
function Picker:load()
    if self.shown then return self.shown end
    local size_w, size_h = floor(self.cell_w - S(14)), floor(self:cellH() - S(12))
    local per = self.COLS * self.ROWS
    local shown
    repeat
        local again = false
        self.page = min(self.page, self:pages())
        shown = {}
        local list = self:list()
        for i = 1, per do
            local e = list[(self.page - 1) * per + i]
            if not e then break end
            local img, why = StickerImage.get(e.item, size_w, size_h)
            if img then
                shown[#shown + 1] = { pack = e.pack, item = e.item, img = img }
            else
                self:noteBad(e.item, why)
                Stickers.drop(e.pack, e.item)
                for _i, l in ipairs({ self.recents, self.top }) do
                    for k = #l, 1, -1 do if l[k].item == e.item then table.remove(l, k) end end
                end
                again = true
                break
            end
        end
    until not again
    self.shown = shown
    return shown
end

function Picker:coverSize(c) return floor(c.w - S(8)), floor(self.tab_h - S(14)) end

--- Capa de um pacote; se a imagem não abrir, a primeira que abrir.
function Picker:cover(pack, w, h)
    while pack.cover do
        local img, why = StickerImage.get(pack.cover, w, h)
        if img then return img end
        local it = pack.cover
        Stickers.drop(pack, it)
        self.shown = nil
        self:noteBad(it, why)
    end
end

-- Pintar -----------------------------------------------------------------------------------

local function centered(bb, str, face, x, y, w, h, color)
    local tw = TextWidget:new{ text = str, face = face, max_width = max(1, floor(w) - S(4)) }
    tw.fgcolor = color or Blitbuffer.COLOR_BLACK
    local s = tw:getSize()
    tw:paintTo(bb, floor(x + (w - s.w) / 2), floor(y + (h - s.h) / 2))
    tw:free()
end

function Picker:stripCells()
    local cells
    cells, self.first = Picker.strip(#self.packs, self.first, self.STRIP)
    local cw = (self.dimen.w - 2 * self.pad) / self.STRIP
    for i, c in ipairs(cells) do
        c.x, c.y, c.w, c.h = self.dimen.x + self.pad + (i - 1) * cw, self.dimen.y, cw, self.tab_h
    end
    return cells
end

function Picker:gridCell(i)
    local y0 = self.dimen.y + self.tab_h + self.label_h
    if self.tab == 0 and i > #self.recents then
        -- As fileiras do ☆ são um pouco mais baixas, para caber o título "Mais usados".
        i = i - #self.recents
        local r, c = floor((i - 1) / self.COLS), (i - 1) % self.COLS
        return self.dimen.x + self.pad + c * self.cell_w, y0 + self.label_h + (r + 1) * self:cellH()
    end
    local r, c = floor((i - 1) / self.COLS), (i - 1) % self.COLS
    return self.dimen.x + self.pad + c * self.cell_w, y0 + r * self:cellH()
end

function Picker:cellH()
    if self.tab == 0 then return self.cell_h - math.ceil(self.label_h / self.ROWS) end
    return self.cell_h
end

--- O texto em cima da grade: o nome do pacote, e o da figurinha que está segurada.
function Picker:title()
    local lang = I18n.lang()
    if self.held then
        return Stickers.packName(self.held.pack, lang) .. " › " .. Stickers.itemName(self.held.pack, self.held.item, lang)
    end
    if self.tab == 0 then return I18n.tr("stk_recent") end
    local pack = self.packs[self.tab]
    if not pack then return "" end
    local by = Stickers.credit(pack)
    return Stickers.packName(pack, lang) .. (by and " · " .. (by == "unknown" and I18n.tr("stk_unknown") or I18n.tr("stk_by", by)) or "")
end

function Picker:message(bb, text)
    local d = self.dimen
    local tb = TextBoxWidget:new{ text = text, face = self.face_text, width = d.w - 2 * S(24), alignment = "center" }
    local y0 = d.y + self.tab_h + self.label_h
    local area = self.ROWS * self.cell_h
    tb:paintTo(bb, d.x + S(24), y0 + max(0, floor((area - tb:getSize().h) / 2)))
    tb:free()
end

function Picker:paintTo(bb)
    local d = self.dimen
    local black, gray = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_DARK_GRAY
    local line, r = max(1, S(1)), S(14)
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, Blitbuffer.COLOR_WHITE, r)
    for _i, c in ipairs(self:stripCells()) do
        if c.move then
            centered(bb, c.move < 0 and "‹" or "›", self.face_tab, c.x, c.y, c.w, c.h, c.off and gray or black)
        elseif c.tab == 0 then
            local ssz = S(26)
            local ok, icon = pcall(IconWidget.new, IconWidget, { file = self.star_file, width = ssz, height = ssz, alpha = true })
            if ok and icon then
                icon:paintTo(bb, floor(c.x + (c.w - ssz) / 2), floor(c.y + (c.h - ssz) / 2))
                icon:free()
            end
        else
            local img = self:cover(self.packs[c.tab], self:coverSize(c))
            if img then
                StickerImage.paint(bb, img, floor(c.x + (c.w - img.w) / 2), floor(c.y + (self.tab_h - S(4) - img.h) / 2))
            end
        end
        if c.tab == self.tab then
            local uw = floor(c.w * 0.7)
            bb:paintRect(floor(c.x + (c.w - uw) / 2), d.y + self.tab_h - S(4), uw, S(4), black)
        end
    end
    bb:paintRect(d.x, d.y + self.tab_h, d.w, line, gray)

    local shown = self:load()
    local tw = TextWidget:new{ text = self:title(), face = self.face_small, max_width = d.w - 2 * S(16) }
    tw.fgcolor = self.held and black or Blitbuffer.COLOR_GRAY_6 or gray
    tw:paintTo(bb, d.x + S(16), floor(d.y + self.tab_h + line + (self.label_h - tw:getSize().h) / 2))
    tw:free()
    if self.tab == 0 and #self.top > 0 then
        local lw = TextWidget:new{ text = I18n.tr("emo_top"), face = self.face_small }
        lw.fgcolor = Blitbuffer.COLOR_GRAY_6 or gray
        lw:paintTo(bb, d.x + S(16), floor(d.y + self.tab_h + self.label_h + self:cellH() + (self.label_h - lw:getSize().h) / 2))
        lw:free()
    end
    for i, e in ipairs(shown) do
        local cx, cy = self:gridCell(i)
        StickerImage.paint(bb, e.img, floor(cx + (self.cell_w - e.img.w) / 2), floor(cy + (self:cellH() - e.img.h) / 2))
        if self.held and self.held.item == e.item then
            bb:paintBorder(floor(cx + S(2)), floor(cy + S(1)), floor(self.cell_w - S(4)), floor(self:cellH() - S(2)), max(1, S(2)), black, S(8))
        end
    end
    if #shown == 0 then
        if #self.packs == 0 and self.tab ~= 0 then
            self:message(bb, I18n.tr("stk_none", self.user_dir or ""))
        elseif self.tab == 0 then
            self:message(bb, I18n.tr("stk_recent_empty"))
        end
    end

    -- Rodapé: Fechar, e ‹ 1 / 2 › quando há mais de uma página.
    local fy = d.y + d.h - self.foot_h
    bb:paintRect(d.x, fy, d.w, line, gray)
    local pages = self:pages()
    if pages > 1 then
        local half = floor(d.w / 2)
        local aw = floor(half / 4)
        centered(bb, I18n.tr("close"), self.face_tab, d.x, fy, half, self.foot_h)
        centered(bb, "‹", self.face_tab, d.x + half, fy, aw, self.foot_h, self.page > 1 and black or gray)
        centered(bb, self.page .. " / " .. pages, self.face_tab, d.x + half + aw, fy, half - 2 * aw, self.foot_h)
        centered(bb, "›", self.face_tab, d.x + 2 * half - aw, fy, aw, self.foot_h, self.page < pages and black or gray)
    else
        centered(bb, I18n.tr("close"), self.face_tab, d.x, fy, d.w, self.foot_h)
    end
    bb:paintBorder(d.x, d.y, d.w, d.h, max(1, S(2)), black, r)
end

-- Tocar ------------------------------------------------------------------------------------

--- O que fica em (x, y): { tab } | { move } | { entry } | { page } | { close } | {} | nil (fora).
function Picker:hit(px, py)
    local d = self.dimen
    if px < d.x or px >= d.x + d.w or py < d.y or py >= d.y + d.h then return nil end
    if py < d.y + self.tab_h then
        for _i, c in ipairs(self:stripCells()) do
            if px >= c.x and px < c.x + c.w then return { tab = c.tab, move = not c.off and c.move or nil } end
        end
        return {}
    end
    if py >= d.y + d.h - self.foot_h then
        local pages = self:pages()
        local half = floor(d.w / 2)
        if pages == 1 or px < d.x + half then return { close = true } end
        local aw = floor(half / 4)
        if px < d.x + half + aw then return { page = max(1, self.page - 1) } end
        if px >= d.x + 2 * half - aw then return { page = min(pages, self.page + 1) } end
        return {}
    end
    for i, e in ipairs(self:load()) do
        local cx, cy = self:gridCell(i)
        if px >= cx and px < cx + self.cell_w and py >= cy and py < cy + self:cellH() then return { entry = e } end
    end
    return {}
end

--- Abre as imagens antes de pintar. (Um aviso marcado durante a pintura só apareceria no toque seguinte.)
function Picker:prepare()
    for _i, c in ipairs(self:stripCells()) do
        if c.tab and c.tab > 0 then self:cover(self.packs[c.tab], self:coverSize(c)) end
    end
    self:load()
end

function Picker:refresh()
    self:prepare()
    UIManager:setDirty(self, "ui", self.dimen)
end

function Picker:goPage(page)
    if page ~= self.page and page >= 1 and page <= self:pages() then
        self.page, self.shown, self.held = page, nil, nil
        self:refresh()
    end
end

function Picker:onTap(_arg, ges)
    local h = self:hit(ges.pos.x, ges.pos.y)
    if not h or h.close then
        self:onClose()
    elseif h.move then
        self.first = self.first + h.move * (self.STRIP - 3)
        self:refresh()
    elseif h.tab then
        if h.tab ~= self.tab then
            self.tab, self.page, self.shown, self.held = h.tab, 1, nil, nil
            if h.tab > 0 and self.on_tab then self.on_tab(self.packs[h.tab]) end
            self:refresh()
        end
    elseif h.page then
        self:goPage(h.page)
    elseif h.entry then
        UIManager:close(self, "ui", self.dimen)
        Clean.wipe({ self.dimen })
        if self.on_pick then UIManager:nextTick(function() self.on_pick(h.entry.pack, h.entry.item) end) end
    end
    return true
end

function Picker:onHold(_arg, ges)
    local h = self:hit(ges.pos.x, ges.pos.y)
    if h and h.entry then
        self.held = h.entry
        self:refresh()
    elseif h and h.tab and h.tab > 0 and self.on_pack_info then
        self.on_pack_info(self.packs[h.tab])
    end
    return true
end

--- Deslizar: a página seguinte ou a anterior. No fim de um pacote, continua no pacote vizinho.
function Picker:turn(dir)
    local page, tab = self.page + dir, self.tab + dir
    if page >= 1 and page <= self:pages() then return self:goPage(page) end
    if tab < 0 or tab > #self.packs then return end
    self.tab, self.shown, self.held = tab, nil, nil
    self.page = dir > 0 and 1 or self:pages()
    self:showTab()
    if tab > 0 and self.on_tab then self.on_tab(self.packs[tab]) end
    self:refresh()
end
PageSwipe.attach(Picker)

-- Janela modal: gestos fora dela não chegam no livro.
function Picker:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end

function Picker:onClose()
    UIManager:close(self, "ui", self.dimen)
    Clean.wipe({ self.dimen })
    if self.on_cancel then UIManager:nextTick(self.on_cancel) end
    return true
end

require("konnotation/nightspeed").fastNight(Picker)

return Picker
