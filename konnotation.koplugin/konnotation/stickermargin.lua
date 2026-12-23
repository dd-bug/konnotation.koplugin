--[[--
Margem do livro para as figurinhas: a pergunta "Abrir espaço para as figurinhas?", a resposta
(deste livro e de todos) e a conta da margem, dividida com o "Sempre mostrar" dos símbolos.

Só as contas daqui são puras (testadas em spec/stickermargin_spec.lua); as funções em
`methods` entram no plugin.

Book margins for stickers: the question, the saved answers and the shared margin math.
--]]

local Margin = {
    KEY = "konnotation_sticker_margin",          -- no livro: { side = "both"|"left"|"right"|"keep", need }
    KEY_ALL = "konnotation_sticker_margin_all",  -- em todos: o mesmo lado; nil = perguntar
    KEY_FIT = "konnotation_sticker_fit",         -- "Caber na margem" (nil = ligado)
    KEY_ORIG = "konnotation_orig_margins",       -- margens do livro antes do plugin (símbolos e figurinhas)
    KEY_APPLIED = "konnotation_applied_margins", -- as que o plugin pôs por último
}

--- Margem (na medida do KOReader) para uma figurinha de `lines` linhas; `line` é a altura da
-- linha na mesma medida. Dá 60, 70 e 85 com letra 18, 22 e 28 (medidas de dd-bug, em M).
function Margin.need(line, lines)
    return math.floor((lines * line + 10) / 5 + 0.5) * 5
end

--- As margens que o livro deve ter.
-- @param m        { esquerda, direita } de agora
-- @param orig     as de antes do plugin (nil se ele nunca mexeu)
-- @param applied  as que o plugin pôs por último (nil se não se sabe)
-- @param wants    lista de { left = n, right = n }: o que cada recurso pede
-- @treturn {l,r}, orig (nil = o plugin não precisa mais guardar), mudou à mão { left, right }
function Margin.plan(m, orig, applied, wants)
    local base = { m[1], m[2] }
    local by_hand = {}
    for i = 1, 2 do
        if orig then
            -- A pessoa mudou esta margem depois? Então a dela é a que vale como original.
            if applied and applied[i] ~= m[i] then by_hand[i] = true
            else base[i] = orig[i] end
        end
    end
    local out, raised = { base[1], base[2] }, false
    for _i, w in ipairs(wants) do
        out[1] = math.max(out[1], w.left or 0)
        out[2] = math.max(out[2], w.right or 0)
    end
    for i = 1, 2 do if out[i] > base[i] then raised = true end end
    return out, raised and base or nil, by_hand
end

--- O que uma resposta pede.
function Margin.wants(answer)
    if type(answer) ~= "table" or not answer.need then return nil end
    local s = answer.side
    if s == "both" then return { left = answer.need, right = answer.need } end
    if s == "left" then return { left = answer.need } end
    if s == "right" then return { right = answer.need } end
end

--- "Caber na margem": a altura (em linhas) e o centro de uma figurinha colada na margem.
-- @param size   tamanho escolhido, em linhas
-- @param ratio  largura ÷ altura escolhida (já girada)
-- @param line   altura da linha em px
-- @param x0,x1  a margem na tela
-- @param cx     onde ela foi colada
-- @treturn size, cx, encolheu
function Margin.fit(size, ratio, line, x0, x1, cx, gap)
    local avail = x1 - x0 - 2 * gap
    local w = size * line * ratio
    local limited = false
    if w > avail then
        -- Nem em P cabe (ou já é menor que P): vale o tamanho escolhido.
        if size <= 1 or line * ratio > avail then return size, cx, false end
        size, w, limited = avail / (line * ratio), avail, true
    end
    return size, math.max(x0 + gap + w / 2, math.min(x1 - gap - w / 2, cx)), limited
end

-- No plugin --------------------------------------------------------------------------------

local M = {}
Margin.methods = M

local function units(px)
    local Screen = require("device").screen
    return px * 100 / Screen:scaleBySize(100)
end

