--[[--
Janela pra escolher uma letra vendo como ela fica: cada linha mostra o nome da letra escrito
nela mesma. A escolhida fica marcada com ✓. Tocar numa linha escolhe e
fecha. Com muitas letras, ‹ 1 / 3 › no rodapé.

Font chooser with samples: each row shows the font name and a sample written in that font.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local I18n = require("konnotation/i18n")
local UIFont = require("konnotation/uifont")

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local FontPicker = InputContainer:extend{
    name = "konnotation_fontpicker",
    title = "",
    default_text = nil, -- texto da primeira linha (a letra padrão); nil = sem essa linha
    families = nil,     -- nomes das letras
    current = nil,      -- a escolhida agora (nil = a padrão)
    on_choose = nil,    -- function(nome ou nil)
    page = 1,
}

FontPicker.ROWS = 8

function FontPicker:init()
    self.rows = {}
    if self.default_text then self.rows[1] = { name = nil, label = self.default_text } end
    for _i, n in ipairs(self.families or {}) do self.rows[#self.rows + 1] = { name = n, label = n } end
    -- Abre na página da letra escolhida.
    for i, r in ipairs(self.rows) do
        if r.name == self.current then self.page = floor((i - 1) / self.ROWS) + 1 end
    end
    self.face_title = UIFont.face(18, true)
    self.face_foot = UIFont.face(17, true)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = min(floor(sw * 0.92), S(560))
    self.title_h, self.row_h, self.foot_h = S(48), S(52), S(50)
    local h = self.title_h + self.ROWS * self.row_h + self.foot_h
    self.dimen = Geom:new{ x = floor((sw - w) / 2), y = floor((sh - h) / 2), w = w, h = h }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = Geom:new{ x = 0, y = 0, w = sw, h = sh } } },
    }
end

function FontPicker:pages() return max(1, math.ceil(#self.rows / self.ROWS)) end

local function centered(bb, str, face, x, y, w, h, color)
    local tw = TextWidget:new{ text = str, face = face, max_width = max(1, w - S(4)) }
    tw.fgcolor = color or Blitbuffer.COLOR_BLACK
    local s = tw:getSize()
    tw:paintTo(bb, x + floor((w - s.w) / 2), y + floor((h - s.h) / 2))
    tw:free()
end

function FontPicker:paintTo(bb, x, y)
    local d = self.dimen
    local black, gray = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_DARK_GRAY
    local line = max(1, S(1))
    local radius = S(16) -- os cantos das outras janelas
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, Blitbuffer.COLOR_WHITE, radius)
    centered(bb, self.title, self.face_title, d.x, d.y, d.w, self.title_h)
    bb:paintRect(d.x, d.y + self.title_h, d.w, line, black)
    local pad = S(14)
    local first = (self.page - 1) * self.ROWS
    for k = 1, self.ROWS do
        local r = self.rows[first + k]
        if not r then break end
        local ry = d.y + self.title_h + (k - 1) * self.row_h
        local chosen = r.name == self.current
        local mark_w = S(30)
        if chosen then centered(bb, "✓", self.face_foot, d.x + d.w - pad - mark_w, ry, mark_w, self.row_h) end
        local inner = d.w - 2 * pad - mark_w
        -- O nome da letra, escrito nela mesma.
        local face = (r.name and UIFont.faceOf(r.name, 21)) or UIFont.face(21)
        local tw = TextWidget:new{ text = r.label, face = face, max_width = inner }
        tw:paintTo(bb, d.x + pad, ry + floor((self.row_h - tw:getSize().h) / 2))
        tw:free()
        if k < self.ROWS then bb:paintRect(d.x + pad, ry + self.row_h - line, d.w - 2 * pad, line, gray) end
    end
    -- Rodapé: Fechar, e ‹ 1 / 3 ›.
    local fy = d.y + self.title_h + self.ROWS * self.row_h
    bb:paintRect(d.x, fy, d.w, line, gray)
    local pages = self:pages()
    if pages > 1 then
        local half = floor(d.w / 2)
        local aw = floor(half / 4)
        centered(bb, "‹", self.face_foot, d.x, fy, aw, self.foot_h, self.page > 1 and black or gray)
        centered(bb, self.page .. " / " .. pages, self.face_foot, d.x + aw, fy, half - 2 * aw, self.foot_h)
        centered(bb, "›", self.face_foot, d.x + half - aw, fy, aw, self.foot_h, self.page < pages and black or gray)
        bb:paintRect(d.x + half, fy, line, self.foot_h, gray)
        centered(bb, I18n.tr("close"), self.face_foot, d.x + half, fy, d.w - half, self.foot_h)
    else
        centered(bb, I18n.tr("close"), self.face_foot, d.x, fy, d.w, self.foot_h)
    end
    bb:paintBorder(d.x, d.y, d.w, d.h, max(1, S(2)), black, radius)
end

function FontPicker:close() UIManager:close(self, "ui", self.dimen) end

function FontPicker:onTap(_arg, ges)
    local d = self.dimen
    local px, py = ges.pos.x, ges.pos.y
    if px < d.x or px >= d.x + d.w or py < d.y or py >= d.y + d.h then self:close() return true end
    local ry = py - d.y - self.title_h
    if ry < 0 then return true end
    if ry >= self.ROWS * self.row_h then
        local pages = self:pages()
        local half = floor(d.w / 2)
        local aw = floor(half / 4)
        local rx = px - d.x
        if pages > 1 and rx < half then
            local p = self.page
            if rx < aw then p = max(1, p - 1) elseif rx >= half - aw then p = min(pages, p + 1) end
            if p ~= self.page then
                self.page = p
                UIManager:setDirty(self, "ui", self.dimen)
            end
            return true
        end
        self:close()
        return true
    end
    local r = self.rows[(self.page - 1) * self.ROWS + floor(ry / self.row_h) + 1]
    if r then
        self:close()
        if self.on_choose then self.on_choose(r.name) end
    end
    return true
end

function FontPicker:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end

function FontPicker:onClose()
    self:close()
    return true
end

require("konnotation/nightspeed").fastNight(FontPicker)

return FontPicker
