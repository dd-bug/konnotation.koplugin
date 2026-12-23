-- Trocar o idioma não pode apagar o que a pessoa escreveu.
package.path = "konnotation.koplugin/?.lua;" .. package.path
local Preset = require("konnotation/preset")
local Model = require("konnotation/setup_model")
local Memory = require("konnotation/memory")

local function make(name, label)
    return assert(Preset.normalize{ format = Preset.FORMAT, id = "x", name = "X", types = {
        { slot = 1, name = name, labels = { { color = "red", label = label } } } } })
end

describe("trocar o idioma", function()
    it("mostra em qualquer idioma o texto que a pessoa escreveu em um só", function()
        local o = { label = { en = "iconic", pt = "icônica" } }
        Model.setText(o, "label", "lorem", "pt")
        assert.are.equal("lorem", Preset.text(o.label, "pt"))
        assert.are.equal("lorem", Preset.text(o.label, "en"))
        Model.setText(o, "label", "", "en") -- apagar apaga mesmo, sem voltar o antigo
        assert.is_nil(Preset.text(o.label, "pt"))
    end)

    it("salvar sem mudar o texto mantém as traduções", function()
        local o = { label = { en = "iconic", pt = "icônica" } }
        Model.setText(o, "label", "icônica", "pt")
        assert.are.same({ en = "iconic", pt = "icônica" }, o.label)
    end)

    it("conserta o preset editado em versões antigas", function()
        local base = make({ en = "quote", pt = "citação" }, { en = "iconic", pt = "icônica" })
        local p = make({ en = "quote", pt = "citação" }, { en = "iconic", pt = "lorem" })
        Preset.keepOwnWords(p, base)
        assert.are.equal("lorem", Preset.text(p.types[1].labels[1].label, "en"))
        assert.are.equal("quote", Preset.text(p.types[1].name, "en")) -- não foi mexido
    end)

    it("conserta o preset feito a partir do branco, e não estraga tradução de verdade", function()
        local p = make({ en = "Highlight", pt = "lorem" }, { en = "red", pt = "ipsum" })
        Preset.keepOwnWords(p)
        assert.are.equal("lorem", Preset.text(p.types[1].name, "en"))
        assert.are.equal("ipsum", Preset.text(p.types[1].labels[1].label, "en"))
        local base = make({ en = "quote" }, { en = "iconic" })
        local q = make({ en = "quote", pt = "citação" }, { en = "iconic", pt = "icônica" })
        Preset.keepOwnWords(q, base)
        assert.are.equal("quote", Preset.text(q.types[1].name, "en"))
    end)
end)

describe("memória das cores", function()
    local function has() return false end
    local function hl(color, pos) return { datetime = "2026-01-01 10:00:00", drawer = "lighten", color = color, pos0 = pos or "/p[1].0", text = "Lorem" } end
    local mem
    before_each(function()
        mem = Memory.new{ readSetting = function() end, saveSetting = function() end, flush = function() end }
        mem:remember("m", nil, nil, { hl("red"), hl("kn_brown", "/p[2].0") })
    end)
    it("devolve a cor que se perdeu, sem mexer em cor válida", function()
        for _i, lost in ipairs({ false, "vermelho", "" }) do
            local a = hl(lost or nil)
            assert.is_true(mem:restoreItem(mem:book("m"), a, has))
            assert.are.equal("red", a.color)
        end
        local b = hl("blue")
        assert.is_false(mem:restoreItem(mem:book("m"), b, has))
        assert.are.equal("blue", b.color)
    end)
    it("não esquece a cor boa quando o livro é gravado com ela perdida, nem quando abre vazio", function()
        mem:remember("m", nil, nil, { hl(nil) })
        mem:remember("m", nil, nil, {})
        local a = hl(nil)
        assert.is_true(mem:restoreItem(mem:book("m"), a, has))
        assert.are.equal("red", a.color)
        assert.are.equal(1, Memory.unknownColors({ hl("vermelho"), hl("red"), { page = 1 } }))
    end)
end)
