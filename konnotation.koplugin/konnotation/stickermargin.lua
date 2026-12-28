--[[--
Margem do livro para as figurinhas: a pergunta de quando uma não cabe, a resposta
(deste livro e de todos) e a conta da margem, dividida com o "Aumentar a margem" dos símbolos.
A margem nunca muda sozinha no meio da leitura: ela abre quando a pessoa escolhe, e volta quando o livro
abre de novo, antes de o texto ser arrumado.

Só as contas daqui são puras (testadas em spec/stickermargin_spec.lua); as funções em
`methods` entram no plugin.

Book margins for stickers: the question, the saved answers and the shared margin math.
--]]

local Margin = {
    KEY = "konnotation_sticker_margin",          -- no livro: { sides = { left = opção, right = opção }, left = n, right = n, back = bool }
    KEY_ALL = "konnotation_sticker_margin_all",  -- em todos: { sides = {...} }; nil = perguntar
    KEY_FIT = "konnotation_sticker_fit",         -- a chave antiga de encolher (nil = ligada)
    KEY_BACK = "konnotation_sticker_margin_back", -- em todos: a margem volta sem figurinhas (nil = não)
    KEY_ORIG = "konnotation_orig_margins",       -- margens do livro antes do plugin (símbolos e figurinhas)
    KEY_APPLIED = "konnotation_applied_margins", -- as que o plugin pôs por último
    KEY_NEXT = "konnotation_sticker_margin_next", -- no livro: a resposta que passa a valer quando ele abrir de novo
    KEY_OWN = "konnotation_own_margin",          -- no livro: a pessoa quer a margem dela; os símbolos não abrem espaço
}

-- O KOReader está recarregando este livro sozinho? Então não é uma abertura de verdade, e a margem fica como está.
local reloading
-- Os lados de que a pessoa já foi avisada: { file, left, right }.
local told = {}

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

--- As margens de um livro que está abrindo. Desde a 0.11.0 o KOReader já traz a nossa (`now`). Nos livros de
-- antes ele traz a original: aí valem as que o plugin tinha posto. Qualquer outra é escolha da pessoa.
function Margin.opening(now, orig, applied)
    local out = { now[1], now[2] }
    for i = 1, 2 do
        if orig and applied and orig[i] == now[i] then out[i] = applied[i] end
    end
    return out
end

--- O que uma resposta pede. `left` e `right` vêm das figurinhas do livro; `need` é das respostas antigas.
function Margin.wants(answer)
    if type(answer) ~= "table" then return nil end
    if answer.sides then
        local l = answer.sides.left == "room" and answer.left or nil
        local r = answer.sides.right == "room" and answer.right or nil
        return (l or r) and { left = l, right = r } or nil
    end
    local s, n = answer.side, answer.need
    if not n then return nil end
    if s == "both" then return { left = n, right = n } end
    if s == "left" then return { left = n } end
    if s == "right" then return { right = n } end
end

--- A opção de cada lado: { left = , right = }, com "ask", "room" (abrir espaço), "shrink" (diminuir)
-- ou "none" (deixar como está). nil = ainda sem resposta.
-- As respostas antigas eram uma palavra só, e encolher era uma chave à parte (fit).
function Margin.sides(answer, fit)
    if type(answer) == "table" then
        if answer.sides then return answer.sides end
        answer = answer.side
    end
    if not answer then return nil end
    local rest = fit and "shrink" or "none"
    return {
        left = (answer == "both" or answer == "left") and "room" or rest,
        right = (answer == "both" or answer == "right") and "room" or rest,
    }
end

--- Margem folgada para uma figurinha de largura w (mesma medida de `line`): um terço de linha de
-- cada lado. Nunca passa de `most`.
function Margin.room(w, line, most)
    return math.min(most, math.ceil((w + 2 * math.max(8, line / 3)) / 5) * 5)
end

--- "Caber na margem": a altura (em linhas) e o centro de uma figurinha colada na margem.
-- @param size   tamanho escolhido, em linhas
-- @param ratio  largura ÷ altura escolhida (já girada)
-- @param line   altura da linha em px
-- @param x0,x1  a margem na tela
-- @param cx     onde ela foi colada
-- @treturn size, cx, encolheu (sempre até caber, mesmo menor que P: melhor miúda do que em cima do texto)
function Margin.fit(size, ratio, line, x0, x1, cx, gap)
    local avail = x1 - x0 - 2 * gap
    local w = size * line * ratio
    local limited = false
    if w > avail then
        if avail < 4 * gap then avail, gap = x1 - x0, 0 end -- margem muito fina: usa ela toda
        if avail <= 0 then return size, cx, false end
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

