--[[--
Palavra guardada: marca uma palavra do dicionário no livro, com o significado na nota.

  - Dicionário do KOReader: o botão "Guardar com significado". No ZenOS, ele fica embaixo da barra de ícones.
  - FloatDict: "Save" põe na lista dele e, se a pessoa quiser, também marca no livro. "Highlight": tocar marca na hora, segurar abre o painel.
    Se uma versão nova dele não combinar com este arquivo, a integração fica em pausa (Meaning.pause).

No livro ela é um sublinhado comum, com uma cor que só este plugin conhece (veja Preset.WORDS).
Sem o plugin, aparece como um sublinhado, e a nota continua lá.

Saved words: marks a word looked up in the dictionary, with its meaning as the note.
--]]
local UIManager = require("ui/uimanager")
local Preset = require("konnotation/preset")
local logger = require("logger")
local tr = require("konnotation/i18n").tr

local Meaning = {
    KEY = "konnotation_words", MAX = 300,
    KEY_SAVE = "konnotation_words_fd_save",     -- o Save do FloatDict marca no livro? nil: ainda não perguntou
    KEY_SELECT = "konnotation_on_select",       -- ao selecionar um trecho: "ask" (menu), "panel" ou "mark" (Smart Highlight)
    KEY_BEFORE = "konnotation_select_before",   -- a escolha de antes do Smart Highlight, para quando ele desligar
    -- O último valor visto em cada lugar. Não começam com KEY: "Recomeçar do zero" não apaga.
    SYNC_SMART = "konnotation_seen_fd_smart",
    SYNC_KO = "konnotation_seen_ko_action",
    KEY_HOLD = "konnotation_fd_hold_smart",     -- segurar o Smart Highlight durante a pausa (padrão: sim)
    KEY_WARNED = "konnotation_fd_paused_version", -- a versão do FloatDict que já teve o aviso de pausa
    KEY_WARNED_SMART = "konnotation_fd_smart_version", -- a mesma coisa, quando só o Smart Highlight mudou
    smart_changed = false,                      -- só o Smart Highlight mudou: ele para, o resto continua
    paused = false,                             -- a integração com o FloatDict parou, até o KOReader reiniciar
}

local TAG = "KOnnotation palavra:"
local BUTTON = "konnotation_meaning"

function Meaning.on() return G_reader_settings:nilOrTrue(Meaning.KEY) end

local ENTITIES = { nbsp = " ", amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }

--- Corta em `max` bytes sem partir uma palavra nem uma letra acentuada.
local function shorten(t, max)
    if #t <= max then return t end
    local cut = t:sub(1, max + 1)
    local whole = cut:gsub("%s+%S*$", "")
    if whole == cut then -- uma "palavra" só, enorme: corta entre letras
        whole = t:sub(1, max)
        while #whole > 0 and (t:byte(#whole + 1) or 0) >= 0x80 and t:byte(#whole + 1) < 0xC0 do whole = whole:sub(1, -2) end
    end
    return (whole:gsub("[%s,;:%.]+$", "")) .. "…"
end

