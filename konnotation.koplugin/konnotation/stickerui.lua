--[[--
As telas de pôr a figurinha na página:

  - Editor: o cartão de colar e de editar. Tamanho, lugar e giro juntos: tocar na página leva a
            figurinha até o ponto, arrastar move só o contorno, e nada é guardado até o Pronto.
  - Ask:    a pergunta de quando a figurinha não cabe na margem.

Nenhuma delas cobre o trecho dono da figurinha (pedido de dd-bug).

The card that places and edits a sticker, and the question about the margin.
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

local time = require("ui/time")
local floor, max = math.floor, math.max
local function S(v) return Screen:scaleBySize(v) end

-- Tempo entre dois contornos ao arrastar: mais rápido que isto, a tela de tinta só acumula pedidos atrasados.
local DRAG_EVERY = 0.1

local function centered(bb, str, face, x, y, w, h, color)
    local tw = TextWidget:new{ text = str, face = face, max_width = max(1, floor(w) - S(4)) }
    tw.fgcolor = color or Blitbuffer.COLOR_BLACK
    local s = tw:getSize()
    tw:paintTo(bb, floor(x + (w - s.w) / 2), floor(y + (h - s.h) / 2))
    tw:free()
end

local function full_screen_events(self)
    local range = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = range } } }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
end

-- Colar e editar -------------------------------------------------------------------------------

local Editor = InputContainer:extend{
    name = "konnotation_stickereditor",
    icon_dir = nil,
    excerpt = nil,
    fade_open = false, -- o cadeado da transparência
    fade_tries = 0,    -- toques na linha trancada
    warning = false,   -- o aviso de bloqueada está na linha
    fresh = false,   -- acabou de ser escolhida: não há o que apagar
    get_state = nil, -- devolve { rect = figurinha na tela, size = em linhas, fade = em %, limit, line = altura de uma linha }
    on_spot = nil,   -- on_spot(x, y): o meio da figurinha
    on_lift = nil,   -- on_lift(true) ao começar a arrastar, on_lift(false) ao soltar
    on_change = nil, -- on_change("size" ou "fade", valor) | "turn_left" | "turn_right" | "straight" | "flip_side" | "flip_down"
    on_swap = nil,
    on_delete = nil,
    on_done = nil,
    on_cancel = nil,
}
local SIZES = { stk_p = 1, stk_m = 2, stk_g = 3 }
local SIZE_ROW = { "minus", "stk_p", "stk_m", "stk_g", "plus" }
-- Encolhida para caber na margem: aparece "Auto", e o tamanho guardado ganha só um contorno.
local AUTO_ROW = { "minus", "stk_p", "stk_m", "stk_g", "plus", "stk_auto" }
local PLACE_ROW = { "left", "up", "down", "right", "turn_left", "turn_right", "flip_side", "flip_down" }
-- Transparência: só muda com o cadeado aberto, para um toque sem querer não valer. Segurar abre e fecha,
-- e todo cartão começa trancado.
local FADE_TRIES = 3 -- toques na linha trancada até aparecer a dica
local FADE_ROW = { "fade_lock", "fade_minus", "fade_value", "fade_plus" }
local WIDE = { fade_lock = 0.46, fade_minus = 0.18, fade_value = 0.18, fade_plus = 0.18 }
local END_ROW = { "stk_swap", "stk_delete", "cancel", "adj_done" }
local END_ROW_NEW = { "stk_swap", "cancel", "adj_done" }
local STEPS = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
local ICONS = {
    left = "ui-arrow-left.svg", up = "ui-arrow-up.svg", down = "ui-arrow-down.svg", right = "ui-arrow-right.svg",
    turn_left = "ui-arrow-counter-clockwise.svg", turn_right = "ui-arrow-clockwise.svg",
    flip_side = "ui-flip-horizontal.svg", flip_down = "ui-flip-vertical.svg",
}

