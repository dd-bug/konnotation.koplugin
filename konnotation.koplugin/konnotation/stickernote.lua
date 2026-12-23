--[[--
A figurinha dentro da nota: no painel, na janela de ler, no Annotations Viewer e no Zen.

O token some do texto e a imagem entra uma linha abaixo dele, à esquerda; sem texto, ela é a
única linha. Nada é gravado: é só o que aparece na tela.

Se alguma peça do Annotations Viewer ou do Zen mudar, ou der erro, o token aparece como texto.

The sticker image shown inside notes, one line below the text.
--]]

local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")
local logger = require("logger")

local Stickers = require("konnotation/stickers")

local TAG = "KOnnotation:"
local unpack = unpack or table.unpack
local SN = { broken = {} }

local function plugin() return require("konnotation/av").state.plugin end

--- O texto da nota sem o token ("" se só há figurinha), e a figurinha: { pack, name, item }.
-- nil se a nota não tem figurinha.
function SN.split(note)
    local p = plugin()
    local st = p and p:stickerOf(note)
    if not st then return nil end
    return Stickers.withoutToken(note) or "", st
end

-- A imagem como peça de tela ----------------------------------------------------------------

local Box = Widget:extend{ plugin = nil, shape = nil, pad_top = 0 }

function Box:getSize()
    return Geom:new{ w = self.shape.rect.w, h = self.shape.rect.h + self.pad_top }
end

function Box:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.shape.rect.w, h = self.shape.rect.h + self.pad_top }
    self.shape.rect.x, self.shape.rect.y = x, y + self.pad_top
    self.plugin:paintSticker(bb, self.shape)
end

--- Peça com a figurinha na altura h (ou o quadrinho com o nome, se a imagem faltar).
function SN.box(st, h, max_w, pad_top)
    local p = plugin()
    return Box:new{ plugin = p, shape = p:stickerFigure(st, math.floor(h), max_w), pad_top = pad_top or 0 }
end

--- Altura de n linhas numa letra.
function SN.lines(face, n) return math.floor(n * face.size * 1.35 + 0.5) end

-- Texto com a figurinha embaixo, no lugar de um TextBoxWidget.
local function textAndBox(TextBoxWidget, o, text, st, h, gap)
    local box = SN.box(st, h, o.width)
    if text == "" then return box end
    local VerticalGroup = require("ui/widget/verticalgroup")
    local VerticalSpan = require("ui/widget/verticalspan")
    o.text = text
    return VerticalGroup:new{ align = "left", TextBoxWidget:new(o), VerticalSpan:new{ width = gap }, box }
end

-- Janela de ler ------------------------------------------------------------------------------

local ROOM = 4 -- linhas guardadas para a imagem no fim do texto

--- O texto para uma janela de ler, com espaço para a figurinha no fim; e a função que põe a
-- imagem nesse espaço depois que a janela existe (ela rola junto com o texto).
function SN.forViewer(text)
    local clean, st = SN.split(text)
    if not clean then return text, function() end end
    local shown = clean .. (clean == "" and "" or "\n") .. string.rep("\194\160\n", ROOM - 1) .. "\194\160"
    return shown, function(viewer)
        local function attach()
            -- O nome desta peça mudou de uma versão do KOReader pra outra.
            local tw = viewer.box_widget or viewer.scroll_text_w and viewer.scroll_text_w.text_widget
            if not tw or not tw.vertical_string_list then return end
            local box = SN.box(st, tw.line_height_px * ROOM * 0.94, tw.width)
            local orig = tw.paintTo
            tw.paintTo = function(w, bb, x, y)
                orig(w, bb, x, y)
                local first = #w.vertical_string_list - ROOM + 1
                local top = y + (first - w.virtual_line_num) * w.line_height_px
                local bottom = y + w.lines_per_page * w.line_height_px
                -- Só a parte que cabe na janela: pinta num recorte do tamanho do texto.
                if top < bottom and top + box.shape.rect.h > y then
                    local view = bb:viewport(x, y, w.width, bottom - y)
                    box:paintTo(view, 0, top - y)
                end
            end
        end
        attach()
        -- A janela se remonta quando a pessoa muda o tamanho da letra.
        local init = viewer.init
        viewer.init = function(v, ...)
            local r = init(v, ...)
            pcall(attach)
            return r
        end
    end