--- A definição em texto simples e curta.
function Meaning.plain(def, max)
    local t = tostring(def or "")
    if t:find("<[/%a]") then
        t = t:gsub("<%s*[Ss][Tt][Yy][Ll][Ee].-<%s*/%s*[Ss][Tt][Yy][Ll][Ee]%s*>", "")
        t = t:gsub("%s+", " "):gsub("<%s*/?%s*[bB][rR]%s*/?>", "\n")
        for _i, tag in ipairs({ "[pP]", "[dD][iI][vV]", "[lL][iI]", "[hH]%d" }) do
            t = t:gsub("<%s*/%s*" .. tag .. "%s*>", "\n")
        end
        t = t:gsub("<[^>]+>", ""):gsub("&(%a+);", ENTITIES):gsub("&#39;", "'")
    end
    t = t:gsub("[ \t]+", " "):gsub(" ?\n ?", "\n"):gsub("\n\n+", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    return shorten(t, max or Meaning.MAX)
end

--- O FloatDict, se estiver ligado (o nome dele muda com o nome da pasta). Basta uma das funções dele:
-- se outra sumir numa versão nova, ele ainda é reconhecido, e a pausa avisa.
function Meaning.floatdict(ui)
    for _i, m in ipairs(ui or {}) do
        if type(m) == "table" and (type(m.addSelectionToWordReview) == "function"
                or type(m.createSmartHighlight) == "function" or type(m.buildPreviewPayload) == "function") then return m end
    end
end

local function same_pos(a, b)
    if type(a) == "table" and type(b) == "table" then return a.page == b.page and a.x == b.x and a.y == b.y end
    return a == b
end

-- "lorem," e "lorem" são a mesma palavra: ao marcar, o KOReader pode levar a pontuação junto.
local function bare(t) return (tostring(t or ""):gsub("^[%p%s]+", ""):gsub("[%p%s]+$", "")) end

--- O destaque que já existe neste mesmo trecho (uma palavra guardada primeiro). Sobreposição não conta.
function Meaning.existing(plugin, sel)
    if not (sel and sel.pos0 and sel.text) then return end
    local found
    for _i, a in ipairs(plugin.ui.annotation.annotations) do
        if a.drawer and bare(a.text) == bare(sel.text) and same_pos(a.pos0, sel.pos0) then
            if Preset.isWord(a.color) then return a end
            found = found or a
        end
    end
    return found
end

--- O trecho já tinha um destaque da pessoa: ele recebe o significado, em vez de ganhar outro por cima.
-- A nota dela fica, e o significado entra embaixo. Uma palavra só ganha também o visual de palavra guardada,
-- que não dá para escolher no painel; a pessoa volta atrás na ficha, em "trocar".
local function add_to(plugin, h, item, def, color)
    if not bare(item.text):find("%s") then plugin:setStyle(h, item, Preset.WORD.drawer, color) end
    local note = item.note or ""
    if not note:find(def, 1, true) then
        plugin:setNote(h, item, note:find("%S") and note .. "\n\n" .. def or def)
    end
end

--- Marca o trecho escolhido (h.selected_text) com o significado. Já guardado: devolve o que existe.
-- @param color  "kn_word" ou "kn_word_fd": de qual dicionário veio
-- @param quiet  sem o aviso "Palavra guardada" (quando o outro plugin já avisa)
function Meaning.mark(plugin, def, color, quiet)
    local h = plugin.ui.highlight
    local sel = h.selected_text
    if not sel or not def or def == "" then return end
    local item = Meaning.existing(plugin, sel)
    if item then
        pcall(h.clear, h)
        if Preset.isWord(item.color) then return item end
        add_to(plugin, h, item, def, color)
    else
        item = plugin:saveSelection(h, sel, h.hold_pos, Preset.WORD.drawer, color, false)
        if item and not item.note then plugin:setNote(h, item, def) end
    end
    if item and not quiet then
        UIManager:show(require("ui/widget/notification"):new{ text = tr("word_saved") })
    end
    return item
end

--- O botão do dicionário do KOReader (e do ZenOS).
function Meaning.save(plugin, popup)
    local h = plugin.ui.highlight
    local r = popup.results and popup.results[popup.dict_index or 1] or {}
    local def = not r.no_result and Meaning.plain(r.definition or popup.definition) or ""
    local sel, hold = h.selected_text, h.hold_pos
    popup:onClose(true) -- fechar limpa a seleção: ela volta para marcar
    h.selected_text, h.hold_pos = sel, hold
    UIManager:scheduleIn(0.1, function()
        local ok, err = pcall(Meaning.mark, plugin, def, "kn_word")
        if not ok then logger.warn(TAG, err) end
    end)
end

local function holding()
    return (Meaning.paused or Meaning.smart_changed) and G_reader_settings:nilOrTrue(Meaning.KEY_HOLD)
end

--- Um aviso por versão do FloatDict. A linha do Smart Highlight só entra para quem usa ele:
-- em pausa, liberado pela pessoa ou, se não deu para segurar, o pedido de desligar lá no FloatDict.
local function warn_once(fd, key, text)
    local ok, meta = pcall(dofile, tostring(fd.path) .. "/_meta.lua")
    local version = ok and type(meta) == "table" and tostring(meta.version) or "?"
    if G_reader_settings:readSetting(key) == version then return end
    local smart = ""
    if G_reader_settings:isTrue("floatingdictionary_smart_highlight_enabled") then
        smart = "\n" .. tr(not fd._kn_can_hold and "fd_smart_off" or holding() and "fd_smart_hold" or "fd_smart_free")
    end
    UIManager:scheduleIn(1, function()
        UIManager:show(require("konnotation/notice").Info:new{ text = tr(text, version, smart) })
        G_reader_settings:saveSetting(key, version)
    end)
end

--- O FloatDict mudou e não combina mais: a nossa parte para, e ele segue como é.
function Meaning.pause(fd, why)
    if Meaning.paused then return end
    Meaning.paused = true
    logger.warn(TAG, "integração com o FloatDict em pausa:", why)
    warn_once(fd, Meaning.KEY_WARNED, "fd_paused")
end

--- Só o Smart Highlight mudou: o resto da integração continua.
local function smart_changed(fd, why)
    if Meaning.paused or not G_reader_settings:isTrue("floatingdictionary_smart_highlight_enabled") then return end
    Meaning.smart_changed = true
    logger.warn(TAG, "o Smart Highlight do FloatDict mudou:", why)
    warn_once(fd, Meaning.KEY_WARNED_SMART, "fd_smart_changed")
end

-- Ao selecionar um trecho -------------------------------------------------------------------------
-- A mesma escolha existe em três lugares: aqui, no KOReader (a ação padrão ao selecionar) e no FloatDict (Smart
-- Highlight). O último valor visto em cada um fica guardado: quem mudou desde então leva os outros junto.

local KO_ACTION = "default_highlight_action"
-- O que o KOReader sabe fazer e aqui não existe: a escolha de lá vale, e o menu daqui mostra o nome dela.
Meaning.KO_ONLY = { nothing = "Do nothing", select = "Select and highlight", note = "Add note", translate = "Translate",
    wikipedia = "Wikipedia", dictionary = "Dictionary", search = "Fulltext search" }

local function set_ko_action(plugin, v)
    G_reader_settings:saveSetting(KO_ACTION, v)
    local view = plugin.ui and plugin.ui.view
    if view and view.highlight then view.highlight.disabled = v == "nothing" end
end

--- "ask" (menu), "panel" ou "mark" (Smart Highlight). O segundo valor é a ação do KOReader, se for uma das de KO_ONLY.
function Meaning.selectMode(plugin)
    local G = G_reader_settings
    local stored = G:readSetting(Meaning.KEY_SELECT) or "ask"
    local how = stored
    local function mark(on)
        if on and how ~= "mark" then
            G:saveSetting(Meaning.KEY_BEFORE, how)
            how = "mark"
        elseif not on and how == "mark" then
            how = G:readSetting(Meaning.KEY_BEFORE) or "ask"
        end
    end

    local ko, ko_seen = G:readSetting(KO_ACTION) or "ask", G:readSetting(Meaning.SYNC_KO)
    local ko_led = false
    if ko ~= ko_seen then
        -- Na primeira vez, o menu do KOReader (o padrão dele) não desfaz uma escolha daqui.
        if ko == "highlight" then mark(true) elseif ko_seen or Meaning.KO_ONLY[ko] then mark(false) end
        ko_led = ko_seen ~= nil
    end

    local fd = Meaning.floatdict(plugin.ui)
    local asks, smart = fd and (fd._kn_asks or fd.isSmartHighlightEnabled), nil
    if type(asks) == "function" and type(fd.setSmartHighlightEnabled) == "function" then
        local ok, v = pcall(asks, fd)
        if ok then smart = v and true or false end
    end
    if smart ~= nil then
        local seen = G:readSetting(Meaning.SYNC_SMART)
        if seen == nil then seen = false end
        if smart ~= seen and not ko_led then mark(smart) end
        local want = how == "mark"
        if smart ~= want and pcall(fd.setSmartHighlightEnabled, fd, want) then smart = want end
        if G:readSetting(Meaning.SYNC_SMART) ~= smart then G:saveSetting(Meaning.SYNC_SMART, smart) end
    end

    local want = how == "mark" and "highlight" or Meaning.KO_ONLY[ko] and ko or "ask"
    if ko ~= want then set_ko_action(plugin, want) end
    if ko_seen ~= want then G:saveSetting(Meaning.SYNC_KO, want) end
    if how ~= stored then G:saveSetting(Meaning.KEY_SELECT, how) end
    return how, Meaning.KO_ONLY[want] and want or nil
end

function Meaning.setSelectMode(plugin, how)
    local now, ko_only = Meaning.selectMode(plugin)
    if how == "mark" and now ~= "mark" then G_reader_settings:saveSetting(Meaning.KEY_BEFORE, now) end
    if ko_only then
        set_ko_action(plugin, "ask")
        G_reader_settings:saveSetting(Meaning.SYNC_KO, "ask")
    end
    G_reader_settings:saveSetting(Meaning.KEY_SELECT, how)
    Meaning.selectMode(plugin) -- leva a escolha para os outros
end

--- O nome da escolha de agora: a daqui, ou a do KOReader que não existe aqui.
function Meaning.selectName(plugin)
    local how, ko_only = Meaning.selectMode(plugin)
    if ko_only then return require("gettext")(Meaning.KO_ONLY[ko_only]) .. " (KOReader)" end
    return tr("select_" .. how .. "_short")
end

--- Smart Highlight: marca na hora, com a última combinação. Em pausa, fica quieto, se a pessoa não liberar.
local function hook_smart(plugin, fd)
    local asks, smart = fd.isSmartHighlightEnabled, fd.createSmartHighlight
    if type(asks) == "function" then
        fd._kn_can_hold = true
        fd._kn_asks = fd._kn_asks or asks
        fd.isSmartHighlightEnabled = function(...)
            pcall(Meaning.selectMode, plugin) -- a escolha pode ter mudado no KOReader agora há pouco
            return not holding() and asks(...)
        end
    end
    if type(smart) == "function" then
        fd.createSmartHighlight = function(s, hl, ...)
            if not (Meaning.paused or Meaning.smart_changed) then
                local ok, done = pcall(plugin.markDirect, plugin, hl)
                if ok and done then return true end
                if not ok then
                    smart_changed(s, done)
                    if holding() then return true end
                end
            end
            return smart(s, hl, ...)
        end
    end
end

--- Marca no livro a palavra que acabou de ir para a lista do FloatDict. Na primeira vez, pergunta.
local function mark_saved(plugin, fd, meaning, safe)
    local h = fd:restoreSelection()
    local text = h and h.selected_text and h.selected_text.text or ""
    if meaning == "" or not text:find("%S") or text:find("%S%s+%S") then return end
    local function mark()
        safe(function()
            if fd:restoreSelection() then Meaning.mark(plugin, meaning, "kn_word_fd", true) end
        end)
    end
    if G_reader_settings:isTrue(Meaning.KEY_SAVE) then return mark() end
    if G_reader_settings:has(Meaning.KEY_SAVE) then return end
    UIManager:show(require("konnotation/notice").Ask:new{
        text = tr("fd_ask"),
        dismissable = false,
        ok_text = tr("fd_ask_yes"),
        cancel_text = tr("fd_ask_no"),
        ok_callback = function()
            G_reader_settings:saveSetting(Meaning.KEY_SAVE, true)
            mark()
        end,
        cancel_callback = function() G_reader_settings:saveSetting(Meaning.KEY_SAVE, false) end,
    })
end

--- Segurar o botão Highlight abre o painel. `popup` é a janelinha ou o menu pequeno do FloatDict; `n` é a posição do
-- botão nele. O FloatDict não tem um jeito de pedir isso (o 6.3.0 nem conhece "segurar"): o gesto entra no botão pronto.
local function hold_highlight(plugin, fd, popup, n)
    if not popup or not n then return end
    local buttons = {}
    local function walk(w)
        if type(w.onTapSelectButton) == "function" and w.show_parent == popup then buttons[#buttons + 1] = w return end
        for _i, c in ipairs(w) do if type(c) == "table" then walk(c) end end
    end
    walk(popup)
    local b = #buttons == #popup.actions and buttons[n]
    if not b or b.onKnHold then return end
    b.ges_events.KnHold = { require("ui/gesturerange"):new{ ges = "hold", range = b.ges_events.TapSelectButton[1].range } }
    b.onKnHold = function()
        fd._kn_panel = true
        -- Soltar o dedo antes de o painel abrir não pode chamar o menu de seleção.
        plugin._skip_release = true
        UIManager:scheduleIn(0.3, function() plugin._skip_release = nil end)
        local ok, err = pcall(b.onTapSelectButton, b)
        fd._kn_panel = nil
        if not ok then logger.warn(TAG, err) end
        return true
    end
end

--- Highlight: tocar marca na hora, com a última combinação; segurar segue o caminho dele, que abre o painel.
local function hook_highlight(plugin, fd, safe)
    local orig, icon, menu = fd.highlightSelection, fd.getActionIconSpec, fd.showFloatingActionMenuForSelection
    if type(orig) ~= "function" then return end
    fd.highlightSelection = function(s, dict, closed, ...)
        local done
        if not s._kn_panel then
            safe(function()
                local h = s:restoreSelection(dict)
                done = h and plugin:markDirect(h)
            end)
        end
        if not done then return orig(s, dict, closed, ...) end
        s.selection_snapshot = nil
        if closed then pcall(closed) end
        return true
    end
    if type(icon) == "function" then
        fd.getActionIconSpec = function(s, id, ...)
            local spec = icon(s, id, ...)
            if id == "highlight" and type(spec) == "table" then spec._kn_highlight = true end
            return spec
        end
    end
    if type(menu) == "function" then
        fd.showFloatingActionMenuForSelection = function(s, ...)
            local r = menu(s, ...)
            safe(function()
                local popup, spec = s.action_menu_popup, s:getActionById("highlight")
                for i, a in ipairs(popup and popup.actions or {}) do
                    if spec and a.text == (spec.short_label or spec.label) then return hold_highlight(plugin, s, popup, i) end
                end
            end)
            return r
        end
    end
end

--- Os botões do FloatDict. O que é dele roda sempre; um erro na nossa parte só põe a integração em pausa.
function Meaning.hookFloatDict(plugin, fd)
    if fd._kn_words then return end
    fd._kn_words = true
    hook_smart(plugin, fd)
    if Meaning.paused then return end
    for _i, name in ipairs({ "buildPreviewPayload", "addSelectionToWordReview", "restoreSelection" }) do
        if type(fd[name]) ~= "function" then return Meaning.pause(fd, "sem " .. name) end
    end
    for _i, name in ipairs({ "isSmartHighlightEnabled", "setSmartHighlightEnabled", "createSmartHighlight" }) do
        if type(fd[name]) ~= "function" then smart_changed(fd, "sem " .. name) break end
    end
    local function safe(fn)
        if Meaning.paused then return end
        local ok, err = pcall(fn)
        if not ok then Meaning.pause(fd, err) end
    end
    hook_highlight(plugin, fd, safe)
    -- O significado que está à vista na janelinha principal.
    local payload = fd.buildPreviewPayload
    fd.buildPreviewPayload = function(s, word, result, ...)
        safe(function()
            -- A primeira janelinha já conta 1; as de dentro (palavra procurada no próprio significado), mais.
            s._kn_inner = #(s.cascade_history or {}) > 1
            if not s._kn_inner then
                s._kn_def = result and not result.no_result and Meaning.plain(result.definition) or ""
            end
        end)
        UIManager:scheduleIn(0, function() -- a janelinha é montada logo depois desta conta
            safe(function()
                local popup = s.current_popup
                for i, a in ipairs(popup and popup.actions or {}) do
                    if a.spec and a.spec._kn_highlight then return hold_highlight(plugin, s, popup, i) end
                end
            end)
        end)
        return payload(s, word, result, ...)
    end
    -- "Save": a lista dele, como sempre, e a marca no livro. Frase, ou palavra de dentro do significado: só a lista.
    local add = fd.addSelectionToWordReview
    fd.addSelectionToWordReview = function(s, word, def, ...)
        local inner = s._kn_inner
        local r = add(s, word, def, ...)
        if Meaning.on() and not inner then
            safe(function() mark_saved(plugin, s, s._kn_def or Meaning.plain(def), safe) end)
        end
        return r
    end
end

--- "Aplicar a todos os destaques", do KOReader: pula as palavras guardadas, sem perguntar.
function Meaning.shield(plugin, h)
    if not h or h._kn_words or not h.addToMainMenu then return end
    h._kn_words = true
    local label = require("gettext")("Apply current style and color to all highlights")
    local orig = h.addToMainMenu
    local function guard(box)
        local apply = box and box.ok_callback
        if not apply then return end
        box.ok_callback = function(...)
            local kept = {}
            if Meaning.on() then
                for _i, a in ipairs(plugin.ui.annotation.annotations) do
                    if Preset.isWord(a.color) then kept[a] = a.drawer; a.drawer = nil end
                end
            end
            local ok, err = pcall(apply, ...)
            for a, drawer in pairs(kept) do a.drawer = drawer end
            if not ok then error(err, 0) end
        end
    end
    h.addToMainMenu = function(s, items, ...)
        orig(s, items, ...)
        for _i, it in ipairs(items.highlight_options and items.highlight_options.sub_item_table or {}) do
            if it.text == label and it.callback then
                local cb = it.callback
                it.callback = function(...)
                    local before = UIManager:getTopmostVisibleWidget()
                    cb(...)
                    local box = UIManager:getTopmostVisibleWidget()
                    if box ~= before then guard(box) end
                end
            end
        end
    end
end

--- O ZenOS monta uma barra só de ícones e esconde os botões que não conhece: o nosso vai escrito, numa linha embaixo dela.
local function hook_zen_bar()
    local DQL = require("ui/widget/dictquicklookup")
    if DQL._kn_words or not DQL.buildButtonLayout then return end
    DQL._kn_words = true
    local orig = DQL.buildButtonLayout
    DQL.buildButtonLayout = function(w, ...)
        local rows = orig(w, ...)
        local ok, err = pcall(function()
            local pool = w.ui and w.ui.dictionary and w.ui.dictionary._dict_buttons
            local button = pool and pool[BUTTON]
            if not button or not button.show_func(w) then return end
            local bar
            for _i, row in ipairs(rows) do
                for _j, b in ipairs(row) do
                    if b.id == BUTTON then return end
                    if type(b.icon) == "string" and b.icon:find("^lookup%.") then bar = true end
                end
            end
            if bar then
                rows[#rows + 1] = { { id = BUTTON, text = button.text, callback = function() button.callback(w) end } }
            end
        end)
        if not ok then logger.warn(TAG, err) end
        return rows
    end
end

--- O botão no dicionário do KOReader. Com o FloatDict, quem guarda é o Save dele (menos na pausa).
function Meaning.register(plugin)
    local d = plugin.ui.dictionary
    if not (d and d.addToDictButtons) then return end
    hook_zen_bar()
    d:addToDictButtons{
        id = BUTTON, menu_text = tr("word_save"), text = tr("word_save"),
        show_func = function(p)
            return Meaning.on() and not p.is_wiki and p.highlight ~= nil and plugin.ui.document ~= nil
                and (Meaning.paused or not Meaning.floatdict(plugin.ui))
        end,
        callback = function(p) Meaning.save(plugin, p) end,
    }
end

--- Liga tudo, quando o livro abre.
function Meaning.install(plugin)
    if not plugin.ui then return end
    Meaning.register(plugin)
    Meaning.shield(plugin, plugin.ui.highlight)
    local fd = Meaning.floatdict(plugin.ui)
    if fd then
        Meaning.selectMode(plugin) -- antes da pausa: o aviso conta com os dois iguais
        Meaning.hookFloatDict(plugin, fd)
    end
end

function Meaning.menuItem()
    return {
        text = tr("word_opt"),
        help_text = tr("word_opt_help"),
        checked_func = Meaning.on,
        callback = function() G_reader_settings:saveSetting(Meaning.KEY, not Meaning.on()) end,
    }
end

--- Dicionário e plugins › FloatDict: só para quem usa os dois juntos.
function Meaning.fdMenuItem(plugin)
    if not Meaning.floatdict(plugin.ui) then return end
    local function hold() return G_reader_settings:nilOrTrue(Meaning.KEY_HOLD) end
    local function save() return G_reader_settings:isTrue(Meaning.KEY_SAVE) end
    return {
        text = "FloatDict",
        sub_item_table = {
            {
                text = tr("fd_opt_save"),
                help_text = tr("fd_opt_save_help"),
                enabled_func = Meaning.on,
                checked_func = save,
                callback = function() G_reader_settings:saveSetting(Meaning.KEY_SAVE, not save()) end,
            },
            {
                text = tr("fd_opt_hold"),
                help_text = tr("fd_opt_hold_help"),
                checked_func = hold,
                callback = function() G_reader_settings:saveSetting(Meaning.KEY_HOLD, not hold()) end,
            },
        },
    }
end

return Meaning
