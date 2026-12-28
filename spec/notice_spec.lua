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

    it("a ajuda dos itens do menu também leva o símbolo, em todos os níveis, e o KOReader fica com o dele", function()
        local before, later = package.loaded["ui/uimanager"], {}
        package.loaded["ui/uimanager"] = { nextTick = function(_s, fn) later[#later + 1] = fn end }
        local Info = package.loaded["ui/widget/infomessage"]
        Info.icon = "notice-info"
        local function held(item)
            local text = item.help_text_func and item.help_text_func() or item.help_text
            local icon = text and Info.icon
            for _i, fn in ipairs(later) do fn() end
            later = {}
            return text, icon
        end
        local items = Notice.menu{
            { text = "a", help_text = "ajuda" },
            { text = "b", help_text_func = function() end },
            { text = "c", sub_item_table_func = function() return { { text = "d", help_text = "dentro" } } end },
            { text = "e", sub_item_table = { { text = "f", help_text = "fixo" } } },
            { text = "g", help_text = "de cima", sub_item_table_func = function()
                return { { text = "h", sub_item_table = { { text = "i" } } }, { text = "j", help_text = "própria" } }
            end },
        }
        local all = { items[1], items[3].sub_item_table_func()[1], items[4].sub_item_table[1] }
        local inside = items[5].sub_item_table_func() -- sem ajuda própria, vale a da linha de cima
        all[4], all[5], all[6] = inside[1], inside[1].sub_item_table[1], inside[2]
        for i, want in ipairs({ "ajuda", "dentro", "fixo", "de cima", "de cima", "própria" }) do
            local text, icon = held(all[i])
            assert.equal(want, text)
            assert.truthy(icon:find("konnotation_highlighter$"))
            assert.equal("notice-info", Info.icon)
        end
        assert.is_nil((held(items[2])))
        package.loaded["ui/uimanager"] = before
    end)

    it("nenhuma janela do plugin escapa do símbolo", function()
        for f in io.popen("ls konnotation.koplugin/*.lua konnotation.koplugin/konnotation/*.lua"):lines() do
            if not f:find("notice.lua", 1, true) then
                local fh = io.open(f); local src = fh:read("*a"); fh:close()
                for _i, bad in ipairs({ "ui/widget/infomessage", "ui/widget/confirmbox", "ui/widget/multiconfirmbox", "askForRestart" }) do
                    assert.is_nil(src:find(bad, 1, true), f .. ": " .. bad)
                end
            end
        end
    end)
end)
