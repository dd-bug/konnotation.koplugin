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
    it("ao abrir o livro: a margem do KOReader não parece mudada à mão, e a mudada de verdade vale", function()
        -- O KOReader só conhece a margem dele (20); a do plugin (70) volta antes de arrumar o texto.
        assert.same({ 70, 20 }, Margin.opening({ 20, 20 }, { 20, 20 }, { 70, 20 }))
        assert.same({ 30, 20 }, Margin.opening({ 30, 20 }, { 20, 20 }, { 70, 20 }))
        assert.same({ 20, 20 }, Margin.opening({ 20, 20 }, nil, nil))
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
    describe("tirar figurinhas", function()
        local box
        local M, before, back, anns, need, answer, p, doc, shown = Margin.methods, nil, nil, nil, nil, nil, nil, nil, nil
        before_each(function()
            before, back = _G.G_reader_settings, true
            _G.G_reader_settings = {
                readSetting = function() end,
                nilOrTrue = function() return true end,
                isTrue = function(_s, k) return k == Margin.KEY_BACK and back end,
            }
            shown = 0
            package.loaded["konnotation/notice"] = { Ask = { new = function(_s, o) return o end } }
            package.loaded["ui/uimanager"] = { show = function(_s, w) shown, box = shown + 1, w end }
            anns, need = { { note = "x", kn_sticker = { side = "left" } } }, { left = 85 }
            answer = { sides = { left = "room", right = "room" }, left = 85, right = 115 }
            doc = { [Margin.KEY] = answer, [Margin.KEY_ORIG] = { 20, 20 } }
            p = setmetatable({
                ui = { annotation = { annotations = anns }, document = { file = "livro" .. tostring(anns) },
                    doc_settings = {
                        readSetting = function(_s, k) return doc[k] end,
                        saveSetting = function(_s, k, v) doc[k] = v end,
                        delSetting = function(_s, k) doc[k] = nil end,
                    } },
                bookMargins = function() return { 85, 115 } end,
                symbolNeed = function() end,
                stickerOf = function() return {} end,
                stickerNeeds = function() return need end,
            }, { __index = M })
        end)
        after_each(function()
            _G.G_reader_settings = before
            package.loaded["konnotation/notice"], package.loaded["ui/uimanager"] = nil, nil
        end)

        it("nada muda na hora: a margem do lado vazio volta quando o livro abre de novo", function()
            p:rememberStickerRelease()
            assert.equals(answer, doc[Margin.KEY])
            p:applyStickerRelease()
            assert.same({ sides = { left = "room", right = "room" }, left = 85 }, doc[Margin.KEY])
            assert.is_nil(doc[Margin.KEY_NEXT])
        end)
        it("o KOReader recarregou o livro sozinho: ainda não volta", function()
            p:rememberStickerRelease()
            p:onPreserveCurrentSession()
            p:applyStickerRelease()
            assert.equals(answer, doc[Margin.KEY])
            p:applyStickerRelease() -- agora abriu de verdade
            assert.is_nil(doc[Margin.KEY].right)
        end)
        it("a figurinha ficou menor: da próxima vez, a margem abre só o que ela pede", function()
            need = { left = 55 }
            assert.equals(55, (p:stickerRelease()).left)
        end)
        it("avisa uma vez por lado, e só se a margem for mesmo voltar", function()
            assert.is_true(p:tellStickerRelease())
            assert.is_false(p:tellStickerRelease())
            table.remove(anns)
            p.symbolNeed = function() return 85 end -- os símbolos pedem a mesma margem
            assert.is_false(p:tellStickerRelease())
            assert.equals(1, shown)
        end)
        it("a pessoa desiste no aviso: a margem continua aberta neste livro", function()
            p:rememberStickerRelease()
            assert.is_true(p:tellStickerRelease())
            box.ok_callback()
            p:rememberStickerRelease()
            p:applyStickerRelease()
            assert.equals(115, doc[Margin.KEY].right)
            assert.is_false(p:stickerGoesBack())
            assert.is_false(p:tellStickerRelease())
        end)
        it("com figurinha dos dois lados, ou ainda sem o lugar dela, nada volta", function()
            anns[2] = { note = "x", kn_sticker = { side = "right" } }
            need.right = 115
            assert.is_nil((p:stickerRelease()))
            anns[2] = { note = "x" } -- veio da sincronização
            assert.is_nil((p:stickerRelease()))
        end)
        it("o padrão é a margem continuar aberta, e a resposta do livro vale mais que a de todos", function()
            back = false
            assert.is_nil((p:stickerRelease()))
            assert.is_false(p:tellStickerRelease())
            answer.back = true
            assert.is_not_nil((p:stickerRelease()))
        end)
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
        size, cx, limited = Margin.fit(3, 1, 40, 570, 600, 590, 5) -- menor que P, mas cabe
        assert.same({ 0.5, 585, true }, { size, cx, limited })
        size, cx, limited = Margin.fit(1, 1, 40, 590, 600, 598, 5) -- margem muito fina: usa ela toda
        assert.same({ 0.25, 595, true }, { size, cx, limited })
        size, cx, limited = Margin.fit(2, 1, 40, 600, 600, 600, 5) -- sem margem: não age
        assert.same({ 2, 600, false }, { size, cx, limited })
    end)
end)
