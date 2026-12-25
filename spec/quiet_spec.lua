-- A janela de espessura do patch de sublinhados não aparece quando quem grava é o plugin.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("quiet.lua", function()
    local shown, UIManager, quiet
    before_each(function()
        shown = {}
        UIManager = setmetatable({}, { __index = { show = function(_s, w) shown[#shown + 1] = w end } })
        package.loaded["ui/uimanager"] = UIManager
        package.loaded["konnotation/quiet"] = nil
        quiet = require("konnotation/quiet")
    end)
    teardown(function() package.loaded["ui/uimanager"], package.loaded["konnotation/quiet"] = nil, nil end)
    local spin = { title_text = "Underline thickness", value_step = 1, value_max = 12 }

    it("segura só a janela de número, e depois tudo volta ao normal", function()
        local other = { text = "aviso" }
        local ok, r = quiet(function(v) UIManager:show(spin); UIManager:show(other); return v end, 7)
        assert.is_true(ok); assert.are.equal(7, r)
        assert.are.same({ other }, shown)
        UIManager:show(spin)
        assert.are.equal(2, #shown)
    end)

    it("volta ao normal mesmo com erro", function()
        assert.is_false((quiet(function() error("x") end)))
        UIManager:show(spin)
        assert.are.equal(1, #shown)
    end)
end)