end

-- Annotations Viewer e Zen -------------------------------------------------------------------

local function upvalue(fn, name)
    if type(fn) ~= "function" then return nil end
    for i = 1, 250 do
        local n, v = debug.getupvalue(fn, i)
        if not n then return nil end
        if n == name then return v, i end
    end
end

local function broke(where, err)
    if SN.broken[where] then return end
    SN.broken[where] = true
    logger.warn(TAG, "figurinha nas notas:", where, err, "(o nome dela aparece como texto)")
end

--- Roda fn com o TextBoxWidget que a função `host` usa trocado: o texto igual a `note` sai com a
-- figurinha embaixo.
local function withBox(host, note, make, fn, ...)
    local TBW, index = upvalue(host, "TextBoxWidget")
    if type(TBW) ~= "table" then return fn(...) end
    debug.setupvalue(host, index, setmetatable({ new = function(_self, o)
        if type(o) == "table" and o.text == note then return make(TBW, o) end
        return TBW:new(o)
    end }, { __index = TBW }))
    local res = { pcall(fn, ...) }
    debug.setupvalue(host, index, TBW)
    if not res[1] then error(res[2], 0) end
    return unpack(res, 2)
end

--- Cartões e folha de detalhes do Annotations Viewer. parts vem de av.lua.
function SN.patchViewer(parts, sheet_build, enabled)
    local NIW, NLW, Sheet = parts.NoteItemWidget, parts.NotesListWidget, parts.AnnotationSheet
    local Screen = require("device").screen
    local Size = require("ui/size")
    local TextWidget = require("ui/widget/textwidget")
    local base_init = parts.base_init
    local getHeight, holder, index
    for _k, fn in pairs(NLW) do
        if type(fn) == "function" then
            local f, i = upvalue(fn, "getNoteHeight")
            if type(f) == "function" then getHeight, holder, index = f, fn, i break end
        end
    end
    local textMargin = upvalue(base_init, "getTextMargin")
    if not getHeight or type(textMargin) ~= "function" or type(NIW.noteFace) ~= "function"
            or type(NIW.noteOffset) ~= "function" then
        return broke("Annotations Viewer", "peças não encontradas")
    end
    local GAP = Screen:scaleBySize(4)
    local function on(note)
        if SN.broken["Annotations Viewer"] or not enabled() or type(note) ~= "table" or note.bookmark then return nil end
        local ok, text, st = pcall(SN.split, note.user_note)
        if ok and text then return text, st end
    end
    local function size() return SN.lines(NIW.noteFace(), 2) end
    local function space(text) return text == "" and NIW.noteOffset() or GAP end
    local function without(note, text, fn, ...)
        local saved = note.user_note
        note.user_note = text ~= "" and text or nil
        local res = { pcall(fn, ...) }
        note.user_note = saved
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end

    -- A lista mede cada cartão antes de montar: a conta tem de incluir a imagem.
    debug.setupvalue(holder, index, function(note, ...)
        local text, st = on(note)
        if not text then return getHeight(note, ...) end
        local h = without(note, text, getHeight, note, ...)
        return h + space(text) + SN.box(st, size()):getSize().h
    end)

    local orig_init = NIW.init
    NIW.init = function(self, ...)
        local note = self and self.note
        local text, st = on(note)
        if not text then return orig_init(self, ...) end
        local r = without(note, text, orig_init, self, ...)
        local ok, err = pcall(function()
            local HorizontalGroup = require("ui/widget/horizontalgroup")
            local HorizontalSpan = require("ui/widget/horizontalspan")
            local VerticalSpan = require("ui/widget/verticalspan")
            local content = self[1][2]
            local x = Size.padding.default + textMargin()
                + (type(NIW.noteIndent) == "function" and NIW.noteIndent() or 0)
            local char = upvalue(base_init, "NOTE_ICON_CHAR")
            if text ~= "" and type(char) == "string" then
                -- Alinhada com o texto da nota, depois do lapisinho.
                local tw = TextWidget:new{ text = char, face = NIW.noteFace() }
                x = x + tw:getSize().w + Screen:scaleBySize(6)
                tw:free()
            end
            local box = SN.box(st, size())
            content[#content + 1] = VerticalSpan:new{ width = space(text) }
            content[#content + 1] = HorizontalGroup:new{ HorizontalSpan:new{ width = x }, box,
                HorizontalSpan:new{ width = math.max(0, content:getSize().w - x - box:getSize().w) } }
            if content.resetLayout then content:resetLayout() end
            if self[1].resetLayout then self[1]:resetLayout() end
            self.dimen.h = content:getSize().h
        end)
        if not ok then broke("Annotations Viewer", err) end
        return r
    end

    -- Folha de detalhes: "Sua nota".
    local orig_build = Sheet.build
    Sheet.build = function(self, ...)
        local text, st = on(self and self.note)
        if not text then return orig_build(self, ...) end
        return withBox(sheet_build, self.note.user_note, function(TBW, o)
            return textAndBox(TBW, o, text, st, SN.lines(o.face, 3), GAP)
        end, orig_build, self, ...)
    end
end

--- Cartões, detalhes e citações do Zen. make_row é a função original dele.
function SN.patchZen(M, make_row, enabled)
    local Screen = require("device").screen
    local GAP = Screen:scaleBySize(4)
    local orig_row, row_index = upvalue(M.build, "make_row")
    if type(orig_row) == "function" and type(upvalue(make_row, "TextBoxWidget")) == "table" then
        debug.setupvalue(M.build, row_index, function(pbw, record, dimen, ...)
            local text, st
            if not SN.broken.Zen and enabled() and type(record) == "table" and record.kind == "highlight" then
                text, st = SN.split(record.note)
            end
            if not text then return orig_row(pbw, record, dimen, ...) end
            local row = withBox(make_row, record.note, function(TBW, o)
                return textAndBox(TBW, o, text, st, SN.lines(o.face, 2), GAP)
            end, orig_row, pbw, record, dimen, ...)
            local frame = row[1]
            local group = frame and frame[1]
            if group and group.getSize and group:getSize().h + 2 * (frame.padding or 0) > row.dimen.h then
                -- Cartão espremido no fim da página: a imagem não cabe, fica só o texto.
                row:free()
                local saved = record.note
                record.note = text
                local ok, short = pcall(orig_row, pbw, record, dimen, ...)
                record.note = saved
                if not ok then error(short, 0) end
                return short
            end
            return row
        end)
    else
        broke("Zen", "peças não encontradas")
    end

    -- Ao tocar num cartão: a janela com o trecho e a nota.
    if type(M.showDetails) == "function" then
        local orig = M.showDetails
        M.showDetails = function(pbw, record, ...)
            if not enabled() or type(record) ~= "table" or record.kind ~= "highlight" or not SN.split(record.note) then
                return orig(pbw, record, ...)
            end
            local TextViewer = require("ui/widget/textviewer")
            local own, new = rawget(TextViewer, "new"), TextViewer.new
            TextViewer.new = function(class, o)
                local attach
                o.text, attach = SN.forViewer(o.text)
                local v = new(class, o)
                local ok, err = pcall(attach, v)
                if not ok then broke("janela do Zen", err) end
                return v
            end
            local res = { pcall(orig, pbw, record, ...) }
            TextViewer.new = own
            if not res[1] then error(res[2], 0) end
            return unpack(res, 2)
        end
    end

    -- As citações (tela inicial e fim do livro) são só texto: sem o token.
    local ok, Data = pcall(require, "modules/reader/end_book_data")
    if ok and type(Data) == "table" and type(Data.quotes) == "function" then
        local orig = Data.quotes
        Data.quotes = function(...)
            local list = orig(...)
            if enabled() and type(list) == "table" then
                for _i, q in ipairs(list) do
                    if type(q) == "table" and type(q.text) == "string" and Stickers.parse(q.text) then
                        q.text = (Stickers.withoutToken(q.text) or ""):gsub("%s+$", "")
                    end
                end
            end
            return list
        end
    end
end

return SN
