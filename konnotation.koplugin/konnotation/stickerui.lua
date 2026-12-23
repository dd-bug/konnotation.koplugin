--[[--
As telas de pôr a figurinha na página:

  - Place:  o modo de colar. A página clareia, aparecem quatro cantos e um cartão, e o próximo
            toque diz o lugar.
  - Bubble: o balãozinho ao lado da figurinha: − P M G + e Mover, girar pra esquerda, girar
            pra direita, Trocar, Apagar. Só abre para editar.
  - Ask:    a pergunta "Abrir espaço para as figurinhas?".

Nenhuma delas cobre o trecho dono da figurinha (pedido de dd-bug).

Paste mode and the small editing bubble for stickers on the page.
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

local I18n = require("konnotation/i18n")
local StickerImage = require("konnotation/stickerimage")
local Stickers = require("konnotation/stickers")
local UIFont = require("konnotation/uifont")

local floor, max = math.floor, math.max
local function S(v) return Screen:scaleBySize(v) end

local function centered(bb, str, face, x, y, w, h, color)
    local tw = TextWidget:new{ text = str, face = face, max_width = max(1, floor(w) - S(4)) }
    tw.fgcolor = color or Blitbuffer.COLOR_BLACK
    local s = tw:getSize()
    tw:paintTo(bb, floor(x + (w - s.w) / 2), floor(y + (h - s.h) / 2))
    tw:free()
end

local function full_screen_events(self, hold)
    local range = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = range } } }
    if hold then self.ges_events.Hold = { GestureRange:new{ ges = "hold", range = range } } end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
end

-- Modo de colar ----------------------------------------------------------------------------

local Place = InputContainer:extend{
    name = "konnotation_stickerplace",
    item = nil,      -- a imagem (de stickers.lua); nil se ela faltar
    text = nil,      -- "Toque onde quer colar"
    excerpt = nil,   -- retângulos do trecho dono, na tela
    on_place = nil,  -- on_place(x, y)
    on_cancel = nil,
}

function Place:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.dithered = true
    self.face = UIFont.face(18, true)
    self.face_cancel = UIFont.face(16)
    local w, h = sw - 2 * S(26), S(60)
    self.card = { x = floor((sw - w) / 2), w = w, h = h }
    local tw = TextWidget:new{ text = I18n.tr("cancel"), face = self.face_cancel }
    self.cancel_w = tw:getSize().w + 2 * S(16)
    tw:free()
    self.spots = Stickers.cardSpots(self.card.x, w, h, self.excerpt or {}, sh, S(20))
    self.spot = 1
    full_screen_events(self)
end

function Place:paintTo(bb)
    local sw, sh = self.dimen.w, self.dimen.h
    local black = Blitbuffer.COLOR_BLACK
    bb:lightenRect(0, 0, sw, sh, 0.45)
    -- Quatro cantos, como a mira de uma câmera.
    local m, l, t = S(6), S(30), S(4)
    for _i, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
        local x = c[1] == 0 and m or sw - m
        local y = c[2] == 0 and m or sh - m
        bb:paintRect(c[1] == 0 and x or x - l, c[2] == 0 and y or y - t, l, t, black)
        bb:paintRect(c[1] == 0 and x or x - t, c[2] == 0 and y or y - l, t, l, black)
    end
    local c = self.card
    c.y = self.spots[self.spot]
    bb:paintRoundedRect(c.x, c.y, c.w, c.h, Blitbuffer.COLOR_WHITE, S(12))
    bb:paintBorder(c.x, c.y, c.w, c.h, max(1, S(2)), black, S(12))
    local img = self.item and StickerImage.get(self.item, S(48), S(46))
    if img then StickerImage.paint(bb, img, c.x + S(12) + floor((S(48) - img.w) / 2), c.y + floor((c.h - img.h) / 2)) end
    local tx = c.x + S(12) + S(48) + S(12)
    local tw = TextWidget:new{ text = self.text, face = self.face, max_width = c.x + c.w - self.cancel_w - S(8) - tx }
    tw:paintTo(bb, tx, c.y + floor((c.h - tw:getSize().h) / 2))
    tw:free()
    bb:paintRect(c.x + c.w - self.cancel_w, c.y + S(12), max(1, S(1)), c.h - 2 * S(12), Blitbuffer.COLOR_DARK_GRAY)
    centered(bb, I18n.tr("cancel"), self.face_cancel, c.x + c.w - self.cancel_w, c.y, self.cancel_w, c.h)
end

function Place:finish(fn, ...)
    local args = { ... }
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    if fn then UIManager:nextTick(function() fn(unpack(args)) end) end
end