function Editor:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.dithered = true
    self.face, self.face_bold, self.face_tip = UIFont.face(16), UIFont.face(17, true), UIFont.face(14)
    self.face_warn = UIFont.face(15, true)
    self.tip_h, self.row_h = S(28), S(44)
    local w = math.min(sw - 2 * S(12), S(440))
    self.card = { x = floor((sw - w) / 2), w = w, h = self.tip_h + 4 * self.row_h }
    self.state = self.get_state()
    self.spots = Stickers.cardSpots(self.card.x, w, self.card.h, self.excerpt or {}, sh, S(12))
    self:placeCard()
    for _i, g in ipairs({ "tap", "hold", "hold_pan", "hold_release", "pan", "pan_release", "swipe", "multiswipe" }) do
        self.ges_events["Ed_" .. g] = { GestureRange:new{ ges = g, range = self.dimen } }
    end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    -- Com o cartão já na tela, deixa pronta a página sem ele e sem a figurinha: arrastar começa na hora.
    self.get_ready = function() self:clean() end
    UIManager:scheduleIn(0.3, self.get_ready)
end

--- A página como ela é sem o cartão e sem a figurinha, pintada fora da tela. Enquanto o cartão está aberto, nada
-- do livro muda, então serve para todas as vezes que a pessoa arrastar.
function Editor:clean()
    if self.page or self.gone then return self.page end
    local bb = Screen.bb:copy()
    self:lift(true)
    local ok = pcall(function()
        for _i, w in ipairs(UIManager._window_stack) do
            if w.widget == self then break end
            w.widget:paintTo(bb, w.x, w.y)
        end
    end)
    if not self.back then self:lift(false) end
    if ok then self.page = bb else bb:free() end
    return self.page
end

--- O cartão só sai do lugar se passar a cobrir a figurinha.
function Editor:placeCard()
    local c, r = self.card, self.state.rect
    local function clear(y) return Stickers.overlap({ x = c.x, y = y - S(8), w = c.w, h = c.h + 2 * S(8) }, r) == 0 end
    if c.y and clear(c.y) then return end
    for i = #self.spots, 1, -1 do
        if clear(self.spots[i]) then
            c.y = self.spots[i]
            return
        end
    end
    c.y = c.y or self.spots[1]
end

