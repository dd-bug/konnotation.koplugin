--[[--
A fonte de emojis (Noto Emoji, desenho em negrito, OFL 1.1).

O arquivo vem com o plugin (fonts/NotoEmoji-KOnnotation.ttf). Com a permissão da pessoa, ele é
copiado pra pasta de fontes do KOReader e entra como fonte de reserva da interface
(font_ui_fallbacks), sem tirar as que a pessoa já escolheu. Vale pro KOReader todo e precisa
reiniciar.

O arquivo foi gerado da fonte variável do Google Fonts com o peso 700 (negrito) fixo, e marcado
como "Regular" por dentro: o KOReader só oferece como fonte de reserva as que não se dizem negrito.

The emoji font: Noto Emoji at weight 700, installed (with permission) as a UI fallback font.
--]]

local EmojiFont = {}

EmojiFont.FILE = "NotoEmoji-KOnnotation.ttf"
EmojiFont.MAX_FALLBACKS = 4 -- o KOReader aceita no máximo 4 fontes de reserva a mais
EmojiFont.KEY_ASKED = "konnotation_emoji_font_declined"

-- Tamanho fixo dos emojis: 115% da letra (escolha de dd-bug; 120% cortava no Kindle). Acima disso o emoji é
-- cortado em cima, porque a altura da linha segue a letra.
EmojiFont.SCALE = 115

--- O tamanho dos emojis (em %).
function EmojiFont.scale()
    return EmojiFont.SCALE
end

--- Tamanho do emoji: a letra × 115%. Letra pequena ainda cresce até 16
-- (no máximo 15% a mais), pra o emoji não virar um borrão.
function EmojiFont.size(size, pct)
    if type(size) ~= "number" then return size end
    pct = pct or EmojiFont.scale()
    return math.max(size * pct / 100, math.min(16, size * 1.15))
end

--- O caminho é o da nossa fonte?
function EmojiFont.isOurs(path)
    return type(path) == "string" and path:find("NotoEmoji%-KOnnotation", 1) ~= nil
end