function Place:onTap(_arg, ges)
    local px, py, c = ges.pos.x, ges.pos.y, self.card
    if px >= c.x and px < c.x + c.w and py >= c.y and py < c.y + c.h then
        if px >= c.x + c.w - self.cancel_w then
            self:finish(self.on_cancel)
        elseif #self.spots > 1 then
            -- O cartão vai para o outro lugar livre, para dar para colar embaixo dele.
            self.spot = self.spot % #self.spots + 1
            UIManager:setDirty("all", "ui") -- a página toda, senão ela clarearia duas vezes
        end
        return true
    end
    self:finish(self.on_place, px, py)
    return true
end

function Place:onClose()
    self:finish(self.on_cancel)
    return true
end

function Place:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end

-- Balãozinho -------------------------------------------------------------------------------

local Bubble = InputContainer:extend{
    name = "konnotation_stickerbubble",
    icon_dir = nil,
    get_state = nil, -- devolve { rect = figurinha na tela, excerpt = {...}, size = em linhas,
                     -- line = altura de uma linha }
    on_action = nil, -- on_action("size", valor) | "move" | "turn_left" | "turn_right" | "straight" | "swap" | "delete"
}

local SIZES = { stk_p = 1, stk_m = 2, stk_g = 3 }
local ROWS = {
    { "minus", "stk_p", "stk_m", "stk_g", "plus" },
    { "stk_move", "turn_left", "turn_right", "stk_swap", "stk_delete" },
}
-- Encolhida para caber na margem: aparece "Auto", e o tamanho guardado ganha só um contorno.
local AUTO_ROW = { "minus", "stk_p", "stk_m", "stk_g", "plus", "stk_auto" }
local ICONS = { turn_left = "ui-arrow-counter-clockwise.svg", turn_right = "ui-arrow-clockwise.svg" }

function Bubble:rows()
    return { self.state.limit and AUTO_ROW or ROWS[1], ROWS[2] }
end

function Bubble:init()
    self.face = UIFont.face(16)
    self.face_bold = UIFont.face(17, true)
    self.row_h, self.pad = S(44), S(6)
    -- Largo o bastante para o maior dos botões de baixo.
    local cell = S(68)
    for _i, key in ipairs({ "stk_move", "stk_swap", "stk_delete" }) do
        local tw = TextWidget:new{ text = I18n.tr(key), face = self.face }
        cell = max(cell, tw:getSize().w + 2 * S(10))
        tw:free()
    end
    self.w = math.min(5 * cell, Screen:getWidth() - 2 * S(6))
    self.h = 2 * self.row_h
    self.dithered = true
    self:update()
    full_screen_events(self, true)
end

--- Lê de novo onde está a figurinha; o balãozinho só muda de lugar se passar a cobrir algo.
function Bubble:update()
    local st = self.get_state()
    if not st then return false end
    self.state = st
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local x, y
    if self.dimen then x, y = Stickers.placeBubble(self.w, self.h, st.rect, st.excerpt or {}, sw, sh, self.pad, self.dimen) end
    if not x or x ~= self.dimen.x or y ~= self.dimen.y then
        -- Já deixa espaço para ela crescer e girar: assim os botões não fogem do dedo.
        x, y = Stickers.placeBubble(self.w, self.h, Stickers.reserve(st.rect, st.size, st.line), st.excerpt or {}, sw, sh, self.pad)
    end
    self.dimen = Geom:new{ x = x, y = y, w = self.w, h = self.h }
    return true
end

--- A parte da tela que muda: o balãozinho e a figurinha com o contorno.
function Bubble:region()
    local r, p = self.state.rect, S(6)
    local g = Geom:new{ x = max(0, floor(r.x - p)), y = max(0, floor(r.y - p)), w = r.w + 2 * p, h = r.h + 2 * p }
    return g:combine(self.dimen)
end

