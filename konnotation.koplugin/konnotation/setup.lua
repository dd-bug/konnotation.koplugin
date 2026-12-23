--[[--
Configuração rápida: 5 telas numa janela por cima do livro. Nada é aplicado até "Concluir".
Ela serve só pra escolher; nomes e textos se editam na visão geral do preset (tela 12).

  1 Boas-vindas (e idioma) · 2 Ponto de partida · 3 Suas categorias
  4 Como você marca · 5 Tudo pronto · 12 Visão geral do preset (fora do caminho)

A tela é desenhada à mão (como o painel), numa lista de itens com posição e toque.
O conteúdo rola com um deslizar quando não cabe.

Quick setup wizard.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Font = require("ui/font")
local UIFont = require("konnotation/uifont")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local IconWidget = require("ui/widget/iconwidget")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("konnotation/draw")
local I18n = require("konnotation/i18n")
local Model = require("konnotation/setup_model")
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local Store = require("konnotation/store")

local tr = I18n.tr

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local LAST = 5
local OVERVIEW = 12
local MASKS = 13
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local function GRAY_E() return Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY end
local function GRAY_D() return Blitbuffer.COLOR_GRAY_D or Blitbuffer.COLOR_LIGHT_GRAY end
local function GRAY_TEXT() return Blitbuffer.COLOR_DARK_GRAY end

local MASK_ORDER = { "highlighter", "sidebar", "underline", "thin", "thick", "double", "wavy", "zigzag",
    "dashed", "dotted", "strike", "outline", "frame", "stripes", "stripes2", "dots", "waves",
    "diagonal", "grid", "crosshatch", "invert", "none" }
local ICON_ORDER = { "warning", "spoiler", "heart", "heartbreak", "laugh", "star", "sparkle", "gem", "key",
    "bolt", "fire", "flag", "pin", "place", "person", "footprints", "swords", "puzzle", "search",
    "question", "lightbulb", "eye", "quotes", "asterisk" }

-- Desenho básico -----------------------------------------------------------------------------
local function fill(bb, x, y, w, h, c, r)
    if w <= 0 or h <= 0 then return end
    r = min(r or 0, floor(h / 2), floor(w / 2))
    if Blitbuffer.isColor8(c) then bb:paintRoundedRect(x, y, w, h, c, r)
    else bb:paintRoundedRectRGB32(x, y, w, h, c, r) end
end

local function border(bb, x, y, w, h, bw, c, r)
    r = min(r or 0, floor(h / 2), floor(w / 2))
    bb:paintBorder(x, y, w, h, bw, c, r)
end

local function lw() return max(1, floor(S(1) + 0.5)) end
local function strong() return max(2, floor(S(1.5) + 0.5)) end

-- Widget -------------------------------------------------------------------------------------
local Setup = InputContainer:extend{
    name = "konnotation_setup",
    plugin = nil,
    store = nil,
    highlight = nil,
    lang = "en",
    screen = nil,
    options = nil,
    has_bookorbit = false,
    user_dir = nil,
    on_finish = nil,     -- function(preset_id, options)
    first_run = false,   -- primeira vez: o botão da esquerda da tela 1 é "Usar o padrão"
    adjust = false,      -- aberta pelo menu, só numa tela (support_only ou mask_only)
    write_file = nil,    -- para os testes
    encode = nil,
}

function Setup:init()
    self:initWindow()
    self:initModel()
    self:build()
end

--- A janela: tamanho, toques e letras (também usada pelo ajudante de preset).
function Setup:initWindow()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    -- Janela (modal) por cima do livro, com uma folga em volta: não ocupa a tela toda.
    self.W = min(floor(sw * 0.88), S(620))
    self.H = min(floor(sh * 0.84), S(900))
    self.ox = floor((sw - self.W) / 2)
    self.oy = floor((sh - self.H) / 2)
    self.dimen = Geom:new{ x = self.ox, y = self.oy, w = self.W, h = self.H }
    -- Os toques valem na tela toda: fora da janela, não fazem nada (nada some por engano).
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
    self.f_button = UIFont.face(16, true)
    self.f_serif = Font:getFace("noto/NotoSerif-Regular.ttf", 15) or self.f_body
    self.scroll = 0
    self._widgets = {}
    self:loadColors()
end

function Setup:initModel()
    -- As telas soltas (ajustes, textos, disfarces) mostram o que está em uso; a configuração rápida, o sugerido.
    local loose = self.adjust or self.support_only or self.mask_only
    self.model = Model.new{
        store = self.store,
        preset_id = self.preset_id or (loose and self.store:defaultId() or self.store:suggestedId()),
        options = self.options,
        user_dir = self.user_dir,
        write_file = self.write_file or function(path, text)
            local util = require("util")
            util.makePath(path:match("^(.*)/[^/]+$"))
            local f, err = io.open(path, "wb")
            if not f then return nil, err end
            f:write(text)
            f:close()
            return true
        end,
        remove_file = function(path) os.remove(path) end,
        encode = self.encode or function(t)
            local rapidjson = require("rapidjson")
            return rapidjson.encode(t, { pretty = true, sort_keys = true })
        end,
    }
    if not loose and not self.preset_id and self.model.preset_id == Store.FALLBACK_DEFAULT
        and not self.store:isModified(Store.FALLBACK_DEFAULT) then
        self.model:startBlank() -- o Vanilla+ e o "Começar em branco" são o mesmo cartão
    end
    self.o = self.model.options
    self.model.lang = self.lang
    if self.adjust then
        self.start_state = Model.copy({ preset = self.model.preset_id, draft = self.model.draft, options = self.o })
    end
    if self.support_only then self.screen = OVERVIEW end
    -- Só a tela dos disfarces.
    if self.mask_only then
        self.screen = MASKS
        self.draw_slot = self.mask_only
    end
    self.screen = self.screen or 1
    local first = self.model:enabledTypes()[1]
    self.sel_slot = self.start_slot or (first and first.slot)
end

function Setup:loadColors()
    self.color_value = {}
    local h = self.highlight
    if not h then return end
    local ok, list = pcall(h.getHighlightColorList, h)
    if ok and type(list) == "table" then
        for _i, c in ipairs(list) do
            if type(c) == "table" and type(c[2]) == "string" then self.color_value[c[2]] = c[3] end
        end
    end
end

function Setup:colorValue(key)
    local id = Palette.idFor(key) or key
    local v = self.color_value[id]
    if v then return v end
    if self.highlight then
        local ok, c = pcall(self.highlight.getHighlightColor, self.highlight, id, nil, true)
        if ok and c then return c end
    end
    -- Na biblioteca não há livro aberto: a cor vem direto do KOReader (com os tons do Zen, se houver).
    local ok, c = pcall(function()
        local RH = require("apps/reader/modules/readerhighlight")
        return RH.getHighlightColor(RH, id, nil, true)
    end)
    if ok and c then return c end
    return Blitbuffer.COLOR_GRAY_9 or Blitbuffer.COLOR_DARK_GRAY
end

function Setup:t(v) return Preset.text(v, self.lang) or "" end

-- Widgets de texto (liberados a cada redesenho).
function Setup:keep(w) self._widgets[#self._widgets + 1] = w; return w end

function Setup:freeWidgets()
    for _i, w in ipairs(self._widgets) do pcall(w.free, w) end
    self._widgets = {}
end

function Setup:textw(text, face, max_w, color)
    return self:keep(TextWidget:new{ text = text, face = face, max_width = max_w, fgcolor = color or BLACK, padding = 0 })
end

function Setup:boxw(text, face, width, color, bg)
    return self:keep(TextBoxWidget:new{ text = text, face = face, width = width, fgcolor = color or BLACK, bgcolor = bg })
end

--- Maiúsculas que funcionam com acentos.
local function upper(str)
    local ok, Utf8Proc = pcall(require, "ffi/utf8proc")
    if ok and Utf8Proc and Utf8Proc.uppercase_dumb then
        local ok2, r = pcall(Utf8Proc.uppercase_dumb, str)
        if ok2 and r then return r end
    end
    return str:upper()
end

-- Montagem da tela ---------------------------------------------------------------------------
-- Cada item: { x, y, w, h, draw = function(bb, x, y, it), tap = function() }
-- y conta a partir do topo do conteúdo (abaixo do cabeçalho).

function Setup:add(it)
    self.items[#self.items + 1] = it
    return it
end

function Setup:gap(v) self.y = self.y + S(v or 10) end

--- Um respiro que cresce: o espaço que sobra na página é dividido entre eles (até `limit` cada).
function Setup:flex(limit)
    self.flexes[#self.flexes + 1] = { at = #self.items, limit = limit and S(limit) or nil }
end

function Setup:spread(free)
    local n = #self.flexes
    if n == 0 or free <= 0 then return end
    local each, shift, k = floor(free / n), 0, 1
    for i, it in ipairs(self.items) do
        while self.flexes[k] and self.flexes[k].at < i do
            shift = shift + min(each, self.flexes[k].limit or each)
            k = k + 1
        end
        it.y = it.y + shift
    end
end

function Setup:title(text)
    local tw = self:boxw(text, self.f_title, self.inner)
    self:add{ x = self.pad, y = self.y, w = self.inner, h = tw:getSize().h,
        draw = function(bb, x, y) tw:paintTo(bb, x, y) end }
    self.y = self.y + tw:getSize().h + S(6)
end

function Setup:para(text, o)
    o = o or {}
    local x = o.x or self.pad
    local w = o.w or (self.inner - (x - self.pad))
    local tw = self:boxw(text, o.face or self.f_body, w, o.color)
    local h = tw:getSize().h
    self:add{ x = x, y = self.y, w = w, h = h, draw = function(bb, ax, ay) tw:paintTo(bb, ax, ay) end, tap = o.tap, hold = o.hold }
    self.y = self.y + h + S(o.after or 8)
    return h
end

--- Um parágrafo com um ícone do plugin à esquerda. O texto antes dos dois-pontos é o assunto.
function Setup:iconPara(file, text)
    local isz, gap = S(22), S(12)
    local x = self.pad + isz + gap
    local w = self.inner - isz - gap
    local head, rest = text:match("^(.-): (.+)$")
    if self.plugin then
        local icon = self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/" .. file .. ".svg",
            width = isz, height = isz, alpha = true })
        self:add{ x = self.pad, y = self.y + S(2), w = isz, h = isz,
            draw = function(bb, ax, ay) icon:paintTo(bb, ax, ay) end }
    end
    if head then self:para(head, { x = x, w = w, face = self.f_h2, after = 0 }) end
    self:para(rest and (rest:sub(1, 1):upper() .. rest:sub(2)) or text, { x = x, w = w, face = self.f_small, after = 9 })
end

--- Caixa cinza com texto (dica).
function Setup:note(text)
    local p = S(10)
    local tw = self:boxw(text, self.f_small, self.inner - 2 * p, GRAY_TEXT(), GRAY_E())
    local h = tw:getSize().h + 2 * p
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, x, y)
        fill(bb, x, y, self.inner, h, GRAY_E(), S(8))
        tw:paintTo(bb, x + p, y + p)
    end }
    self.y = self.y + h + S(10)
end

--- Começa um cartão; os itens seguintes ficam dentro dele até endCard.
function Setup:startCard(o)
    o = o or {}
    local card = { x = self.pad, y = self.y, w = self.inner, h = 0, selected = o.selected, dashed = o.dashed,
        tap = o.tap, card = true }
    card.draw = function(bb, x, y, it)
        fill(bb, x, y, it.w, it.h, WHITE, S(10))
        border(bb, x, y, it.w, it.h, it.selected and strong() or lw(), it.selected and BLACK or GRAY_D(), S(10))
    end
    self:add(card)
    self.y = self.y + S(12)
    self.card_stack = self.card_stack or {}
    table.insert(self.card_stack, card)
    return card
end

function Setup:endCard()
    local card = table.remove(self.card_stack)
    self.y = self.y + S(4)
    card.h = self.y - card.y
    self.y = self.y + S(10)
end

-- Margem interna dos cartões.
function Setup:cx() return self.pad + S(14) end
function Setup:cw() return self.inner - 2 * S(14) end

--- Linha "rótulo ............ valor ›" com separador.
function Setup:row(label, value, tap, o)
    o = o or {}
    local h = S(o.h or 44)
    local ltw = self:textw(label, o.bold and self.f_h2 or self.f_body, floor(self.inner * 0.45))
    local vtw = value and self:textw(value .. (tap and "  ›" or ""), self.f_small, floor(self.inner * 0.55), GRAY_TEXT())
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, tap = tap, draw = function(bb, x, y)
        if o.selected then fill(bb, x - S(6), y + S(2), self.inner + S(12), h - S(4), GRAY_E(), S(6)) end
        ltw:paintTo(bb, x, y + floor((h - ltw:getSize().h) / 2))
        local rx = x + self.inner
        if vtw then vtw:paintTo(bb, rx - vtw:getSize().w, y + floor((h - vtw:getSize().h) / 2)) end
        bb:paintRect(x, y + h - 1, self.inner, 1, GRAY_D())
    end }
    self.y = self.y + h