--- Lista nova de fontes de reserva com a nossa no fim, sem tirar nenhuma.
-- Devolve (lista, "ok" | "already" | "full").
function EmojiFont.withOurs(list, path)
    local out = {}
    for _i, p in ipairs(list or {}) do
        if EmojiFont.isOurs(p) then return list, "already" end
        out[#out + 1] = p
    end
    if #out >= EmojiFont.MAX_FALLBACKS then return list, "full" end
    out[#out + 1] = path
    return out, "ok"
end

-- Daqui pra baixo, só no KOReader. ----------------------------------------------------------

--- Pasta de fontes do KOReader (a "fonts" ao lado do programa).
function EmojiFont.fontDir()
    local ok, FontList = pcall(require, "fontlist")
    return (ok and FontList.fontdir) or "./fonts"
end

function EmojiFont.installedPath()
    return EmojiFont.fontDir() .. "/" .. EmojiFont.FILE
end

--- Ligada: o arquivo está na pasta e está nas fontes de reserva.
function EmojiFont.isOn()
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(EmojiFont.installedPath(), "mode") ~= "file" then return false end
    for _i, p in ipairs(G_reader_settings:readSetting("font_ui_fallbacks") or {}) do
        if EmojiFont.isOurs(p) then return true end
    end
    return false
end

--- Já está ligada nesta sessão (depois de reiniciar)?
function EmojiFont.isActive()
    local ok, Font = pcall(require, "ui/font")
    if not ok then return false end
    for _i, p in ipairs(Font.fallbacks or {}) do
        if EmojiFont.isOurs(p) then return true end
    end
    return false
end

local function copy(src, dst)
    local fi = io.open(src, "rb")
    if not fi then return false end
    local data = fi:read("*a")
    fi:close()
    return require("konnotation/safewrite").write(dst, data) == true
end

--- Copia o arquivo e liga como fonte de reserva. Devolve "ok" | "already" | "full" | "copy".
function EmojiFont.install(plugin_path)
    local lfs = require("libs/libkoreader-lfs")
    local dst = EmojiFont.installedPath()
    if lfs.attributes(dst, "mode") ~= "file" then
        if not copy(plugin_path .. "/fonts/" .. EmojiFont.FILE, dst) then return "copy" end
    end
    -- O menu de fontes de reserva do KOReader guarda o caminho como a lista de fontes o vê.
    local path = dst
    local ok, FontList = pcall(require, "fontlist")
    if ok then
        FontList.fontlist = {}
        local okl, all = pcall(FontList.getFontList, FontList)
        if okl and type(all) == "table" then
            for _i, p in ipairs(all) do
                if EmojiFont.isOurs(p) then path = p break end
            end
        end
    end
    local list, status = EmojiFont.withOurs(G_reader_settings:readSetting("font_ui_fallbacks"), path)
    if status == "ok" then G_reader_settings:saveSetting("font_ui_fallbacks", list) end
    G_reader_settings:delSetting(EmojiFont.KEY_ASKED)
    return status
end

--- Desliga (tira das fontes de reserva; o arquivo fica na pasta).
function EmojiFont.uninstall()
    local out = {}
    for _i, p in ipairs(G_reader_settings:readSetting("font_ui_fallbacks") or {}) do
        if not EmojiFont.isOurs(p) then out[#out + 1] = p end
    end
    if #out == 0 then G_reader_settings:delSetting("font_ui_fallbacks")
    else G_reader_settings:saveSetting("font_ui_fallbacks", out) end
end

--- Uma letra do KOReader com os emojis no nosso tamanho, para as janelas do plugin.
-- A letra de sempre não muda: na barra de status, um emoji maior passava da faixa que o KOReader limpa e deixava
-- um risquinho em cima dela. Por isso devolvemos uma cópia, que só difere na fonte de reserva dos emojis.
function EmojiFont.big(face)
    if type(face) ~= "table" or type(face.getFallbackFont) ~= "function" or not EmojiFont.isActive() then return face end
    if face._konnotation_big then return face._konnotation_big end
    local Font = require("ui/font")
    local out, own = {}, {}
    for k, v in pairs(face) do out[k] = v end
    out.fallbacks = nil
    out.getFallbackFont = function(num)
        if own[num] ~= nil then return own[num] end
        local f = face.getFallbackFont(num)
        if num > 0 and f and EmojiFont.isOurs(f.realname) then
            local larger = Font:getFace(f.realname, EmojiFont.size(face.orig_size))
            f = larger and larger.getFallbackFont(0) or f -- (0): é assim que o KOReader completa as medidas da letra
        end
        own[num] = f
        return f
    end
    out._konnotation_big = out
    face._konnotation_big = out
    return out
end

-- A mesma letra sem a nossa fonte de reserva: os ícones são os do próprio KOReader.
local function plain(face)
    local out, own = {}, {}
    for k, v in pairs(face) do out[k] = v end
    out.fallbacks, out._konnotation_big = nil, nil
    out.getFallbackFont = function(num)
        if num == 0 then return face.getFallbackFont(0) end
        if own[num] == nil then
            local from, seen = 0, 0
            while seen < num do
                from = from + 1
                local f = face.getFallbackFont(from)
                if not f then own[num] = false break end
                if not EmojiFont.isOurs(f.realname) then
                    seen = seen + 1
                    own[num] = f
                end
            end
        end
        return own[num]
    end
    return out
end

--- A barra de status fica como o KOReader a desenha: os ícones da nossa fonte são mais altos e passavam da faixa
-- que ele limpa, deixando um risquinho na página (o relógio, a ampulheta).
function EmojiFont.leaveFooter(footer)
    if not footer or type(footer.updateFooterFont) ~= "function" or footer._konnotation_plain or not EmojiFont.isActive() then return end
    footer._konnotation_plain = true
    local Font = require("ui/font")
    local orig = footer.updateFooterFont
    footer.updateFooterFont = function(self, ...)
        local out = orig(self, ...)
        pcall(function()
            local tw = self.footer_text
            local face, bold = Font:getAdjustedFace(tw.face, tw.bold)
            tw.face, tw.bold, tw._face_adjusted = plain(face), bold, true
            self.footer_text_face = plain(self.footer_text_face)
        end)
        return out
    end
    footer:updateFooterFont()
end

return EmojiFont
