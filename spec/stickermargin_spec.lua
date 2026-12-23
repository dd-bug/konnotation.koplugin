package.path = "konnotation.koplugin/?.lua;" .. package.path
local Margin = require("konnotation/stickermargin")

describe("margem para as figurinhas", function()
    it("a conta dá as medidas de dd-bug", function()
        local want = { [18] = 60, [20] = 65, [22] = 70, [24] = 75, [26] = 80, [28] = 85 }
        for size, m in pairs(want) do assert.equals(m, Margin.need(size * 1.36, 2)) end
        assert.equals(40, Margin.need(22 * 1.36, 1))
    end)

    local STK = { left = 70, right = 70 }
    local SYM = { left = 50 }
    it("vale a maior, e desligar um não desfaz o outro", function()
        local to, orig = Margin.plan({ 20, 20 }, nil, nil, { SYM })
        assert.same({ { 50, 20 }, { 20, 20 } }, { to, orig })
        to, orig = Margin.plan(to, orig, to, { SYM, STK })
        assert.same({ { 70, 70 }, { 20, 20 } }, { to, orig })
        to, orig = Margin.plan(to, orig, to, { SYM })
        assert.same({ { 50, 20 }, { 20, 20 } }, { to, orig })
        to, orig = Margin.plan(to, orig, to, {})
        assert.same({ 20, 20 }, to)
        assert.is_nil(orig)
    end)
    it("nunca diminui e respeita o que a pessoa mudou à mão", function()
        local to, orig = Margin.plan({ 90, 100 }, nil, nil, { STK })
        assert.same({ 90, 100 }, to)
        assert.is_nil(orig)
        -- pôs 70/70, a pessoa mudou a direita para 30: desligar deixa os 30 dela
        assert.same({ 20, 30 }, (Margin.plan({ 70, 30 }, { 20, 20 }, { 70, 70 }, {})))
    end)
    it("cada resposta pede o seu lado", function()
        assert.same({ right = 70 }, Margin.wants({ side = "right", need = 70 }))
        assert.is_nil(Margin.wants({ side = "keep", need = 70 }))
        assert.is_nil(Margin.wants(nil))
    end)

    it("Caber na margem: encolhe, centraliza e nunca vai pro texto", function()
        local size, cx, limited = Margin.fit(3, 1, 40, 500, 600, 590, 5)
        assert.same({ 2.25, 550, true }, { size, cx, limited })
        size, cx, limited = Margin.fit(1, 1, 40, 500, 600, 598, 5) -- cabe: só não encosta
        assert.same({ 1, 575, false }, { size, cx, limited })
        size, cx, limited = Margin.fit(3, 1, 40, 570, 600, 590, 5) -- nem P cabe: não age
        assert.same({ 3, 590, false }, { size, cx, limited })
    end)
end)