--- Os botões, com o lugar de cada um na tela.
function Editor:cells()
    local c, out = self.card, {}
    for i, keys in ipairs({ self.state.limit and AUTO_ROW or SIZE_ROW, PLACE_ROW, FADE_ROW, self.fresh and END_ROW_NEW or END_ROW }) do
        local x = c.x
        for j, key in ipairs(keys) do
            local w = c.w * (WIDE[key] or 1 / #keys)
            out[#out + 1] = { key = key, first = j == 1, x = x, y = c.y + self.tip_h + (i - 1) * self.row_h, w = w, h = self.row_h }
            x = x + w
        end
    end
    return out
end

local function outline(bb, r)
    local p, t = S(4), max(1, S(2))
    -- Encostada na borda da tela, a moldura continua inteira.
    local x, y = max(0, floor(r.x - p)), max(0, floor(r.y - p))
    local x1, y1 = math.min(Screen:getWidth(), floor(r.x + r.w + p)), math.min(Screen:getHeight(), floor(r.y + r.h + p))
    bb:paintBorder(x, y, x1 - x, y1 - y, t, Blitbuffer.COLOR_BLACK, S(4))
end

function Editor:paintFade(bb, b)
    local open, v = self.fade_open, self.state.fade
    local color = open and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY
    if b.key == "fade_lock" then
        local sz = S(22)
        local icon = IconWidget:new{ file = self.icon_dir .. (open and "ui-lock-open.svg" or "ui-lock.svg"), width = sz, height = sz, alpha = true }
        icon:paintTo(bb, floor(b.x + S(14)), floor(b.y + (b.h - sz) / 2))
        icon:free()
        if self.warning then return self:paintWarning(bb, b) end
        local tw = TextWidget:new{ text = I18n.tr("stk_fade"), face = self.face, max_width = floor(b.w - sz - S(28)), fgcolor = color }
        tw:paintTo(bb, floor(b.x + S(14) + sz + S(9)), floor(b.y + (b.h - tw:getSize().h) / 2))
        return tw:free()
    end
    local label = v .. "%"
    if b.key ~= "fade_value" then
        label = b.key == "fade_minus" and "−" or "+"
        if open and v == Stickers.fadeStep(v, b.key == "fade_minus" and -1 or 1) then color = Blitbuffer.COLOR_DARK_GRAY end
    end
    centered(bb, label, b.key == "fade_value" and self.face or self.face_bold, b.x, b.y, b.w, b.h, color)
end

function Editor:pressFade(key)
    if not self.fade_open then
        -- Um toque sem querer passa em silêncio; só quem insiste recebe a dica.
        self.fade_tries = self.fade_tries + 1
        if self.fade_tries < FADE_TRIES then return end
        self.fade_tries = 0
        return self:warn(true)
    end
    local v = Stickers.fadeStep(self.state.fade, key == "fade_minus" and -1 or key == "fade_plus" and 1 or 0)
    if v ~= self.state.fade then self:change(function() self.on_change("fade", v) end, true) end
end

--- O aviso de bloqueada, por 3 segundos, na própria linha: é ali que a pessoa está tocando.
-- Cobre o nome, o − e o +; o cadeado fica à vista, com uma seta apontando para ele.
function Editor:warn(on)
    if self.unwarn then UIManager:unschedule(self.unwarn) end
    self.unwarn = nil
    if not on and not self.warning then return end
    self.warning = on
    if on then
        self.unwarn = function() self:warn(false) end
        UIManager:scheduleIn(3, self.unwarn)
    end
    local c = self.card
    UIManager:setDirty("all", "ui", Geom:new{ x = c.x, y = c.y + self.tip_h + 2 * self.row_h, w = c.w, h = self.row_h })
end

function Editor:paintWarning(bb, b)
    local x = floor(b.x + S(44)) -- depois do cadeado
    local y, w, h = floor(b.y + S(3)), floor(self.card.x + self.card.w - S(5)) - x, self.row_h - S(5)
    bb:paintRoundedRect(x, y, w, h, Blitbuffer.COLOR_BLACK, S(6))
    -- A seta aponta para o cadeado. O ícone é preto: pinta no branco e inverte só o pedaço dele.
    local sz = S(28)
    local ix, iy = x + S(8), floor(y + (h - sz) / 2)
    local icon = IconWidget:new{ file = self.icon_dir .. ICONS.left, width = sz, height = sz, alpha = true }
    bb:paintRect(ix, iy, sz, sz, Blitbuffer.COLOR_WHITE)
    icon:paintTo(bb, ix, iy)
    icon:free()
    bb:invertRect(ix, iy, sz, sz)
    x, w = ix + sz, w - S(8) - sz
    centered(bb, I18n.tr("stk_fade_locked"), self.face_warn, x, y, w, h / 2 + S(1), Blitbuffer.COLOR_WHITE)
    centered(bb, I18n.tr("stk_fade_unlock"), self.face_tip, x, y + h / 2 - S(2), w, h / 2, Blitbuffer.COLOR_WHITE)
end

--- Segurar o cadeado (ou a palavra ao lado): abre ou fecha.
function Editor:toggleFadeLock()
    self.fade_open, self.fade_tries = not self.fade_open, 0
    self:warn(false)
    self:change(function() end, true)
end

function Editor:paintCell(bb, b)
    local black, gray, white = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_DARK_GRAY, Blitbuffer.COLOR_WHITE
    local key, st, line = b.key, self.state, max(1, S(1))
    if self.warning and WIDE[key] and not b.first then return end -- embaixo do aviso
    if not b.first then bb:paintRect(floor(b.x), b.y + S(12), line, b.h - S(24), gray) end
    if WIDE[key] then return self:paintFade(bb, b) end
    if ICONS[key] then
        local sz = S(24)
        local icon = IconWidget:new{ file = self.icon_dir .. ICONS[key], width = sz, height = sz, alpha = true }
        icon:paintTo(bb, floor(b.x + (b.w - sz) / 2), floor(b.y + (b.h - sz) / 2))
        icon:free()
        return
    end
    local label, face, color = nil, self.face, black
    if key == "minus" then
        label, face = "−", self.face_bold
        if st.size <= Stickers.MIN_SIZE then color = gray end
    elseif key == "plus" then
        label, face = "+", self.face_bold
        if st.size >= Stickers.MAX_SIZE then color = gray end
    else
        label = I18n.tr(key)
        local x, y, w, h = floor(b.x + S(5)), b.y + S(6), floor(b.w - S(10)), b.h - S(12)
        -- Só fica marcado quando o tamanho é exatamente o do botão.
        local chosen = SIZES[key] == st.size
        if st.limit and chosen then bb:paintBorder(x, y, w, h, line, gray, S(6))
        elseif key == "stk_auto" or key == "adj_done" or chosen then
            bb:paintRoundedRect(x, y, w, h, black, S(6))
            color, face = white, self.face_bold
        end
    end
    centered(bb, label, face, b.x, b.y, b.w, b.h, color)
end

function Editor:paintTo(bb)
    if self.lifted then return end -- arrastando: a página fica livre, só com o contorno
    local c, line = self.card, max(1, S(1))
    outline(bb, self.state.rect)
    bb:paintRoundedRect(c.x, c.y, c.w, c.h, Blitbuffer.COLOR_WHITE, S(10))
    centered(bb, I18n.tr("stk_move_tip"), self.face_tip, c.x, c.y + S(2), c.w, self.tip_h)
    for i = 0, 3 do
        bb:paintRect(c.x + S(8), c.y + self.tip_h + i * self.row_h, c.w - 2 * S(8), line, Blitbuffer.COLOR_DARK_GRAY)
    end
    for _i, b in ipairs(self:cells()) do self:paintCell(bb, b) end
    bb:paintBorder(c.x, c.y, c.w, c.h, max(1, S(2)), Blitbuffer.COLOR_BLACK, S(10))
end

function Editor:hit(p)
    local c = self.card
    if p.x < c.x or p.x >= c.x + c.w or p.y < c.y or p.y >= c.y + c.h then return nil end
    for _i, b in ipairs(self:cells()) do
        if p.x >= b.x and p.x < b.x + b.w and p.y >= b.y and p.y < b.y + b.h then return b.key end
    end
    return "card"
end

--- As partes da tela que mudam: a figurinha com o contorno, e o cartão.
function Editor:region()
    local r, p, c = self.state.rect, S(10), self.card
    return Geom:new{ x = max(0, r.x - p), y = max(0, r.y - p), w = r.w + 2 * p, h = r.h + 2 * p },
        Geom:new{ x = c.x, y = c.y, w = c.w, h = c.h }
end

--- Muda alguma coisa na figurinha e pinta só o que mudou.
function Editor:change(fn, card_too)
    local r0, c0 = self:region()
    local y, limit = self.card.y, self.state.limit
    fn()
    self.state = self.get_state() or self.state
    self:placeCard()
    local r1, c1 = self:region()
    local all = r0:combine(r1)
    if card_too or y ~= self.card.y or limit ~= self.state.limit then all = all:combine(c0):combine(c1) end
    UIManager:setDirty("all", "ui", all)
end

function Editor:moveTo(x, y)
    self:change(function() self.on_spot(x, y) end)
end

function Editor:nudge(key, n)
    local r, s = self.state.rect, STEPS[key]
    local step = max(1, floor(self.state.line * n))
    self:moveTo(r.x + r.w / 2 + s[1] * step, r.y + r.h / 2 + s[2] * step)
end

function Editor:resize(size)
    self:change(function() self.on_change("size", size) end, true)
end

function Editor:close(fn)
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    Clean.wipe({ self:region() })
    if fn then UIManager:nextTick(fn) end
end

function Editor:press(key)
    local size, limit = self.state.size, self.state.limit
    if STEPS[key] then self:nudge(key, 1 / 8)
    elseif WIDE[key] then self:pressFade(key)
    elseif ICONS[key] then self:change(function() self.on_change(key) end)
    elseif SIZES[key] then
        if SIZES[key] ~= size then
            self:resize(SIZES[key])
            if self.state.limit then self:sayLimit() end
        end
    elseif key == "plus" and limit then self:sayLimit()
    elseif key == "minus" or key == "plus" then
        -- Encolhida pela margem: o − começa do tamanho que está na tela.
        if limit then size = math.ceil(limit / Stickers.STEP - 1e-6) * Stickers.STEP end
        local new = Stickers.step(size, key == "plus" and 1 or -1)
        if new ~= self.state.size then self:resize(new) end
    elseif key == "stk_auto" then self:sayAuto()
    elseif key == "stk_swap" then self:close(self.on_swap)
    elseif key == "stk_delete" then self:close(self.on_delete)
    elseif key == "cancel" then self:close(self.on_cancel)
    elseif key == "adj_done" then self:close(self.on_done) end
end

function Editor:sayLimit()
    local Notification = require("ui/widget/notification")
    UIManager:show(Notification:new{ text = I18n.tr("stk_limit"), timeout = 2 })
end

--- O que é o "Auto", com o tamanho que ficou guardado.
function Editor:sayAuto()
    local size = self.state.size
    local name = ("%.2f"):format(size):gsub("%.?0+$", "")
    for key, n in pairs(SIZES) do if n == size then name = I18n.tr(key) end end
    local InfoMessage = require("konnotation/notice").Info
    UIManager:show(InfoMessage:new{ text = I18n.tr("stk_auto_info", name) })
end

function Editor:onEd_tap(_a, ges)
    local key = self:hit(ges.pos)
    if key then self:press(key) else self:moveTo(ges.pos.x, ges.pos.y) end
    return true
end

--- Arrastar: só o contorno acompanha o dedo (a tela de tinta não daria conta da figura inteira).
-- Nada do livro é pintado de novo até soltar: a página limpa já está guardada.
function Editor:drag(ges)
    if not self.back then
        local st = ges.start_pos or (ges.relative and { x = ges.pos.x - ges.relative.x, y = ges.pos.y - ges.relative.y }) or ges.pos
        local r, p = self.state.rect, S(16)
        if st.x < r.x - p or st.x > r.x + r.w + p or st.y < r.y - p or st.y > r.y + r.h + p then return end
        self.back = self:clean()
        if not self.back then return end
        self.from = { x = st.x, y = st.y }
        -- Ela sai do lugar antigo e o cartão some: fica só o contorno, e a página inteira à vista.
        self:lift(true)
        self.ghost, self.drawn_at = nil, nil
        for _i, a in ipairs({ self:region() }) do
            a = a:intersect(self.dimen)
            Screen.bb:blitFrom(self.back, a.x, a.y, a.x, a.y, a.w, a.h)
            UIManager:setDirty(nil, "ui", a)
        end
    end
    local r = self.state.rect
    self.aim = {
        x = max(0, math.min(self.dimen.w - r.w, r.x + ges.pos.x - self.from.x)),
        y = max(0, math.min(self.dimen.h - r.h, r.y + ges.pos.y - self.from.y)), w = r.w, h = r.h,
    }
    -- O dedo manda muito mais posições do que a tela mostra: vale sempre a mais nova, e nenhuma fica na fila.
    if self.later then return end
    local wait = self.drawn_at and DRAG_EVERY - (time.to_s(time.now()) - self.drawn_at) or 0
    if wait <= 0 then return self:follow() end
    self.later = function()
        self.later = nil
        self:follow()
    end
    UIManager:scheduleIn(wait, self.later)
end

--- Leva o contorno para onde o dedo está agora.
function Editor:follow()
    if not (self.back and self.aim) then return end
    local bb, g = Screen.bb, self.aim
    local function box(q)
        local p = S(8)
        return Geom:new{ x = floor(q.x - p), y = floor(q.y - p), w = floor(q.w + 2 * p), h = floor(q.h + 2 * p) }:intersect(self.dimen)
    end
    local dirty = box(g)
    if self.ghost then
        if self.ghost.x == g.x and self.ghost.y == g.y then return end
        local b = box(self.ghost)
        bb:blitFrom(self.back, b.x, b.y, b.x, b.y, b.w, b.h)
        dirty = dirty:combine(b)
    end
    self.ghost = g
    outline(bb, g)
    self.drawn_at = time.to_s(time.now())
    UIManager:setDirty(nil, "fast", dirty)
end

function Editor:drop(ges)
    if not self.back then return end
    if ges then self:drag(ges) end
    if self.later then UIManager:unschedule(self.later) end
    local g = self.aim
    self.later, self.back, self.ghost, self.aim = nil, nil, nil, nil
    self:lift(false)
    if not g then return end
    self:moveTo(g.x + g.w / 2, g.y + g.h / 2)
    UIManager:setDirty("all", "ui") -- limpa os rastros do contorno
end

function Editor:lift(on)
    self.lifted = on
    if self.on_lift then self.on_lift(on) end
end

function Editor:onCloseWidget()
    if self.unwarn then UIManager:unschedule(self.unwarn) end
    self.unwarn = nil
    if self.lifted then self:lift(false) end
    UIManager:unschedule(self.get_ready)
    if self.later then UIManager:unschedule(self.later) end
    if self.page then self.page:free() end
    self.later, self.back, self.page, self.gone = nil, nil, nil, true
end

function Editor:onEd_pan(_a, ges)
    self:drag(ges)
    return true
end

function Editor:onEd_hold_pan(_a, ges)
    if self.back or not self:hit(ges.start_pos or ges.pos) then self:drag(ges) end
    return true
end

function Editor:onEd_pan_release(_a, ges)
    self:drop(ges)
    return true
end

function Editor:onEd_hold_release(_a, ges)
    self:drop(ges)
    return true
end

function Editor:onEd_hold(_a, ges)
    local key = self:hit(ges.pos)
    if STEPS[key or ""] then self:nudge(key, 1 / 2) -- segurar a seta: passo maior
    elseif key == "fade_lock" then self:toggleFadeLock()
    elseif key == "flip_side" or key == "flip_down" then self:press(key)
    elseif ICONS[key or ""] then self:change(function() self.on_change("straight") end) end -- segurar o giro: volta a ficar reta
    return true
end

--- Arrastou rápido: o KOReader chama de "deslizar".
function Editor:onEd_swipe(_a, ges)
    local fin = ges.end_pos
    if not fin then
        local d, dx, dy = ges.distance or 0, 0, 0
        local dir = ges.direction or ""
        if dir:find("west") then dx = -1 elseif dir:find("east") then dx = 1 end
        if dir:find("north") then dy = -1 elseif dir:find("south") then dy = 1 end
        fin = { x = ges.pos.x + dx * d, y = ges.pos.y + dy * d }
    end
    self:drag{ pos = fin, start_pos = ges.pos }
    self:drop()
    return true
end

function Editor:onEd_multiswipe(_a, ges)
    return self:onEd_swipe(_a, ges)
end

function Editor:onClose()
    self:close(self.on_cancel)
    return true
end

function Editor:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end


-- A figurinha não cabe na margem ----------------------------------------------------------------

local min = math.min
local Ask = InputContainer:extend{
    name = "konnotation_stickerask",
    excerpt = nil,
    sides = nil,         -- { left = , right = }: "room", "shrink" ou "none"
    paint_image = nil,   -- paint_image(bb, meio_x, meio_y, altura): a figurinha que a pessoa colou
    image_ratio = 1,     -- largura ÷ altura dela
    back = false,        -- sem figurinhas de um lado, a margem dele volta ao que era?
    on_answer = nil,     -- on_answer({ left = , right = }, volta, para_todos)
    on_cancel = nil,
}
local SIDES = { "left", "right" }

function Ask:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = math.min(sw - 2 * S(24), S(560))
    self.pad = S(18)
    local iw = w - 2 * self.pad
    self.face, self.face_b, self.face_sub = UIFont.face(16), UIFont.face(16, true), UIFont.face(13)
    self.title = TextWidget:new{ text = I18n.tr("stk_ask_title"), face = UIFont.face(19, true), max_width = iw }
    self.body = TextBoxWidget:new{ text = I18n.tr("stk_ask_body"), face = UIFont.face(15), width = iw }
    local y = self.pad + self.title:getSize().h + S(6)
    self.body_y = y
    y = y + self.body:getSize().h + S(10)
    self.page = { x = self.pad, y = y, w = iw, h = min(S(132), max(S(72), sh - S(520))) } -- menor com a tela deitada
    y = y + self.page.h + S(8)
    -- Cada coluna fica embaixo da margem de que fala.
    local gap, bh = S(14), S(42)
    local cw = floor((iw - gap) / 2)
    self.heads, self.rects = {}, {}
    for i, side in ipairs(SIDES) do
        local x = self.pad + (i - 1) * (cw + gap)
        self.heads[i] = { side = side, x = x, y = y, w = cw, h = S(28) }
        for j, id in ipairs({ "room", "shrink", "none" }) do
            self.rects[#self.rects + 1] = { side = side, id = id, x = x, y = y + S(30) + (j - 1) * (bh + S(7)), w = cw, h = bh }
        end
    end
    y = y + S(30) + 3 * (bh + S(7)) + S(2)
    self.back_head = { x = self.pad, y = y, w = iw, h = S(28) }
    y = y + S(30)
    self.backs = {
        { value = false, text = "stk_ask_keep", x = self.pad, y = y, w = cw, h = bh },
        { value = true, text = "stk_ask_return", x = self.pad + cw + gap, y = y, w = cw, h = bh },
    }
    y = y + bh + S(6)
    self.check = { x = self.pad, y = y, w = iw, h = S(38) }
    y = y + self.check.h + S(6)
    self.done = { x = self.pad, y = y, w = iw, h = S(46) }
    y = y + self.done.h + S(6)
    self.foot_y = y
    local h = y + S(20) + S(10)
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

--- A página em miniatura: mostra como fica cada margem com a opção marcada.
function Ask:paintPage(bb, x, y, w, h)
    local gray, line = Blitbuffer.COLOR_GRAY, max(1, S(1))
    bb:paintBorder(x, y, w, h, line, Blitbuffer.COLOR_DARK_GRAY, S(6))
    local narrow, tall = floor(w * 0.075), S(54)
    local wide = floor(tall * self.image_ratio)
    if wide > w * 0.2 then
        wide = floor(w * 0.2)
        tall = floor(wide / self.image_ratio)
    end
    local m = {}
    for _i, side in ipairs(SIDES) do m[side] = self.sides[side] == "room" and max(narrow, wide + 2 * S(9)) or narrow end
    local x0, x1 = x + m.left, x + w - m.right
    local step, thick = S(15), S(5)
    local rows = floor((h - 2 * S(12) + step - thick) / step)
    for i = 0, rows - 1 do
        local short = (i == 3 or i == rows - 1) and floor((x1 - x0) * 0.4) or 0
        bb:paintRect(x0, y + S(12) + i * step, x1 - x0 - short, thick, gray)
    end
    for _i, side in ipairs(SIDES) do
        local ih = tall
        if self.sides[side] == "shrink" then ih = max(S(12), floor(min(wide, narrow - 2 * S(3)) / self.image_ratio)) end
        local iw = ih * self.image_ratio
        local cx = side == "left" and x + m.left / 2 or x + w - m.right / 2
        -- Maior que a margem, ela encosta na borda e passa por cima do texto.
        cx = max(x + S(3) + iw / 2, min(x + w - S(3) - iw / 2, cx))
        self.paint_image(bb, floor(cx), floor(y + h / 2), ih)
    end
end

function Ask:paintTo(bb)
    local d, black, white = self.dimen, Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, white, S(12))
    bb:paintBorder(d.x, d.y, d.w, d.h, max(1, S(2)), black, S(12))
    self.title:paintTo(bb, d.x + self.pad, d.y + self.pad)
    self.body:paintTo(bb, d.x + self.pad, d.y + self.body_y)
    self:paintPage(bb, d.x + self.page.x, d.y + self.page.y, self.page.w, self.page.h)
    for _i, r in ipairs(self.heads) do
        centered(bb, I18n.tr("stk_side_" .. r.side), self.face_b, d.x + r.x, d.y + r.y, r.w, r.h)
    end
    local function choice(r, text, on, color)
        if on then bb:paintRoundedRect(d.x + r.x, d.y + r.y, r.w, r.h, color, S(8))
        else bb:paintBorder(d.x + r.x, d.y + r.y, r.w, r.h, max(1, S(1)), color, S(8)) end
        centered(bb, I18n.tr(text), self.face, d.x + r.x, d.y + r.y, r.w, r.h, on and white or color)
    end
    for _i, r in ipairs(self.rects) do choice(r, "stk_room_" .. r.id, self.sides[r.side] == r.id, black) end
    -- Se nenhum lado abre espaço, não há margem para voltar: fica apagado.
    local ink = self:opensRoom() and black or Blitbuffer.COLOR_GRAY
    local bh = self.back_head
    centered(bb, I18n.tr("stk_ask_back"), self.face_b, d.x + bh.x, d.y + bh.y, bh.w, bh.h, ink)
    for _i, r in ipairs(self.backs) do choice(r, r.text, self.back == r.value, ink) end
    local c, box = self.check, S(20)
    local bx, by = d.x + c.x, d.y + c.y + floor((c.h - box) / 2)
    bb:paintBorder(bx, by, box, box, max(1, S(2)), black, S(3))
    if self.for_all then bb:paintRect(bx + S(5), by + S(5), box - 2 * S(5), box - 2 * S(5), black) end
    local tw = TextWidget:new{ text = I18n.tr("stk_ask_all"), face = self.face, max_width = c.w - box - S(10) }
    tw:paintTo(bb, bx + box + S(10), d.y + c.y + floor((c.h - tw:getSize().h) / 2))
    tw:free()
    local o = self.done
    bb:paintRoundedRect(d.x + o.x, d.y + o.y, o.w, o.h, black, S(8))
    centered(bb, I18n.tr("adj_done"), self.face_b, d.x + o.x, d.y + o.y, o.w, o.h, white)
    centered(bb, I18n.tr("stk_ask_foot"), self.face_sub, d.x + self.pad, d.y + self.foot_y, d.w - 2 * self.pad, S(20))
end

function Ask:opensRoom()
    return self.sides.left == "room" or self.sides.right == "room"
end

function Ask:finish(fn, ...)
    local args = { ... }
    UIManager:close(self, "ui", self.dimen)
    Clean.wipe({ self.dimen })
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
    if on(self.done) then
        self:finish(self.on_answer, self.sides, self.back, self.for_all)
        return true
    end
    local changed = on(self.check)
    if changed then self.for_all = not self.for_all end
    for _i, r in ipairs(self.rects) do
        if on(r) and self.sides[r.side] ~= r.id then
            self.sides[r.side] = r.id
            changed = true
        end
    end
    for _i, r in ipairs(self.backs) do
        if on(r) and self:opensRoom() and self.back ~= r.value then
            self.back = r.value
            changed = true
        end
    end
    if changed then UIManager:setDirty(self, "ui", d) end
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
end

require("konnotation/nightspeed").fastNight(Ask)

return { Editor = Editor, Ask = Ask }
