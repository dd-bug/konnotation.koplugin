package.path = "konnotation.koplugin/?.lua;" .. package.path
local I18n = require("konnotation/i18n")
local Palette = require("konnotation/palette")
local Themes = require("konnotation/themes")
local ColorSync = require("konnotation/colorsync")

describe("cores iguais aqui e nos outros plugins", function()
    local saved, old, real, there, writes, reset
    local function place(id)
        there[id] = { hex = {}, names = {} }
        return { id = id, find = function() return there[id] end,
            read = function(o, c) return o.hex[c], o.names[c] end,
            write = function(o, hex, names)
                writes = writes + 1
                o.hex, o.names = {}, {}
                for k, v in pairs(hex) do o.hex[k] = v:lower() end
                for k, v in pairs(names) do o.names[k] = v end
            end }
    end
    local function run()
        return ColorSync.run{ base = function(c) return Palette.byId(c).hex end, reset = function(ids) reset = ids end }
    end
    before_each(function()
        old, saved, there, writes, reset = rawget(_G, "G_reader_settings"), {}, {}, 0, nil
        _G.G_reader_settings = {
            readSetting = function(_s, k) return saved[k] end,
            saveSetting = function(_s, k, v) saved[k] = v end,
            delSetting = function(_s, k) saved[k] = nil end,
        }
        Themes.rev = Themes.rev + 1
        real = { unpack(ColorSync.SOURCES) }
        for i = #real, 1, -1 do ColorSync.SOURCES[i] = nil end
        ColorSync.SOURCES[1], ColorSync.SOURCES[2] = place("a"), place("b")
        I18n.setLang("pt")
    end)
    after_each(function()
        for i = 1, 3 do ColorSync.SOURCES[i] = real[i] end
        _G.G_reader_settings = old
        I18n.setLang(nil)
    end)

    it("sem nada mudado, nada é escrito lá", function()
        run()
        assert.are.equal(0, writes)
        assert.are.equal("wonderland", Themes.current().id)
    end)

    it("o tema escolhido aqui aparece lá; com o Wonderland, volta ao original", function()
        run()
        Themes.choose("moby")
        run()
        assert.are.equal("#232b62", there.a.hex.red)
        assert.are.equal("marinho", there.b.names.red)
        assert.is_nil(there.a.hex.kn_brown)
        -- A cor escrita lá agora não passa por original: o cartão do Wonderland continua com as dele.
        assert.are.equal(Palette.byId("red").hex, ColorSync.cleanBase(function(c) return there.a.hex[c] end)("red"))
        local n = writes
        run()
        assert.are.equal(n, writes)
        Themes.choose("wonderland")
        run()
        assert.is_nil(next(there.a.hex))
        assert.is_nil(next(there.b.names))
        assert.are.equal("#232B62", reset.red)
    end)

    it("uma cor trocada lá vira o tema personalizado, e vai para o outro também", function()
        Themes.choose("moby")
        run()
        there.a.hex.red = "#112233"
        assert.is_true(run())
        assert.are.equal("custom", Themes.current().id)
        assert.are.equal("#112233", Themes.tones().red)
        assert.are.equal("#055768", Themes.tones().orange)
        assert.are.equal("#112233", there.b.hex.red)
        there.b.hex.red = "#232b62" -- de volta às cores do tema pronto
        run()
        assert.are.equal("moby", Themes.current().id)
    end)

    it("um nome trocado muda só o nome", function()
        Themes.choose("moby")
        run()
        there.b.names.red = "Lorem"
        run()
        assert.are.equal("moby", Themes.current().id)
        assert.are.equal("Lorem", Themes.colorName("red"))
        assert.are.equal("Lorem", there.a.names.red)
    end)

    it("na primeira vez: cores de lá entram se aqui não há tema; se há, vale o daqui", function()
        there.a.hex.blue, there.a.names.blue = "#010203", "céu"
        run()
        assert.are.equal("custom", Themes.current().id)
        assert.are.equal("#010203", Themes.tones().blue)
        assert.are.equal(Palette.byKey("red").hex, Themes.tones().red)
        assert.are.equal("céu", Themes.colorName("blue"))
    end)

    it("apagar tudo lá volta às cores do plugin", function()
        Themes.choose("oz")
        run()
        there.a.hex, there.a.names = {}, {}
        run()
        assert.are.equal("wonderland", Themes.current().id)
        assert.is_nil(next(there.b.hex))
    end)

    it("com os símbolos das cores, ninguém muda", function()
        saved.konnotation_color_symbols = "figures"
        Themes.choose("oz")
        assert.is_false(run())
        assert.are.equal(0, writes)
    end)

    it("um plugin que dá erro fica de fora", function()
        ColorSync.SOURCES[1].read = function() error("mudou") end
        Themes.choose("oz")
        run()
        assert.are.equal("#ff2e63", there.b.hex.red)
    end)
end)
