package.path = "konnotation.koplugin/?.lua;" .. package.path
local json = require("dkjson")

local Preset = require("konnotation/preset")
local Palette = require("konnotation/palette")

local function read(path)
    local f = assert(io.open(path, "r"))
    local s = f:read("*a")
    f:close()
    return s
end

local function minimal()
    return {
        format = 1, id = "teste", name = { en = "Test", pt = "Teste" },
        types = {
            { slot = 1, name = { en = "reaction", pt = "reação" }, mask = "underline",
              labels = { { color = "blue", label = { en = "sad", pt = "triste" } },
                         { color = "red", label = { en = "ooh", pt = "ui" } } } },
            { slot = 3, name = { en = "trigger" }, mask = "sidebar",
              margin = { kind = "icon", icon = "warning" }, labels = {} },
        },
    }
end

describe("Palette", function()
    it("tem 10 cores, na ordem certa, com ids únicos", function()
        assert.are.equal(10, #Palette.slots)
        local seen = {}
        for i, s in ipairs(Palette.slots) do
            assert.are.equal(i, s.index)
            assert.is_nil(seen[s.id])
            seen[s.id] = true
        end
        assert.are.equal("purple", Palette.idFor("lilac"))
        assert.are.equal("kn_brown", Palette.idFor("brown"))
        assert.are.equal("gray", Palette.slots[10].id)
    end)
end)

describe("Preset.normalize", function()
    it("guarda a autoria: author e feat (lista ou um só apelido)", function()
        local d = minimal()
        d.author = "  dd-bug "
        d.feat = { "fulana", " ", "@ciclano" }
        local p = assert(Preset.normalize(d))
        assert.equal("dd-bug", p.author)
        assert.same({ "fulana", "@ciclano" }, p.feat)
        assert.equal("dd-bug feat. fulana, @ciclano", Preset.credit(p))
        local s = Preset.serialize(p)
        assert.equal("dd-bug", s.author)
        assert.same({ "fulana", "@ciclano" }, s.feat)
        d.feat = "beltrano"
        assert.same({ "beltrano" }, assert(Preset.normalize(d)).feat)
    end)

    it("sem autoria, não mostra nada; adaptado de preset sem autor vira unknown", function()
        assert.is_nil(Preset.credit(assert(Preset.normalize(minimal()))))
        local d = minimal(); d.feat = { "fulaninho" }
        assert.equal("unknown feat. fulaninho", Preset.credit(assert(Preset.normalize(d))))
    end)

    it("recusa autoria que não é texto ou é comprida demais", function()
        local d = minimal(); d.author = 42
        assert.is_nil(Preset.normalize(d))
        d = minimal(); d.author = string.rep("a", Preset.MAX_AUTHOR + 1)
        assert.is_nil(Preset.normalize(d))
        d = minimal(); d.feat = { 1 }
        assert.is_nil(Preset.normalize(d))
    end)

    it("aceita um preset mínimo e põe os rótulos na ordem das cores", function()
        local p = assert(Preset.normalize(minimal()))
        assert.are.equal("teste", p.id)
        assert.are.equal("lighten", p.types[1].drawer)
        assert.are.equal("strikeout", p.types[3].drawer)
        assert.is_nil(p.types[2])
        assert.are.equal("red", p.types[1].labels[1].key)
        assert.are.equal("blue", p.types[1].labels[2].key)
        assert.are.equal("warning", p.types[3].margin.icon)
        assert.are.same({ kind = "none" }, p.types[1].margin)
    end)

    it("usa o desenho nativo quando o preset não diz", function()
        local d = minimal()
        d.types[1].mask = nil
        local p = assert(Preset.normalize(d))
        assert.are.equal("highlighter", p.types[1].mask)
    end)

    local bad = {
        { "formato errado", function(d) d.format = 2 end, "formato" },
        { "id com espaço", function(d) d.id = "meu preset" end, "id" },
        { "id reservado", function(d) d.id = "legacy" end, "reservado" },
        { "sem nome", function(d) d.name = nil end, "name" },
        { "posição 5", function(d) d.types[1].slot = 5 end, "slot" },
        { "posição repetida", function(d) d.types[2].slot = 1 end, "repetida" },
        { "disfarce desconhecido", function(d) d.types[1].mask = "glitter" end, "disfarce" },
        { "cor desconhecida", function(d) d.types[1].labels[1].color = "beige" end, "cor desconhecida" },
        { "cor repetida", function(d) d.types[1].labels[2].color = "blue" end, "repetida" },
        { "rótulo vazio", function(d) d.types[1].labels[1].label = { pt = "" } end, "label" },
        { "etiqueta longa", function(d) d.types[2].margin = { kind = "tag", text = "ABCD" } end, "etiqueta" },
        { "ícone desconhecido", function(d) d.types[2].margin = { kind = "icon", icon = "skull" } end, "ícone" },
        { "texto que não é texto", function(d) d.types[1].explanation = { pt = 42 } end, "texto" },
        { "cinco tipos", function(d)
            for i = 1, 3 do d.types[#d.types + 1] = { slot = 4, name = { en = "x" .. i } } end
        end, "4 tipos" },
    }
    for _i, case in ipairs(bad) do
        it("recusa: " .. case[1], function()
            local d = minimal()
            case[2](d)
            local p, err = Preset.normalize(d)
            assert.is_nil(p)
            assert.truthy(err:find(case[3], 1, true), "mensagem: " .. tostring(err))
        end)
    end

    it("aceita etiqueta de 3 letras com acento (contadas como letras, não bytes)", function()
        local d = minimal()
        d.types[2].margin = { kind = "tag", text = "AÇÃ" }
        assert.truthy(Preset.normalize(d))
    end)
end)

describe("Preset.resolve e Preset.text", function()
    it("acha tipo e rótulo pelo estilo e pela cor guardados", function()
        local p = assert(Preset.normalize(minimal()))
        local t, l = Preset.resolve(p, "lighten", "blue")
        assert.are.equal("reação", Preset.text(t.name, "pt"))
        assert.are.equal("sad", Preset.text(l.label, "en"))
        local t2, l2 = Preset.resolve(p, "lighten", "green")
        assert.truthy(t2)
        assert.is_nil(l2)
        assert.is_nil((Preset.resolve(p, "underscore", "blue")))
        assert.is_nil((Preset.resolve(p, "unknown", "blue")))
    end)

    it("cai no inglês e depois em qualquer idioma", function()
        assert.are.equal("Test", Preset.text({ en = "Test", pt = "Teste" }, "fr"))
        assert.are.equal("Prova", Preset.text({ it = "Prova" }, "pt"))
    end)
end)

describe("presets que vêm com o plugin", function()
    for _i, id in ipairs({ "ks-special", "notice-and-note-inspired", "how-to-mark-a-book-inspired", "vanilla-plus" }) do
        it(id .. " é válido, tem 4 tipos e textos nos cinco idiomas", function()
            local data = json.decode(read("konnotation.koplugin/presets/" .. id .. ".json"))
            local p, err = Preset.normalize(data)
            assert.truthy(p, err)
            assert.are.equal(id, p.id)
            for slot = 1, 4 do
                local t = p.types[slot]
                local function all_langs(field, where)
                    for _k, lang in ipairs({ "en", "pt", "es", "fr", "it" }) do
                        assert.truthy(field[lang], id .. " " .. where .. ": falta " .. lang)
                    end
                end
                all_langs(t.name, "nome")
                for _k, v in pairs(t.name) do assert.is_nil(Preset.tooLong(v, Preset.MAX_NAME), id .. ": nome comprido: " .. v) end
                if next(t.explanation) then all_langs(t.explanation, "sobre") end
                for _k, v in pairs(t.explanation) do
                    assert.is_nil(Preset.tooLong(v, Preset.MAX_ABOUT), id .. ": sobre comprido: " .. v)
                end
                assert.truthy(#t.labels > 0)
                for _j, l in ipairs(t.labels) do
                    all_langs(l.label, slot .. " " .. l.key)
                    if next(l.support) then all_langs(l.support, slot .. " " .. l.key .. " texto") end
                    for _k, v in pairs(l.support) do
                        assert.is_nil(Preset.tooLong(v, Preset.MAX_SUPPORT), id .. ": texto comprido: " .. v)
                    end
                    for _k, v in pairs(l.label) do
                        assert.is_nil(Preset.tooLong(v, Preset.MAX_LABEL), id .. ": rótulo comprido: " .. v)
                    end
                end
                for _k, v in pairs(t.name) do
                    assert.is_nil(Preset.tooLong(v, Preset.MAX_NAME), id .. ": nome de categoria comprido: " .. v)
                end
            end
        end)
    end

    it("cada ícone do plugin tem desenho e nome nos dois idiomas", function()
        local Draw_files = {}
        local f = io.open("konnotation.koplugin/konnotation/draw.lua"):read("*a")
        for key, file in f:gmatch('([%w_]+) = "(margin%-[%w%-]+)"') do Draw_files[key] = file end
        local pt = io.open("konnotation.koplugin/lang/pt.json"):read("*a")
        local en = io.open("konnotation.koplugin/lang/en.json"):read("*a")
        local n = 0
        for name in pairs(Preset.ICONS) do
            n = n + 1
            assert.is_not_nil(Draw_files[name], "sem arquivo: " .. name)
            assert.is_not_nil(io.open("konnotation.koplugin/icons/" .. Draw_files[name] .. ".svg"), "falta o svg: " .. name)
            assert.is_not_nil(pt:find('"ic_' .. name .. '"', 1, true), "sem nome em pt: " .. name)
            assert.is_not_nil(en:find('"ic_' .. name .. '"', 1, true), "sem nome em en: " .. name)
        end
        assert.are.equal(24, n)
    end)

    it("a lista para escolher tem 24 ícones, todos válidos", function()
        local f = io.open("konnotation.koplugin/konnotation/setup.lua"):read("*a")
        local body = f:match("local ICON_ORDER = (%b{})")
        local n = 0
        for name in body:gmatch('"([%w_]+)"') do
            n = n + 1
            assert.is_true(Preset.ICONS[name] == true, "fora de Preset.ICONS: " .. name)
        end
        assert.are.equal(24, n)
    end)

    it("ícone da margem: do plugin, aspas ou um arquivo da pessoa", function()
        assert.is_true(Preset.validIcon("quotes"))
        assert.is_true(Preset.validIcon("my:coruja.svg"))
        assert.is_true(Preset.validIcon("my:minha coruja.PNG"))
        assert.is_false(Preset.validIcon("my:../segredo.svg"))
        assert.is_false(Preset.validIcon("my:coruja.txt"))
        assert.is_true(Preset.validIcon("file:/mnt/us/icones/coruja.svg"))
        assert.is_false(Preset.validIcon("file:icones/coruja.svg"))
        assert.is_false(Preset.validIcon("file:/mnt/us/coruja.jpg"))
        assert.is_true(Preset.isUserIcon("file:/mnt/us/coruja.svg"))
        assert.is_false(Preset.isUserIcon("heart"))
        assert.is_false(Preset.validIcon("unicornio"))
    end)

    it("lê os disfarces e símbolos do arquivo", function()
        local p = Preset.normalize(json.decode(read("spec/fixtures/preset-teste.json")))
        assert.are.equal("stripes2", p.types[1].mask)  -- citação
        assert.are.equal("wavy", p.types[2].mask)   -- reação
        assert.are.equal("diagonal", p.types[3].mask)    -- gatilho
        assert.are.equal("warning", p.types[3].margin.icon)
        assert.are.equal("double", p.types[4].mask)       -- marco
        assert.are.equal(10, #p.types[2].labels)
    end)

    it("todo preset do plugin tem um nome só, igual em todos os idiomas", function()
        for _i, id in ipairs({ "ks-special", "notice-and-note-inspired", "how-to-mark-a-book-inspired", "vanilla-plus" }) do
            local d = json.decode(read("konnotation.koplugin/presets/" .. id .. ".json"))
            for _l, v in pairs(d.name) do assert.are.equal(d.name.en, v) end
        end
        for _i, id in ipairs({ "whos-who", "genre-shelf", "book-club", "language-learner", "writers-eye" }) do
            local d = json.decode(read("docs/presets-de-exemplo/" .. id .. ".json"))
            for _l, v in pairs(d.name) do assert.are.equal(d.name.en, v) end
        end
    end)

    it("serialize volta a um preset igual", function()
        local p = Preset.normalize(json.decode(read("spec/fixtures/preset-teste.json")))
        local again = assert(Preset.normalize(json.decode(json.encode(Preset.serialize(p)))))
        assert.are.same(p.types[2].labels, again.types[2].labels)
        assert.are.same(p.name, again.name)
    end)
end)

describe("ordem das abas", function()
    local Preset = require("konnotation/preset")
    local function data(types) return { format = 1, id = "x", name = { en = "x" }, types = types } end
    it("segue o campo tab, sem mudar o estilo guardado", function()
        local p = assert(Preset.normalize(data({
            { slot = 1, tab = 1, name = { en = "a" } }, { slot = 3, tab = 3, name = { en = "c" } },
            { slot = 4, tab = 2, name = { en = "d" } },
        })))
        local order = {}
        for _i, t in ipairs(Preset.enabledTypes(p)) do order[#order + 1] = t.drawer end
        assert.are.same({ "lighten", "invert", "strikeout" }, order)
    end)
    it("recusa aba repetida", function()
        local p, err = Preset.normalize(data({ { slot = 1, tab = 1, name = { en = "a" } }, { slot = 2, tab = 1, name = { en = "b" } } }))
        assert.is_nil(p); assert.truthy(err:find("repetida"))
    end)
    it("a ordem das abas não muda o estilo guardado", function()
        local f = io.open("spec/fixtures/preset-teste.json"); local text = f:read("*a"); f:close()
        local p = assert(Preset.normalize(require("dkjson").decode(text)))
        local names = {}
        for _i, t in ipairs(Preset.enabledTypes(p)) do names[#names + 1] = Preset.text(t.name, "pt") end
        assert.are.same({ "citação", "reação", "marco", "gatilho" }, names)
        assert.are.equal("strikeout", p.types[3].drawer)   -- gatilho continua guardado como riscado
    end)
end)

describe("ícone do preset", function()
    local Preset = require("konnotation/preset")
    local function data(icon) return { format = 1, id = "x", name = { en = "x" }, icon = icon,
        types = { { slot = 1, name = { en = "a" } } } } end
    it("aceita um ícone conhecido e guarda de volta", function()
        local p = assert(Preset.normalize(data("sparkle")))
        assert.are.equal("sparkle", p.icon)
        assert.are.equal("sparkle", Preset.serialize(p).icon)
    end)
    it("sem ícone continua valendo", function()
        assert.is_nil(assert(Preset.normalize(data(nil))).icon)
    end)
    it("recusa ícone desconhecido", function()
        local p, err = Preset.normalize(data("unicornio"))
        assert.is_nil(p); assert.truthy(err:find("icon"))
    end)
    it("o ícone só de preset não vale na margem", function()
        assert.are.equal("ddbug_sparkle", assert(Preset.normalize(data("ddbug_sparkle"))).icon)
        assert.is_nil(Preset.ICONS.ddbug_sparkle)
    end)
end)

describe("nomes que espelham", function()
    local function preset(name, mask, label)
        return Preset.normalize{ format = 1, id = "x", name = { en = "X" }, types = {
            { slot = 1, name = name, mask = mask, labels = { { color = "red", label = label or { en = "red", pt = "vermelho" } } } } } }.types[1]
    end

    it("todo disfarce tem nome curto em todos os idiomas, sem repetir", function()
        for _i, lang in ipairs({ "pt", "en", "es", "fr", "it" }) do
            local seen = {}
            for mask in pairs(Preset.MASKS) do
                local name = Preset.MASK_NAMES[mask][lang]
                assert.is_nil(Preset.tooLong(name, Preset.MAX_NAME), name)
                assert.is_nil(seen[name], name)
                seen[name] = true
            end
        end
    end)

    it("a categoria com nome de disfarce acompanha o disfarce; a que tem nome próprio, não", function()
        assert.are.equal("Véu", preset({ en = "Highlight", pt = "Realce" }, "stripes2").name.pt)
        assert.are.equal("Realce", preset({ en = "Highlight", pt = "Marca-texto" }, "highlighter").name.pt)
        assert.are.equal("Realce", preset({ pt = "Realce" }, "wavy").name.pt)
        assert.are.equal("frase", preset({ en = "Highlight", pt = "frase" }, "wavy").name.pt)
        assert.are.equal("trama", preset({ en = "plot", pt = "trama" }, "wavy").name.pt)
        -- O par antigo (só inglês e português) também ganha os outros idiomas.
        assert.are.equal("Ondulé", preset({ en = "Highlight", pt = "Realce" }, "wavy").name.fr)
        assert.are.equal("Velo", preset(Preset.MASK_NAMES.highlighter, "stripes2").name.es)
        -- Um idioma diferente do de fábrica fica como está e não trava os outros.
        local mixed = preset({ en = "Highlight", pt = "Realce", es = "mío" }, "wavy").name
        assert.are.equal("Wavy", mixed.en)
        assert.are.equal("mío", mixed.es)
    end)

    it("só o rótulo com o nome de fábrica da cor espelha", function()
        assert.are.equal("red", Preset.mirroredColor({ en = "red", pt = "vermelho" }))
        assert.is_nil(Preset.mirroredColor({ pt = "vermelho" }))
        assert.is_nil(Preset.mirroredColor({ en = "red", pt = "debater" }))
        local old = { en = "red", pt = "vermelho", es = "colorado" }
        assert.are.equal("red", Preset.mirroredColor(old, "pt"))
        assert.is_nil(Preset.mirroredColor(old, "es"))
    end)
end)
