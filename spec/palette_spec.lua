-- Os tons escolhidos por dd-bug, iguais aos do patch de ImSoRight (o marrom é do plugin).
package.path = "konnotation.koplugin/?.lua;" .. package.path
local Palette = require("konnotation/palette")

describe("cores", function()
    it("o rosa do patch de ImSoRight é o nosso rosa, sem virar uma cor a mais", function()
        assert.are.equal("pink", Palette.byId("pink").key)
        assert.are.equal("olive", Palette.idFor("pink"))
        assert.are.equal(10, #Palette.slots)
    end)

    it("têm os tons decididos", function()
        local want = { red = "#FF7A7A", orange = "#FFB57D", yellow = "#FCE762", green = "#88FF77", turquoise = "#00FFEE",
            blue = "#86B9F7", lilac = "#C59CFF", pink = "#FFA1D9", brown = "#DEC1A3" }
        for key, hex in pairs(want) do assert.are.equal(hex, Palette.byKey(key).hex, key) end
    end)
end)
