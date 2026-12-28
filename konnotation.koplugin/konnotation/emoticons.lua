--[[--
O seletor da janela de nota: três abas (Emojis, Kaomoji e Clássicos), uma grade e o rodapé
com "Fechar", o botão de apagar, à direita (e ‹ 1 / 2 › quando a lista tem mais de uma página).
Sempre abre em Emojis. Apagar tira da nota o que vem antes do cursor (on_delete), sem fechar a janela.
Tocar num item devolve o texto dele (on_pick) e o seletor continua aberto (Fechar ou tocar fora fecha). Entra na nota como texto
normal, então aparece igual em qualquer lugar (Annotation Viewer, exportação, outros leitores).

Emojis: 360 em 8 grupos e o grupo ⭐ (Recentes e Mais usados). Precisam da fonte Noto Emoji
(veja emojifont.lua); sem ela, a aba explica por quê e não mostra os quadradinhos.

As listas ficam em emoticons/: emoji.txt (um grupo por linha), kaomoji.txt e classic.txt
(uma carinha por linha).

Note dialog picker: Emojis (needs the Noto Emoji font), Kaomoji and Classic emoticons.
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
local UIFont = require("konnotation/uifont")

local floor, max, min = math.floor, math.max, math.min
local function S(v) return Screen:scaleBySize(v) end

local PageSwipe = require("konnotation/pageswipe")
local Emoticons = InputContainer:extend{
    name = "konnotation_emoticons",
    plugin_path = nil,
    on_pick = nil,
    on_delete = nil,  -- chamado ao tocar no botão de apagar
    on_closed = nil,  -- chamado quando o seletor fecha (escolhendo ou não)
    on_install = nil, -- chamado ao tocar em "Instalar a fonte de emojis"
    font_state = "on", -- "on" (fonte ligada) | "restart" (instalada, falta reiniciar) | "off"
    settings = nil,   -- onde a contagem dos emojis fica guardada (G_reader_settings)
    avoid_bottom = nil, -- onde termina a janela de nota (o seletor fica embaixo dela)
    tab = 1,
    group = 1,
    page = 1,
}

-- Abas: Emojis (grupos), Kaomoji e Clássicos (listas simples).
Emoticons.TABS = {
    { key = "emo_emoji" },
    { key = "emo_kaomoji", file = "kaomoji.txt", cols = 4 },
    { key = "emo_classic", file = "classic.txt", cols = 5 },
}
Emoticons.ROWS = 5
Emoticons.EMOJI_COLS = 8
Emoticons.RECENT_MAX = 8
Emoticons.TOP_MAX = 32
Emoticons.KEY_USAGE = "konnotation_emoji_usage"

--- Divide um texto em caracteres (UTF-8).
function Emoticons.chars(s)
    local out = {}
    for ch in (s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
    return out
end

--- Lê uma lista (uma carinha por linha; linhas vazias são puladas).
function Emoticons.load(path)
    local list = {}
    local f = path and io.open(path, "r")
    if not f then return list end
    for line in f:lines() do
        line = line:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" then list[#list + 1] = line end
    end
    f:close()
    return list
end

--- Lê emoji.txt: { fav = {...}, groups = { { key, icon, list }, ... } }. Linhas com # são comentário.
function Emoticons.loadEmoji(path)
    local out = { fav = {}, groups = {} }
    for _i, line in ipairs(Emoticons.load(path)) do
        if line:sub(1, 1) ~= "#" then
            local key, icon, list = line:match("^([^|]+)|([^|]+)|(.*)$")
            if key == "fav" then
                out.fav = Emoticons.chars(list)
                out.fav_icon = icon
            elseif key then
                out.groups[#out.groups + 1] = { key = key, icon = icon, list = Emoticons.chars(list) }
            end
        end
    end
    return out
end

--- Texto a inserir no cursor: com um espaço antes, se o que vem antes não for espaço
-- nem começo de linha. `prev` é o caractere antes do cursor (nil no começo do texto).
function Emoticons.withSpace(text, prev)
    if prev == nil or prev == "" or prev == " " or prev == "\n" or prev == "\t" then return text end
    return " " .. text
end

-- O que junta com o caractere anterior: seletor de variação, tom de pele e o "ligador" (ZWJ).
local ZWJ = "\226\128\141"
local function joins(ch)
    return ch == ZWJ or ch == "\239\184\143" or ch == "\239\184\142" or ch:match("^\240\159\143[\187-\191]$") ~= nil
end

--- Quantos caracteres apagar antes do cursor, pra tirar uma coisa inteira de cada vez.
-- chars: a nota, um caractere por posição; pos: a posição do cursor (apaga de pos - 1 pra trás);
-- last: o que esta janela acabou de pôr (com o espaço que entrou junto); faces: kaomoji e clássicos.
function Emoticons.backCount(chars, pos, last, faces)
    local n = pos - 1
    if n < 1 then return 0 end
    local function ends(list)
        if #list == 0 or #list > n then return false end
        for i = 1, #list do
            if chars[n - #list + i] ~= list[i] then return false end
        end
        return true
    end
    if last then
        local l = Emoticons.chars(last)
        if ends(l) then return #l end
    end
    -- Uma carinha que já estava na nota sai inteira (a mais comprida que combinar), se estiver separada do texto.
    local best = 0
    for _i, f in ipairs(faces or {}) do
        local l = Emoticons.chars(f)
        if #l > best and ends(l) then
            local before = chars[n - #l]
            if before == nil or before:match("^%s$") then best = #l end
        end
    end
    if best > 0 then return best end
    local k = 1
    while k < n and (joins(chars[n - k + 1]) or chars[n - k] == ZWJ) do k = k + 1 end
    return k
end

--- Conta um uso. usage = { n = { [emoji] = vezes }, t = { [emoji] = quando }, recent = {...}, clock = n }.
-- Devolve a mesma tabela (ou uma nova).
function Emoticons.countUse(usage, e)
    usage = type(usage) == "table" and usage or {}
    usage.n, usage.t, usage.recent = usage.n or {}, usage.t or {}, usage.recent or {}
    usage.clock = (usage.clock or 0) + 1
    usage.n[e] = (usage.n[e] or 0) + 1
    usage.t[e] = usage.clock
    local recent = { e }
    for _i, r in ipairs(usage.recent) do
        if r ~= e and #recent < Emoticons.RECENT_MAX then recent[#recent + 1] = r end
    end
    usage.recent = recent
    return usage
end

--- Recentes e Mais usados. Mais usados: primeiro o que a pessoa usou (mais vezes na frente;
-- empate, o usado por último), depois a lista inicial; sem repetir o que já está em Recentes.
function Emoticons.favorites(usage, initial)
    usage = type(usage) == "table" and usage or {}
    local n, t = usage.n or {}, usage.t or {}
    local recent = {}
    for _i, r in ipairs(usage.recent or {}) do
        if #recent < Emoticons.RECENT_MAX then recent[#recent + 1] = r end
    end
    local skip = {}
    for _i, r in ipairs(recent) do skip[r] = true end
    local used = {}
    for e, c in pairs(n) do
        if c > 0 then used[#used + 1] = e end
    end
    table.sort(used, function(a, b)
        if n[a] ~= n[b] then return n[a] > n[b] end
        return (t[a] or 0) > (t[b] or 0)
    end)
    local top = {}
    local function add(e)
        if #top < Emoticons.TOP_MAX and not skip[e] then
            top[#top + 1] = e
            skip[e] = true
        end
    end
    for _i, e in ipairs(used) do add(e) end
    for _i, e in ipairs(initial or {}) do add(e) end
    return recent, top
end

function Emoticons:init()
    local dir = (self.plugin_path or ".") .. "/emoticons/"
    self.lists = {}
    for i, t in ipairs(self.TABS) do
        if t.file then self.lists[i] = Emoticons.load(dir .. t.file) end
    end
    -- O que entrou na nota com a janela aberta, na ordem (pra apagar um de cada vez).
    self.added = {}
    self.emoji = Emoticons.loadEmoji(dir .. "emoji.txt")
    -- A ordem do ⭐ é montada só aqui, ao abrir (não muda enquanto a janela está aberta).
    self.usage = self.settings and self.settings:readSetting(self.KEY_USAGE) or {}
    self.recent, self.top = Emoticons.favorites(self.usage, self.emoji.fav)
    -- Grupos da linha de ícones: ⭐ e os 8.
    self.groups = { { key = "fav", icon = self.emoji.fav_icon or "⭐" } }
    for _i, g in ipairs(self.emoji.groups) do self.groups[#self.groups + 1] = g end

    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = min(floor(sw * 0.94), S(560))
    self.tab_h, self.group_h, self.cell_h, self.label_h, self.foot_h = S(42), S(44), S(56), S(20), S(46)
    -- A janela fica embaixo da janela de nota (a nota continua à vista). Se não couber,
    -- as linhas da grade ficam mais baixas (até um mínimo).
    local top = self.avoid_bottom and (self.avoid_bottom + S(4)) or nil
    local fixed = self.tab_h + self.group_h + 2 * self.label_h + self.foot_h
    if top then
        local room = sh - top - S(2)
        self.cell_h = max(S(38), min(self.cell_h, floor((room - fixed) / self.ROWS)))
    end
    -- Emojis maiores na grade (acompanham a altura das linhas).
    local esz = max(20, min(32, floor(self.cell_h * 0.62 * 100 / S(100))))
    self.face = UIFont.face(21)
    self.face_emoji = UIFont.face(esz)
    self.face_group = UIFont.face(max(18, esz - 6))
    self.face_small = UIFont.face(14)
    self.face_tab = UIFont.face(17, true)
    -- A área da grade tem sempre o mesmo tamanho, em todas as abas e grupos.
    self.grid_h = self.group_h + self.ROWS * self.cell_h + 2 * self.label_h
    local h = self.tab_h + self.grid_h + self.foot_h
    local y = floor((sh - h) / 2)
    if top then y = max(0, min(sh - h, max(top, sh - h - S(2)))) end
    self.dimen = Geom:new{ x = floor((sw - w) / 2), y = y, w = w, h = h }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = Geom:new{ x = 0, y = 0, w = sw, h = sh } } },
    }
    for name, ev in pairs(PageSwipe.events(Geom:new{ x = 0, y = 0, w = sw, h = sh })) do self.ges_events[name] = ev end
end

local function text(str, face, color)
    local tw = TextWidget:new{ text = str, face = face }
    tw.fgcolor = color or Blitbuffer.COLOR_BLACK
    return tw
end

local function centered(bb, str, face, x, y, w, h, color)
    local tw = TextWidget:new{ text = str, face = face, max_width = max(1, floor(w) - S(4)) }
    tw.fgcolor = color or Blitbuffer.COLOR_BLACK
    local s = tw:getSize()
    tw:paintTo(bb, x + floor((w - s.w) / 2), y + floor((h - s.h) / 2))
    tw:free()
end

--- As páginas do grupo atual (cada uma com até 8 × 5 emojis).
function Emoticons:groupPages()
    local g = self.groups[self.group]
    if not g or g.key == "fav" then return 1 end
    return max(1, math.ceil(#g.list / (self.EMOJI_COLS * self.ROWS)))
end

--- Quantas páginas tem o que está na tela agora.
function Emoticons:pages()
    if self.tab == 1 and self.font_state == "on" then return self:groupPages() end
    return 1
end

--- As partes do rodapé: páginas (só quando há mais de uma), Fechar e apagar.
-- Apagar fica sempre no mesmo canto, com ou sem páginas.
function Emoticons:footer()
    local d = self.dimen
    local bw = floor(d.w / 5)
    local pw = self:pages() > 1 and floor(d.w * 2 / 5) or 0
    return pw, d.w - pw - bw, bw
end

--- O que está na grade: lista de { x, y, w, h, str } (pra pintar e pra tocar) e os títulos.
function Emoticons:layout()
    local d = self.dimen
    local cells, labels = {}, {}
    local gy = d.y + self.tab_h
    if self.tab ~= 1 then
        local cols = self.TABS[self.tab].cols
        local cw, ch = d.w / cols, self.grid_h / self.ROWS
        for i, str in ipairs(self.lists[self.tab] or {}) do
            if i > cols * self.ROWS then break end
            local r, c = floor((i - 1) / cols), (i - 1) % cols
            cells[#cells + 1] = { x = d.x + c * cw, y = gy + r * ch, w = cw, h = ch, str = str, face = self.face }
        end
        return cells, labels
    end
    if self.font_state ~= "on" then return cells, labels end
    -- Linha dos grupos.
    local n = #self.groups
    local gw = d.w / n
    for i, g in ipairs(self.groups) do
        cells[#cells + 1] = { x = d.x + (i - 1) * gw, y = gy, w = gw, h = self.group_h, group = i, str = g.icon,
            face = self.face_group }
    end
    local y = gy + self.group_h
    local cols = self.EMOJI_COLS
    local cw = d.w / cols
    local function grid(list, first, count, y0, ch)
        for k = 1, count do
            local str = list[first + k - 1]
            if not str then break end
            local r, c = floor((k - 1) / cols), (k - 1) % cols
            cells[#cells + 1] = { x = d.x + c * cw, y = y0 + r * ch, w = cw, h = ch, str = str, pick = true,
                face = self.face_emoji }
        end
    end
    local area = self.grid_h - self.group_h
    local g = self.groups[self.group]
    if g.key == "fav" then
        local ch = self.cell_h
        if #self.recent > 0 then
            labels[#labels + 1] = { str = I18n.tr("emo_recent"), y = y }
            y = y + self.label_h
            grid(self.recent, 1, self.RECENT_MAX, y, ch)
            y = y + ch
        end
        labels[#labels + 1] = { str = I18n.tr("emo_top"), y = y }
        y = y + self.label_h
        grid(self.top, 1, self.TOP_MAX, y, ch)
    else
        local per = cols * self.ROWS
        grid(g.list, (self.page - 1) * per + 1, per, y, area / self.ROWS)
    end
    return cells, labels
end

function Emoticons:paintTo(bb, x, y)
    local d = self.dimen
    local line = max(1, S(1))
    local black, gray = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_DARK_GRAY
    bb:paintRect(d.x, d.y, d.w, d.h, Blitbuffer.COLOR_WHITE)
    -- Abas: a escolhida em preto, com a letra branca.
    local nt = #self.TABS
    local tw_w = d.w / nt
    for i, t in ipairs(self.TABS) do
        local tx = d.x + floor((i - 1) * tw_w)
        local w = floor(i * tw_w) - floor((i - 1) * tw_w)
        local sel = i == self.tab
        if sel then bb:paintRect(tx, d.y, w, self.tab_h, black) end
        centered(bb, I18n.tr(t.key), self.face_tab, tx, d.y, w, self.tab_h, sel and Blitbuffer.COLOR_WHITE or black)
        if i > 1 then bb:paintRect(tx, d.y, line, self.tab_h, black) end
    end
    bb:paintRect(d.x, d.y + self.tab_h, d.w, line, black)
    -- Grade: só o texto, sem moldura de botão.
    local cells, labels = self:layout()
    for _i, c in ipairs(cells) do
        centered(bb, c.str, c.face, floor(c.x), floor(c.y), c.w, c.h)
        if c.group then
            if c.group == self.group then
                -- O grupo escolhido fica sublinhado.
                local uw = floor(c.w * 0.6)
                bb:paintRect(floor(c.x + (c.w - uw) / 2), floor(c.y + c.h) - S(5), uw, max(2, S(3)), black)
            end
        end
    end
    if self.tab == 1 and self.font_state == "on" then
        bb:paintRect(d.x, d.y + self.tab_h + self.group_h, d.w, line, gray)
    end
    for _i, l in ipairs(labels) do
        local tw = text(l.str, self.face_small, Blitbuffer.COLOR_GRAY_6 or gray)
        tw:paintTo(bb, d.x + S(12), floor(l.y + (self.label_h - tw:getSize().h) / 2))
        tw:free()
    end
    -- Sem a fonte: a explicação, e o botão de instalar.
    if self.tab == 1 and self.font_state ~= "on" then
        local pad = S(20)
        local msg = I18n.tr(self.font_state == "restart" and "emo_font_restart" or "emo_font_missing")
        local tb = TextBoxWidget:new{ text = msg, face = self.face_small, width = d.w - 2 * pad,
            alignment = "center" }
        local th = tb:getSize().h
        local by = d.y + self.tab_h + pad
        tb:paintTo(bb, d.x + pad, by)
        tb:free()
        if self.font_state == "off" then
            local bw, bh = min(d.w - 2 * pad, S(320)), S(48)
            local bx, bt = d.x + floor((d.w - bw) / 2), by + th + pad
            bb:paintBorder(bx, bt, bw, bh, max(1, S(2)), black)
            centered(bb, I18n.tr("emo_font_install"), self.face_tab, bx, bt, bw, bh)
            self.install_box = Geom:new{ x = bx, y = bt, w = bw, h = bh }
        end
    end
    -- Rodapé: ‹ 1 / 2 › quando há mais de uma página, Fechar e apagar.
    local fy = d.y + self.tab_h + self.grid_h
    bb:paintRect(d.x, fy, d.w, line, gray)
    local pages = self:pages()
    local pw, cw, bw = self:footer()
    if pages > 1 then
        local aw = floor(pw / 4)
        centered(bb, "‹", self.face_tab, d.x, fy, aw, self.foot_h, self.page > 1 and black or gray)
        centered(bb, self.page .. " / " .. pages, self.face_tab, d.x + aw, fy, pw - 2 * aw, self.foot_h)
        centered(bb, "›", self.face_tab, d.x + pw - aw, fy, aw, self.foot_h, self.page < pages and black or gray)
        bb:paintRect(d.x + pw, fy, line, self.foot_h, gray)
    end
    centered(bb, I18n.tr("close"), self.face_tab, d.x + pw, fy, cw, self.foot_h)
    local bx, isz = d.x + pw + cw, S(26)
    bb:paintRect(bx, fy, line, self.foot_h, gray)
    if not self.back_icon then
        self.back_icon = IconWidget:new{ file = (self.plugin_path or ".") .. "/icons/ui-backspace.svg",
            width = isz, height = isz, alpha = true }
    end
    self.back_icon:paintTo(bb, bx + floor((bw - isz) / 2), fy + floor((self.foot_h - isz) / 2))
    bb:paintBorder(d.x, d.y, d.w, d.h, max(1, S(2)), black)
end

function Emoticons:close()
    UIManager:close(self, "ui", self.dimen)
    Clean.wipe({ self.dimen }, true)
end

--- O que fica em (x, y): { tab = i } | { group = i } | { pick = texto, emoji = bool } |
-- { page = n } | { back = true } | { install = true } | { close = true } | {} (vazio) | nil (fora).
function Emoticons:hit(px, py)
    local d = self.dimen
    if px < d.x or px >= d.x + d.w or py < d.y or py >= d.y + d.h then return nil end
    local ry = py - d.y
    if ry < self.tab_h then
        return { tab = min(#self.TABS, floor((px - d.x) / (d.w / #self.TABS)) + 1) }
    end
    if ry >= self.tab_h + self.grid_h then
        local pages = self:pages()
        local pw, cw = self:footer()
        local rx = px - d.x
        if rx >= pw + cw then return { back = true } end
        if pages > 1 then
            local aw = floor(pw / 4)
            if rx < aw then return { page = max(1, self.page - 1) } end
            if rx >= pw - aw and rx < pw then return { page = min(pages, self.page + 1) } end
            if rx < pw then return {} end
        end
        return { close = true }
    end
    if self.install_box and self.tab == 1 and self.font_state == "off" then
        local b = self.install_box
        if px >= b.x and px < b.x + b.w and py >= b.y and py < b.y + b.h then return { install = true } end
    end
    local cells = self:layout()
    for _i, c in ipairs(cells) do
        if px >= c.x and px < c.x + c.w and py >= c.y and py < c.y + c.h then
            if c.group then return { group = c.group } end
            return { pick = c.str, emoji = c.pick == true }
        end
    end
    return {}
end

function Emoticons:onTap(_arg, ges)
    local h = self:hit(ges.pos.x, ges.pos.y)
    if not h or h.close then
        self:close()
    elseif h.tab then
        if h.tab ~= self.tab then
            self.tab, self.page = h.tab, 1
            UIManager:setDirty(self, "ui", self.dimen)
        end
    elseif h.group then
        if h.group ~= self.group then
            self.group, self.page = h.group, 1
            UIManager:setDirty(self, "ui", self.dimen)
        end
    elseif h.page then
        if h.page ~= self.page then
            self.page = h.page
            UIManager:setDirty(self, "ui", self.dimen)
        end
    elseif h.back then
        if self.on_delete then
            local last = table.remove(self.added)
            local faces = {}
            for _i, l in pairs(self.lists) do
                for _j, f in ipairs(l) do faces[#faces + 1] = f end
            end
            self.on_delete(last, faces)
        end
    elseif h.install then
        self:close()
        if self.on_install then UIManager:nextTick(self.on_install) end
    elseif h.pick then
        if h.emoji and self.settings then
            -- A contagem fica só no aparelho, nas configurações do plugin.
            self.settings:saveSetting(self.KEY_USAGE, Emoticons.countUse(self.usage, h.pick))
        end
        -- O seletor continua aberto: dá pra pôr vários seguidos (o espaço entre eles entra sozinho).
        if self.on_pick then self.added[#self.added + 1] = self.on_pick(h.pick) end
    end
    return true
end

--- Deslizar: a página seguinte ou a anterior. No fim, continua no grupo vizinho e, depois, na aba vizinha.
function Emoticons:turn(dir)
    local page, group, tab = self.page + dir, self.group + dir, self.tab + dir
    local function grouped() return self.tab == 1 and self.font_state == "on" end
    if page >= 1 and page <= self:pages() then
        self.page = page
    elseif grouped() and self.groups[group] then
        self.group = group
        self.page = dir > 0 and 1 or self:pages()
    elseif self.TABS[tab] then
        self.tab = tab
        if grouped() then self.group = dir > 0 and 1 or #self.groups end
        self.page = dir > 0 and 1 or self:pages()
    else
        return
    end
    UIManager:setDirty(self, "ui", self.dimen)
end
PageSwipe.attach(Emoticons)

-- Janela modal: gestos fora dela não chegam na janela de nota nem no livro.
function Emoticons:onGesture(ev)
    InputContainer.onGesture(self, ev)
    return true
end

function Emoticons:onCloseWidget()
    if self.back_icon then self.back_icon:free(); self.back_icon = nil end
    if self.on_closed then
        local cb = self.on_closed
        self.on_closed = nil
        UIManager:nextTick(cb)
    end
end

function Emoticons:onClose()
    self:close()
    return true
end

require("konnotation/nightspeed").fastNight(Emoticons)

return Emoticons
