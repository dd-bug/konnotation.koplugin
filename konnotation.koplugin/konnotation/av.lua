--[[--
Extras no Annotation Viewer (plugin de xblain), para qualquer preset.

  1. Cartões: a linha cinza começa com "tipo › rótulo" (ex.: "citação › melancolia").
  2. Cartões: o trecho aparece com o disfarce da categoria (sublinhado duplo, ondulado, barra...),
     na cor do destaque, como no livro.
  3. Busca: digitar um rótulo ou um tipo ("melancolia", "gatilho") acha esses destaques.
  4. Filtros e folha de detalhes: os estilos com os nomes dos tipos, e as cores com os rótulos.
  5. Notas com figurinha: a imagem no lugar do token (ver stickernote.lua).

Cada livro usa o preset dele (o escolhido pra ele, ou o padrão). Livros no Legacy ficam
como o Annotation Viewer já mostra (os nomes do KOReader).

Nada é gravado: é só o que aparece na tela. A opção "extras do Annotation Viewer" liga e
desliga na hora.

Segurança: só liga nas versões testadas; versão nova ou peça que sumiu: não liga e avisa
uma vez (com "Ligar mesmo assim"). Qualquer erro durante o uso: desliga até reiniciar
e avisa uma vez. O Annotation Viewer continua normal.

Annotation Viewer extras, driven by the active presets.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local logger = require("logger")
local UIManager = require("ui/uimanager")

local Draw = require("konnotation/draw")
local I18n = require("konnotation/i18n")
local Preset = require("konnotation/preset")

local tr = I18n.tr
local unpack = unpack or table.unpack
local TAG = "[konnotation]"

local AVX = {}

AVX.TESTED = { ["0.5.1"] = true, ["0.6"] = true }
local SET_NOTIFIED = "konnotation_av_notified"   -- aviso já mostrado (versão|motivo)
local SET_FORCE = "konnotation_av_force"         -- versão que a pessoa mandou ligar mesmo assim

local state = {
    on = false,        -- peças encontradas e ganchos postos
    failed = false,    -- deu erro: desligado até reiniciar
    plugin = nil,      -- a instância do KOnnotation Suite mais recente
    swapped = nil,     -- nomes originais das cores durante a folha de detalhes
    cur = nil,         -- desenho do cartão que está sendo montado
    presets = {},      -- [book_path] = preset (ou false = Legacy / sem preset)
}
AVX.state = state

--- Chamado pelo plugin a cada livro ou biblioteca aberta.
function AVX.setPlugin(p)
    state.plugin = p
    state.presets = {}
end

local function enabled()
    if not state.on or state.failed or not state.plugin then return false end
    local ok, v = pcall(state.plugin.setting, state.plugin, "konnotation_extra_av")
    return ok and v ~= false
end
AVX.enabled = enabled

-- Avisos ------------------------------------------------------------------------------------

local function notify(text, mark, force_version)
    local S = rawget(_G, "G_reader_settings")
    mark = mark .. "|" .. I18n.lang()
    if S and S:readSetting(SET_NOTIFIED) == mark then return end
    UIManager:nextTick(function()
        local ok = pcall(function()
            if force_version then
                local ConfirmBox = require("konnotation/notice").Ask
                UIManager:show(ConfirmBox:new{
                    text = text,
                    ok_text = tr("av_force"),
                    cancel_text = tr("av_ok"),
                    ok_callback = function()
                        if S then S:saveSetting(SET_FORCE, force_version) end
                        local InfoMessage = require("konnotation/notice").Info
                        UIManager:show(InfoMessage:new{ text = tr("av_restart") })
                    end,
                })
            else
                local InfoMessage = require("konnotation/notice").Info
                UIManager:show(InfoMessage:new{ text = text })
            end
        end)
        if ok and S then S:saveSetting(SET_NOTIFIED, mark) end
    end)
end

AVX.notify = function(...) return notify(...) end

local function fail(where, err)
    if state.failed then return end
    state.failed = true
    state.status = "error in " .. tostring(where) .. ": " .. tostring(err)
    logger.warn(TAG, "extras do Annotation Viewer desligados depois de um erro em", where, err)
    notify(tr("plugin_name") .. "\n\n" .. tr("av_error"), "erro")
end
AVX.fail = fail

-- Preset e rótulo de cada destaque ---------------------------------------------------------

--- Preset do livro de um destaque (false: Legacy ou não deu para saber).
function AVX.presetFor(note)
    local p = state.plugin
    if not p or not p.store then return false end
    local path = type(note) == "table" and note.book_path or ""
    local cached = state.presets[path]
    if cached ~= nil then return cached end
    local doc
    local ui = p.ui
    if ui and ui.document and ui.document.file == path then
        doc = ui.doc_settings
    elseif path ~= "" then
        local ok, DocSettings = pcall(require, "docsettings")
        if ok and DocSettings and DocSettings.open then
            local ok2, d = pcall(DocSettings.open, DocSettings, path)
            if ok2 then doc = d end
        end
    end
    local id = doc and doc:readSetting(p.store.KEY_BOOK or "konnotation_preset")
    local preset
    if id == (p.store.LEGACY_ID or "legacy") then
        preset = false
    elseif id == nil and type(note.datetime) == "string" and p.store.settings
            and note.datetime < (p.store.settings:readSetting(p.store.KEY_INSTALLED) or "") then
        -- Livro ainda não aberto com o plugin, com destaque de antes: vai ser Legacy.
        preset = false
    else
        preset = p.store:bookPreset(doc) or false
        if preset and preset.id == (p.store.LEGACY_ID or "legacy") then preset = false end
    end
    state.presets[path] = preset
    return preset
end

--- Tipo e rótulo de um destaque; nil quando não se aplica.
function AVX.resolve(note)
    if type(note) ~= "table" or note.bookmark then return nil end
    -- Enquanto o cartão é montado, note.drawer pode estar trocado (ver NoteItemWidget.init).
    local drawer = note.__kn_drawer or note.drawer
    if not drawer then return nil end
    local p = AVX.presetFor(note)
    if not p then return nil end
    local t, l = Preset.resolve(p, tostring(drawer):lower(), note.color and tostring(note.color):lower())
    return t, l, p
end

--- "melancolia", "citação" (o rótulo pode faltar: só o tipo).
function AVX.labelAndType(note)
    local t, l = AVX.resolve(note)
    if not t then return nil end
    local lang = I18n.lang()
    local kind = Preset.text(t.name, lang)
    local label = l and Preset.text(l.label, lang) or nil
    if label == "" then label = nil end
    return label, kind, t, l
end

local function colorOf(key)
    local hex = key and Blitbuffer.HIGHLIGHT_COLORS and Blitbuffer.HIGHLIGHT_COLORS[key]
    if hex then
        local ok, c = pcall(Blitbuffer.colorFromString, hex)
        if ok and c then return c end
    end
    local ok, c = pcall(Blitbuffer.colorFromName, key)
    return ok and c or Blitbuffer.COLOR_DARK_GRAY
end

AVX.colorOf = colorOf

-- Peças internas do Annotation Viewer ------------------------------------------------------

local function upvalue(fn, name)
    if type(fn) ~= "function" then return nil end
    for i = 1, 250 do
        local n, v = debug.getupvalue(fn, i)
        if not n then return nil end
        if n == name then return v, i end
    end
end

function AVX.findParts(AV)
    local p = {}
    p.buildInfoText, p.bit_index = upvalue(AV.editNote, "buildInfoText")
    p.NotesListWidget = upvalue(AV.showAllNotes, "NotesListWidget") or upvalue(AV.showNotesForBook, "NotesListWidget")
    p.AnnotationSheet = upvalue(AV.showNoteDetails, "AnnotationSheet")
    p.NoteItemWidget = upvalue(p.buildInfoText, "NoteItemWidget")
    local NLW, Sheet, NIW = p.NotesListWidget, p.AnnotationSheet, p.NoteItemWidget
    if type(NLW) == "table" then p.STYLE_NAMES = upvalue(NLW.getFilterChips, "STYLE_NAMES") end
    if type(Sheet) == "table" then p.HIGHLIGHT_STYLES = upvalue(Sheet.build, "HIGHLIGHT_STYLES") end
    if type(NIW) == "table" then p.UnderlineWidget = upvalue(NIW.init, "UnderlineWidget") end
    local missing = {}
    if type(p.buildInfoText) ~= "function" then missing[#missing + 1] = "buildInfoText" end
    if type(NLW) ~= "table" or type(NLW.applyFilter) ~= "function" then missing[#missing + 1] = "NotesListWidget" end
    if type(Sheet) ~= "table" or type(Sheet.build) ~= "function" then missing[#missing + 1] = "AnnotationSheet" end
    if type(NIW) ~= "table" or type(NIW.init) ~= "function" then missing[#missing + 1] = "NoteItemWidget" end
    if type(p.UnderlineWidget) ~= "table" or type(p.UnderlineWidget.paintTo) ~= "function" then missing[#missing + 1] = "UnderlineWidget" end
    if type(p.STYLE_NAMES) ~= "table" then missing[#missing + 1] = "STYLE_NAMES" end
    if type(p.HIGHLIGHT_STYLES) ~= "table" then missing[#missing + 1] = "HIGHLIGHT_STYLES" end
    return p, missing
end

-- Nomes dos estilos trocados pelos tipos de um preset, só durante fn.
local DRAWERS = { "lighten", "underscore", "strikeout", "invert" }
local function withTypeNames(preset, names_tbl, styles_tbl, fn, ...)
    local saved_names, saved_styles = {}, {}
    local saved_order
    if preset then
        local lang = I18n.lang()
        local by_drawer, tab_of = {}, {}
        for i, t in ipairs(Preset.enabledTypes(preset)) do
            by_drawer[t.drawer] = Preset.text(t.name, lang)
            tab_of[t.drawer] = i
        end
        -- Na ordem das abas do preset (citação, reação, marco, gatilho...)
        if styles_tbl then
            saved_order = {}
            for i, st in ipairs(styles_tbl) do saved_order[i] = st end
            table.sort(styles_tbl, function(a, b)
                local ta = type(a) == "table" and tab_of[a[1]] or 99
                local tb = type(b) == "table" and tab_of[b[1]] or 99
                return ta < tb
            end)
        end
        for _i, d in ipairs(DRAWERS) do
            if names_tbl and names_tbl[d] ~= nil and by_drawer[d] then
                saved_names[d] = names_tbl[d]
                names_tbl[d] = by_drawer[d]
            end
        end
        for _i, st in ipairs(styles_tbl or {}) do
            if type(st) == "table" and by_drawer[st[1]] then
                saved_styles[st] = st[2]
                st[2] = by_drawer[st[1]]
            end
        end
    end
    local res = { pcall(fn, ...) }
    for d, v in pairs(saved_names) do names_tbl[d] = v end
    for st, v in pairs(saved_styles) do st[2] = v end
    if saved_order then for i, st in ipairs(saved_order) do styles_tbl[i] = st end end
    if not res[1] then error(res[2], 0) end
    return unpack(res, 2)
end

--- Preset dos filtros: o do livro aberto (ou o padrão).
local function currentPreset()
    local p = state.plugin
    if not p or not p.store then return nil end
    local ok, pr = pcall(function() return p.store:bookPreset(p.ui and p.ui.doc_settings) end)
    if ok and pr and pr.id ~= (p.store.LEGACY_ID or "legacy") then return pr end
    return nil
end

AVX.currentPreset = currentPreset

function AVX.apply(AV, p)
    -- 1. Linha cinza dos cartões: "tipo › rótulo" na frente
    local orig_bit = p.buildInfoText
    local NIW = p.NoteItemWidget
    local function caseOf(s)
        if type(NIW.infoText) == "function" then
            local ok, r = pcall(NIW.infoText, s)
            if ok and type(r) == "string" then return r end
        end
        return s
    end
    -- A linha cinza pode estar desligada no Annotation Viewer: aí fica desligada.
    local getShowInfo = upvalue(orig_bit, "getShowInfo")
    local function knBuildInfoText(note, ...)
        local text = orig_bit(note, ...)
        if not enabled() or type(note) ~= "table" then return text end
        if type(getShowInfo) == "function" then
            local ok_s, shown = pcall(getShowInfo)
            if ok_s and not shown then return text end
        end
        local ok, res = pcall(function()
            local label, kind = AVX.labelAndType(note)
            if not kind then return text end
            local prefix = caseOf(label and (kind .. " › " .. label) or kind)
            if text == nil or text == "" then return prefix end
            local sep = text:find(" | ", 1, true) and " | " or " · "
            return prefix .. sep .. text
        end)
        if not ok then fail("linha dos cartões", res); return text end
        return res
    end
    debug.setupvalue(AV.editNote, p.bit_index, knBuildInfoText)

    -- 1b. O Annotation Viewer esconde a linha cinza de um cartão quando ela repete a do cartão
    -- de cima (mesma data, mesmo capítulo). Com o rótulo na frente, a linha aparece em todos os
    -- cartões do preset, como no Zen: cada cartão fica com uma "chave" só dele.
    -- Onde fica a comparação muda de uma versão pra outra (0.6: paginate; 0.5.1: calculatePages;
    -- 0.4: direto na função da lista): procura em todas as funções da lista.
    local holder, orig_key, key_index
    local NLWt = p.NotesListWidget
    local names = {}
    for k, fn in pairs(NLWt) do if type(fn) == "function" then names[#names + 1] = k end end
    table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
    for _i, k in ipairs(names) do
        local fn = NLWt[k]
        local ghs = upvalue(fn, "getHeaderSkips")
        local f, i = upvalue(ghs, "getNoteInfoKey")
        if type(f) ~= "function" then f, i = upvalue(fn, "getNoteInfoKey"); ghs = fn end
        if type(f) == "function" and i then holder, orig_key, key_index = ghs, f, i; break end
    end
    if not holder then logger.warn(TAG, "Annotation Viewer: não achei onde a linha repetida é escondida") end
    if holder then
        -- A mesma função é usada em vários lugares do Annotation Viewer; trocar aqui troca em todos.
        debug.setupvalue(holder, key_index, function(note, ...)
            local key = orig_key(note, ...)
            if not enabled() or type(note) ~= "table" then return key end
            local ok, _label, kind = pcall(AVX.labelAndType, note)
            if not ok or not kind then return key end
            return tostring(key) .. "|kn|" .. tostring(note)
        end)
    end

    -- 2. Disfarce da categoria no trecho do cartão
    local orig_init = NIW.init
    p.base_init = orig_init
    NIW.init = function(self, ...)
        if not enabled() or type(self) ~= "table" or type(self.note) ~= "table" then return orig_init(self, ...) end
        local ok, t = pcall(AVX.resolve, self.note)
        if not ok then fail("disfarce dos cartões", t); return orig_init(self, ...) end
        local mask = t and t.mask
        if not mask then return orig_init(self, ...) end
        local note = self.note
        local saved = note.drawer
        note.__kn_drawer = saved
        -- O "sublinhado" dele vira a nossa pintura, qualquer que seja o disfarce.
        note.drawer = "underscore"
        state.cur = { mask = mask, color = colorOf(note.color) }
        local res = { pcall(orig_init, self, ...) }
        note.drawer = saved
        note.__kn_drawer = nil
        state.cur = nil
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end
    local UW = p.UnderlineWidget
    local orig_uw_init, orig_uw_paint = UW.init, UW.paintTo
    UW.init = function(self, ...)
        local r = orig_uw_init and orig_uw_init(self, ...)
        self.kn = state.cur
        return r
    end
    UW.paintTo = function(self, bb, x, y)
        local kn = self.kn
        if not kn or not enabled() then return orig_uw_paint(self, bb, x, y) end
        local ok, err = pcall(function()
            local rect = { x = x, y = y, w = self.width, h = self.height }
            Draw.inList(bb, rect, kn.mask, kn.color,
                { margin_x = x, bar_gap = require("device").screen:scaleBySize(3) })
        end)
        if not ok then fail("disfarce dos cartões", err); return orig_uw_paint(self, bb, x, y) end
    end

    -- 3. Busca: rótulo e tipo também contam
    local NLW = p.NotesListWidget
    local plain_filter = NLW.applyFilter
    -- Filtro por categoria: a palavra guardada não conta como a categoria do sublinhado.
    local function orig_filter(self, ...)
        local af, moved = self and self.active_filter, {}
        if enabled() and af and af.cs and next(af.cs) then
            for _i, n in ipairs(self.notes_list or {}) do
                if type(n) == "table" and Preset.isWord(n.color) then moved[n] = n.drawer; n.drawer = "kn_word" end
            end
        end
        local res = { pcall(plain_filter, self, ...) }
        for n, d in pairs(moved) do n.drawer = d end
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end
    NLW.applyFilter = function(self, ...)
        local af = self and self.active_filter
        local q = af and af.search_any
        if not enabled() or type(q) ~= "string" or q == "" or type(self.notes_list) ~= "table" then
            return orig_filter(self, ...)
        end
        local changed = {}
        local ok, err = pcall(function()
            for _i, note in ipairs(self.notes_list) do
                if type(note) == "table" then
                    local label, kind = AVX.labelAndType(note)
                    if kind then
                        changed[note] = note.highlighted_text
                        note.highlighted_text = (note.highlighted_text or "") .. "\n" .. (label or "") .. " " .. kind
                    end
                end
            end
        end)
        local res = { pcall(orig_filter, self, ...) }
        for note, old in pairs(changed) do note.highlighted_text = old end
        if not ok then fail("busca", err) end
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end

    -- 4a. Filtros: estilos com os nomes dos tipos
    if type(NLW.getFilterChips) == "function" then
        local orig_chips = NLW.getFilterChips
        NLW.getFilterChips = function(...)
            if not enabled() then return orig_chips(...) end
            return withTypeNames(currentPreset(), p.STYLE_NAMES, nil, orig_chips, ...)
        end
    end

    -- 4a'. Tela de filtros: os estilos com os nomes dos tipos (as cores ficam com os nomes delas,
    -- porque o filtro vale pra todos os tipos)
    local FilterScreen = upvalue(NLW.showFilterScreen, "FilterScreen")
    if type(FilterScreen) == "table" and type(FilterScreen.build) == "function" then
        local orig_fbuild = FilterScreen.build
        FilterScreen.build = function(...)
            if not enabled() then return orig_fbuild(...) end
            return withTypeNames(currentPreset(), nil, p.HIGHLIGHT_STYLES, orig_fbuild, ...)
        end
    end

    -- 4b. Folha de detalhes: tipos e, nas cores, os rótulos do tipo do destaque
    local Sheet = p.AnnotationSheet
    local native_build = Sheet.build
    -- O trecho no alto da folha, com o disfarce da página. O destaque volta ao que era antes de a
    -- folha montar o resto (ela marca o estilo em uso).
    local quote_lines, quote_i = upvalue(native_build, "buildHighlightLines")
    local restore
    if type(quote_lines) == "function" then
        debug.setupvalue(native_build, quote_i, function(...)
            local res = { pcall(quote_lines, ...) }
            if restore then restore() end
            if not res[1] then error(res[2], 0) end
            return unpack(res, 2)
        end)
    end
    local function orig_build(self, ...)
        local note = type(self) == "table" and self.note
        if not enabled() or type(note) ~= "table" or type(quote_lines) ~= "function" then
            return native_build(self, ...)
        end
        local ok, t = pcall(AVX.resolve, note)
        if not ok or not t or not t.mask then return native_build(self, ...) end
        local saved = note.drawer
        restore = function() note.drawer, state.cur, restore = saved, nil, nil end
        note.drawer, state.cur = "underscore", { mask = t.mask, color = colorOf(note.color) }
        local res = { pcall(native_build, self, ...) }
        if restore then restore() end
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end
    -- A do próprio Annotations Viewer: é nela que a figurinha acha a peça que escreve a nota.
    local sheet_build = native_build
    Sheet.build = function(self, ...)
        if not enabled() or type(self) ~= "table" or type(self.note) ~= "table" then
            return orig_build(self, ...)
        end
        local RH = require("apps/reader/modules/readerhighlight")
        local saved = {}
        local preset
        local ok, err = pcall(function()
            local t, _l, pr = AVX.resolve(self.note)
            preset = pr
            if not t then return end
            local lang = I18n.lang()
            for _i, c in ipairs(RH.highlight_colors) do
                local key = c[2] and tostring(c[2]):lower()
                local _t2, l = Preset.resolve(pr, t.drawer, key)
                local label = l and Preset.text(l.label, lang)
                if label and label ~= "" then
                    saved[c] = c[1]
                    c[1] = label
                end
            end
        end)
        state.swapped = {}
        for c, name in pairs(saved) do state.swapped[tostring(c[2]):lower()] = name end
        local res = { pcall(withTypeNames, preset, nil, p.HIGHLIGHT_STYLES, orig_build, self, ...) }
        for c, name in pairs(saved) do c[1] = name end
        state.swapped = nil
        if not ok then fail("folha de detalhes", err) end
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end

    -- 5. Figurinhas: a imagem embaixo do texto da nota
    local ok_s, err_s = pcall(function() require("konnotation/stickernote").patchViewer(p, sheet_build, enabled) end)
    if not ok_s then logger.warn(TAG, "figurinhas no Annotation Viewer:", err_s) end
end

function AVX.patch(AV)
    if type(AV) ~= "table" or AV.__konnotation_patched then return end
    AV.__konnotation_patched = true
    local version = tostring(AV.version or "?")
    state.version = version
    local S = rawget(_G, "G_reader_settings")
    local forced = S and S:readSetting(SET_FORCE) == version
    if not AVX.TESTED[version] and not forced then
        notify(tr("plugin_name") .. "\n\n" .. tr("av_new_version", version), "versao-" .. version, version)
        state.status = "untested version"
        return
    end
    local parts, missing = AVX.findParts(AV)
    if #missing > 0 then
        logger.warn(TAG, "peças do Annotation Viewer não encontradas:", table.concat(missing, ", "))
        notify(tr("plugin_name") .. "\n\n" .. tr("av_changed", version), "pecas-" .. version)
        state.status = "missing: " .. table.concat(missing, ", ")
        return
    end
    local ok, err = pcall(AVX.apply, AV, parts)
    if not ok then fail("ao ligar", err); state.status = "error: " .. tostring(err); return end
    state.on = true
    state.status = "on"
    logger.info(TAG, "extras ligados no Annotation Viewer", version)
end

--- Pega o Annotation Viewer quando o KOReader cria o plugin. Chamado uma vez.
function AVX.install()
    if AVX.installed then return end
    AVX.installed = true
    local ok_pl, PluginLoader = pcall(require, "pluginloader")
    if not ok_pl or type(PluginLoader) ~= "table" or type(PluginLoader.createPluginInstance) ~= "function" then return end
    local orig_create = PluginLoader.createPluginInstance
    PluginLoader.createPluginInstance = function(self, plugin, attr)
        -- Primeiro o KOReader cria o plugin; depois os extras.
        local res = { orig_create(self, plugin, attr) }
        if type(plugin) == "table" and not plugin.__konnotation_patched
                and type(plugin.showNoteDetails) == "function" and type(plugin.editNote) == "function"
                and (plugin.name == "allnotesviewer" or tostring(plugin.name or ""):find("annotation")) then
            local ok, err = pcall(AVX.patch, plugin)
            if not ok then fail("ao procurar o Annotation Viewer", err) end
        end
        return unpack(res)
    end
end

return AVX
