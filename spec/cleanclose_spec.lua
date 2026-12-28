-- A limpeza da tela ao fechar as janelas do plugin.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("cleanclose.lua", function()
    local Clean, timers, painted, top, setting, old_ui, old_settings
    local function area(n) return { n = n, copy = function(a) return a end } end
    local function tick()
        local now = timers
        timers = {}
        for _i, f in ipairs(now) do f() end
    end

    before_each(function()
        timers, painted, top, setting = {}, {}, { name = "ReaderUI" }, nil
        old_ui, old_settings = package.loaded["ui/uimanager"], _G.G_reader_settings
        package.loaded["ui/uimanager"] = {
            scheduleIn = function(_s, _t, f) timers[#timers + 1] = f end,
            getTopmostVisibleWidget = function() return top end,
            setDirty = function(_s, w, mode, a) painted[#painted + 1] = { w, mode, a.n } end,
        }
        _G.G_reader_settings = { readSetting = function() return setting end }
        package.loaded["konnotation/cleanclose"] = nil
        Clean = require("konnotation/cleanclose")
    end)
    after_each(function()
        package.loaded["ui/uimanager"], _G.G_reader_settings = old_ui, old_settings
        package.loaded["konnotation/cleanclose"] = nil
    end)

    it("já vem ligada e pisca só o lugar da janela, uma vez", function()
        Clean.wipe({ area(1) })
        assert.are.equal(0, #painted)
        tick()
        assert.are.same({ { nil, "flashui", 1 } }, painted)
        tick()
        assert.are.equal(1, #painted)
    end)

    it("quando uma janela leva a outra, espera a última e limpa todas", function()
        top = { name = "konnotation_stickereditor" }
        Clean.wipe({ area(1) })
        tick()
        assert.are.equal(0, #painted)
        top = { name = "ReaderUI" }
        Clean.wipe({ area(2), area(3) })
        tick()
        assert.are.equal(3, #painted)
    end)

    it("o seletor de emoji limpa por cima da nota", function()
        top = { name = "nota" }
        Clean.wipe({ area(1) }, true)
        tick()
        assert.are.equal(1, #painted)
    end)

    it("desligada, não pisca nada", function()
        setting = false
        Clean.wipe({ area(1) })
        assert.are.equal(0, #timers)
    end)
end)
