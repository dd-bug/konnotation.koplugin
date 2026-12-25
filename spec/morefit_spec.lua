package.path = "konnotation.koplugin/?.lua;" .. package.path
local MoreFit = require("konnotation/morefit")

describe("quantos botões cabem no Mais", function()
    it("uma linha, se couber; senão, duas parecidas", function()
        assert.are.same({ 3 }, MoreFit.split({ 30, 30, 30 }, 110, 10))
        assert.are.same({ 2, 2 }, MoreFit.split({ 30, 30, 30, 30 }, 110, 10))
        assert.are.same({ 1, 3 }, MoreFit.split({ 100, 30, 30, 20 }, 110, 10))
        assert.is_nil(MoreFit.split({ 100, 100, 100 }, 110, 10))
        assert.are.same({}, MoreFit.split({}, 110, 10))
    end)

    it("textos curtos: cabem mais; compridos: menos, e o Outros sempre tem lugar", function()
        local short, long = {}, {}
        for i = 1, 9 do short[i], long[i] = 20, 60 end
        assert.are.equal(7, MoreFit.count(short, 20, true, 110, 10))
        assert.are.equal(1, MoreFit.count(long, 60, true, 110, 10))
        assert.are.equal(3, MoreFit.count({ 30, 30, 30 }, 30, false, 110, 10)) -- todos cabem: sem Outros
        assert.are.equal(2, MoreFit.count({ 500, 30 }, 30, true, 110, 10)) -- maior que a linha: ocupa uma só para ele
        assert.are.equal(0, MoreFit.count({}, 30, true, 110, 10))
    end)
end)
