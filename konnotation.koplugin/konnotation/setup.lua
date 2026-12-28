--[[--
Configuração rápida: poucos passos numa janela por cima do livro. Nada é aplicado até "Concluir".
Ela serve só pra escolher; nomes e textos se editam na visão geral do preset (tela 12).

  1 Boas-vindas (e idioma) · 2 Como você gosta de marcar? · 3 Como diferenciar as cores (tela sem cor)
  4 Seu jeito de marcar · 5 Ao selecionar um trecho · 6 Experimente
  Fora do caminho: 12 Visão geral do preset · 13 Escolher o disfarce · 14 Todos os presets

A tela é desenhada à mão (como o painel), numa lista de itens com posição e toque.
O conteúdo rola com um deslizar quando não cabe.

Quick setup wizard.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("konnotation/notice").Ask
local Device = require("device")
local UIFont = require("konnotation/uifont")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local IconWidget = require("ui/widget/iconwidget")
local InfoMessage = require("konnotation/notice").Info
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
local Symbols = require("konnotation/symbols")
local Themes = require("konnotation/themes")

local tr = I18n.tr

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local LAST = 6
local OVERVIEW = 12
local MASKS = 13
local LIST = 14
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local function GRAY_E() return Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY end
local function GRAY_D() return Blitbuffer.COLOR_GRAY_D or Blitbuffer.COLOR_LIGHT_GRAY end
-- Texto de apoio: escuro o bastante para ler em papel eletrônico. O mais claro é só do que está desligado.
local function GRAY_TEXT() return Blitbuffer.COLOR_GRAY_6 or Blitbuffer.COLOR_DARK_GRAY end
local function GRAY_OFF() return Blitbuffer.COLOR_DARK_GRAY end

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
    wide = false,        -- a configuração rápida é mais larga: o painel de treino precisa caber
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
    self.W = min(self.wide and sw - 2 * S(10) or floor(sw * 0.88), S(620))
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
    self.f_serif = UIFont.reader(self.plugin and self.plugin.ui, 15) or self.f_body -- as amostras usam a letra do livro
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
            return require("konnotation/safewrite").write(path, text)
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

function Setup:rawColorValue(key)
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

--- Cor pronta para pintar na janela. O KOReader pré-inverte as cores à noite, mas não o cinza.
function Setup:colorValue(key)
    local c = self:rawColorValue(key)
    if Screen.night_mode and Blitbuffer.isColor8(c) then c = c:invert() end
    return c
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

--- Um texto de uma linha que não cabe na largura diminui a letra, de size até smallest, antes de ser cortado.
-- @param face_at  function(tamanho) -> a letra
function Setup:fitw(text, face_at, size, smallest, max_w, color)
    for sz = size, smallest + 1, -1 do
        local tw = TextWidget:new{ text = text, face = face_at(sz), fgcolor = color or BLACK, padding = 0 }
        if tw:getSize().w <= max_w then return self:keep(tw) end
        tw:free()
    end
    return self:textw(text, face_at(smallest), max_w, color)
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

--- Título com o assunto em letra normal e o nome em negrito: "Destaque de: frase".
function Setup:titleOf(subject, name)
    local lead = self:textw(subject .. " ", UIFont.face(22), floor(self.inner * 0.7))
    local lead_w = lead:getSize().w
    local tw = self:textw(name, self.f_title, self.inner - lead_w)
    local base = max(lead:getBaseline(), tw:getBaseline())
    local h = max(lead:getSize().h, tw:getSize().h)
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, x, y)
        lead:paintTo(bb, x, y + base - lead:getBaseline())
        tw:paintTo(bb, x + lead_w, y + base - tw:getBaseline())
    end }
    self.y = self.y + h + S(6)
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
    local head, rest = text:match("^(.-)[\194\160]*: (.+)$") -- em francês, há um espaço antes dos dois-pontos
    local first = rest and rest:match("^[%z\1-\127\194-\244][\128-\191]*") -- a primeira letra, mesmo com acento
    if self.plugin then
        local icon = self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/" .. file .. ".svg",
            width = isz, height = isz, alpha = true })
        self:add{ x = self.pad, y = self.y + S(2), w = isz, h = isz,
            draw = function(bb, ax, ay) icon:paintTo(bb, ax, ay) end }
    end
    if head then self:para(head, { x = x, w = w, face = self.f_h2, after = 0 }) end
    self:para(rest and (upper(first) .. rest:sub(#first + 1)) or text, { x = x, w = w, face = self.f_small, after = 9 })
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
function Setup:toggleRow(label, sub, on, tap, in_card)
    local inner = self.inner -- dentro de um cartão ela muda, e a pintura vem depois
    local tw_w = inner - S(62)
    local tw = self:boxw(label, self.f_body, tw_w)
    local sw = sub and self:boxw(sub, self.f_small, tw_w, in_card and BLACK or GRAY_TEXT())
    local h = tw:getSize().h + (sw and sw:getSize().h + S(2) or 0) + S(16)
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, tap = tap, draw = function(bb, x, y)
        tw:paintTo(bb, x, y + S(8))
        if sw then sw:paintTo(bb, x, y + S(8) + tw:getSize().h + S(2)) end
        toggle(bb, x + inner - S(46), y + floor((h - S(26)) / 2), on)
        if not in_card then bb:paintRect(x, y + h - 1, inner, 1, GRAY_D()) end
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
    local inner = self.inner -- dentro de um cartão ela muda, e a pintura vem depois
    self:add{ x = self.pad, y = self.y, w = inner, h = h, draw = function(bb, x, y)
        border(bb, x, y, inner, h, strong(), BLACK, S(8))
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
    -- A cor chega pré-invertida à noite, e o Draw inverte de novo: aqui ela volta a ser a de verdade.
    if Screen.night_mode and color then color = color:invert() end
    local th = max(1, S(2))
    local height = Draw.heightNow(mask)
    local fh = floor(s.h * (height or 100) / 100 + 0.5)
    local fy = y + math.ceil((s.h - fh) / 2)
    if mask == "highlighter" then
        if Screen.night_mode then Draw.paint(bb, x - S(2), fy, s.w + S(4), fh, Draw.tone(color, "fill"), GRAY_D())
        else
            if color and not Blitbuffer.isColor8(color) then color = Draw.tone(color, "fill") end
            Draw.paint(bb, x - S(2), fy, s.w + S(4), fh, color, GRAY_D())
        end
    elseif mask == "invert" then
        fill(bb, x - S(2), fy, s.w + S(4), fh, BLACK, 0)
    end
    tw.fgcolor = mask == "invert" and WHITE or BLACK
    tw:paintTo(bb, x, y)
    if mask == "underline" then
        Draw.paint(bb, x, y + s.h - th, s.w, th, Draw.lineColor(color))
    elseif mask == "strike" then
        Draw.paint(bb, x, y + floor(s.h * 0.55), s.w, th, Draw.tone(color, "strike"))
    elseif mask ~= "highlighter" and mask ~= "invert" and mask ~= "none" then
        Draw.line(bb, rect, mask, color, function() end, { margin_x = x - S(2), bar_gap = S(4), height = height })
    end
end

--- A Barra na borda do texto, como no livro, e contínua nas linhas seguidas da mesma marca. Devolve onde ela acabou.
function Setup:paintEdgeBar(bb, x, y, h, color, prev_bottom)
    if Screen.night_mode and color then color = color:invert() end -- como em paintSample
    Draw.line(bb, { x = x, y = y, w = 0, h = h }, "sidebar", color, function() end,
        { margin_x = x, bar_gap = S(4), height = Draw.heightNow("sidebar"), prev_bottom = prev_bottom })
    return y + h
end

-- Os passos da configuração rápida ---------------------------------------------------------------

-- O hábito de leitura de cada preset do plugin (a frase e a explicação, em lang/). O último é o Vanilla+.
local HABITS = {
    { "ks-special", "qs_heart" },
    { "notice-and-note-inspired", "qs_clues" },
    { "how-to-mark-a-book-inspired", "qs_study" },
    { Store.FALLBACK_DEFAULT, "qs_simple", vanilla = true },
}
-- As amostras: uma cor diferente para cada categoria, na ordem das abas.
local VARIED = {
    ["ks-special"] = { "pink", "yellow", "blue", "orange" },
    ["notice-and-note-inspired"] = { "orange", "green", "red", "blue" },
    ["how-to-mark-a-book-inspired"] = { "turquoise", "lilac", "red", "green" },
    ["vanilla-plus"] = { "pink", "turquoise", "red", "gray" },
}
local WHEEL = { "pink", "yellow", "blue", "orange", "green", "lilac", "red", "turquoise" }
-- Como o disfarce pinta, para saber o cinza que aparece de verdade (o resto é linha).
local ROLE = { highlighter = "fill", strike = "strike", frame = "frame", grid = "grid", stripes = "pattern",
    stripes2 = "pattern", dots = "pattern", waves = "pattern", diagonal = "pattern", crosshatch = "pattern" }

--- A tela não mostra cor?
local function mono()
    if type(Screen.isColorEnabled) ~= "function" then return false end
    local ok, on = pcall(Screen.isColorEnabled, Screen)
    return ok and not on
end

function Setup:grayOf(key, mask)
    if mask == "invert" then return 0 end
    local ok, g = pcall(function()
        local c = Draw.tone(self:rawColorValue(key), ROLE[mask] or "line")
        return 0.299 * tonumber(c:getR()) + 0.587 * tonumber(c:getG()) + 0.114 * tonumber(c:getB())
    end)
    return ok and g or 128
end

--- A cor da amostra de cada categoria: { slot = chave da cor }. Em tela com cor, uma diferente para cada;
-- sem cor, os tons de cinza mais distantes entre si, dentre as cores que a categoria usa.
-- @param types  as categorias, na ordem das abas
function Setup:samplesFor(id, types)
    local used = {}
    for i, t in ipairs(types) do
        used[i] = {}
        for _j, l in ipairs(t.labels or {}) do
            local key = l.key or l.color
            if l.enabled ~= false and key then used[i][#used[i] + 1] = key; used[i][key] = true end
        end
    end
    local out = {}
    if not mono() then
        local wanted, taken = VARIED[id] or {}, {}
        for i, t in ipairs(types) do
            local pick
            local function try(key)
                if not pick and key and used[i][key] and not taken[key] then pick = key end
            end
            try(wanted[i])
            for k = 0, #WHEEL - 1 do try(WHEEL[(i - 1 + k) % #WHEEL + 1]) end
            pick = pick or used[i][1] or WHEEL[(i - 1) % #WHEEL + 1]
            taken[pick], out[t.slot] = true, pick
        end
        return out
    end
    local opts = {}
    for i, t in ipairs(types) do
        opts[i] = {}
        for _j, key in ipairs(used[i]) do opts[i][#opts[i] + 1] = { key = key, g = self:grayOf(key, t.mask) } end
        if t.mask == "invert" or #opts[i] == 0 then opts[i] = { { key = "gray", g = self:grayOf("gray", t.mask) } } end
    end
    local score, pick = -1, {}
    local function try(i)
        if i <= #types then
            for _j, o in ipairs(opts[i]) do pick[i] = o; try(i + 1) end
            pick[i] = nil
            return
        end
        local least, sum = 999, 0
        for a = 1, #types do
            for b = a + 1, #types do
                local d = math.abs(pick[a].g - pick[b].g)
                least, sum = min(least, d), sum + d
            end
        end
        if least * 1000 + sum > score then
            score = least * 1000 + sum
            for k, t in ipairs(types) do out[t.slot] = pick[k].key end
        end
    end
    try(1)
    return out
end

--- Cor da amostra de disfarce de uma categoria. Na escolha do disfarce, todas iguais (roxo), para comparar só o disfarce.
function Setup:typeColor(t)
    if not (t and self.model) or self.screen == MASKS then return self:colorValue("purple") end
    local id = self.model.blank and Store.FALLBACK_DEFAULT or self.model.preset_id
    if not self.sample_of or self.sample_of.id ~= id then
        self.sample_of = { id = id, colors = self:samplesFor(id, self.model:types()) }
    end
    return self:colorValue(self.sample_of.colors[t.slot] or "purple")
end

--- Um ícone do plugin, liberado a cada redesenho.
function Setup:ownIcon(name, size)
    return self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/" .. name .. ".svg", width = size, height = size, alpha = true })
end

--- Uma figurinha do primeiro pacote, ou nil.
function Setup:stickerImage(size)
    local ok, img = pcall(function()
        for _i, it in ipairs(self.plugin:stickerPacks()[1].items) do
            if it.name == "enchanted" then return require("konnotation/stickerimage").get(it, size, size) end
        end
    end)
    return ok and img or nil
end

--- Um pedaço de página, com a letra do livro. No texto, "[1:trecho]" veste o estilo 1 de `styles`.
-- @param styles  { { mask =, color = (chave ou id), icon = (na margem), sticker = true }, ... }
function Setup:page(text, by, styles, after)
    local face = UIFont.reader(self.plugin and self.plugin.ui, 16)
    local mw, pad = S(40), S(12)
    local room = self.inner - mw - S(12)
    local measured = {}
    local function width(str)
        if not measured[str] then
            local tw = TextWidget:new{ text = str, face = face, padding = 0 }
            measured[str] = tw:getSize().w
            tw:free()
        end
        return measured[str]
    end
    -- As palavras, cada uma com o estilo dela; pontuação colada fica na mesma palavra visual ("glue").
    local words = {}
    local function put(str, style)
        for space, word in str:gmatch("(%s*)(%S+)") do
            words[#words + 1] = { text = word, style = style, glue = space == "" and #words > 0 }
        end
    end
    local at = 1
    while at <= #text do
        local a, b, n, inside_text = text:find("%[(%d):([^%]]+)%]", at)
        put(text:sub(at, (a or #text + 1) - 1))
        if not a then break end
        local before = text:sub(a - 1, a - 1)
        local first = #words + 1
        put(inside_text, tonumber(n))
        if words[first] then words[first].glue = a > 1 and not before:match("%s") end
        at = b + 1
    end
    -- Quebra em linhas do tamanho da página; palavras seguidas do mesmo estilo viram um trecho só.
    local lines, line, x, seen = {}, nil, 0, {}
    local i = 1
    while i <= #words do
        local last, piece = i, words[i].text
        while words[last + 1] and words[last + 1].glue do last = last + 1; piece = piece .. words[last].text end
        local gap = line and width(" ") or 0
        if not line or x + gap + width(piece) > room then
            line, x, gap = {}, 0, 0
            lines[#lines + 1] = line
        end
        for k = i, last do
            local w = words[k]
            local lead = k == i and gap > 0 and " " or ""
            local seg = line[#line]
            if seg and seg.style == w.style then seg.text = seg.text .. lead .. w.text
            else
                -- O espaço entre um trecho marcado e o texto comum fica do lado do texto comum.
                if lead ~= "" and seg and w.style then
                    if seg.style then line[#line + 1] = { text = " " } else seg.text = seg.text .. " " end
                    lead = ""
                end
                line[#line + 1] = { text = lead .. w.text, style = w.style }
            end
            -- Um símbolo por linha: o segundo desce para a linha seguinte do trecho dele.
            if w.style and not seen[w.style] and not line.mark then seen[w.style], line.mark = true, w.style end
        end
        x = 0
        for _j, seg in ipairs(line) do x = x + width(seg.text) end
        i = last + 1
    end
    local lh = floor(self:textw("Ág", face):getSize().h * 1.25)
    local by_tw = by and self:textw(by, self.f_small, room, GRAY_TEXT())
    local h = #lines * lh + 2 * pad + (by_tw and by_tw:getSize().h or 0)
    for _j, l in ipairs(lines) do
        local lx = 0
        for _k, seg in ipairs(l) do
            seg.x, seg.tw = lx, self:textw(seg.text, face)
            lx = lx + seg.tw:getSize().w
            seg.st = styles[seg.style]
            seg.color = seg.st and seg.st.color and self:colorValue(seg.st.color)
        end
        local st = l.mark and styles[l.mark]
        l.icon = st and st.icon and self.plugin and self:ownIcon(st.icon, S(18))
        l.img = st and st.sticker and self:stickerImage(S(34))
    end
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, ax, ay)
        border(bb, ax, ay, self.inner, h, lw(), GRAY_D(), S(10))
        if by_tw then by_tw:paintTo(bb, ax + self.inner - S(12) - by_tw:getSize().w, ay + h - pad - by_tw:getSize().h + S(4)) end
        local bottom = {}
        for k, l in ipairs(lines) do
            local y = ay + pad + (k - 1) * lh
            if l.icon then l.icon:paintTo(bb, ax + S(12), y + floor((lh - S(18)) / 2) - S(2)) end
            if l.img then require("konnotation/stickerimage").paint(bb, l.img, ax + S(4), y - S(2)) end
            for _k, seg in ipairs(l) do
                local px = ax + mw + seg.x
                if seg.st and seg.st.mask == "sidebar" then
                    bottom[seg.style] = self:paintEdgeBar(bb, ax + mw, y, seg.tw:getSize().h, seg.color, bottom[seg.style])
                    seg.tw.fgcolor = BLACK
                    seg.tw:paintTo(bb, px, y)
                elseif seg.st and seg.st.mask then self:paintSample(bb, seg.tw, px, y, seg.st.mask, seg.color)
                else
                    -- Sem disfarce ainda: o cinza de um trecho selecionado.
                    if seg.st then local sz = seg.tw:getSize(); fill(bb, px, y, sz.w, sz.h, GRAY_D(), 0) end
                    seg.tw.fgcolor = BLACK
                    seg.tw:paintTo(bb, px, y)
                end
            end
        end
    end }
    self.y = self.y + h + S(after or 12)
end

-- Telas --------------------------------------------------------------------------------------

--- As alturas do cabeçalho e do rodapé, e o que sobra entre os dois (sem a faixa de "ver mais").
function Setup:barHeights() return (self.screen == 1 or self.adjust) and S(10) or S(44), S(84) end
function Setup:viewHeight()
    local header, footer = self:barHeights()
    return self.H - header - footer
end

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
    self.header_h, self.footer_h = self:barHeights()
    local view = self:viewHeight()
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
        if self.footer.right then self.footer.right_tw = fit(self.footer.right.text, rb.w - S(16), self.footer.right.off and GRAY_OFF() or WHITE) end
    end
end

function Setup:open(n)
    self.screen, self.scroll = n, 0
    self:rebuild()
end

--- Vai para um passo. O dos símbolos das cores só faz parte do caminho em tela sem cor.
function Setup:go(n)
    local from = self.screen == LIST and 2 or self.screen
    n = max(1, min(LAST, n))
    if n == 3 and not mono() then n = from < 3 and 4 or 2 end
    self:open(n)
end

function Setup:nextScreen()
    self:go((self.screen == LIST and 2 or self.screen) + 1)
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

-- 1 · Boas-vindas: o que muda na página, com um trecho marcado, e o idioma.
function Setup:screen1()
    self:gap(8)
    -- O símbolo e o nome lado a lado, no meio.
    local isz = S(36)
    local icon = self.plugin and self:ownIcon("konnotation_highlighter", isz)
    local name = self:textw(tr("plugin_name"), self.f_title, self.inner - isz - S(10))
    local all = isz + S(10) + name:getSize().w
    self:add{ x = floor((self.W - all) / 2), y = self.y, w = all, h = isz, draw = function(bb, x, y)
        if icon then icon:paintTo(bb, x, y) end
        name:paintTo(bb, x + isz + S(10), y + floor((isz - name:getSize().h) / 2))
    end }
    self.y = self.y + isz + S(12)
    self:flex()
    self:para(tr("w1_lead"), { after = 12 })
    self:flex()
    self:page(tr("w1_page"), tr("w1_page_by"), {
        { mask = "highlighter", color = "yellow", icon = "margin-heart" },
        { mask = "wavy", color = "pink", icon = "margin-sparkle" },
        { mask = "thick", color = "blue", sticker = true },
    }, 16)
    self:flex()
    self:iconPara("konnotation_highlighter", tr("w1_mark"))
    self:iconPara("ui-note-pencil", tr("w1_note"))
    self:iconPara("ui-sticker", tr("w1_sticker"))
    self:flex()
    if self.plugin and self.plugin.setLanguage then
        local v = self.plugin:setting("konnotation_lang")
        self:row(tr("lang"), (v == nil or v == "auto") and tr("lang_auto") or I18n.languageName(v),
            function() self:chooseLanguage() end)
        self:gap(6)
        self:para(tr("s1_lang_sub"), { face = self.f_small, color = GRAY_TEXT(), after = 4 })
    end
    self.footer = {
        split = 0.42, -- "Começar" é o maior: é o caminho que a tela sugere
        left = { text = tr(self.first_run and "s1_default" or "s1_close"), tap = function()
            if not self.first_run then return self:close() end
            -- O que foi mexido nas outras telas não conta: vale o padrão mesmo.
            self.model:choose(self.store:defaultId())
            self.model.options = Model.copy(self.options or {})
            self.model.options = Model.copy(self.options or {})
            self.o = self.model.options
            self.o.symbols, self.o.select_mode, self.o.more_open = nil, nil, nil
            self:finish()
        end },
        right = { text = tr("s1_start"), tap = function() self:go(2) end },
    }
end

--- Escolhe o preset de partida (ou começa em branco). Tocar no que já está escolhido não perde as mudanças.
function Setup:pick(id)
    if id and (self.model.blank or self.model.preset_id ~= id) then self.model:choose(id)
    elseif not id and not self.model.blank then self.model:startBlank() end
    self.practice = nil
    self.sample_of = nil
    local first = self.model:enabledTypes()[1]
    self.sel_slot = first and first.slot
    self:rebuild()
end

-- 2 · Como você gosta de marcar? Um cartão para cada hábito; o preset vem na frente.
function Setup:screen2()
    self:title(tr("qs_title"))
    self:para(tr("qs_sub"), { color = GRAY_TEXT(), after = 10 })
    local chosen
    for _i, hb in ipairs(HABITS) do
        local p = self.store:get(hb[1])
        if p then
            -- O Vanilla+ sem mudanças é o mesmo que começar em branco.
            local blank = hb.vanilla and not self.store:isModified(hb[1])
            local on
            if blank then on = self.model.blank == true
            else on = not self.model.blank and self.model.preset_id == hb[1] end
            chosen = chosen or on
            self:flex(10)
            self:startCard{ selected = on, tap = function() self:pick(not blank and hb[1] or nil) end }
            local isz = p.icon and self.plugin and S(18) or 0
            local pic = isz > 0 and self:ownIcon(Draw.ICON_FILE[p.icon] or p.icon, isz)
            local ix = pic and isz + S(8) or 0
            local name = self:textw(self:t(p.name), self.f_h2, floor(self:cw() * 0.6))
            local habit = self:textw("  ·  " .. tr(hb[2]), self.f_body, self:cw() - ix - name:getSize().w)
            local base, h = max(name:getBaseline(), habit:getBaseline()), name:getSize().h
            self:add{ x = self:cx(), y = self.y, w = self:cw(), h = h, draw = function(bb, x, y)
                if pic then pic:paintTo(bb, x, y + floor((h - isz) / 2)) end
                name:paintTo(bb, x + ix, y + base - name:getBaseline())
                habit:paintTo(bb, x + ix + name:getSize().w, y + base - habit:getBaseline())
            end }
            self.y = self.y + h + S(2)
            self:para(tr(hb[2] .. "_sub"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 6 })
            self:categoryStrip(hb[1], p)
            self:endCard()
            self.y = self.y - S(4)
        end
    end
    self:flex(10)
    -- O preset em uso pode não estar nos cartões (um da pessoa): o botão diz qual é.
    local other = not chosen and self:t(self.model.draft.name)
    self:button(other and tr("qs_all_other", other) or tr("qs_all"), function()
        self.screen, self.scroll = LIST, 0
        self:rebuild()
    end, { face = self.f_h2 })
    self:footerNav()
end

--- Os nomes das categorias de um preset, cada um com o disfarce dela.
function Setup:categoryStrip(id, p)
    local types = Preset.enabledTypes(p)
    local colors = self:samplesFor(id, types)
    local list, x, h, room = {}, 0, 0, self:cw() - S(4)
    for _i, t in ipairs(types) do
        local tw = self:textw(self:t(t.name), self.f_serif)
        if x > 0 and x + tw:getSize().w > room then break end
        list[#list + 1] = { x = x, tw = tw, mask = t.mask, color = self:colorValue(colors[t.slot]) }
        x, h = x + tw:getSize().w + S(16), max(h, tw:getSize().h)
    end
    self:add{ x = self:cx() + S(4), y = self.y, w = room, h = h, draw = function(bb, ax, ay)
        for _i, m in ipairs(list) do self:paintSample(bb, m.tw, ax + m.x, ay, m.mask, m.color) end
    end }
    self.y = self.y + h + S(6)
end

-- 14 · Todos os presets
function Setup:screen14()
    self:title(tr("qs_all_title"))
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
        self:startCard{ selected = not self.model.blank and self.model.preset_id == id,
            tap = function() self:pick(id) end }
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
    self:startCard{ selected = self.model.blank == true, tap = function() self:pick(nil) end }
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
    self:footerNav(nil, nil, nil, function() self:go(2) end)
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
        UIManager:show(InfoMessage:new{ text = werr == require("konnotation/safewrite").FAILED and tr(werr) or tr("s11_save_failed", tostring(werr)) })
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
    if mono() then return self:gap(2) end -- em tela sem cor, seriam todas quase iguais
    local d, gap = S(14), S(6)
    local x = self:cx()
    for _i, l in ipairs(t.labels) do
        if l.enabled ~= false then
            local c = self:colorValue(l.key or l.color)
            self:add{ x = x, y = self.y, w = d, h = d, draw = function(bb, ax, ay) fill(bb, ax, ay, d, d, c, floor(d / 2)) end }
            x = x + d + gap
        end
    end
    self.y = self.y + d + S(4)
end

-- 3 · Como diferenciar as cores. É um passo só em tela sem cor; com cor, abre pela linha da tela 4.
function Setup:screen3()
    local gray = mono()
    self:title(tr("qs_sym_title"))
    self:para(tr(gray and "qs_sym_sub" or "qs_sym_sub_color"), { color = GRAY_TEXT(), after = 6 })
    self:flex()
    local chosen = self.o.symbols
    local set = chosen or Symbols.SETS[1]
    self:startCard{ selected = chosen and true or false, tap = function() self.o.symbols = set; self:rebuild() end }
    self:para(tr("sym_offer_title"), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
    self:para(tr("qs_sym_on"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 5 })
    self:labelSamples(set)
    if chosen then
        local pad, inner = self.pad, self.inner
        self.pad, self.inner = self:cx(), self:cw()
        local sets = {}
        for _i, v in ipairs(Symbols.SETS) do
            sets[#sets + 1] = { text = tr("sym_" .. v), selected = set == v, tap = function() self.o.symbols = v; self:rebuild() end }
        end
        self:segmented(sets)
        self.pad, self.inner = pad, inner
    end
    -- O aviso aparece antes da escolha: é a consequência mais importante.
    local sz, ix = S(20), S(30)
    local pic = self:ownIcon("margin-warning", sz)
    self:add{ x = self:cx(), y = self.y + S(2), w = sz, h = sz, draw = function(bb, x, y) pic:paintTo(bb, x, y) end }
    self:para(tr("qs_sym_warn"), { x = self:cx() + ix, w = self:cw() - ix, face = UIFont.face(14, UIFont.SEMI), after = 1 })
    self:para(tr("qs_sym_warn_sub"), { x = self:cx() + ix, w = self:cw() - ix, face = UIFont.face(13), after = 2 })
    self:endCard()
    self:flex()
    self:startCard{ selected = not chosen, tap = function() self.o.symbols = false; self:rebuild() end }
    self:para(tr("w4_symbols"), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
    self:para(tr("qs_sym_off"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 5 })
    self:labelSamples(nil)
    self:endCard()
    self:flex()
    self:para(tr("qs_sym_later"), { face = self.f_small, color = GRAY_TEXT(), after = 4 })
    if gray then return self:footerNav() end
    local function back() self:open(4) end
    self:footerNav(tr("adj_done"), back, nil, back)
end

--- Seis rótulos da primeira categoria, como no painel: com o símbolo da cor (set) ou sem.
function Setup:labelSamples(set)
    local t = self.model:enabledTypes()[1]
    local gap, cols, h, n = S(6), 3, S(32), 0
    local w = floor((self:cw() - (cols - 1) * gap) / cols)
    for _i, c in ipairs(Palette.slots) do
        local l = n < 6 and self.model:label(t.slot, c.key)
        if l and l.enabled ~= false then
            local color = self:colorValue(c.key)
            local ink = Draw.inkOn(color)
            local paper = ink == WHITE and BLACK or WHITE -- à noite a tinta vem invertida: o contorno acompanha
            local tw = self:textw(self:t(l.label), UIFont.face(14, UIFont.SEMI), w - S(36), ink)
            local ic = set and self:keep(IconWidget:new{ width = S(15), height = S(15), alpha = true,
                file = Draw.iconFile(self.plugin.path, Symbols.icon(c.id, set)) })
            self:add{ x = self:cx() + (n % cols) * (w + gap), y = self.y + floor(n / cols) * (h + gap), w = w, h = h,
                draw = function(bb, x, y)
                    fill(bb, x, y, w, h, color, S(10))
                    local iw = ic and S(26) or 0
                    local tx = x + floor((w - tw:getSize().w - iw) / 2)
                    if ic then Draw.paintOutlined(bb, ic, tx + S(3), y + floor((h - S(15)) / 2), S(15), S(3.5), ink, paper) end
                    tw:paintTo(bb, tx + iw, y + floor((h - tw:getSize().h) / 2))
                end }
            n = n + 1
        end
    end
    self.y = self.y + max(1, math.ceil(n / cols)) * (h + gap) + S(4)
end

-- 4 · Seu jeito de marcar: um cartão para cada categoria. Em cima, ligar e escolher o disfarce; embaixo, os rótulos.
function Setup:screen4()
    self:title(tr("qs_yours"))
    self:para(tr("w3_sub"), { color = GRAY_TEXT(), after = 10 })
    for _i, t in ipairs(self.model:types()) do
        local slot = t.slot
        local on = t.enabled ~= false
        self:flex(16)
        local x0, w0 = self:cx(), self:cw()
        self:startCard()
        self.y = self.y - S(8)
        local h, tx = S(44), S(58)
        local name = self:textw(self:t(t.name), self.f_h2, floor(w0 * 0.22), on and BLACK or GRAY_OFF())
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
    if not mono() then
        self:flex(16)
        self:row(tr("qs_hard_colors"), self.o.symbols and tr("sym_" .. self.o.symbols) or tr("qs_use_symbols"),
            function() self:open(3) end, { h = 36 })
    end
    -- Preset criado do zero: dá para registrar autoria com um apelido.
    if self.model.blank and not self.model:isPlainVanilla() then
        local author = self.model.draft.author
        self:row(tr("w5_author"), author and tr("by_author", author) or tr("w5_author_btn"), function()
            self:ask(tr("w5_author_ask"), author or "", function(v)
                self.model:setAuthor(v)
                self:rebuild()
            end, { description = tr("w5_author_tip"), limit = Preset.MAX_AUTHOR })
        end, { h = 36 })
    end
    self:footerNav()
end

--- Os rótulos de uma categoria (cor e nome) e um botão com lápis que abre a edição deles.
function Setup:labelsRow(t, x0, w0)
    local slot = t.slot
    local edit = self:textw(tr("w3_edit_labels"), self.f_small, floor(w0 * 0.45))
    local isz, bh = S(16), S(39)
    local icon = self.plugin and self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/ui-note-pencil.svg",
        width = isz, height = isz, alpha = true })
    local bw = edit:getSize().w + S(20) + (icon and isz + S(6) or 0)
    local right = x0 + w0 - bw - S(10)
    local tap = function() self:openOverview(4, slot) end
    -- Quantos rótulos cabem na linha; os outros viram "+3".
    local set = self.o.symbols or nil
    -- Antes do nome vai o símbolo da cor, se a pessoa escolheu; sem ele, em tela sem cor, só o nome.
    local list, x, d = {}, x0, set and S(16) or mono() and 0 or S(12)
    local labels = {}
    for _i, c in ipairs(Palette.slots) do
        local l = self.model:label(slot, c.key)
        if l and l.enabled ~= false then labels[#labels + 1] = { key = c.key, text = self:t(l.label) } end
    end
    local shown = 0
    for i, l in ipairs(labels) do
        local tw = self:textw(l.text, self.f_small, S(150))
        local w = d + S(4) + tw:getSize().w
        local rest = i < #labels and S(30) or 0
        if x + w + rest > right then break end
        list[#list + 1] = { x = x - x0, tw = tw, c = self:colorValue(l.key),
            ic = set and self.plugin and self:ownIcon("color-" .. set .. "-" .. l.key, d) }
        x = x + w + S(10)
        shown = i
    end
    local more = shown < #labels and self:textw("+" .. (#labels - shown), self.f_small, S(30), GRAY_TEXT())
    local more_x = x - x0
    self:add{ x = x0, y = self.y, w = w0 - bw, h = bh, tap = tap, draw = function(bb, ax, ay)
        for _i, l in ipairs(list) do
            if l.ic then l.ic:paintTo(bb, ax + l.x, ay + floor((bh - d) / 2))
            elseif d > 0 then fill(bb, ax + l.x, ay + floor((bh - d) / 2), d, d, l.c, floor(d / 2)) end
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
    self.y = self.y + bh + S(3)
end

--- Abre a visão geral do preset dentro da configuração rápida; "Voltar" volta pra tela `back`.
function Setup:openOverview(back, slot)
    self.ov_back = back
    if slot then self.sel_slot = slot end
    self.screen = OVERVIEW
    self.scroll = 0
    self:rebuild()
end

-- 5 · Ao selecionar um trecho: menu, painel ou marcar na hora.
function Setup:screen5()
    self:title(tr("select_menu"))
    self:para(tr("qs_select_sub"), { color = GRAY_TEXT(), after = 12 })
    self:flex()
    for _i, how in ipairs({ "ask", "panel", "mark" }) do
        self:startCard{ selected = self.o.select_mode == how, tap = function() self.o.select_mode = how; self:rebuild() end }
        self:para(tr(how == "mark" and "qs_select_mark" or "select_" .. how), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
        self:para(tr("qs_select_" .. how .. "_sub"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 2 })
        self:endCard()
        self:flex(12)
    end
    self:flex()
    self:para(tr("qs_select_later"), { face = self.f_small, color = GRAY_TEXT(), after = 4 })
    self:footerNav()
end

--- Os botões do "Mais" no treino: os que a pessoa tem agora; sem livro aberto, os do KOReader.
function Setup:practiceButtons()
    local draft = self.o.select_mode == "panel"
    local list = self.plugin.previewMore and self.plugin:previewMore(draft)
    if list then return list end
    local _ = require("gettext")
    list = {}
    if not draft then list[1] = { id = "extend", text = tr("panel_extend") } end
    for _i, text in ipairs({ "Dictionary", "Translate", "Wikipedia", "Search", "Copy" }) do
        list[#list + 1] = { id = "example_" .. text, text = _(text) }
    end
    return list
end

-- 6 · Experimente: o painel de verdade, com as escolhas feitas até aqui. Nada vai para o livro.
function Setup:screen6()
    local preset = Preset.normalize(Model.copy(self.model.draft))
    local types = preset and Preset.enabledTypes(preset) or {}
    local picked = self.practice
    local t = picked and preset.types[picked.slot]
    if t and t.enabled == false then picked, t = nil, nil end
    self:title(tr("qs_try_title"))
    self:para(tr("qs_try_sub"), { color = GRAY_TEXT(), after = 10 })
    self:flex()
    local m = t and Symbols.trying(self.o.symbols, Symbols.margin, t.margin, picked.color)
    self:page(tr("qs_try_page"), tr("qs_try_page_by"), { t and { mask = t.mask, color = picked.color,
        icon = m and m.kind == "icon" and (Draw.ICON_FILE[m.icon] or m.icon) or nil } or {} })
    self:flex()
    local more_open = self.practice_more
    if more_open == nil then more_open = self.o.more_open == true end
    if types[1] then self:practicePanel(preset, types, picked, more_open) end
    self:flex()
    local l = t and t.label_by_id[picked.color]
    if l then
        local name = self:textw(self:t(t.name) .. " › " .. self:t(l.label) .. "  ", self.f_h2, self.inner)
        local support = self:textw(self:t(l.support), UIFont.face(13), max(S(10), self.inner - name:getSize().w))
        local h = name:getSize().h
        self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, x, y)
            name:paintTo(bb, x, y)
            support:paintTo(bb, x + name:getSize().w, y + name:getBaseline() - support:getBaseline())
        end }
        self.y = self.y + h + S(8)
        -- Com o "Mais" aberto o painel é mais alto: as dicas saem, para caber sem deslizar.
        if not more_open then
            self:flex()
            self:tip("ui-note-pencil", tr("qs_try_note"))
            self:tip("ui-sticker", tr("qs_try_sticker"))
            self:gap(4)
        end
    else
        self:para(tr("qs_try_hold"), { face = UIFont.face(13), after = 12 })
    end
    self:flex()
    self:tip("konnotation_highlighter", tr("qs_try_book_" .. (self.o.select_mode or "ask")), self.f_h2)
    self:footerNav(tr("s11_finish"), function() self:finish() end)
end

--- O painel dentro da janela do treino.
function Setup:practicePanel(preset, types, picked, more_open)
    local Panel = require("konnotation/panel")
    local setup, side = self, S(10)
    local W = self.W - 2 * side
    local Practice = Panel:extend{
        panelWidth = function() return W end,
        -- Sem livro aberto, o painel não acha as cores: valem as desta janela.
        loadColors = function(p)
            Panel.loadColors(p)
            for _i, c in ipairs(Palette.slots) do
                if not p.color_value[c.id] then p.color_value[c.id] = setup:rawColorValue(c.key) end
            end
        end,
        place = function(p) p.px, p.py = 0, 0; p.dimen = Geom:new{ x = 0, y = 0, w = p.W, h = p.H } end,
    }
    local pn = Symbols.trying(self.o.symbols, Practice.new, Practice, {
        highlight = self.highlight or { ui = self.plugin.ui },
        preset = preset, lang = self.lang, plugin_path = self.plugin.path,
        choice = picked, tab = self.practice_tab and preset.types[self.practice_tab] and preset.types[self.practice_tab].enabled ~= false
            and self.practice_tab or picked and picked.slot or types[1].slot,
        note_button = { id = "note", text = tr("panel_write_note"), icon = self.plugin:iconFor("note") },
        sticker_button = { id = "sticker", text = tr("panel_sticker"), icon = self.plugin:iconFor("sticker") },
        trash_icon = self.plugin:iconFor("trash"),
        on_adjust = function() end, show_adjust = true, start_open = more_open,
        more = self:practiceButtons(),
    })
    self:keep({ free = function() pn:freeAll() end })
    local top = self.y
    self:add{ x = side, y = top, w = W, h = pn.H, draw = function(bb, x, y)
        Symbols.trying(self.o.symbols, pn.paintTo, pn, bb, x, y)
    end }
    for _i, it in ipairs(pn.items) do
        local tap, hold
        if it.kind == "tab" then
            tap = function() self.practice_tab = it.slot; self:rebuild() end
            hold = function() self:practiceTip(preset.types[it.slot]) end
        elseif it.kind == "pill" then
            tap = function() self.practice, self.practice_tab = { slot = pn.tab, color = it.id }, pn.tab; self:rebuild() end
            hold = function() self:practiceTip(preset.types[pn.tab], it.id) end
        elseif it.id == "more_toggle" then tap = function() self.practice_more = not more_open; self:rebuild() end
        elseif it.kind == "trash" then tap = function() self.practice = nil; self:rebuild() end end
        if tap then
            self:add{ x = side + it.x, y = top + it.y, w = it.w, h = it.h, tap = tap, hold = hold, draw = function() end }
        end
    end
    self.y = top + pn.H + S(12)
end

--- Segurar uma categoria ou uma cor no treino: o que ela quer dizer.
function Setup:practiceTip(t, color)
    if not t then return end
    local l = color and t.label_by_id[color]
    local title, text = self:t(l and l.label or t.name), self:t(l and l.support or t.explanation)
    UIManager:show(InfoMessage:new{ text = title .. "\n\n" .. (text ~= "" and text or tr("tip_empty")) })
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
function Setup:askFields(title, fields, on_save, description)
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local list = {}
    for _i, f in ipairs(fields) do
        list[#list + 1] = { text = f.value or "", hint = f.label,
            description = f.label .. (f.limit and (" · " .. tr("support_limit", f.limit)) or "") }
    end
    local d
    d = MultiInputDialog:new{
        title = title,
        description = description,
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

--- As categorias em abas, como numa pasta: a faixa cinza vai de um lado a outro da janela e a aba
--- escolhida se abre na folha branca. Cada nome veste o disfarce da categoria. Devolve a aba escolhida.
function Setup:folderTabs()
    local types, found = self.model:enabledTypes(), false
    for _i, t in ipairs(types) do if t.slot == self.sel_slot then found = true end end
    if not found then self.sel_slot = types[1] and types[1].slot end
    if #types == 0 then return end
    local edge, h, top, r = strong(), S(42), S(5), S(10)
    local cell = floor(self.inner / #types)
    self:add{ x = edge, y = self.y, w = self.W - 2 * edge, h = h, draw = function(bb, x, y, it)
        bb:paintRect(x, y, it.w, h, GRAY_E())
    end }
    local face = UIFont.face(16, true)
    local current
    for k, t in ipairs(types) do
        local slot = t.slot
        local selected = slot == self.sel_slot
        local name = self:textw(self:t(t.name), face, cell - S(16))
        local color = self:typeColor(t)
        local it = { x = self.pad + (k - 1) * cell, y = self.y, w = cell, h = h,
            tap = function() self.sel_slot = slot; self.scroll = 0; self:rebuild() end }
        it.draw = function(bb, x, y)
            if selected then
                fill(bb, x, y + top, cell, h - top, WHITE, r)
                bb:paintRect(x, y + top + r, cell, h - top - r, WHITE)
            end
            local s = name:getSize()
            self:paintSample(bb, name, x + floor((cell - s.w) / 2), y + top + floor((h - top - s.h) / 2), t.mask, color)
        end
        self:add(it)
        if selected then current = it end
    end
    self.y = self.y + h + S(8)
    return current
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
    local back = function() self.screen = self.draw_back or 4; self.scroll = 0; self:rebuild() end
    if self.mask_only then back = function() self:close() end end
    if not t then return self.mask_only and nil or back() end
    self:titleOf(tr("draw_pick_title"), self:t(t.name))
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
-- gesto do guia ou pelo lápis de uma categoria.
function Setup:screen12()
    self:overviewBody()
    self:supportFooter()
end

--- O miolo da visão geral.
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
    -- Uma linha só: o ícone, o nome do preset (o título da tela) e de quem é.
    local draft = self.model.draft
    local credit = draft and Preset.credit(draft)
    local by = credit and self:textw(tr("by_author", credit), self.f_small, floor(self.inner * 0.4), GRAY_TEXT())
    local isz = draft and draft.icon and self.plugin and S(22) or 0
    local icon = isz > 0 and self:keep(IconWidget:new{ file = self.plugin.path .. "/icons/" .. (Draw.ICON_FILE[draft.icon] or draft.icon) .. ".svg",
        width = isz, height = isz, alpha = true })
    local head = self:textw(pname, self.f_title, self.inner - isz - S(20) - (by and by:getSize().w or 0))
    local hh = head:getSize().h
    self:add{ x = self.pad, y = self.y, w = self.inner, h = hh, tap = rename, hold = rename, draw = function(bb, x, y)
        if icon then
            icon:paintTo(bb, x, y + floor((hh - isz) / 2))
            x = x + isz + S(8)
        end
        head:paintTo(bb, x, y)
        if by then by:paintTo(bb, x + head:getSize().w + S(10), y + head:getBaseline() - by:getBaseline()) end
    end }
    self.y = self.y + hh + S(8)
    local tab = self:folderTabs()
    local slot = self.sel_slot
    local t = self.model:type(slot)
    if not t then return end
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
    self:labelRows(slot, t)
    self:gap(6)
    self:para(tr("ov_sub"), { face = self.f_small, color = GRAY_TEXT(), after = 0 })
end

--- As dez cores de uma categoria, uma por linha e sempre na mesma ordem. O nome veste o disfarce da
--- categoria, com a letra do livro; a desativada fica em cinza, no mesmo lugar.
--- Tocar muda; segurar desativa (o rótulo e o texto ficam guardados) ou ativa de novo.
--- O respiro entre as linhas diminui até tudo caber sem rolar.
function Setup:labelRows(slot, t)
    local set = Symbols.current()
    local ssz = S(22)
    local box = S(set and 32 or 18) -- com os símbolos das cores, o quadradinho cresce para caber o símbolo
    -- A barra lateral fica à esquerda do nome: ele chega um pouco para lá, para ela não encostar na cor.
    local nx = box + S(t.mask == "sidebar" and 18 or 10)
    local tx = floor(self.inner * (set and 0.31 or 0.27)) + S(12) + nx - box - S(10)
    local function serif_at(size) return UIFont.reader(self.plugin and self.plugin.ui, size) end
    local rows, sum = {}, 0
    for _i, c in ipairs(Palette.slots) do
        local key = c.key
        local l = self.model:label(slot, key)
        local on = self.model:isLabelOn(slot, key)
        local cname = Themes.colorName(key)
        local title = l and self:t(l.label) or cname
        local text = l and self:t(l.support) or ""
        local shown = text
        if not on then shown = tr("ov_off") .. (text ~= "" and " · " .. text or "")
        elseif text == "" then shown = tr("sup_empty") end
        local name = self:fitw(title, serif_at, 17, 12, tx - S(12) - nx, not on and GRAY_OFF() or nil)
        local body = self:boxw(shown, self.f_small, self.inner - tx, on and text ~= "" and BLACK or GRAY_TEXT())
        local symbol = set and self.plugin and self:keep(IconWidget:new{
            file = Draw.iconFile(self.plugin.path, Symbols.icon(c.id)), width = ssz, height = ssz, alpha = true })
        local h = max(name:getSize().h, body:getSize().h, set and S(30) or 0)
        sum = sum + h
        rows[#rows + 1] = { h = h, on = on, name = name, body = body, symbol = symbol, color = self:colorValue(key),
            hold = function() self.model:toggleLabel(slot, key, cname, self.lang); self:rebuild() end,
            tap = function()
                self:askFields(title, {
                    { value = l and title or "", label = tr("s6_f_label"), limit = Preset.MAX_LABEL, limit_key = "too_long_label" },
                    { value = text, label = tr("text_field"), limit = Preset.MAX_SUPPORT, limit_key = "too_long_support" },
                }, function(v)
                    self.model:setLabel(slot, key, { label = v[1] or "", support = v[2] or "" }, self.lang)
                    self:rebuild()
                end, l and tr("s6_empty_removes", cname) or tr("off_panel_give", self:t(t.name)))
            end }
    end
    local hint = self:boxw(tr("ov_sub"), self.f_small, self.inner)
    local room = self:viewHeight() - self.y - S(6) - hint:getSize().h - S(2)
    local air = max(S(3), min(S(13), floor((room - sum) / #rows)))
    local w = self.inner
    local function line(bb, x, y) bb:paintRect(x, y, w, 1, GRAY_D()) end
    self:add{ x = self.pad, y = self.y, w = w, h = 1, draw = line }
    for _i, r in ipairs(rows) do
        local h = r.h + air
        self:add{ x = self.pad, y = self.y, w = w, h = h, tap = r.tap, hold = r.hold, draw = function(bb, x, y)
            local cy = y + floor(h / 2)
            local ny = cy - floor(r.name:getSize().h / 2)
            if r.on then fill(bb, x, cy - floor(box / 2), box, box, r.color, S(set and 7 or 4))
            elseif not r.symbol then border(bb, x + S(2), cy - S(7), S(14), S(14), S(2), GRAY_D(), S(3)) end
            if r.symbol then
                -- Direto na cor, sem contorno. À noite as cores não invertem: o símbolo escuro pede a tinta clara.
                local ink = not r.on and GRAY_OFF() or Screen.night_mode and WHITE or BLACK
                Draw.paintInk(bb, r.symbol, x + floor((box - ssz) / 2), cy - floor(ssz / 2), ssz, ink)
            end
            if r.on then self:paintSample(bb, r.name, x + nx, ny, t.mask, r.color)
            else r.name:paintTo(bb, x + nx, ny) end
            r.body:paintTo(bb, x + tx, cy - floor(r.body:getSize().h / 2))
            line(bb, x, y + h - 1)
        end }
        self.y = self.y + h
    end
end

function Setup:supportFooter()
    if self.support_only then
        self.footer = {
            left = { text = tr("s1_close"), tap = function() self:closeAdjust() end },
            right = { text = tr("s_save"), tap = function() self:finish() end },
        }
    else
        local back = function() self.screen = self.ov_back or 4; self.scroll = 0; self:rebuild() end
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
        UIManager:show(InfoMessage:new{ text = err == require("konnotation/safewrite").FAILED and tr(err) or tr("s11_invalid", tostring(err)) })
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
    if self.screen == 1 or self.adjust or (self.screen > LAST and self.screen ~= LIST) then return end
    local d, gap = S(10), S(6)
    -- Em tela com cor são cinco passos: o dos símbolos (3) não conta.
    local steps, at = LAST, self.screen == LIST and 2 or self.screen
    if not mono() then steps, at = LAST - 1, at > 3 and at - 1 or at end
    local total = steps * d + (steps - 1) * gap
    local dx = x + floor((self.W - total) / 2)
    local dy = y + S(16)
    for i = 1, steps do
        if i <= at then fill(bb, dx, dy, d, d, BLACK, floor(d / 2))
        else border(bb, dx, dy, d, d, lw(), BLACK, floor(d / 2)) end
        dx = dx + d + gap
    end
end

function Setup:footerBoxes()
    local bh = S(52)
    local gap = S(14)
    local w = floor((self.inner - gap) * (self.footer and self.footer.split or 0.5))
    local y = self.H - self.footer_h + floor((self.footer_h - bh) / 2)
    if self.footer and self.footer.single then -- um botão só, na largura toda
        return { x = self.pad, y = y, w = 0, h = bh }, { x = self.pad, y = y, w = self.inner, h = bh }
    end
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
        if f.right.off then -- nada para fazer ainda: apagado, e o toque não faz nada
            fill(bb, x + rb.x, rb.y, rb.w, rb.h, WHITE, S(12))
            border(bb, x + rb.x, rb.y, rb.w, rb.h, lw(), GRAY_OFF(), S(12))
        else
            fill(bb, x + rb.x, rb.y, rb.w, rb.h, BLACK, S(12))
        end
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
        elseif self.footer and self.footer.right and not self.footer.right.off and inside(pos, rb) then self.footer.right.tap() end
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

require("konnotation/nightspeed").fastNight(Setup)

return Setup