function Bubble:paintTo(bb)
    local d, r = self.dimen, self.state.rect
    local black, gray, white = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_DARK_GRAY, Blitbuffer.COLOR_WHITE
    local p, line = S(3), max(1, S(1))
    -- Encostada na borda da tela, o contorno continua inteiro.
    local ox, oy = max(0, floor(r.x - p)), max(0, floor(r.y - p))
    bb:paintBorder(ox, oy, math.min(Screen:getWidth(), r.x + r.w + p) - ox,
        math.min(Screen:getHeight(), r.y + r.h + p) - oy, line, black, S(4))
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, white, S(10))
    for i, keys in ipairs(self:rows()) do
        local y, cw = d.y + (i - 1) * self.row_h, d.w / #keys
        for j, key in ipairs(keys) do
            local x = d.x + (j - 1) * cw
            local label, face, color = nil, self.face, black
            if key == "minus" then
                label, face = "−", self.face_bold
                if self.state.size <= Stickers.MIN_SIZE then color = gray end
            elseif key == "plus" then
                label, face = "+", self.face_bold
                if self.state.size >= Stickers.MAX_SIZE then color = gray end
            elseif ICONS[key] then
                local sz = S(24)
                local icon = IconWidget:new{ file = self.icon_dir .. ICONS[key], width = sz, height = sz, alpha = true }
                icon:paintTo(bb, floor(x + (cw - sz) / 2), floor(y + (self.row_h - sz) / 2))
                icon:free()
            else
                label = I18n.tr(key)
                local limit = self.state.limit
                if limit and SIZES[key] == self.state.size then
                    bb:paintBorder(floor(x + S(5)), y + S(6), floor(cw - S(10)), self.row_h - S(12), line, gray, S(6))
                elseif key == "stk_auto" or (not limit and SIZES[key] == self.state.size) then
                    -- Só fica marcado quando o tamanho é exatamente o do botão.
                    bb:paintRoundedRect(floor(x + S(5)), y + S(6), floor(cw - S(10)), self.row_h - S(12), black, S(6))
                    color, face = white, self.face_bold
                end
            end
            if label then centered(bb, label, face, x, y, cw, self.row_h, color) end
            if j > 1 then bb:paintRect(floor(x), y + S(12), line, self.row_h - S(24), gray) end
        end
    end
    bb:paintRect(d.x + S(8), d.y + self.row_h, d.w - 2 * S(8), line, gray)
    bb:paintBorder(d.x, d.y, d.w, d.h, max(1, S(2)), black, S(10))
end

function Bubble:hit(px, py)
    local d = self.dimen
    if px < d.x or px >= d.x + d.w or py < d.y or py >= d.y + d.h then return nil end
    local keys = self:rows()[py < d.y + self.row_h and 1 or 2]
    return keys[math.min(#keys, floor((px - d.x) / (d.w / #keys)) + 1)]
end

--- Fecha. A página embaixo é pintada de novo, sem o contorno.
function Bubble:finish(fn)
    local region = self:region()
    UIManager:close(self)
    UIManager:setDirty("all", "ui", region)
    if fn then UIManager:nextTick(fn) end
end

--- Muda alguma coisa na figurinha e pinta só o pedaço da tela que mudou.
function Bubble:change(...)
    local before = self:region()
    self.on_action(...)
    if not self:update() then return self:finish() end
    UIManager:setDirty("all", "ui", before:combine(self:region()))
end

function Bubble:onTap(_arg, ges)
    local key = self:hit(ges.pos.x, ges.pos.y)
    local size = self.state.size
    if not key then self:finish()
    elseif key == "minus" or key == "plus" then
        local limit = self.state.limit
        if limit and key == "plus" then
            self:sayLimit()
        else
            -- Encolhida pela margem: o − começa do tamanho que está na tela.
            if limit then size = math.ceil(limit / Stickers.STEP - 1e-6) * Stickers.STEP end
            local new = Stickers.step(size, key == "plus" and 1 or -1)
            if new ~= self.state.size then self:change("size", new) end
        end
    elseif key == "stk_auto" then self:sayAuto()
    elseif SIZES[key] then
        if SIZES[key] ~= size then
            self:change("size", SIZES[key])
            if self.state.limit then self:sayLimit() end
        end
    elseif ICONS[key] then self:change(key)
    else
        local act = ({ stk_move = "move", stk_swap = "swap", stk_delete = "delete" })[key]
        self:finish(function() self.on_action(act) end)
    end
    return true
end

function Bubble:sayLimit()
    local Notification = require("ui/widget/notification")
    UIManager:show(Notification:new{ text = I18n.tr("stk_limit"), timeout = 2 })
end

--- O que é o "Auto", com o tamanho que ficou guardado.
function Bubble:sayAuto()
    local size = self.state.size
    local name = ("%.2f"):format(size):gsub("%.?0+$", "")
    for key, n in pairs(SIZES) do if n == size then name = I18n.tr(key) end end
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = I18n.tr("stk_auto_info", name), show_icon = false })
end

--- Segurar um dos botões de girar: volta a ficar reta.
function Bubble:onHold(_arg, ges)
    if ICONS[self:hit(ges.pos.x, ges.pos.y) or ""] then self:change("straight") end
    return true
end

function Bubble:onClose()
    self:finish()
    return true
end

function Bubble:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end

-- Pergunta da margem ------------------------------------------------------------------------

local Ask = InputContainer:extend{
    name = "konnotation_stickerask",
    excerpt = nil,
    on_answer = nil, -- on_answer("both" | "left" | "right" | "keep", para_todos)
    on_cancel = nil,
}

