--[[
O nome da categoria e do rótulo guardado em cada destaque, para outros aplicativos e para a exportação.

    kn_label = { category = "senti", label = "kkkk", drawer = "underscore", color = "yellow" }

- drawer e color são os que o destaque tinha quando o nome foi gravado. Se não batem mais (alguém mudou a
  cor sem o plugin), o nome não vale.
- Um rótulo sem nome próprio leva o nome da cor, como nas telas. A palavra guardada leva o do dicionário.
- O nome é gravado ao destacar e ao modificar. O livro inteiro só é revisto quando os nomes (preset, idioma,
  nomes das cores) ou o número de destaques mudaram desde a última vez: KEY_BOOK guarda essa assinatura.
- Livro com destaques de antes do plugin (Legacy): valem os nomes do KOReader, o do estilo e o da cor.
- A exportação calcula os nomes na hora, pelo preset de cada livro, sem mudar os livros fechados.
- Nada disto muda a data do destaque nem avisa os plugins de sincronização, e nada é gravado fora de hora:
  vai junto quando o KOReader grava o livro.

A ideia do campo é de SabriSabrenski (issue 1 do repositório público).
]]
local Palette = require("konnotation/palette")
local Preset = require("konnotation/preset")
local Stickers = require("konnotation/stickers")
local Store = require("konnotation/store")

local Names = {
    KEY_BOOK = "konnotation_names",   -- no livro: a assinatura da última revisão
    KEY_EXPORT = "konnotation_export_names", -- exportar com os nomes (nil: sim)
}

local function filled(s) return type(s) == "string" and s ~= "" and s or nil end

--- Categoria e rótulo de um destaque neste preset. nil: o preset não tem essa categoria.
-- color_name(key): o nome da cor em uso, para o rótulo sem nome próprio.
function Names.of(preset, a, lang, color_name)
    local t, l = Preset.resolve(preset, a.drawer, a.color)
    local category = t and filled(Preset.text(t.name, lang))
    if not category then return nil end
    local label = l and filled(Preset.text(l.label, lang))
    if not label then
        local slot = type(a.color) == "string" and Palette.byId(a.color)
        label = slot and color_name and filled(color_name(slot.key)) or nil
    end
    return category, label
end

--- Grava o nome num destaque. true se mudou alguma coisa.
function Names.write(preset, a, lang, color_name)
    if type(a) ~= "table" or not a.drawer or not preset then return false end
    local category, label = Names.of(preset, a, lang, color_name)
    local old = a.kn_label
    if not category then
        a.kn_label = nil
        return old ~= nil
    end
    if type(old) == "table" and old.category == category and old.label == label
            and old.drawer == a.drawer and old.color == a.color then return false end
    a.kn_label = { category = category, label = label, drawer = a.drawer, color = a.color }
    return true
end

--- Tudo de que os nomes dependem, mais o número de destaques (um que chegou de fora vem sem nome).
function Names.signature(preset, count, lang, color_name)
    local out = { tostring(preset.id), tostring(lang), tostring(count) }
    for slot = 1, 4 do
        local t = preset.types[slot]
        out[#out + 1] = t and Preset.text(t.name, lang) or "-"
        for _i, s in ipairs(Palette.slots) do
            local l = t and t.label_by_id[s.id]
            out[#out + 1] = l and filled(Preset.text(l.label, lang)) or color_name and color_name(s.key) or "-"
        end
    end
    return table.concat(out, "|")
end

--- Revê o livro, se for preciso. doc: as configurações do livro. Devolve quantos nomes mudaram (nil: nem olhou).
function Names.refresh(preset, annotations, doc, lang, color_name)
    if not preset or not doc or type(annotations) ~= "table" then return nil end
    if #annotations == 0 and doc:readSetting(Names.KEY_BOOK) == nil then return nil end
    local sig = Names.signature(preset, #annotations, lang, color_name)
    if doc:readSetting(Names.KEY_BOOK) == sig then return nil end
    local n = 0
    for _i, a in ipairs(annotations) do
        if Names.write(preset, a, lang, color_name) then n = n + 1 end
    end
    doc:saveSetting(Names.KEY_BOOK, sig)
    return n
end

--- O preset de um livro fechado, sem gravar nada nele (a mesma regra de quando ele abre).
function Names.closedPreset(store, doc)
    if doc:readSetting(Store.KEY_BOOK) == nil and not doc:readSetting("konnotation_checked")
            and Store.hasOldHighlights(doc:readSetting("annotations"), store:installedAt()) then
        return store:get(Store.LEGACY_ID)
    end
    return store:bookPreset(doc)
end

--- A nota como sai na exportação: o nome em cima, e a figurinha com o nome dela no lugar do código.
function Names.exportNote(preset, a, lang, color_name, sticker_text)
    local note = filled(a.note)
    local from, to, _pack, name = Stickers.parse(note)
    if from then note = note:sub(1, from - 1) .. sticker_text(name) .. note:sub(to + 1) end
    local category, label
    if preset then category, label = Names.of(preset, a, lang, color_name) end
    if not category then return note end
    local head = category .. (label and (" › " .. label) or "")
    return note and (head .. "\n\n" .. note) or head
end

function Names.exportOn()
    return G_reader_settings:readSetting(Names.KEY_EXPORT) ~= false
end

--- Liga os nomes na exportação do KOReader. Ela recebe cópias: os destaques do livro não mudam.
-- noter(file): devolve a função que monta a nota de um destaque daquele livro.
function Names.hookExporter(exporter, noter)
    local parser = type(exporter) == "table" and exporter.parser
    if type(parser) ~= "table" or type(parser.parseAnnotations) ~= "function" or rawget(parser, "__konnotation") then return false end
    local orig = parser.parseAnnotations
    parser.__konnotation = true
    parser.parseAnnotations = function(this, annotations, book, ...)
        local list = annotations
        if Names.exportOn() and type(annotations) == "table" then
            local ok, copies = pcall(function()
                local note_of, out = noter(type(book) == "table" and book.file or nil), {}
                for i, a in ipairs(annotations) do
                    out[i] = a
                    if type(a) == "table" and a.drawer then
                        local c = {}
                        for k, v in pairs(a) do c[k] = v end
                        c.note = note_of(a)
                        out[i] = c
                    end
                end
                return out
            end)
            if ok then list = copies else require("logger").warn("KOnnotation: exportação:", copies) end
        end
        return orig(this, list, book, ...)
    end
    return true
end

return Names
