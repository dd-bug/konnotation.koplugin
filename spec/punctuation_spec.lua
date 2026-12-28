-- As setas de Início e Fim levam a pontuação colada na palavra.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("pontuação nas setas de Início e Fim", function()
    local P = require("konnotation/punctuation")

    -- Um documento de mentira: posições são números, de 1 até o fim do texto + 1.
    local function document(text)
        local c = {}
        for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do c[#c + 1] = ch end
        local function word(i) return c[i] ~= nil and c[i]:match("^[%w\195]") ~= nil end
        local D = {}
        D.__index = D
        function D:getNextVisibleChar(p) if p <= #c then return p + 1 end end
        function D:getPrevVisibleChar(p) if p > 1 then return p - 1 end end
        function D:getTextFromXPointers(a, b) return table.concat(c, "", a, b - 1) end
        function D:getNextVisibleWordEnd(p) for i = p + 1, #c + 1 do if word(i - 1) and not word(i) then return i end end end
        function D:getPrevVisibleWordEnd(p) for i = p - 1, 2, -1 do if word(i - 1) and not word(i) then return i end end end
        function D:getNextVisibleWordStart(p) for i = p + 1, #c do if word(i) and not word(i - 1) then return i end end end
        function D:getPrevVisibleWordStart(p) for i = p - 1, 1, -1 do if word(i) and not word(i - 1) then return i end end end
        return setmetatable({}, D), #c + 1
    end

    -- Os trechos depois de cada toque.
    local function taps(text, side, dirs, from, to)
        local doc, last = document(text)
        local a, b, out = from or 1, to or last, {}
        for _i, dir in ipairs(dirs) do
            P.with(doc, side, function()
                if side == 1 then b = (dir == 1 and doc:getNextVisibleWordEnd(b) or dir == -1 and doc:getPrevVisibleWordEnd(b)) or b
                else a = (dir == 1 and doc:getNextVisibleWordStart(a) or dir == -1 and doc:getPrevVisibleWordStart(a)) or a end
            end)
            out[#out + 1] = doc:getTextFromXPointers(a, b)
        end
        assert.is_nil(next(doc)) -- o documento volta a ser como era
        return out
    end

    it("encurtar no Fim: a pontuação fica, e o toque seguinte tira só ela", function()
        assert.same({ "Chegou cedo, sorriu e", "Chegou cedo, sorriu", "Chegou cedo,", "Chegou cedo", "Chegou" },
            taps("Chegou cedo, sorriu e entrou", 1, { -1, -1, -1, -1, -1 }))
    end)
    it("aumentar no Fim: leva o ponto e as aspas que fecham", function()
        assert.same({ "“Bom dia!”", "“Bom dia!” Ela" }, taps("“Bom dia!” Ela sorriu", 1, { 1, 1 }, 1, 5))
    end)
    it("no Início: leva as aspas e o ¿ que abrem", function()
        assert.same({ "“Bom dia", "Bom dia", "dia" }, taps("Ela disse “Bom dia", 0, { 1, 1, 1 }, 5))
        assert.same({ "¿Vienes" }, taps("Hola ¿Vienes", 0, { -1 }, 13))
    end)
    it("em francês, o espaço que não quebra a linha não atrapalha", function()
        assert.same({ "«\194\160Bonjour\194\160»" }, taps("«\194\160Bonjour\194\160» dit", 1, { -1 }))
    end)
    it("apóstrofo e número no meio da palavra não são pontuação", function()
        assert.same({ "copo d" }, taps("copo d’água", 1, { -1 }))
        assert.same({ "custa 3" }, taps("custa 3,50", 1, { -1 }))
        assert.same({ "fim." }, taps("fim.2 Depois", 1, { 1 }, 1, 2)) -- número de nota de rodapé
    end)
    it("se algo der errado, o documento volta ao normal e o erro aparece", function()
        local doc = document("a b")
        assert.has_error(function() P.with(doc, 1, function() error("x", 0) end) end, "x")
        assert.is_nil(next(doc))
    end)
end)
