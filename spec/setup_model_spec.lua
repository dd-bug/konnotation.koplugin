-- Testes do que a configuração rápida guarda e grava.
package.path = "konnotation.koplugin/?.lua;" .. package.path
local json = require("dkjson")
local Store = require("konnotation/store")
local Model = require("konnotation/setup_model")

local function fake_settings()
    local t = {}
    return { readSetting = function(_s, k) return t[k] end, saveSetting = function(_s, k, v) t[k] = v end }
end

describe("setup_model", function()
    local store, files, removed, m

    local function new_store()
        local s = Store.new{
            dirs = { "konnotation.koplugin/presets", "/user" },
            list_dir = function(dir)
                if dir == "/user" then
                    local out = {}
                    for path in pairs(files) do out[#out + 1] = path:match("[^/]+$") end
                    return out
                end
                local h = io.popen('ls "' .. dir .. '"')
                local out = {}
                for l in h:lines() do out[#out + 1] = l end
                h:close()
                out[#out + 1] = "preset-teste.json" -- preset só dos testes
                return out
            end,
            read_file = function(path)
                if files[path] then return files[path] end
                path = path:gsub("^.*/preset%-teste%.json$", "spec/fixtures/preset-teste.json")
                local f = io.open(path, "rb"); local x = f:read("*a"); f:close(); return x
            end,
            decode = function(text) return json.decode(text) end,
            settings = fake_settings(),
        }
        return s:load()
    end

    before_each(function()
        files, removed = {}, {}
        store = new_store()
        m = Model.new{
            store = store, preset_id = "preset-teste", options = { on_select = "panel" }, user_dir = "/user",
            write_file = function(path, text) files[path] = text; return true end,
            remove_file = function(path) removed[#removed + 1] = path; files[path] = nil end,
            encode = function(t) return json.encode(t) end,
        }
    end)

    it("sem mudanças, Concluir não grava nada", function()
        assert.are.equal("preset-teste", m:finish())
        assert.is_nil(next(files))
    end)

    it("mudança vira uma cópia na pasta da pessoa, e o original continua", function()
        assert.is_true(m:setName(4, "momento", "pt"))
        m:setMask(3, "wavy")
        assert.is_false(m:isOriginal())
        assert.are.equal("preset-teste", m:finish())
        assert.is_not_nil(files["/user/preset-teste.json"])
        store:load()
        local t = store:get("preset-teste").types[4]
        assert.are.equal("momento", t.name.pt)
        assert.are.equal("wavy", store:get("preset-teste").types[3].mask)
        assert.are.equal("marco", store:original("preset-teste").types[4].name.pt)
    end)

    it("renomear o preset cria uma versão modificada; apagar ela volta ao original", function()
        assert.is_false((m:setPresetName("   ", "pt")))
        assert.is_true(m:setPresetName("meu teste", "pt"))
        assert.are.equal("preset-teste", m:finish())
        store:load()
        assert.are.equal("meu teste", store:get("preset-teste").name.pt)
        assert.is_true(store:isModified("preset-teste"))
        assert.is_true(store:get("preset-teste").modified)
        assert.are.equal("/user/preset-teste.json", store:modifiedFile("preset-teste"))
        files["/user/preset-teste.json"] = nil
        store:load()
        assert.is_false(store:isModified("preset-teste"))
        assert.is_nil(store:modifiedFile("preset-teste"))
        assert.are.equal("Preset de teste", store:get("preset-teste").name.pt)
    end)

    it("voltar tudo ao original apaga a cópia antiga", function()
        m:setMask(3, "wavy")
        m:finish()
        store:load()
        m:choose("preset-teste")
        m:setMask(3, "diagonal")
        assert.is_true(m:isOriginal())
        m:finish()
        assert.are.same({ "/user/preset-teste.json" }, removed)
    end)

    it("não deixa desligar o último tipo nem deixar nome vazio", function()
        assert.is_true(m:setEnabled(1, false))
        assert.is_true(m:setEnabled(2, false))
        assert.is_true(m:setEnabled(3, false))
        local ok, err = m:setEnabled(4, false)
        assert.is_false(ok)
        assert.are.equal("one_needed", err)
        ok, err = m:setName(4, "  ", "pt")
        assert.are.equal("name_needed", err)
    end)

    it("rótulo vazio tira a cor; rótulo novo entra", function()
        assert.is_not_nil(m:label(1, "red"))
        m:setLabel(1, "red", { label = "" }, "pt")
        assert.is_nil(m:label(1, "red"))
        m:setLabel(1, "red", { label = "quente", support = "arde" }, "pt")
        assert.are.equal("quente", m:label(1, "red").label.pt)
        assert.is_false(m:isOriginal())
    end)

    it("segurar tira a cor do painel com o rótulo guardado, e põe de volta igual", function()
        local Preset = require("konnotation/preset")
        local n = #m:type(1).labels
        local before = m:label(1, "red").label
        m:toggleLabel(1, "red", "vermelho", "pt")
        assert.is_false(m:isLabelOn(1, "red"))
        local p = Preset.normalize(m.draft)
        assert.are.equal(n - 1, #p.types[1].labels)
        assert.is_nil(p.types[1].label_by_id.red)
        -- vai para o arquivo e volta do arquivo
        local again = Preset.normalize(json.decode(json.encode(Preset.serialize(p))))
        assert.are.equal(1, #again.types[1].hidden)
        assert.are.same(before, again.types[1].hidden[1].label)
        m:toggleLabel(1, "red", "vermelho", "pt")
        assert.is_true(m:isLabelOn(1, "red"))
        assert.is_true(m:isOriginal())
        -- a que nunca teve rótulo entra com o nome da cor
        m:setLabel(1, "red", { label = "" }, "pt")
        m:toggleLabel(1, "red", "framboesa", "pt")
        assert.are.same(require("konnotation/palette").byKey("red").name, m:label(1, "red").label) -- na tela, acompanha o tema
    end)

    it("a cor que volta ao painel entra no lugar dela, na ordem das cores", function()
        local before = {}
        for i, l in ipairs(m:type(1).labels) do before[i] = l.color end
        m:setLabel(1, before[2], { label = " " }, "pt")
        assert.are.equal(#before - 1, #m:type(1).labels)
        m:setLabel(1, before[2], { label = "lorem", support = "" }, "pt")
        local after = {}
        for i, l in ipairs(m:type(1).labels) do after[i] = l.color end
        assert.are.same(before, after)
    end)

    it("salvar como meu preset cria um arquivo com id novo", function()
        local path, id = m:saveAs("Romance de época", "pt")
        assert.truthy(id:match("^romance%-de%-epoca%-....$"))
        assert.are.equal("/user/" .. id .. ".json", path)
        assert.are.equal(id, m.preset_id)
        local data = json.decode(files[path])
        assert.are.equal("Romance de época", data.name.pt)
        assert.are.equal(id, m:finish())
    end)
    it("dois presets com o mesmo nome ganham códigos diferentes", function()
        local _p1, id1 = m:saveAs("Romance de época", "pt")
        local _p2, id2 = m:saveAs("Romance de época", "pt")
        assert.are_not.equal(id1, id2)
    end)
    it("o código interno não usa letras que se confundem", function()
        for _i = 1, 50 do
            assert.is_nil(Model.code():find("[01lio]"))
        end
    end)
    it("começar em branco: estilos do KOReader, cores como rótulo, tudo como exemplo", function()
        m:startBlank()
        m.lang = "pt"
        assert.is_nil(m.preset_id)
        local types = m:types()
        assert.are.equal(4, #types)
        assert.are.equal("Realce", types[1].name.pt)
        assert.are.equal("strike", types[3].mask)
        assert.are.equal(10, #types[1].labels)
        assert.are.equal("vermelho", m:label(1, "red").label.pt)
        m:setName(2, "lorem", "pt")
        m:setLabel(2, "blue", { label = "ipsum" }, "pt")
        m:setPresetName("Leituras leves", "pt")
        local id = m:finish()
        -- o id leva um código interno de 4 caracteres, que a pessoa não vê
        assert.truthy(id:match("^leituras%-leves%-[2-9a-z][2-9a-z][2-9a-z][2-9a-z]$"))
        local data = json.decode(files["/user/" .. id .. ".json"])
        assert.are.equal("Leituras leves", data.name.pt)
        assert.are.equal("ipsum", data.types[2].labels[7].label.pt)
        assert.is_nil(data.author)
        -- escolher outro preset sai do modo em branco
        m:startBlank()
        m:choose("preset-teste")
    end)
    it("preset criado do zero pode levar autoria com apelido", function()
        m:startBlank()
        m.lang = "pt"
        m:setPresetName("Lorem", "pt")
        m:setAuthor("  @fulana ")
        local id = m:finish()
        local data = json.decode(files["/user/" .. id .. ".json"])
        assert.are.equal("@fulana", data.author)
        m:startBlank()
        m:setAuthor("@fulana")
        m:setAuthor("   ")
        assert.is_nil(m.draft.author)
    end)

    it("começar em branco parte do mesmo conteúdo do Vanilla+", function()
        local Preset = require("konnotation/preset")
        local v, b = Preset.serialize(store:get("vanilla-plus")), Preset.serialize(Preset.normalize(Model.blankPreset()))
        assert.are.same(v.types, b.types)
        assert.are.equal("vanilla-plus", store:defaultId())
    end)

    it("em branco sem mudar nada é o próprio Vanilla+; mudou algo, vira um preset novo", function()
        m:startBlank()
        assert.is_true(m:isPlainVanilla())
        assert.are.equal("vanilla-plus", m:finish())
        assert.is_nil(next(files))
        m:startBlank()
        m:setMask(1, "wavy")
        assert.are.equal("Ondulado", m:type(1).name.pt)
        m:setMask(1, "highlighter") -- voltou: o nome também
        assert.is_true(m:isPlainVanilla())
        m:setName(2, "lorem", "pt")
        m:setMask(2, "dots")
        assert.are.equal("lorem", m:type(2).name.pt)
        m:setMask(1, "wavy")
        assert.is_false(m:isPlainVanilla())
        local id = m:finish()
        assert.are_not.equal("vanilla-plus", id)
        assert.is_not_nil(files["/user/" .. id .. ".json"])
    end)

    it("ordem da lista: os do plugin, os da pessoa e o Vanilla+ por último", function()
        local ids = {}
        for _i, p in ipairs(store:list()) do ids[#ids + 1] = p.id end
        assert.are.same({ "ks-special", "notice-and-note-inspired", "how-to-mark-a-book-inspired", "preset-teste", "vanilla-plus" }, ids)
    end)

    it("primeira vez: o KS special já vem marcado, mas quem pula fica com o Vanilla+", function()
        local st = new_store()
        assert.are.equal("ks-special", st:suggestedId())
        assert.are.equal("vanilla-plus", st:defaultId())
        st:setDefault("notice-and-note-inspired") -- já escolheu antes: vale a escolha
        assert.are.equal("notice-and-note-inspired", st:suggestedId())
        st:setDefault("preset-que-sumiu")
        assert.are.equal("ks-special", st:suggestedId())
    end)
end)

