--[[--
A figurinha na página: onde ela fica, pintar, colar, mover e apagar.

A nota diz qual é a figurinha (`[figurinha: pacote/nome]`); o lugar fica num campo extra do
destaque, `kn_sticker`:

  size  tamanho em linhas de texto (P = 1, M = 2, G = 3)
  rot   giro em graus
  pos0, pos1, dx, dy   a palavra mais próxima e a distância até o centro da figurinha, em linhas
  side, mx             colada na margem: "left" ou "right", e o ponto na largura da margem (0 a 1)
  page, x, y, lh       em PDF: o ponto da página e a altura de uma linha

Sem esse campo, a figurinha aparece ao lado do trecho.

Methods for the plugin object: sticker position, painting and editing on the page.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Event = require("ui/event")
local IconWidget = require("ui/widget/iconwidget")
local Screen = require("device").screen
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local I18n = require("konnotation/i18n")
local StickerImage = require("konnotation/stickerimage")
local Margin = require("konnotation/stickermargin")
local Stickers = require("konnotation/stickers")
local UIFont = require("konnotation/uifont")

local TAG = "KOnnotation:"
local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local M = {}

-- Achar a imagem -----------------------------------------------------------------------------

--- Os pacotes lidos (guardados até a janela de figurinhas abrir de novo).
function M:stickerPacks(reload)
    if reload or not self._sticker_packs then
        self._sticker_packs, self._sticker_warnings = Stickers.scan(self:stickerDirs())
        self._sticker_refs = {}
    end
    return self._sticker_packs, self._sticker_warnings
end

--- A figurinha de uma nota: { pack, name, item = imagem ou nil }; nil se a nota não tem.
function M:stickerOf(note)
    if type(note) ~= "string" or not note:find("[", 1, true) then return nil end
    local a, _b, pack, name = Stickers.parse(note)
    if not a then return nil end
    local packs = self:stickerPacks()
    local key = (pack or "") .. "/" .. name
    local found = self._sticker_refs[key]
    if not found then
        local _p, item = Stickers.find(packs, pack, name)
        found = { pack = pack, name = name, item = item }
        self._sticker_refs[key] = found
    end
    return found
end

-- Onde ela fica ------------------------------------------------------------------------------

--- Altura de uma linha de texto do livro, na tela.
function M:stickerLine()
    local doc = self.ui.document
    local size = doc:getFontSize()
    local space = doc.configurable and tonumber(doc.configurable.line_spacing) or 100
    return max(8, size * 1.36 * space / 100)
end

--- As duas margens laterais na tela, da página onde está o ponto x: esquerda (x0, x1) e
-- direita (x2, x3). nil em PDF. Com duas páginas lado a lado, cada metade tem as suas.
local function side_margins(ui, x)
    if not ui.rolling then return nil end
    local doc = ui.document
    local m = doc:getPageMargins()
    if type(m) ~= "table" then return nil end
    local sw = Screen:getWidth()
    local x0, x3 = 0, sw
    if doc.getVisiblePageCount and doc:getVisiblePageCount() > 1 then
        if x and x >= sw / 2 then x0 = floor(sw / 2) else x3 = floor(sw / 2) end
    end
    return x0, x0 + (m.left or 0), x3 - (m.right or 0), x3
end

local function is_reflow(ui)
    local c = ui.paging and ui.document.configurable
    return c and c.text_wrap == 1
end

--- As linhas do trecho na tela (vazio se ele está em outra página).
function M:stickerExcerpt(item)
    local view, out = self.ui.view, {}
    local index
    for i, a in ipairs(self.ui.annotation.annotations) do if a == item then index = i break end end
    local page = self.ui.paging and view.state and view.state.page
    for _i, vb in ipairs(view.highlight.visible_boxes or {}) do
        if vb.index == index and vb.rect then
            local r = page and view:pageToScreenTransform(page, vb.rect) or vb.rect
            if r then out[#out + 1] = r end
        end
    end
    return out
end

local function word_box(doc, pos0, pos1)
    local boxes = doc:getScreenBoxesFromPositions(pos0, pos1, true)
    return boxes and boxes[1]
end

--- Centro da figurinha na tela, a altura da linha e, se está na margem, onde ela começa e acaba:
-- cx, cy, lh, { x0, x1 }. nil se não está nesta página.
function M:stickerSpot(item)
    local ui, k = self.ui, item.kn_sticker
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    if type(k) == "table" then
        if ui.rolling and k.pos0 then
            local doc = ui.document
            if doc:isXPointerInDocument(k.pos0) then
                if not doc:isXPointerInCurrentPage(k.pos0) then return nil end
                local b = word_box(doc, k.pos0, k.pos1 or k.pos0)
                if not b then return nil end
                local lh = self:stickerLine()
                local cx = b.x + b.w / 2 + (k.dx or 0) * lh
                -- Colada na margem: fica sempre na mesma margem, na altura da linha da palavra.
                local side
                if k.side then
                    local x0, x1, x2, x3 = side_margins(ui, b.x + b.w / 2)
                    if k.side == "right" then x0, x1 = x2, x3 end
                    if x0 and x1 > x0 then
                        cx = x0 + (x1 - x0) * k.mx
                        side = { x0, x1 }
                    end
                end
                local cy = b.y + b.h / 2 + (k.dy or 0) * lh
                if ui.view.view_mode == "scroll" and (cy < 0 or cy > sh) then return nil end
                return cx, cy, lh, side
            end
        elseif ui.paging and k.page and not is_reflow(ui) then
            local here = false
            for _i, p in ipairs(ui.view:getCurrentPageList()) do if p == k.page then here = true end end
            if not here then return nil end
            local r = ui.view:pageToScreenTransform(k.page, { x = k.x, y = k.y, w = k.lh, h = k.lh })
            if not r then return nil end
            return r.x, r.y, max(8, r.h)
        end
    end
    -- Sem lugar guardado: ao lado do trecho, na margem direita.
    local boxes = self:stickerExcerpt(item)
    local b = boxes[1]
    if not b then return nil end
    local lh = ui.rolling and self:stickerLine() or max(8, b.h)
    local _x0, _x1, x2, x3 = side_margins(ui, b.x)
    local side = x2 and x3 > x2 and { x2, x3 } or nil -- encolhe para caber, como as coladas na margem
    return (x3 or sw) - max(side and x3 - x2 or 0, lh) / 2, b.y + b.h / 2, lh, side
end

-- Imagem ausente: o ícone e o nome num quadrinho.
local function missing_size(name, h)
    h = max(S(24), min(h, S(40)))
    local tw = TextWidget:new{ text = Stickers.pretty(name), face = UIFont.face(14), max_width = S(120) }
    local w = h + tw:getSize().w + S(8)
    tw:free()
    return w, h
end

--- A figurinha reta, na altura h, para as notas (o tamanho e o giro valem só para a página).
function M:stickerFigure(st, h, max_w)
    local img = st.item and StickerImage.get(st.item, max_w, h)
    local w
    if img then w, h = img.w, img.h else w, h = missing_size(st.name, h) end
    return { rect = { x = 0, y = 0, w = w, h = h }, img = img, missing = not img and st.name or nil }
end

--- O que pintar: { rect, img } ou { rect, missing = nome }. nil se não é nesta página.
function M:stickerShape(item)
    local st = self:stickerOf(item.note)
    if not st then return nil end
    local cx, cy, lh, side = self:stickerSpot(item)
    if not cx then return nil end
    local k = type(item.kn_sticker) == "table" and item.kn_sticker or {}
    local size = k.size or self:stickerStartSize()
    local h = max(6, floor(size * lh + 0.5))
    local img = st.item and StickerImage.get(st.item, nil, h, k.rot or 0)
    local limit
    if img and side and G_reader_settings:nilOrTrue(Margin.KEY_FIT) then
        local small, x, limited = Margin.fit(size, img.w / h, lh, side[1], side[2], cx, S(2))
        cx = x
        if limited then
            limit = small
            h = max(6, floor(small * lh))
            img = StickerImage.get(st.item, nil, h, k.rot or 0)
        end
    end
    local w
    if img then w, h = img.w, img.h
    else
        w, h = missing_size(st.name, h)
    end
    -- Nunca sai da tela.
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local x = floor(max(0, min(sw - w, cx - w / 2)))
    local y = floor(max(0, min(sh - h, cy - h / 2)))
    return { rect = { x = x, y = y, w = w, h = h }, img = img, size = size, limit = limit, line = lh, missing = not img and st.name or nil }
end

function M:paintSticker(bb, shape)
    local r = shape.rect
    if shape.img then return StickerImage.paint(bb, shape.img, r.x, r.y) end
    bb:paintRoundedRect(r.x, r.y, r.w, r.h, Blitbuffer.COLOR_WHITE, S(5))
    bb:paintBorder(r.x, r.y, r.w, r.h, max(1, S(1)), Blitbuffer.COLOR_DARK_GRAY, S(5))
    local isz = r.h - S(8)
    local icon = IconWidget:new{ file = self:iconFor("sticker").file, width = isz, height = isz, alpha = true }
    icon:paintTo(bb, r.x + S(4), r.y + S(4))
    icon:free()
    local tw = TextWidget:new{ text = Stickers.pretty(shape.missing), face = UIFont.face(14), max_width = S(120) }
    tw:paintTo(bb, r.x + r.h, r.y + floor((r.h - tw:getSize().h) / 2))
    tw:free()
end

--- Pinta as figurinhas desta página. Devolve true se pintou alguma (a tela usa o modo de imagem).
function M:paintStickers(bb)
    local anns = self.ui.annotation and self.ui.annotation.annotations or {}
    local any = false
    for _i, a in ipairs(anns) do
        if a.drawer and a.note then
            local shape = self:stickerShape(a)
            if shape then
                self:paintSticker(bb, shape)
                any = true
            end
        end
    end
    return any
end

-- Colar ----------------------------------------------------------------------------------------

--- A palavra mais próxima de (x, y): pos0, pos1 e a caixa dela na tela.
-- Primeiro na mesma linha, depois nas vizinhas: assim, se a letra mudar de tamanho, a figurinha
-- continua ao lado da linha onde foi colada.
function M:nearestWord(x, y)
    local doc = self.ui.document
    local sw, sh, lh = Screen:getWidth(), Screen:getHeight(), self:stickerLine()
    local _x0, left, right = side_margins(self.ui, x)
    left, right = left or 0, right or sw
    local x0 = max(left + 2, min(right - 2, x))
    local function at(px, py)
        if px <= left or px >= right or py < 0 or py >= sh then return nil end
        local ok, w = pcall(doc.getWordFromPosition, doc, { x = px, y = py }, true)
        if not ok or not w or not w.word or not w.pos0 or not w.pos1 then return nil end
        local b = word_box(doc, w.pos0, w.pos1)
        if b and math.abs(b.y + b.h / 2 - py) <= lh then return w.pos0, w.pos1, b end
    end
    for step = 0, 16 do
        for _i, dir in ipairs(step == 0 and { 1 } or { 1, -1 }) do
            for dx = 0, sw, lh do
                for _j, px in ipairs(dx == 0 and { x0 } or { x0 - dx, x0 + dx }) do
                    local p0, p1, b = at(px, y + dir * step * lh / 2)
                    if p0 then return p0, p1, b end
                end
            end
        end
    end
    if doc.getNearestWordAndBoxFromPosition then
        local ok, w = pcall(doc.getNearestWordAndBoxFromPosition, doc, { x = x, y = y })
        if ok and w and w.pos0 and w.pos1 then
            local b = word_box(doc, w.pos0, w.pos1)
            if b then return w.pos0, w.pos1, b end
        end
    end
end

--- Guarda o lugar tocado no destaque (mantém tamanho e giro).
function M:setStickerSpot(item, x, y)
    local ui, old = self.ui, type(item.kn_sticker) == "table" and item.kn_sticker or {}
    local k = { size = old.size or self:stickerStartSize(), rot = old.rot }
    if ui.paging then
        local p = ui.view:screenToPageTransform({ x = x, y = y })
        if p and p.page and not is_reflow(ui) then
            k.page, k.x, k.y = p.page, p.x, p.y
            local b = item.pboxes and item.pboxes[1]
            k.lh = old.lh or (b and b.h) or 14
        end
    else
        local pos0, pos1, b = self:nearestWord(x, y)
        if not pos0 then -- página sem texto: fica presa ao começo do trecho
            pos0, pos1 = item.pos0, item.pos1
            b = self:stickerExcerpt(item)[1]
        end
        if b then
            local lh = self:stickerLine()
            k.pos0, k.pos1 = pos0, pos1
            k.dx, k.dy = (x - b.x - b.w / 2) / lh, (y - b.y - b.h / 2) / lh
            local x0, x1, x2, x3 = side_margins(ui, x)
            if x0 and x < x1 then k.side, k.mx = "left", (x - x0) / (x1 - x0)
            elseif x0 and x > x2 then k.side, k.mx = "right", (x - x2) / (x3 - x2) end
        end
    end
    item.kn_sticker = k
end

--- O modo de colar. on_place(x, y) com o ponto tocado.
function M:askStickerSpot(item, image, text, on_place, on_cancel)
    local Place = require("konnotation/stickerui").Place
    UIManager:show(Place:new{
        item = image,
        text = text,
        excerpt = self:stickerExcerpt(item),
        on_place = on_place,
        on_cancel = on_cancel,
    })
    UIManager:setDirty("all", "ui")
end

--- Escolheu a figurinha para um destaque que ainda não tem: colar. O balãozinho só abre depois,
-- quando a pessoa for editar (pedido de dd-bug).
function M:placeNewSticker(h, item, pack, image)
    self:askStickerSpot(item, image, I18n.tr("stk_tap_place"), function(x, y)
        self:setStickerSpot(item, x, y)
        self:setNote(h, item, Stickers.withToken(item.note, Stickers.token(Stickers.ref(pack, image), I18n.lang())))
    end)
end

--- Botão Figurinha do painel, num destaque que já tem uma: vai até ela e abre o balãozinho.
function M:editSticker(h, item)
    local k = type(item.kn_sticker) == "table" and item.kn_sticker or {}
    if self:stickerShape(item) then return self:openStickerBubble(h, item) end
    local ui = self.ui
    if ui.link then pcall(ui.link.addCurrentLocationToStack, ui.link) end -- dá pra voltar
    local target = k.pos0
    if ui.rolling and not (target and ui.document:isXPointerInDocument(target)) then target = item.pos0 end
    if ui.rolling then ui:handleEvent(Event:new("GotoXPointer", target))
    else ui:handleEvent(Event:new("GotoPage", k.page or item.pos0.page)) end
    -- Espera a página nova ser pintada: é ela que diz onde estão o trecho e a figurinha.
    UIManager:scheduleIn(0.1, function() self:openStickerBubble(h, item) end)
end

function M:openStickerBubble(h, item)
    if not self:stickerShape(item) then
        logger.warn(TAG, "figurinha: não achei o lugar dela nesta página")
        return
    end
    local Bubble = require("konnotation/stickerui").Bubble
    local function field()
        if type(item.kn_sticker) ~= "table" then
            -- O lugar tinha se perdido: guarda o de agora, ao lado do trecho.
            local r = self:stickerShape(item).rect
            self:setStickerSpot(item, r.x + r.w / 2, r.y + r.h / 2)
        end
        return item.kn_sticker
    end
    local bubble = Bubble:new{
        icon_dir = self.path .. "/icons/",
        get_state = function()
            local shape = self:stickerShape(item)
            return shape and { rect = shape.rect, size = shape.size, limit = shape.limit, line = shape.line,
                excerpt = self:stickerExcerpt(item) }
        end,
        on_action = function(act, value)
            if act == "size" then
                field().size = value
            elseif act == "turn_left" or act == "turn_right" then
                local k = field()
                k.rot = ((k.rot or 0) + (act == "turn_left" and -1 or 1) * Stickers.TURN) % 360
            elseif act == "straight" then
                field().rot = nil
            elseif act == "move" then
                local st = self:stickerOf(item.note)
                self:askStickerSpot(item, st and st.item, I18n.tr("stk_tap_move"), function(x, y)
                    self:setStickerSpot(item, x, y)
                    UIManager:setDirty(h.dialog, "ui")
                    UIManager:nextTick(function() self:openStickerBubble(h, item) end)
                end, function() self:openStickerBubble(h, item) end)
            elseif act == "swap" then
                self:pickSticker(function(pack, image)
                    self:setNote(h, item, Stickers.withToken(item.note, Stickers.token(Stickers.ref(pack, image), I18n.lang())))
                    UIManager:nextTick(function() self:openStickerBubble(h, item) end)
                end)
            elseif act == "delete" then
                self:setNote(h, item, Stickers.withoutToken(item.note))
            end
        end,
    }
    UIManager:show(bubble, "ui", bubble:region())
end

return M
