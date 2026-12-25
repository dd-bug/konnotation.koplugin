--[[--
A janela dos "Símbolos das cores". Mostra cada cor com o símbolo dela (a legenda), deixa escolher o conjunto,
ligar e desligar, e diz o que muda enquanto estiver ligado. Em tela sem cor, aparece sozinha uma vez.

Usa o mesmo jeito de montar a tela da configuração rápida, numa janela do tamanho do conteúdo.

The color symbols window: the key to each symbol, the sets, on and off.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local IconWidget = require("ui/widget/iconwidget")
local Screen = require("device").screen

local Draw = require("konnotation/draw")
local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local Setup = require("konnotation/setup")
local Symbols = require("konnotation/symbols")
local UIFont = require("konnotation/uifont")

local tr = I18n.tr
local floor, min = math.floor, math.min
local H = Setup.h
local S, fill = H.S, H.fill

local Offer = Setup:extend{
    name = "konnotation_symbols_offer",
    adjust = true,      -- sem as bolinhas das etapas
    set = Symbols.SETS[1],
    on = false,         -- os símbolos já estão ligados
    has_color = false,  -- a tela mostra cores
    on_choose = nil,    -- function(set) tocou em "Ligar" ou "Pronto"; nil: "Desligar"
}

function Offer:init()
    self:initWindow()
    self.screen = "_offer"
    self:build()
    -- A janela tem a altura do conteúdo (se passar da tela, desliza).
    local least = self.H
    self.H = min(floor(Screen:getHeight() * 0.94), self.header_h + self.content_h + S(84))
    if self.H ~= least then
        self.oy = floor((Screen:getHeight() - self.H) / 2)
        self.dimen.y, self.dimen.h = self.oy, self.H
        self:build()
    end
end

--- As cores, cada uma com o símbolo e o nome dela.
function Offer:samples()
    local cols, gap, h = 5, S(6), S(54)
    local w = floor((self.inner - (cols - 1) * gap) / cols)
    local isz, edge = S(20), S(3.5)
    for i, slot in ipairs(Palette.slots) do
        local c, r = (i - 1) % cols, floor((i - 1) / cols)
        local color = self:colorValue(slot.key)
        local ink = Draw.inkOn(color)
        local paper = ink == Blitbuffer.COLOR_WHITE and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
        local name = self:textw(Preset.text(slot.name, self.lang), UIFont.face(11, UIFont.SEMI), w - S(6), ink)
        local icon = self.plugin and self:keep(IconWidget:new{ width = isz, height = isz, alpha = true,
            file = Draw.iconFile(self.plugin.path, Symbols.icon(slot.id, self.set)) })
        self:add{ x = self.pad + c * (w + gap), y = self.y + r * (h + gap), w = w, h = h, draw = function(bb, x, y)
            fill(bb, x, y, w, h, color, S(10))
            if icon then Draw.paintOutlined(bb, icon, x + floor((w - isz) / 2), y + S(8), isz, edge, ink, paper) end
            name:paintTo(bb, x + floor((w - name:getSize().w) / 2), y + h - name:getSize().h - S(4))
        end }
    end
    self.y = self.y + math.ceil(#Palette.slots / cols) * (h + gap) - gap + S(14)
end

function Offer:screen_offer()
    self:gap(12)
    self:title(tr("sym_offer_title"))
    self:para(tr(self.has_color and "sym_offer_lead_color" or "sym_offer_lead"), { after = 12 })
    local sets = {}
    for _i, v in ipairs(Symbols.SETS) do
        sets[#sets + 1] = { text = tr("sym_" .. v), selected = self.set == v,
            tap = function() self.set = v; self:rebuild() end }
    end
    self:segmented(sets)
    self:gap(2)
    self:samples()
    self:para(tr("sym_offer_while"), { face = self.f_h2, after = 6 })
    self:tip("ui-arrows-horizontal", tr("sym_offer_margin"))
    self:tip("margin-star", tr("sym_offer_types"))
    self:tip("konnotation_highlighter", tr("sym_offer_colors"))
    self:gap(6)
    self:para(tr("sym_offer_back"), { face = self.f_small, color = H.GRAY_TEXT(), after = 0 })
    local function choose(set)
        self:close()
        if self.on_choose then self.on_choose(set) end
    end
    self.footer = {
        left = self.on and { text = tr("sym_offer_off"), tap = function() choose(nil) end }
            or { text = tr("sym_offer_no"), tap = function() self:close() end },
        right = { text = tr(self.on and "adj_done" or "sym_offer_yes"), tap = function() choose(self.set) end },
    }
end

-- Aqui não há outra etapa: deslizar para os lados não faz nada.
function Offer:onSwipe(arg, ges)
    local dir = ges and ges.direction
    if dir ~= "north" and dir ~= "south" then return true end
    return Setup.onSwipe(self, arg, ges)
end

-- Botão de voltar do aparelho: fecha sem mudar nada.
function Offer:onClose()
    self:close()
    return true
end

return Offer
