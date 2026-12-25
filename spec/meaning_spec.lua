-- Palavra guardada: o texto do significado, os botões do dicionário e do FloatDict, e onde ela fica de fora.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("palavra guardada", function()
    local Meaning, Preset, store, shown, plugin, ann
    local kept = {}
    local MODS = { "ui/uimanager", "ui/widget/notification", "ui/widget/confirmbox", "ui/widget/infomessage", "gettext", "logger", "konnotation/i18n", "konnotation/meaning" }

    setup(function()
        for _i, m in ipairs(MODS) do kept[m] = package.loaded[m] end
        kept.G = _G.G_reader_settings
    end)
    teardown(function()
        for _i, m in ipairs(MODS) do package.loaded[m] = kept[m] end
        _G.G_reader_settings = kept.G
    end)

    before_each(function()
        store, shown, ann = {}, {}, {}
        _G.G_reader_settings = {
            nilOrTrue = function(_s, k) return store[k] ~= false end,
            isTrue = function(_s, k) return store[k] == true end,
            has = function(_s, k) return store[k] ~= nil end,
            readSetting = function(_s, k) return store[k] end,
            saveSetting = function(_s, k, v) store[k] = v end,
        }
        package.loaded["ui/uimanager"] = {
            show = function(_s, w) shown[#shown + 1] = w end,
            scheduleIn = function(_s, _t, f) f() end,
            getTopmostVisibleWidget = function() return shown[#shown] end,
        }
        package.loaded["ui/widget/notification"] = { new = function(_s, o) return o end }
        package.loaded["ui/widget/confirmbox"] = { new = function(_s, o) return o end }
        package.loaded["ui/widget/infomessage"] = { new = function(_s, o) return o end }
        package.loaded["gettext"] = function(t) return t end
        package.loaded["logger"] = { warn = function(...) error(table.concat({ ... }, " ")) end }
        package.loaded["konnotation/i18n"] = { tr = function(k) return k end }
        package.loaded["konnotation/meaning"] = nil
        Meaning = require("konnotation/meaning")
        Preset = require("konnotation/preset")
        local h = { clear = function(s) s.selected_text = nil end }
        plugin = { ui = { highlight = h, annotation = { annotations = ann } },
            saveSelection = function(_s, hh, sel, _hold, drawer, color)
                local it = { text = sel.text, pos0 = sel.pos0, drawer = drawer, color = color }
                ann[#ann + 1] = it
                hh.selected_text = nil
                return it
            end,
            setStyle = function(_s, _h, it, drawer, color) it.drawer, it.color = drawer, color end,
            setNote = function(_s, _h, it, note) it.note = note end }
    end)

    it("o significado vira texto simples, curto e sem palavra cortada", function()
        assert.are.equal("noun\n1. lorem & ipsum", Meaning.plain("<style>b{}</style><p>noun</p><div>1.  lorem &amp; <b>ipsum</b></div>"))
        assert.are.equal("lorem ipsum…", Meaning.plain("lorem ipsum, dolor", 15))
        assert.are.equal("éé…", Meaning.plain("ééé", 5)) -- não parte a letra acentuada
        assert.are.equal("", Meaning.plain(nil))
    end)

    it("marca com o significado na nota e não repete a mesma palavra", function()
        plugin.ui.highlight.selected_text = { text = "lorem", pos0 = "a" }
        local it1 = Meaning.mark(plugin, "um texto", "kn_word")
        assert.are.same({ text = "lorem", pos0 = "a", drawer = "underscore", color = "kn_word", note = "um texto" }, it1)
        assert.are.equal("word_saved", shown[1].text)
        plugin.ui.highlight.selected_text = { text = "lorem", pos0 = "a" }
        assert.are.equal(it1, Meaning.mark(plugin, "um texto", "kn_word_fd"))
        assert.are.equal(1, #ann)
        plugin.ui.highlight.selected_text = { text = "ipsum", pos0 = "b" }
        assert.is_nil(Meaning.mark(plugin, "", "kn_word")) -- sem significado, não marca
        assert.are.equal(1, #ann)
    end)

    it("palavra já destacada: vira palavra guardada, a nota fica e o significado entra embaixo, uma vez só", function()
        local function mark(text)
            plugin.ui.highlight.selected_text = { text = text, pos0 = "a" }
            return Meaning.mark(plugin, "um texto", "kn_word_fd", true)
        end
        ann[1] = { text = "lorem,", pos0 = "a", drawer = "lighten", color = "gray", note = "dolor" }
        assert.are.equal(ann[1], mark("lorem"))
        assert.are.same({ text = "lorem,", pos0 = "a", drawer = "underscore", color = "kn_word_fd", note = "dolor\n\num texto" }, ann[1])
        ann[1].drawer, ann[1].color = "lighten", "red" -- a pessoa trocou de volta, e guarda de novo
        mark("lorem")
        assert.are.equal("kn_word_fd", ann[1].color)
        assert.are.equal("dolor\n\num texto", ann[1].note)
        ann[1] = { text = "lorem", pos0 = "a", drawer = "lighten", color = "gray" }
        assert.are.equal("um texto", mark("lorem").note)
        assert.are.equal(1, #ann)
    end)

    it("acha o destaque do mesmo trecho; sobreposição não conta", function()
        ann[1] = { text = "lorem ipsum", pos0 = "a", drawer = "lighten", color = "gray" }
        ann[2] = { text = "ipsum", pos0 = "b" } -- marcador de página, sem disfarce
        assert.is_nil(Meaning.existing(plugin, { text = "lorem", pos0 = "a" }))
        assert.is_nil(Meaning.existing(plugin, { text = "ipsum", pos0 = "b" }))
        assert.is_nil(Meaning.existing(plugin, { text = "lorem ipsum" }))
        assert.are.equal(ann[1], Meaning.existing(plugin, { text = "lorem ipsum.", pos0 = "a" }))
    end)

    it("frase já destacada: só a nota muda. Palavra dentro de uma frase ganha a própria marca", function()
        ann[1] = { text = "lorem ipsum", pos0 = "a", drawer = "lighten", color = "gray" }
        plugin.ui.highlight.selected_text = { text = "lorem ipsum", pos0 = "a" }
        Meaning.mark(plugin, "um texto", "kn_word", true)
        assert.are.equal("gray", ann[1].color)
        assert.are.equal("um texto", ann[1].note)
        plugin.ui.highlight.selected_text = { text = "lorem", pos0 = "a" }
        Meaning.mark(plugin, "um texto", "kn_word", true)
        assert.are.equal(2, #ann)
    end)

    describe("FloatDict:", function()
        local fd, calls, text
        before_each(function()
            calls, text = {}, "lorem"
            fd = { cascade_history = { 1 },
                createSmartHighlight = function() calls[#calls + 1] = "smart" end,
                closeAllCards = function() calls[#calls + 1] = "fechou" end,
                buildPreviewPayload = function() return "janelinha" end,
                highlightSelection = function() calls[#calls + 1] = "painel" end,
                addSelectionToWordReview = function() calls[#calls + 1] = "lista"; return "ok" end,
                restoreSelection = function()
                    plugin.ui.highlight.selected_text = { text = text, pos0 = text }
                    return plugin.ui.highlight
                end }
            plugin.ui[1] = fd
            Meaning.install(plugin)
            assert.are.equal("janelinha", fd:buildPreviewPayload("lorem", { definition = "um texto" }))
        end)

        it("Highlight: tocar marca na hora, segurar abre o painel, e sem combinação também", function()
            local ours, closed = true, 0
            plugin.markDirect = function() calls[#calls + 1] = "na hora"; return ours end
            assert.is_true(fd:highlightSelection(nil, function() closed = closed + 1 end))
            fd._kn_panel = true
            fd:highlightSelection()
            fd._kn_panel, ours = nil, false
            fd:highlightSelection()
            assert.are.same({ "na hora", "painel", "na hora", "painel" }, calls)
            assert.are.equal(1, closed)
        end)

        it("Save pergunta uma vez e guarda a resposta", function()
            assert.are.equal("ok", fd:addSelectionToWordReview("lorem", "x"))
            assert.are.equal("fd_ask", shown[1].text)
            assert.are.equal(0, #ann)
            shown[1].ok_callback()
            assert.are.equal("kn_word_fd", ann[1].color)
            assert.are.equal("um texto", ann[1].note)
            text = "ipsum"
            fd:addSelectionToWordReview("ipsum", "x")
            assert.are.equal(1, #shown)
            assert.are.equal(2, #ann)
        end)

        it("“Só na lista” também é resposta: não marca nem pergunta de novo", function()
            fd:addSelectionToWordReview("lorem", "x")
            shown[1].cancel_callback()
            fd:addSelectionToWordReview("lorem", "x")
            assert.are.equal(1, #shown)
            assert.are.equal(0, #ann)
            assert.are.same({ "lista", "lista" }, calls)
        end)

        it("quem já configurou não vê a pergunta", function()
            local item = Meaning.fdMenuItem(plugin).sub_item_table[1]
            assert.is_false(item.checked_func())
            item.callback()
            assert.is_true(item.checked_func())
            fd:addSelectionToWordReview("lorem", "x")
            assert.are.equal(0, #shown)
            assert.are.equal(1, #ann)
        end)

        it("Save de frase, ou de palavra de dentro do significado: só a lista, sem perguntar", function()
            text = "lorem ipsum"
            fd:addSelectionToWordReview("lorem ipsum", "x")
            fd.cascade_history = { 1, 2 }
            fd:buildPreviewPayload("dolor", { definition = "outro" })
            text = "dolor"
            fd:addSelectionToWordReview("dolor", "x")
            assert.are.equal(0, #ann + #shown)
            assert.are.same({ "lista", "lista" }, calls)
        end)

        it("desligada, os botões voltam a ser os do FloatDict", function()
            Meaning.menuItem().callback()
            fd:addSelectionToWordReview("lorem", "x")
            assert.are.same({ "lista" }, calls)
            assert.are.equal(0, #ann + #shown)
        end)

        it("ligar duas vezes não marca em dobro", function()
            local f = fd.addSelectionToWordReview
            Meaning.install(plugin)
            assert.are.equal(f, fd.addSelectionToWordReview)
        end)

        it("Smart Highlight marca com a nossa combinação; se não der, marca do jeito dele", function()
            local ours = true
            plugin.markDirect = function() calls[#calls + 1] = "nosso"; return ours end
            fd:createSmartHighlight({})
            ours = false
            fd:createSmartHighlight({})
            assert.are.same({ "nosso", "nosso", "smart" }, calls)
        end)
    end)

    describe("Smart Highlight sincronizado:", function()
        local smart, fd
        before_each(function()
            smart = false
            fd = { createSmartHighlight = function() end, isSmartHighlightEnabled = function() return smart end,
                setSmartHighlightEnabled = function(_s, v) smart = v end }
        end)
        local function mode() return Meaning.selectMode(plugin) end

        it("sem o FloatDict, vale a escolha daqui", function()
            assert.are.equal("ask", mode())
            Meaning.setSelectMode(plugin, "mark")
            assert.are.equal("mark", mode())
        end)

        it("a ação padrão do KOReader é a mesma escolha", function()
            plugin.ui[1] = fd
            assert.are.equal("ask", mode())
            store.default_highlight_action = "highlight"
            assert.are.equal("mark", mode())
            assert.is_true(smart)
            store.default_highlight_action = "ask"
            assert.are.equal("ask", mode())
            assert.is_false(smart)
            smart = true
            assert.are.equal("mark", mode())
            assert.are.equal("highlight", store.default_highlight_action)
            Meaning.setSelectMode(plugin, "panel")
            assert.are.equal("ask", store.default_highlight_action)
            assert.is_false(smart)
            assert.are.equal("panel", mode())
        end)

        it("uma ação que só o KOReader tem vale até a pessoa escolher aqui", function()
            plugin.ui[1] = fd
            Meaning.setSelectMode(plugin, "mark")
            store.default_highlight_action = "translate"
            local how, ko_only = Meaning.selectMode(plugin)
            assert.are.equal("ask", how)
            assert.are.equal("translate", ko_only)
            assert.is_false(smart)
            smart = true
            assert.are.equal("mark", mode())
            assert.are.equal("highlight", store.default_highlight_action)
            store.default_highlight_action = "search"
            mode()
            Meaning.setSelectMode(plugin, "ask")
            assert.are.equal("ask", store.default_highlight_action)
        end)

        it("na primeira vez, basta um deles marcar na hora", function()
            plugin.ui[1], store[Meaning.KEY_SELECT] = fd, "mark"
            assert.are.equal("mark", mode())
            assert.is_true(smart)
            store[Meaning.KEY_SELECT], store[Meaning.SYNC_SMART] = "panel", nil
            assert.are.equal("mark", mode())
        end)

        it("mudou em um, muda no outro; ao desligar lá, volta a escolha de antes", function()
            plugin.ui[1], store[Meaning.KEY_SELECT] = fd, "panel"
            assert.are.equal("panel", mode())
            Meaning.setSelectMode(plugin, "mark")
            assert.is_true(smart)
            smart = false
            assert.are.equal("panel", mode())
            smart = true
            assert.are.equal("mark", mode())
            Meaning.setSelectMode(plugin, "ask")
            assert.is_false(smart)
            assert.are.equal("ask", mode())
        end)

        it("na pausa, o dele para e o nosso continua", function()
            package.loaded["logger"].warn = function() end
            plugin.ui[1], smart, store["floatingdictionary_smart_highlight_enabled"] = fd, true, true
            Meaning.install(plugin) -- faltam as outras funções dele: pausa
            assert.is_true(Meaning.paused)
            assert.is_false(fd:isSmartHighlightEnabled())
            assert.are.equal("mark", mode())
            assert.is_true(smart)
        end)

        it("mudou aqui com o FloatDict ausente: ele acompanha quando volta", function()
            plugin.ui[1] = fd
            Meaning.setSelectMode(plugin, "mark")
            plugin.ui[1] = nil
            Meaning.setSelectMode(plugin, "ask")
            plugin.ui[1] = fd
            assert.are.equal("ask", mode())
            assert.is_false(smart)
        end)
    end)

    describe("FloatDict que mudou:", function()
        local calls, button
        -- Um FloatDict sem a função `missing`, com o Smart Highlight ligado.
        local function open(missing)
            calls = {}
            local fd = { path = "/nao/existe", cascade_history = { 1 },
                createSmartHighlight = function() calls[#calls + 1] = "smart" end,
                isSmartHighlightEnabled = function() return true end,
                setSmartHighlightEnabled = function() end,
                closeAllCards = function() end,
                buildPreviewPayload = function() return "janelinha" end,
                addSelectionToWordReview = function() calls[#calls + 1] = "lista"; return "ok" end,
                restoreSelection = function() return plugin.ui.highlight end }
            if missing then fd[missing] = nil end
            plugin.ui[1] = fd
            plugin.ui.dictionary = { addToDictButtons = function(_s, b) button = b end }
            plugin.path = "."
            package.loaded["ui/widget/dictquicklookup"] = {}
            Meaning.install(plugin)
            package.loaded["ui/widget/dictquicklookup"] = nil
            return fd
        end
        local function button_shown() return button.show_func({ highlight = {} }) end

        before_each(function()
            package.loaded["logger"].warn = function() end
            plugin.ui.document = {}
            plugin.markDirect = function() calls[#calls + 1] = "nosso"; return true end
            store["floatingdictionary_smart_highlight_enabled"] = true
        end)

        it("sem mudança, não avisa, e o nosso botão fica escondido", function()
            local fd = open()
            assert.is_false(Meaning.paused)
            assert.is_false(button_shown())
            assert.is_true(fd:isSmartHighlightEnabled())
            assert.are.equal(0, #shown)
        end)

        it("falta uma função: pausa, avisa uma vez, e o nosso botão volta", function()
            for _i, name in ipairs({ "buildPreviewPayload", "addSelectionToWordReview", "restoreSelection" }) do
                Meaning.paused, shown, store[Meaning.KEY_WARNED] = false, {}, nil
                local fd = open(name)
                assert.is_true(Meaning.paused, name)
                assert.are.equal("fd_paused", shown[1].text)
                assert.is_true(button_shown())
                assert.is_false(fd:isSmartHighlightEnabled())
                Meaning.paused = false -- o KOReader reiniciou: a mesma versão não avisa de novo
                open(name)
                assert.are.equal(1, #shown)
            end
        end)

        it("um erro na nossa parte não atrapalha a janelinha dele", function()
            local fd = open()
            fd.cascade_history = 5
            assert.are.equal("janelinha", fd:buildPreviewPayload("lorem", { definition = "x" }))
            assert.is_true(Meaning.paused)
            assert.are.equal("ok", fd:addSelectionToWordReview("lorem", "x"))
            assert.are.equal(0, #ann)
        end)

        it("na pausa, a pessoa pode liberar o Smart Highlight, e a opção dele não muda", function()
            local fd = open("restoreSelection")
            assert.is_false(fd:isSmartHighlightEnabled())
            Meaning.fdMenuItem(plugin).sub_item_table[2].callback()
            assert.is_true(fd:isSmartHighlightEnabled())
            fd:createSmartHighlight({})
            assert.are.same({ "smart" }, calls)
            assert.is_true(store["floatingdictionary_smart_highlight_enabled"])
        end)

        it("só o Smart Highlight mudou: avisa, segura se der, e o Save continua", function()
            package.loaded["konnotation/i18n"].tr = function(k, _v, more) return k .. (more or "") end
            package.loaded["konnotation/meaning"] = nil
            Meaning = require("konnotation/meaning")
            store[Meaning.KEY_SAVE] = true
            for name, line in pairs({ createSmartHighlight = "fd_smart_hold", isSmartHighlightEnabled = "fd_smart_off" }) do
                Meaning.smart_changed, shown, store[Meaning.KEY_WARNED_SMART] = false, {}, nil
                local fd = open(name)
                assert.is_false(Meaning.paused)
                assert.are.equal("fd_smart_changed\n" .. line, shown[1].text)
                if name == "createSmartHighlight" then assert.is_false(fd:isSmartHighlightEnabled()) end
                plugin.ui.highlight.selected_text = { text = "lorem", pos0 = name }
                fd:buildPreviewPayload("lorem", { definition = "um texto" })
                fd:addSelectionToWordReview("lorem", "x")
                assert.are.equal("um texto", ann[#ann].note)
            end
            -- Quem não usa o Smart Highlight não vê aviso nenhum.
            Meaning.smart_changed, shown, store[Meaning.KEY_WARNED_SMART] = false, {}, nil
            store["floatingdictionary_smart_highlight_enabled"] = nil
            open("createSmartHighlight")
            assert.are.equal(0, #shown)
        end)

        it("Smart Highlight com erro na hora de marcar: avisa e não marca no padrão do KOReader", function()
            local fd = open()
            plugin.markDirect = function() error("mudou") end
            assert.is_true(fd:createSmartHighlight({}))
            assert.are.same({}, calls)
            assert.are.equal("fd_smart_changed", shown[1].text)
            assert.is_false(fd:isSmartHighlightEnabled())
        end)

        it("a pausa vale para o próximo livro aberto", function()
            open("restoreSelection")
            local fd = open()
            assert.is_false(fd:isSmartHighlightEnabled())
            fd:addSelectionToWordReview("lorem", "x")
            assert.are.same({ "lista" }, calls)
            assert.are.equal(1, #shown)
        end)
    end)

    it("“Aplicar a todos os destaques” pula as palavras guardadas, só com a opção ligada", function()
        local h = plugin.ui.highlight
        local function apply() for _i, a in ipairs(ann) do if a.drawer then a.drawer, a.color = "lighten", "yellow" end end end
        h.addToMainMenu = function(_s, items)
            items.highlight_options = { sub_item_table = { { text = "Apply current style and color to all highlights",
                callback = function() shown[#shown + 1] = { ok_callback = apply } end } } }
        end
        ann[1] = { drawer = "underscore", color = "kn_word" }
        ann[2] = { drawer = "invert", color = "red" }
        Meaning.shield(plugin, h)
        local items = {}
        h:addToMainMenu(items)
        local run = items.highlight_options.sub_item_table[1].callback
        run(); shown[#shown].ok_callback()
        assert.are.same({ drawer = "underscore", color = "kn_word" }, ann[1])
        assert.are.equal("lighten", ann[2].drawer)
        store[Meaning.KEY] = false
        run(); shown[#shown].ok_callback()
        assert.are.equal("yellow", ann[1].color)
    end)

    it("tem nome próprio em qualquer preset e não aparece em nenhuma lista", function()
        local p = assert(Preset.normalize{ format = 1, id = "x", name = { pt = "x" }, types = {
            { slot = 2, name = { pt = "senti" }, labels = { { color = "lilac", label = { pt = "amei" } } } } } })
        local t, l = Preset.resolve(p, "underscore", "kn_word_fd")
        assert.are.equal("Significado", Preset.text(t.name, "pt"))
        assert.are.equal("FloatDict", Preset.text(l.label, "pt"))
        assert.are.equal("senti", Preset.text(Preset.resolve(p, "underscore", "purple").name, "pt"))
        for _i, e in ipairs(Preset.enabledTypes(p)) do assert.is_nil(e.word) end
        for _i, m in ipairs(Preset.MASKS or {}) do assert.are_not.equal("word", m) end
        for id in pairs(Preset.WORDS) do assert.is_nil(require("konnotation/palette").byId(id)) end
    end)

    it("fica de fora do Ajustar destaques e da conta de nomes que mudam", function()
        local Helper = require("konnotation/helper_model")
        local list = { { drawer = "underscore", color = "kn_word", datetime = "1" }, { drawer = "underscore", color = "purple", datetime = "2" } }
        assert.are.equal(1, #Helper.new{ annotations = list }.items)
        local Store = require("konnotation/store")
        local function pr(n) return assert(Preset.normalize{ format = 1, id = n, name = { pt = n }, types = {
            { slot = 2, name = { pt = n }, labels = { { color = "lilac", label = { pt = n } } } } } }) end
        assert.are.equal(1, Store.countRenamed(list, pr("a"), pr("b"), "pt"))
    end)

    it("a cor dela é conhecida, e volta se o BookOrbit devolver amarelo", function()
        local Memory = require("konnotation/memory")
        local mem = Memory.new({ readSetting = function() end })
        local a = { drawer = "underscore", color = "kn_word", datetime = "1", pos0 = "a" }
        assert.are.equal(0, Memory.unknownColors({ a }))
        mem:remember("m", "t", "p", { a })
        local back = { drawer = "underscore", color = "yellow", datetime = "1", pos0 = "a" }
        assert.is_true(mem:restoreItem(mem:book("m"), back, function() end))
        assert.are.equal("kn_word", back.color)
    end)

    it("no Zen, o botão vai escrito numa linha embaixo da barra de ícones; sem o Zen, nada muda", function()
        local rows
        local DQL = { buildButtonLayout = function() return rows end }
        local was = package.loaded["ui/widget/dictquicklookup"]
        package.loaded["ui/widget/dictquicklookup"] = DQL
        local pool = {}
        local dictionary = { _dict_buttons = pool, addToDictButtons = function(_s, spec) pool[spec.id] = spec end }
        Meaning.register{ path = "", ui = { dictionary = dictionary, document = {} } }
        package.loaded["ui/widget/dictquicklookup"] = was
        local id, spec = next(pool)
        local w = { highlight = {}, ui = { dictionary = dictionary } }
        rows = { { { id = "highlight", icon = "lookup.highlight" }, { id = "search", icon = "lookup.search" } }, { { id = "outro", text = "x" } } }
        local got = DQL.buildButtonLayout(w)
        assert.equals(3, #got)
        assert.equals(2, #got[1])
        assert.equals(id, got[3][1].id)
        assert.equals(spec.text, got[3][1].text)
        assert.is_nil(got[3][1].icon)
        local used
        spec.callback = function(p) used = p end
        got[3][1].callback()
        assert.equals(w, used)
        assert.equals(3, #DQL.buildButtonLayout(w)) -- já está lá: não repete
        rows = { { { id = "highlight", text = "Destaque" } } }
        assert.equals(1, #DQL.buildButtonLayout(w)) -- a janela normal do KOReader já traz o dela
    end)
end)
