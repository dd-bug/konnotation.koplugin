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
local later, top = {}, nil
local settings_store = {}

local function stub_modules()
    _G.G_reader_settings = {
        readSetting = function(_s, k) return settings_store[k] end,
        nilOrTrue = function(_s, k) return settings_store[k] ~= false end,
        isTrue = function(_s, k) return settings_store[k] == true end,
        saveSetting = function(_s, k, v) settings_store[k] = v end,
        delSetting = function(_s, k) settings_store[k] = nil end,
    }
    local function mod(name, v) package.loaded[name] = v end
    mod("ffi/blitbuffer", { HIGHLIGHT_COLORS = { red = "#FF3300" } })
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
    mod("ui/font", { getFace = function(_s, name) return { name = name } end, fallbacks = {} })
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
        scheduleIn = function(_s, _t, f) later[#later + 1] = f end,
        getTopmostVisibleWidget = function() return top end,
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
    mod("util", {
        makePath = function() end,
        cleanupSelectedText = function(t) return t end,
        tableDeepCopy = function(t)
            local o = {}
            for k, v in pairs(t) do o[k] = v end
            return o
        end,
    })
    mod("ffi/util", { template = function(s, ...) return s end })
    mod("rapidjson", require("dkjson"))
    mod("gettext", setmetatable({ current_lang = "pt" }, { __call = function(_s, x) return x end }))

    -- Painel e aviso de mentira: guardam o que receberam.
    local Panel = class()
    function Panel:init() self.dimen = {} end
    function Panel:close() self.closed = true end
    function Panel:dismiss() if self.on_dismiss then self.on_dismiss() end; self.closed = true end
    -- Quantos botões cabem fora de "Outros" (nil: todos).
    function Panel.fitMore(texts) return math.min(#texts, Panel.room or #texts) end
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
        heightNow = function() end,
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
    h.onHoldRelease = function(this) this.released = (this.released or 0) + 1 end
    h.lookupDict = function(this) this.dict = this.selected_text and this.selected_text.text end
    h.onClose = function() end
    h.translate = function() end
    h.onHighlightSearch = function() end
    h.lookupWikipedia = function(this) this.wiki = this.selected_text and this.selected_text.text end
    h.editNote = function(this, i, is_new) this.note_opened = { i, is_new } end
    h.showHighlightDialog = function(this, i) this.full_dialog = i end
    h.getHighlightVisibleBoxes = function() return { { x = 0, y = 10, w = 10, h = 10 } } end
    h.writePdfAnnotation = function() end
    h.ui.bookmark = {} -- sem getBookmarkType, como no KOReader novo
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
        local ui = { handleEvent = h.ui.handleEvent, highlight = h, annotation = h.ui.annotation, bookmark = h.ui.bookmark, doc_settings = doc, document = {},
            menu = { registerToMainMenu = function(_s, p) menu_registered = p end } }
        h.ui = setmetatable({ handleEvent = h.ui.handleEvent }, { __index = ui })
        plugin = KOnnotation:new{ ui = ui, path = "konnotation.koplugin" }
        assert.are.equal(plugin, menu_registered)
        -- Os testes usam um preset só deles: os do plugin podem mudar.
        plugin.store.presets["preset-teste"] = assert(plugin.store:loadFile("spec/fixtures/preset-teste.json"))
        settings_store.konnotation_default_preset = "preset-teste"
    end)

    it("o guia de novidades aparece uma vez, só para quem já usava o plugin", function()
        local News, made = package.loaded["konnotation/news"], {}
        package.loaded["konnotation/news"] = { new = function(_s, o) made[#made + 1] = o; return o end }
        plugin.showWindow = function() end
        local lfs = require("libs/libkoreader-lfs")
        local attributes, folder = lfs.attributes, "directory"
        lfs.attributes = function(path, what)
            if path == "/nao/existe/konnotation" then return folder end
            return attributes(path, what)
        end
        -- Quem instala agora vê só a configuração rápida, e o guia não aparece depois dela.
        settings_store.konnotation_setup_done, settings_store.konnotation_news_seen = nil, nil
        assert.is_false(plugin:newsPending())
        settings_store.konnotation_setup_done = true
        assert.is_false(plugin:newsPending())
        -- Apagou a pasta para começar do zero: também não.
        settings_store.konnotation_news_seen, folder = nil, nil
        assert.is_false(plugin:newsPending())
        folder = "directory"
        -- Quem já usava: uma vez.
        settings_store.konnotation_news_seen = nil
        assert.is_true(plugin:newsPending())
        plugin:showNews()
        plugin:showNews()
        assert.are.equal(1, #made)
        plugin:showNews(true) -- pelo menu, quantas vezes quiser
        assert.are.equal(2, #made)
        assert.is_false(made[1].brief) -- quem nunca viu: o guia inteiro
        -- Quem já viu o guia da 0.10.0: uma tela só, com o que mudou, e uma vez.
        settings_store.konnotation_news_seen = 1
        plugin:showNews()
        plugin:showNews()
        assert.are.equal(3, #made)
        assert.is_true(made[3].brief)
        package.loaded["konnotation/news"], plugin.showWindow = News, nil
        lfs.attributes = attributes
    end)

    it("lê a figurinha de cada nota uma vez só, e percebe quando a nota ou os pacotes mudam", function()
        local Stickers = require("konnotation/stickers")
        local parse, scan, reads = Stickers.parse, Stickers.scan, 0
        local packs = { Stickers.build("reactions", { { file = "panic.png" }, { file = "fury.png" } }, nil, function() end) }
        Stickers.scan = function() return packs, {} end
        Stickers.parse = function(...) reads = reads + 1; return parse(...) end
        local note, plain = "Lorem ipsum [figurinha: reactions/panic]", "[1] Lorem ipsum"
        for _i = 1, 5 do
            assert.are.equal("panic", plugin:stickerOf(note).name)
            assert.is_truthy(plugin:stickerOf(note).item)
            assert.is_nil(plugin:stickerOf(plain))
        end
        assert.are.equal(2, reads)
        assert.are.equal("fury", plugin:stickerOf("Lorem ipsum [figurinha: reactions/fury]").name) -- trocou a figurinha
        assert.is_nil(plugin:stickerOf("Lorem ipsum")) -- apagou
        packs = {}
        plugin:stickerPacks(true) -- o pacote sumiu: a nota continua a mesma, a imagem não
        assert.are.equal("panic", plugin:stickerOf(note).name)
        assert.is_nil(plugin:stickerOf(note).item)
        Stickers.parse, Stickers.scan = parse, scan
    end)

    it("registra o marrom e o rosa", function()
        local Blitbuffer = require("ffi/blitbuffer")
        assert.are.equal("#DEC1A3", Blitbuffer.HIGHLIGHT_COLORS.kn_brown)
        assert.are.equal("#FFA1D9", Blitbuffer.HIGHLIGHT_COLORS.olive)
        local RH = require("apps/reader/modules/readerhighlight")
        assert.are.equal("kn_brown", RH.highlight_colors[#RH.highlight_colors][2])
    end)

    it("quando o KOReader rearruma o livro por partes, os destaques são medidos de novo, uma vez por parte", function()
        local n = 0
        plugin.ui.view = { resetHighlightBoxesCache = function() n = n + 1 end }
        plugin.ui.rolling = {}
        plugin:onPageUpdate()
        assert.are.equal(0, n) -- virar a página não mede nada de novo
        plugin:onDocumentPartiallyRerendered()
        plugin.ui.rolling.nb_partial_rerenderings = 1
        plugin:onPageUpdate()
        plugin:onPageUpdate()
        assert.are.equal(2, n)
        plugin.ui.rolling.nb_partial_rerenderings = 2
        plugin:onPosUpdate()
        assert.are.equal(3, n)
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

    describe("ao selecionar, sem o menu:", function()
        after_each(function() settings_store.konnotation_on_select = nil end)

        local function direct(pos, text)
            settings_store.konnotation_on_select = "panel"
            h.view.highlight.temp = {}
            if pos then h.selected_text = { pos0 = pos, pos1 = pos + 1, text = text or "texto" } end
            h:onShowHighlightMenu()
            return shown[#shown]
        end

        it("o painel abre na última categoria, e só marca ao tocar num rótulo", function()
            settings_store.konnotation_last = { slot = 2, color = "red" }
            local panel = direct()
            assert.is_nil(h.menu_shown)
            assert.are.equal("mark", panel.form)
            assert.are.equal(2, panel.tab)
            assert.is_nil(panel.choice)
            assert.are.equal(0, #anns)
            panel.on_choose(1, "red")
            assert.are.equal(1, #anns)
            assert.are.equal("lighten", anns[1].drawer)
            panel:dismiss()
            assert.are.equal(1, #anns)
        end)

        it("desistir: tocar fora sem escolher não marca; a lixeira desfaz sem aviso", function()
            direct():dismiss()
            assert.are.equal(0, #anns)
            local panel = direct(5)
            panel.on_choose(1, "red")
            local n = #shown
            panel.on_button("trash")
            assert.are.equal(0, #anns)
            assert.are.equal(n, #shown)
        end)

        it("Escrever nota sem escolher antes marca com a última combinação", function()
            settings_store.konnotation_last = { slot = 2, color = "red" }
            direct().on_button("note")
            assert.are.equal("underscore", anns[1].drawer)
        end)

        -- As setas de Início e Fim, direto no painel e na ficha.
        describe("setas de ajuste:", function()
            local moves
            before_each(function()
                moves = {}
                require("konnotation/panel").moveAnchor = function(self, anchor, peek)
                    self.anchor, self.peek = anchor, peek
                    moves[#moves + 1] = { anchor = anchor, peek = peek }
                end
                package.loaded["konnotation/adjust"] = { context = function(o) return "antes", o.item.text, "depois" end }
                h.ui.rolling = {}
                h.ui.document.getScreenBoxesFromPositions = function(_s, a, b) return { { x = a, y = b, w = 1, h = 1 } } end
                local function move(_h, item, side, dir)
                    local k = side == 0 and "pos0" or "pos1"
                    if item[k] + dir > 90 then return end -- fim do livro
                    item[k] = item[k] + dir
                    item.text = "de " .. item.pos0 .. " a " .. item.pos1
                    return true
                end
                h.updateHighlightRolling = move
                h.updateHighlight = function(this, i, side, dir) move(this, anns[i], side, dir) end
            end)
            after_each(function()
                require("konnotation/panel").moveAnchor = nil
                package.loaded["konnotation/adjust"] = nil
            end)

            it("antes do rótulo, mudam só a seleção, e o destaque nasce com o trecho ajustado", function()
                local panel = direct(5)
                panel.on_adjust(1, 1)
                panel.on_adjust(0, -1)
                assert.are.equal(0, #anns)
                assert.are.equal(4, h.selected_text.pos0)
                assert.are.equal(7, h.selected_text.pos1)
                assert.are.same({ side = 0, before = "antes", text = "de 4 a 7", after = "depois" }, moves[2].peek)
                panel.on_choose(1, "red")
                assert.are.equal(4, anns[1].pos0)
                assert.are.equal(7, anns[1].pos1)
            end)

            it("Cancelar devolve a seleção de antes do primeiro toque", function()
                local panel = direct(5)
                for _i = 1, 3 do panel.on_adjust(1, 1) end
                panel.on_adjust_cancel()
                assert.are.equal(5, h.selected_text.pos0)
                assert.are.equal(6, h.selected_text.pos1)
                panel.peek = nil
                panel.on_choose(1, "red")
                assert.are.equal(6, anns[1].pos1)
            end)

            it("num destaque feito, Cancelar desfaz só o que veio depois do último Pronto e não mexe na nota", function()
                anns[1] = { drawer = "lighten", color = "red", text = "x", note = "Lorem ipsum", pos0 = 5, pos1 = 6 }
                local item = anns[1]
                h:showHighlightNoteOrDialog(1)
                local panel = shown[#shown]
                panel.on_adjust(1, 1)
                assert.are.equal(7, item.pos1)
                panel.peek = nil -- Pronto
                panel.on_adjust(1, 1)
                panel.on_adjust(0, -1)
                assert.are.equal(8, item.pos1)
                panel.on_adjust_cancel()
                assert.are.equal(item, anns[1])
                assert.are.equal(5, item.pos0)
                assert.are.equal(7, item.pos1)
                assert.are.equal("Lorem ipsum", item.note)
                assert.are.equal("AnnotationsModified", h.last_event.name) -- a sincronização fica sabendo
            end)

            it("no fim do livro, a seta não faz nada", function()
                local panel = direct(88)
                panel.on_adjust(1, 1)
                panel.on_adjust(1, 1)
                assert.are.equal(1, #moves)
                assert.are.equal(90, h.selected_text.pos1)
            end)
        end)

        it("em PDF, a ficha recebe a posição do trecho na medida da tela", function()
            anns[1] = { drawer = "lighten", color = "red", text = "x", pos0 = { page = 3 }, pos1 = { page = 3 } }
            h.ui.paging = {}
            h.getHighlightVisibleBoxes = function() return { { x = 1, y = 2, w = 3, h = 4 } } end
            h.view.pageToScreenTransform = function(_s, page, b) return { x = b.x * 10, y = b.y * 10, w = b.w * 10, h = b.h * 10, page = page } end
            h:showHighlightNoteOrDialog(1)
            assert.are.same({ { x = 10, y = 20, w = 30, h = 40, page = 3 } }, shown[#shown].anchor.sboxes)
        end)

        it("segurar Figurinha ou Nota diz Adicionar ou Editar", function()
            local Notification = { new = function(_s, o) return o end }
            package.loaded["ui/widget/notification"] = Notification
            local I18n = require("konnotation/i18n")
            local panel = open()
            for _i, c in ipairs({ { "sticker", false, "tip_add_sticker" }, { "sticker", true, "tip_edit_sticker" },
                    { "note", false, "tip_add_note" }, { "note", true, "tip_edit_note" } }) do
                panel.on_hold("button", c[1], c[2])
                assert.are.equal(I18n.tr(c[3]), shown[#shown].text)
                assert.are_not.equal(c[3], shown[#shown].text)
            end
            package.loaded["ui/widget/notification"] = nil
        end)

        it("o painel abre com o Mais aberto só se a pessoa quiser, e a ficha tem a opção dela", function()
            assert.is_falsy(open().start_open)
            settings_store.konnotation_more_open = true
            h.selected_text = { pos0 = 5, pos1 = 6, text = "outro" }
            assert.is_true(open().start_open)
            h:showHighlightNoteOrDialog(1)
            assert.is_falsy(shown[#shown].start_open)
            settings_store.konnotation_more_open = false
            settings_store.konnotation_more_open_card = true
            h:showHighlightNoteOrDialog(1)
            assert.is_true(shown[#shown].start_open)
            h.selected_text = { pos0 = 7, pos1 = 8, text = "mais um" }
            assert.is_falsy(open().start_open)
            settings_store.konnotation_more_open, settings_store.konnotation_more_open_card = nil, nil
        end)

        it("destaque emprestado a um botão: solta a palavra segurada e não sobra como seleção", function()
            h._highlight_buttons["03_copy"] = function() return { text = "Copy", callback = function() end } end
            open()
            h.selected_text = { pos0 = 5, pos1 = 6, text = "palavra", sboxes = {} }
            h.hold_pos, h.is_word_selection = { x = 1, y = 1 }, true
            h:showHighlightNoteOrDialog(1)
            shown[#shown].on_button("extra_03_copy"); ticks[#ticks]()
            assert.is_nil(h.hold_pos)
            assert.are.equal("trecho", h.selected_text.text)
            h:clear()
            assert.is_nil(h.selected_text)
        end)

        it("soltar com um trecho que não é mais palavra não procura no dicionário: só solta", function()
            h.selected_text, h.is_word_selection = { pos0 = 1, pos1 = 9, text = "um trecho inteiro" }, true
            assert.is_true(h:onHoldRelease())
            assert.is_nil(h.released)
            assert.is_nil(h.selected_text)
            h.selected_text = { pos0 = 1, pos1 = 2, text = "palavra", sboxes = {} }
            h:onHoldRelease()
            assert.are.equal(1, h.released)
        end)

        it("os botões nascem à vista no Mais: os de outros plugins antes dos do KOReader", function()
            local got
            h._highlight_buttons["03_copy"] = function() return { text = "Copy", callback = function() end } end
            h._highlight_buttons["xray_lookup"] = function(this)
                return { text = "X-Ray", callback = function() got = this.selected_text.text end }
            end
            local function ids(p) local t = {} for _i, b in ipairs(p.more) do t[#t + 1] = b.id end return t end
            local panel = open()
            assert.are.same({ "extend", "extra_xray_lookup", "extra_03_copy" }, ids(panel))
            panel.on_button("extra_xray_lookup"); ticks[#ticks]()
            assert.are.equal("trecho", got)
            assert.are.equal(1, #anns) -- quem tocou em Destacar continua com o destaque
            got, h.selected_text = nil, nil
            h:showHighlightNoteOrDialog(1)
            shown[#shown].on_button("extra_xray_lookup"); ticks[#ticks]()
            assert.are.equal("trecho", got)
            assert.are.equal(1, #anns)
            -- No painel direto, consultar não deixa destaque para trás.
            direct(5, "outro")
            assert.are.same({ "extra_xray_lookup", "extra_03_copy" }, ids(shown[#shown]))
            shown[#shown].on_button("extra_xray_lookup"); ticks[#ticks]()
            assert.are.equal("outro", got)
            assert.are.equal(1, #anns)
        end)

        it("Estender trecho e Fixar página aparecem uma vez só, no Mais ou em Outros, e funcionam nos dois", function()
            local Panel = require("konnotation/panel")
            local I18n = require("konnotation/i18n")
            local PIN, EXTEND = I18n.tr("panel_pin"), I18n.tr("panel_extend")
            local pinned, extended = 0, 0
            package.loaded["common/plugin_root"] = true
            package.loaded["modules/reader/references"] = {
                enabled = function() return true end, isPinned = function() return false end,
                selectionPage = function() return 3 end,
                setPin = function(_ui, page) if page == 3 then pinned = pinned + 1 end end,
            }
            plugin.startExtend = function(_s, _h, item) if item == anns[1] then extended = extended + 1 end end
            local function run() local t = ticks; ticks = {}; for _i, f in ipairs(t) do f() end end
            open()
            -- Abre a ficha; devolve o que está direto no "Mais" e os botões de "Outros".
            local function card(room)
                Panel.room = room
                h.selected_text = nil
                h:showHighlightNoteOrDialog(1)
                local panel, direct, rest = shown[#shown], {}, {}
                for _i, b in ipairs(panel.more) do if b.id ~= "others" then direct[b.text] = b.id end end
                if panel.more[#panel.more].id == "others" then
                    panel.on_button("others"); run()
                    for _i, row in ipairs(shown[#shown].buttons) do for _j, b in ipairs(row) do rest[b.text] = b.callback end end
                end
                return panel, direct, rest
            end
            for room = 0, 2 do
                local panel, direct, rest = card(room)
                local before = pinned + extended
                for _i, text in ipairs({ PIN, EXTEND }) do
                    assert.are_not.equal(direct[text] == nil, rest[text] == nil) -- num lugar, e só num
                    if rest[text] then rest[text]() else panel.on_button(direct[text]) end
                    run()
                end
                assert.are.equal(before + 2, pinned + extended)
            end
            assert.are.equal(3, pinned)
            assert.are.equal(3, extended)
            assert.are.equal(1, #anns)
            Panel.room, plugin.startExtend = nil, nil
            package.loaded["common/plugin_root"], package.loaded["modules/reader/references"] = nil, nil
        end)

        it("a pessoa escolhe a ordem e o que fica fora de Outros, até onde couber", function()
            for key, text in pairs({ ["03_copy"] = "Copy", ["07_translate"] = "Translate", a_um = "Um", b_dois = "Dois",
                    c_tres = "Tres", d_quatro = "Quatro", e_cinco = "Cinco", f_seis = "Seis" }) do
                h._highlight_buttons[key] = function() return { text = text, callback = function() end } end
            end
            local function ids(p) local t = {} for _i, b in ipairs(p.more) do t[#t + 1] = b.id end return t end
            local Panel = require("konnotation/panel")
            Panel.room = 6
            assert.are.same({ "extend", "extra_a_um", "extra_b_dois", "extra_c_tres", "extra_d_quatro", "extra_e_cinco", "others" }, ids(open()))
            local Sort = {}
            Sort.__index = Sort
            function Sort:new(o) return setmetatable(o, Sort) end
            function Sort:onClose() self.closed = true end
            package.loaded["ui/widget/sortwidget"] = Sort
            plugin:openMoreButtons()
            local w = shown[#shown]
            w:onClose()
            assert.is_nil(settings_store.konnotation_more_buttons) -- abrir e fechar, sem mexer, não guarda nada
            plugin:openMoreButtons()
            w = shown[#shown]
            local function find(key) for i, it in ipairs(w.item_table) do if it.key == key then return it, i end end end
            assert.is_true(find("07_translate").checked_func()) -- todos nascem marcados
            find("07_translate"):callback()
            assert.is_false(find("07_translate").checked_func())
            assert.are.equal(w, shown[#shown])
            find("07_translate"):callback() -- marcado, mas não cabe: avisa
            assert.is_true(find("07_translate").checked_func())
            assert.are_not.equal(w, shown[#shown])
            find("07_translate"):callback()
            for _i, key in ipairs({ "03_copy", "a_um", "b_dois", "c_tres", "d_quatro", "f_seis" }) do find(key):callback() end
            find("07_translate"):callback()
            local it, i = find("07_translate")
            table.remove(w.item_table, i); table.insert(w.item_table, 1, it)
            w:onClose()
            assert.is_true(w.closed)
            h.selected_text = { pos0 = 5, pos1 = 6, text = "outro" }
            assert.are.same({ "extra_07_translate", "extend", "extra_e_cinco", "others" }, ids(open()))
            -- Um plugin instalado depois entra no fim; um que sumiu não atrapalha.
            h._highlight_buttons.e_cinco = nil
            h._highlight_buttons.novo = function() return { text = "Novo", callback = function() end } end
            h.selected_text = { pos0 = 7, pos1 = 8, text = "mais um" }
            assert.are.same({ "extra_07_translate", "extend", "extra_novo", "others" }, ids(open()))
            -- Com menos lugar, sai do fim da lista.
            Panel.room = 1
            h.selected_text = { pos0 = 9, pos1 = 10, text = "de novo" }
            assert.are.same({ "extra_07_translate", "others" }, ids(open()))
            Panel.room = nil
            settings_store.konnotation_more_buttons = nil
            package.loaded["ui/widget/sortwidget"] = nil
        end)

        it("sem lugar, vão para Outros primeiro os nomes compridos e os menos usados do KOReader", function()
            for key, text in pairs({ ["03_copy"] = "Copy", ["06_dictionary"] = "Dictionary", ["07_translate"] = "Translate",
                    ["12_view_html"] = "View HTML", z_plugin = "Plugin", y_longo = "Um botão com o nome comprido demais" }) do
                h._highlight_buttons[key] = function() return { text = text, callback = function() end } end
            end
            local Panel = require("konnotation/panel")
            local function ids(list) local t = {} for _i, b in ipairs(list) do t[#t + 1] = b.id end return t end
            Panel.room = 9
            local all = ids(open().more)
            assert.are.equal("extra_y_longo", all[#all])
            Panel.room = 4
            h.selected_text = { pos0 = 5, pos1 = 6, text = "outro" }
            local few = { "extend", "extra_z_plugin", all[3], "extra_07_translate", "others" }
            assert.are.same(few, ids(open().more))
            -- O treino da configuração rápida mostra os mesmos, e não mexe na seleção.
            h.selected_text = nil
            assert.are.same(few, ids(plugin:previewMore()))
            assert.is_nil(h.selected_text)
            local doc_before = plugin.ui.document
            plugin.ui.document = nil
            assert.is_nil(plugin:previewMore())
            plugin.ui.document = doc_before
            Panel.room = nil
        end)

        it("destacar na hora marca com a última combinação e não abre nada", function()
            settings_store.konnotation_on_select = "mark"
            settings_store.konnotation_last = { slot = 2, color = "red" }
            h:onShowHighlightMenu()
            assert.are.equal("underscore", anns[1].drawer)
            assert.are.equal(0, #shown)
            assert.is_nil(h.menu_shown)
        end)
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
        assert.are.same({ "extend" }, ids) -- sem botões extras do KOReader, "Outros" some
        assert.is_true(panel.show_adjust)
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

    it("trocar a cor de um destaque avisa o KOReader (é assim que a sincronização sabe da mudança)", function()
        local panel = open()
        panel.on_choose(2, "red")
        h.applyHighlightChanges = nil -- KOReader que ainda não tem essa função
        h.last_event = nil
        panel.on_choose(1, "olive")
        assert.are.equal("AnnotationsModified", h.last_event.name)
        assert.are.equal(anns[1], h.last_event.args[1][1])
        assert.is_nil(h.last_event.args[1].index_modified) -- com ele, o KOReader não anota a data
        -- O KOReader novo já avisa sozinho: o plugin não avisa de novo.
        h.applyHighlightChanges = function() end
        h.last_event = nil
        panel.on_choose(2, "red")
        assert.is_nil(h.last_event)
    end)

    describe("cartão da figurinha", function()
        local card, saved, old, set_note, item
        before_each(function()
            old, set_note, saved = package.loaded["konnotation/stickerui"], plugin.setNote, nil
            package.loaded["konnotation/stickerui"] = { Editor = { new = function(_s, o) card = o; return o end } }
            plugin.stickerShape = function() return { rect = { x = 0, y = 0, w = 1, h = 1 } } end
            plugin.stickerExcerpt = function() return {} end
            plugin.setStickerSpot = function(_s, it) it.kn_sticker = { size = 2, moved = true } end
            plugin.setNote = function(_s, _h, it, note) saved = note; it.note = note end
            item = { note = "[sticker: reactions/happy]", kn_sticker = { size = 2 } }
            h.last_event = nil
        end)
        after_each(function()
            package.loaded["konnotation/stickerui"], plugin.setNote = old, set_note
        end)

        it("tamanho, giro e lugar só avisam o KOReader no Pronto", function()
            for _i, act in ipairs({ "size", "turn_left", "turn_right", "straight", "fade", "spot" }) do
                plugin:openStickerEditor(h, item)
                h.last_event = nil
                if act == "spot" then card.on_spot(5, 5) else card.on_change(act, 3) end
                assert.is_nil(h.last_event, act)
                card.on_done()
                assert.are.equal("AnnotationsModified", h.last_event and h.last_event.name, act)
            end
            assert.is_nil(saved) -- a nota não mudou
        end)

        it("Cancelar desfaz tudo, e Pronto sem mudar nada não avisa", function()
            plugin:openStickerEditor(h, item)
            card.on_change("size", 3)
            card.on_change("turn_right")
            card.on_spot(5, 5)
            card.on_cancel()
            assert.are.same({ size = 2 }, item.kn_sticker)
            plugin:openStickerEditor(h, item)
            card.on_done()
            assert.is_nil(h.last_event)
        end)

        it("guardar o livro com o cartão aberto não leva o que ainda não teve Pronto", function()
            plugin:openStickerEditor(h, item)
            card.on_change("size", 3)
            plugin:onSaveSettings()
            assert.are.same({ size = 2 }, item.kn_sticker) -- é isto que vai para o arquivo
            while #ticks > 0 do table.remove(ticks, 1)() end
            assert.are.equal(3, item.kn_sticker.size) -- a pessoa segue de onde estava
            plugin:onSaveSettings()
            plugin:onCloseDocument()
            while #ticks > 0 do table.remove(ticks, 1)() end
            assert.are.same({ size = 2 }, item.kn_sticker)
            plugin:openStickerEditor(h, item)
            card.on_change("size", 3)
            card.on_done()
            plugin:onSaveSettings()
            assert.are.equal(3, item.kn_sticker.size) -- com o Pronto, vai
        end)

        it("transparência: guarda, volta a cheia sem deixar rastro, e Cancelar desfaz", function()
            plugin:openStickerEditor(h, item)
            card.on_change("fade", 30)
            assert.are.equal(30, item.kn_sticker.fade)
            card.on_change("fade", 0)
            assert.is_nil(item.kn_sticker.fade)
            card.on_change("fade", 60)
            card.on_cancel()
            assert.are.same({ size = 2 }, item.kn_sticker)
        end)

        it("trocar guarda no Pronto; fechar a escolha volta ao cartão", function()
            local pick, close
            plugin.pickSticker = function(_s, a, b) pick, close = a, b end
            plugin:openStickerEditor(h, item)
            card.on_change("size", 3)
            card.on_swap()
            close()
            card.on_swap()
            pick({ id = "reactions" }, { name = "sad" })
            assert.is_nil(saved)
            card.on_cancel()
            assert.are.same({ "[sticker: reactions/happy]", { size = 2 } }, { item.note, item.kn_sticker })
            plugin:openStickerEditor(h, item)
            card.on_swap()
            pick({ id = "reactions" }, { name = "sad" })
            card.on_done()
            assert.is_truthy(saved:find("sad", 1, true))
            plugin.pickSticker = nil
        end)

        it("colar: a nota só é gravada no Pronto, e Cancelar deixa como estava", function()
            item = { note = "Lorem ipsum" }
            plugin:placeNewSticker(h, item, { id = "reactions" }, { name = "happy" })
            assert.is_true(card.fresh)
            card.on_spot(5, 5)
            card.on_cancel()
            assert.are.equal("Lorem ipsum", item.note)
            assert.is_nil(item.kn_sticker)
            assert.is_nil(saved)
            plugin:placeNewSticker(h, item, { id = "reactions" }, { name = "happy" })
            card.on_done()
            assert.is_truthy(saved:find("happy", 1, true))
            assert.is_truthy(item.kn_sticker)
        end)

        it("o livro fechou antes de o cartão abrir: nada abre e o destaque fica como estava", function()
            item, card = { note = "Lorem ipsum", pos0 = 1 }, nil
            local doc = plugin.ui.document
            plugin.ui.document = nil
            plugin:placeNewSticker(h, item, { id = "reactions" }, { name = "happy" })
            plugin:openStickerEditor(h, item)
            plugin.stickerShape = function() return nil end
            plugin:editSticker(h, item)
            plugin.ui.document = doc
            assert.is_nil(card)
            assert.are.same({ note = "Lorem ipsum", pos0 = 1 }, item)
        end)

        it("Apagar tira só a figurinha", function()
            item.note = "Lorem ipsum\n[sticker: reactions/happy]"
            plugin:openStickerEditor(h, item)
            card.on_delete()
            assert.are.equal("Lorem ipsum", saved)
        end)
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

    it("o botão Nota fecha o menu de seleção (os botões dele dariam erro sem o trecho)", function()
        local menu = {}
        h.highlight_dialog = menu
        h:addNote()
        assert.are.equal(menu, closed[#closed])
        assert.is_nil(h.highlight_dialog)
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
        -- Consulta: Ajustar trecho na fileira e a lixeira no canto, sem passar pelo "▸ Mais".
        assert.are.same({ { id = "extend", text = require("konnotation/i18n").tr("panel_extend") } }, panel.more)
        assert.is_true(panel.show_adjust)
        assert.is_truthy(panel.trash_icon)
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

    describe("Estender trecho:", function()
        local moves
        before_each(function()
            moves = {}
            require("konnotation/panel").moveAnchor = function(self, _a, peek) self.peek = peek; moves[#moves + 1] = peek end
            require("konnotation/undo").dismiss = function(self) self.closed = true end
            package.loaded["konnotation/adjust"] = { context = function(o) return "antes", o.item.text, "depois" end }
            h.ui.rolling = {}
            h.ui.annotation.getInsertionIndex = function(this, item)
                for i, a in ipairs(this.annotations) do if a.pos0 > item.pos0 then return i end end
                return #this.annotations + 1
            end
            -- Como o do KOReader: junta os dois trechos, apaga o destaque e deixa a seleção pronta.
            h.extendSelection = function(this)
                local a, b = anns[this.highlight_idx], this.selected_text
                this:deleteHighlight(this.highlight_idx)
                local p0, p1 = math.min(a.pos0, b.pos0), math.max(a.pos1, b.pos1)
                this.selected_text = { pos0 = p0, pos1 = p1, text = "de " .. p0 .. " a " .. p1 }
            end
            anns[1] = { drawer = "lighten", color = "red", text = "de 5 a 6", pos0 = 5, pos1 = 6, note = "Lorem ipsum", kn_sticker = { x = 1 } }
        end)
        after_each(function()
            require("konnotation/panel").moveAnchor = nil
            require("konnotation/undo").dismiss = nil
            package.loaded["konnotation/adjust"] = nil
        end)

        local function extend_to(item, p0, p1)
            for i, a in ipairs(anns) do if a == item then h:showHighlightNoteOrDialog(i) end end
            shown[#shown].on_button("extend"); ticks[#ticks]()
            local pill = shown[#shown]
            assert.is_true(pill.stay)
            h.selected_text = { pos0 = p0, pos1 = p1, text = "palavra" }
            h:onHoldRelease()
            assert.is_true(pill.closed)
            ticks[#ticks]()
            return shown[#shown]
        end

        it("segurar a última palavra leva o destaque até ela, com a nota e a figurinha", function()
            local item = anns[1]
            local panel = extend_to(item, 40, 41)
            assert.are.equal(1, #anns)
            assert.are.equal(item, anns[1])
            assert.are.equal(5, item.pos0)
            assert.are.equal(41, item.pos1)
            assert.are.equal("Lorem ipsum", item.note)
            assert.are.same({ x = 1 }, item.kn_sticker)
            assert.is_nil(h.selected_text)
            assert.are.equal(item, h.last_event.args[1][1])
            assert.are.equal("view", panel.form)
            assert.are.equal("de 5 a 41", moves[1].text)
            assert.are.equal(1, moves[1].side)
            -- Cancelar volta ao que era.
            panel.on_adjust_cancel()
            assert.are.equal(6, item.pos1)
            assert.are.equal("de 5 a 6", item.text)
        end)

        it("uma palavra de antes faz crescer para trás, e a lista fica na ordem do livro", function()
            local first = { drawer = "lighten", color = "red", text = "x", pos0 = 3, pos1 = 4 }
            table.insert(anns, 1, first)
            local item = anns[2]
            local panel = extend_to(item, 1, 2)
            assert.are.equal(1, item.pos0)
            assert.are.equal(item, anns[1])
            assert.are.equal(0, moves[1].side)
            panel.on_adjust_cancel()
            assert.are.equal(5, item.pos0)
            assert.are.equal(item, anns[2])
        end)

        it("cancelar no aviso, ou abrir outra ficha, devolve o toque longo ao KOReader", function()
            h:showHighlightNoteOrDialog(1)
            shown[#shown].on_button("extend"); ticks[#ticks]()
            shown[#shown].on_undo()
            assert.is_nil(plugin._extending)
            h:showHighlightNoteOrDialog(1)
            shown[#shown].on_button("extend"); ticks[#ticks]()
            local pill = shown[#shown]
            h:showHighlightNoteOrDialog(1)
            assert.is_true(pill.closed)
            assert.is_nil(plugin._extending)
            assert.are.equal(6, anns[1].pos1)
            h.selected_text = { pos0 = 40, pos1 = 41, text = "palavra" }
            h:onHoldRelease()
            assert.are.equal(1, h.released)
            assert.are.equal(6, anns[1].pos1)
        end)
    end)

    it("com o aviso de desfazer desligado, a lixeira da ficha apaga na hora", function()
        settings_store.konnotation_undo_notice = false
        anns[1] = { drawer = "invert", color = "red", text = "x" }
        h:showHighlightNoteOrDialog(1)
        local before = #shown
        shown[#shown].on_button("trash")
        settings_store.konnotation_undo_notice = nil
        assert.are.equal(0, #anns)
        assert.are.equal(before, #shown)
    end)

    it("Outros mostra só os botões do KOReader que o painel não tem", function()
        anns[1] = { drawer = "lighten", color = "red", text = "x" }
        h._highlight_buttons = {
            ["02_highlight"] = function() return { text = "Destacar" } end,
            ["03_copy"] = function(this) return { text = "Copiar", got = this.selected_text.text } end,
            ["06_dictionary"] = function() return { text = "Dicionário" } end,
            ["09_view_html"] = function() return { text = "HTML", show_in_highlight_dialog_func = function() return false end } end,
        }
        local Panel = require("konnotation/panel")
        Panel.room = 1 -- só cabe o "Estender trecho"
        h:showHighlightNoteOrDialog(1)
        shown[#shown].on_button("others")
        ticks[#ticks]()
        Panel.room = nil
        local d = shown[#shown]
        assert.are.equal(1, #d.buttons)
        assert.are.equal("Dicionário", d.buttons[1][1].text) -- os mais usados primeiro
        assert.are.equal("Copiar", d.buttons[1][2].text)
        assert.are.equal("x", d.buttons[1][2].got)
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

    it("a configuração rápida abre ao reiniciar, também na biblioteca, e uma vez só", function()
        settings_store.konnotation_setup_done = nil
        later = {}
        local p = KOnnotation:new{ ui = { menu = { registerToMainMenu = function() end } }, path = "konnotation.koplugin" }
        local opened = {}
        p.openSetup = function(_s, first)
            opened[#opened + 1] = first
            settings_store.konnotation_setup_done = true
        end
        local lfs = require("libs/libkoreader-lfs")
        local attributes = lfs.attributes
        lfs.attributes = function(path, what)
            if path == "/nao/existe/konnotation" then return "directory" end
            return attributes(path, what)
        end
        -- Outra janela na tela: espera ela fechar.
        local function second() local now = later; later = {}; for _i, f in ipairs(now) do f() end end
        top = { name = "outra janela" }
        second() second()
        assert.are.equal(0, #opened)
        top = { covers_fullscreen = true } -- a tela inicial do ZenOS
        second()
        assert.are.same({ true }, opened)
        second()
        p:firstSetup()
        assert.are.same({ true }, opened)
        -- Saiu da biblioteca antes de ela abrir: quem abre é a próxima tela.
        settings_store.konnotation_setup_done = nil
        p:onCloseWidget()
        p:firstSetup()
        assert.are.equal(1, #opened)
        lfs.attributes = attributes
    end)

    describe("aviso em livro que já tinha destaques", function()
        local OFFER, attributes = require("konnotation/i18n").tr, nil
        local function open_book()
            later = {}
            plugin:onReaderReady()
            for _i, f in ipairs(later) do pcall(f) end
        end
        local function offers()
            local n, last = 0, nil
            for _i, w in ipairs(shown) do if w.text == OFFER("legacy_offer") then n, last = n + 1, w end end
            return n, last
        end
        before_each(function()
            settings_store.konnotation_installed_at = "2026-01-01 00:00:00"
            settings_store.konnotation_color_symbols_asked, settings_store.konnotation_setup_done = true, true
            local lfs = require("libs/libkoreader-lfs") -- a pasta da pessoa existe (senão é a primeira vez)
            attributes = lfs.attributes
            lfs.attributes = function(path, what)
                if path == "/nao/existe/konnotation" then return "directory" end
                return attributes(path, what)
            end
            settings_store.konnotation_news_seen = 99999
            anns[1] = { drawer = "lighten", color = "red", datetime = "2020-01-01 00:00:00" }
            plugin.ui.document = plugin.ui.document or {}
            top = plugin.ui
        end)
        after_each(function() require("libs/libkoreader-lfs").attributes = attributes end)

        it("aparece uma vez só, e leva à lista de presets", function()
            open_book()
            local n, w = offers()
            assert.are.equal(1, n)
            w.ok_callback()
            ticks[#ticks]()
            local list = shown[#shown]
            assert.are.equal(OFFER("book_preset"), list.title)
            assert.are.equal(#plugin.store:list(), #list.buttons)
            list.buttons[2][1].callback()
            assert.is_truthy(shown[#shown].title:find("1")) -- pergunta como levar o destaque que já existe
            shown[#shown].buttons[1][1].callback()
            assert.are_not.equal("legacy", doc:readSetting("konnotation_preset"))
            open_book()
            assert.are.equal(1, (offers()))
        end)

        it("espera quando há outra janela na tela", function()
            top = {}
            open_book()
            assert.are.equal(0, (offers()))
            top = plugin.ui
            open_book()
            assert.are.equal(1, (offers()))
        end)

        it("na primeira vez, só a configuração rápida; o aviso fica para a próxima abertura", function()
            settings_store.konnotation_setup_done = nil
            later = {}
            plugin:onReaderReady()
            for _i, f in ipairs(later) do pcall(f) end
            assert.are.equal(0, (offers()))
            assert.is_nil(doc:readSetting("konnotation_legacy_told"))
        end)

        it("livro sem destaques antigos não recebe aviso", function()
            anns[1].datetime = "2026-02-01 00:00:00"
            open_book()
            assert.are.equal(0, (offers()))
        end)
    end)

    describe("voltar ao Legacy pela lista de presets do livro", function()
        local function row(name)
            for _i, it in ipairs(plugin:menuItems()[1].sub_item_table_func()) do
                if it.text == name then return it end
            end
        end
        local legacy_name = require("konnotation/i18n").tr("legacy_name")

        before_each(function() settings_store.konnotation_installed_at = "2026-01-01 00:00:00" end)

        it("depois de \"só trocar\", o Legacy continua na lista e um toque volta a ele", function()
            anns[1] = { drawer = "underscore", color = "red", datetime = "2020-01-01 00:00:00", note = "Lorem ipsum" }
            plugin:onReaderReady()
            row(plugin.store:get("ks-special").name.en).callback()
            shown[#shown].buttons[1][1].callback() -- Só trocar (automático)
            assert.are.equal("ks-special", doc:readSetting("konnotation_preset"))

            local before = #shown
            local item = row(legacy_name)
            assert.is_truthy(item)
            item.callback()
            assert.are.equal(before, #shown) -- sem perguntas: não há o que ajustar
            assert.are.equal("legacy", doc:readSetting("konnotation_preset"))
            assert.is_true(item.checked_func())
            assert.are.equal("underscore", anns[1].kn_label.drawer) -- só ganha o nome; o resto fica igual
            anns[1].kn_label = nil
            assert.are.same({ drawer = "underscore", color = "red", datetime = "2020-01-01 00:00:00", note = "Lorem ipsum" }, anns[1])
        end)

        it("também volta de \"seguir o padrão\"", function()
            anns[1] = { drawer = "lighten", color = "red", datetime = "2020-01-01 00:00:00" }
            plugin:onReaderReady()
            plugin:changeBookPreset(nil)
            shown[#shown].buttons[1][1].callback()
            assert.is_nil(doc:readSetting("konnotation_preset"))
            row(legacy_name).callback()
            assert.are.equal("legacy", doc:readSetting("konnotation_preset"))
        end)

        it("não aparece em livro sem destaques de antes do plugin", function()
            anns[1] = { drawer = "lighten", color = "red", datetime = "2026-02-01 00:00:00" }
            plugin:onReaderReady()
            assert.is_nil(row(legacy_name))
        end)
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

        it("a margem que o plugin abre é a mesma do KOReader, só neste livro, e volta à de antes", function()
            local ui, default, sent = plugin.ui, { 20, 20 }, nil
            ui.rolling, ui.typeset = true, { unscaled_margins = { 20, 5, 20, 5 } }
            ui.document.configurable = { h_page_margins = default }
            ui.handleEvent = function(_s, ev) sent = ev.args[1]; ui.typeset.unscaled_margins = { sent[1], 5, sent[3] or sent[2], 5 } end
            local need = 37
            plugin.symbolNeed = function() return need end
            plugin:adjustMargins()
            assert.are.same({ 37, 20 }, ui.document.configurable.h_page_margins)
            assert.are.same({ 20, 20 }, default) -- a do padrão de todos os livros não muda
            sent = nil
            plugin:adjustMargins(false, true) -- abriu de novo, já com o número certo: o texto não se rearruma
            assert.is_nil(sent)
            need = nil
            plugin:adjustMargins()
            assert.are.same({ 20, 20 }, ui.document.configurable.h_page_margins)
        end)

        it("com os símbolos da margem desligados, nenhum é desenhado", function()
            settings_store.konnotation_margin_icons = false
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
        plugin:finishSetup(nil, { margin_space = "always", extra_av = true, sticker_sides = { left = "room", right = "shrink" } })
        assert.are.equal("always", settings_store.konnotation_margin_space)
        assert.are.same({ sides = { left = "room", right = "shrink" } }, settings_store.konnotation_sticker_margin_all)
        plugin:finishSetup(nil, { margin_space = "auto", extra_av = true, sticker_sides = { left = "ask", right = "ask" } })
        assert.is_nil(settings_store.konnotation_sticker_margin_all)
    end)

    it("Margem do livro mostra o que vale no livro aberto, sem mexer nos outros", function()
        local own = "konnotation_own_margin"
        local saved = { [own] = true }
        local ui = plugin.ui
        plugin.ui = setmetatable({ document = {}, doc_settings = {
            readSetting = function(_, k) return saved[k] end,
            saveSetting = function(_, k, v) saved[k] = v end,
            delSetting = function(_, k) saved[k] = nil end,
        } }, { __index = ui })
        local set = plugin.setOption
        plugin.setOption = function(_, k, v) settings_store[k] = v end
        settings_store.konnotation_margin_space = "always"
        local ok, err = pcall(function()
            local list = plugin:marginMenu()[1].sub_item_table
            assert.is_true(list[1].checked_func()) -- a pessoa pôs a dela no KOReader: "Manter"
            assert.is_false(list[2].checked_func())
            list[1].callback() -- já é o que vale: os outros livros continuam em "Aumentar"
            assert.are.equal("always", settings_store.konnotation_margin_space)
            assert.is_true(saved[own])
            list[2].callback() -- quer aumentar de novo
            assert.is_nil(saved[own])
            assert.is_true(list[2].checked_func())
        end)
        plugin.ui, plugin.setOption = ui, set
        settings_store.konnotation_margin_space = nil
        assert(ok, err)
    end)

    it("Concluir grava o jeito de marcar, o Mais e os símbolos; o que veio vazio não muda", function()
        plugin:finishSetup(nil, { select_mode = "panel", more_open = true, symbols = "shapes" })
        assert.are.equal("panel", settings_store.konnotation_on_select)
        assert.is_true(settings_store.konnotation_more_open)
        assert.are.equal("shapes", settings_store.konnotation_color_symbols)
        assert.is_true(settings_store.konnotation_color_symbols_asked)
        plugin:finishSetup(nil, {})
        assert.are.equal("panel", settings_store.konnotation_on_select)
        assert.is_true(settings_store.konnotation_more_open)
        assert.are.equal("shapes", settings_store.konnotation_color_symbols)
        plugin:finishSetup(nil, { select_mode = "ask", more_open = false, symbols = false })
        assert.are.equal("ask", settings_store.konnotation_on_select)
        assert.is_nil(settings_store.konnotation_more_open)
        assert.is_nil(settings_store.konnotation_color_symbols)
    end)

    it("o símbolo da margem abre a ficha, menos no meio do Selecionar", function()
        anns[1] = { pos0 = 1, pos1 = 2, text = "trecho", drawer = "lighten", color = "red", datetime = "2099-01-01 00:00:00" }
        plugin._margin_hits = { { x = 0, y = 0, w = 10, h = 10, index = 1 } }
        local ges = { pos = { x = 5, y = 5 } }
        h.select_mode = true
        local before = #shown
        assert.is_false(plugin:onMarginTap(ges))
        assert.are.equal(before, #shown)
        h.select_mode = false
        assert.is_true(plugin:onMarginTap(ges))
        assert.are.equal(before + 1, #shown)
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
        local function open(list, depth)
            for _i, it in ipairs(list) do
                assert.is_truthy(it.text or it.text_func())
                local inside = it.sub_item_table or it.sub_item_table_func and it.sub_item_table_func()
                if inside and depth < 5 then open(inside, depth + 1) end
            end
        end
        for i = 5, 7 do open({ items[i] }, 1) end -- as outras áreas usam as telas: ficam para o simulador
    end)

    it("ajustar cores para leitura: em Cores e acessibilidade; sem cor na tela, os símbolos vêm primeiro", function()
        local I18n = require("konnotation/i18n")
        local Draw = require("konnotation/draw")
        local screen = require("device").screen
        local function colors()
            for _i, it in ipairs(plugin:menuItems()) do
                if it.help_text == I18n.tr("colors_menu_help") then return it.sub_item_table_func() end
            end
        end
        assert.is_true(Draw.adjust)
        local item = colors()[3]
        assert.are.equal(I18n.tr("adjust_on"), item.text)
        assert.are.equal(I18n.tr("sym_help"), colors()[2].help_text)
        assert.is_true(item.checked_func())
        item.callback()
        assert.is_false(item.checked_func())
        assert.is_false(Draw.adjust)
        item.callback()
        assert.is_true(Draw.adjust)
        screen.isColorEnabled = function() return false end
        local mono = colors()
        screen.isColorEnabled = nil
        assert.are.equal(3, #mono)
        assert.are.equal(I18n.tr("sym_help"), mono[1].help_text)
    end)

    it("nota: sair salva sozinho, Cancelar pergunta, e sem mudança só fecha", function()
        local UI = require("ui/uimanager")
        local tr = require("konnotation/i18n").tr
        local log, suspended = {}, true
        local d = { text = "Lorem", dialog_closed = 0, home_native = 0 }
        function d:getInputText() return self.text end
        function d:onCloseKeyboard() self.kb = false end
        function d:onShowKeyboard() self.kb = true end
        function d:onCloseDialog() self.dialog_closed = self.dialog_closed + 1 return true end
        function d:onHome() self.home_native = self.home_native + 1 return true end
        UI.getSuspendRepaints = function() return suspended end
        UI.setSuspendRepaints = function(_s, v) suspended = v end
        UI.sendEvent = function(_s, e) log[#log + 1] = e.name end
        local item = { note = "Lorem" }
        plugin:keepWriting(d, item, function() log[#log + 1] = "salvou" end, function() log[#log + 1] = "descartou" end)
        d:onCloseDialog(); d:onHome()
        assert.are.equal(1, d.dialog_closed); assert.are.equal(1, d.home_native)
        d.cancelNote()
        assert.are.same({ "descartou" }, log)
        log = {}
        -- Mudou: tocar fora e voltar salvam, sem pergunta.
        d.text = "Lorem ipsum"
        local n = #shown
        d:onCloseDialog()
        assert.are.equal(n, #shown)
        assert.are.same({ "salvou" }, log)
        d:onHome()
        while #ticks > 0 do table.remove(ticks, 1)() end
        assert.are.equal(n, #shown)
        assert.are.same({ "salvou", "salvou", "Home" }, log)
        assert.are.equal(1, d.home_native); assert.are.equal(1, d.dialog_closed)
        -- Mudou: Cancelar pergunta.
        log = {}
        d.cancelNote()
        local ask = shown[#shown]
        assert.are.equal(n + 1, #shown)
        assert.are.equal(tr("note_unsaved"), ask.text)
        assert.is_false(d.kb)
        ask.cancel_callback()
        assert.is_true(d.kb)
        assert.are.equal(0, #log)
        ask.other_buttons[1][1].callback()
        ask.ok_callback()
        assert.are.same({ "descartou", "salvou" }, log)
        -- Tirou todo o texto da nota: pergunta sempre, e a tela volta a mostrar para a pergunta aparecer.
        d.text, log, suspended = " \n", {}, true
        d:onCloseDialog()
        assert.are.equal(tr("note_emptied"), shown[#shown].text)
        d.cancelNote(); d.saveNote(); d:onHome()
        assert.are.equal(n + 5, #shown)
        assert.is_false(suspended)
        assert.are.equal(tr("note_restore"), shown[#shown].other_buttons[1][1].text)
        assert.are.equal(0, #log)
        -- Nota nova em branco: só fecha.
        item.note = nil
        d:onCloseDialog(); d.cancelNote()
        assert.are.equal(n + 5, #shown)
        assert.are.same({ "descartou" }, log)
        -- Nota nova com texto: Cancelar só fecha, e tocar fora salva.
        d.text, log = "Dolor", {}
        d.cancelNote(); d:onCloseDialog(); d.saveNote()
        assert.are.equal(n + 5, #shown)
        assert.are.same({ "descartou", "salvou", "salvou" }, log)
        UI.getSuspendRepaints, UI.setSuspendRepaints, UI.sendEvent = nil, nil, nil
    end)
end)
