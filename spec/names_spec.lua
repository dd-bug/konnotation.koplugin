-- O nome da categoria e do rótulo guardado em cada destaque (konnotation/names.lua).
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("nomes nos destaques", function()
    local Names, Preset, preset, doc, store
    local function color(key) return "cor " .. key end
    before_each(function()
        store = {}
        _G.G_reader_settings = { readSetting = function(_s, k) return store[k] end, saveSetting = function(_s, k, v) store[k] = v end,
            isTrue = function(_s, k) return store[k] == true end, nilOrTrue = function(_s, k) return store[k] ~= false end }
        Names, Preset = require("konnotation/names"), require("konnotation/preset")
        local f = io.open("konnotation.koplugin/presets/ks-special.json"); local raw = f:read("*a"); f:close()
        preset = assert(Preset.normalize(require("dkjson").decode(raw)))
        local d = {}
        doc = { readSetting = function(_s, k) return d[k] end, saveSetting = function(_s, k, v) d[k] = v end }
    end)
    local function hl(drawer, c, note) return { drawer = drawer, color = c, note = note, datetime = "2026-01-01 10:00:00", text = "Lorem" } end

    it("guarda categoria, rótulo, estilo e cor, no idioma pedido", function()
        local a = hl("underscore", "yellow")
        assert.is_true(Names.write(preset, a, "en", color))
        assert.are.equal("felt", a.kn_label.category)
        assert.are.equal(Preset.text(preset.types[2].label_by_id.yellow.label, "en"), a.kn_label.label)
        assert.are.equal("underscore", a.kn_label.drawer)
        assert.are.equal("yellow", a.kn_label.color)
        assert.is_false(Names.write(preset, a, "en", color)) -- já está certo: não mexe
        assert.is_true(Names.write(preset, a, "pt", color))
        assert.are.equal("senti", a.kn_label.category)
        assert.are.equal("2026-01-01 10:00:00", a.datetime)
        assert.is_nil(a.datetime_updated)
    end)

    it("sem rótulo, usa o nome da cor; a palavra guardada, o dicionário", function()
        preset.types[2].label_by_id.yellow = nil
        local a, w = hl("underscore", "yellow"), hl("underscore", "kn_word_fd")
        Names.write(preset, a, "pt", color); Names.write(preset, w, "pt", color)
        assert.are.equal("cor yellow", a.kn_label.label)
        assert.are.same({ category = "Significado", label = "FloatDict", drawer = "underscore", color = "kn_word_fd" }, w.kn_label)
    end)

    it("tira o nome antigo quando o preset não tem a categoria, e não toca em marcador de página", function()
        local a, b = hl("lighten", "red"), { page = 3 }
        Names.write(preset, a, "pt", color)
        preset.types[1] = nil
        assert.is_true(Names.write(preset, a, "pt", color))
        assert.is_nil(a.kn_label)
        assert.is_false(Names.write(preset, b, "pt", color))
    end)

    it("só percorre o livro quando algum nome ou o número de destaques mudou", function()
        local anns = { hl("lighten", "red"), hl("invert", "blue") }
        assert.are.equal(2, Names.refresh(preset, anns, doc, "pt", color))
        assert.is_nil(Names.refresh(preset, anns, doc, "pt", color))
        anns[3] = hl("strikeout", "green") -- chegou de fora, sem aviso
        assert.are.equal(1, Names.refresh(preset, anns, doc, "pt", color))
        preset.types[1].name.pt = "novo"
        assert.are.equal(1, Names.refresh(preset, anns, doc, "pt", color))
        assert.are.equal("novo", anns[1].kn_label.category)
        assert.is_nil(Names.refresh(preset, {}, { readSetting = function() end }, "pt", color))
    end)

    it("livro de antes do plugin (Legacy): os nomes do estilo e da cor no KOReader", function()
        local legacy = require("konnotation/legacy").build({ "Marca-texto", "Sublinhado" }, { { id = "red", name = "Vermelho" } }, "Legacy")
        local a, w = hl("underscore", "red"), hl("underscore", "kn_word")
        Names.write(legacy, a, "pt", color); Names.write(legacy, w, "pt", color)
        assert.are.same({ category = "Sublinhado", label = "Vermelho", drawer = "underscore", color = "red" }, a.kn_label)
        assert.are.equal("KOReader", w.kn_label.label)
    end)

    it("livro fechado: acha o preset sem gravar nada", function()
        local Store = require("konnotation/store")
        local st = { installedAt = function() return "2026-06-01 00:00:00" end, get = function(_s, id) return id end,
            bookPreset = function(_s, d) return d:readSetting(Store.KEY_BOOK) or "padrão" end }
        local function closed(t) return { readSetting = function(_s, k) return t[k] end } end -- sem saveSetting: gravar daria erro
        assert.are.equal("legacy", Names.closedPreset(st, closed{ annotations = { hl("lighten", "red") } }))
        assert.are.equal("padrão", Names.closedPreset(st, closed{ konnotation_checked = true, annotations = { hl("lighten", "red") } }))
        assert.are.equal("meu", Names.closedPreset(st, closed{ [Store.KEY_BOOK] = "meu" }))
    end)

    it("exporta cópias, com o nome em cima da nota, e respeita a opção", function()
        local got
        local parser = setmetatable({}, { __index = { parseAnnotations = function(_s, l, _b, x) got = { l, x } end } })
        local function st(n) return "Figurinha: " .. n end
        local file
        local function noter(f) file = f; return function(x) return Names.exportNote(preset, x, "pt", color, st) end end
        assert.is_true(Names.hookExporter({ parser = parser }, noter))
        assert.is_false(Names.hookExporter({ parser = parser }, noter)) -- uma vez só
        assert.is_false(Names.hookExporter(nil, noter))
        local a, b = hl("lighten", "red", "Lorem\n[figurinha: reactions/happy]"), { page = 1, note = "x" }
        Names.write(preset, a, "pt", color)
        local head = a.kn_label.category .. " › " .. a.kn_label.label
        parser:parseAnnotations({ a, b }, { file = "x.epub" }, true)
        assert.are.equal("x.epub", file)
        assert.are.equal(head .. "\n\nLorem\nFigurinha: happy", got[1][1].note)
        assert.are.equal(b, got[1][2])
        assert.is_true(got[2])
        assert.are.equal("Lorem\n[figurinha: reactions/happy]", a.note)
        store[Names.KEY_EXPORT] = false
        parser:parseAnnotations({ a }, {})
        assert.are.equal(a, got[1][1])
    end)
end)