function Ask:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = sw - 2 * S(30)
    self.pad = S(18)
    local iw = w - 2 * self.pad
    self.face = UIFont.face(17)
    self.title = TextWidget:new{ text = I18n.tr("stk_ask_title"), face = UIFont.face(19, true), max_width = iw }
    self.body = TextBoxWidget:new{ text = I18n.tr("stk_ask_body"), face = UIFont.face(16), width = iw }
    self.foot = TextWidget:new{ text = I18n.tr("stk_ask_foot"), face = UIFont.face(13), max_width = iw }
    local bh, gap = S(42), S(9)
    local y = self.pad + self.title:getSize().h + S(8)
    self.body_y = y
    y = y + self.body:getSize().h + S(12)
    local half = floor((iw - gap) / 2)
    self.rects = {
        { id = "both", x = self.pad, y = y, w = iw, h = bh },
        { id = "left", x = self.pad, y = y + bh + gap, w = half, h = bh },
        { id = "right", x = self.pad + iw - half, y = y + bh + gap, w = half, h = bh },
        { id = "keep", x = self.pad, y = y + 2 * (bh + gap), w = iw, h = bh },
    }
    y = y + 3 * (bh + gap)
    self.check = { id = "all", x = self.pad, y = y, w = iw, h = S(40) }
    self.foot_y = y + self.check.h + S(2)
    local h = self.foot_y + self.foot:getSize().h + S(14)
    local x = floor((sw - w) / 2)
    -- No meio da tela, se não cobrir o trecho; senão, no lugar livre mais perto.
    local mid = floor((sh - h) / 2)
    local clear = true
    for _i, b in ipairs(self.excerpt or {}) do
        if Stickers.overlap({ x = x, y = mid - S(6), w = w, h = h + 2 * S(6) }, b) > 0 then clear = false end
    end
    if not clear then
        local best
        for _i, s in ipairs(Stickers.cardSpots(x, w, h, self.excerpt, sh, S(16))) do
            if not best or math.abs(s - mid) < math.abs(best - mid) then best = s end
        end
        mid = best
    end
    self.dimen = Geom:new{ x = x, y = mid, w = w, h = h }
    full_screen_events(self)
end

function Ask:paintTo(bb)
    local d, black = self.dimen, Blitbuffer.COLOR_BLACK
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, Blitbuffer.COLOR_WHITE, S(12))
    bb:paintBorder(d.x, d.y, d.w, d.h, max(1, S(2)), black, S(12))
    self.title:paintTo(bb, d.x + self.pad, d.y + self.pad)
    self.body:paintTo(bb, d.x + self.pad, d.y + self.body_y)
    for _i, r in ipairs(self.rects) do
        bb:paintBorder(d.x + r.x, d.y + r.y, r.w, r.h, max(1, S(1)), black, S(8))
        centered(bb, I18n.tr("stk_side_" .. r.id), self.face, d.x + r.x, d.y + r.y, r.w, r.h)
    end
    local c, box = self.check, S(20)
    local bx, by = d.x + c.x, d.y + c.y + floor((c.h - box) / 2)
    bb:paintBorder(bx, by, box, box, max(1, S(2)), black, S(3))
    if self.for_all then bb:paintRect(bx + S(5), by + S(5), box - 2 * S(5), box - 2 * S(5), black) end
    local tw = TextWidget:new{ text = I18n.tr("stk_ask_all"), face = UIFont.face(16), max_width = c.w - box - S(10) }
    tw:paintTo(bb, bx + box + S(10), d.y + c.y + floor((c.h - tw:getSize().h) / 2))
    tw:free()
    self.foot:paintTo(bb, d.x + self.pad, d.y + self.foot_y)
end

function Ask:finish(fn, ...)
    local args = { ... }
    UIManager:close(self, "ui", self.dimen)
    if fn then UIManager:nextTick(function() fn(unpack(args)) end) end
end

function Ask:onTap(_arg, ges)
    local d = self.dimen
    local px, py = ges.pos.x - d.x, ges.pos.y - d.y
    if px < 0 or py < 0 or px >= d.w or py >= d.h then
        self:finish(self.on_cancel) -- fora: nada muda, e não conta como resposta
        return true
    end
    local function on(r) return px >= r.x and px < r.x + r.w and py >= r.y and py < r.y + r.h end
    if on(self.check) then
        self.for_all = not self.for_all
        UIManager:setDirty(self, "ui", d)
        return true
    end
    for _i, r in ipairs(self.rects) do
        if on(r) then
            self:finish(self.on_answer, r.id, self.for_all)
            return true
        end
    end
    return true
end

function Ask:onClose()
    self:finish(self.on_cancel)
    return true
end

function Ask:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end

function Ask:onCloseWidget()
    self.title:free()
    self.body:free()
    self.foot:free()
end

return { Place = Place, Bubble = Bubble, Ask = Ask }
