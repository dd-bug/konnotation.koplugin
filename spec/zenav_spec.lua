-- Testes dos extras na lista de anotações do ZenOS, com uma lista de mentira
-- (as peças têm os mesmos nomes que no Zen de verdade).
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
    local RH = { highlight_colors = { { "Red", "red" }, { "Blue", "blue" } } }
    function RH.getHighlightStyleString(_self, style) return "estilo:" .. style end
    mod("apps/reader/modules/readerhighlight", RH)
    package.loaded["konnotation/av"] = nil
    package.loaded["konnotation/zenav"] = nil
end

-- Lista do Zen de mentira, com as mesmas peças (upvalues) que a de verdade.
local function fakeZen()
    local Row = {}
    Row.__index = Row
    function Row:paintTo() self.native_painted = self.decoration or "nada" end
    function Row:free() end
    local function color_label(_pbw, record)
        if record.style == "invert" then return "" end
        return "Cor " .. record.color
    end
    local function make_row(pbw, record)
        local row = setmetatable({ record = record, seen_style = record.style }, Row)
        row.label = color_label(pbw, record)
        if record.style == "underscore" or record.style == "strikeout" then row.decoration = record.style end
        row.quote = { dimen = { x = 10, y = 20, w = 300 }, line_height_px = 30, lines_per_page = 4,
            vertical_string_list = { { width = 280 }, { width = 120 } } }
        return row
    end
    local function show_facet(pbw, key)
        local RH = require("apps/reader/modules/readerhighlight")
        return RH.getHighlightStyleString(pbw, "invert"), key
    end
    local M = {}
    function M.build(pbw, record) return make_row(pbw, record) end
    function M.showFilters(pbw, key) return show_facet(pbw, key) end
    local A = {}
    function A.matches(record, state)
        return (record.text .. "\n" .. record.note):find(state.query, 1, true) ~= nil
    end
    return M, A
end

local function loadPreset()
    local Preset = require("konnotation/preset")
    local f = io.open("spec/fixtures/preset-teste.json"); local text = f:read("*a"); f:close()
    text = text:gsub('"mask": "(%w+)"', { stripes2 = '"mask": "highlighter"', frame = '"mask": "double"', diagonal = '"mask": "sidebar"' }) -- os disfarces do teste
    return assert(Preset.normalize(json.decode(text)))
end

describe("extras na lista do ZenOS", function()
    local ZAV, M, A, drawn, extra_on, book_setting, I18n

    before_each(function()
        drawn = {}
        stub(drawn)
        I18n = require("konnotation/i18n")
        I18n.setLang("pt")
        local AVX = require("konnotation/av")
        ZAV = require("konnotation/zenav")
        local preset = loadPreset()
        extra_on, book_setting = true, nil
        AVX.setPlugin{
            store = { LEGACY_ID = "legacy", KEY_BOOK = "konnotation_preset", KEY_INSTALLED = "konnotation_installed_at",
                settings = { readSetting = function() return "2026-01-01 00:00:00" end },
                bookPreset = function() return preset end },
            ui = { document = { file = "/livro.epub" },
                doc_settings = { readSetting = function() return book_setting end } },
            setting = function(_s, k) if k == "konnotation_extra_av" then return extra_on end end,
        }
        M, A = fakeZen()
        local p, missing = ZAV.findParts(M, A)
        assert.are.same({}, missing)
        ZAV.apply(M, A, p)
        ZAV.state.on = true
    end)

    after_each(function() I18n.setLang(nil) end)

    local function rec(style, color, extra)
        local r = { kind = "highlight", file = "/livro.epub", datetime = "2026-06-01 10:00:00",
            style = style, color = color, text = "um trecho", note = "" }
        for k, v in pairs(extra or {}) do r[k] = v end
        return r
    end

    it("linha de cima: tipo › rótulo no lugar da cor", function()
        assert.are.equal("citação › sensual", M.build(nil, rec("lighten", "red")).label)
    end)

    it("marco (guardado como invertido) vira sublinhado duplo, com rótulo e cor", function()
        local r = rec("invert", "blue")
        local row = M.build(nil, r)
        assert.are.equal("underscore", row.seen_style)
        assert.truthy(row.label:find("^marco"))
        assert.are.equal("invert", r.style) -- nada fica trocado
        row:paintTo({}, 0, 0)
        assert.are.equal("nada", row.native_painted) -- o sublinhado do Zen não aparece
        assert.are.equal(2, #drawn)
        assert.are.equal("double", drawn[1].mask)
        assert.are.equal(120, drawn[2].rect.w)
    end)

    it("desligar a opção volta ao normal", function()
        extra_on = false
        local row = M.build(nil, rec("lighten", "red"))
        assert.are.equal("Cor red", row.label)
    end)

    it("livro no Legacy fica como estava", function()
        book_setting = "legacy"
        assert.are.equal("Cor red", M.build(nil, rec("lighten", "red")).label)
    end)

    it("busca acha pelo rótulo e pelo tipo", function()
        local r = rec("lighten", "red")
        assert.is_true(A.matches(r, { query = "sensual" }))
        assert.is_true(A.matches(r, { query = "citação" }))
        assert.is_false(A.matches(r, { query = "gatilho" }))
        assert.are.equal("", r.note)
    end)

    it("filtro de estilo mostra os nomes dos tipos", function()
        assert.are.equal("marco", (M.showFilters(nil, "style")))
        local RH = require("apps/reader/modules/readerhighlight")
        assert.are.equal("estilo:invert", RH:getHighlightStyleString("invert"))
    end)
end)
