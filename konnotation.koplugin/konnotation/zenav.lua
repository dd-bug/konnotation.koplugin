--[[--
Extras na lista de anotações do ZenOS (a que abre dentro do menu do Zen).

Os mesmos extras do Annotation Viewer (ver av.lua), para qualquer preset:
  1. Cartões: a linha de cima mostra "tipo › rótulo" no lugar do nome da cor.
  2. Cartões: o trecho aparece com o disfarce da categoria (sublinhado duplo, ondulado, barra...).
  3. Busca: digitar um rótulo ou um tipo acha esses destaques.
  4. Filtro "Estilo": os estilos com os nomes dos tipos.
  5. Notas com figurinha: a imagem no lugar do token (ver stickernote.lua).

Livros no Legacy ficam como o Zen já mostra. Nada é gravado: é só o que aparece na tela.
Usa a mesma opção "extras do Annotation Viewer" para ligar e desligar.

Segurança: só liga se achar todas as peças; se faltar alguma (versão nova do Zen), não liga
e não avisa (a lista do Zen continua normal). Qualquer erro durante o uso: desliga até
reiniciar e avisa uma vez.

ZenOS annotation list extras, driven by the active presets.
--]]

local logger = require("logger")

local AVX = require("konnotation/av")
local Draw = require("konnotation/draw")
local I18n = require("konnotation/i18n")
local Preset = require("konnotation/preset")

local unpack = unpack or table.unpack
local TAG = "[konnotation]"

local ZAV = {}
local state = { on = false, failed = false, cur = nil }
ZAV.state = state

local function enabled()
    if not state.on or state.failed then return false end
    local p = AVX.state.plugin
    if not p then return false end
    local ok, v = pcall(p.setting, p, "konnotation_extra_av")
    return ok and v ~= false
end
ZAV.enabled = enabled

local function fail(where, err)
    if state.failed then return end
    state.failed = true
    state.status = "error in " .. tostring(where) .. ": " .. tostring(err)
    logger.warn(TAG, "extras da lista do ZenOS desligados depois de um erro em", where, err)
    pcall(AVX.notify, I18n.tr("plugin_name") .. "\n\n" .. I18n.tr("av_error"), "erro-zen")
end

local function upvalue(fn, name)
    if type(fn) ~= "function" then return nil end
    for i = 1, 250 do
        local n, v = debug.getupvalue(fn, i)
        if not n then return nil end
        if n == name then return v, i end
    end
end

--- O destaque do Zen visto como uma anotação do KOReader (o que o av.lua entende).
local function asNote(record)
    if type(record) ~= "table" or record.kind ~= "highlight" then return nil end
    return { book_path = record.file, datetime = record.datetime,
        drawer = record.__kn_style or record.style, color = record.color }
end

function ZAV.labelAndType(record)
    local note = asNote(record)
    if not note then return nil end
    return AVX.labelAndType(note)
end

