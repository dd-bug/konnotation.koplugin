--[[--
O guia de novidades: aparece uma vez depois de uma atualização grande, na biblioteca ou no livro, só para quem já usava
o plugin. Cada tela é um momento da leitura (ler, marcar, corrigir, guardar palavras, as cores, as figurinhas, encontrar): mostra como ficou, com
uma demonstração, e deixa escolher ali mesmo. Fica também em Configuração e ajuda, para rever.

What's new, one reading moment per page, each with a live demo and its choice.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")

local Draw = require("konnotation/draw")
local I18n = require("konnotation/i18n")
local Meaning = require("konnotation/meaning")
local Palette = require("konnotation/palette")
local Setup = require("konnotation/setup")
local Themes = require("konnotation/themes")
local UIFont = require("konnotation/uifont")

local tr = I18n.tr
local floor, max = math.floor, math.max
local H = Setup.h
local S, fill, border = H.S, H.fill, H.border
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local PAGES = 7

--- Um tom pronto para pintar na janela (à noite, a tela inverte).
local function paintable(hex)
    local c = Blitbuffer.colorFromString(hex)
    return Screen.night_mode and c:invert() or c
end

local News = Setup:extend{
    name = "konnotation_news",
    wide = true, in_book = false, on_setup = nil, has_color = true,
    brief = false, -- só a tela com o que mudou na última versão
}

function News:init()
    self:initWindow()
    self:initModel()
    self.how = Meaning.selectMode(self.plugin) or "ask"
    self.symbols_now = self.o.symbols
    self.screen = self.brief and "_brief" or "_n0"
    self.page_n = 0
    self:build()
end

-- A abertura não tem as bolinhas das etapas: o conteúdo começa mais em cima.
function News:barHeights() return self.page_n == 0 and S(16) or S(44), S(84) end
function News:show(n) self.page_n = n; self:open("_n" .. n) end

function News:paintHeader(bb, x, y)
    if self.page_n == 0 then return end
    if self.page_n < PAGES then -- sair no meio, sem voltar até o começo
        local tw = self.close_tw
        tw:paintTo(bb, x + self.W - self.pad - tw:getSize().w, y + S(21) - floor(tw:getSize().h / 2))
    end
    local d, gap = S(10), S(6)
    local dx = x + floor((self.W - PAGES * d - (PAGES - 1) * gap) / 2)
    for i = 1, PAGES do
        if i <= self.page_n then fill(bb, dx, y + S(16), d, d, BLACK, floor(d / 2))
        else border(bb, dx, y + S(16), d, d, H.lw(), BLACK, floor(d / 2)) end
        dx = dx + d + gap
    end
end

--- Sair antes do fim: diz onde o guia fica.
function News:skip()
    self:close()
    UIManager:show(require("konnotation/notice").Info:new{ text = tr("news_later"), timeout = 5 })
end

function News:onTap(arg, ges)
    local pos = self:localPos(ges)
    if pos and pos.y < self.header_h and pos.x > self.W * 0.75 and self.page_n > 0 and self.page_n < PAGES then
        self:skip()
        return true
    end
    return Setup.onTap(self, arg, ges)
end

function News:nav()
    local n = self.page_n
    local leave = tr(self.in_book and "news_read" or "close")
    self.close_tw = self:textw(tr("close"), UIFont.face(13), nil, H.GRAY_TEXT())
    self.footer = {
        left = { text = tr("s_back"), tap = function() self:show(n - 1) end },
        right = n == PAGES and { text = leave, tap = function() self:close() end }
            or { text = tr("s_next"), tap = function() self:show(n + 1) end },
    }
end

function News:onSwipe(arg, ges)
    local dir = ges and ges.direction
    if self.screen == "_brief" and (dir == "west" or dir == "east") then return true end
    if dir == "west" and self.page_n < PAGES then self:show(self.page_n + 1) return true end
    if dir == "east" and self.page_n > 0 then self:show(self.page_n - 1) return true end
    -- Na primeira e na última tela não há para onde ir: o lado não faz nada.
    if dir ~= "north" and dir ~= "south" then return true end
    return Setup.onSwipe(self, arg, ges)
end

function News:head(title, lead)
    self:title(tr(title))
    self:para(tr(lead), { after = 12 })
    self:flex()
end

function News:label(text) self:para(tr(text), { face = self.f_h2, after = 4 }) end

--- Fatos curtos: o que dá para fazer agora, com o gesto.
function News:fact(icon, key) self:tip(icon, tr(key), UIFont.face(13)); self:gap(3) end

-- Abertura: por que esta janela apareceu, o que continua igual e o que o guia mostra.
function News:screen_n0()
    self:gap(4)
    local isz = S(34)
    local icon = self:ownIcon("konnotation_highlighter", isz)
    local name = self:textw(tr("plugin_name"), self.f_title, self.inner - isz - S(10))
    local all = isz + S(10) + name:getSize().w
    self:add{ x = floor((self.W - all) / 2), y = self.y, w = all, h = isz, draw = function(bb, x, y)
        icon:paintTo(bb, x, y)
        name:paintTo(bb, x + isz + S(10), y + floor((isz - name:getSize().h) / 2))
    end }
    self.y = self.y + isz + S(18)
    self:flex()
    self:title(tr("news0_title"))
    self:para(tr("news0_lead"), { after = 14 })
    self:startCard{ selected = true }
    self:para(tr("news0_same"), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
    self:para(tr("news0_same_sub"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 2 })
    self:endCard()
    -- Os idiomas novos, cada um escrito nele mesmo: tocar troca ali na hora.
    self:startCard{ tap = function() self:chooseLanguage() end }
    local arrow, ay = self:ownIcon("ui-chevron-right", S(14)), self.y
    self:para(tr("news0_langs"), { x = self:cx(), w = self:cw() - S(20), face = self.f_h2, after = 2 })
    self:para(tr("news0_langs_sub"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 2 })
    self:add{ x = self:cx() + self:cw() - S(14), y = ay, w = S(14), h = self.y - ay, draw = function(bb, x, y, it)
        arrow:paintTo(bb, x, y + floor((it.h - S(14)) / 2))
    end }
    self:endCard()
    self:flex()
    self:label("news0_topics")
    for i, o in ipairs({ { "ui-book-open", "news0_a" }, { "konnotation_highlighter", "news0_b" }, { "ui-arrows-horizontal", "news0_g" }, { "ui-magnifying-glass", "news0_c" },
        { "color-shapes-orange", self.has_color and "news0_d" or "news0_d_gray" }, { "ui-sticker", "news0_f" }, { "ui-dots-three-vertical", "news0_e" } }) do
        local h, sz = S(32), S(18)
        local ic, go = self:ownIcon(o[1], sz), self:ownIcon("ui-chevron-right", S(14))
        local tw = self:textw(tr(o[2]), UIFont.face(14), self.inner - S(56))
        local w = self.inner
        self:add{ x = self.pad, y = self.y, w = w, h = h, tap = function() self:show(i) end, draw = function(bb, x, y)
            ic:paintTo(bb, x, y + floor((h - sz) / 2))
            tw:paintTo(bb, x + S(30), y + floor((h - tw:getSize().h) / 2))
            go:paintTo(bb, x + w - S(14), y + floor((h - S(14)) / 2))
            bb:paintRect(x, y + h - 1, w, 1, H.GRAY_D())
        end }
        self.y = self.y + h
    end
    self:gap(8)
    self.footer = {
        left = { text = tr("news_skip"), tap = function() self:skip() end },
        right = { text = tr("news_start"), tap = function() self:show(1) end },
    }
end

--- Só o que mudou na 0.11.0, numa tela, para quem já viu o guia inteiro.
function News:screen_brief()
    self:gap(8)
    self:title(tr("newsb_title"))
    self:para(tr("newsb_lead"), { color = H.GRAY_TEXT(), after = 14 })
    self:flex()
    self:startCard{ selected = true }
    self:para(tr("newsb_margin"), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 3 })
    self:para(tr("newsb_margin_sub", tr("mg_menu")), { x = self:cx(), w = self:cw(), face = UIFont.face(14), after = 2 })
    self:endCard()
    for _i, o in ipairs({ { "ui-sticker", "newsb_stickers" }, { "ui-arrows-horizontal", "newsb_arrows", "news3_arrows" },
        { "ui-note-pencil", "newsb_note" }, { "ui-book-open", "newsb_old" } }) do
        self:flex()
        self:gap(6)
        self:tip(o[1], tr(o[3] or o[2]), self.f_h2)
        self:para(tr(o[2] .. "_sub"), { x = self.pad + S(28), w = self.inner - S(28), face = UIFont.face(14), after = 6 })
    end
    self:flex()
    self.footer = { single = true, right = { text = tr(self.in_book and "news_read" or "close"), tap = function() self:close() end } }
end

-- 1 · Ler: a letra aparece por cima da cor. O mesmo trecho, antes e agora.
--- Um trecho com a altura e o ajuste de cor pedidos. No livro, a faixa mede a linha inteira, e não só a letra.
function News:reading(height, adjust)
    self:page(tr("news1_page"), nil, { { mask = "highlighter", color = "pink" }, { mask = "highlighter", color = "dark" } })
    local it = self.items[#self.items]
    local draw = it.draw
    it.draw = function(...)
        local was, on = Draw.heightNow, Draw.adjust
        Draw.heightNow, Draw.adjust = function() return height * 1.25 end, adjust
        local ok, err = pcall(draw, ...)
        Draw.heightNow, Draw.adjust = was, on
        if not ok then error(err, 0) end
    end
end

function News:screen_n1()
    self:head("news1_title", "news1_lead")
    self.color_value.dark = paintable("#7A1F3D") -- uma cor escura, como as de alguns temas
    self:label("news1_before")
    self:reading(100, false)
    self:flex()
    self:label("news1_now")
    self:reading(Draw.heightNow("highlighter") or 100, Draw.adjust)
    self:flex()
    self:para(tr("height_menu"), { after = 6 })
    local now, opts = self.plugin:setting(Draw.KEY_HEIGHT), {}
    for _i, v in ipairs({ "thick", "medium", "slim" }) do
        opts[#opts + 1] = { text = tr("height_" .. v), selected = now == v,
            tap = function() self.plugin:setOption(Draw.KEY_HEIGHT, v); self:rebuild() end }
    end
    self:segmented(opts)
    self:flex()
    -- O ajuste já vem ligado: a pessoa precisa saber que ele existe, o que faz e que dá para desligar.
    self:startCard{ selected = Draw.adjust }
    local pad, inner = self.pad, self.inner
    self.pad, self.inner = self:cx(), self:cw()
    self.y = self.y - S(8)
    self:toggleRow(tr("adjust_on"), tr(Draw.adjust and "news1_adjust" or "news1_adjust_off"), Draw.adjust, function()
        Draw.adjust = not Draw.adjust
        self.plugin:setOption("konnotation_adjust_colors", Draw.adjust)
        self:rebuild()
    end, true)
    self.pad, self.inner = pad, inner
    self:endCard()
    self:nav()
end

-- 2 · Marcar: quantos passos cada jeito pede.
function News:steps(list, x)
    local h = S(30)
    for i, key in ipairs(list) do
        local tw = self:textw(tr(key), UIFont.face(13, UIFont.SEMI))
        local w = tw:getSize().w + S(20)
        self:add{ x = x, y = self.y, w = w, h = h, draw = function(bb, ax, ay)
            fill(bb, ax, ay, w, h, H.GRAY_E(), floor(h / 2))
            tw:paintTo(bb, ax + S(10), ay + floor((h - tw:getSize().h) / 2))
        end }
        x = x + w
        if i < #list then
            local ic = self:ownIcon("ui-chevron-right", S(14))
            self:add{ x = x + S(5), y = self.y + S(8), w = S(14), h = S(14), draw = function(bb, ax, ay) ic:paintTo(bb, ax, ay) end }
            x = x + S(24)
        end
    end
    self.y = self.y + h + S(4)
end

function News:screen_n2()
    self:head("news2_title", "news2_lead")
    for _i, o in ipairs({
        { "ask", { "news2_select", "news2_highlight", "news2_color" } },
        { "panel", { "news2_select", "news2_color" } },
        { "mark", { "news2_select" } },
    }) do
        self:startCard{ selected = self.how == o[1], tap = function()
            self.how = o[1]
            Meaning.setSelectMode(self.plugin, o[1])
            self:rebuild()
        end }
        self:para(tr("news2_" .. o[1]), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 6 })
        self:steps(o[2], self:cx())
        self:para(tr("news2_" .. o[1] .. "_sub"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 2 })
        self:endCard()
        self:flex(12)
    end
    self:flex()
    self:para(tr("news2_later", tr("marking_menu")), { face = self.f_small, color = H.GRAY_TEXT(), after = 4 })
    self:nav()
end

-- 3 · Corrigir: o que aconteceu, os passos e o resultado, no mesmo formato da página anterior.
function News:screen_n3()
    self:head("news3_title", "news3_lead")
    local list = {
        { "ui-arrows-horizontal", "word", { "news3_arrows" } },
        { "ui-book-open", "long", { "panel_more", "panel_extend", "news3_hold" } },
        { "ui-trash", "trash", { "news3_bin" } },
    }
    for i, o in ipairs(list) do
        local isz, x = S(22), self.pad + S(34)
        local icon, top = self:ownIcon(o[1], isz), self.y
        self:add{ x = self.pad, y = top, w = isz, h = isz, draw = function(bb, ax, ay) icon:paintTo(bb, ax, ay) end }
        self:para(tr("news3_" .. o[2]), { x = x, face = self.f_h2, after = 8 })
        self:steps(o[3], x)
        self:gap(4)
        self:para(tr("news3_" .. o[2] .. "_sub"), { x = x, face = UIFont.face(14), after = 14 })
        if i < #list then
            self:flex(24)
            self:add{ x = self.pad, y = self.y, w = self.inner, h = 1, draw = function(bb, ax, ay)
                bb:paintRect(ax, ay, self.inner, 1, H.GRAY_D())
            end }
            self:gap(16)
            self:flex(24)
        end
    end
    self:nav()
end

-- 4 · Palavras: do dicionário para a página, com o significado.
function News:screen_n4()
    self:head("news4_title", "news4_lead")
    self:page(tr("news4_page"), tr("w1_page_by"), { { mask = "word", color = "gray" } })
    self:startCard()
    self:para(tr("news4_word"), { x = self:cx(), w = self:cw(), face = self.f_h2, after = 2 })
    self:para(tr("news4_note"), { x = self:cx(), w = self:cw(), face = UIFont.face(13), after = 2 })
    self:endCard()
    self:flex()
    self:label("news4_how")
    self:fact("ui-magnifying-glass", "news4_a")
    self:fact("ui-note-pencil", self.floatdict and "news4_b_fd" or "news4_b")
    self:flex()
    self:toggleRow(tr("word_opt"), nil, Meaning.on(), function()
        G_reader_settings:saveSetting(Meaning.KEY, not Meaning.on())
        self:rebuild()
    end)
    self:flex()
    self:gap(6)
    if self.floatdict then
        self:label("news4_fd")
        self:fact("konnotation_highlighter", "news4_fd_mark")
        self:fact("ui-book-open", "news4_fd_list")
    else
        self:fact("ui-book-open", "news4_fd_tip")
    end
    self:nav()
end

--- As cores em uso agora. No tema personalizado, diz de onde elas vêm e o que acontece ao trocar.
function News:themeInUse()
    local now = Themes.current()
    local custom = now.id == Themes.CUSTOM
    local tones = Themes.colors(now.id, nil, self.base)
    local d, h = S(16), S(24)
    local name = self:textw(tr("news5_in_use", now.name), self.f_h2, floor(self.inner * 0.55))
    if custom then self:startCard{ selected = true } end
    local x0, w0 = custom and self:cx() or self.pad, custom and self:cw() or self.inner
    self:add{ x = x0, y = self.y, w = w0, h = h, draw = function(bb, x, y)
        name:paintTo(bb, x, y + floor((h - name:getSize().h) / 2))
        for i, hex in ipairs(tones) do
            fill(bb, x + w0 - (#tones - i + 1) * (d + S(4)) + S(4), y + floor((h - d) / 2), d, d, paintable(hex), floor(d / 2))
        end
    end }
    self.y = self.y + h + S(custom and 4 or 8)
    if custom then
        self:para(tr("news5_custom"), { x = x0, w = w0, face = UIFont.face(13), after = 2 })
        self:endCard()
    end
end

function News:useTheme(id)
    local function use() self.on_theme(id); self:rebuild() end
    if Themes.current().id ~= Themes.CUSTOM then return use() end
    UIManager:show(require("konnotation/notice").Ask:new{
        text = tr("themes_custom_ask", Themes.get(id).name), danger = true,
        ok_text = tr("themes_custom_yes"), cancel_text = tr("cancel"), ok_callback = use,
    })
end

-- 5 · Cores: com cor, os temas; sem cor, um símbolo para cada uma.
function News:screen_n5()
    if not self.has_color then return self:symbolsPage() end
    self:head("news5_title", "news5_lead")
    local seen = self.theme or Themes.current().id
    local colors = Themes.colors(seen, nil, self.base)
    local raw = self.color_value
    self.color_value = {}
    for i, key in ipairs(Themes.KEYS) do
        self.color_value[Palette.idFor(key)] = paintable(colors[i])
    end
    self:page(tr("news5_page"), tr("w1_page_by"), {
        { mask = "highlighter", color = "yellow", icon = "margin-heart" },
        { mask = "wavy", color = "red", icon = "margin-sparkle" },
        { mask = "highlighter", color = "blue", icon = "margin-star" },
    })
    self.color_value = raw
    self:flex()
    self:themeInUse()
    self:flex()
    local cols, gap, h = 3, S(8), S(56)
    local w = floor((self.inner - (cols - 1) * gap) / cols)
    for i, t in ipairs(Themes.list) do
        local c, r = (i - 1) % cols, floor((i - 1) / cols)
        local name = self:textw(t.name, UIFont.face(13, UIFont.SEMI), w - S(16))
        local tones, on = Themes.colors(t.id, nil, self.base), t.id == seen
        self:add{ x = self.pad + c * (w + gap), y = self.y + r * (h + gap), w = w, h = h,
            tap = function() self.theme = t.id; self:rebuild() end,
            draw = function(bb, x, y)
                fill(bb, x, y, w, h, WHITE, S(10))
                border(bb, x, y, w, h, on and S(2.5) or H.lw(), on and BLACK or H.GRAY_D(), S(10))
                name:paintTo(bb, x + S(8), y + S(8))
                local n, d = 6, S(18)
                local step = floor((w - S(16) - d) / (n - 1))
                for k = 1, n do
                    fill(bb, x + S(8) + (k - 1) * step, y + h - d - S(9), d, d, paintable(tones[k]), floor(d / 2))
                end
            end }
    end
    self.y = self.y + math.ceil(#Themes.list / cols) * (h + gap) + S(4)
    if seen ~= Themes.current().id then
        self:button(tr("news5_use", Themes.get(seen).name), function() self:useTheme(seen) end, { face = self.f_h2, h = 44 })
    else -- o lugar do botão, para a tela não pular
        local tw = self:textw(tr("news5_pick"), UIFont.face(13), self.inner, H.GRAY_TEXT())
        self:add{ x = self.pad, y = self.y, w = self.inner, h = S(44), draw = function(bb, x, y)
            tw:paintTo(bb, x + floor((self.inner - tw:getSize().w) / 2), y + floor((S(44) - tw:getSize().h) / 2))
        end }
        self.y = self.y + S(52)
    end
    if Themes.current().id ~= Themes.CUSTOM then self:fact("color-shapes-orange", "news5_symbols") end -- com o aviso, não cabe
    self:nav()
end

--- Sem cor na tela: a mesma página da configuração rápida. A escolha vale na hora.
function News:rebuild()
    if not self.has_color and self.page_n == 5 and self.o.symbols ~= self.symbols_now then
        self.symbols_now = self.o.symbols
        self.on_symbols(self.o.symbols)
    end
    Setup.rebuild(self)
end

function News:symbolsPage()
    Setup.screen3(self)
    self:nav()
end

-- 6 · Figurinhas: o que fazer quando ela não cabe na margem, com a página de exemplo mudando junto.
function News:stickerPage(sides)
    local w, h = self.inner, S(100)
    local size = S(54)
    local ratio = 1
    local full = self:stickerImage(size)
    if full then ratio = full.w / full.h end
    -- O mesmo exemplo da pergunta que aparece ao colar uma figurinha maior que a margem.
    local sample = {
        sides = sides, image_ratio = ratio,
        paint_image = function(bb, x, y, ih)
            local img = self:stickerImage(max(1, floor(ih)))
            if img then require("konnotation/stickerimage").paint(bb, img, x - floor(img.w / 2), y - floor(img.h / 2)) end
        end,
    }
    self:add{ x = self.pad, y = self.y, w = w, h = h, draw = function(bb, x, y)
        require("konnotation/stickerui").Ask.paintPage(sample, bb, x, y, w, h)
    end }
    self.y = self.y + h + S(12)
end

--- Uma margem: fechada, mostra a resposta; aberta, as quatro opções.
function News:sideCard(sides, side)
    local open = self.side_open == side
    self:startCard{ selected = open }
    local x0, w, h = self:cx(), self:cw(), S(24)
    local name = self:textw(tr("stk_side_" .. side), self.f_h2, floor(w * 0.45))
    local now = not open and self:textw(tr("stk_room_" .. sides[side]), UIFont.face(13), floor(w * 0.55) - S(26))
    local arrow = not open and self:ownIcon("ui-chevron-right", S(14))
    self:add{ x = x0, y = self.y, w = w, h = h, tap = function() self.side_open = side; self:rebuild() end, draw = function(bb, x, y)
        name:paintTo(bb, x, y + floor((h - name:getSize().h) / 2))
        if open then return end
        now:paintTo(bb, x + w - S(22) - now:getSize().w, y + floor((h - now:getSize().h) / 2))
        arrow:paintTo(bb, x + w - S(14), y + floor((h - S(14)) / 2))
    end }
    self.y = self.y + h
    if open then
        self:gap(6)
        local cw, rh, d, dot = floor(w / 2), S(34), S(18), S(9)
        for i, id in ipairs({ "ask", "room", "shrink", "none" }) do
            local tw = self:textw(tr("stk_room_" .. id), UIFont.face(13), cw - S(30))
            self:add{ x = x0 + (i - 1) % 2 * cw, y = self.y + floor((i - 1) / 2) * rh, w = cw, h = rh, tap = function()
                sides[side] = id
                self.plugin:saveStickerSidesAll(sides)
                self:rebuild()
            end, draw = function(bb, x, y)
                local cy = y + floor(rh / 2)
                border(bb, x, cy - floor(d / 2), d, d, S(1.5), BLACK, floor(d / 2))
                if sides[side] == id then
                    fill(bb, x + floor((d - dot) / 2), cy - floor(d / 2) + floor((d - dot) / 2), dot, dot, BLACK, floor(dot / 2))
                end
                tw:paintTo(bb, x + S(26), cy - floor(tw:getSize().h / 2))
            end }
        end
        self.y = self.y + 2 * rh
    end
    self:gap(open and 2 or 7)
    self:endCard()
end

function News:screen_n6()
    self:head("news6_title", "news6_lead")
    local sides = self.plugin:stickerSidesAll()
    self:label("news6_margin")
    self:gap(4)
    self:stickerPage(sides)
    -- Cada margem é uma pergunta separada: a resposta fica sempre à vista, e só uma lista abre por vez.
    self.side_open = self.side_open or "left"
    for _i, side in ipairs({ "left", "right" }) do self:sideCard(sides, side) end
    self:para(tr("news6_sides", tr("mg_menu"), tr("mg_stickers")), { face = self.f_small, color = H.GRAY_TEXT(), after = 4 })
    self:flex()
    self:label("news6_also")
    self:fact("ui-sticker", "news6_edit")
    self:fact("ui-lock-open", "news6_fade")
    self:fact("ui-arrows-horizontal", "news6_swipe")
    self:nav()
end

-- 7 · Encontrar: pelo que a pessoa quer fazer, e não pelo nome da função.
function News:screen_n7()
    self:head("news7_title", "news7_lead")
    for _i, r in ipairs({
        { "news7_a", "colors_menu" }, { "news7_b", "menu_masks" }, { "news7_c", "marking_menu" },
        { "news7_m", "mg_menu" }, { "news7_d", "plugins_menu" }, { "news7_e", "text_menu" }, { "news7_f", "about" },
    }) do
        local l = self:textw(tr(r[1]), UIFont.face(14), floor(self.inner * 0.52))
        local v = self:textw(tr(r[2]), UIFont.face(14, UIFont.SEMI), floor(self.inner * 0.46))
        local h, w = S(36), self.inner
        self:add{ x = self.pad, y = self.y, w = w, h = h, draw = function(bb, x, y)
            l:paintTo(bb, x, y + floor((h - l:getSize().h) / 2))
            v:paintTo(bb, x + w - v:getSize().w, y + floor((h - v:getSize().h) / 2))
            bb:paintRect(x, y + h - 1, w, 1, H.GRAY_D())
        end }
        self.y = self.y + h
    end
    self:gap(12)
    self:flex()
    self:label("news7_also")
    self:fact("konnotation_highlighter", "news7_labels")
    self:fact("ui-arrow-clockwise", "news7_sync")
    self:fact("ui-note-pencil", "news7_note")
    self:flex()
    self:button(tr("news7_setup"), function()
        self:close()
        if self.on_setup then self.on_setup() end
    end)
    self:para(tr("news7_again"), { face = self.f_small, color = H.GRAY_TEXT(), after = 4 })
    self:nav()
end

return News
