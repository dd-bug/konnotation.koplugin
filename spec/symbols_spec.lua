-- Símbolos das cores: um símbolo fixo por cor, em três conjuntos.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("símbolos das cores", function()
    local Symbols, Palette, value, before
    setup(function()
        before = _G.G_reader_settings
        _G.G_reader_settings = { readSetting = function() return value end }
        Symbols, Palette = require("konnotation/symbols"), require("konnotation/palette")
    end)
    teardown(function() _G.G_reader_settings = before end)

    it("cada cor tem um arquivo em cada conjunto, sem repetir", function()
        for _i, set in ipairs(Symbols.SETS) do
            local seen = {}
            for _j, slot in ipairs(Palette.slots) do
                local f = assert(io.open("konnotation.koplugin/icons/" .. Symbols.icon(slot.id, set) .. ".svg"))
                local svg = f:read("*a"); f:close()
                assert.is_nil(seen[svg], set .. " " .. slot.key)
                seen[svg] = true
            end
        end
    end)

    it("desligado, fica o ícone da categoria; ligado, entra o da cor", function()
        local own = { kind = "tag", text = "?!" }
        value = nil
        assert.are.equal(own, Symbols.margin(own, "red"))
        value = "shapes"
        assert.are.same({ kind = "icon", icon = "color-shapes-lilac" }, Symbols.margin(own, "purple"))
        assert.are.same({ kind = "icon", icon = "color-shapes-pink" }, Symbols.margin(nil, "pink"))
        -- Um destaque sem cor do plugin fica sem símbolo: o da categoria poderia parecer o de outra cor.
        assert.is_nil(Symbols.margin(own, "outra_cor"))
        assert.is_nil(Symbols.margin(own, nil))
        value = "nao_existe"
        assert.is_nil(Symbols.current())
    end)

    it("à noite, na margem, só as figuras levam o contorno do painel", function()
        for set, yes in pairs({ figures = true, shapes = false, colorsym = false }) do
            value = set
            assert.are.equal(yes, Symbols.outlinedAtNight())
        end
        value = nil
        assert.is_false(Symbols.outlinedAtNight())
    end)

    it("os nomes existem nos dois idiomas", function()
        for _i, lang in ipairs({ "pt", "en" }) do
            local f = io.open("konnotation.koplugin/lang/" .. lang .. ".json"); local t = f:read("*a"); f:close()
            for _j, k in ipairs({ "menu", "help", "off", unpack(Symbols.SETS) }) do
                assert.is_not_nil(t:find('"sym_' .. k .. '"', 1, true), lang .. " " .. k)
            end
        end
    end)

    it("experimentar um conjunto não grava nada, e volta ao que era mesmo com erro", function()
        local before = Symbols.current()
        assert.equal("shapes", Symbols.trying("shapes", Symbols.current))
        assert.is_true(Symbols.trying(false, Symbols.current) == nil)
        assert.is_false(pcall(Symbols.trying, "shapes", error, "x"))
        assert.is_true(before == Symbols.current())
    end)
end)