end

--- Botão redondo de opção (marcado ou não), com título e explicação.
function Setup:radio(label, sub, selected, tap, o)
    o = o or {}
    local r = S(11)
    local tx = self.pad + 2 * r + S(12)
    local tw = self:boxw(label, self.f_body, self.inner - (tx - self.pad) - (o.right_w or 0))
    local sw = sub and self:boxw(sub, self.f_small, self.inner - (tx - self.pad), GRAY_TEXT())
    local h = tw:getSize().h + (sw and sw:getSize().h + S(2) or 0) + S(16)
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, tap = tap, draw = function(bb, x, y)
        local cy = y + S(8)
        border(bb, x, cy, 2 * r, 2 * r, strong(), BLACK, r)
        if selected then fill(bb, x + S(5), cy + S(5), 2 * r - S(10), 2 * r - S(10), BLACK, r) end
        local ox = x + (tx - self.pad)
        tw:paintTo(bb, ox, y + S(8))
        if sw then sw:paintTo(bb, ox, y + S(8) + tw:getSize().h + S(2)) end
        if o.right then o.right(bb, x + self.inner, y + S(8)) end
        bb:paintRect(x, y + h - 1, self.inner, 1, GRAY_D())
    end }
    self.y = self.y + h
end

--- Interruptor liga/desliga desenhado em (x, y).
local function toggle(bb, x, y, on)
    local w, h = S(46), S(26)
    if on then fill(bb, x, y, w, h, BLACK, floor(h / 2))
    else fill(bb, x, y, w, h, GRAY_D(), floor(h / 2)) end
    local k = h - S(6)
    fill(bb, on and (x + w - k - S(3)) or (x + S(3)), y + S(3), k, k, WHITE, floor(k / 2))
    return w, h
end

--- Linha com título, explicação e interruptor à direita.
function Setup:toggleRow(label, sub, on, tap)
    local tw_w = self.inner - S(62)
    local tw = self:boxw(label, self.f_body, tw_w)
    local sw = sub and self:boxw(sub, self.f_small, tw_w, GRAY_TEXT())
    local h = tw:getSize().h + (sw and sw:getSize().h + S(2) or 0) + S(16)
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, tap = tap, draw = function(bb, x, y)
        tw:paintTo(bb, x, y + S(8))
        if sw then sw:paintTo(bb, x, y + S(8) + tw:getSize().h + S(2)) end
        toggle(bb, x + self.inner - S(46), y + floor((h - S(26)) / 2), on)
        bb:paintRect(x, y + h - 1, self.inner, 1, GRAY_D())
    end }
    self.y = self.y + h
end

--- Controle segmentado: { { text, selected, tap }, ... }
function Setup:segmented(opts)
    local h = S(38)
    local n = #opts
    local cell = floor(self.inner / n)
    local tws, chosen = {}, nil
    for i, o in ipairs(opts) do tws[i] = self:textw(o.text, self.f_h2, cell - S(8), o.selected and WHITE or BLACK) end
    for i, o in ipairs(opts) do
        local x = self.pad + (i - 1) * cell
        local w = (i == n) and (self.inner - (n - 1) * cell) or cell
        local it = { x = x, y = self.y, w = w, h = h, tap = o.tap, draw = function(bb, ax, ay)
            if o.selected then
                -- Nas pontas, o canto de fora acompanha a borda arredondada.
                local half = floor(w / 2)
                fill(bb, ax, ay, w, h, BLACK, (i == 1 or i == n) and S(8) or 0)
                if i == 1 and n > 1 then fill(bb, ax + half, ay, w - half, h, BLACK, 0)
                elseif i == n and n > 1 then fill(bb, ax, ay, half, h, BLACK, 0) end
            end
            local tw = tws[i]
            tw:paintTo(bb, ax + floor((w - tw:getSize().w) / 2), ay + floor((h - tw:getSize().h) / 2))
            if i > 1 then bb:paintRect(ax, ay, lw(), h, BLACK) end
        end }
        self:add(it)
        if o.selected then chosen = it end
    end
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, x, y)
        border(bb, x, y, self.inner, h, strong(), BLACK, S(8))
    end }
    self.y = self.y + h + S(10)
    return chosen