--- O máximo que uma margem pode ter: 30% da tela.
local function widest()
    return math.floor(units(require("device").screen:getWidth()) * 0.3)
end

local function fits() return G_reader_settings:nilOrTrue(Margin.KEY_FIT) end

local function back_all() return G_reader_settings:isTrue(Margin.KEY_BACK) end

--- Sem figurinhas de um lado, a margem dele volta? Vale a resposta do livro ou, sem ela, a de todos.
function M:stickerGoesBack()
    local a = self:stickerAnswer()
    if a and a.back ~= nil then return a.back end
    return back_all()
end

local OTHER = { left = "right", right = "left" }

--- A opção de cada lado para todos os livros; "ask" = perguntar.
function M:stickerSidesAll()
    local s = Margin.sides(G_reader_settings:readSetting(Margin.KEY_ALL), fits()) or {}
    return { left = s.left or "ask", right = s.right or "ask" }
end

--- A opção de cada lado neste livro: a do livro ou, sem ela, a de todos.
function M:stickerSides()
    local book, all = Margin.sides(self:stickerAnswer(), fits()) or {}, self:stickerSidesAll()
    return { left = book.left or all.left, right = book.right or all.right }
end

--- A margem deste lado já é cuidada por este livro?
function M:stickerRoomOpen(side)
    local book = Margin.sides(self:stickerAnswer(), fits())
    return book ~= nil and book[side] == "room"
end

--- A margem que as figurinhas deste livro pedem: { left, right }.
function M:stickerNeeds()
    local line, out, most = self:stickerLine(), {}, widest()
    for _i, a in ipairs(self.ui.annotation.annotations) do
        local side = type(a.kn_sticker) == "table" and a.kn_sticker.side
        local w = side and self:stickerWidth(a)
        if w then out[side] = math.max(out[side] or 0, Margin.room(units(w), units(line), most)) end
    end
    return out
end

--- Aplica as opções neste livro: cada margem abre só pelo que as figurinhas dela pedem.
-- @param keep  não diminui o que já estava aberto
-- @param back  a margem volta quando saem as figurinhas (nil = não mexe nessa resposta)
-- @treturn bool a margem mudou
function M:setStickerSides(sides, keep, back)
    local before = self:bookMargins()
    if not before then return false end
    local old = self:stickerAnswer()
    if back == nil and old then back = old.back end
    keep = keep or not self:stickerGoesBack()
    local need, had = self:stickerNeeds(), keep and Margin.wants(self:stickerAnswer()) or {}
    local answer = { sides = sides, back = back }
    for side in pairs(OTHER) do
        local n = math.max(need[side] or 0, had[side] or 0)
        if sides[side] == "room" and n > 0 then answer[side] = n end
    end
    return self:saveStickerAnswer(answer, before)
end

function M:saveStickerAnswer(answer, before)
    self.ui.doc_settings:saveSetting(Margin.KEY, answer)
    self.ui.doc_settings:delSetting(Margin.KEY_NEXT)
    self:adjustMargins(true)
    local now = self:bookMargins()
    return now[1] ~= before[1] or now[2] ~= before[2]
end

--- O que as figurinhas que ainda estão no livro pedem: a resposta para a próxima vez que ele abrir.
-- @treturn table|nil a resposta (nil = nada a mudar), { left, right } os lados que ficaram sem figurinha
function M:stickerRelease()
    local none = {}
    if not self:stickerGoesBack() then return nil, none end
    local answer = self:stickerAnswer()
    local wants = self:bookMargins() and Margin.wants(answer)
    if not wants then return nil, none end
    local used = {}
    for _i, a in ipairs(self.ui.annotation.annotations) do
        if a.note and self:stickerOf(a.note) then
            local k = a.kn_sticker
            if type(k) ~= "table" then return nil, none end -- o lugar dela ainda vai voltar (sincronização)
            if k.side then used[k.side] = true end
        end
    end
    local need = next(used) and self:stickerNeeds() or {}
    local new, freed, changed = { sides = Margin.sides(answer, fits()), back = answer.back }, {}, false
    for side in pairs(OTHER) do
        if wants[side] then
            if used[side] then new[side] = math.min(wants[side], need[side] or wants[side])
            else freed[side] = true end
            changed = changed or new[side] ~= wants[side]
        end
    end
    return changed and new or nil, freed
