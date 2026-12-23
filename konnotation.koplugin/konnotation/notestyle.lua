--[[--
Como a nota aparece pra ler (no painel de consulta e na janela de ler a nota inteira):
letra, tamanho, alinhamento e quantas linhas o painel mostra antes do "Ver nota inteira".

Cada opção vazia (nil) segue o padrão: a letra do plugin, o tamanho do painel, à esquerda e
as linhas do tamanho do painel (6 no padrão, 4 no fino).

How notes look when read: font, size, alignment and preview lines.
--]]

local NoteStyle = {}

NoteStyle.KEY_FONT = "konnotation_note_font"   -- família; nil = a letra do plugin
NoteStyle.KEY_SIZE = "konnotation_note_size"   -- número; nil = o tamanho do painel
NoteStyle.KEY_ALIGN = "konnotation_note_align" -- "left" | "justify" | "center"; nil = left
NoteStyle.KEY_LINES = "konnotation_note_lines" -- número; nil = o do painel

NoteStyle.SIZES = { 14, 16, 18, 20, 22, 24, 26, 28 }
NoteStyle.LINES = { 2, 3, 4, 6, 8, 10, 12 }

local function get(key)
    return G_reader_settings and G_reader_settings:readSetting(key)
end

function NoteStyle.font() return get(NoteStyle.KEY_FONT) end
function NoteStyle.size(default) return tonumber(get(NoteStyle.KEY_SIZE)) or default end
function NoteStyle.lines(default) return tonumber(get(NoteStyle.KEY_LINES)) or default end
function NoteStyle.align() return get(NoteStyle.KEY_ALIGN) or "left" end

--- A letra da nota no tamanho escolhido (ou no `default_size`).
function NoteStyle.face(default_size)
    local size = NoteStyle.size(default_size)
    local UIFont = require("konnotation/uifont")
    return UIFont.faceOf(NoteStyle.font(), size) or UIFont.face(size)
end

--- Opções de alinhamento pro TextBoxWidget: alignment e justified.
function NoteStyle.boxOptions()
    local a = NoteStyle.align()
    if a == "justify" then return "left", true end
    if a == "center" then return "center", false end
    return "left", false
end

return NoteStyle
