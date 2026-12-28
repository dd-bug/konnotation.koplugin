--[[--
A figurinha na página: onde ela fica, pintar, colar, mover e apagar.

A nota diz qual é a figurinha (`[sticker: pacote/nome]`); o lugar fica num campo extra do
destaque, `kn_sticker`:

  size  tamanho em linhas de texto (P = 1, M = 2, G = 3)
  rot   giro em graus
  flip  true = espelhada (a esquerda no lugar da direita), antes do giro
  fade  transparência em %, de 10 em 10 (sem ele, a figurinha é cheia)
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

--- O nome da figurinha escrito numa nota: { key, pack, name }; false se não tem.
-- Cada página virada olha todas as notas do livro: cada texto é lido uma vez só.
function M:stickerRef(note)
    self._sticker_notes = self._sticker_notes or {}
    local ref = self._sticker_notes[note]
    if ref == nil then
        local at, _to, pack, name = Stickers.parse(note)
        ref = at and { key = (pack or "") .. "/" .. name, pack = pack, name = name } or false
        self._sticker_notes[note] = ref
    end
    return ref
end

--- A figurinha de uma nota: { pack, name, item = imagem ou nil }; nil se a nota não tem.
function M:stickerOf(note)
    if type(note) ~= "string" or not note:find("[", 1, true) then return nil end
    local ref = self:stickerRef(note)
    if not ref then return nil end
    local packs = self:stickerPacks()
    local found = self._sticker_refs[ref.key]
    if not found then
        local _p, item = Stickers.find(packs, ref.pack, ref.name)
        found = { pack = ref.pack, name = ref.name, item = item }
        self._sticker_refs[ref.key] = found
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
    local img = st.item and StickerImage.get(st.item, nil, h, k.rot or 0, k.fade, k.flip)
    local limit
    -- Enquanto a pessoa move ou muda o tamanho, ela aparece inteira; a margem se resolve no fim.
    local where = k.side or "right"
    local mode = self:stickerSides()[where]
    if mode == "ask" or (mode == "room" and not self:stickerRoomOpen(where)) then
        mode = G_reader_settings:nilOrTrue(Margin.KEY_FIT) and "shrink" or "none" -- ainda sem resposta
    end
    if img and side and mode ~= "none" and self._sticker_free ~= item then
        local small, x, limited = Margin.fit(size, img.w / h, lh, side[1], side[2], cx, S(2))
        if mode ~= "shrink" and limited then small, x, limited = size, (side[1] + side[2]) / 2, false end
        cx = x
        if limited then
            limit = small
            h = max(6, floor(small * lh))
            img = StickerImage.get(st.item, nil, h, k.rot or 0, k.fade, k.flip)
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
    return { rect = { x = x, y = y, w = w, h = h }, img = img, size = size, fade = k.fade or 0, limit = limit, line = lh, missing = not img and st.name or nil }
end

--- Largura da figurinha no tamanho escolhido, na tela (nil se a imagem faltar).
function M:stickerWidth(item)
    local st = self:stickerOf(item.note)
    local k = type(item.kn_sticker) == "table" and item.kn_sticker or {}
    local h = max(6, floor((k.size or self:stickerStartSize()) * self:stickerLine() + 0.5))
    local img = st and st.item and StickerImage.get(st.item, nil, h, k.rot or 0, k.fade, k.flip)
    return img and img.w
end

--- A figurinha do destaque em outro tamanho, com o meio em (x, y): a miniatura da pergunta da margem.
function M:paintStickerSample(bb, item, x, y, h)
    local st, k = self:stickerOf(item.note), type(item.kn_sticker) == "table" and item.kn_sticker or {}
    local img = st and st.item and StickerImage.get(st.item, nil, h, k.rot or 0, k.fade, k.flip)
    if img then return StickerImage.paint(bb, img, floor(x - img.w / 2), floor(y - img.h / 2)) end
    bb:paintBorder(floor(x - h / 2), floor(y - h / 2), h, h, max(1, S(2)), Blitbuffer.COLOR_BLACK, S(4))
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
        if a.drawer and a.note and a ~= self._sticker_lifted then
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

--- Guarda o lugar da figurinha no destaque (mantém tamanho, giro e transparência).
-- free: a pessoa ainda está movendo, então ela não se prende à margem.
function M:setStickerSpot(item, x, y, free)
    local ui, old = self.ui, type(item.kn_sticker) == "table" and item.kn_sticker or {}
    local k = { size = old.size or self:stickerStartSize(), rot = old.rot, flip = old.flip, fade = old.fade }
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
            if x0 and not free then
                -- Mais larga que a margem, o meio dela nunca chega lá: vale se cobrir quase toda a margem.
                local half = (self:stickerWidth(item) or 0) / 2
                local function over(a, b)
                    return b > a and 2 * half > b - a and min(x + half, b) - max(x - half, a) >= 0.8 * (b - a)
                end
                if x < x1 then k.side, k.mx = "left", (x - x0) / (x1 - x0)
                elseif x > x2 then k.side, k.mx = "right", (x - x2) / (x3 - x2)
                elseif over(x0, x1) then k.side, k.mx = "left", 0.5
                elseif over(x2, x3) then k.side, k.mx = "right", 0.5 end
            end
        end
    end
    item.kn_sticker = k
end

--- Escolheu a figurinha para um destaque que ainda não tem: ela já aparece, pronta para ir ao lugar.
function M:placeNewSticker(h, item, pack, image)
    if not self.ui.document then return end -- o livro fechou enquanto a página era pintada: o destaque fica como estava
    local was = { note = item.note, spot = item.kn_sticker, fresh = true }
    item.note = Stickers.withToken(item.note, Stickers.token(Stickers.ref(pack, image)))
    item.kn_sticker = nil
    self:openStickerEditor(h, item, was)
end

--- Botão Figurinha do painel, num destaque que já tem uma: vai até ela e abre o cartão.
function M:editSticker(h, item)
    if not self.ui.document then return end
    local k = type(item.kn_sticker) == "table" and item.kn_sticker or {}
    if self:stickerShape(item) then return self:openStickerEditor(h, item) end
    local ui = self.ui
    if ui.link then pcall(ui.link.addCurrentLocationToStack, ui.link) end -- dá pra voltar
    local target = k.pos0
    if ui.rolling and not (target and ui.document:isXPointerInDocument(target)) then target = item.pos0 end
    if ui.rolling then ui:handleEvent(Event:new("GotoXPointer", target))
    else ui:handleEvent(Event:new("GotoPage", k.page or item.pos0.page)) end
    -- Espera a página nova ser pintada: é ela que diz onde estão o trecho e a figurinha.
    UIManager:scheduleIn(0.1, function() self:openStickerEditor(h, item) end)
end

--- O livro está sendo guardado com o cartão aberto (o aparelho dormiu, o livro fechou): vai para o arquivo só o que
-- já tinha o Pronto. O que a pessoa está mexendo volta logo depois, se o livro continuar aberto.
function M:shelveSticker()
    local d = self._sticker_draft
    if not d then return end
    local item, was = d.item, d.was
    local note, spot = item.note, item.kn_sticker
    item.note, item.kn_sticker = was.note, was.spot
    UIManager:nextTick(function()
        if self._sticker_draft == d then item.note, item.kn_sticker = note, spot end
    end)
end

--- O cartão de colar e editar. Nada é gravado até o Pronto; Cancelar devolve tudo.
-- @param was  como o destaque estava antes: { note, spot, fresh }; nil = como está agora
function M:openStickerEditor(h, item, was)
    if not self.ui.document then return end
    was = was or { note = item.note, spot = item.kn_sticker and require("util").tableDeepCopy(item.kn_sticker) }
    local function restore()
        self._sticker_free, self._sticker_draft = nil, nil
        item.note, item.kn_sticker = was.note, was.spot
    end
    if not self:stickerShape(item) then
        restore()
        return logger.warn(TAG, "figurinha: o trecho ou o lugar dela não está nesta página")
    end
    local function repaint() UIManager:setDirty("all", "ui") end
    local function field()
        if type(item.kn_sticker) ~= "table" then
            -- Ainda sem lugar guardado: vale o de agora, ao lado do trecho.
            local r = self:stickerShape(item).rect
            self:setStickerSpot(item, r.x + r.w / 2, r.y + r.h / 2)
        end
        return item.kn_sticker
    end
    -- Inteira enquanto a pessoa mexe; só continua encolhida a que já está na margem de "Diminuir".
    local function free()
        local k = type(item.kn_sticker) == "table" and item.kn_sticker or nil
        local small = k and k.side and self:stickerSides()[k.side] == "shrink"
        self._sticker_free = not small and item or nil
    end
    free()
    self._sticker_draft = { item = item, was = was }
    UIManager:show(require("konnotation/stickerui").Editor:new{
        icon_dir = self.path .. "/icons/",
        excerpt = self:stickerExcerpt(item),
        fresh = was.fresh,
        get_state = function() return self:stickerShape(item) end,
        on_spot = function(x, y)
            self:setStickerSpot(item, x, y, true)
            was.moved, was.changed = true, true
            free()
        end,
        on_lift = function(on) self._sticker_lifted = on and item or nil end,
        on_change = function(what, value)
            local k = field()
            if what == "size" then k.size = value
            elseif what == "fade" then k.fade = value > 0 and value or nil
            elseif what == "straight" then k.rot = nil
            elseif what == "flip_side" or what == "flip_down" then Stickers.flip(k, what == "flip_down")
            else k.rot = ((k.rot or 0) + (what == "turn_left" and -1 or 1) * Stickers.TURN) % 360 end
            was.changed = true
            free()
        end,
        on_swap = function()
            local function again() self:openStickerEditor(h, item, was) end
            self:pickSticker(function(pack, image)
                item.note = Stickers.withToken(item.note, Stickers.token(Stickers.ref(pack, image)))
                again()
            end, again)
        end,
        on_delete = function()
            restore()
            self:setNote(h, item, Stickers.withoutToken(item.note))
        end,
        on_done = function()
            if was.moved or type(item.kn_sticker) ~= "table" then
                local r = self:stickerShape(item).rect
                self:setStickerSpot(item, r.x + r.w / 2, r.y + r.h / 2)
            end
            self._sticker_free, self._sticker_draft = nil, nil
            local note = item.note
            if note ~= was.note then
                item.note = was.note -- setNote compara a nota de antes com a nova
                self:setNote(h, item, note)
            elseif was.changed then self:itemChanged(item)
            else return repaint() end
            self:settleStickerMargin(item, repaint)
        end,
        on_cancel = function()
            restore()
            repaint()
        end,
    })
    repaint()
end

return M
