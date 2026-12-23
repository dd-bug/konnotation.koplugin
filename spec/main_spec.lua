-- Testa o main.lua com um KOReader de mentira: só o suficiente para os fluxos do painel.
package.path = "konnotation.koplugin/?.lua;" .. package.path

local function class()
    local C = {}
    C.__index = C
    function C:extend(o) o = o or {}; o.__index = o; return setmetatable(o, self) end
    function C:new(o) o = o or {}; setmetatable(o, self); if o.init then o:init() end; return o end
    return C
end

local shown, closed, ticks = {}, {}, {}
local settings_store = {}

local function stub_modules()
    _G.G_reader_settings = {
        readSetting = function(_s, k) return settings_store[k] end,
        saveSetting = function(_s, k, v) settings_store[k] = v end,
        delSetting = function(_s, k) settings_store[k] = nil end,
    }
    local function mod(name, v) package.loaded[name] = v end
    mod("ffi/blitbuffer", { HIGHLIGHT_COLORS = { red = "#FF0000" } })
    local BD = class(); mod("ui/widget/buttondialog", BD)
    local CB = class(); mod("ui/widget/confirmbox", CB)
    mod("datastorage", { getDataDir = function() return "/nao/existe" end })
    mod("ui/event", { new = function(_s, name, ...) return { name = name, args = { ... } } end })
    local IW = class(); function IW:free() end
    IW.init = function(self) self.file = "resources/icons/icon-not-found.svg" end
    mod("ui/widget/iconwidget", IW)
    mod("ui/widget/textwidget", class())
    mod("ui/renderimage", {})
    mod("konnotation/stickerimage", {})
    mod("konnotation/uifont", {})
    mod("ui/widget/infomessage", class())
    local ID = class()
    function ID:init() self.title_key = self.title end
    function ID:getInputText() return self.input_text or self.input end
    function ID:onShowKeyboard() end
    mod("ui/widget/inputdialog", ID)
    local RH = class()
    RH.highlight_colors = { { "Red", "red" }, { "Olive", "olive" }, { "Ciano", "cyan" }, { "Gray", "gray" } }
    RH.onShowHighlightMenu = function(this) this.menu_shown = true; return "menu" end
    RH.showHighlightNoteOrDialog = function(this, i) this.native_dialog = i end
    mod("apps/reader/modules/readerhighlight", RH)
    mod("ui/uimanager", {
        show = function(_s, w) shown[#shown + 1] = w end,
        close = function(_s, w) closed[#closed + 1] = w end,
        setDirty = function() end,
        nextTick = function(_s, f) ticks[#ticks + 1] = f end,
        scheduleIn = function() end,
        unschedule = function() end,
    })
    mod("ui/widget/container/widgetcontainer", class())
    local lfs = {
        attributes = function(p)
            if os.execute('test -d "' .. p .. '"') == 0 then return "directory" end
            if os.execute('test -f "' .. p .. '"') == 0 then return "file" end
        end,
        dir = function(p)
            local h = io.popen('ls "' .. p .. '"')
            local names = {}
            for l in h:lines() do names[#names + 1] = l end
            h:close()
            local i = 0
            return function() i = i + 1; return names[i] end
        end,
    }
    mod("libs/libkoreader-lfs", lfs)
    mod("logger", { warn = function(...) _G.__warned = { ... } end, info = function() end, dbg = function() end })
    mod("util", { makePath = function() end })
    mod("ffi/util", { template = function(s, ...) return s end })
    mod("rapidjson", require("dkjson"))
    mod("gettext", setmetatable({ current_lang = "pt" }, { __call = function(_s, x) return x end }))

    -- Painel e aviso de mentira: guardam o que receberam.
    local Panel = class()
    function Panel:init() self.dimen = {} end
    function Panel:close() self.closed = true end
    function Panel:dismiss() if self.on_dismiss then self.on_dismiss() end; self.closed = true end
    mod("konnotation/panel", Panel)
    local Undo = class()
    mod("konnotation/undo", Undo)
    mod("device", { screen = { scaleBySize = function(_s, x) return x end, getWidth = function() return 1000 end } })
    -- Desenho de mentira: anota o que pediram para desenhar.
    _G.__drawn = {}
    mod("konnotation/draw", {
        NATIVE = { highlighter = "lighten", underline = "underscore", strike = "strikeout", invert = "invert" },
        line = function(_bb, rect, mask, _c, orig, ctx)
            table.insert(_G.__drawn, { what = "line", mask = mask, rect = rect, ctx = ctx })
            if mask == "highlighter" then orig("lighten") end
        end,
        marginBox = function(rect, margin, _ctx, has_bar)
            return { x = 0, y = rect.y, w = 10, h = 10, widget = { paintTo = function()
                table.insert(_G.__drawn, { what = "margin", margin = margin, bar = has_bar, rect = rect })
            end } }
        end,
        neededMargin = function() return 40 end,
        freeCache = function() end,
        segments = function(rect) return { { x1 = rect.x, x2 = rect.x + rect.w, stack = 1 } } end,
    })
end

local function fake_highlight()
    local anns = {}
    local h = {
        ui = {},
        view = { highlight = {} },
        _highlight_buttons = {
            ["02_highlight"] = function(this) return { text = "Highlight", callback = function() this.native_saved = true end } end,
        },
    }
    h.ui.annotation = {
        annotations = anns,
        addItem = function(_s, item) anns[#anns + 1] = item; return #anns end,
    }
    h.ui.handleEvent = function(_s, ev) h.last_event = ev end
    h.ui.highlight = h
    h.getHighlightColorList = function() return { { "Red", "red" }, { "Olive", "olive" }, { "Gray", "gray" } } end
    h.selected_text = { pos0 = 1, pos1 = 2, text = "trecho" }
    h.saveHighlight = function(this)
        local st = this.selected_text
        anns[#anns + 1] = { pos0 = st.pos0, pos1 = st.pos1, text = st.text, drawer = st.drawer, color = st.color,
            datetime = "2099-01-01 00:00:00" }
        return #anns
    end
    h.clear = function(this) this.selected_text = nil; this.hold_pos = nil end
    h.applyHighlightChanges = function(this, item) this.applied = item end
    h.deleteHighlight = function(_this, i) table.remove(anns, i) end
    h.lookupDict = function(this) this.dict = this.selected_text and this.selected_text.text end
    h.onClose = function() end
    h.translate = function() end
    h.onHighlightSearch = function() end
    h.lookupWikipedia = function(this) this.wiki = this.selected_text and this.selected_text.text end
    h.editNote = function(this, i, is_new) this.note_opened = { i, is_new } end
    h.showHighlightDialog = function(this, i) this.full_dialog = i end
    h.getHighlightVisibleBoxes = function() return { { x = 0, y = 10, w = 10, h = 10 } } end
    h.writePdfAnnotation = function() end
    h.ui.bookmark = { getBookmarkType = function(a) return a.note and "note" or "highlight" end }
    return h, anns
end

describe("main.lua", function()
    local KOnnotation, plugin, h, anns, doc

    setup(function()
        stub_modules()
        KOnnotation = dofile("konnotation.koplugin/main.lua")
    end)

    before_each(function()
        for k in pairs(settings_store) do settings_store[k] = nil end
        shown, closed, ticks = {}, {}, {}
        h, anns = fake_highlight()
        local doc_store = {}
        doc = {
            readSetting = function(_s, k) return doc_store[k] end,
            saveSetting = function(_s, k, v) doc_store[k] = v end,
            delSetting = function(_s, k) doc_store[k] = nil end,
        }
        local menu_registered
        local ui = { highlight = h, annotation = h.ui.annotation, bookmark = h.ui.bookmark, doc_settings = doc, document = {},
            menu = { registerToMainMenu = function(_s, p) menu_registered = p end } }
        h.ui = setmetatable({ handleEvent = h.ui.handleEvent }, { __index = ui })
        plugin = KOnnotation:new{ ui = ui, path = "konnotation.koplugin" }
        assert.are.equal(plugin, menu_registered)
        -- Os testes usam um preset só deles: os do plugin podem mudar.
        plugin.store.presets["preset-teste"] = assert(plugin.store:loadFile("spec/fixtures/preset-teste.json"))
        settings_store.konnotation_default_preset = "preset-teste"
    end)

    it("registra o marrom e o rosa", function()
        local Blitbuffer = require("ffi/blitbuffer")
        assert.are.equal("#DEC1A3", Blitbuffer.HIGHLIGHT_COLORS.kn_brown)
        assert.are.equal("#FFA1D9", Blitbuffer.HIGHLIGHT_COLORS.olive)
        local RH = require("apps/reader/modules/readerhighlight")
        assert.are.equal("kn_brown", RH.highlight_colors[#RH.highlight_colors][2])
    end)

    it("o ciano do KOReader se chama Turquesa", function()
        local RH = require("apps/reader/modules/readerhighlight")
        local I18n = require("konnotation/i18n")
        local names = {}
        for _i, e in ipairs(RH.highlight_colors) do names[e[2]] = e[1] end
        assert.are.equal(I18n.tr("color_cyan"), names.cyan)
        assert.are.equal(I18n.tr("color_olive"), names.olive)
        plugin:setLanguage("pt")
        for _i, e in ipairs(RH.highlight_colors) do names[e[2]] = e[1] end
        assert.are.equal("Turquesa", names.cyan)
        plugin:setLanguage("auto")
        I18n.setLang(nil)
    end)

    it("usa os tons suaves nas cores do KOReader", function()
        local Blitbuffer = require("ffi/blitbuffer")
        assert.are.equal("#FF7A7A", Blitbuffer.HIGHLIGHT_COLORS.red)
        assert.are.equal("#C59CFF", Blitbuffer.HIGHLIGHT_COLORS.purple)
        assert.are.equal("#00FFEE", Blitbuffer.HIGHLIGHT_COLORS.cyan)
        assert.is_nil(Blitbuffer.HIGHLIGHT_COLORS.gray)
    end)

    it("idioma do plugin: automático segue o KOReader; pt vale só pro plugin", function()
        local I18n = require("konnotation/i18n")
        assert.are.equal("auto", plugin:setting("konnotation_lang"))
        plugin:setLanguage("pt")
        assert.are.equal("pt", I18n.lang())
        assert.are.equal("Idioma do plugin", I18n.tr("lang"))
        plugin:setLanguage("en")
        assert.are.equal("Plugin language", I18n.tr("lang"))
        plugin:setLanguage("auto")
        assert.are.equal("auto", settings_store.konnotation_lang)
        I18n.setLang(nil)
    end)

    it("carrega os presets do plugin", function()
        assert.is_truthy(plugin.store:get("ks-special"))
        settings_store.konnotation_default_preset = nil
        assert.are.equal("vanilla-plus", plugin.store:defaultId()) -- de quem não quis configurar
        assert.are.equal(0, #plugin.store.errors)
    end)

    -- Selecionar texto abre o menu do KOReader; o botão Destacar abre o painel.
    local function open()
        local btn = h._highlight_buttons["02_highlight"](h, nil)
        btn.callback()
        return shown[#shown]
    end

    it("selecionar texto mostra o menu do KOReader", function()
        assert.are.equal("menu", h:onShowHighlightMenu())
        assert.is_true(h.menu_shown)
        assert.are.equal(0, #shown)
    end)

    it("tocar fora sempre salva com a última (a opção de cancelar saiu do menu)", function()
        settings_store.konnotation_outside = "cancel" -- valor antigo, de uma versão anterior
        settings_store.konnotation_last = { slot = 1, color = "red" }
        open():dismiss()
        assert.are.equal(1, #anns)
        settings_store.konnotation_outside = nil
    end)

    it("o mesmo trecho, com o mesmo estilo e cor, não vira dois destaques", function()
        settings_store.konnotation_last = { slot = 1, color = "red" }
        open():dismiss()
        h.selected_text = { pos0 = 1, pos1 = 2, text = "trecho" }
        open():dismiss()
        assert.are.equal(1, #anns)
    end)

    it("Destacar abre o painel já salvo com a última combinação (padrão)", function()
        local panel = open()
        assert.is_nil(h.native_saved)
        assert.are.equal("preset-teste", panel.preset.id)
        assert.are.equal("mark", panel.form)
        assert.are.equal(1, #anns)
        assert.is_truthy(panel.choice)
        assert.are.equal("note", panel.note_button.id)
        local ids = {}
        for _i, b in ipairs(panel.more) do ids[#ids + 1] = b.id end
        assert.are.same({ "adjust" }, ids) -- sem botões extras do KOReader, "Outros" some
        -- Apagar virou a lixeira no canto da linha das categorias.
        assert.is_truthy(panel.trash_icon)
    end)

    it("tocar numa pílula salva; tocar de novo ajusta o mesmo destaque", function()
        local panel = open()
        panel.on_choose(2, "red")
        assert.are.equal(1, #anns)
        assert.are.equal("underscore", anns[1].drawer)
        assert.are.equal("red", anns[1].color)
        panel.on_choose(1, "olive")
        assert.are.equal(1, #anns)
        assert.are.equal("lighten", anns[1].drawer)
        assert.are.same({ slot = 1, color = "olive" }, settings_store.konnotation_last)
    end)

    it("tocar na cor já marcada tira o destaque; tocar fora depois não salva nada", function()
        local panel = open()
        assert.are.equal(1, #anns)
        panel.choice = nil
        panel.on_unchoose()
        assert.are.equal(0, #anns)
        panel:dismiss()
        assert.are.equal(0, #anns)
    end)

    it("depois de tirar a cor, tocar noutra cor destaca de novo", function()
        local panel = open()
        panel.choice = nil
        panel.on_unchoose()
        panel.on_choose(2, "red")
        assert.are.equal(1, #anns)
        assert.are.equal("red", anns[1].color)
    end)

    it("tocar fora salva com a combinação marcada", function()
        settings_store.konnotation_last = { slot = 3, color = "red" }
        local panel = open()
        assert.are.same({ slot = 3, color = "red" }, panel.choice)
        panel:dismiss()
        assert.are.equal(1, #anns)
        assert.are.equal("strikeout", anns[1].drawer)
    end)

    it("a lixeira do painel de marcação tira o destaque novo, sem aviso de desfazer", function()
        local panel = open()
        assert.are.equal(1, #anns)
        local before = #shown
        panel.on_button("trash")
        assert.are.equal(0, #anns)
        assert.is_nil(h.selected_text)
        assert.are.equal(before, #shown)
    end)

    it("Escrever nota abre a janela de nota do plugin; Salvar grava a nota", function()
        open().on_button("note")
        assert.are.equal(1, #anns)
        ticks[#ticks]()
        local d = shown[#shown]
        assert.are.equal(require("konnotation/i18n").tr("note_title"), d.title_key)
        d.input_text = "uma nota"
        d.buttons[2][2].callback()
        assert.are.equal("uma nota", anns[1].note)
    end)

    it("o botão Nota do menu de seleção marca com a última e abre a nota; Cancelar apaga", function()
        settings_store.konnotation_last = { slot = 2, color = "red" }
        h:addNote()
        assert.are.equal(1, #anns)
        assert.are.equal("underscore", anns[1].drawer)
        ticks[#ticks]()
        shown[#shown].buttons[2][1].callback()
        assert.are.equal(0, #anns)
    end)

    it("destaque com nota abre na forma consultar; sem nota, na forma marcar", function()
        anns[1] = { drawer = "invert", color = "red", text = "x", note = "minha nota" }
        anns[2] = { drawer = "lighten", color = "red", text = "y" }
        h:showHighlightNoteOrDialog(1)
        local panel = shown[#shown]
        assert.are.equal("view", panel.form)
        assert.are.same({ slot = 4, color = "red" }, panel.choice)
        assert.are.equal("minha nota", panel.note)
        h:showHighlightNoteOrDialog(2)
        assert.are.equal("mark", shown[#shown].form)
    end)

    it("toque num destaque: trocar muda na hora; Apagar apaga e desfazer devolve", function()
        anns[1] = { drawer = "invert", color = "red", text = "x", note = "minha nota" }
        h:showHighlightNoteOrDialog(1)
        local panel = shown[#shown]
        -- Consulta: "Apagar" no "▸ Mais" e sem lixeira na linha de cima.
        local ids = {}
        for _i, b in ipairs(panel.more) do ids[#ids + 1] = b.id end
        assert.are.same({ "adjust", "trash" }, ids)
        assert.is_nil(panel.trash_icon)
        panel.on_choose(2, "olive")
        assert.are.equal("underscore", anns[1].drawer)
        local item = anns[1]
        panel.on_button("trash")
        assert.are.equal(0, #anns)
        local undo = shown[#shown]
        undo.on_undo()
        assert.are.equal(item, anns[1])
        assert.are.equal(1, h.last_event.args[1].nb_notes_added)
    end)

    it("Outros mostra só os botões do KOReader que o painel não tem", function()
        anns[1] = { drawer = "lighten", color = "red", text = "x" }
        h._highlight_buttons = {
            ["02_highlight"] = function() return { text = "Destacar" } end,
            ["03_copy"] = function(this) return { text = "Copiar", got = this.selected_text.text } end,
            ["06_dictionary"] = function() return { text = "Dicionário" } end,
            ["09_view_html"] = function() return { text = "HTML", show_in_highlight_dialog_func = function() return false end } end,
        }
        h:showHighlightNoteOrDialog(1)
        shown[#shown].on_button("others")
        ticks[#ticks]()
        local d = shown[#shown]
        assert.are.equal(1, #d.buttons)
        assert.are.equal("Copiar", d.buttons[1][1].text)
        assert.are.equal("x", d.buttons[1][1].got)
        assert.are.equal(d, h.highlight_dialog)
        assert.is_nil(h.full_dialog)
        h._highlight_buttons = nil
    end)

    it("livro com destaques antigos vira Legacy", function()
        settings_store.konnotation_installed_at = "2026-01-01 00:00:00"
        anns[1] = { drawer = "lighten", color = "red", datetime = "2020-01-01 00:00:00" }
        plugin:onReaderReady()
        assert.are.equal("legacy", doc:readSetting("konnotation_preset"))
        h:showHighlightNoteOrDialog(1)
        assert.is_true(shown[#shown].preset.legacy)
    end)

    describe("disfarces", function()
        local view, calls
        before_each(function()
            calls = {}
            _G.__drawn = {}
            view = { highlight = { visible_boxes = {} }, ui = { rolling = true },
                document = { getPageMargins = function() return { left = 40 } end } }
            view.drawHighlightRect = function(_v, _bb, _x, _y, rect, drawer)
                calls[#calls + 1] = { rect = rect, drawer = drawer }
            end
            -- Igual ao KOReader: cada linha entra em visible_boxes antes de ser desenhada.
            view.drawSavedHighlight = function(v, bb, x, y)
                for _i, hb in ipairs(v._fake_boxes) do
                    table.insert(v.highlight.visible_boxes, hb)
                    v:drawHighlightRect(bb, x, y, hb.rect, hb.drawer, "red", false)
                end
            end
            plugin:hookView(view)
            -- Os disfarces deste teste (os do preset podem mudar).
            local test_masks = { lighten = "highlighter", strikeout = "sidebar", invert = "double" }
            for _i, t in ipairs(plugin.store:get("preset-teste").types) do t.mask = test_masks[t.drawer] or t.mask end
        end)

        local function box(index, y, drawer) return { index = index, drawer = drawer, rect = { x = 50, y = y, w = 100, h = 20 } } end

        it("gatilho vira barra com ⚠ uma vez só, marco vira sublinhado duplo com ★", function()
            view._fake_boxes = { box(1, 0, "strikeout"), box(1, 20, "strikeout"), box(2, 60, "invert") }
            view:drawSavedHighlight({}, 0, 0)
            local lines, margins = {}, {}
            for _i, d in ipairs(_G.__drawn) do
                if d.what == "line" then lines[#lines + 1] = d else margins[#margins + 1] = d end
            end
            assert.are.equal("sidebar", lines[1].mask)
            assert.are.equal(40, lines[1].ctx.margin_x)
            assert.is_nil(lines[1].ctx.prev_bottom)
            assert.are.equal(20, lines[2].ctx.prev_bottom)
            assert.are.equal("double", lines[3].mask)
            assert.are.equal(2, #margins)
            assert.are.equal("warning", margins[1].margin.icon)
            assert.is_true(margins[1].bar)
            assert.are.equal("star", margins[2].margin.icon)
            assert.is_nil(view._kn_ctx)
        end)

        it("dois símbolos na mesma linha: fica o do destaque marcado primeiro", function()
            anns[1] = { drawer = "strikeout", datetime = "2026-05-02 10:00:00" }
            anns[2] = { drawer = "strikeout", datetime = "2026-05-01 10:00:00" }
            view._fake_boxes = { box(1, 0, "strikeout"), box(2, 0, "strikeout") }
            view:drawSavedHighlight({}, 0, 0)
            local margins = {}
            for _i, d in ipairs(_G.__drawn) do if d.what == "margin" then margins[#margins + 1] = d end end
            assert.are.equal(1, #margins)
            assert.are.equal(view._fake_boxes[2].rect, margins[1].rect)
        end)

        it("margem 'Nunca' não desenha símbolo", function()
            settings_store.konnotation_margin_space = "never"
            view._fake_boxes = { box(1, 0, "strikeout") }
            view:drawSavedHighlight({}, 0, 0)
            for _i, d in ipairs(_G.__drawn) do assert.are_not.equal("margin", d.what) end
        end)

        it("citação continua com o desenho do KOReader", function()
            view._fake_boxes = { box(1, 0, "lighten") }
            view:drawSavedHighlight({}, 0, 0)
            assert.are.equal("lighten", calls[1].drawer)
        end)

        it("seleção (fora dos destaques guardados) não é disfarçada", function()
            view:drawHighlightRect({}, 0, 0, { x = 0, y = 0, w = 1, h = 1 }, "strikeout")
            assert.are.equal(0, #_G.__drawn)
            assert.are.equal("strikeout", calls[1].drawer)
        end)

        it("livro Legacy fica como o KOReader desenha", function()
            doc:saveSetting("konnotation_preset", "legacy")
            view._fake_boxes = { box(1, 0, "strikeout") }
            view:drawSavedHighlight({}, 0, 0)
            assert.are.equal(0, #_G.__drawn)
            assert.are.equal("strikeout", calls[1].drawer)
        end)
    end)

    it("Concluir a configuração rápida grava as escolhas da margem, inclusive as desligadas", function()
        plugin:finishSetup(nil, { margin_space = "never", extra_av = true, sticker_fit = false, sticker_side = "left" })
        assert.are.equal("never", settings_store.konnotation_margin_space)
        assert.is_false(settings_store.konnotation_sticker_fit)
        assert.are.equal("left", settings_store.konnotation_sticker_margin_all)
        plugin:finishSetup(nil, { margin_space = "auto", extra_av = true, sticker_fit = true, sticker_side = "ask" })
        assert.is_nil(settings_store.konnotation_sticker_fit)
        assert.is_nil(settings_store.konnotation_sticker_margin_all)
    end)

    it("menu monta sem erro", function()
        local items = plugin:menuItems()
        assert.is_true(#items >= 4)
        local sub = items[1].sub_item_table_func()
        assert.is_true(#sub >= 2)
        -- Todo item tem lugar na aba, e todo submenu abre.
        local n = 0
        for _k, it in pairs(plugin:keyedItems()) do
            n = n + 1
            assert.is_truthy(it.text or it.text_func())
        end
        assert.are.equal(#items, n)
    end)
end)