end

--- O livro está sendo guardado: anota a margem com que ele abre da próxima vez.
function M:rememberStickerRelease()
    local doc = self.ui and self.ui.doc_settings
    if not (doc and self.ui.annotation and self:bookMargins()) then return end
    local new = self:stickerRelease()
    if new then doc:saveSetting(Margin.KEY_NEXT, new) else doc:delSetting(Margin.KEY_NEXT) end
end

--- O livro está abrindo: passa a valer o que ficou anotado.
function M:applyStickerRelease()
    local doc, file = self.ui.doc_settings, self.ui.document and self.ui.document.file
    local again = reloading ~= nil and reloading == file
    reloading = nil
    if again then return end
    told = {}
    local new = doc:readSetting(Margin.KEY_NEXT)
    if type(new) ~= "table" then return end
    doc:saveSetting(Margin.KEY, new)
    doc:delSetting(Margin.KEY_NEXT)
end

--- O KOReader avisa isto só quando vai recarregar o mesmo livro.
function M:onPreserveCurrentSession()
    reloading = self.ui and self.ui.document and self.ui.document.file
end

--- Saiu a última figurinha de um lado, e a margem dele volta (se a pessoa ligou isso)? Agora nada muda, para
-- ela não se perder na leitura: só um aviso, uma vez, de que a margem volta quando o livro abrir de novo,
-- com a opção de desistir e manter a margem aberta.
function M:tellStickerRelease()
    local file = self.ui.document and self.ui.document.file
    if told.file ~= file then told = { file = file } end
    local _new, freed = self:stickerRelease()
    local now, orig = self:bookMargins(), self.ui.doc_settings:readSetting(Margin.KEY_ORIG)
    local tell = false
    for side in pairs(OTHER) do
        if freed[side] and not told[side] then
            local i = side == "left" and 1 or 2
            local back = math.max(orig and orig[i] or now[i], side == "left" and self:symbolNeed() or 0)
            tell = tell or back < now[i] -- os símbolos podem pedir a mesma margem: aí nada volta
        end
        told[side] = freed[side]
    end
    if not tell then return false end
    local tr = require("konnotation/i18n").tr
    -- Tocar fora vale como "Diminuir ao reabrir": fica o que a pessoa já tinha escolhido.
    require("ui/uimanager"):show(require("konnotation/notice").Ask:new{
        text = tr("stk_back_next"),
        cancel_text = tr("stk_back_ok"),
        ok_text = tr("stk_back_keep"),
        ok_callback = function() self:keepStickerMargin() end,
    })
    return true
end

--- A pessoa desistiu de voltar a margem: neste livro ela continua aberta, mesmo sem figurinhas.
function M:keepStickerMargin()
    local a = self:stickerAnswer() or { sides = {} }
    a.back = false
    self.ui.doc_settings:saveSetting(Margin.KEY, a)
    self.ui.doc_settings:delSetting(Margin.KEY_NEXT)
end

--- "Voltar à margem original", na hora: neste livro, as figurinhas encolhem até caber e os símbolos também.
function M:restoreBookMargins()
    local before = self:bookMargins()
    if not before then return false end
    local old = self:stickerAnswer()
    local sides = require("util").tableDeepCopy(self:stickerSides())
    local rest = fits() and "shrink" or "none"
    for side in pairs(OTHER) do if sides[side] == "room" then sides[side] = rest end end
    self.ui.doc_settings:saveSetting(Margin.KEY_OWN, true)
    return self:saveStickerAnswer({ sides = sides, back = old and old.back }, before)
end

