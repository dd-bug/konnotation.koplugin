package.path = "konnotation.koplugin/?.lua;" .. package.path
local Updater = require("konnotation/updater")

describe("Procurar atualização", function()
    it("compara versões", function()
        assert.is_true(Updater.isNewer("v0.9.40", "0.9.39"))
        assert.is_true(Updater.isNewer("1.0", "0.9.99"))
        assert.is_true(Updater.isNewer("0.9.100", "0.9.39"))
        assert.is_false(Updater.isNewer("v0.9.39", "0.9.39"))
        assert.is_false(Updater.isNewer("0.9.3", "0.9.39"))
        assert.is_false(Updater.isNewer(nil, "0.9.39"))
    end)
    it("lê a release: versão, o que mudou e o zip deste repositório", function()
        local base = "https://github.com/" .. Updater.REPO .. "/releases/download/v1.2.0/"
        local data = { tag_name = "v1.2.0", body = "**Minor update**\r\n\r\nNew `masks`.\n\n\n**Install:** download it.\n",
            assets = { { name = "outro.zip", browser_download_url = base .. "outro.zip" },
                { name = Updater.ASSET, browser_download_url = base .. Updater.ASSET } } }
        assert.are.same({ version = "1.2.0", notes = "Minor update\n\nNew masks.", url = base .. Updater.ASSET }, Updater.parseRelease(data))
        data.assets[2].browser_download_url = "https://exemplo.com/" .. Updater.ASSET
        assert.is_nil(Updater.parseRelease(data))
        assert.is_nil(Updater.parseRelease({ tag_name = "v1.2.0" }))
        assert.is_nil(Updater.parseRelease({ message = "Not Found" }))
    end)
    it("só aceita arquivos da pasta do plugin", function()
        assert.is_true(Updater.safeEntry("konnotation.koplugin/main.lua"))
        assert.is_true(Updater.safeEntry("konnotation.koplugin/"))
        assert.is_false(Updater.safeEntry("konnotation.koplugin/../x.lua"))
        assert.is_false(Updater.safeEntry("/etc/passwd"))
        assert.is_false(Updater.safeEntry("outra/main.lua"))
        assert.is_false(Updater.safeEntry("konnotation.kopluginX/a"))
    end)

    describe("baixar", function()
        local answers, calls, dest
        local mods = { "ssl.https", "ltn12", "socket", "socketutil" }
        local saved = {}
        before_each(function()
            calls, dest = {}, os.tmpname()
            for _i, m in ipairs(mods) do saved[m] = package.loaded[m] end
            package.loaded["ltn12"] = { sink = {
                table = function() return function() return 1 end end,
                file = function(f) return function(c) if c then return f:write(c) end f:close() return 1 end end,
            } }
            package.loaded["socket"] = { skip = function(n, ...) return select(n + 1, ...) end }
            package.loaded["socketutil"] = { set_timeout = function() end, reset_timeout = function() end }
            package.loaded["ssl.https"] = { request = function(r)
                calls[#calls + 1] = r
                local a = table.remove(answers, 1)
                if type(a) == "string" then r.sink("metade") return nil, a end
                if a[1] == 200 then r.sink("inteiro") end
                r.sink(nil)
                return 1, a[1], a[2] or {}
            end }
        end)
        after_each(function()
            for _i, m in ipairs(mods) do package.loaded[m] = saved[m] end
            os.remove(dest)
        end)

        it("a rede caiu no meio: tenta de novo do começo, sem mandar chave nenhuma", function()
            local go = { 302, { location = "https://codeload.github.com/x" } }
            answers = { go, "timeout", go, { 200 } }
            assert.is_true(Updater.download("https://github.com/x", dest))
            assert.are.equal(4, #calls)
            for _i, c in ipairs(calls) do assert.is_nil(c.headers["Authorization"]) end
            local f = io.open(dest); assert.are.equal("inteiro", f:read("*a")); f:close()
        end)

        it("diz o motivo e só insiste quando é a rede", function()
            answers = { "timeout", "closed", "timeout" }
            assert.are.same({ false, "net" }, { Updater.download("https://github.com/x", dest) })
            assert.are.equal(3, #calls)
            answers = { "No space left on device" }
            assert.are.same({ false, "disk" }, { Updater.download("https://github.com/x", dest) })
            answers = { { 404 } }
            assert.are.same({ false, "none" }, { Updater.download("https://github.com/x", dest) })
            assert.are.equal(5, #calls)
        end)
    end)
end)
