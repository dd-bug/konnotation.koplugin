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
    local pt = json.decode(read("konnotation.koplugin/lang/pt.json"))

    after_each(function() I18n.setLang(nil) end)

    it("os arquivos abrem e têm o nome do idioma", function()
        assert.equals("English", en._language_name)
        assert.equals("Português", pt._language_name)
    end)

    it("toda chave do português existe no inglês", function()
        for k in pairs(pt) do assert.is_truthy(en[k], k) end
    end)

    it("os %1, %2... são os mesmos nos dois idiomas", function()
        for k, v in pairs(pt) do
            local function marks(s)
                local t = {}
                for n in s:gmatch("%%(%d)") do t[#t + 1] = n end
                table.sort(t)
                return table.concat(t, ",")
            end
            assert.equals(marks(en[k]), marks(v), k)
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
        assert.same({ "en", "pt" }, codes)
    end)
end)
