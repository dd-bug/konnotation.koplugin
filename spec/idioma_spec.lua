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

    it("corrigir uma tradução do original não muda os outros idiomas do preset que a pessoa editou", function()
        for _i, fixed in ipairs({ "es", "en", "pt" }) do
            local old = { en = "witty", pt = "sagaz", es = "ingeniosa" }
            local new = { en = "witty", pt = "sagaz", es = "ingeniosa" }
            new[fixed] = "lorem"
            local p = make({ pt = "ipsum" }, old)
            Preset.addLanguages(p, make({ en = "quote", pt = "citação" }, new))
            for lang, s in pairs(old) do assert.are.equal(s, Preset.text(p.types[1].labels[1].label, lang)) end
            assert.are.equal("ipsum", Preset.text(p.types[1].name, "es"))
        end
    end)

    it("o que veio da página em vários idiomas fica como a pessoa escreveu", function()
        local p = make({ en = "quote", pt = "citação" }, { en = "iconic", pt = "icônica", es = "lorem" })
        Preset.addLanguages(p, make({ en = "quote", pt = "citação" }, { en = "iconic", pt = "icônica", es = "icónica" }))
        assert.are.equal("lorem", Preset.text(p.types[1].labels[1].label, "es"))
        assert.are.equal("icônica", Preset.text(p.types[1].labels[1].label, "pt"))
    end)

    it("o preset gravado só em inglês e português ganha as traduções novas, menos no que a pessoa mudou", function()
        local base = make({ en = "quote", pt = "citação", es = "cita" }, { en = "iconic", pt = "icônica", es = "icónica" })
        local p = make({ en = "quote", pt = "citação" }, { pt = "lorem" })
        Preset.addLanguages(p, base)
        assert.are.equal("cita", Preset.text(p.types[1].name, "es"))
        assert.are.equal("lorem", Preset.text(p.types[1].labels[1].label, "es"))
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