end

--- Botão no meio do conteúdo. o.half = "left" | "right" para dois lado a lado.
function Setup:button(text, tap, o)
    o = o or {}
    local h = S(o.h or 40)
    local w, x = self.inner, self.pad
    if o.half then
        w = floor((self.inner - S(10)) / 2)
        if o.half == "right" then x = self.pad + self.inner - w end
    end
    local tw = self:textw(text, o.face or self.f_body, w - S(12), BLACK)
    self:add{ x = x, y = self.y, w = w, h = h, tap = tap, draw = function(bb, ax, ay)
        fill(bb, ax, ay, w, h, WHITE, S(10)); border(bb, ax, ay, w, h, lw(), GRAY_D(), S(10))
        tw:paintTo(bb, ax + floor((w - tw:getSize().w) / 2), ay + floor((h - tw:getSize().h) / 2))
    end }
    if o.half ~= "left" then self.y = self.y + h + S(8) end
end

--- Etiquetas pequenas lado a lado (nomes dos tipos, ideias de etiqueta).
function Setup:chips(texts, o)
    o = o or {}
    local x = o.x or self.pad
    local right = o.right or (self.pad + self.inner)
    local h = S(26)
    local line_y = self.y
    for _i, c in ipairs(texts) do
        local text = type(c) == "table" and c.text or c
        local tap = type(c) == "table" and c.tap or nil
        local dot = type(c) == "table" and c.color or nil
        local tw = self:textw(text, self.f_small, right - (o.x or self.pad))
        local dw = dot and S(16) or 0
        local w = tw:getSize().w + S(16) + dw
        if x + w > right and x > (o.x or self.pad) then
            x = o.x or self.pad
            line_y = line_y + h + S(6)
        end
        local cx, cy = x, line_y
        self:add{ x = cx, y = cy, w = w, h = h, tap = tap, draw = function(bb, ax, ay)
            border(bb, ax, ay, w, h, lw(), BLACK, floor(h / 2))
            if dot then
                local d = S(10)
                fill(bb, ax + S(8), ay + floor((h - d) / 2), d, d, dot, floor(d / 2))
            end
            tw:paintTo(bb, ax + S(8) + dw, ay + floor((h - tw:getSize().h) / 2))
        end }
        x = x + w + S(6)
    end
    self.y = line_y + h + S(o.after or 10)
end

--- Amostra de texto com o disfarce de uma categoria (como aparece no livro).
function Setup:paintSample(bb, tw, x, y, mask, color)
    local s = tw:getSize()
    local rect = { x = x, y = y, w = s.w, h = s.h }
    local th = max(1, S(2))
    if mask == "highlighter" then
        Draw.paint(bb, x - S(2), y, s.w + S(4), s.h, color, GRAY_D())
    elseif mask == "invert" then
        fill(bb, x - S(2), y, s.w + S(4), s.h, BLACK, 0)
    end
    tw.fgcolor = mask == "invert" and WHITE or BLACK
    tw:paintTo(bb, x, y)
    if mask == "underline" then
        Draw.paint(bb, x, y + s.h - th, s.w, th, color)
    elseif mask == "strike" then
        Draw.paint(bb, x, y + floor(s.h * 0.55), s.w, th, color)
    elseif mask ~= "highlighter" and mask ~= "invert" and mask ~= "none" then
        Draw.line(bb, rect, mask, color, function() end, { margin_x = x - S(2), bar_gap = S(4) })
    end
end

--- Cor de amostra de um tipo: a do primeiro rótulo dele.
--- Cor das amostras de disfarce: sempre roxo (escolha de dd-bug), seja qual for a primeira cor dos rótulos.
function Setup:typeColor(_t)
    return self:colorValue("purple")
end

-- Telas --------------------------------------------------------------------------------------

function Setup:build()
    self:freeWidgets()
    self.items, self.flexes = {}, {}
    self.pad = S(22)
    self.inner = self.W - 2 * self.pad
    self.y = S(4)
    self.footer = nil
    local fn = self["screen" .. self.screen]
    fn(self)
    self.content_h = self.y
    self.header_h = (self.screen == 1 or self.adjust) and S(10) or S(44)
    self.footer_h = S(84)
    local view = self.H - self.header_h - self.footer_h
    if self.content_h > view then
        -- Uma faixa a mais em cima dos botões, para o aviso de "ver mais".
        self.footer_h = self.footer_h + S(22)
        view = self.H - self.header_h - self.footer_h
    end
    self:spread(view - self.content_h - S(6))
    self.max_scroll = max(0, self.content_h - view)
    self.scroll = max(0, min(self.scroll, self.max_scroll))
    -- Textos fixos do cabeçalho e do rodapé.
    self.more_tw = self:textw(tr("s_more_below"), self.f_small, self.inner, GRAY_TEXT())
    if self.footer then
        local lb, rb = self:footerBoxes()
        -- Texto comprido (ou letra larga): diminui até caber no botão.
        local function fit(text, w, color)
            for _i, f in ipairs({ self.f_button, self.f_h2, UIFont.face(13, true) }) do
                if self:textw(text, f, nil, color):getSize().w <= w then return self:textw(text, f, w, color) end
            end
            return self:textw(text, UIFont.face(11, true), w, color)
        end
        if self.footer.left then self.footer.left_tw = fit(self.footer.left.text, lb.w - S(16)) end
        if self.footer.right then self.footer.right_tw = fit(self.footer.right.text, rb.w - S(16), WHITE) end
    end
end

function Setup:go(n)
    self.screen = max(1, min(LAST, n))
    self.scroll = 0
    self:rebuild()
end

function Setup:nextScreen()
    self:go(self.screen + 1)
end

function Setup:rebuild()
    self:build()
    self:repaint()
end

function Setup:footerNav(right_text, right_tap, left_text, left_tap)
    self.footer = {
        left = { text = left_text or tr("s_back"), tap = left_tap or function() self:go(self.screen - 1) end },
        right = { text = right_text or tr("s_next"), tap = right_tap or function() self:nextScreen() end },
    }
end

-- 1 · Boas-vindas: leitura ativa, "por baixo é tudo do KOReader" e o idioma.
function Setup:screen1()
    self:gap(8)
    -- O símbolo e o nome lado a lado, no meio.
    local isz = S(36)
    local icon = self:keep(IconWidget:new{ file = self.plugin and (self.plugin.path .. "/icons/konnotation_highlighter.svg"),
        icon = not self.plugin and "appbar.textsize" or nil, width = isz, height = isz, alpha = true })
    local name = self:textw(tr("plugin_name"), self.f_title, self.inner - isz - S(10))
    local nh, all = name:getSize().h, isz + S(10) + name:getSize().w
    local hh = max(isz, nh)
    self:add{ x = floor((self.W - all) / 2), y = self.y, w = all, h = hh, draw = function(bb, x, y)
        icon:paintTo(bb, x, y + floor((hh - isz) / 2))
        name:paintTo(bb, x + isz + S(10), y + floor((hh - nh) / 2))
    end }
    self.y = self.y + hh + S(10)
    self:flex()
    self:para(tr("w1_lead"), { after = 6 })
    -- O que dá pra fazer: um ícone do próprio plugin, uma frase para cada coisa e, nos disfarces e
    -- nas figurinhas, uma amostra de verdade.
    for _i, it in ipairs({ { "konnotation_highlighter", "w1_mark" }, { "margin-sparkle", "w1_masks", self.maskStrip },
            { "ui-note-pencil", "w1_note" }, { "ui-sticker", "w1_sticker", self.stickerStrip },
            { "ui-magnifying-glass", "w1_find" } }) do
        self:flex()
        self:iconPara(it[1], tr(it[2]))
        if it[3] then it[3](self) end
    end
    self:flex()
    self:gap(4)
    self:para(tr("w1_koreader"), { after = 8, face = self.f_small })
    self:flex()
    if self.plugin and self.plugin.setLanguage then
        local v = self.plugin:setting("konnotation_lang")
        self:row(tr("lang"), (v == nil or v == "auto") and tr("lang_auto") or I18n.languageName(v),
            function() self:chooseLanguage() end)
        self:gap(6)
    end
    self.footer = {
        split = 0.62,
        left = { text = tr("s1_default"), tap = function()
            if not self.first_run then return self:close() end
            -- O que foi mexido nas outras telas não conta: vale o padrão mesmo.
            self.model:choose(self.store:defaultId())
            self.model.options = Model.copy(self.options or {})
            self.o = self.model.options
            self:finish()
        end },
        right = { text = tr("s1_start"), tap = function() self:go(2) end },
    }
