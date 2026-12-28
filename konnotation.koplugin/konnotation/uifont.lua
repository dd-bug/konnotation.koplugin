--[[--
A letra das telas do plugin (painel, ajuste do trecho, guia, configuração rápida, desfazer).

Padrão: Noto Sans, que vem com o KOReader. A pessoa pode escolher a letra da interface do
KOReader ("cfont" e "tfont") ou outra entre as que ele já tem.
As janelas do próprio KOReader (mensagens, teclado, menus) continuam com a letra dele.

Font of the plugin's own screens; default is Noto Sans.
]]

local Font = require("ui/font")

local UIFont = {}

-- Os emojis um pouco maiores valem só aqui, nas letras das janelas do plugin.
local function big(face) return require("konnotation/emojifont").big(face) end

UIFont.KEY = "konnotation_ui_font" -- nome da família ("Noto Serif"); nil = Noto Sans; "koreader" = a do KOReader
UIFont.DEFAULT = "Noto Sans"
UIFont.KOREADER = "koreader"
-- Semi-negrito: vai no campo `bold` de um TextWidget com a letra normal. O KOReader engrossa a
-- própria letra, e a palavra não fica mais larga.
UIFont.SEMI = Font.FORCE_SYNTHETIZED_BOLD

-- família -> { regular = nome pro getFace, bold = nome pro getFace }
-- A padrão já vem pronta: abrir uma tela não precisa ler a lista de letras do aparelho.
local cache = { [UIFont.DEFAULT] = { regular = "noto/NotoSans-Regular.ttf", bold = "noto/NotoSans-Bold.ttf" } }

-- Letras que não servem pra texto em português ou inglês.
local SKIP = { "Arabic", "Bengali", "Devanagari", "CJK", "Symbol", "Dingbat", "symbols", "Nerd", "Naskh", "Emoji" }
local function skip(name)
    for _i, s in ipairs(SKIP) do
        if name:find(s, 1, true) then return true end
    end
    return false
end

local function fontList()
    local ok, FontList = pcall(require, "fontlist")
    if not ok or type(FontList) ~= "table" then return nil end
    pcall(FontList.getFontList, FontList)
    return FontList
end

-- O nome que o Font:getFace entende: o caminho dentro da pasta de letras do KOReader, ou só o
-- nome do arquivo (ele procura nas outras pastas).
local function faceName(FontList, path)
    local dir = (FontList.fontdir or "./fonts") .. "/"
    if path:sub(1, #dir) == dir then return path:sub(#dir + 1) end
    return path:match("([^/]+)$") or path
end

--- As famílias que dá pra escolher, em ordem alfabética.
function UIFont.families()
    local FontList = fontList()
    if not FontList or type(FontList.fontnames) ~= "table" then return {} end
    local out = {}
    for name, list in pairs(FontList.fontnames) do
        if type(name) == "string" and not skip(name) then
            -- Entre os arquivos sem itálico, o "Regular" ganha dos de outro peso (SemiBold, Light...).
            local regular, bold, r_score, b_score = nil, nil, -1, -1
            local function score(path)
                local f = path:match("([^/]+)$") or path
                if f:find("Regular") or f:find("%-Reg%.") or f:find("Book") then return 3 end
                for _i, w in ipairs({ "Semi", "Medium", "Light", "Thin", "Black", "Heavy", "Extra", "Ultra", "Med" }) do
                    if f:find(w) then return 0 end
                end
                return 1
            end
            for _i, v in ipairs(list) do
                if type(v) == "table" and type(v.path) == "string" and not v.italic then
                    local sc = score(v.path)
                    if v.bold then
                        if sc > b_score or (v.path:find("Bold") and not v.path:find("Semi") and b_score < 2) then
                            bold, b_score = v.path, (v.path:find("Bold") and not v.path:find("Semi")) and 2 or sc
                        end
                    elseif sc > r_score then
                        regular, r_score = v.path, sc
                    end
                end
            end
            if regular then
                cache[name] = { regular = faceName(FontList, regular), bold = bold and faceName(FontList, bold) }
                out[#out + 1] = name
            end
        end
    end
    table.sort(out)
    return out
end

local function family(name)
    if not name or name == "" then return nil end
    if not cache[name] then UIFont.families() end
    return cache[name]
end

--- Nome da letra em uso (UIFont.KOREADER = a da interface do KOReader).
function UIFont.current()
    local name = G_reader_settings and G_reader_settings:readSetting(UIFont.KEY)
    if type(name) ~= "string" or name == "" then return UIFont.DEFAULT end
    return name
end

--- Guarda a escolha (nil = a do KOReader, a primeira linha da janela de letras).
function UIFont.choose(name)
    if name == UIFont.DEFAULT then G_reader_settings:delSetting(UIFont.KEY)
    else G_reader_settings:saveSetting(UIFont.KEY, name or UIFont.KOREADER) end
end

local function chosen()
    local name = UIFont.current()
    if name == UIFont.KOREADER then return nil end
    return family(name) or family(UIFont.DEFAULT)
end

--- Uma família pelo nome (nil se não existir).
function UIFont.faceOf(name, size, bold)
    local c = family(name)
    if not c then return nil end
    local ok, face = pcall(Font.getFace, Font, (bold and c.bold) or c.regular, size)
    if ok and face then return big(face) end
end

--- A letra do leitor: a do livro aberto ou, sem livro, a que o KOReader usa nos livros novos.
-- Sem nenhuma das duas, a Noto Serif.
function UIFont.reader(ui, size)
    local name = ui and ui.font and ui.font.font_face
    if type(name) ~= "string" or name == "" then name = G_reader_settings and G_reader_settings:readSetting("cre_font") end
    return type(name) == "string" and UIFont.faceOf(name, size)
        or big(Font:getFace("noto/NotoSerif-Regular.ttf", size))
end

--- Letra normal (bold = false) ou negrito (bold = true) no tamanho pedido.
function UIFont.face(size, bold)
    local c = chosen()
    if c then
        local f = (bold and c.bold) or c.regular
        local ok, face = pcall(Font.getFace, Font, f, size)
        if ok and face then return big(face) end
    end
    return big(Font:getFace(bold and "tfont" or "cfont", size))
end

return UIFont
