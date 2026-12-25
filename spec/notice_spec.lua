-- Os avisos com o símbolo do plugin (konnotation/notice.lua).
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("avisos", function()
    local MODS = { "datastorage", "libs/libkoreader-lfs", "ui/widget/infomessage", "ui/widget/confirmbox", "konnotation/notice" }
    local saved, files, Notice
    before_each(function()
        saved, files = {}, { ["/k/p/icons/konnotation_highlighter.svg"] = true, ["/k/p/icons/margin-warning.svg"] = true }
        for _i, m in ipairs(MODS) do saved[m] = package.loaded[m]; package.loaded[m] = nil end
        package.loaded["datastorage"] = { getDataDir = function() return "/k" end }
        package.loaded["libs/libkoreader-lfs"] = { attributes = function(f) return files[f] and "file" or nil end }
        local same = { new = function(_s, o) return o end }
        package.loaded["ui/widget/infomessage"], package.loaded["ui/widget/confirmbox"] = same, same
        Notice = require("konnotation/notice")
        Notice.path = "/k/p"
    end)
    after_each(function() for _i, m in ipairs(MODS) do package.loaded[m] = saved[m] end end)

    it("leva o símbolo do plugin; o que não tem volta, o alerta", function()
        assert.truthy(Notice.Info:new{ text = "a" }.icon:find("k/p/icons/konnotation_highlighter$"))
        assert.truthy(Notice.Ask:new{ text = "a" }.icon:find("k/p/icons/konnotation_highlighter$"))
        assert.truthy(Notice.Ask:new{ text = "a", danger = true }.icon:find("k/p/icons/margin%-warning$"))
        assert.is_nil(Notice.Info:new{ text = "a", show_icon = false }.icon)
    end)
    it("a pergunta sempre tem o Cancelar no idioma do plugin", function()
        assert.equal(require("konnotation/i18n").tr("cancel"), Notice.Ask:new{ text = "a" }.cancel_text)
        assert.equal("Depois", Notice.Ask:new{ text = "a", cancel_text = "Depois" }.cancel_text)
    end)
    it("o símbolo é sempre o do plugin, com qualquer pacote de ícones; só o arquivo da pessoa troca", function()
        files["/k/icons/lookup.highlight.svg"] = true
        assert.truthy(Notice.Info:new{ text = "a" }.icon:find("k/p/icons/konnotation_highlighter$"))
        files["/k/icons/konnotation_highlighter.png"] = true
        assert.equal("konnotation_highlighter", Notice.Info:new{ text = "a" }.icon)
        for k in pairs(files) do files[k] = nil end
        assert.is_nil(Notice.Info:new{ text = "a" }.icon)
    end)
end)
