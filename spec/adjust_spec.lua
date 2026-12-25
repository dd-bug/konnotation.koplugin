-- O trecho com as palavras em volta, mostrado enquanto a pessoa ajusta o começo e o fim.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("palavras em volta do trecho", function()
    local Adjust
    local saved = {}
    setup(function()
        local mods = { ["ui/widget/textwidget"] = {}, ["util"] = { cleanupSelectedText = function(t) return t end },
            ["device"] = { screen = { scaleBySize = function(_s, x) return x end } } }
        for name, m in pairs(mods) do saved[name] = package.loaded[name] or false; package.loaded[name] = m end
        package.loaded["konnotation/adjust"] = nil
        Adjust = require("konnotation/adjust")
    end)
    teardown(function()
        for name, m in pairs(saved) do package.loaded[name] = m or nil end
        package.loaded["konnotation/adjust"] = nil
    end)

    local function around(before, text, after)
        local doc = { getPrevVisibleWordStart = function() return 1 end, getNextVisibleWordEnd = function() return 9 end,
            getTextFromXPointers = function(_s, a) return a == 1 and before or after end }
        return { Adjust.context({ highlight = { ui = { rolling = {}, document = doc } }, item = { pos0 = 4, pos1 = 6, text = text } }) }
    end

    it("o título do capítulo não entra", function()
        assert.are.same({ "É uma ", "verdade aceita", " por todos" }, around("1\nÉ uma v", "verdade aceita", "a por todos\nCapítulo 2"))
    end)

    it("no começo ou no fim do parágrafo, ficam as palavras do vizinho", function()
        assert.are.same({ "fim do outro. ", "Lorem ipsum.", " Dolor sit" }, around("fim do outro.\nL", "Lorem ipsum.", ".\nDolor sit"))
    end)
end)
