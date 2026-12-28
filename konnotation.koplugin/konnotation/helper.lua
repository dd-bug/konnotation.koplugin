--[[--
Ajudante de preset: janela para ajustar os destaques de um livro a um preset.

Dois modos:
  - Em grupos: uma linha por estilo + cor; a escolha vale para todos do grupo.
  - Um a um: cada destaque com até 2 linhas do trecho, vários por tela, em páginas.
Nada muda até "Aplicar". Usa a mesma janela da configuração rápida.

Preset adjust helper window.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("konnotation/notice").Ask
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")

local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local Setup = require("konnotation/setup")

local tr = I18n.tr
local floor, max, min = math.floor, math.max, math.min
local h = Setup.h
local S, fill = h.S, h.fill
local BLACK = Blitbuffer.COLOR_BLACK

local PER_PAGE = 7

-- "Em grupos" + 3 = "Em grupos (3)".
local function T2(text, n) return text .. " (" .. n .. ")" end

local Helper = Setup:extend{
    name = "konnotation_helper",
    adjust = true,      -- janela sem bolinhas de progresso
    plugin = nil,
    model = nil,        -- helper_model
    mode = "groups",    -- "groups" | "items"
    from_name = "",
    to_name = "",
    on_apply = nil,     -- function(model)
    on_target = nil,    -- function(done) — escolher outro preset de destino
    undo_count = 0,     -- destaques no último ajuste (0 = nada pra desfazer)
    on_undo = nil,      -- function()
    switching = nil,    -- function() — o livro vai trocar de preset, mesmo sem mudar destaques?
}

function Helper:init()
    self:initWindow()
    self.screen = "Main"
    self.page = 1
    self:build()
end

function Helper:t(v) return v or "" end

--- Até 2 linhas do trecho, com "…" quando passa.
function Helper:snippet(text, w)
    text = (text or ""):gsub("%s+", " "):sub(1, 240)
    local face = self.f_small
    local box = self:keep(TextBoxWidget:new{ text = text, face = face, width = w })
    local lh = box.line_height_px or floor(face.size * 1.3)
    if box:getSize().h > 2 * lh + 1 then
        box = self:keep(TextBoxWidget:new{ text = text, face = face, width = w,
            height = 2 * lh, height_overflow_show_ellipsis = true })
    end
    return box
end

function Helper:colorOf(id)
    local key = Palette.byId(id) and Palette.byId(id).key or id
    return self:colorValue(key)
end

-- Tela ---------------------------------------------------------------------------------------

function Helper:screenMain()
    local m = self.model
    self:title(tr("hp_title"))
    self:row(tr("hp_from"), self.from_name, nil, { h = 34 })
    self:row(tr("hp_to"), self.to_name, self.on_target and function() self.on_target() end, { h = 34 })
    if self.on_undo then
        self:row(tr("hp_last"), tr("hp_undo_short", self.undo_count), function() self:confirmUndo() end, { h = 34 })
    end
    self:gap(8)
    self:segmented{
        { text = T2(tr("hp_groups"), #m.groups), selected = self.mode == "groups",
            tap = function() self.mode = "groups"; self.scroll = 0; self:rebuild() end },
        { text = T2(tr("hp_items"), #m.items), selected = self.mode == "items",
            tap = function() self.mode = "items"; self.scroll = 0; self:rebuild() end },
    }
    if #m.items == 0 then
        self:para(tr("hp_empty"), { color = h.GRAY_TEXT() })
    elseif self.mode == "groups" then
        self:para(tr("hp_groups_sub"), { face = self.f_small, color = h.GRAY_TEXT(), after = 4 })
        for _i, g in ipairs(m.groups) do self:groupRow(g) end
    else
        self:itemsPage()
    end
    local n = #m:changes()
    self.footer = {
        left = { text = tr("s1_close"), tap = function() self:closeHelper() end },
        right = { text = n > 0 and tr("hp_apply", n) or tr("hp_apply_none"), tap = function() self:apply() end,
            off = n == 0 and not (self.switching and self.switching()) },
    }
end

--- Uma linha: quadradinho da cor, nome atual (e quantos) e, à direita, o que vai virar.
-- top: o trecho (até 2 linhas), em cima, no modo um a um.
function Helper:twoLines(x, title, sub, color_id, tap, top)
    local m = self.model
    local inner = self.inner
    local sq = S(14)
    local tx = sq + S(8)
    local moving = m:moves(x)
    local right_w = floor((inner - tx) * 0.5)
    local tw = self:textw(title .. (sub and ("  (" .. sub .. ")") or ""), self.f_body, inner - tx - right_w - S(8))
    local arrow = self:textw("→ " .. m:toName(x) .. " ›", moving and self.f_h2 or self.f_small, right_w,
        moving and BLACK or h.GRAY_TEXT())
    local line_h = max(tw:getSize().h, arrow:getSize().h)
    local th = (top and (top:getSize().h + S(4)) or 0) + line_h
    local rh = th + S(14)
    local color = self:colorOf(color_id)
    self:add{ x = self.pad, y = self.y, w = inner, h = rh, tap = tap, draw = function(bb, ax, ay)
        local y = ay + S(7)
        if top then
            top:paintTo(bb, ax, y)
            y = y + top:getSize().h + S(4)
        end
        fill(bb, ax, y + floor((line_h - sq) / 2), sq, sq, color, S(3))
        tw:paintTo(bb, ax + tx, y + floor((line_h - tw:getSize().h) / 2))
        arrow:paintTo(bb, ax + inner - arrow:getSize().w, y + floor((line_h - arrow:getSize().h) / 2))
        bb:paintRect(ax, ay + rh - 1, inner, 1, h.GRAY_D())
    end }
    self.y = self.y + rh
end

function Helper:groupRow(g)
    local n = #g.items
    self:twoLines(g, self.model:fromName(g), tostring(n), g.color,
        function() self:pick(g, true) end)
end

function Helper:filtered()
    if not self.filter then return self.model.items end
    return self.filter.items
end

function Helper:itemsPage()
    local m = self.model
    local label = self.filter and m:fromName(self.filter) or tr("hp_all")
    self:row(tr("hp_show"), label, function() self:chooseFilter() end, { h = 36 })
    local list = self:filtered()
    -- Quantos cabem sem rolar: espaço que sobra ÷ altura de um destaque com 2 linhas de trecho.
    local lh = floor(self.f_small.size * 1.3)
    local row_h = 2 * lh + S(4) + floor(self.f_h2.size * 1.4) + S(14)
    local room = self.H - S(10) - S(84) - self.y - S(70)
    local per = max(3, floor(room / row_h))
    PER_PAGE = per
    local pages = max(1, floor((#list + PER_PAGE - 1) / PER_PAGE))
    self.page = min(max(1, self.page), pages)
    local first = (self.page - 1) * PER_PAGE + 1
    for i = first, min(#list, first + PER_PAGE - 1) do
        local it = list[i]
        local snip = self:snippet(it.ann.text, self.inner)
        self:twoLines(it, m:fromName(it), nil, it.color, function() self:pick(it, false) end, snip)
    end
    if pages > 1 then
        self:gap(6)
        local prev = self.page > 1 and function() self.page = self.page - 1; self.scroll = 0; self:rebuild() end
        local nxt = self.page < pages and function() self.page = self.page + 1; self.scroll = 0; self:rebuild() end
        self:button(tr("hp_prev"), prev or function() end, { half = "left" })
        self:button(tr("hp_next"), nxt or function() end, { half = "right" })
        self:para(tr("hp_page", self.page, pages), { face = self.f_small, color = h.GRAY_TEXT() })
    end
end

-- Escolhas -----------------------------------------------------------------------------------

function Helper:chooseFilter()
    local m = self.model
    local d
    local rows = { { { text = tr("hp_all"), align = "left", callback = function()
        UIManager:close(d); self.filter = nil; self.page = 1; self:rebuild() end } } }
    for _i, g in ipairs(m.groups) do
        rows[#rows + 1] = { { text = m:fromName(g) .. "  (" .. #g.items .. ")", align = "left", callback = function()
            UIManager:close(d); self.filter = g; self.page = 1; self:rebuild() end } }
    end
    d = ButtonDialog:new{ title = tr("hp_show"), title_align = "center", buttons = rows, rows_per_page = 10 }
    UIManager:show(d)
end

--- Escolhe categoria e depois rótulo do preset de destino.
function Helper:pick(x, is_group)
    local m = self.model
    local d
    local rows = { { {
        text = is_group and tr("hp_keep") or tr("hp_follow"),
        align = "left",
        callback = function()
            UIManager:close(d)
            if is_group then m:setGroup(x, nil) else m:setItem(x, nil) end
            self:rebuild()
        end,
    } } }
    for _i, c in ipairs(m:choices()) do
        rows[#rows + 1] = { { text = c.name .. "  ›", align = "left", callback = function()
            UIManager:close(d)
            self:pickLabel(x, is_group, c)
        end } }
    end
    if is_group then
        -- Abrir só este grupo no um a um.
        rows[#rows + 1] = { { text = tr("hp_group_items", #x.items), align = "left", callback = function()
            UIManager:close(d)
            self.mode, self.filter, self.page, self.scroll = "items", x, 1, 0
            self:rebuild()
        end } }
    end
    rows[#rows + 1] = { { text = is_group and tr("hp_delete_group", #x.items) or tr("hp_delete_one"), align = "left",
        callback = function()
            UIManager:close(d)
            if is_group then m:setGroup(x, "delete") else m:setItem(x, "delete") end
            self:rebuild()
        end } }
    d = ButtonDialog:new{ title = is_group and m:fromName(x) or tr("hp_pick"), title_align = "center", buttons = rows,
        rows_per_page = 10 }
    UIManager:show(d)
end

function Helper:pickLabel(x, is_group, c)
    local m = self.model
    local d
    local rows = {}
    for _i, l in ipairs(c.labels) do
        local slot = Palette.byId(l.color)
        local cname = slot and require("konnotation/themes").colorName(slot.key) or l.color
        rows[#rows + 1] = { { text = l.name .. "   · " .. cname, align = "left", callback = function()
            UIManager:close(d)
            if is_group then m:setGroup(x, c.drawer, l.color) else m:setItem(x, c.drawer, l.color) end
            self:rebuild()
        end } }
    end
    if #rows == 0 then rows[1] = { { text = tr("no_labels"), enabled = false } } end
    d = ButtonDialog:new{ title = c.name, title_align = "center", buttons = rows, rows_per_page = 10 }
    UIManager:show(d)
end

-- Aplicar, desfazer, fechar ------------------------------------------------------------------

function Helper:apply()
    if not self.on_apply then return end
    local n, all = 0, self.model:changes()
    for _i, it in ipairs(all) do if self.model:deletes(it) then n = n + 1 end end
    if n == 0 then return self.on_apply(self.model) end
    UIManager:show(ConfirmBox:new{
        text = tr("hp_delete_confirm", n),
        ok_text = tr(n == #all and "hp_delete_ok" or "hp_delete_ok_mixed", n),
        cancel_text = tr("cancel"),
        ok_callback = function() self.on_apply(self.model) end,
    })
end

function Helper:confirmUndo()
    UIManager:show(ConfirmBox:new{
        text = tr("hp_undo_confirm", self.undo_count),
        ok_text = tr("s_undo"),
        cancel_text = tr("cancel"),
        ok_callback = function() self.on_undo() end,
    })
end

function Helper:closeHelper()
    if #self.model:changes() == 0 then return self:close() end
    UIManager:show(ConfirmBox:new{
        text = tr("hp_discard"),
        ok_text = tr("adj_discard_ok"),
        cancel_text = tr("cancel"),
        ok_callback = function() self:close() end,
    })
end

function Helper:onClose()
    if not self.closed then self:closeHelper() end
    return true
end

-- Só rola (as telas da configuração rápida não existem aqui).
function Helper:onSwipe(_arg, ges)
    if not self:localPos(ges) then return true end
    local dir = ges and ges.direction
    local step = floor((self.H - self.header_h - self.footer_h) * 0.7)
    if dir == "north" and self.scroll < self.max_scroll then
        self.scroll = min(self.max_scroll, self.scroll + step)
        self:repaint()
    elseif dir == "south" and self.scroll > 0 then
        self.scroll = max(0, self.scroll - step)
        self:repaint()
    elseif self.mode == "items" and dir == "west" then
        self.page = self.page + 1; self.scroll = 0; self:rebuild()
    elseif self.mode == "items" and dir == "east" and self.page > 1 then
        self.page = self.page - 1; self.scroll = 0; self:rebuild()
    end
    return true
end

return Helper
