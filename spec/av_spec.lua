-- Testes dos extras no Annotation Viewer, com um Annotation Viewer de mentira
-- (as peças têm os mesmos nomes que no plugin de verdade).
package.path = "konnotation.koplugin/?.lua;" .. package.path

local json = require("dkjson")

local function stub(drawn)
    local function mod(name, v) package.loaded[name] = v end
    mod("logger", { info = function() end, warn = function() end, err = function() end })
    mod("ui/uimanager", { nextTick = function() end, show = function() end })
    mod("ffi/blitbuffer", {
        HIGHLIGHT_COLORS = { red = "#FF7A7A" },
        colorFromString = function(h) return { hex = h } end,
        colorFromName = function(n) return { name = n } end,
        COLOR_DARK_GRAY = { gray = 8 },
    })
    mod("ui/size", { line = { thick = 2 } })
    mod("device", { screen = { scaleBySize = function(_s, v) return v end } })
    mod("konnotation/draw", {
        NATIVE = { highlighter = "lighten", underline = "underscore", strike = "strikeout", invert = "invert" },
        inList = function(_bb, rect, mask, color) drawn[#drawn + 1] = { rect = rect, mask = mask, color = color } end,
        paint = function() end,
    })
    mod("apps/reader/modules/readerhighlight", { highlight_colors = {
        { "Red", "red" }, { "Blue", "blue" }, { "Gray", "gray" } } })
    package.loaded["konnotation/av"] = nil
end

-- Um Annotation Viewer de mentira com as mesmas peças (upvalues) que o de verdade usa.
local function fakeAV()
    local made = {}
    local UnderlineWidget = {}
    function UnderlineWidget:new(o) setmetatable(o, { __index = UnderlineWidget }); if o.init then o:init() end; return o end
    function UnderlineWidget:init() end
    function UnderlineWidget:paintTo() made.native_underline = true end
    local NoteItemWidget = {}
    local buildInfoText
    function NoteItemWidget.infoText(s) return s end
    function NoteItemWidget:init()
        self.seen_drawer = self.note.drawer
        self.info = buildInfoText(self.note)
        if self.note.drawer == "underscore" then
            self.uw = UnderlineWidget:new{ width = 100, height = 20 }
        end
    end
    buildInfoText = function(note) local _ = NoteItemWidget; return "Capítulo 1 · 12/12" end
    local STYLE_NAMES = { lighten = "Lighten", underscore = "Underline", strikeout = "Strikeout", invert = "Invert" }
    local NotesListWidget = {}
    function NotesListWidget.getFilterChips() return STYLE_NAMES.underscore end
    function NotesListWidget:applyFilter()
        local out = {}
        for _i, n in ipairs(self.notes_list) do
            if n.highlighted_text:find(self.active_filter.search_any, 1, true) then out[#out + 1] = n end
        end
        return out
    end
    local HIGHLIGHT_STYLES = { { "lighten", "Lighten" }, { "underscore", "Underline" } }
    local AnnotationSheet = {}
    local function buildHighlightLines(drawer)
        return drawer == "underscore" and UnderlineWidget:new{ width = 100, height = 20 } or drawer
    end
    function AnnotationSheet.build(self)
        local RH = require("apps/reader/modules/readerhighlight")
        self.lines = buildHighlightLines(self.note.drawer)
        self.current = self.note.drawer
        return HIGHLIGHT_STYLES[2][2], RH.highlight_colors[1][1]
    end
    local AV = { version = "0.6", name = "annotationsviewer" }
    function AV.editNote() return buildInfoText end
    function AV.showAllNotes() return NotesListWidget end
    function AV.showNoteDetails() return AnnotationSheet end
    return AV, { NIW = NoteItemWidget, NLW = NotesListWidget, Sheet = AnnotationSheet, made = made,
        bit = function(n) local _n, f = debug.getupvalue(AV.editNote, 1); return f(n) end }
end

local function loadPreset()
    local Preset = require("konnotation/preset")
    local f = io.open("spec/fixtures/preset-teste.json"); local text = f:read("*a"); f:close()
    text = text:gsub('"mask": "(%w+)"', { stripes2 = '"mask": "highlighter"', frame = '"mask": "double"', diagonal = '"mask": "sidebar"' }) -- os disfarces do teste
    return assert(Preset.normalize(json.decode(text)))
end

describe("extras no Annotation Viewer", function()
    local AVX, AV, parts, drawn, plugin, extra_on, book_setting
    local I18n

    before_each(function()
        drawn = {}
        stub(drawn)
        I18n = require("konnotation/i18n")
        I18n.setLang("pt")
        AVX = require("konnotation/av")
        local preset = loadPreset()
        extra_on = true
        book_setting = nil
        local Store = { LEGACY_ID = "legacy", KEY_BOOK = "konnotation_preset", KEY_INSTALLED = "konnotation_installed_at",
            settings = { readSetting = function() return "2026-01-01 00:00:00" end },
            bookPreset = function() return preset end }
        plugin = {
            store = Store,
            ui = { document = { file = "/livro.epub" },
                doc_settings = { readSetting = function() return book_setting end } },
            setting = function(_s, k) if k == "konnotation_extra_av" then return extra_on end end,
        }
        AVX.setPlugin(plugin)
        AV, parts = fakeAV()
        AVX.patch(AV)
    end)

    after_each(function() I18n.setLang(nil) end)

    local function note(drawer, color, extra)
        local n = { drawer = drawer, color = color, book_path = "/livro.epub", datetime = "2026-06-01 10:00:00",
            highlighted_text = "um trecho" }
        for k, v in pairs(extra or {}) do n[k] = v end
        return n
    end

    it("liga na versão testada", function()
        assert.is_true(AVX.state.on)
    end)

    it("cartão: tipo › rótulo na frente da linha cinza", function()
        -- vermelho guardado como marca-texto (lighten) = citação "sensual"
        assert.are.equal("citação › sensual · Capítulo 1 · 12/12", parts.bit(note("lighten", "red")))
        -- azul como sublinhado = reação
        assert.truthy(parts.bit(note("underscore", "blue")):find("reação ›", 1, true))
    end)

    it("desligar a opção volta ao normal na hora", function()
        extra_on = false
        assert.are.equal("Capítulo 1 · 12/12", parts.bit(note("lighten", "red")))
    end)

    it("livro no Legacy fica como estava", function()
        book_setting = "legacy"
        assert.are.equal("Capítulo 1 · 12/12", parts.bit(note("lighten", "red")))
    end)

    it("destaque de antes da instalação, em livro nunca aberto com o plugin, fica como estava", function()
        local n = note("lighten", "red", { book_path = "/outro.epub", datetime = "2025-01-01 10:00:00" })
        package.loaded["docsettings"] = { open = function() return { readSetting = function() return nil end } end }
        assert.are.equal("Capítulo 1 · 12/12", parts.bit(n))
    end)

    it("cartão: desenha o disfarce do tipo (marco = sublinhado duplo)", function()
        -- marco é guardado como invertido; no cartão aparece sublinhado duplo, não invertido
        local w = setmetatable({ note = note("invert", "red") }, { __index = parts.NIW })
        parts.NIW.init(w)
        assert.are.equal("underscore", w.seen_drawer)
        assert.are.equal("invert", w.note.drawer)   -- o destaque não muda
        assert.truthy(w.info:find("marco ›", 1, true))  -- a linha cinza diz o tipo certo
        w.uw:paintTo({}, 10, 20)
        assert.are.equal("double", drawn[1].mask)
        assert.are.equal("#FF7A7A", drawn[1].color.hex)
        assert.is_nil(parts.made.native_underline)
    end)

    it("folha de detalhes: o trecho tem o disfarce da página, e o estilo em uso continua certo", function()
        local s = { note = note("invert", "red") }
        parts.Sheet.build(s)
        s.lines:paintTo({}, 10, 20)
        assert.are.equal("double", drawn[1].mask)
        assert.are.equal("invert", s.current)
        assert.are.equal("invert", s.note.drawer)
    end)

    it("folha de detalhes: a figurinha recebe a função do próprio Annotations Viewer", function()
        local saved, got = package.loaded["konnotation/stickernote"], nil
        package.loaded["konnotation/stickernote"] = { patchViewer = function(_p, build) got = build end }
        local AV2, parts2 = fakeAV()
        local native = parts2.Sheet.build
        AVX.patch(AV2)
        package.loaded["konnotation/stickernote"] = saved
        assert.are.equal(native, got)
    end)

    it("cartão: o marca-texto também é o da página", function()
        local w = setmetatable({ note = note("lighten", "red") }, { __index = parts.NIW })
        parts.NIW.init(w)
        assert.are.equal("underscore", w.seen_drawer)
        assert.are.equal("lighten", w.note.drawer)
        w.uw:paintTo({}, 10, 20)
        assert.are.equal("highlighter", drawn[1].mask)
    end)

    it("busca acha pelo rótulo e pelo tipo, sem mudar o texto", function()
        local list = { note("lighten", "red"), note("underscore", "blue") }
        local self = { notes_list = list, active_filter = { search_any = "sensual" } }
        local out = parts.NLW.applyFilter(self)
        assert.are.equal(1, #out)
        assert.are.equal("um trecho", list[1].highlighted_text)
        self.active_filter.search_any = "reação"
        assert.are.equal(1, #parts.NLW.applyFilter(self))
    end)

    it("filtros e folha de detalhes usam os nomes do preset e voltam depois", function()
        assert.are.equal("reação", parts.NLW.getFilterChips())
        local style, color = parts.Sheet.build({ note = note("lighten", "red") })
        assert.are.equal("reação", style)
        assert.are.equal("sensual", color)
        local RH = require("apps/reader/modules/readerhighlight")
        assert.are.equal("Red", RH.highlight_colors[1][1])
    end)

    it("versão nova do Annotation Viewer: não liga", function()
        local AV2 = fakeAV()
        AV2.version = "9.9"
        AVX.state.on = false
        AVX.patch(AV2)
        assert.is_false(AVX.state.on)
    end)

end)
