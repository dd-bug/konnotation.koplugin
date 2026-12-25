-- "Ajustar cores para leitura": a cor da pessoa só muda onde atrapalha.
package.path = "konnotation.koplugin/?.lua;" .. package.path
local Legible = require("konnotation/legible")
local Palette = require("konnotation/palette")

local function rgb(hex) return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) end

describe("ajustar cores para leitura", function()
    it("as cores do plugin não mudam de dia", function()
        for _i, s in ipairs(Palette.slots) do
            for _j, role in ipairs({ "fill", "pattern", "grid", "line", "strike", "frame" }) do
                local r, g, b = rgb(s.hex or "#CCCCCC")
                assert.is_false(select(4, Legible.fit(r, g, b, role, false)), s.key .. " " .. role)
            end
        end
    end)

    it("qualquer cor: a letra preta aparece no marca-texto e a cor aparece no papel", function()
        for r = 0, 255, 51 do for g = 0, 255, 51 do for b = 0, 255, 51 do
            local y = Legible.lum(Legible.fit(r, g, b, "fill", false))
            local name = r .. "," .. g .. "," .. b
            assert.is_true((y + 0.05) / 0.05 > 8, name)
            if math.max(r, g, b) - math.min(r, g, b) < 128 then assert.is_true(1.05 / (y + 0.05) > 1.3, name) end
            -- À noite, nenhuma linha some no preto.
            y = Legible.lum(Legible.fit(r, g, b, "line", true))
            assert.is_true((y + 0.05) / 0.05 > 3.9, name)
        end end end
    end)

    it("azul-marinho: clareia no marca-texto, fica igual no sublinhado, e continua azul", function()
        local r, g, b = rgb("#1A237E")
        assert.is_false(select(4, Legible.fit(r, g, b, "line", false)))
        assert.is_false(select(4, Legible.fit(r, g, b, "frame", false)))
        local r2, g2, b2, changed = Legible.fit(r, g, b, "fill", false)
        assert.is_true(changed)
        assert.is_true(b2 > r2 and b2 > g2)
        assert.is_true(select(4, Legible.fit(r, g, b, "line", true)))
    end)

    it("tom clarinho ganha cor; amarelo puro fica como está", function()
        local r, g, b = rgb("#FDE4EC")
        local r2, g2, b2 = Legible.fit(r, g, b, "line", false)
        assert.is_true(r2 - g2 > r - g)
        assert.is_true(Legible.lum(r2, g2, b2) < 0.46)
        r, g, b = rgb("#FFFF00")
        assert.is_false(select(4, Legible.fit(r, g, b, "fill", false)))
    end)

    it("letra branca só nas cores escuras; nas cores do plugin, preta", function()
        assert.is_true(Legible.lightInk(rgb("#1A237E")))
        assert.is_false(Legible.lightInk(rgb("#FFF9C4")))
        for _i, s in ipairs(Palette.slots) do
            assert.is_false(Legible.lightInk(rgb(s.hex or "#CCCCCC")), s.key)
        end
    end)

    it("nos botões, só a cor escura clareia, até a letra preta servir em todos", function()
        for r = 0, 255, 51 do for g = 0, 255, 51 do for b = 0, 255, 51 do
            local r2, g2, b2, changed = Legible.lighten(r, g, b)
            assert.is_false(Legible.lightInk(r2, g2, b2))
            assert.is_true(Legible.lum(r2, g2, b2) >= 0.35)
            if not changed then assert.are.same({ r, g, b }, { r2, g2, b2 }) end
        end end end
        assert.is_false(select(4, Legible.lighten(rgb("#FFF9C4"))))
    end)

    it("o código escolhido num patch é da pessoa; os de fábrica e os nossos, não", function()
        local red = Palette.byId("red")
        assert.is_true(Palette.isCustom(red, "#00897B"))
        assert.is_false(Palette.isCustom(red, "#ff3300"))
        assert.is_false(Palette.isCustom(red, "#FF7A7A"))
        assert.is_false(Palette.isCustom(red, nil))
    end)
end)
