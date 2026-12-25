--[[--
A janela dos "Temas de cores": a lista e a prévia de um tema. Nada muda até "Usar este tema".

Na prévia, o trecho do livro aparece com o disfarce da categoria escolhida, e cada cor com o rótulo e o nome dela.
Tocar em duas cores troca as duas de lugar. "Ver com outro" só muda o preset da prévia.

Usa o mesmo jeito de montar a tela da configuração rápida.

The color themes window: the list and the preview of a theme.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local Font = require("ui/font")
local PTF = require("ui/widget/textboxwidget")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")

local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local Setup = require("konnotation/setup")
local Themes = require("konnotation/themes")
local UIFont = require("konnotation/uifont")

local tr = I18n.tr
local floor, max = math.floor, math.max
local H = Setup.h
local S, fill, border = H.S, H.fill, H.border

local Window = Setup:extend{
    name = "konnotation_themes",
    adjust = true,       -- sem as bolinhas das etapas
    store = nil,
    default_id = nil,    -- o preset padrão da pessoa
    book_id = nil,       -- o preset do livro aberto
    base = nil,          -- function(id) -> a cor sem tema
    symbols_on = false,  -- os símbolos das cores estão ligados (valem as cores do plugin)
    on_choose = nil,     -- function(id, ordem)
}

function Window:init()
    self:initWindow()
    self.f_italic = Font:getFace("noto/NotoSans-Italic.ttf", 11) or self.f_small
    self.preset_id = self.preset_id or self.book_id or self.default_id
    self.screen = "_list"
    self:build()
end

--- Um tom pronto para pintar na janela (à noite, a tela inverte).
local function paintable(hex)
    local c = Blitbuffer.colorFromString(hex)
    return Screen.night_mode and c:invert() or c
end

function Window:open(screen)
    self.screen, self.scroll = screen, 0
    self:rebuild()
end

-- A lista ------------------------------------------------------------------------------------

function Window:screen_list()
    self:gap(12)
    self:title(tr("themes_menu"))
    local now = Themes.current()
    local lead = tr("themes_lead")
    if self.symbols_on then lead = tr("themes_symbols")
    elseif self.before then lead = tr("themes_now", now.name, self.before) end
    local gap = S(10)
    if now.id == Themes.CUSTOM then self:customInUse(now, gap) end
    self:para(lead, { after = 10 })
    local w, h = floor((self.inner - gap) / 2), S(84)
    for i, t in ipairs(Themes.list) do
        local x = self.pad + ((i - 1) % 2) * (w + gap)
        local on = t.id == now.id
        local name = self:textw(t.name, self.f_h2, w - S(24))
        local author = self:textw(t.author .. (on and " · " .. tr("themes_in_use") or ""), self.f_small, w - S(24))
        local colors = Themes.colors(t.id, nil, self.base)
        self:add{ x = x, y = self.y, w = w, h = h, id = t.id, tap = function() self:preview(t.id) end, draw = function(bb, ax, ay)
            fill(bb, ax, ay, w, h, Blitbuffer.COLOR_WHITE, S(10))
            border(bb, ax, ay, w, h, on and max(3, S(2.5)) or H.lw(), on and Blitbuffer.COLOR_BLACK or H.GRAY_D(), S(10))
            name:paintTo(bb, ax + S(12), ay + S(7))
            author:paintTo(bb, ax + S(12), ay + S(7) + name:getSize().h)
            local cell = floor((w - S(24)) / #colors)
            for j, hex in ipairs(colors) do
                fill(bb, ax + S(12) + (j - 1) * cell, ay + h - S(29), cell, S(19), paintable(hex), 0)
            end
        end }
        if i % 2 == 0 or i == #Themes.list then self.y = self.y + h + gap end
    end
    self.footer = { left = { text = tr("s1_close"), tap = function() self:close() end } }
end

--- O tema personalizado em uso: fica em cima, fora da lista. Tocar nele mostra as cores e deixa mudar de novo.
function Window:customInUse(now, gap)
    local w, h = self.inner, S(84)
    local name = self:textw(now.name, self.f_h2, w - S(24))
    local note = self:textw(tr("themes_custom_note") .. " · " .. tr("themes_in_use"), self.f_small, w - S(24))
    self:add{ x = self.pad, y = self.y, w = w, h = h, id = now.id, tap = function() self:preview(now.id) end, draw = function(bb, x, y)
        border(bb, x, y, w, h, max(3, S(2.5)), Blitbuffer.COLOR_BLACK, S(10))
        name:paintTo(bb, x + S(12), y + S(7))
        note:paintTo(bb, x + S(12), y + S(7) + name:getSize().h)
        local cell = floor((w - S(24)) / #now)
        for j, hex in ipairs(now) do fill(bb, x + S(12) + (j - 1) * cell, y + h - S(29), cell, S(19), paintable(hex), 0) end
    end }
    self.y = self.y + h + gap
end

-- A prévia -----------------------------------------------------------------------------------

function Window:preview(id)
    self.theme, self.order = Themes.get(id), Themes.order(id)
    self.text_id = self.theme.base or id -- o personalizado mostra o trecho do tema de onde veio
    self.picked, self.swapped = nil, nil
    self:open("_preview")
end

--- A categoria escolhida do preset da prévia e as abas.
function Window:tabs()
    local p = self.store:get(self.preset_id) or self.store:get(self.default_id)
    local opts, first, chosen = {}, nil, nil
    for slot = 1, 4 do
        local t = p.types[slot]
        if t and t.enabled ~= false then
            first = first or t
            if t.slot == self.sel_slot then chosen = t end
        end
    end
    chosen = chosen or first
    for slot = 1, 4 do
        local t = p.types[slot]
        if t and t.enabled ~= false then
            opts[#opts + 1] = { text = self:t(t.name), selected = t == chosen, tab = t.tab or slot,
                tap = function() self.sel_slot = t.slot; self:rebuild() end }
        end
    end
    table.sort(opts, function(a, b) return a.tab < b.tab end)
    return p, chosen, opts
end

--- O rótulo de uma cor nesta categoria, ou nil.
local function label_of(t, i)
    local l = t and t.label_by_id[Palette.idFor(Themes.KEYS[i])]
    return l
end

--- O nome da cor no tema que está sendo visto, e não no que está em uso.
function Window:colorOf(i) return (Themes.nameAt(self.theme.id, i, self.order)) end

--- O rótulo; sem nome próprio, o nome da cor. O segundo valor diz se é o nome próprio de um rótulo.
function Window:nameOf(t, i)
    local l = label_of(t, i)
    if l and not Preset.mirroredColor(l.label, self.lang) then return self:t(l.label), true end
    return self:colorOf(i), false
end

--- As cores do trecho: as do texto que estão no painel; no lugar das outras, a próxima que estiver.
function Window:markColors(words, t)
    local map, used = {}, {}
    for _i, w in ipairs(words) do
        if w.mark and label_of(t, w.mark + 1) then map[w.mark], used[w.mark + 1] = w.mark + 1, true end
    end
    for _i, w in ipairs(words) do
        if w.mark and not map[w.mark] then
            for step = 1, #Themes.KEYS do
                local at = (w.mark + step) % #Themes.KEYS + 1
                if label_of(t, at) and not used[at] then map[w.mark], used[at] = at, true break end
            end
            map[w.mark] = map[w.mark] or w.mark + 1
        end
    end
    return map
end

--- O trecho do livro, em linhas, com o disfarce da categoria.
function Window:excerpt(t, colors)
    local face = UIFont.reader(self.plugin and self.plugin.ui, 15)
    local words = Themes.words(tr("th_" .. self.text_id .. "_text"))
    local map = self:markColors(words, t)
    local p = S(14)
    -- A Barra fica na borda, como no livro: uma só, ao lado do trecho inteiro, na cor da primeira marca.
    local edge = t.mask == "sidebar"
    local left = p + (edge and S(8) or 0)
    local width = self.inner - left - p
    local function size(text) return self:textw(text, face):getSize() end
    local space = size("a a").w - size("aa").w
    -- Palavras coladas (uma marca e a vírgula depois dela) não se separam.
    -- O marca-texto passa um pouco da palavra: as marcas ganham um respiro dos lados.
    local air = (t.mask == "highlighter" or t.mask == "invert") and S(3) or 0
    local units = {}
    for _i, w in ipairs(words) do
        w.w = size(w.text).w
        if w.glue and #units > 0 then
            local u = units[#units]
            u[#u + 1], u.w = w, u.w + w.w
        else units[#units + 1] = { w, w = w.w } end
    end
    local lines, x = { {} }, 0
    for _i, u in ipairs(units) do
        if x > 0 and x + space + u.w > width - 2 * air then lines[#lines + 1], x = {}, 0 end
        if x > 0 then x = x + space end
        local line = lines[#lines]
        for j, w in ipairs(u) do
            local last = line[#line]
            if (last and last.mark or nil) ~= w.mark and (last or w.mark) then x = x + air end
            if last and last.mark == w.mark then
                last.text = last.text .. (j == 1 and " " or "") .. w.text
            else line[#line + 1] = { text = w.text, mark = w.mark, x = x } end
            x = x + w.w
        end
    end
    local lh = floor(size("Ág").h * 1.28)
    local credit = tr("th_" .. self.text_id .. "_credit")
    if credit:match("^th_") then credit = tr("themes_credit") end
    credit = credit ~= "-" and self:textw(credit, self.f_italic, width, H.GRAY_TEXT()) or nil
    local h = 2 * S(10) + #lines * lh + (credit and credit:getSize().h or 0)
    local first
    for _i, w in ipairs(words) do first = first or w.mark end
    for _i, line in ipairs(lines) do
        for _j, r in ipairs(line) do r.tw = self:textw(r.text, face) end
    end
    self:add{ x = self.pad, y = self.y, w = self.inner, h = h, draw = function(bb, ax, ay)
        border(bb, ax, ay, self.inner, h, H.lw(), H.GRAY_D(), S(10))
        local bottom -- onde a Barra acabou na linha de cima, para virar uma só
        for i, line in ipairs(lines) do
            local ly = ay + S(10) + (i - 1) * lh + floor((lh - size("Ág").h) / 2)
            if edge and first then
                bottom = self:paintEdgeBar(bb, ax + left, ly, line[1].tw:getSize().h, paintable(colors[map[first]]), bottom)
            end
            for _j, r in ipairs(line) do
                if r.mark and not edge then
                    self:paintSample(bb, r.tw, ax + left + r.x, ly, t.mask or "none", paintable(colors[map[r.mark]]))
                else r.tw:paintTo(bb, ax + left + r.x, ly) end
            end
        end
        if credit then credit:paintTo(bb, ax + self.inner - p - credit:getSize().w, ay + h - S(8) - credit:getSize().h) end
    end }
    self.y = self.y + h + S(8)
end

--- As dez cores, com o rótulo e o nome de cada uma. Tocar em duas troca as duas de lugar.
-- Embaixo do rótulo vai o nome da cor (uma vez só, se ele já é o rótulo) ou o aviso de desativado.
function Window:swatches(t, colors)
    local cols, gap = 5, S(7)
    local w, sh = floor((self.inner - (cols - 1) * gap) / cols), S(30)
    local lab_h = self:textw("Ág", self.f_small):getSize().h
    local off_h = self:textw("Ág", self.f_italic):getSize().h
    local under_h = max(lab_h, off_h)
    for r = 0, 1 do
        local h = sh + S(3) + lab_h
        for c = 1, cols do
            local _name, own = self:nameOf(t, r * cols + c)
            if own or not label_of(t, r * cols + c) then h = sh + S(3) + lab_h + under_h - S(2) end
        end
        for c = 1, cols do
            local i = r * cols + c
            local on = label_of(t, i) ~= nil
            local text, own = self:nameOf(t, i)
            local name = self:textw(text, on and UIFont.face(12, UIFont.SEMI) or self.f_small, w)
            local under = own and self:textw(self:colorOf(i), self.f_small, w)
                or not on and self:textw(tr("themes_off"), self.f_italic, w, H.GRAY_TEXT())
            local color = paintable(colors[i])
            local hot = self.picked == i or (self.swapped and (self.swapped[1] == i or self.swapped[2] == i))
            self:add{ x = self.pad + (c - 1) * (w + gap), y = self.y, w = w, h = h, swatch = i,
                tap = function() self:pick(i) end, draw = function(bb, x, y)
                    local e = hot and max(3, S(2.5)) or 0
                    if hot then fill(bb, x, y, w, sh, Blitbuffer.COLOR_BLACK, S(9)) end
                    if hot then fill(bb, x + e, y + e, w - 2 * e, sh - 2 * e, Blitbuffer.COLOR_WHITE, S(7)); e = e + H.lw() * 2 end
                    fill(bb, x + e, y + e, w - 2 * e, sh - 2 * e, color, S(6))
                    if not hot then border(bb, x, y, w, sh, H.lw(), H.GRAY_D(), S(6)) end
                    name:paintTo(bb, x + floor((w - name:getSize().w) / 2), y + sh + S(3))
                    if under then under:paintTo(bb, x + floor((w - under:getSize().w) / 2), y + sh + S(1) + lab_h) end
                end }
        end
        self.y = self.y + h + S(6)
    end
end

--- Tocou numa cor: a primeira fica marcada; a segunda troca com ela. A mesma de novo desmarca.
function Window:pick(i)
    if not self.picked then self.picked, self.swapped = i, nil
    elseif self.picked == i then self.picked = nil
    else
        local a, o = self.picked, self.order
        o[a], o[i] = o[i], o[a]
        self.picked, self.swapped = nil, { a, i }
    end
    self:rebuild()
end

function Window:choosePreset()
    local d
    local rows = {}
    for _i, p in ipairs(self.store:listWithLabels{ self.default_id or false, self.book_id or false, self.preset_id or false }) do
        local text = (p.id == self.preset_id and "● " or "○ ") .. self:t(p.name)
        if p.id == self.default_id then text = text .. "  ·  " .. tr("themes_default") end
        rows[#rows + 1] = { { text = text, align = "left", callback = function()
            UIManager:close(d)
            self.preset_id, self.sel_slot = p.id, nil
            self:rebuild()
        end } }
    end
    d = ButtonDialog:new{ title = tr("themes_which"), buttons = rows }
    UIManager:show(d)
end

function Window:presetName(id)
    local p = id and self.store:get(id)
    return p and self:t(p.name)
end

function Window:screen_preview()
    local th = self.theme
    self:gap(10)
    self:title(th.name)
    local custom = th.id == Themes.CUSTOM
    self:para(custom and tr("themes_custom_text") or th.author .. ". " .. tr("th_" .. th.id .. "_style"), { after = 8 })
    local p, t, opts = self:tabs()
    -- Com qual preset, e o botão para ver com outro.
    local btn = self:textw(tr("themes_other"), UIFont.face(13, true), floor(self.inner * 0.4))
    local bw, bh = btn:getSize().w + S(24), S(34)
    local seen = self:textw(tr("themes_seen", self:t(p.name)) .. " *", self.f_body, self.inner - bw - S(10))
    self:add{ x = self.pad, y = self.y, w = self.inner - bw - S(10), h = bh, draw = function(bb, x, y)
        seen:paintTo(bb, x, y + floor((bh - seen:getSize().h) / 2))
    end }
    self:add{ x = self.pad + self.inner - bw, y = self.y, w = bw, h = bh, id = "other", tap = function() self:choosePreset() end,
        draw = function(bb, x, y)
            border(bb, x, y, bw, bh, H.lw(), Blitbuffer.COLOR_BLACK, S(9))
            btn:paintTo(bb, x + S(12), y + floor((bh - btn:getSize().h) / 2))
        end }
    self.y = self.y + bh + S(8)
    self:segmented(opts)
    local colors = Themes.colors(th.id, self.order, self.base)
    self:excerpt(t, colors)
    local hint = tr("themes_swap")
    if self.picked then hint = tr("themes_picked", (self:nameOf(t, self.picked)))
    elseif self.swapped then hint = tr("themes_swapped", self:nameOf(t, self.swapped[1]), (self:nameOf(t, self.swapped[2]))) end
    self:para(hint, { after = 6 })
    self:swatches(t, colors)
    -- Um respiro entre as cores e os textos. Com um botão ali, é ele que separa.
    local top = self.y + S(10) -- sem contar o botão, para a letra de baixo não mudar ao trocar as cores
    local plain = Themes.isPlain(self.order)
    if not plain then
        self:button(tr("themes_reset"), function()
            self.order, self.picked, self.swapped = Themes.plainOrder(), nil, nil
            self:rebuild()
        end, { h = 34 })
    end
    self.footer = {
        left = { text = tr("s_back"), tap = function() self:open("_list") end },
        right = { text = tr("themes_use"), tap = function() self:use() end },
    }
    local function strong(head, text) return PTF.PTF_HEADER .. PTF.PTF_BOLD_START .. head .. PTF.PTF_BOLD_END .. " " .. text end
    local tips = custom and {} or { strong(tr("themes_good"), tr("th_" .. th.id .. "_good")), strong(tr("themes_care"), tr("th_" .. th.id .. "_care")) }
    -- É só para ver: o preset padrão (e o do livro, se for outro) não muda.
    local def, book = self:presetName(self.default_id) or "", self:presetName(self.book_id)
    local note = (book and self.book_id ~= self.default_id) and tr("themes_note_book", def, book) or tr("themes_note", def)
    note = "* " .. note .. " " .. tr("themes_note_all")
    -- A maior letra que cabe sem rolar; a menor ainda é boa de ler.
    local face, note_face, over
    for _i, size in ipairs({ 15, 14, 13 }) do
        face, note_face = UIFont.face(size), UIFont.face(size == 15 and 12 or 11)
        local h = self:boxw(note, note_face, self.inner):getSize().h
        for _j, text in ipairs(tips) do h = h + self:boxw(text, face, self.inner):getSize().h + S(5) end
        over = top + h + S(2) - self:viewHeight() -- a folga cobre o arredondamento das medidas
        if over <= 0 then break end
    end
    -- Se só falta um pouquinho para caber, é o respiro que diminui.
    if plain then self.y = top - (over > 0 and over <= S(9) and over or 0) end
    for i, text in ipairs(tips) do self:para(text, { face = face, after = i == #tips and 8 or 2 }) end
    self:para(note, { face = note_face, color = H.GRAY_TEXT(), after = 0 })
end

--- Usar o que está na prévia. As cores do personalizado não ficam na lista: antes de trocar, pergunta.
function Window:use()
    local th, before = self.theme, Themes.current()
    local function go()
        if self.on_choose then self.on_choose(th.id, self.order) end
        local now = Themes.current()
        if before.id == Themes.CUSTOM or now.id == Themes.CUSTOM then self.before = nil
        elseif before.id ~= now.id then self.before = before.name end
        if self.before == now.name then self.before = nil end
        self:open("_list")
    end
    if before.id ~= Themes.CUSTOM or th.id == Themes.CUSTOM then return go() end
    UIManager:show(require("konnotation/notice").Ask:new{
        text = tr("themes_custom_ask", th.name),
        ok_text = tr("themes_custom_yes"),
        cancel_text = tr("cancel"),
        ok_callback = go,
    })
end

-- Deslizar para os lados não faz nada: aqui não há etapas.
function Window:onSwipe(arg, ges)
    local dir = ges and ges.direction
    if dir ~= "north" and dir ~= "south" then return true end
    return Setup.onSwipe(self, arg, ges)
end

-- Botão de voltar do aparelho: da prévia, para a lista; da lista, fecha.
function Window:onClose()
    if self.screen == "_preview" then self:open("_list") else self:close() end
    return true
end

return Window
