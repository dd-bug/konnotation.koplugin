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

return Notice