--- Depois de colar, mover ou mudar o tamanho: se a figurinha está na margem e não cabe, faz o que
-- a pessoa escolheu, ou pergunta. done() no fim, com o texto já arrumado.
function M:settleStickerMargin(item, done)
    local I18n = require("konnotation/i18n")
    local UIManager = require("ui/uimanager")
    local Event = require("ui/event")
    self:tellStickerRelease() -- mudou de lado, ou foi para o texto
    local k, m = item.kn_sticker, self:bookMargins()
    if not m or type(k) ~= "table" or not k.side then return done() end
    local side = k.side
    local function open(sides, notice, back)
        if self:setStickerSides(sides, true, back) then
            k.mx = 0.5 -- no meio da margem nova, com folga dos dois lados
            self.ui:handleEvent(Event:new("GotoXPointer", k.pos0)) -- o texto se rearrumou
            if notice then
                local Notification = require("ui/widget/notification")
                UIManager:show(Notification:new{ text = I18n.tr("stk_opened"), timeout = 3 })
            end
        end
        UIManager:setDirty("all", "ui")
        UIManager:nextTick(done)
    end
    local mode = self:stickerSides()[side]
    if mode == "shrink" or mode == "none" then return done() end
    local w, have = self:stickerWidth(item), side == "left" and m[1] or m[2]
    if not w or units(w) + 4 <= have then return done() end -- já cabe
    if mode == "room" then
        local sides = Margin.sides(self:stickerAnswer(), fits()) or {}
        return open({ left = sides.left, right = sides.right, [side] = mode }, true)
    end
    -- Uma pergunta só, com os dois lados. "Perguntar" ainda não é escolha: começa em abrir espaço.
    local sides = self:stickerSides()
    for s in pairs(OTHER) do if sides[s] == "ask" then sides[s] = "room" end end
    local shape = self:stickerShape(item)
    local ask = require("konnotation/stickerui").Ask:new{
        excerpt = self:stickerExcerpt(item),
        sides = sides,
        back = self:stickerGoesBack(),
        image_ratio = shape and shape.rect.w / shape.rect.h or 1,
        paint_image = function(bb, x, y, h) self:paintStickerSample(bb, item, x, y, h) end,
        on_answer = function(answer, back, for_all)
            if for_all then
                self:saveStickerSidesAll({ left = answer.left, right = answer.right })
                G_reader_settings:saveSetting(Margin.KEY_BACK, back)
            end
            open(answer, false, back)
        end,
        on_cancel = done,
    }
    UIManager:show(ask, "ui", ask.dimen)
end

--- "Figurinha maior que a margem", no menu: os dois lados juntos ou cada um com a sua opção.
function M:stickerMarginMenu()
    local I18n = require("konnotation/i18n")
    local tr = I18n.tr
    local function group(title, options, get, set, back, flip)
        local function entry(label, value, choose)
            return {
                text_func = function()
                    local now = value()
                    return now and I18n.pair(tr(label), tr("stk_room_" .. now)) or tr(label)
                end,
                sub_item_table_func = function()
                    local list = {}
                    for i, o in ipairs(options) do
                        list[i] = {
                            text = tr("stk_room_" .. o),
                            radio = true,
                            checked_func = function() return value() == o end,
                            callback = function() choose(o) end,
                        }
                    end
                    return list
                end,
            }
        end
        local function one(side)
            return entry("stk_side_" .. side, function() return get()[side] end, function(o)
                local sides = get()
                sides[side] = o
                set(sides)
            end)
        end
        return {
            text = tr(title),
            sub_item_table_func = function()
                return {
                    entry("stk_side_both", function()
                        local s = get()
                        return s.left == s.right and s.left or nil
                    end, function(o) set({ left = o, right = o }) end),
                    one("left"),
                    one("right"),
                    { text = tr("stk_back"), help_text = tr("stk_back_help"), checked_func = back, callback = flip },
                }
            end,
        }
    end
    local options = { "ask", "room", "shrink", "none" }
    local out = {}
    if self:bookMargins() then
        out[1] = group("stk_this_book", options, function() return self:stickerSides() end, function(sides)
            self:setStickerSides(sides)
            self:refreshPage()
        end, function() return self:stickerGoesBack() end, function()
            local a = require("util").tableDeepCopy(self:stickerAnswer() or { sides = {} })
            a.back = not self:stickerGoesBack()
            self.ui.doc_settings:saveSetting(Margin.KEY, a)
            told = {}
            self:tellStickerRelease()
        end)
    end
    out[#out + 1] = group("stk_all_books", options, function() return self:stickerSidesAll() end, function(sides)
        self:saveStickerSidesAll(sides)
        if self.ui.document then self:refreshPage() end
    end, back_all, function()
        G_reader_settings:flipNilOrFalse(Margin.KEY_BACK)
        told = {}
        if self.ui.document and self:bookMargins() then self:tellStickerRelease() end
    end)
    return out
end

function M:saveStickerSidesAll(sides)
    if sides.left == "ask" and sides.right == "ask" then G_reader_settings:delSetting(Margin.KEY_ALL)
    else G_reader_settings:saveSetting(Margin.KEY_ALL, { sides = sides }) end
end

return Margin
