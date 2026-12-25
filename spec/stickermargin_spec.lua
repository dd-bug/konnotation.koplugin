package.path = "konnotation.koplugin/?.lua;" .. package.path
local Margin = require("konnotation/stickermargin")

describe("margem para as figurinhas", function()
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

    it("cada lado tem a sua opção, e só o que abre espaço pede margem", function()
        local sides = { left = "room", right = "shrink" }
        assert.same({ left = 85 }, Margin.wants({ sides = sides, left = 85, right = 115 }))
        assert.is_nil(Margin.wants({ sides = sides })) -- ainda sem figurinha: a margem não muda
        assert.same({ left = 85, right = 115 }, Margin.wants({ sides = { left = "room", right = "room" }, left = 85, right = 115 }))
    end)
    it("as respostas antigas viram opções por lado", function()
        assert.same({ left = "room", right = "room" }, Margin.sides("both", true))
        assert.same({ left = "room", right = "shrink" }, Margin.sides({ side = "left", need = 70 }, true))
        assert.same({ left = "none", right = "room" }, Margin.sides("right", false))
        assert.same({ left = "shrink", right = "shrink" }, Margin.sides("keep", true))
        assert.is_nil(Margin.sides(nil, true))
    end)
    it("a margem volta quando sai a última figurinha do lado, e só dele", function()
        local M, saved = Margin.methods, nil
        local anns = { { note = "x", kn_sticker = { side = "left" } } }
        local before, back = _G.G_reader_settings, true
        _G.G_reader_settings = {
            nilOrTrue = function() return true end,
            isTrue = function(_s, k) return k == Margin.KEY_BACK and back end,
        }
        local p = setmetatable({
            ui = { annotation = { annotations = anns } },
            bookMargins = function() return { 85, 115 } end,
            stickerOf = function() return {} end,
            stickerAnswer = function() return { sides = { left = "room", right = "room" }, left = 85, right = 115 } end,
            saveStickerAnswer = function(_s, a) saved = a return true end,
        }, { __index = M })
        assert.is_true(p:releaseStickerMargin())
        assert.same({ sides = { left = "room", right = "room" }, left = 85 }, saved)
        saved = nil
        anns[2] = { note = "x", kn_sticker = { side = "right" } }
        assert.is_false(p:releaseStickerMargin())
        anns[2] = { note = "x" } -- veio da sincronização, ainda sem o lugar
        assert.is_false(p:releaseStickerMargin())
        assert.is_nil(saved)
        -- O padrão é desligado: a margem continua aberta.
        table.remove(anns)
        back = false
        assert.is_false(p:releaseStickerMargin())
        -- A resposta do livro vale mais que a de todos.
        p.stickerAnswer = function() return { sides = { left = "room", right = "room" }, left = 85, right = 115, back = true } end
        assert.is_true(p:releaseStickerMargin())
        assert.same({ sides = { left = "room", right = "room" }, left = 85, back = true }, saved)
        saved = nil
        _G.G_reader_settings = before
        assert.is_nil(saved)
    end)
    it("abre com folga dos dois lados, sem passar do limite", function()
        assert.equals(80, Margin.room(60, 30, 200))
        assert.equals(50, Margin.room(60, 30, 50))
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
