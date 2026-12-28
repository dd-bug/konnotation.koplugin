--[[--
Os disfarces: cada tipo de destaque pode ser desenhado de um jeito diferente na página,
sem mudar o que fica guardado no livro (o estilo do KOReader continua o mesmo).

  highlighter  marca-texto (o do KOReader)      strike    riscado (o do KOReader)
  underline    sublinhado (o do KOReader)       invert    invertido (o do KOReader)
  double       sublinhado duplo                 sidebar   barra na margem esquerda
  dashed       sublinhado tracejado             dotted    sublinhado pontilhado
  wavy         sublinhado ondulado              zigzag    sublinhado em zigue-zague
  outline      contorno                         none      nada (só o símbolo na margem, se houver)
  thin / thick sublinhado fino / grosso         frame     contorno grosso
  stripes      listras leves                    stripes2  listras densas
  dots         pontinhos                        waves     ondas
  diagonal     diagonal                         grid      quadriculado
  crosshatch   trama

Os dois últimos grupos (de thin a crosshatch) são adaptados dos estilos do FloatDict
(MIT, veja CREDITS.md), nos tamanhos deste plugin.

E o símbolo na margem (ícone ou etiqueta de até 3 letras), na altura da 1ª linha.

Hook: ReaderView:drawHighlightRect, só enquanto ReaderView:drawSavedHighlight desenha
(a seleção cinza continua do jeito do KOReader).

Highlight disguises and margin symbols, drawn on top of KOReader's own highlight rendering.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local IconWidget = require("ui/widget/iconwidget")
local Legible = require("konnotation/legible")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local Screen = Device.screen

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local Draw = {}

-- Desenhos que o próprio KOReader já sabe fazer.
Draw.NATIVE = { highlighter = "lighten", underline = "underscore", strike = "strikeout", invert = "invert" }

-- Ícones Phosphor em traço grosso (MIT, veja icons/LICENSE-phosphor.txt).
-- A bandeira é a cheia. laugh e swords são do Lucide (ISC, veja icons/LICENSE-lucide.txt).
Draw.ICON_FILE = {
    warning = "margin-warning", spoiler = "margin-spoiler", heart = "margin-heart",
    heartbreak = "margin-heartbreak", laugh = "margin-laugh", star = "margin-star",
    sparkle = "margin-sparkle", gem = "margin-gem", key = "margin-key", bolt = "margin-bolt",
    fire = "margin-fire", flag = "margin-flag",
    pin = "margin-pin", place = "margin-place", person = "margin-person",
    footprints = "margin-footprints", swords = "margin-swords", puzzle = "margin-puzzle",
    search = "margin-search", question = "margin-question",
    lightbulb = "margin-lightbulb", eye = "margin-eye", quotes = "margin-quotes",
    asterisk = "margin-asterisk",
    ddbug_sparkle = "preset-sparkles", -- só do KS special: Sparkles do Noto Emoji em negrito (OFL 1.1)
}

-- Pasta dos ícones da pessoa (koreader/konnotation/icons). main.lua preenche.
Draw.USER_ICONS = nil

--- Arquivo de um ícone da margem: um dos do plugin, ou "my:arquivo.svg" da pasta da pessoa.
function Draw.iconFile(plugin_path, name)
    if type(name) == "string" and name:sub(1, 3) == "my:" then
        return (Draw.USER_ICONS or "") .. "/" .. name:sub(4)
    end
    if type(name) == "string" and name:sub(1, 5) == "file:" then return name:sub(6) end
    return (plugin_path or "") .. "/icons/" .. (Draw.ICON_FILE[name] or name) .. ".svg"
end

--- Retângulo na cor do destaque (cinza nas telas sem cor, como o KOReader faz).
-- A cor é multiplicada, como no marca-texto do KOReader: onde a linha passa por uma
-- letra (o rabinho do g, do j, do q), a letra continua preta, por cima da linha.
local function paint(bb, x, y, w, h, color, gray_fallback)
    if w <= 0 or h <= 0 then return end
    local gray = not color or Blitbuffer.isColor8(color)
    local c = gray and ((color and not gray_fallback) and color or (gray_fallback or Blitbuffer.COLOR_GRAY_4)) or color
    local night = Screen.night_mode
    if bb.multiplyRectRGB and (not night or bb.invertRect) then
        -- À noite também: a faixa volta a ser "de dia", recebe a cor e volta. A letra fica por cima.
        local flip = night and bb.getInverse and bb:getInverse() == 1 or false
        if night and flip == gray then c = c:invert() end
        if flip then bb:invertRect(x, y, w, h) end
        bb:multiplyRectRGB(x, y, w, h, c)
        if flip then bb:invertRect(x, y, w, h) end
    elseif gray then
        bb:paintRect(x, y, w, h, c)
    else
        bb:paintRectRGB32(x, y, w, h, night and c:invert() or c)
    end
end
Draw.paint = paint

local function rgb(c) return tonumber(c.r), tonumber(c.g), tonumber(c.b) end
local function lum(c) return Legible.lum(rgb(c)) end

--- A mesma cor, escurecida só o bastante para o brilho não passar de `top`.
local function dim(c, top)
    local y = lum(c)
    if y <= top then return c end
    local k = (top / y) ^ (1 / 2.25)
    local function f(v) return floor(tonumber(v) * k + 0.5) end
    return Blitbuffer.ColorRGB32(f(c.r), f(c.g), f(c.b), 0xFF)
end

local function gray32(v) v = max(0, min(255, floor(v + 0.5))); return Blitbuffer.ColorRGB32(v, v, v, 0xFF) end

-- Brilho máximo no modo escuro: a cor precisa aparecer sem disputar com a letra clara.
-- Os padrões são os mais suaves, porque os risquinhos passam no meio das palavras.
local NIGHT_TOP = { fill = 0.11, pattern = 0.06, grid = 0.10, strike = 0.22, frame = 0.22 }

--- A cor de um botão de rótulo. Com o ajuste para leitura, a escura clareia como no marca-texto
-- da página, e a letra é preta em todos os botões. Também entra e sai pré-invertida à noite.
function Draw.button(color)
    if not Draw.adjust or not color or Blitbuffer.isColor8(color) then return color end
    local night = Screen.night_mode
    local r, g, b, changed = Legible.lighten(rgb(night and color:invert() or color))
    if not changed then return color end
    local c = Blitbuffer.ColorRGB32(r, g, b, 0xFF)
    return night and c:invert() or c
end

--- A letra que se lê em cima de uma cor (também pré-invertida à noite): preta ou branca.
function Draw.inkOn(color)
    local night = Screen.night_mode
    local light = false
    if color and not Blitbuffer.isColor8(color) then light = Legible.lightInk(rgb(night and color:invert() or color)) end
    if night then light = not light end
    return light and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK
end

--- O tom que cada disfarce usa, para a letra continuar legível e a marca aparecer.
-- @param role "fill" (faixa cheia), "pattern" (listras, pontinhos, ondas...), "grid" (quadriculado),
-- "strike" (riscado), "frame" (contorno grosso) ou "line" (as outras linhas)
-- Devolve sempre a cor como ela deve aparecer na tela.
function Draw.tone(color, role)
    local night = Screen.night_mode
    local pattern = role == "pattern" or role == "grid"
    if not color or Blitbuffer.isColor8(color) then -- o cinza
        color = gray32(role == "fill" and 0xCC or 0xAA)
    end
    if Draw.adjust then
        local r, g, b = rgb(color)
        local changed
        r, g, b, changed = Legible.fit(r, g, b, role, night)
        if changed then color = Blitbuffer.ColorRGB32(r, g, b, 0xFF) end
    end
    if night then
        local top = NIGHT_TOP[role]
        return top and dim(color, top) or color
    end
    if role == "grid" then -- cruzado, ele pesa mais que os outros: um pouco mais claro
        local function f(v) return floor(255 - (255 - tonumber(v)) * 0.7 + 0.5) end
        return Blitbuffer.ColorRGB32(f(color.r), f(color.g), f(color.b), 0xFF)
    end
    -- De dia, as linhas claras (amarelo, verde, turquesa) sumiriam no papel.
    return (role == "fill" or pattern) and color or dim(color, 0.45)
end
function Draw.lineColor(color) return Draw.tone(color, "line") end

--- Um marca-texto em cima de outro: as cores se somam, então a de cima entra bem mais leve.
-- @param color  o tom já pronto de Draw.tone(cor, "fill")
-- @param n      quantos marca-textos já estão embaixo (1 ou 2)
function Draw.overFill(color, n)
    if Screen.night_mode then return dim(color, 0.012 / n) end
    local k = n > 1 and 0.2 or 0.35
    local function f(v) return floor(255 - (255 - tonumber(v)) * k + 0.5) end
    return Blitbuffer.ColorRGB32(f(color.r), f(color.g), f(color.b), 0xFF)
end

local ROLE = { highlighter = "fill", grid = "grid", strike = "strike", frame = "frame" }

--- Espessura das linhas dos desenhos: um pouco mais grossa que a do KOReader, pra cor
-- aparecer bem na tela de tinta.
function Draw.TH() return max(2, floor(S(2.2) + 0.5)) end

--- Linha "padrão" embaixo do texto: tracejada, pontilhada, ondulada ou em zigue-zague.
local function patterned(bb, x, base, w, color, kind)
    local th = Draw.TH()
    local gray = Blitbuffer.COLOR_GRAY_4
    if kind == "dashed" then
        local on, off = S(6), S(4)
        local i = x
        while i < x + w do
            paint(bb, i, base, min(on, x + w - i), th, color, gray)
            i = i + on + off
        end
    elseif kind == "dotted" then
        local dot, step = max(2, th), S(4)
        local i = x
        while i < x + w do
            paint(bb, i, base, min(dot, x + w - i), dot, color, gray)
            i = i + step
        end
    else
        -- Onda sutil (baixa e longa) ou zigue-zague (pontas retas, um pouco mais alto).
        -- Traço um pouco mais fino que o sublinhado, mas grosso o bastante pra ver a cor.
        th = max(2, floor(S(1.8) + 0.5))
        local amp = kind == "zigzag" and S(2) or S(1.5)
        local period = kind == "zigzag" and S(10) or S(16)
        local step = 1
        local i = 0
        while i < w do
            local t = (i % period) / period
            local off
            if kind == "zigzag" then
                off = (t < 0.5) and (t * 4 - 1) or (3 - t * 4)
            else
                off = math.sin(t * 2 * math.pi)
            end
            paint(bb, x + i, base - amp + floor((off + 1) / 2 * 2 * amp + 0.5), min(step, w - i), th, color, gray)
            i = i + step
        end
    end
end

Draw.pattern = patterned

--- Disfarces que cobrem a linha inteira com um padrão, deixando o texto à vista.
Draw.FILLS = { stripes = true, stripes2 = true, dots = true, waves = true, diagonal = true,
    grid = true, crosshatch = true }

--- Pinta um padrão no retângulo. n: quantos destaques da mesma categoria já passaram por
-- aqui; o padrão deste sai deslocado, para as duas cores aparecerem.
-- gray: o tom usado quando a cor é cinza (telas sem cor e a aba do painel).
-- line: a grossura das linhas, se não for a de sempre.
function Draw.fillPattern(bb, x, y, w, h, color, kind, n, gray, line)
    gray = gray or Blitbuffer.COLOR_GRAY_4
    local th = line or max(1, floor(S(1) + 0.5))
    -- À noite os padrões passariam por cima da letra. Com a faixa invertida, a cor é
    -- multiplicada como de dia, e no fim a faixa volta: a letra clara fica por cima.
    local night = Screen.night_mode and bb.multiplyRectRGB and bb.invertRect
    local flip = (night and bb.getInverse and bb:getInverse() == 1) and true or false
    local ink
    if night then
        local is_gray = not color or Blitbuffer.isColor8(color)
        ink = is_gray and gray or color
        -- Aparelhos que invertem na própria tela guardam a página como de dia.
        if flip == is_gray then ink = ink:invert() end
        if flip then bb:invertRect(x, y, w, h) end
    end
    -- Só a parte que cai dentro do retângulo.
    local function dab(px, py, pw, ph)
        local x1, y1 = max(px, x), max(py, y)
        local x2, y2 = min(px + pw, x + w), min(py + ph, y + h)
        if x2 > x1 and y2 > y1 then
            if night then bb:multiplyRectRGB(x1, y1, x2 - x1, y2 - y1, ink)
            else paint(bb, x1, y1, x2 - x1, y2 - y1, color, gray) end
        end
    end
    -- As listras são fininhas e juntas, pra parecer um fundo claro e não um texto riscado.
    if kind == "stripes" or kind == "stripes2" then th = max(1, floor(S(0.5))) end
    local step = kind == "stripes2" and 2 * th or kind == "stripes" and 4 * th
        or kind == "dots" and max(4, S(4)) or kind == "waves" and max(6, S(8)) or max(5, S(kind == "grid" and 10 or 7))
    local shift = floor(step * min(n or 0, 2) / 3)
    if kind == "stripes" or kind == "stripes2" then
        for py = y + shift, y + h - 1, step do dab(x, py, w, th) end
    elseif kind == "dots" then
        local dot = max(2, floor(S(1.8) + 0.5))
        for py = y + floor(step / 2) + shift, y + h - 1, step do
            for px = x + floor(step / 2) + shift, x + w - 1, step do dab(px, py, dot, dot) end
        end
    elseif kind == "waves" then
        local amp, period = S(1.5), S(16)
        for i = 0, w - 1 do
            local off = floor((math.sin(i / period * 2 * math.pi) + 1) * amp + 0.5)
            for py = y + shift, y + h - 1, step do dab(x + i, py + off, 1, th) end
        end
    elseif kind == "grid" then
        for py = y + shift, y + h - 1, step do dab(x, py, w, th) end
        for px = x + shift, x + w - 1, step do dab(px, y, th, h) end
    else -- diagonal e trama: uma linha de pixels por vez
        for row = 0, h - 1 do
            local first = (h - 1 - row + shift) % step
            for px = x + first, x + w - 1, step do dab(px, y + row, th, 1) end
            if kind == "crosshatch" then
                first = (row + shift) % step
                for px = x + first, x + w - 1, step do dab(px, y + row, th, 1) end
            end
        end
    end
    if flip then bb:invertRect(x, y, w, h) end
end

--- Divide a linha de um destaque em pedaços, conforme quantos outros destaques da mesma
--- categoria passam por cima de cada pedaço (no máximo 2). Pedaços vizinhos iguais se juntam.
-- @tparam table rect a linha { x, y, w, h }
-- @tparam table over os outros destaques que cruzam a linha { { key, x, w }, ... }
-- @treturn table { { x1, x2, stack }, ... }
function Draw.segments(rect, over)
    local x1, x2 = rect.x, rect.x + rect.w
    local cuts = { x1, x2 }
    for _i, o in ipairs(over) do
        if o.x > x1 and o.x < x2 then cuts[#cuts + 1] = o.x end
        if o.x + o.w > x1 and o.x + o.w < x2 then cuts[#cuts + 1] = o.x + o.w end
    end
    table.sort(cuts)
    local out = {}
    for i = 1, #cuts - 1 do
        local a, b = cuts[i], cuts[i + 1]
        if b > a then
            local mid = (a + b) / 2
            local keys, n = {}, 0
            for _j, o in ipairs(over) do
                if not keys[o.key] and o.x <= mid and mid < o.x + o.w then keys[o.key] = true; n = n + 1 end
            end
            n = math.min(n, 2)
            local last = out[#out]
            if last and last.stack == n then last.x2 = b
            else out[#out + 1] = { x1 = a, x2 = b, stack = n } end
        end
    end
    return out
end

--- Disfarces que cobrem a altura da linha: a pessoa escolhe quanto (menu "Altura dos disfarces em faixa").
Draw.HEIGHTS = { thick = 100, medium = 80, slim = 65 }
-- Os contornos têm uma altura só, seja qual for a escolha: um não encosta no outro.
Draw.OUTLINE_HEIGHT = 80
local OUTLINES = { outline = true, frame = true, word = true }
local TALL = { highlighter = true, invert = true }

--- Quanto da linha o disfarce ocupa, em %, ou nil se ele não muda de altura
-- (ou se vale a altura que a pessoa escolheu no próprio KOReader).
-- @param choice  "thick", "medium", "slim", um número (a % escolhida no KOReader), ou nil (a pessoa nunca escolheu: "medium")
-- @param native  a "altura da linha de destaque" do KOReader, se a pessoa mudou
function Draw.heightOf(mask, choice, native)
    if OUTLINES[mask] then return Draw.OUTLINE_HEIGHT end
    if not (Draw.FILLS[mask] or TALL[mask]) then return end
    if not choice and native and TALL[mask] then return max(1, min(100, native)) end
    if type(choice) == "number" then return max(1, min(100, choice)) end
    return Draw.HEIGHTS[choice] or Draw.HEIGHTS.medium
end

--- A altura de agora, com o que a pessoa escolheu aqui e no KOReader.
Draw.KEY_HEIGHT = "konnotation_mask_height"
function Draw.heightNow(mask)
    return Draw.heightOf(mask, G_reader_settings:readSetting(Draw.KEY_HEIGHT),
        G_reader_settings:readSetting("highlight_height_pct"))
end

--- A altura daqui e a do KOReader ("Highlight line height") são a mesma: quem mudou por último leva o outro junto.
-- Uma % que não é a de nenhuma das três fica guardada como número.
Draw.SYNC_HEIGHT = "konnotation_seen_ko_height"
function Draw.syncHeight()
    local G = G_reader_settings
    local own, set = G:readSetting(Draw.KEY_HEIGHT), G:readSetting("highlight_height_pct")
    local ko, seen = set or 100, G:readSetting(Draw.SYNC_HEIGHT)
    local moved = seen and ko ~= seen
    if moved or not seen and own == nil and set then
        own = ko
        for name, pct in pairs(Draw.HEIGHTS) do if pct == ko then own = name end end
        G:saveSetting(Draw.KEY_HEIGHT, own)
    end
    local want = Draw.HEIGHTS[own] or tonumber(own) or Draw.HEIGHTS.medium
    if ko ~= want then
        if want == 100 then G:delSetting("highlight_height_pct") else G:saveSetting("highlight_height_pct", want) end
    end
    if seen ~= want then G:saveSetting(Draw.SYNC_HEIGHT, want) end
    return own or "medium"
end

--- O pedaço da linha que o disfarce ocupa, no meio dela.
local function shorten(rect, pct)
    local h = max(1, floor(rect.h * pct / 100 + 0.5))
    return { x = rect.x, y = rect.y + math.ceil((rect.h - h) / 2), w = rect.w, h = h }
end

--- Uma linha de um destaque nas listas de anotações, igual à da página: mesma altura, cor e folga.
-- @param ctx  { margin_x, bar_gap, prev_bottom }, como em Draw.line
--             outline: a altura dos contornos, em %, numa lista de linhas mais apertadas que as do livro
function Draw.inList(bb, rect, mask, color, ctx)
    ctx.height = OUTLINES[mask] and ctx.outline or Draw.heightNow(mask)
    local r = ctx.height and shorten(rect, ctx.height) or rect
    Draw.line(bb, rect, mask, color, function(drawer)
        -- O marca-texto e o invertido da página são do KOReader; aqui não há quem os faça.
        if drawer == "lighten" then paint(bb, r.x, r.y, r.w, r.h, color)
        elseif drawer == "invert" then bb:invertRect(r.x, r.y, r.w, r.h) end
    end, ctx)
end

--- A cor da palavra guardada: rubi. Nas telas sem cor, cinza.
Draw.WORD = "#A60000"
local function word_tone()
    local mono = type(Screen.isColorEnabled) == "function" and not Screen:isColorEnabled()
    if Screen.night_mode then
        return Draw.tone(mono and gray32(0x80) or Blitbuffer.ColorRGB32(0xA6, 0, 0, 0xFF), "pattern")
    end
    return mono and gray32(0xA6) or Blitbuffer.ColorRGB32(0xFF, 0x9C, 0x9C, 0xFF)
end

--- O disfarce da palavra guardada, que não aparece em nenhuma lista: diagonais em rubi e um
-- contorno preto (claro, à noite). À direita ele termina logo depois da última letra, para a
-- vírgula ou o ponto ficar do lado de fora.
local function word_line(bb, x, y, w, h, n, ctx)
    local bw = max(max(1, Size.line.medium) + 1, S(2))
    local left, right = ctx.joins_left and 0 or bw + 1, ctx.joins_right and 0 or bw
    x, w = x - left, w + left + right
    Draw.fillPattern(bb, x + bw, y + bw, w - 2 * bw, h - 2 * bw, word_tone(), "diagonal", 0, nil,
        max(1, floor(S(1) + 0.5)) + 1)
    local e = n * bw -- a mesma palavra duas vezes: o contorno de fora abraça o de dentro
    x, y, w, h = x - e, y - e, w + 2 * e, h + 2 * e
    local ink = Screen.night_mode and Draw.tone(gray32(0xD0), "frame") or gray32(0)
    paint(bb, x, y, w, bw, ink)
    paint(bb, x, y + h - bw, w, bw, ink)
    paint(bb, x, y + bw, bw, h - 2 * bw, ink)
    paint(bb, x + w - bw, y + bw, bw, h - 2 * bw, ink)
end

--- Desenha uma linha de um destaque com o disfarce do tipo.
-- @param orig  function(drawer, rect) que chama o desenho original do KOReader para esta linha
--              (rect só vem quando a altura é a do plugin)
-- ctx.height: a altura do disfarce, em % da linha (veja Draw.heightOf); nil: a linha toda.
-- ctx.joins_left, ctx.joins_right: deste lado a linha continua em outro pedaço.
-- @param ctx   { prev_bottom = y da linha anterior do mesmo destaque (para a barra ficar contínua) }
-- ctx.stack: quantos destaques da mesma categoria já passaram por esta linha (0, 1, 2).
-- O desenho deste vai logo ao lado do anterior, colado: com a mesma cor parece uma linha
-- mais grossa; com cores diferentes, metade de cada cor.
function Draw.line(bb, rect, mask, color, orig, ctx)
    local short = ctx and ctx.height and shorten(rect, ctx.height)
    if short then rect = short end
    local x, y, w, h = rect.x, rect.y, rect.w, rect.h
    local n = min(2, (ctx and ctx.stack) or 0)
    if mask == "word" then return word_line(bb, x, y, w, h, n, ctx or {}) end
    local th = Draw.TH()
    -- Os padrões ficam atrás do texto, como o marca-texto: continuam com o tom dele.
    -- O marca-texto de dia é o do KOReader. À noite ele quase some: aí a faixa é nossa.
    -- De dia, só é nossa quando a cor precisou de ajuste para a letra aparecer.
    -- E também em cima de outro marca-texto, para as duas cores juntas não esconderem a letra.
    local own_fill = mask == "highlighter" and (Screen.night_mode or n > 0)
    if mask == "highlighter" and not own_fill and Draw.adjust and color and not Blitbuffer.isColor8(color) then
        local fit = Draw.tone(color, "fill")
        own_fill = fit.r ~= color.r or fit.g ~= color.g or fit.b ~= color.b
    end
    if mask ~= "invert" and (mask ~= "highlighter" or own_fill) then
        color = Draw.tone(color, ROLE[mask] or Draw.FILLS[mask] and "pattern" or "line")
    end
    if own_fill then
        paint(bb, x, y, w, h, n > 0 and Draw.overFill(color, n) or color)
        return orig("none")
    end
    if mask == "underline" then
        -- O sublinhado do KOReader é fino demais pra ver a cor: este é mais grosso.
        -- O "none" só desenha a marca de nota do KOReader, se houver.
        paint(bb, x, y + h - 1 + n * th, w, th, color, Blitbuffer.COLOR_GRAY_4)
        return orig("none")
    end
    if mask == "thin" or mask == "thick" then
        local t = mask == "thin" and max(1, floor(S(1) + 0.5)) or 2 * th
        -- O grosso começa mais pra cima, pra não encostar na linha de baixo.
        local up = mask == "thick" and th or 0
        paint(bb, x, y + h - 1 - up + n * t, w, t, color, Blitbuffer.COLOR_GRAY_4)
        return
    end
    if Draw.FILLS[mask] then return Draw.fillPattern(bb, x, y, w, h, color, mask, n) end
    if n > 0 and mask == "invert" then
        -- Inverter de novo desfaria o primeiro: o trecho fica invertido uma vez só.
        return orig("none")
    end
    if mask == "strike" then
        -- Fininho e por trás da letra, para não apagar o meio das palavras.
        local t = max(1, Size.line.medium)
        paint(bb, x, y + floor(h / 2) + n * t, w, t, color)
        return orig("none")
    end
    local native = Draw.NATIVE[mask]
    if native then return orig(native, short or nil) end
    if mask == "double" then
        local gap = max(2, S(1.5))
        local base = y + h - 1 + n * (2 * th + gap)
        paint(bb, x, base, w, th, color)
        paint(bb, x, base - th - gap, w, th, color)
    elseif mask == "dashed" or mask == "dotted" or mask == "wavy" or mask == "zigzag" then
        local lift = (mask == "wavy" or mask == "zigzag") and S(2) or 0
        local band = (mask == "wavy" or mask == "zigzag") and max(2, floor(S(1.8) + 0.5))
            or (mask == "dotted" and max(2, th)) or th
        patterned(bb, x, y + h - 1 - lift + n * band, w, color, mask)
    elseif mask == "outline" or mask == "frame" then
        local bw = max(1, Size.line.medium)
        if mask == "frame" then bw = max(bw + 1, S(3)) end
        if short then
            -- Os lados vão para fora do texto, com uma folga, para não cobrir a primeira e a última letra.
            local out = bw + max(1, floor(S(1.5)))
            local left, right = ctx.joins_left and 0 or out, ctx.joins_right and 0 or out
            x, w = x - left, w + left + right
        end
        local e = n * bw -- o contorno de fora abraça o de dentro
        x, y, w, h = x - e, y - e, w + 2 * e, h + 2 * e
        paint(bb, x, y, w, bw, color, Blitbuffer.COLOR_DARK_GRAY)
        paint(bb, x, y + h - bw, w, bw, color, Blitbuffer.COLOR_DARK_GRAY)
        -- Os lados sem os cantos: pintar duas vezes escureceria a cor.
        paint(bb, x, y + bw, bw, h - 2 * bw, color, Blitbuffer.COLOR_DARK_GRAY)
        paint(bb, x + w - bw, y + bw, bw, h - 2 * bw, color, Blitbuffer.COLOR_DARK_GRAY)
    elseif mask == "sidebar" then
        local bar_w = Draw.BAR_W()
        local bx = ctx.margin_x - ctx.bar_gap - bar_w - n * bar_w
        local top = y
        -- Junta com a linha anterior do mesmo destaque, para virar uma barra só.
        if ctx.prev_bottom and y - ctx.prev_bottom > 0 and y - ctx.prev_bottom < h then top = ctx.prev_bottom end
        paint(bb, max(0, bx), top, bar_w, y + h - top, color, Blitbuffer.COLOR_DARK_GRAY)
    end
    -- "none": nada
end

-- Ícones e etiquetas da margem, guardados para não recriar a cada página.
local cache = {}
local tint_masks = setmetatable({}, { __mode = "k" }) -- máscaras dos símbolos coloridos

local function icon_widget(plugin_path, name, size)
    local key = "i:" .. name .. ":" .. size
    if cache[key] == nil then
        local file = Draw.iconFile(plugin_path, name)
        local ok, w = pcall(IconWidget.new, IconWidget, { file = file, width = size, height = size, alpha = true })
        cache[key] = ok and w or false
    end
    return cache[key] or nil
end

-- A etiqueta usa a letra do plugin, em negrito.
local function tag_widget(text, size)
    local key = "t:" .. text .. ":" .. size
    if cache[key] == nil then
        local ok, w = pcall(function()
            return TextWidget.new(TextWidget, { text = text, face = require("konnotation/uifont").face(size, true),
                fgcolor = Blitbuffer.COLOR_BLACK, padding = 0 })
        end)
        cache[key] = ok and w or false
    end
    return cache[key] or nil
end

function Draw.freeCache()
    for _k, m in pairs(tint_masks) do pcall(m.free, m) end
    tint_masks = setmetatable({}, { __mode = "k" })
    for _k, w in pairs(cache) do if w then pcall(w.free, w) end end
    cache = {}
end

Draw.BAR_W = function() return max(2, S(3)) end
-- Menor tamanho legível do símbolo: ícone com uns 2,5 mm; etiqueta com letra 10.
Draw.MIN_ICON = function() return S(16) end
Draw.MIN_TAG = 10
Draw.TINY_TAG = 7 -- só na margem mais fina

--- Até onde "Aumentar a margem" abre, na medida das margens do KOReader: cabe um símbolo grande.
Draw.SYMBOL_ROOM = 37

-- Símbolos das cores: o tamanho de um sozinho na linha e o vão entre dois.
local SYMBOL_ALONE, SYMBOL_PAIR, SYMBOL_GAP = 24, 20, 3
local SYMBOL_AIR_LEAST = 4                  -- o menor respiro entre os símbolos e o texto (margem estreita)
local SYMBOL_LEAST = 12                     -- menor que isso não dá para reconhecer
local SYMBOL_TINY = 10                      -- na margem mais fina do KOReader, o que ainda cabe nela

--- Até onde os símbolos das cores vão à direita. O respiro é o lugar da barra lateral, mesmo em quem não tem
-- barra: assim todos ficam na mesma coluna. Só diminui, sem barra, se a margem for estreita.
function Draw.symbolsRight(n, text_x, bar_gap, has_bar)
    local air = 2 * bar_gap + Draw.BAR_W()
    if not has_bar then
        local free = text_x - S(1) - (n - 1) * S(SYMBOL_GAP) - n * S(SYMBOL_PAIR)
        air = max(S(SYMBOL_AIR_LEAST), min(air, free))
    end
    return text_x - air
end

--- Cabem n símbolos que dê para reconhecer até ali? (Num PDF a margem não pode crescer.)
function Draw.symbolsFit(n, right)
    return (right - S(1) - (n - 1) * S(SYMBOL_GAP)) / n >= S(SYMBOL_LEAST)
end

--- Os símbolos de uma linha do livro, lado a lado, na ordem em que os trechos começam. Sozinho, o símbolo é
-- grande; com mais de um, todos diminuem até caber. Numa margem estreita, em vez de virarem um borrão, eles
-- ficam um embaixo do outro. A margem do livro não muda por causa deles.
-- @param boxes  as caixas de Draw.marginBox, nessa ordem
-- @param icons  o nome do ícone de cada uma
-- @param right até onde eles vão à direita (Draw.symbolsRight)
-- @param outlined o símbolo leva contorno e fundo: a caixa ganha `edge`, a largura do contorno (dentro do tamanho)
-- @param limit  até onde podem ir numa margem fina: o começo do texto, ou a barra lateral (nil = right)
function Draw.shareLine(boxes, icons, rect, plugin_path, right, outlined, limit)
    local n, gap, least = #boxes, S(SYMBOL_GAP), S(SYMBOL_LEAST)
    limit = max(right, limit or right)
    local tallest = min(S(SYMBOL_ALONE), floor(rect.h * 0.85))
    local cols, rows = n, 1
    local function width(c) return floor((right - S(1) - (c - 1) * gap) / c) end
    while cols > 1 and width(cols) < least do cols = cols - 1 end
    rows = math.ceil(n / cols)
    local vgap = rows > 1 and S(1) or 0
    if rows > 1 then tallest = min(S(SYMBOL_ALONE), floor((rect.h - (rows - 1) * vgap) / rows)) end
    local size = min(tallest, width(cols))
    -- Margem fina: usa o respiro até o texto, e nunca fica menor que o menor que ainda se vê.
    if size < least and cols == 1 then size = max(S(SYMBOL_TINY), min(least, limit)) end
    if rows > 1 then size = min(size, max(tallest, 1)) end
    size = max(size, 1)
    local edge = outlined and max(2, floor(size * 0.13)) or nil
    local top = rect.y + floor((rect.h - rows * size - (rows - 1) * vgap) / 2)
    for i, b in ipairs(boxes) do
        local row, col = floor((i - 1) / cols), (i - 1) % cols
        local here = min(cols, n - row * cols) -- quantos há nesta fileira
        b.edge = edge
        b.widget = icon_widget(plugin_path, icons[i], size - 2 * (edge or 0)) or b.widget
        b.x = max(0, right - (here - col) * size - (here - col - 1) * gap)
        b.y, b.w, b.h = top + row * (size + vgap), size, size
    end
end

--- A coluna dos símbolos: até onde eles vão à direita. É a mesma para qualquer disfarce, sempre com o
-- lugar da barra lateral guardado, para ficarem alinhados e nunca colados na barra.
-- Margem estreita: o respiro diminui (para todos). Se nem assim couber, só quem não tem barra usa o lugar dela.
-- @param size  o tamanho que o símbolo quer ter: antes de encolher, ele chega mais perto do texto
function Draw.symbolColumn(margin_x, bar_gap, has_bar, size)
    local text, least = margin_x - bar_gap, Draw.MIN_ICON()
    local bar = text - Draw.BAR_W()
    for _i, need in ipairs({ max(size or least, least) + S(2), least + S(2) }) do
        for _j, right in ipairs({ bar - 3 * bar_gap, bar - bar_gap }) do
            if right >= need then return right end
        end
    end
    return has_bar and bar - 3 * bar_gap or text
end

--- Onde o símbolo da margem fica, sem desenhar. nil se não houver símbolo
-- ou se for uma etiqueta que não cabe e ctx.fit_only estiver ligado (na página do livro). O ícone sempre
-- aparece: numa margem estreita, ele encolhe até caber.
-- @treturn table|nil { widget, x, y, w, h }
function Draw.marginBox(rect, margin, ctx, has_bar)
    if not margin or margin.kind == "none" then return end
    local line_h = rect.h
    local size = max(Draw.MIN_ICON(), min(S(30), floor(line_h * 0.62)))
    local right = Draw.symbolColumn(ctx.margin_x, ctx.bar_gap, has_bar, size)
    local room = right - S(2)               -- espaço que sobra na margem
    local middle = right - min(size, max(room, Draw.MIN_ICON())) / 2 -- o meio da coluna
    local fit = ctx.fit_only
    local w, ww, hh
    if margin.kind == "icon" then
        -- Da altura das maiúsculas da linha, mas nunca menor que o tamanho padrão legível
        -- (letra do livro muito pequena não deixa o ícone virar um borrão).
        if size > room then
            -- Não cabe: diminui até caber, sem encostar na barra.
            if fit and room < Draw.MIN_ICON() then
                -- Margem fina: usa também o respiro, até a barra ou até o texto.
                local limit = has_bar and ctx.margin_x - ctx.bar_gap - Draw.BAR_W() or ctx.margin_x
                size = max(S(SYMBOL_TINY), min(Draw.MIN_ICON(), limit))
                w = icon_widget(ctx.plugin_path, margin.icon, size)
                if not w then return end
                return { widget = w, x = max(0, limit - size - S(SYMBOL_AIR_LEAST)),
                    y = rect.y + floor((line_h - size) / 2), w = size, h = size }
            end
            size = max(room, Draw.MIN_ICON())
        end
        w, ww, hh = icon_widget(ctx.plugin_path, margin.icon, size), size, size
    elseif margin.kind == "tag" and margin.text then
        -- A fonte cresce com a linha (o tamanho do KOReader já é multiplicado pela tela).
        -- Etiquetas curtas (1 ou 2 caracteres, como "!" ou "?!") ficam maiores, pra terem
        -- o mesmo peso dos ícones; as de 3 caracteres ficam no tamanho de antes.
        local unit = S(100) / 100
        local _, nchars = margin.text:gsub("[^\128-\191]", "")
        local factor, cap = 0.55, 20
        if nchars <= 1 then factor, cap = 0.72, 26
        elseif nchars == 2 then factor, cap = 0.62, 22 end
        -- Etiqueta larga numa margem estreita, sem barra: pode ir até perto do texto.
        local text_side = has_bar and right or ctx.margin_x - ctx.bar_gap
        local tag_room = text_side - S(2)
        local fsize = max(Draw.MIN_TAG, min(cap, floor(line_h * factor / unit)))
        w = tag_widget(margin.text, fsize)
        if fit then
            while w and w:getSize().w > room and fsize > Draw.MIN_TAG do
                fsize = fsize - 1
                w = tag_widget(margin.text, fsize)
            end
            -- Margem fina: a letra diminui mais um pouco e vai até o texto (ou até a barra). Se nem assim, não aparece.
            local limit = has_bar and right or ctx.margin_x
            while w and w:getSize().w > min(limit, max(tag_room, limit - S(1))) and fsize > Draw.TINY_TAG do
                fsize = fsize - 1
                w = tag_widget(margin.text, fsize)
            end
            if w and w:getSize().w > tag_room then
                if w:getSize().w > limit then return end
                local sz = w:getSize()
                return { widget = w, x = max(0, limit - sz.w - S(1)), y = rect.y + floor((line_h - sz.h) / 2), w = sz.w, h = sz.h }
            end
        end
        if w then
            local sz = w:getSize()
            ww, hh = sz.w, sz.h
            if ww > room then right = max(right, min(text_side, S(2) + ww)) end
        end
    end
    if not w then return end
    -- No meio da coluna; o que for mais largo que ela cresce para fora, nunca para o lado do texto.
    local x = min(floor(middle - ww / 2 + 0.5), right - ww)
    if ww > room then x = right - ww end
    if x < 0 then
        if ctx.fit_only then return end
        x = 0
    end
    return { widget = w, x = x, y = rect.y + floor((line_h - hh) / 2), w = ww, h = hh }
end

--- Pinta o símbolo da margem na cor do rótulo: o desenho preto do ícone (ou da etiqueta)
-- vira uma máscara, e a cor é aplicada por ela.
function Draw.paintColored(bb, box, color)
    color = Draw.lineColor(color)
    -- lineColor é a cor como ela deve aparecer; à noite a tela inverte tudo no fim.
    if Screen.night_mode then color = color:invert() end
    Draw.paintTinted(bb, box, color)
end

--- Um ícone com a mesma tinta da letra ao lado dele: num botão colorido, à noite, ela não é a do resto da tela.
function Draw.paintInk(bb, widget, x, y, size, ink)
    Draw.paintTinted(bb, { widget = widget, x = x, y = y, w = size, h = size }, ink)
end

-- O ícone como máscara: 255 onde tem tinta, 0 onde é vazio.
local function tint_mask(widget, w, h)
    local tint = tint_masks[widget]
    if not tint or tint:getWidth() ~= w or tint:getHeight() ~= h then
        tint = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
        tint:fill(Blitbuffer.COLOR_WHITE)
        local fg = widget.fgcolor
        if fg ~= nil then widget.fgcolor = Blitbuffer.COLOR_BLACK end
        widget:paintTo(tint, 0, 0)
        if fg ~= nil then widget.fgcolor = fg end
        -- Inverte os pontos de verdade: só a marca de "invertido" se perde à noite, e o símbolo vira um quadrado.
        tint:invertRect(0, 0, w, h)
        tint_masks[widget] = tint
    end
    return tint
end

local function blit_mask(bb, mask, x, y, color)
    local w, h = mask:getWidth(), mask:getHeight()
    if Blitbuffer.isColor8(color) then
        bb:colorblitFrom(mask, x, y, 0, 0, w, h, color)
    else
        bb:colorblitFromRGB32(mask, x, y, 0, 0, w, h, color)
    end
end

function Draw.paintTinted(bb, box, color)
    blit_mask(bb, tint_mask(box.widget, box.w, box.h), box.x, box.y, color)
end

-- A silhueta do ícone, com um contorno de r pontos em volta e os vazios de dentro preenchidos.
local outlines = setmetatable({}, { __mode = "k" })
local function outline_mask(widget, size, r)
    local out = outlines[widget]
    if out and out:getWidth() == size + 2 * r then return out end
    local src, n = tint_mask(widget, size, size), size + 2 * r
    local v, near = {}, {}
    for i = 0, n * n - 1 do v[i] = 0 end
    for dy = -r, r do
        for dx = -r, r do
            local k = min(1, r + 0.5 - math.sqrt(dx * dx + dy * dy))
            if k > 0 then near[#near + 1] = { dx, dy, k } end
        end
    end
    for y = 0, size - 1 do
        for x = 0, size - 1 do
            local a = src:getPixel(x, y):getColor8().a
            if a > 0 then
                for _i, d in ipairs(near) do
                    local i = (y + r + d[2]) * n + x + r + d[1]
                    v[i] = max(v[i], floor(a * d[3]))
                end
            end
        end
    end
    -- O que não se alcança vindo de fora é vazio de dentro: também fica branco.
    local outside, stack = {}, {}
    local function go(x, y)
        local i = y * n + x
        if x >= 0 and y >= 0 and x < n and y < n and not outside[i] and v[i] < 128 then
            outside[i] = true
            stack[#stack + 1] = i
        end
    end
    for i = 0, n - 1 do go(i, 0) go(i, n - 1) go(0, i) go(n - 1, i) end
    while #stack > 0 do
        local i = table.remove(stack)
        local x, y = i % n, floor(i / n)
        go(x + 1, y) go(x - 1, y) go(x, y + 1) go(x, y - 1)
    end
    out = Blitbuffer.new(n, n, Blitbuffer.TYPE_BB8)
    for y = 0, n - 1 do
        for x = 0, n - 1 do
            local i = y * n + x
            out:setPixel(x, y, Blitbuffer.Color8(outside[i] and v[i] or 255))
        end
    end
    outlines[widget] = out
    return out
end

--- O símbolo como um adesivo recortado: contorno e fundo brancos, no formato do próprio símbolo.
function Draw.paintOutlined(bb, widget, x, y, size, r, ink, paper)
    blit_mask(bb, outline_mask(widget, size, r), x - r, y - r, paper)
    Draw.paintInk(bb, widget, x, y, size, ink)
end

--- Símbolo da margem ao lado da 1ª linha de um destaque. Devolve onde ficou (ou nil).
function Draw.margin(bb, rect, margin, ctx, has_bar)
    local box = Draw.marginBox(rect, margin, ctx, has_bar)
    if box then box.widget:paintTo(bb, box.x, box.y) end
    return box
end

-- Balão de nota inteiro na tela. O KOReader dá só o x, a "gap" do texto, sem ver se cabe até a borda.
-- Primeiro chega mais perto do texto (até "near"); se faltar, encolhe (até "least"). Nunca passa da borda.
function Draw.fit_note_mark(x, size, gap, near, edge, least, screen_w)
    if x < edge then -- margem esquerda (tela espelhada): o texto fica à direita do balão
        local n = math.max(least, math.min(size, x + size + gap - near - edge))
        return edge, n
    end
    if x + size <= screen_w - edge then return x, size end
    local n = math.max(least, math.min(size, screen_w - edge - (x - gap + near)))
    return screen_w - edge - n, n
end

return Draw
