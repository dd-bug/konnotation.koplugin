package.path = "konnotation.koplugin/?.lua;" .. package.path
local json = require("dkjson")
local I18n = require("konnotation/i18n")

local function read(path)
    local f = assert(io.open(path, "r"))
    local s = f:read("*a")
    f:close()
    return s
end

describe("traduções em lang/*.json", function()
    local en = json.decode(read("konnotation.koplugin/lang/en.json"))
    local names = { pt = "Português", es = "Español", fr = "Français", it = "Italiano" }
    local langs = {}
    for code in pairs(names) do langs[code] = json.decode(read("konnotation.koplugin/lang/" .. code .. ".json")) end
    -- Iguais em todos os idiomas: ficam só no inglês.
    local ONLY_EN = { plugin_name = true, legacy_name = true }

    after_each(function() I18n.setLang(nil) end)

    it("os arquivos abrem e têm o nome do idioma", function()
        assert.equals("English", en._language_name)
        for code, t in pairs(langs) do assert.equals(names[code], t._language_name) end
    end)

    it("os outros idiomas têm as mesmas chaves do inglês, sem faltar nem sobrar", function()
        for code, t in pairs(langs) do
            for k in pairs(t) do assert.is_truthy(en[k], code .. ": " .. k) end
            for k in pairs(en) do assert.is_truthy(t[k] or ONLY_EN[k], code .. ": falta " .. k) end
        end
    end)

    it("os %1, %2... e os trechos marcados são os mesmos em todos os idiomas", function()
        local function marks(s, pattern)
            local t = {}
            for n in s:gmatch(pattern) do t[#t + 1] = n end
            table.sort(t)
            return table.concat(t, ",")
        end
        for code, t in pairs(langs) do
            for k, v in pairs(t) do
                assert.equals(marks(en[k], "%%(%d)"), marks(v, "%%(%d)"), code .. ": " .. k)
                if k == "w1_page" or k == "qs_try_page" then
                    assert.equals(marks(en[k], "%[(%d):"), marks(v, "%[(%d):"), code .. ": " .. k)
                end
            end
        end
    end)

    it("tr usa o idioma e cai no inglês", function()
        I18n.setLang("pt")
        assert.equals("Idioma do plugin", I18n.tr("lang"))
        assert.equals("KOnnotation Suite", I18n.tr("plugin_name"))
        I18n.setLang("xx")
        assert.equals("Plugin language", I18n.tr("lang"))
        assert.equals("nao_existe", I18n.tr("nao_existe"))
    end)

    it("toda chave usada no código existe no inglês", function()
        local files = io.popen("ls konnotation.koplugin/*.lua konnotation.koplugin/konnotation/*.lua")
        local missing = {}
        for file in files:lines() do
            local src = read(file)
            for key in src:gmatch("tr%(\"([%w_]+)\"[,%)]") do
                if not en[key] then missing[#missing + 1] = file .. ": " .. key end
            end
        end
        files:close()
        assert.same({}, missing)
    end)

    it("lista os idiomas disponíveis", function()
        local codes = {}
        for _i, l in ipairs(I18n.available()) do codes[#codes + 1] = l.code end
        assert.same({ "en", "es", "fr", "it", "pt" }, codes)
    end)
end)