end

--- Alguns disfarces, cada um vestindo o próprio nome.
function Setup:maskStrip()
    local x0, gap = self.pad + S(34), S(20)
    local right, x, list, h = self.pad + self.inner, x0, {}, 0
    for _i, mask in ipairs({ "wavy", "stripes2", "frame", "zigzag", "dashed", "dotted" }) do
        local tw = self:textw(tr("d_" .. mask), self.f_serif, self.inner)
        local sz = tw:getSize()
        if x + sz.w > right then break end
        list[#list + 1] = { x = x - x0, tw = tw, mask = mask }
        x, h = x + sz.w + gap, max(h, sz.h)
    end
    local color = self:typeColor()
    self:add{ x = x0, y = self.y, w = right - x0, h = h + S(6), draw = function(bb, ax, ay)
        for _i, m in ipairs(list) do self:paintSample(bb, m.tw, ax + m.x, ay, m.mask, color) end
    end }
    self.y = self.y + h + S(12)
end

--- Algumas figurinhas do primeiro pacote (sem pacote, fica só a frase).
function Setup:stickerStrip()
    if not (self.plugin and self.plugin.stickerPacks) then return end
    local ok, list = pcall(function()
        local Image = require("konnotation/stickerimage")
        local pack = self.plugin:stickerPacks()[1]
        if not pack then return {} end
        local wanted, picked = { celebrating = 1, enchanted = 2, crying = 3, excited = 4, ["thumbs-up"] = 5 }, {}
        for _i, item in ipairs(pack.items) do
            local n = wanted[item.name]
            if n then picked[n] = item end
        end
        for n = 1, 5 do picked[n] = picked[n] or pack.items[n] end
        local out = {}
        for n = 1, 5 do
            local img = picked[n] and Image.get(picked[n], S(42), S(42))
            if img then out[#out + 1] = img end
        end
        return out
    end)
    if not ok or #list == 0 then return end
    local x0 = self.pad + S(34)
    self:add{ x = x0, y = self.y, w = self.inner - S(34), h = S(42), draw = function(bb, ax, ay)
        for i, img in ipairs(list) do
            require("konnotation/stickerimage").paint(bb, img, ax + (i - 1) * S(58), ay)
        end
    end }
    self.y = self.y + S(48)
end

-- 2 · Ponto de partida
function Setup:screen2()
    self:title(tr("s3_title"))
    self:para(tr("s3_sub"), { color = GRAY_TEXT(), after = 12 })
    local list = {}
    -- O Vanilla+ e o "Começar em branco" têm o mesmo conteúdo: um cartão só, no fim.
    -- Se a pessoa mudou o Vanilla+, a versão dela aparece à parte.
    local vanilla = not self.store:isModified(Store.FALLBACK_DEFAULT) and self.store:get(Store.FALLBACK_DEFAULT)
    for _i, p in ipairs(self.store:list()) do
        if p.id ~= "legacy" and p ~= vanilla then list[#list + 1] = p end
    end
    for _i, p in ipairs(list) do
        local id = p.id
        local tap = function()
            if self.model.blank or self.model.preset_id ~= id then
                self.model:choose(id)
                local first = self.model:enabledTypes()[1]
                self.sel_slot = first and first.slot
            end
            self:rebuild()
        end
        self:startCard{ selected = not self.model.blank and self.model.preset_id == id, tap = tap }
        local name = self:t(p.name)
        if p.modified then name = name .. " (" .. tr("modified") .. ")" end
        if self.store:fromUserFolder(id) then name = name .. "   [" .. tr("s3_from_folder") .. "]" end
        local nx = self:cx()
        if p.icon and self.plugin then
            local isz = S(18)
            local icon = self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/" .. (Draw.ICON_FILE[p.icon] or p.icon) .. ".svg",
                width = isz, height = isz, alpha = true })
            local fh = self.f_h2.size or isz
            self:add{ x = nx, y = self.y, w = isz, h = isz, draw = function(bb, x, y)
                icon:paintTo(bb, x, y + max(0, floor((fh * 1.3 - isz) / 2)))
            end }
            nx = nx + isz + S(8)
        end
        self:para(name, { x = nx, w = self:cw() - (nx - self:cx()), face = self.f_h2, after = 2 })
        local credit = Preset.credit(p)
        if credit then self:para(tr("by_author", credit), { x = self:cx(), w = self:cw(), face = self.f_small, color = GRAY_TEXT(), after = 2 }) end
        local desc = self:t(p.description)
        if desc ~= "" then self:para(desc, { x = self:cx(), w = self:cw(), face = self.f_small, color = GRAY_TEXT(), after = 6 }) end
        local names = {}
        for _j, t in ipairs(Preset.enabledTypes(p)) do names[#names + 1] = self:t(t.name) end
        self:chips(names, { x = self:cx(), right = self:cx() + self:cw(), after = 6 })
        self:colorDots(Preset.enabledTypes(p)[1])
        self:endCard()
    end
    self:startCard{ selected = self.model.blank == true, tap = function()
        if not self.model.blank then
            self.model:startBlank()
            self.sel_slot = 1
        end
        self:rebuild()
    end }
    self:para(tr("s3_blank") .. (vanilla and ("  ·  " .. self:t(vanilla.name)) or ""), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
    self:para(tr("s3_blank_sub"), { x = self:cx(), w = self:cw(), face = self.f_small, color = GRAY_TEXT(), after = vanilla and 6 or 0 })
    if vanilla then
        local names = {}
        for _j, t in ipairs(Preset.enabledTypes(vanilla)) do names[#names + 1] = self:t(t.name) end
        self:chips(names, { x = self:cx(), right = self:cx() + self:cw(), after = 6 })
        self:colorDots(Preset.enabledTypes(vanilla)[1])
    end
    self:endCard()
    self:startCard{ tap = function() self:browse() end }
    self:para(tr("s3_browse"), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
    self:para(tr("s3_browse_sub"), { x = self:cx(), w = self:cw(), face = self.f_small, color = GRAY_TEXT(), after = 0 })
    self:endCard()
    self:footerNav()
end

function Setup:browse()
    local ok, PathChooser = pcall(require, "ui/widget/pathchooser")
    if not ok then return end
    local start = G_reader_settings and G_reader_settings:readSetting("lastdir") or "/"
    UIManager:show(PathChooser:new{
        select_directory = false,
        select_file = true,
        path = start,
        file_filter = function(f) return f:match("%.[Jj][Ss][Oo][Nn]$") ~= nil end,
        onConfirm = function(path) self:importPreset(path) end,
    })
end

function Setup:importPreset(path)
    local p, err = self.store:loadFile(path)
    if not p then
        UIManager:show(InfoMessage:new{ text = tr("s3_import_bad", err) })
        return
    end
    local f = io.open(path, "rb")
    local text = f and f:read("*a")
    if f then f:close() end
    local dest = self.user_dir .. "/" .. (path:match("([^/]+)$") or (p.id .. ".json"))
    local okw, werr = self.model.write_file(dest, text or "")
    if not okw then
        UIManager:show(InfoMessage:new{ text = tr("s11_save_failed", werr) })
        return
    end
    self.store:load()
    self.model:choose(p.id)
    local first = self.model:enabledTypes()[1]
    self.sel_slot = first and first.slot
    UIManager:show(InfoMessage:new{ text = tr("s3_import_ok", self:t(p.name)), timeout = 2 })
    self:rebuild()
end

--- As cores dos rótulos de uma categoria, em bolinhas (prévia das cores do preset).
function Setup:colorDots(t)
    if not t or not t.labels or #t.labels == 0 then return end
    local d, gap = S(14), S(6)
    local x = self:cx()
    for _i, l in ipairs(t.labels) do
        local c = self:colorValue(l.key or l.color)
        self:add{ x = x, y = self.y, w = d, h = d, draw = function(bb, ax, ay) fill(bb, ax, ay, d, d, c, floor(d / 2)) end }
        x = x + d + gap
    end
    self.y = self.y + d + S(4)
end

-- 3 · Suas categorias: um cartão para cada. Em cima, ligar e escolher o disfarce; embaixo, os rótulos.
function Setup:screen3()
    self:title(tr("s5_title"))
    self:para(tr("w3_sub"), { color = GRAY_TEXT(), after = 10 })
    for _i, t in ipairs(self.model:types()) do
        local slot = t.slot
        local on = t.enabled ~= false
        self:flex(16)
        local x0, w0 = self:cx(), self:cw()
        self:startCard()
        self.y = self.y - S(8)
        local h, tx = S(44), S(58)
        local name = self:textw(self:t(t.name), self.f_h2, floor(w0 * 0.22), on and BLACK or GRAY_TEXT())
        local sample = self:textw(tr("s2_sample"), self.f_serif, floor(w0 * 0.36))
        local value = self:textw(tr("d_" .. t.mask) .. "  ›", self.f_small, floor(w0 * 0.33), GRAY_TEXT())
        local color = self:typeColor(t)
        self:add{ x = x0, y = self.y, w = tx, h = h, tap = function()
            local ok, err = self.model:setEnabled(slot, not on)
            if not ok and err then self:warn("s5_" .. err) end
            self:rebuild()
        end, draw = function(bb, x, y) toggle(bb, x, y + floor((h - S(26)) / 2), on) end }
        -- Nome, amostra do disfarce e o disfarce (tocar troca)
        self:add{ x = x0 + tx, y = self.y, w = w0 - tx, h = h,
            tap = on and function() self:chooseMask(slot) end or nil,
            draw = function(bb, x, y)
                name:paintTo(bb, x, y + floor((h - name:getSize().h) / 2))
                if on then
                    self:paintSample(bb, sample, x + floor(w0 * 0.24), y + floor((h - sample:getSize().h) / 2), t.mask, color)
                    value:paintTo(bb, x + w0 - tx - value:getSize().w, y + floor((h - value:getSize().h) / 2))
                end
            end }
        self.y = self.y + h
        if on then self:labelsRow(t, x0, w0) end
        self:endCard()
        self.y = self.y - S(4)
    end
    self:footerNav()
end

--- Os rótulos de uma categoria (cor e nome) e um botão com lápis que abre a edição deles.
function Setup:labelsRow(t, x0, w0)
    local slot = t.slot
    local edit = self:textw(tr("w3_edit_labels"), self.f_small, floor(w0 * 0.45))
    local isz, bh = S(16), S(32)
    local icon = self.plugin and self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/ui-note-pencil.svg",
        width = isz, height = isz, alpha = true })
    local bw = edit:getSize().w + S(20) + (icon and isz + S(6) or 0)
    local right = x0 + w0 - bw - S(10)
    local tap = function() self:openOverview(3, slot) end
    -- Quantos rótulos cabem na linha; os outros viram "+3".
    local list, x, d = {}, x0, S(12)
    local labels = {}
    for _i, c in ipairs(Palette.slots) do
        local l = self.model:label(slot, c.key)
        if l then labels[#labels + 1] = { key = c.key, text = self:t(l.label) } end
    end
    local shown = 0
    for i, l in ipairs(labels) do
        local tw = self:textw(l.text, self.f_small, S(150))
        local w = d + S(4) + tw:getSize().w
        local rest = i < #labels and S(30) or 0
        if x + w + rest > right then break end
        list[#list + 1] = { x = x - x0, tw = tw, c = self:colorValue(l.key) }
        x = x + w + S(10)
        shown = i
    end
    local more = shown < #labels and self:textw("+" .. (#labels - shown), self.f_small, S(30), GRAY_TEXT())
    local more_x = x - x0
    self:add{ x = x0, y = self.y, w = w0 - bw, h = bh, tap = tap, draw = function(bb, ax, ay)
        for _i, l in ipairs(list) do
            fill(bb, ax + l.x, ay + floor((bh - d) / 2), d, d, l.c, floor(d / 2))
            l.tw:paintTo(bb, ax + l.x + d + S(4), ay + floor((bh - l.tw:getSize().h) / 2))
        end
        if more then more:paintTo(bb, ax + more_x, ay + floor((bh - more:getSize().h) / 2)) end
    end }
    self:add{ x = x0 + w0 - bw, y = self.y, w = bw, h = bh, tap = tap, draw = function(bb, ax, ay)
        border(bb, ax, ay, bw, bh, lw(), BLACK, S(8))
        local cx = ax + S(10)
        if icon then icon:paintTo(bb, cx, ay + floor((bh - isz) / 2)); cx = cx + isz + S(6) end
        edit:paintTo(bb, cx, ay + floor((bh - edit:getSize().h) / 2))
    end }
    self.y = self.y + bh + S(6)
end

--- Abre a visão geral do preset dentro da configuração rápida; "Voltar" volta pra tela `back`.
function Setup:openOverview(back, slot)
    self.ov_back = back
    if slot then self.sel_slot = slot end
    self.screen = OVERVIEW
    self.scroll = 0
    self:rebuild()
end

-- 4 · A margem: quando os símbolos aparecem e o que fazer com as figurinhas em margem estreita.
function Setup:screen4()
    self:title(tr("w4_title"))
    self:para(tr("w4_sub"), { color = GRAY_TEXT(), after = 14 })
    self:flex(20)
    self:tip("margin-star", tr("w4_symbols"), self.f_h2)
    self:gap(4)
    local space = self.o.margin_space or "auto"
    local opts = {}
    for _i, v in ipairs({ "auto", "always", "never" }) do
        opts[#opts + 1] = { text = tr("sp_" .. v), selected = space == v,
            tap = function() self.o.margin_space = v; self:rebuild() end }
    end
    self:segmented(opts)
    self:para(tr("w4_sp_" .. space), { face = self.f_small, after = 6 })
    self:flex(28)
    self:gap(12)
    self:tip("ui-sticker", tr("w4_stickers"), self.f_h2)
    self:toggleRow(tr("stk_fit"), tr("w4_fit_sub"), self.o.sticker_fit ~= false, function()
        self.o.sticker_fit = self.o.sticker_fit == false
        self:rebuild()
    end)
    self:flex(16)
    self:gap(6)
    self:para(tr("w4_room"), { after = 0 })
    self:para(tr("w4_room_sub"), { face = self.f_small, color = GRAY_TEXT(), after = 2 })
    local side = self.o.sticker_side or "ask"
    for _i, v in ipairs({ "ask", "both", "left", "right", "keep" }) do
        self:radio(tr(v == "both" and "stk_side_both_menu" or "stk_side_" .. v), nil, side == v,
            function() self.o.sticker_side = v; self:rebuild() end)
    end
    self:footerNav()
end

-- 5 · Tudo pronto: como marcar, o preset resumido (tocar abre a visão geral) e o que mais vale saber.
function Setup:screen5()
    self:title(tr("s11_title"))
    self:para(tr("w5_path"), { face = self.f_h2, after = 8 })
    self:flex(12)
    self:presetSummary()
    self:flex(16)
    if self.has_bookorbit then self:tip("ui-book-open", tr("w5_tip_sync")) end
    self:tip("konnotation_highlighter", tr("w5_menu"))
    self:flex(16)
    self:gap(6)
    -- Preset criado do zero: pergunta se quer registrar autoria com um apelido.
    if self.model.blank and not self.model:isPlainVanilla() then
        local author = self.model.draft.author
        self:button(author and tr("w5_author_set", author) or tr("w5_author_btn"), function()
            self:ask(tr("w5_author_ask"), author or "", function(v)
                self.model:setAuthor(v)
                self:rebuild()
            end, { description = tr("w5_author_tip"), limit = Preset.MAX_AUTHOR })
        end)
        self:para(tr("w5_author_sub"), { face = self.f_small, color = GRAY_TEXT(), after = 10 })
    end
    self.footer = {
        left = { text = tr("s_back"), tap = function() self:go(4) end },
        right = { text = tr("s11_finish"), tap = function() self:finish() end },
    }
end

--- Uma frase curta com um ícone pequeno.
function Setup:tip(file, text, face)
    local isz = S(18)
    local tw = self:boxw(text, face or self.f_small, self.inner - isz - S(10))
    local h = max(isz, tw:getSize().h)
    local icon = self.plugin and self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/" .. file .. ".svg",
        width = isz, height = isz, alpha = true })
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, x, y)
        if icon then icon:paintTo(bb, x, y) end
        tw:paintTo(bb, x + isz + S(10), y)
    end }
    self.y = self.y + h + S(6)
end

--- O preset resumido: cada categoria com o disfarce dela e os rótulos em até 2 linhas.
function Setup:presetSummary()
    local shown = self.model:isPlainVanilla() and self.store:get(Store.FALLBACK_DEFAULT) or self.model.draft
    local pname = self:t(shown.name)
    local credit = Preset.credit(shown)
    self:startCard{ selected = true }
    local x0, w0 = self:cx(), self:cw()
    self:para(pname .. (credit and ("  ·  " .. tr("by_author", credit)) or ""), { x = x0, w = w0, face = self.f_h2, after = 6 })
    local d, lh = S(11), S(21)
    for _i, t in ipairs(self.model:enabledTypes()) do
        local slot = t.slot
        local name = self:textw(self:t(t.name), self.f_h2, w0 - S(8))
        local nh = name:getSize().h
        local color = self:typeColor(t)
        local dots, x, row = {}, 0, 0
        for _j, c in ipairs(Palette.slots) do
            local l = self.model:label(slot, c.key)
            if l then
                local tw = self:textw(self:t(l.label), self.f_small, S(150))
                local w = d + S(4) + tw:getSize().w
                if x > 0 and x + w > w0 then x, row = 0, row + 1 end
                dots[#dots + 1] = { x = x, y = row * lh, tw = tw, c = self:colorValue(c.key) }
                x = x + w + S(9)
            end
        end
        local h = S(7) + nh + S(5) + (row + 1) * lh + S(5)
        self:add{ x = x0, y = self.y, w = w0, h = h, tap = function() self:openOverview(4, slot) end, draw = function(bb, ax, ay)
            bb:paintRect(ax, ay, w0, 1, GRAY_D())
            self:paintSample(bb, name, ax + S(2), ay + S(7), t.mask, color)
            for _j, o in ipairs(dots) do
                local oy = ay + S(7) + nh + S(5) + o.y
                fill(bb, ax + o.x, oy + floor((lh - d) / 2), d, d, o.c, floor(d / 2))
                o.tw:paintTo(bb, ax + o.x + d + S(4), oy + floor((lh - o.tw:getSize().h) / 2))
            end
        end }
        self.y = self.y + h
    end
    self:para(tr("w5_tap"), { x = x0, w = w0, face = self.f_small, color = GRAY_TEXT(), after = 2,
        tap = function() self:openOverview(4) end })
    self:endCard()
end

--- Caixa de texto para editar um campo.
function Setup:ask(title, value, on_save, o)
    o = o or {}
    local InputDialog = require("ui/widget/inputdialog")
    local d
    d = InputDialog:new{
        title = title,
        input = value or "",
        description = o.description,
        buttons = { {
            { text = tr("cancel"), id = "close", callback = function() UIManager:close(d) end },
            { text = tr("s_save"), is_enter_default = true, callback = function()
                local v = d:getInputText()
                local n = o.limit and Preset.tooLong(v, o.limit)
                if n then return self:tooLong(n, o.limit, "too_long") end
                UIManager:close(d)
                on_save(v)
            end },
        } },
    }
    UIManager:show(d)
    d:onShowKeyboard()
end

--- Uma janela com vários campos (nome e texto). fields: { { value =, label =, limit =, limit_key = } }.
function Setup:askFields(title, fields, on_save)
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local list = {}
    for _i, f in ipairs(fields) do
        list[#list + 1] = { text = f.value or "", hint = f.label,
            description = f.label .. (f.limit and (" · " .. tr("support_limit", f.limit)) or "") }
    end
    local d
    d = MultiInputDialog:new{
        title = title,
        fields = list,
        buttons = { {
            { text = tr("cancel"), id = "close", callback = function() UIManager:close(d) end },
            { text = tr("s_save"), is_enter_default = true, callback = function()
                local v = d:getFields()
                for i, f in ipairs(fields) do
                    local n = f.limit and Preset.tooLong(v[i] or "", f.limit)
                    if n then return self:tooLong(n, f.limit, f.limit_key) end
                end
                UIManager:close(d)
                on_save(v)
            end },
        } },
    }
    UIManager:show(d)
    d:onShowKeyboard()
end

--- Texto comprido demais pra uma linha do painel: avisa e deixa a caixa aberta.
function Setup:tooLong(n, max, key)
    UIManager:show(InfoMessage:new{ text = tr(key, n, max), timeout = 4 })
end

function Setup:warn(key)
    UIManager:show(InfoMessage:new{ text = tr(key), timeout = 3 })
end

function Setup:typeTabs()
    local opts = {}
    local types = self.model:enabledTypes()
    local found = false
    for _i, t in ipairs(types) do if t.slot == self.sel_slot then found = true end end
    if not found then self.sel_slot = types[1] and types[1].slot end
    for _i, t in ipairs(types) do
        local slot = t.slot
        opts[#opts + 1] = { text = self:t(t.name), selected = slot == self.sel_slot,
            tap = function() self.sel_slot = slot; self:rebuild() end }
    end
    return self:segmented(opts)
end

--- Idioma do plugin: vale na hora, para as telas seguintes também.
function Setup:chooseLanguage()
    local cur = self.plugin:setting("konnotation_lang")
    local d
    local rows = {}
    local opts = { { "auto", tr("lang_auto") } }
    for _i, l in ipairs(I18n.available()) do opts[#opts + 1] = { l.code, l.name } end
    for _i, o in ipairs(opts) do
        rows[#rows + 1] = { {
            text = (cur == o[1] and "✓ " or "    ") .. o[2],
            align = "left",
            callback = function()
                UIManager:close(d)
                self.plugin:setLanguage(o[1])
                self.lang = I18n.lang(); self.model.lang = self.lang
                self:rebuild()
            end,
        } }
    end
    d = ButtonDialog:new{ title = tr("lang"), title_align = "center", buttons = rows }
    UIManager:show(d)
end

function Setup:chooseMask(slot)
    self.draw_slot = slot
    self.draw_back = self.screen
    self.screen = MASKS
    self.scroll = 0
    self:rebuild()
end

-- 13 · Escolher o disfarce de uma categoria: todos os disfarces em três colunas, cada um com
-- a amostra já desenhada e o nome embaixo. O atual fica com a borda grossa. Tocar escolhe
-- e volta pra tela de antes.
function Setup:screen13()
    local slot = self.draw_slot
    local t = self.model:type(slot)
    local back = function() self.screen = self.draw_back or 3; self.scroll = 0; self:rebuild() end
    if self.mask_only then back = function() self:close() end end
    if not t then return self.mask_only and nil or back() end
    self:title(self:t(t.name))
    self:para(tr("draw_pick_sub"), { color = GRAY_TEXT(), after = 10 })
    local color = self:typeColor(t)
    local gap = S(6)
    local cw = floor((self.inner - 2 * gap) / 3)
    local ch = S(53)
    for i, name in ipairs(MASK_ORDER) do
        local col = (i - 1) % 3
        local x = self.pad + col * (cw + gap)
        local sel = t.mask == name
        local sample = self:textw(tr("s2_sample"), self.f_serif, cw - S(12))
        local label = self:textw(tr("d_" .. name), self.f_small, cw - S(8), sel and BLACK or GRAY_TEXT())
        self:add{ x = x, y = self.y, w = cw, h = ch,
            tap = function()
                -- Sem disfarce a marcação some do texto: avisa e recomenda um ícone na margem.
                local function warn_none()
                    if name == "none" and t.mask ~= "none" then
                        UIManager:show(InfoMessage:new{ text = tr("mask_none_warn") })
                    end
                end
                if self.mask_only then
                    -- Pelo menu: quem abriu grava (e redesenha o livro).
                    self:close()
                    if self.on_mask then self.on_mask(name) end
                    warn_none()
                    return
                end
                warn_none()
                self.model:setMask(slot, name)
                back()
            end,
            draw = function(bb, ax, ay)
                fill(bb, ax, ay, cw, ch, WHITE, S(8))
                local ss, ls = sample:getSize(), label:getSize()
                local top = ay + floor((ch - ss.h - S(4) - ls.h) / 2)
                self:paintSample(bb, sample, ax + floor((cw - ss.w) / 2), top, name, color)
                label:paintTo(bb, ax + floor((cw - ls.w) / 2), top + ss.h + S(4))
                bb:paintBorder(ax, ay, cw, ch, sel and max(2, S(3)) or 1, sel and BLACK or GRAY_D(), S(8))
            end }
        if col == 2 or i == #MASK_ORDER then self.y = self.y + ch + gap end
    end
    self.footer = { left = { text = tr("s_back"), tap = back } }
end

-- 12 · Visão geral do preset: as categorias (uma aba cada), com o nome, o disfarce e o texto
-- delas, e os rótulos com o texto de cada um. Tocar ou segurar num nome ou texto abre a edição.
-- Fica fora do caminho da configuração rápida: abre pela aba ("Visão geral do preset"), pelo
-- gesto do guia ou pelo lápis de uma categoria. O miolo aparece também na última tela.
function Setup:screen12()
    self:overviewBody()
    self:supportFooter()
end

--- O miolo da visão geral (também na última tela da configuração rápida).
function Setup:overviewBody()
    local pname = self.model.draft and self:t(self.model.draft.name) or ""
    -- O nome do preset: tocar ou segurar renomeia.
    local rename = function()
        self:ask(tr("ov_rename"), pname, function(v)
            local ok = self.model:setPresetName(v and v:gsub("^%s+", ""):gsub("%s+$", "") or "", self.lang)
            if not ok then return self:warn("s5_name_needed") end
            self:rebuild()
        end)
    end
    -- Uma linha só: o nome do preset (o título da tela) e, à direita, de quem é.
    local credit = self.model.draft and Preset.credit(self.model.draft)
    local by = credit and self:textw(tr("by_author", credit), self.f_small, floor(self.inner * 0.4), GRAY_TEXT())
    local by_w = by and by:getSize().w + S(12) or 0
    local head = self:textw(pname, self.f_title, self.inner - by_w)
    local hh = head:getSize().h
    self:add{ x = self.pad, y = self.y, w = self.inner, h = hh, tap = rename, hold = rename, draw = function(bb, x, y)
        head:paintTo(bb, x, y)
        if by then by:paintTo(bb, x + self.inner - by:getSize().w, y + floor((hh - by:getSize().h) * 0.65)) end
    end }
    self.y = self.y + hh + S(8)
    local tab = self:typeTabs()
    local slot = self.sel_slot
    local t = self.model:type(slot)
    if not t then return end
    -- Um rótulo: cor, nome e texto. w = largura do cartão.
    local function card(title, sub, color, w)
        -- Sem lápis: tocar ou segurar no cartão já muda (o aviso fica no fim da tela).
        local tx = S(26)
        local tw_w = w - tx - S(4)
        local name = self:textw(title, self.f_body, tw_w)
        local body = self:boxw(sub ~= "" and sub or tr("sup_empty"), self.f_small, tw_w, sub ~= "" and BLACK or GRAY_TEXT())
        local h = S(6) + name:getSize().h + S(1) + body:getSize().h + S(6)
        local function draw(bb, x, y)
            fill(bb, x, y + S(8), S(18), S(18), color, S(4))
            name:paintTo(bb, x + tx, y + S(6))
            body:paintTo(bb, x + tx, y + S(6) + name:getSize().h + S(1))
        end
        return h, draw
    end
    -- Dois cartões lado a lado (os rótulos ficam em 2 colunas).
    local function pair(a, b)
        local gap = S(10)
        local cw = floor((self.inner - gap) / 2)
        local ha, da = card(a.title, a.sub, a.color, cw)
        local hb, db
        if b then hb, db = card(b.title, b.sub, b.color, cw) end
        local h = math.max(ha, hb or 0)
        self:add{ x = self.pad, y = self.y, w = cw, h = h, tap = a.tap, hold = a.tap, draw = function(bb, x, y)
            da(bb, x, y)
            bb:paintRect(x, y + h - 1, cw, 1, GRAY_D())
        end }
        if b then
            self:add{ x = self.pad + cw + gap, y = self.y, w = cw, h = h, tap = b.tap, hold = b.tap, draw = function(bb, x, y)
                db(bb, x, y)
                bb:paintRect(x, y + h - 1, cw, 1, GRAY_D())
            end }
        end
        self.y = self.y + h
    end
    -- A categoria: só o texto dela (o nome já está na aba). Tocar no texto ou na aba escolhida muda os dois.
    local edit_category = function()
        self:askFields(self:t(t.name), {
            { value = self:t(t.name), label = tr("ov_f_name"), limit = Preset.MAX_NAME, limit_key = "too_long_name" },
            { value = self:t(t.explanation),
                label = tr("text_field"), limit = Preset.MAX_ABOUT, limit_key = "too_long_support" },
        }, function(v)
            if (v[1] or "") ~= "" and v[1] ~= self:t(t.name) then
                local ok, err = self.model:setName(slot, v[1], self.lang)
                if not ok and err then self:warn("s5_" .. err) end
            end
            self.model:setExplanation(slot, v[2] or "", self.lang)
            self:rebuild()
        end)
    end
    if tab then tab.tap, tab.hold = edit_category, edit_category end
    local about = self:t(t.explanation)
    self:para(about ~= "" and about or tr("sup_empty"), { face = self.f_small, color = about == "" and GRAY_TEXT() or nil,
        after = 6, tap = edit_category, hold = edit_category })
    self:add{ x = self.pad, y = self.y, w = self.inner, h = S(2), draw = function(bb, x, y)
        bb:paintRect(x, y, self.inner, S(2), GRAY_TEXT())
    end }
    self.y = self.y + S(2)
    -- Os rótulos, em 2 colunas.
    local cards = {}
    for _i, c in ipairs(Palette.slots) do
        local key = c.key
        local l = self.model:label(slot, key)
        if l then
            local text = self:t(l.support)
            cards[#cards + 1] = { title = self:t(l.label), sub = text, color = self:colorValue(key), tap = function()
                self:askFields(self:t(l.label), {
                    { value = self:t(l.label), label = tr("s6_f_label"), limit = Preset.MAX_LABEL, limit_key = "too_long_label" },
                    { value = text, label = tr("text_field"), limit = Preset.MAX_SUPPORT, limit_key = "too_long_support" },
                }, function(v)
                    local label = (v[1] or "") ~= "" and v[1] or self:t(l.label)
                    self.model:setLabel(slot, key, { label = label, support = v[2] or "" }, self.lang)
                    self:rebuild()
                end)
            end }
        end
    end
    for i = 1, #cards, 2 do pair(cards[i], cards[i + 1]) end
    self:gap(6)
    self:para(tr("ov_sub"), { face = self.f_small, color = GRAY_TEXT(), after = 0 })
end

function Setup:supportFooter()
    if self.support_only then
        self.footer = {
            left = { text = tr("s1_close"), tap = function() self:closeAdjust() end },
            right = { text = tr("s_save"), tap = function() self:finish() end },
        }
    else
        local back = function() self.screen = self.ov_back or 3; self.scroll = 0; self:rebuild() end
        self.footer = { left = { text = tr("s_back"), tap = back }, right = { text = tr("adj_done"), tap = back } }
    end
end

--- Ajustes: algo mudou desde que a tela abriu?
function Setup:adjustChanged()
    if not self.start_state then return false end
    return not Model.equal(self.start_state, { preset = self.model.preset_id, draft = self.model.draft, options = self.o })
end

--- Ajustes: fechar. Se algo mudou, pergunta antes de jogar fora.
function Setup:closeAdjust()
    if not self:adjustChanged() then return self:close() end
    UIManager:show(ConfirmBox:new{
        text = tr("adj_discard"),
        ok_text = tr("adj_discard_ok"),
        cancel_text = tr("cancel"),
        ok_callback = function() self:close() end,
    })
end

function Setup:finish()
    local id, err = self.model:finish()
    if not id then
        UIManager:show(InfoMessage:new{ text = tr("s11_invalid", tostring(err)) })
        return
    end
    self:close()
    if self.on_finish then self.on_finish(id, self.o) end
end

-- Pintura e toque ----------------------------------------------------------------------------

function Setup:paintTo(bb, x, y)
    local ok, err = pcall(function()
        x, y = (x or 0) + (self.ox or 0), (y or 0) + (self.oy or 0)
        local R = S(16)
        fill(bb, x, y, self.W, self.H, WHITE, R)
        local top = self.header_h
        local bottom = self.H - self.footer_h
        -- O conteúdo que rola é desenhado numa folha à parte, do tamanho da área do meio,
        -- pra nada vazar por cima ou por baixo da janela.
        local ch = bottom - top
        local sheet = self._sheet
        if not sheet or sheet:getWidth() ~= self.W or sheet:getHeight() ~= ch or sheet:getType() ~= bb:getType() then
            if sheet then sheet:free() end
            sheet = Blitbuffer.new(self.W, ch, bb:getType())
            self._sheet = sheet
        end
        sheet:fill(WHITE)
        local off = -self.scroll
        for _i, it in ipairs(self.items) do
            local ay = off + it.y
            if ay + it.h > -S(2) and ay < ch + S(2) then
                it.draw(sheet, it.x, ay, it)
            end
        end
        bb:blitFrom(sheet, x, y + top, 0, 0, self.W, ch)
        -- Cabeçalho e rodapé por cima do conteúdo que rolou.
        fill(bb, x, y, self.W, top, WHITE, R)
        fill(bb, x, y + bottom, self.W, self.footer_h, WHITE, R)
        self:paintHeader(bb, x, y)
        self:paintFooter(bb, x, y + bottom)
        -- Cantos redondos e borda da janela.
        border(bb, x, y, self.W, self.H, strong(), BLACK, R)
    end)
    if not ok and not self.paint_failed then
        self.paint_failed = true
        require("logger").warn("[konnotation] a configuração rápida não conseguiu se desenhar:", err)
        UIManager:nextTick(function() self:close() end)
    end
end

function Setup:paintHeader(bb, x, y)
    if self.screen == 1 or self.adjust or self.screen > LAST then return end
    local d, gap = S(10), S(6)
    local total = LAST * d + (LAST - 1) * gap
    local dx = x + floor((self.W - total) / 2)
    local dy = y + S(16)
    for i = 1, LAST do
        if i <= self.screen then fill(bb, dx, dy, d, d, BLACK, floor(d / 2))
        else border(bb, dx, dy, d, d, lw(), BLACK, floor(d / 2)) end
        dx = dx + d + gap
    end
end

function Setup:footerBoxes()
    local bh = S(52)
    local gap = S(14)
    local w = floor((self.inner - gap) * (self.footer and self.footer.split or 0.5))
    local y = self.H - self.footer_h + floor((self.footer_h - bh) / 2)
    return { x = self.pad, y = y, w = w, h = bh },
        { x = self.pad + w + gap, y = y, w = self.inner - gap - w, h = bh }
end

function Setup:paintFooter(bb, x, y)
    local f = self.footer
    if not f then return end
    local lb, rb = self:footerBoxes()
    -- footerBoxes() é medido a partir do topo da janela; y aqui é o começo do rodapé.
    local top = y - (self.H - self.footer_h)
    lb = { x = lb.x, y = top + lb.y, w = lb.w, h = lb.h }
    rb = { x = rb.x, y = top + rb.y, w = rb.w, h = rb.h }
    if self.max_scroll > 0 and self.scroll < self.max_scroll then
        local more = self.more_tw
        more:paintTo(bb, x + floor((self.W - more:getSize().w) / 2), y + S(2))
    end
    if f.left then
        fill(bb, x + lb.x, lb.y, lb.w, lb.h, WHITE, S(12))
        border(bb, x + lb.x, lb.y, lb.w, lb.h, strong(), BLACK, S(12))
        local tw = f.left_tw
        tw:paintTo(bb, x + lb.x + floor((lb.w - tw:getSize().w) / 2), lb.y + floor((lb.h - tw:getSize().h) / 2))
    end
    if f.right then
        fill(bb, x + rb.x, rb.y, rb.w, rb.h, BLACK, S(12))
        local tw = f.right_tw
        tw:paintTo(bb, x + rb.x + floor((rb.w - tw:getSize().w) / 2), rb.y + floor((rb.h - tw:getSize().h) / 2))
    end
end

local function inside(pos, b) return pos.x >= b.x and pos.x < b.x + b.w and pos.y >= b.y and pos.y < b.y + b.h end

--- Posição do toque dentro da janela (nil se foi fora dela).
function Setup:localPos(ges)
    local pos = ges and ges.pos
    if not pos then return nil end
    local x, y = pos.x - (self.ox or 0), pos.y - (self.oy or 0)
    if x < 0 or y < 0 or x >= self.W or y >= self.H then return nil end
    return { x = x, y = y }
end

function Setup:onTap(_arg, ges)
    local pos = self:localPos(ges)
    if not pos then return true end
    if pos.y >= self.H - self.footer_h then
        local lb, rb = self:footerBoxes()
        if self.footer and self.footer.left and inside(pos, lb) then self.footer.left.tap()
        elseif self.footer and self.footer.right and inside(pos, rb) then self.footer.right.tap() end
        return true
    end
    if pos.y < self.header_h then return true end
    local cy = pos.y - self.header_h + self.scroll
    -- De trás pra frente: o item desenhado por último fica por cima.
    for i = #self.items, 1, -1 do
        local it = self.items[i]
        if it.tap and pos.x >= it.x and pos.x < it.x + it.w and cy >= it.y and cy < it.y + it.h then
            it.tap()
            return true
        end
    end
    return true
end

function Setup:onSwipe(_arg, ges)
    if not self:localPos(ges) then return true end
    local dir = ges and ges.direction
    local step = floor((self.H - self.header_h - self.footer_h) * 0.7)
    if dir == "north" and self.scroll < self.max_scroll then
        self.scroll = min(self.max_scroll, self.scroll + step)
        self:repaint()
    elseif dir == "south" and self.scroll > 0 then
        self.scroll = max(0, self.scroll - step)
        self:repaint()
    elseif dir == "west" and self.screen > 1 and self.screen < LAST and self.footer and self.footer.right then
        self.footer.right.tap()
    elseif dir == "east" and self.screen > 1 and self.footer and self.footer.left then
        self.footer.left.tap()
    end
    return true
end

-- Segurar num item que sabe editar (visão geral do preset): mesma coisa que tocar.
function Setup:onHold(_arg, ges)
    local pos = self:localPos(ges)
    if not pos or pos.y < self.header_h or pos.y >= self.H - self.footer_h then return true end
    local cy = pos.y - self.header_h + self.scroll
    for i = #self.items, 1, -1 do
        local it = self.items[i]
        if it.hold and pos.x >= it.x and pos.x < it.x + it.w and cy >= it.y and cy < it.y + it.h then
            it.hold()
            return true
        end
    end
    return true
end

function Setup:close()
    if self.closed then return end
    self.closed = true
    if self.on_closed then UIManager:nextTick(self.on_closed) end
    local mode = self.flash_mode or "full"
    if mode == "full" then return UIManager:close(self, "full") end
    local d = self.dimen
    local region = d and Geom:new{ x = d.x, y = d.y, w = d.w, h = d.h }
    UIManager:close(self, mode, region, true)
end

--- Redesenha a janela sem piscar (mudança dentro dela).
function Setup:repaint()
    UIManager:setDirty(self, function() return "ui", self.dimen, true end)
end

function Setup:onClose()
    if self.adjust and not self.closed then
        self:closeAdjust()
        return true
    end
    self:close()
    return true
end

function Setup:onCloseWidget()
    self.closed = true
    self:freeWidgets()
    if self._sheet then self._sheet:free(); self._sheet = nil end
end

-- Listas usadas também pelos ajustes da aba do plugin.
Setup.MASK_ORDER = MASK_ORDER
Setup.ICON_ORDER = ICON_ORDER

-- Para o guia do preset, que usa o mesmo jeito de montar a tela.
Setup.h = { S = S, fill = fill, border = border, lw = lw, strong = strong, upper = upper,
    GRAY_E = GRAY_E, GRAY_D = GRAY_D, GRAY_TEXT = GRAY_TEXT }

return Setup
