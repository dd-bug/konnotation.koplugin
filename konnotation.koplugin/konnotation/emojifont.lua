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

--- Faz as letras já abertas buscarem de novo a fonte de emojis (no tamanho novo).
function EmojiFont.refresh()
    local ok, Font = pcall(require, "ui/font")
    if not ok then return end
    for _k, f in pairs(Font.faces or {}) do
        if type(f) == "table" then f.fallbacks = nil end
    end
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
    local fo = io.open(dst, "wb")
    if not fo then return false end
    fo:write(data)
    fo:close()
    return true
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

--- Emoji do tamanho certo: só a nossa fonte muda de tamanho, e só uma vez.
function EmojiFont.patchSize()
    local Font = require("ui/font")
    if Font._konnotation_emoji_size then return end
    local orig = Font.getFace
    Font._konnotation_emoji_size = orig
    Font.getFace = function(self, font, size, faceindex)
        if size and EmojiFont.isOurs(font) then size = EmojiFont.size(size) end
        return orig(self, font, size, faceindex)
    end
end

return EmojiFont
