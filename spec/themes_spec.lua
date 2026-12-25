package.path = "konnotation.koplugin/?.lua;" .. package.path
local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Themes = require("konnotation/themes")

describe("temas de cores", function()
    local saved, old
    before_each(function()
        old, saved = rawget(_G, "G_reader_settings"), {}
        _G.G_reader_settings = {
            readSetting = function(_s, k) return saved[k] end,
            saveSetting = function(_s, k, v) saved[k] = v end,
            delSetting = function(_s, k) saved[k] = nil end,
        }
        I18n.setLang("pt")
    end)
    after_each(function() _G.G_reader_settings = old; I18n.setLang(nil) end)

    it("são nove, com dez tons, dez nomes e todos os textos em todos os idiomas", function()
        assert.are.equal(9, #Themes.list)
        for _i, lang in ipairs({ "pt", "en", "es", "fr", "it" }) do
            I18n.setLang(lang)
            for _j, t in ipairs(Themes.list) do
                local seen = {}
                for i, hex in ipairs(Themes.colors(t.id)) do
                    assert.truthy(hex:match("^#%x%x%x%x%x%x$"), t.id)
                    local name = Themes.nameAt(t.id, i)
                    assert.is_nil(seen[name], t.id .. " " .. name)
                    seen[name] = true
                    local letters = select(2, name:gsub("[^\128-\191]", "")) -- letras, não bytes
                    assert.is_true(letters <= Themes.MAX_NAME, name .. ": " .. letters .. " letras")
                end
                for _k, s in ipairs({ "_style", "_good", "_care", "_text" }) do
                    assert.are_not.equal("th_" .. t.id .. s, I18n.tr("th_" .. t.id .. s))
                end
                local marks = {}
                for _k, w in ipairs(Themes.words(I18n.tr("th_" .. t.id .. "_text"))) do
                    assert.is_nil(w.text:find("[%[%]|]"), w.text)
                    if w.mark then marks[w.mark] = true end
                end
                assert.is_true(next(marks) ~= nil)
            end
        end
    end)

    it("Wonderland sem troca não impõe nada; com troca, só mexe na ordem", function()
        assert.is_nil(Themes.tones())
        local o = Themes.plainOrder()
        o[1], o[2] = 2, 1
        Themes.choose("wonderland", o)
        local tones = Themes.tones()
        assert.are.equal(Palette.byKey("orange").hex, tones.red)
        assert.are.equal(Palette.byKey("red").hex, tones.orange)
        Themes.choose("wonderland", Themes.plainOrder())
        assert.is_nil(Themes.tones())
        assert.is_nil(next(saved))
    end)

    it("duas cores trocadas viram o tema personalizado, que não entra na lista", function()
        local o = Themes.plainOrder()
        o[1], o[9] = 9, 1
        Themes.choose("moby", o)
        local now = Themes.current()
        assert.are.equal("custom", now.id)
        assert.are.equal("Tema personalizado", now.name)
        assert.are.equal("moby", now.base)
        assert.are.equal("#668399", Themes.tones().red)
        for _i, t in ipairs(Themes.list) do assert.are_not.equal("custom", t.id) end
        assert.are.same(Themes.plainOrder(), Themes.order("moby"))
        -- Trocar de volta: são as cores de um tema pronto, e ele volta.
        Themes.choose("custom", o)
        assert.are.equal("moby", Themes.current().id)
        assert.is_nil(saved[Themes.KEY_CUSTOM])
    end)

    it("escolher um tema pronto tira as cores personalizadas", function()
        local o = Themes.plainOrder()
        o[1], o[2] = 2, 1
        Themes.choose("oz", o)
        Themes.rename("custom", 1, Themes.plainOrder(), "sol")
        Themes.choose("wonderland")
        assert.is_nil(next(saved))
        assert.is_nil(Themes.get("custom"))
    end)

    it("uma troca guardada por uma versão antiga vira o personalizado; uma ordem estragada é ignorada", function()
        local o = Themes.plainOrder()
        o[1], o[2] = 2, 1
        saved[Themes.KEY], saved[Themes.KEY_ORDER] = "moby", { moby = o, oz = o }
        Themes.settle()
        assert.are.equal("custom", Themes.current().id)
        assert.are.equal("#055768", Themes.tones().red)
        assert.are.same({ oz = o }, saved[Themes.KEY_ORDER])
        saved[Themes.KEY_ORDER] = { moby = { 1, 1, 2 } }
        assert.are.same(Themes.plainOrder(), Themes.order("moby"))
        saved[Themes.KEY_CUSTOM] = { colors = { "#123456", "x" } } -- estragado: vale o Wonderland
        assert.are.equal("wonderland", Themes.current().id)
    end)

    it("a cor usa o nome do tema, e o nome dado pela pessoa vai junto com o tom", function()
        assert.are.equal("vermelho", Themes.colorName("red"))
        Themes.choose("moby", Themes.plainOrder())
        assert.are.equal("marinho", Themes.colorName("red"))
        Themes.rename("moby", 1, Themes.plainOrder(), " mar fundo ")
        assert.are.equal("mar fundo", Themes.colorName("red"))
        local o = Themes.plainOrder()
        o[1], o[2] = 2, 1
        Themes.choose("moby", o)
        assert.are.equal("petróleo", Themes.colorName("red"))
        assert.are.equal("mar fundo", Themes.colorName("orange"))
        I18n.setLang("en")
        assert.are_not.equal("petróleo", Themes.colorName("red")) -- o nome de fábrica segue o idioma
        I18n.setLang("pt")
        Themes.rename("custom", 2, Themes.plainOrder(), "")
        assert.are.equal("marinho", Themes.colorName("orange"))
        saved.konnotation_color_symbols = "figures" -- com os símbolos, valem as cores do plugin
        assert.are.equal("vermelho", Themes.colorName("red"))
    end)

    it("o rótulo sem nome próprio mostra o nome da cor no tema; o arquivo guarda o de fábrica", function()
        local Preset = require("konnotation/preset")
        local l = { en = "red", pt = "vermelho" }
        assert.are.equal("vermelho", Preset.text(l, "pt"))
        Themes.choose("moby", Themes.plainOrder())
        assert.are.equal("marinho", Preset.text(l, "pt"))
        assert.are.equal("vermelho", l.pt)
        assert.are.equal("vermelho", Preset.text({ pt = "vermelho" }, "pt")) -- escrito pela pessoa
        saved.konnotation_color_symbols = "figures"
        assert.are.equal("vermelho", Preset.text(l, "pt"))
    end)

    it("a pontuação depois de uma marca fica colada nela", function()
        local w = Themes.words("Lorem [ipsum dolor|2], sit.")
        assert.are.same({ "Lorem", "ipsum", "dolor", ",", "sit." }, { w[1].text, w[2].text, w[3].text, w[4].text, w[5].text })
        assert.is_true(w[4].glue)
        assert.is_false(w[5].glue)
        assert.are.equal(2, w[3].mark)
    end)
end)