function ZAV.findParts(M, Annotations)
    local p = {}
    p.make_row, p.make_row_i = upvalue(M.build, "make_row")
    p.color_label, p.color_label_i = upvalue(p.make_row, "color_label")
    p.Row = upvalue(p.make_row, "Row")
    p.show_facet, p.show_facet_i = upvalue(M.showFilters, "show_facet")
    local missing = {}
    if type(p.make_row) ~= "function" then missing[#missing + 1] = "make_row" end
    if type(p.color_label) ~= "function" then missing[#missing + 1] = "color_label" end
    if type(p.Row) ~= "table" or type(p.Row.paintTo) ~= "function" then missing[#missing + 1] = "Row" end
    if type(Annotations) ~= "table" or type(Annotations.matches) ~= "function" then missing[#missing + 1] = "matches" end
    return p, missing
end

function ZAV.apply(M, Annotations, p)
    local Screen = require("device").screen

    -- 1. Linha de cima: "tipo › rótulo" no lugar do nome da cor
    local orig_label = p.color_label
    debug.setupvalue(p.make_row, p.color_label_i, function(pbw, record, ...)
        if enabled() then
            local ok, label, kind = pcall(ZAV.labelAndType, record)
            if not ok then fail("linha dos cartões", label)
            elseif kind then return label and (kind .. " › " .. label) or kind end
        end
        return orig_label(pbw, record, ...)
    end)

    -- 2. Disfarce da categoria no trecho
    local orig_row = p.make_row
    debug.setupvalue(M.build, p.make_row_i, function(pbw, record, ...)
        if not enabled() or type(record) ~= "table" or record.kind ~= "highlight" then
            return orig_row(pbw, record, ...)
        end
        local ok, t = pcall(function() return (AVX.resolve(asNote(record))) end)
        if not ok then fail("disfarce dos cartões", t); return orig_row(pbw, record, ...) end
        local mask = t and t.mask
        if not mask then return orig_row(pbw, record, ...) end
        local saved = record.style
        record.__kn_style = saved
        record.style = "underscore"
        local cur = { mask = mask, color = AVX.colorOf(record.color) }
        local res = { pcall(orig_row, pbw, record, ...) }
        record.style = saved
        record.__kn_style = nil
        if not res[1] then error(res[2], 0) end
        if type(res[2]) == "table" then res[2].kn = cur end
        return unpack(res, 2)
    end)

    local Row = p.Row
    local orig_paint = Row.paintTo
    Row.paintTo = function(self, bb, x, y)
        local kn = self.kn
        if not kn or not self.quote or not enabled() then return orig_paint(self, bb, x, y) end
        local deco = self.decoration
        self.decoration = nil
        orig_paint(self, bb, x, y)
        self.decoration = deco
        local ok, err = pcall(function()
            local q = self.quote
            local quote = q.dimen
            local line_h = q.line_height_px
            local lines = math.min(#q.vertical_string_list, q.lines_per_page)
            local ctx = { margin_x = quote.x, bar_gap = Screen:scaleBySize(3), outline = 95 }
            for line = 1, lines do
                local w = math.min(quote.w, q.vertical_string_list[line].width or quote.w)
                local rect = { x = quote.x, y = quote.y + (line - 1) * line_h, w = w,
                    h = line_h - Screen:scaleBySize(1) }
                Draw.inList(bb, rect, kn.mask, kn.color, ctx)
                ctx.prev_bottom = rect.y + rect.h
            end
        end)
        if not ok then fail("disfarce dos cartões", err) end
    end

    -- 3. Busca: rótulo e tipo também contam
    local plain_matches = Annotations.matches
    -- Filtro por categoria: a palavra guardada não conta como a categoria do sublinhado.
    local function orig_matches(record, st, ...)
        if not enabled() or type(record) ~= "table" or not Preset.isWord(record.color) then
            return plain_matches(record, st, ...)
        end
        local style = record.style
        record.style = "kn_word"
        local res = { pcall(plain_matches, record, st, ...) }
        record.style = style
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end
    Annotations.matches = function(record, st, ...)
        if not enabled() or type(st) ~= "table" or type(st.query) ~= "string" or st.query == ""
                or type(record) ~= "table" or record.kind ~= "highlight" then
            return orig_matches(record, st, ...)
        end
        local ok, label, kind = pcall(ZAV.labelAndType, record)
        if not ok then fail("busca", label); return orig_matches(record, st, ...) end
        if not kind then return orig_matches(record, st, ...) end
        local note = record.note
        record.note = (note or "") .. "\n" .. (label or "") .. " " .. kind
        local res = { pcall(orig_matches, record, st, ...) }
        record.note = note
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end

    -- 4. Filtro "Estilo": nomes dos tipos do preset do livro aberto
    if type(p.show_facet) == "function" then
        local orig_facet = p.show_facet
        debug.setupvalue(M.showFilters, p.show_facet_i, function(pbw, key, ...)
            if key ~= "style" or not enabled() then return orig_facet(pbw, key, ...) end
            local preset = AVX.currentPreset()
            if not preset then return orig_facet(pbw, key, ...) end
            local names = {}
            local lang = I18n.lang()
            for _i, t in ipairs(Preset.enabledTypes(preset)) do names[t.drawer] = Preset.text(t.name, lang) end
            local RH = require("apps/reader/modules/readerhighlight")
            local orig_str = RH.getHighlightStyleString
            RH.getHighlightStyleString = function(self, style, ...)
                return names[style] or orig_str(self, style, ...)
            end
            local res = { pcall(orig_facet, pbw, key, ...) }
            RH.getHighlightStyleString = orig_str
            if not res[1] then error(res[2], 0) end
            return unpack(res, 2)
        end)
    end
end

--- Liga os extras, se o ZenOS estiver instalado. Pode ser chamado várias vezes.
function ZAV.install()
    if state.tried then return state.on end
    -- Só com o Zen carregado (é ele que ensina onde ficam os módulos dele).
    if not package.loaded["common/plugin_root"] and not package.loaded["common/utils"] then return false end
    state.tried = true
    local ok, err = pcall(function()
        local M = require("modules/reader/annotation_viewer")
        local Annotations = require("modules/reader/annotations")
        if type(M) ~= "table" or M.__konnotation_patched then return end
        local p, missing = ZAV.findParts(M, Annotations)
        if #missing > 0 then
            logger.warn(TAG, "lista do ZenOS: peças não encontradas:", table.concat(missing, ", "))
            state.status = "missing: " .. table.concat(missing, ", ")
            return
        end
        M.__konnotation_patched = true
        ZAV.apply(M, Annotations, p)
        local ok_s, err_s = pcall(function() require("konnotation/stickernote").patchZen(M, p.make_row, enabled) end)
        if not ok_s then logger.warn(TAG, "figurinhas na lista do ZenOS:", err_s) end
        state.on = true
        state.status = "on"
        logger.info(TAG, "extras ligados na lista de anotações do ZenOS")
    end)
    if not ok then logger.warn(TAG, "lista do ZenOS:", err); state.status = "error: " .. tostring(err) end
    return state.on
end

return ZAV
