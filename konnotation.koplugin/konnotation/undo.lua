--[[--
O aviso discreto "destaque apagado · desfazer", embaixo da página.

Some sozinho depois de alguns segundos, ao virar a página ou com qualquer toque.
Um toque em qualquer outro lugar continua valendo para o livro (vira a página, abre o menu...).
Só a área do aviso é redesenhada.

Small "highlight deleted · undo" pill. Any other input dismisses it and is passed on to the book.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local UIFont = require("konnotation/uifont")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local I18n = require("konnotation/i18n")

local function S(v) return Screen:scaleBySize(v) end

local UndoPill = InputContainer:extend{
    name = "konnotation_undo",
    timeout = 5,
    on_undo = nil,
    -- Para outros avisos (como o de "Estender trecho"):
    text = nil,   -- no lugar de "destaque apagado"
    action = nil, -- no lugar de "desfazer"
    stay = nil,   -- não some sozinho nem com toques fora
    below = nil,  -- quem recebe os toques fora, quando o aviso fica
}

function UndoPill:init()
    local face = UIFont.face(14)
    self.tw_text = TextWidget:new{ text = (self.text or I18n.tr("deleted")) .. " · ", face = face }
    self.tw_undo = TextWidget:new{ text = self.action or I18n.tr("undo"), face = face }
    local a, b = self.tw_text:getSize(), self.tw_undo:getSize()
    self.pad_x, self.pad_y = S(16), S(8)
    local w = a.w + b.w + 2 * self.pad_x
    local h = math.max(a.h, b.h) + 2 * self.pad_y
    self.dimen = Geom:new{ x = math.floor((Screen:getWidth() - w) / 2), y = Screen:getHeight() - h - S(28), w = w, h = h }
    self._timer = function() self:dismiss() end
    if not self.stay then UIManager:scheduleIn(self.timeout, self._timer) end
end

function UndoPill:paintTo(bb, x, y)
    local d = self.dimen
    local r = math.floor(d.h / 2)
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, Blitbuffer.COLOR_WHITE, r)
    bb:paintBorder(d.x, d.y, d.w, d.h, math.max(1, S(1)), Blitbuffer.COLOR_DARK_GRAY, r)
    local tx = d.x + self.pad_x
    local a = self.tw_text:getSize()
    self.tw_text.fgcolor = self.stay and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY
    self.tw_text:paintTo(bb, tx, d.y + math.floor((d.h - a.h) / 2))
    local b = self.tw_undo:getSize()
    local ux, uy = tx + a.w, d.y + math.floor((d.h - b.h) / 2)
    self.tw_undo.fgcolor = Blitbuffer.COLOR_BLACK
    self.tw_undo:paintTo(bb, ux, uy)
    local base = type(self.tw_undo.getBaseline) == "function" and self.tw_undo:getBaseline() or math.floor(b.h * 0.8)
    bb:paintRect(ux, uy + base + S(2), b.w, math.max(1, S(1)), Blitbuffer.COLOR_BLACK)
end

function UndoPill:dismiss()
    if self.closed then return end
    self.closed = true
    UIManager:unschedule(self._timer)
    UIManager:close(self, "ui", self.dimen)
end

local function inside(d, pos)
    return pos and pos.x >= d.x and pos.x < d.x + d.w and pos.y >= d.y and pos.y < d.y + d.h
end

-- Toque no aviso: desfaz. Qualquer outro gesto ou tecla: o aviso some e o gesto vai para o livro.
function UndoPill:handleEvent(event)
    local handler = event.handler
    if os.getenv("KONNOTATION_DEBUG") and handler == "onGesture" then
        local g = event.args and event.args[1]
        require("logger").info("KOnnotation: aviso recebeu", g and g.ges, g and g.pos and g.pos.x, g and g.pos and g.pos.y,
            "aviso em", self.dimen.x, self.dimen.y, self.dimen.w, self.dimen.h)
    end
    if handler == "onGesture" then
        local ges = event.args and event.args[1]
        -- "touch" chega antes de todo toque: ainda não dá para saber o que o dedo vai fazer.
        if ges and ges.ges == "touch" then return inside(self.dimen, ges.pos) or self.stay and self.below:handleEvent(event) end
        if ges and ges.ges == "tap" and inside(self.dimen, ges.pos) then
            self:dismiss()
            if self.on_undo then self.on_undo() end
            return true
        end
        if self.stay then return self.below:handleEvent(event) end
        self:dismiss()
        UIManager:sendEvent(event)
        return true
    elseif self.stay and (handler == "onKeyPress" or handler == "onKeyRepeat") then
        return self.below:handleEvent(event)
    elseif self.stay then
        return false
    elseif handler == "onKeyPress" or handler == "onKeyRepeat" then
        self:dismiss()
        UIManager:sendEvent(event)
        return true
    elseif handler == "onPageUpdate" or handler == "onPosUpdate" then
        UIManager:nextTick(function() self:dismiss() end)
        return false
    end
    return InputContainer.handleEvent(self, event)
end

function UndoPill:onCloseWidget()
    self.closed = true
    UIManager:unschedule(self._timer)
    self.tw_text:free()
    self.tw_undo:free()
end

require("konnotation/nightspeed").fastNight(UndoPill)

return UndoPill