--- Margens laterais do livro na medida do KOReader; nil em PDF.
function M:bookMargins()
    local ui = self.ui
    local ts = ui and ui.rolling and ui.typeset
    if not (ts and ui.doc_settings and ts.unscaled_margins) then return nil end
    return { ts.unscaled_margins[1], ts.unscaled_margins[3] }
end

function M:stickerAnswer()
    local doc = self.ui and self.ui.doc_settings
    local a = doc and doc:readSetting(Margin.KEY)
    return type(a) == "table" and a or nil
end

--- Aplica (ou desfaz) uma resposta neste livro. Devolve se a margem mudou.
function M:setStickerMargin(side)
    local before = self:bookMargins()
    if not before then return false end
    -- As margens foram mudadas à mão depois? adjustMargins percebe antes de a resposta nova entrar.
    self.ui.doc_settings:saveSetting(Margin.KEY,
        { side = side, need = Margin.need(units(self:stickerLine()), 2) })
    self:adjustMargins(true)
    local now = self:bookMargins()
    return now[1] ~= before[1] or now[2] ~= before[2]
end

--- Antes de escolher uma figurinha nova: abre espaço na margem, se for o caso.
-- save() grava o destaque (o texto vai se rearrumar) e o devolve; go(item) segue para a escolha
-- (item nil = nada mudou, pode seguir como estava).
function M:withStickerMargin(excerpt, save, go, cancel)
    local G = G_reader_settings
    local I18n = require("konnotation/i18n")
    local UIManager = require("ui/uimanager")
    local Event = require("ui/event")
    local m = self:bookMargins()
    if not m or self:stickerAnswer() then return go() end
    local p = Margin.need(units(self:stickerLine()), 1)
    if m[1] >= p or m[2] >= p then return go() end

    local function answer(side, notice)
        local item = save()
        if not item then return end
        local changed = self:setStickerMargin(side)
        if changed then
            -- O texto se rearrumou: volta para onde o trecho ficou.
            self.ui:handleEvent(Event:new("GotoXPointer", item.pos0))
            if notice then
                local Notification = require("ui/widget/notification")
                UIManager:show(Notification:new{ text = I18n.tr("stk_opened_" .. side), timeout = 3 })
            end
        end
        UIManager:nextTick(function() go(item) end)
    end
    local all = G:readSetting(Margin.KEY_ALL)
    if all then return answer(all, true) end
    local Ask = require("konnotation/stickerui").Ask
    local ask = Ask:new{
        excerpt = excerpt,
        on_answer = function(side, for_all)
            if for_all then G:saveSetting(Margin.KEY_ALL, side) end
            answer(side)
        end,
        on_cancel = cancel,
    }
    UIManager:show(ask, "ui", ask.dimen)
end

--- "Margem para figurinhas", no menu.
function M:stickerMarginMenu()
    local tr = require("konnotation/i18n").tr
    local function name(side) return tr(side == "both" and "stk_side_both_menu" or "stk_side_" .. side) end
    local function thisBook()
        local a = self:stickerAnswer()
        return a and a.side
    end
    local function allBooks() return G_reader_settings:readSetting(Margin.KEY_ALL) or "ask" end
    local function item(title, sides, current, choose)
        return {
            text_func = function()
                local now = current()
                return now and tr(title) .. ": " .. name(now) or tr(title)
            end,
            sub_item_table_func = function()
                local list = {}
                for i, side in ipairs(sides) do
                    list[i] = {
                        text = name(side),
                        radio = true,
                        checked_func = function() return current() == side end,
                        callback = function() choose(side) end,
                    }
                end
                return list
            end,
        }
    end
    local out = {}
    if self:bookMargins() then
        out[1] = item("stk_this_book", { "both", "left", "right", "before" }, function()
            local side = thisBook()
            return side == "keep" and "before" or side
        end, function(side) self:setStickerMargin(side == "before" and "keep" or side) end)
    end
    out[#out + 1] = item("stk_all_books", { "ask", "both", "left", "right", "keep" }, allBooks, function(side)
        if side == "ask" then G_reader_settings:delSetting(Margin.KEY_ALL)
        else G_reader_settings:saveSetting(Margin.KEY_ALL, side) end
    end)
    return out
end

return Margin
