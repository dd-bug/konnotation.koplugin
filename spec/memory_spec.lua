-- O que volta quando um livro é apagado e baixado de novo.
package.path = "konnotation.koplugin/?.lua;" .. package.path
local Memory = require("konnotation/memory")

local function settings()
    local s = { data = {} }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    function s:flush() self.flushes = (self.flushes or 0) + 1 end
    return s
end
local function has(note) return note ~= nil and note:find("figurinha", 1, true) ~= nil end
local function hl(o)
    local a = { datetime = "2026-01-01 10:00:00", drawer = "lighten", color = "yellow", pos0 = "/p[1].0", text = "Lorem ipsum" }
    for k, v in pairs(o or {}) do a[k] = v end
    return a
end

describe("memory.lua", function()
    local mem
    before_each(function() mem = Memory.new(settings()) end)

    it("devolve o marrom, a figurinha e o preset depois de o livro abrir vazio", function()
        local spot = { size = 2, rot = 15, dx = 1 }
        mem:remember("md5", "Livro|Autor", "meu", { hl{ color = "kn_brown", note = "[figurinha: a/b]", kn_sticker = spot } })
        mem:remember("md5", "Livro|Autor", "meu", {}) -- baixado de novo, ainda sem destaques
        local b = mem:book("md5")
        assert.are.equal("meu", b.preset)
        local a = hl{ note = "[figurinha: a/b]" }
        assert.is_true(mem:restoreItem(b, a, has))
        assert.are.equal("kn_brown", a.color)
        assert.are.same(spot, a.kn_sticker)
        assert.are_not.equal(b.items[1].sticker, a.kn_sticker) -- cópia, não a mesma tabela
    end)

    it("não mexe em outro destaque nem inventa figurinha", function()
        mem:remember("md5", nil, nil, { hl{ color = "kn_brown", kn_sticker = { size = 1 }, note = "figurinha" } })
        local b = mem:book("md5")
        assert.is_false(mem:restoreItem(b, hl{ datetime = "2026-01-02 10:00:00" }, has))
        assert.is_false(mem:restoreItem(b, hl{ pos0 = "/p[9].0", text = "outro" }, has))
        local a = hl{ color = "blue" } -- trocado de cor no site, e sem a figurinha
        assert.is_false(mem:restoreItem(b, a, has))
        assert.are.equal("blue", a.color)
        assert.is_nil(a.kn_sticker)
    end)

    it("respeita a troca feita pela pessoa: de marrom para amarelo continua amarelo", function()
        mem:remember("md5", nil, nil, { hl{ color = "kn_brown" } })
        local a = hl()
        mem:update("md5", a)
        assert.is_false(mem:restoreItem(mem:book("md5"), a, has))
        assert.are.equal("yellow", a.color)
    end)

    it("acha o livro pelo título quando o arquivo mudou, e o trecho quando a posição mudou", function()
        mem:remember("md5", "Livro|Autor", "meu", { hl{ color = "kn_brown" } })
        local b = mem:book("outro", "Livro|Autor")
        assert.is_true(mem:restoreItem(b, hl{ pos0 = "/p[2].0" }, has))
        assert.is_nil(mem:book("outro", "Livro 2|Autor"))
        assert.is_nil(mem:book("outro", nil))
        mem:remember("outro", "Livro|Autor", "meu", {})
        assert.are.equal(1, #mem.books.outro.items)
    end)

    it("só grava o arquivo quando algo mudou", function()
        local s = settings()
        mem = Memory.new(s)
        local a = hl{ color = "blue" }
        local function save_book()
            mem:remember("md5", "Livro|Autor", "meu", { a })
            mem:save()
            return s.flushes
        end
        assert.are.equal(1, save_book())
        assert.are.equal(1, save_book()) -- nada mudou
        -- Trocou a cor: anotado na hora, e gravado quando o livro é gravado.
        a.color = "red"
        mem:update("md5", a)
        assert.are.equal(2, save_book())
        mem:update("md5", a) -- a mesma cor de novo
        assert.are.equal(2, save_book())
        -- Moveu a figurinha.
        a.kn_sticker = { size = 2 }
        mem:update("md5", a)
        assert.are.equal(3, save_book())
        -- Trocou o preset do livro.
        mem:remember("md5", "Livro|Autor", "outro", { a })
        mem:save()
        assert.are.equal(4, s.flushes)
        assert.are.equal("red", select(2, next(s.data.books.md5.colors)))
    end)
end)
