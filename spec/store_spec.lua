package.path = "konnotation.koplugin/?.lua;" .. package.path
local json = require("dkjson")

local Store = require("konnotation/store")
local Legacy = require("konnotation/legacy")
local Preset = require("konnotation/preset")

-- Configurações de mentira (G_reader_settings e doc_settings).
local function fake_settings(init)
    local s = { data = init or {} }
    function s:readSetting(k) return self.data[k] end
    function s:saveSetting(k, v) self.data[k] = v end
    function s:delSetting(k) self.data[k] = nil end
    return s
end

-- Sistema de arquivos de mentira: { ["pasta"] = { ["a.json"] = "texto" } }.
local function fake_fs(tree)
    return {
        list_dir = function(dir)
            local out = {}
            for name in pairs(tree[dir] or {}) do out[#out + 1] = name end
            return out
        end,
        read_file = function(path)
            local dir, name = path:match("^(.*)/([^/]+)$")
            local t = tree[dir] and tree[dir][name]
            if not t then return nil, "não existe" end
            return t
        end,
    }
end

local function preset_json(id, name, opts)
    opts = opts or {}
    return json.encode({ format = 1, id = id, name = { en = name }, hidden = opts.hidden,
        types = { { slot = 1, name = { en = "a" }, labels = { { color = "red", label = { en = "r-" .. id } } } } } })
end

local function legacy()
    return Legacy.build({ "Lighten", "Underline", "Strikeout", "Invert" },
        { { id = "red", name = "Vermelho" }, { id = "olive", name = "Rosa" } }, "Legacy")
end

local function new_store(tree, settings)
    local fs = fake_fs(tree)
    return Store.new{ dirs = { "plugin", "user" }, list_dir = fs.list_dir, read_file = fs.read_file,
        decode = function(t) return assert(json.decode(t)) end,
        settings = settings or fake_settings(), legacy = legacy }:load()
end

describe("Store:load", function()
    it("lê as duas pastas; o do usuário vale no lugar do do plugin com o mesmo id", function()
        local st = new_store{
            plugin = { ["a.json"] = preset_json("a", "A do plugin"), ["b.json"] = preset_json("b", "B") },
            user = { ["a.json"] = preset_json("a", "A do usuário"), ["leia-me.txt"] = "oi" },
        }
        assert.are.equal("A do usuário", st:get("a").name.en)
        assert.are.equal(2, #st:list())
        assert.are.equal(0, #st.errors)
    end)

    it("ignora arquivos ruins e diz por quê", function()
        local st = new_store{ plugin = { ["ruim.json"] = "{ isto não é json", ["ok.json"] = preset_json("ok", "OK"),
            ["errado.json"] = json.encode({ format = 1, id = "x" }) } }
        assert.truthy(st:get("ok"))
        assert.are.equal(2, #st.errors)
    end)

    it("a lista mostra todos os presets; o Legacy só quando pede", function()
        local st = new_store{ plugin = { ["a.json"] = preset_json("a", "A"),
            ["h.json"] = preset_json("h", "H", { hidden = true }) } } -- "hidden" antigo não esconde mais
        assert.are.equal(2, #st:list())
        local all = st:list(true)
        assert.are.equal(3, #all)
        assert.are.equal("legacy", all[3].id)
    end)
end)

describe("presets repetidos", function()
    local function same_json(id, name)
        return json.encode({ format = 1, id = id, name = { en = name },
            types = { { slot = 1, name = { en = "a" }, labels = { { color = "red", label = { en = "leve" } } } } } })
    end
    it("acha o preset da pessoa com as mesmas configurações de outro, mesmo com nome e código diferentes", function()
        local st = new_store{
            plugin = { ["a.json"] = same_json("a", "A") },
            user = { ["meu-x7k2.json"] = same_json("meu-x7k2", "Meu"), ["b.json"] = preset_json("b", "B") },
        }
        local d = st:duplicates()
        assert.are.equal(1, #d)
        assert.are.equal("meu-x7k2", d[1].id)
        assert.are.equal("a", d[1].same_as)
    end)
    it("dois presets com o mesmo nome: o segundo ganha número na lista", function()
        local st = new_store{ user = { ["m-aaaa.json"] = preset_json("m-aaaa", "Meu"),
            ["m-bbbb.json"] = preset_json("m-bbbb", "Meu"), ["o.json"] = preset_json("o", "Outro") } }
        assert.are.equal(1, st:sameNameIndex(st:get("m-aaaa"), "en"))
        assert.are.equal(2, st:sameNameIndex(st:get("m-bbbb"), "en"))
        assert.are.equal(1, st:sameNameIndex(st:get("o"), "en"))
    end)
    it("mesmo nome com códigos diferentes e configurações diferentes não é repetido", function()
        local st = new_store{ user = { ["m-aaaa.json"] = preset_json("m-aaaa", "Meu"),
            ["m-bbbb.json"] = preset_json("m-bbbb", "Meu") } }
        assert.are.equal(0, #st:duplicates())
        assert.are.equal(2, #st:list())
    end)
end)

describe("preset padrão e preset do livro", function()
    local tree = { plugin = { ["la.json"] = preset_json("vanilla-plus", "Vanilla+"),
        ["nn.json"] = preset_json("nn", "NN") } }

    it("padrão é o Vanilla+ até o usuário escolher outro", function()
        local g = fake_settings()
        local st = new_store(tree, g)
        assert.are.equal("vanilla-plus", st:defaultId())
        st:setDefault("nn")
        assert.are.equal("nn", st:defaultId())
        st:setDefault("sumiu")
        assert.are.equal("vanilla-plus", st:defaultId())
    end)

    it("livro sem escolha segue o padrão; com escolha, usa a dele", function()
        local st = new_store(tree)
        local doc = fake_settings()
        assert.are.equal("vanilla-plus", st:bookPresetId(doc))
        st:setBookPreset(doc, "nn")
        assert.are.equal("nn", st:bookPresetId(doc))
        st:setBookPreset(doc, nil)
        assert.are.equal("vanilla-plus", st:bookPresetId(doc))
        st:setBookPreset(doc, "legacy")
        assert.is_true(st:bookPreset(doc).legacy)
    end)
end)

describe("Legacy só nos livros que já tinham destaques", function()
    local tree = { plugin = { ["la.json"] = preset_json("vanilla-plus", "Vanilla+") } }
    local installed = "2026-12-01 10:00:00"

    local function store()
        return new_store(tree, fake_settings{ [Store.KEY_INSTALLED] = installed })
    end

    it("livro com destaque de antes da instalação vira Legacy", function()
        local st, doc = store(), fake_settings()
        local anns = { { drawer = "lighten", color = "red", datetime = "2026-11-20 08:00:00" } }
        assert.is_true(st:assignLegacyIfNeeded(doc, anns))
        assert.are.equal("legacy", st:bookPresetId(doc))
    end)

    it("livro novo, sem destaques, segue o padrão", function()
        local st, doc = store(), fake_settings()
        assert.is_false(st:assignLegacyIfNeeded(doc, {}))
        assert.are.equal("vanilla-plus", st:bookPresetId(doc))
    end)

    it("livro com destaques só de depois da instalação segue o padrão", function()
        local st, doc = store(), fake_settings()
        local anns = { { drawer = "lighten", color = "red", datetime = "2026-12-05 09:00:00" } }
        assert.is_false(st:assignLegacyIfNeeded(doc, anns))
    end)

    it("só um marcador de página (sem destaque) não conta", function()
        local st, doc = store(), fake_settings()
        assert.is_false(st:assignLegacyIfNeeded(doc, { { datetime = "2020-01-01 00:00:00" } }))
    end)

    it("decide uma vez só: destaques antigos importados depois não mudam o livro", function()
        local st, doc = store(), fake_settings()
        st:assignLegacyIfNeeded(doc, {})
        local anns = { { drawer = "lighten", datetime = "2020-01-01 00:00:00" } }
        assert.is_false(st:assignLegacyIfNeeded(doc, anns))
        assert.are.equal("vanilla-plus", st:bookPresetId(doc))
    end)

    it("não mexe num livro que já tem preset escolhido", function()
        local st = store()
        local doc = fake_settings{ [Store.KEY_BOOK] = "vanilla-plus" }
        local anns = { { drawer = "lighten", datetime = "2020-01-01 00:00:00" } }
        assert.is_false(st:assignLegacyIfNeeded(doc, anns))
    end)

    it("destaque sem data conta como antigo", function()
        assert.is_true(Store.hasOldHighlights({ { drawer = "invert" } }, installed))
    end)
end)

describe("Store.countRenamed", function()
    it("conta quantos destaques mudam de nome", function()
        local a = Preset.normalize(json.decode(preset_json("a", "A")))
        local b = Preset.normalize(json.decode(preset_json("b", "B")))
        local anns = {
            { drawer = "lighten", color = "red" },   -- r-a -> r-b
            { drawer = "lighten", color = "blue" },  -- sem rótulo nos dois
            { text = "marcador" },                    -- não é destaque
        }
        assert.are.equal(1, Store.countRenamed(anns, a, b, "en"))
        assert.are.equal(0, Store.countRenamed(anns, a, a, "en"))
    end)
end)

describe("Legacy.build", function()
    it("usa os nomes do KOReader e não disfarça nada", function()
        local p = legacy()
        assert.is_true(p.legacy)
        assert.are.equal("Lighten", Preset.text(p.types[1].name))
        assert.are.equal("highlighter", p.types[1].mask)
        assert.are.equal("invert", p.types[4].mask)
        local t, l = Preset.resolve(p, "underscore", "olive")
        assert.are.equal("Underline", Preset.text(t.name))
        assert.are.equal("Rosa", Preset.text(l.label))
    end)
end)

describe("ícone do KS special", function()
    it("é o brilho", function()
        local f = io.open("konnotation.koplugin/presets/ks-special.json"); local d = json.decode(f:read("*a")); f:close()
        assert.are.equal("ddbug_sparkle", assert(Preset.normalize(d)).icon)
    end)
end)

describe("Store:listWithLabels", function()
    local function ids(list) local o = {} for i, p in ipairs(list) do o[i] = p.id end return table.concat(o, ",") end
    local tree = { plugin = { ["va.json"] = preset_json("vanilla-plus", "Vanilla+"), ["b.json"] = preset_json("b", "B") } }

    it("sem o Vanilla+, a não ser que esteja em uso", function()
        local st = new_store(tree)
        assert.are.equal("b", ids(st:listWithLabels{ "b" }))
        assert.are.equal("b,vanilla-plus", ids(st:listWithLabels{ "b", false, "vanilla-plus" }))
        assert.are.equal("b,vanilla-plus", ids(st:list()))
    end)

    it("o Vanilla+ que a pessoa mudou aparece", function()
        local st = new_store{ plugin = tree.plugin, user = { ["va.json"] = preset_json("vanilla-plus", "Meu") } }
        assert.are.equal("b,vanilla-plus", ids(st:listWithLabels{ "b" }))
    end)
end)

describe("preset estragado", function()
    local Store = require("konnotation/store")
    local function err(n) return { file = n, reason = "x" } end
    it("avisa uma vez cada arquivo da pasta da pessoa, e de novo se estragar outra vez", function()
        local errors = { err("p/um.json"), err("p/dois.json"), err("plugin/tres.json") }
        local new, now = Store.newlyBroken(errors, "p", nil)
        assert.are.same({ "um.json", "dois.json" }, new)
        assert.are.same({ ["um.json"] = true, ["dois.json"] = true }, now)
        assert.are.same({}, (Store.newlyBroken(errors, "p", now)))
        local _new, fixed = Store.newlyBroken({ err("p/dois.json") }, "p", now)
        assert.are.same({ "um.json" }, (Store.newlyBroken(errors, "p", fixed)))
    end)
end)
