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
(MIT, veja CREDITOS.md), nos tamanhos deste plugin.

E o símbolo na margem (ícone ou etiqueta de até 3 letras), na altura da 1ª linha.

Hook: ReaderView:drawHighlightRect, só enquanto ReaderView:drawSavedHighlight desenha
(a seleção cinza continua do jeito do KOReader).

Highlight disguises and margin symbols, drawn on top of KOReader's own highlight rendering.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local IconWidget = require("ui/widget/iconwidget")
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
    if not Screen.night_mode and bb.multiplyRectRGB then
        bb:multiplyRectRGB(x, y, w, h, c)
    elseif gray then
        bb:paintRect(x, y, w, h, c)
    else
        bb:paintRectRGB32(x, y, w, h, Screen.night_mode and c:invert() or c)
    end
end
Draw.paint = paint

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
function Draw.fillPattern(bb, x, y, w, h, color, kind, n, gray)
    gray = gray or Blitbuffer.COLOR_GRAY_4
    local th = max(1, floor(S(1) + 0.5))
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
        or kind == "dots" and max(4, S(4)) or kind == "waves" and max(6, S(8)) or max(5, S(7))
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

--- Desenha uma linha de um destaque com o disfarce do tipo.
-- @param orig  function(drawer) que chama o desenho original do KOReader para esta linha
-- @param ctx   { prev_bottom = y da linha anterior do mesmo destaque (para a barra ficar contínua) }
-- ctx.stack: quantos destaques da mesma categoria já passaram por esta linha (0, 1, 2).
-- O desenho deste vai logo ao lado do anterior, colado: com a mesma cor parece uma linha
-- mais grossa; com cores diferentes, metade de cada cor.
function Draw.line(bb, rect, mask, color, orig, ctx)
    local x, y, w, h = rect.x, rect.y, rect.w, rect.h
    local n = min(2, (ctx and ctx.stack) or 0)
    local th = Draw.TH()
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
    if n > 0 and mask == "strike" then
        paint(bb, x, y + floor(h / 2) + n * th, w, th, color, Blitbuffer.COLOR_GRAY_4)
        return orig("none")
    end
    local native = Draw.NATIVE[mask]
    if native then return orig(native) end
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

--- Largura de margem que o símbolo precisa (para o "Sempre mostrar").
function Draw.neededMargin(bar_gap)
    -- símbolo + respiro antes da barra (3 × bar_gap) + barra + espaço até o texto
    return S(30) + 5 * bar_gap + Draw.BAR_W() + S(4)
end

--- A coluna dos símbolos: até onde eles vão à direita. É a mesma para qualquer disfarce, sempre com o
-- lugar da barra lateral guardado, para ficarem alinhados e nunca colados na barra.
-- Margem estreita: o respiro diminui (para todos). Se nem assim couber, só quem não tem barra usa o lugar dela.
function Draw.symbolColumn(margin_x, bar_gap, has_bar)
    local text, need = margin_x - bar_gap, Draw.MIN_ICON() + S(2)
    local bar = text - Draw.BAR_W()
    for _i, right in ipairs({ bar - 3 * bar_gap, bar - bar_gap }) do
        if right >= need then return right end
    end
    return has_bar and bar - 3 * bar_gap or text
end

--- Onde o símbolo da margem fica, sem desenhar. nil se não houver símbolo
-- ou se não couber e ctx.fit_only estiver ligado (o "Automático").
-- @treturn table|nil { widget, x, y, w, h }
function Draw.marginBox(rect, margin, ctx, has_bar)
    if not margin or margin.kind == "none" then return end
    local line_h = rect.h
    local right = Draw.symbolColumn(ctx.margin_x, ctx.bar_gap, has_bar)
    local room = right - S(2)               -- espaço que sobra na margem
    local size = max(Draw.MIN_ICON(), min(S(30), floor(line_h * 0.62)))
    local middle = right - min(size, max(room, Draw.MIN_ICON())) / 2 -- o meio da coluna
    local fit = ctx.fit_only                -- "Automático": se não couber legível, não aparece
    local w, ww, hh
    if margin.kind == "icon" then
        -- Da altura das maiúsculas da linha, mas nunca menor que o tamanho padrão legível
        -- (letra do livro muito pequena não deixa o ícone virar um borrão).
        if size > room then
            -- Não cabe: diminui até caber (sem encostar na barra). No "Automático", se ficar
            -- pequeno demais, não aparece; nos outros, fica no tamanho mínimo legível.
            if fit and room < Draw.MIN_ICON() then return end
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
            if w and w:getSize().w > tag_room then return end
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
    local w, h = box.w, box.h
    local tint = tint_masks[box.widget]
    if not tint or tint:getWidth() ~= w or tint:getHeight() ~= h then
        tint = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
        tint:fill(Blitbuffer.COLOR_WHITE)
        local fg = box.widget.fgcolor
        if fg ~= nil then box.widget.fgcolor = Blitbuffer.COLOR_BLACK end
        box.widget:paintTo(tint, 0, 0)
        if fg ~= nil then box.widget.fgcolor = fg end
        tint:invert()
        tint_masks[box.widget] = tint
    end
    if Blitbuffer.isColor8(color) then
        bb:colorblitFrom(tint, box.x, box.y, 0, 0, w, h, color)
    else
        bb:colorblitFromRGB32(tint, box.x, box.y, 0, 0, w, h, color)
    end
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
