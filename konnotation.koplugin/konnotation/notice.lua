--[[--
Os avisos e as perguntas do plugin: as janelas do KOReader, com o símbolo do plugin no lugar do "?" e do "i".

O que não tem volta leva o triângulo de alerta (danger = true). O "Cancelar" segue o idioma do plugin.

The plugin's notices and questions: KOReader's own dialogs with the plugin's symbol.
--]]

local Notice = {
    path = nil, -- a pasta do plugin (main.lua preenche)
}

local ICON_NAME = "konnotation_highlighter"

--- Um ícone da pasta do plugin, pelo NOME, que é como o KOReader acha ícones de aba e de aviso: o nome sobe
-- até a raiz ("../" várias vezes) e desce até o arquivo, sem gravar nada em koreader/icons (como o Bookshelf).
function Notice.own(name, path)
    local abs = path or Notice.path
    if not abs then return end
    local lfs = require("libs/libkoreader-lfs")
    if abs:sub(1, 1) ~= "/" then abs = (lfs.currentdir() or "") .. "/" .. abs:gsub("^%./", "") end
    local base = abs:gsub("/+$", "") .. "/icons/" .. name
    if lfs.attributes(base .. ".svg", "mode") ~= "file" then return end
    return ("../"):rep(40) .. base:gsub("^/+", "")
end

--- O símbolo do plugin (o da aba), nesta ordem:
--   1) o da pessoa: koreader/icons/konnotation_highlighter.svg (ou .png);
--   2) o marca-texto cheio do Phosphor (MIT), que vem com o plugin: é o símbolo oficial, igual em toda
--      interface e com qualquer pacote de ícones.
function Notice.symbol(path)
    local lfs = require("libs/libkoreader-lfs")
    local dir = require("datastorage"):getDataDir() .. "/icons/"
    for _j, ext in ipairs({ ".svg", ".png" }) do
        if lfs.attributes(dir .. ICON_NAME .. ext, "mode") == "file" then return ICON_NAME end
    end
    return Notice.own(ICON_NAME, path)
end

-- Sem achar o ícone, fica o do KOReader: um aviso nunca deixa de aparecer por causa do símbolo.
local function icon_of(danger)
    local ok, icon = pcall(danger and Notice.own or Notice.symbol, danger and "margin-warning" or nil)
    return ok and icon or nil
end

--- Aviso. Usa-se como o InfoMessage do KOReader: Info:new{ text = … }.
Notice.Info = {
    new = function(_self, o)
        if o.show_icon ~= false and not o.image then o.icon = o.icon or icon_of() end
        return require("ui/widget/infomessage"):new(o)
    end,
}

--- Pergunta. Usa-se como o ConfirmBox do KOReader; danger = true para o que não tem volta.
Notice.Ask = {
    new = function(_self, o)
        o.icon = o.icon or icon_of(o.danger)
        o.cancel_text = o.cancel_text or require("konnotation/i18n").tr("cancel")
        return require("ui/widget/confirmbox"):new(o)
    end,
}

--- "Reinicie o KOReader": a mesma pergunta que o KOReader faz, com o símbolo e o idioma do plugin.
function Notice.restart(text)
    local tr, UIManager = require("konnotation/i18n").tr, require("ui/uimanager")
    UIManager:nextTick(function()
        if not require("device"):canRestart() then return UIManager:show(Notice.Info:new{ text = text }) end
        UIManager:show(Notice.Ask:new{
            text = text,
            ok_text = tr("restart_now"),
            cancel_text = tr("restart_later"),
            ok_callback = function() UIManager:broadcastEvent(require("ui/event"):new("Restart")) end,
        })
    end)
end

--- A ajuda de segurar um item do nosso menu. Quem abre o aviso é o menu do KOReader, logo depois de pedir o
-- texto: o símbolo dele é trocado só nesse instante, e os avisos do KOReader continuam com o "i".
local function help_with_symbol(help)
    return function(...)
        local out = help(...)
        local icon = out and icon_of()
        if icon then
            local InfoMessage = require("ui/widget/infomessage")
            if InfoMessage.icon ~= icon then
                local before = rawget(InfoMessage, "icon")
                InfoMessage.icon = icon
                require("ui/uimanager"):nextTick(function() InfoMessage.icon = before end)
            end
        end
        return out
    end
end

--- Prepara os itens do menu, e os de dentro deles, para a ajuda sair com o símbolo do plugin.
-- Uma linha sem ajuda própria mostra a da linha de cima: segurar qualquer item explica alguma coisa.
function Notice.menu(items, above)
    for _i, it in ipairs(items or {}) do
        if not it._konnotation_help then
            it._konnotation_help = true
            local text, func = it.help_text, it.help_text_func
            local function help(...) return func and func(...) or text or (above and above(...)) end
            if text or func or above then it.help_text_func = help_with_symbol(help) end
            if it.sub_item_table then Notice.menu(it.sub_item_table, help) end
            local build = it.sub_item_table_func
            if build then it.sub_item_table_func = function(...) return Notice.menu(build(...), help) end end
        end
    end
    return items
end

return Notice
