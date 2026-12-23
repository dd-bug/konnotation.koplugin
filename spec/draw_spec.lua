-- Testes do desenho dos disfarces, com uma "página" de mentira que anota cada retângulo pintado.
package.path = "konnotation.koplugin/?.lua;" .. package.path

local function stub()
    local function mod(name, v) package.loaded[name] = v end
    package.loaded["konnotation/draw"] = nil
    mod("ffi/blitbuffer", {
        isColor8 = function(c) return type(c) == "table" and c.gray ~= nil end,
        COLOR_GRAY_4 = { gray = 4 }, COLOR_DARK_GRAY = { gray = 8 },
    })
    mod("device", { screen = { scaleBySize = function(_s, x) return math.floor(x * 2) end } })
    mod("ui/font", { getFace = function() return {} end })
    local function widget()
        local W = {}
        function W:new(o) o = o or {}; setmetatable(o, { __index = W }); return o end
        function W:getSize() return { w = 12, h = 10 } end
        function W:paintTo(bb, x, y) bb.widgets[#bb.widgets + 1] = { x = x, y = y, file = self.file, text = self.text } end
        function W:free() end
        return W
    end
    mod("ui/widget/iconwidget", widget())
    mod("ui/widget/textwidget", widget())
    mod("ui/size", { line = { thick = 2, medium = 1 } })
end

local function page()
    local bb = { rects = {}, widgets = {} }
    function bb:paintRect(x, y, w, h, c) self.rects[#self.rects + 1] = { x = x, y = y, w = w, h = h, c = c } end
    function bb:paintRectRGB32(x, y, w, h, c) self.rects[#self.rects + 1] = { x = x, y = y, w = w, h = h, c = c } end
    return bb
end

describe("draw.lua", function()
    local Draw
    setup(function()
        stub()
        Draw = require("konnotation/draw")
    end)

    local rect = { x = 100, y = 200, w = 300, h = 40 }
    local red = { gray = 2 }

    it("sobreposição parcial: só o pedaço que coincide fica dobrado", function()
        -- linha de 100 a 400; outro destaque cobre de 50 a 200
        local seg = Draw.segments(rect, { { key = "a", x = 50, w = 150 } })
        assert.are.same({ { x1 = 100, x2 = 200, stack = 1 }, { x1 = 200, x2 = 400, stack = 0 } }, seg)
        -- outro começa no meio e vai além do fim
        seg = Draw.segments(rect, { { key = "b", x = 300, w = 500 } })
        assert.are.same({ { x1 = 100, x2 = 300, stack = 0 }, { x1 = 300, x2 = 400, stack = 1 } }, seg)
        -- dois por cima do mesmo pedaço contam 2; o mesmo destaque em duas linhas conta 1
        seg = Draw.segments(rect, { { key = "a", x = 100, w = 300 }, { key = "b", x = 150, w = 50 },
            { key = "a", x = 100, w = 300 } })
        assert.are.same({ { x1 = 100, x2 = 150, stack = 1 }, { x1 = 150, x2 = 200, stack = 2 },
            { x1 = 200, x2 = 400, stack = 1 } }, seg)
    end)

    it("todos os desenhos funcionam sem erro e ficam perto da linha", function()
        local masks = { "highlighter", "underline", "double", "sidebar", "wavy", "zigzag",
            "dashed", "dotted", "strike", "outline", "invert", "none", "thin", "thick", "frame", "stripes", "stripes2",
            "dots", "waves", "diagonal", "grid", "crosshatch" }
        for _i, d in ipairs(masks) do
            local bb, native = page(), nil
            Draw.line(bb, rect, d, red, function(n) native = n end, { margin_x = 60, bar_gap = 4 })
            if d == "underline" then
                -- Sublinhado próprio, mais grosso; o KOReader só põe a marca de nota ("none").
                assert.are.equal("none", native)
                assert.are.equal(1, #bb.rects)
                assert.is_true(bb.rects[1].h >= 2)
            elseif Draw.NATIVE[d] then
                assert.is_not_nil(native, d)
                assert.are.equal(0, #bb.rects, d)
            elseif d == "none" then
                assert.are.equal(0, #bb.rects)
            else
                assert.is_nil(native, d)
                assert.is_true(#bb.rects > 0, d)
                for _j, r in ipairs(bb.rects) do
                    assert.is_number(r.y, d)
                    assert.is_true(r.y >= rect.y - 10 and r.y <= rect.y + rect.h + 10, d .. " y=" .. r.y)
                end
            end
        end
    end)

    it("os padrões não saem da linha e o segundo destaque sai deslocado", function()
        for kind in pairs(Draw.FILLS) do
            local a, b = page(), page()
            Draw.fillPattern(a, 100, 200, 300, 40, red, kind, 0)
            Draw.fillPattern(b, 100, 200, 300, 40, red, kind, 1)
            for _i, r in ipairs(a.rects) do
                assert.is_true(r.x >= 100 and r.y >= 200 and r.x + r.w <= 400 and r.y + r.h <= 240, kind)
            end
            if kind ~= "stripes2" then assert.are_not.same(a.rects[1], b.rects[1], kind) end
        end
    end)

    it("todo disfarce do preset tem nome nos dois idiomas", function()
        local json = require("dkjson")
        local Preset = require("konnotation/preset")
        for _i, lang in ipairs({ "pt", "en" }) do
            local f = assert(io.open("konnotation.koplugin/lang/" .. lang .. ".json"))
            local t = json.decode(f:read("*a")); f:close()
            for mask in pairs(Preset.MASKS) do assert.is_string(t["d_" .. mask], lang .. " " .. mask) end
        end
    end)

    it("barra fica à esquerda da margem e emenda com a linha de cima", function()
        local bb = page()
        Draw.line(bb, rect, "sidebar", red, function() end, { margin_x = 60, bar_gap = 4, prev_bottom = 180 })
        local r = bb.rects[1]
        assert.is_true(r.x + r.w <= 60 - 4)
        assert.are.equal(180, r.y)
        assert.are.equal(rect.y + rect.h, r.y + r.h)
    end)

    it("ícone e etiqueta ficam na margem, antes da barra", function()
        local bb = page()
        Draw.margin(bb, rect, { kind = "icon", icon = "warning" }, { margin_x = 60, bar_gap = 4, plugin_path = "/p" }, true)
        assert.are.equal(1, #bb.widgets)
        assert.is_true(bb.widgets[1].file:find("margin%-warning") ~= nil)
        assert.is_true(bb.widgets[1].x < 60)
        bb = page()
        Draw.margin(bb, rect, { kind = "tag", text = "T" }, { margin_x = 60, bar_gap = 4 }, false)
        assert.are.equal("T", bb.widgets[1].text)
        bb = page()
        Draw.margin(bb, rect, { kind = "none" }, { margin_x = 60, bar_gap = 4 }, false)
        assert.are.equal(0, #bb.widgets)
    end)

    it("todos os símbolos na mesma coluna, com ou sem barra", function()
        local ctx = { margin_x = 300, bar_gap = 4, plugin_path = "/p", fit_only = true }
        local icon = { kind = "icon", icon = "warning" }
        local a, b = Draw.marginBox(rect, icon, ctx, true), Draw.marginBox(rect, icon, ctx, false)
        assert.are.equal(a.x, b.x)
        assert.is_true(a.x + a.w <= 300 - 4 - Draw.BAR_W() - 3 * 4)
        local t = Draw.marginBox(rect, { kind = "tag", text = "!" }, ctx, false)
        assert.is_true(math.abs((t.x + t.w / 2) - (a.x + a.w / 2)) <= 1)
        -- Margem estreita: o símbolo sem barra ainda aparece, usando o lugar dela.
        ctx.margin_x = Draw.MIN_ICON() + 2 + 4 + 2
        assert.is_nil(Draw.marginBox(rect, icon, ctx, true))
        assert.is_not_nil(Draw.marginBox(rect, icon, ctx, false))
    end)

    describe("tamanho do símbolo", function()
        local icon = { kind = "icon", icon = "warning" }
        local small_line = { x = 400, y = 0, w = 100, h = 20 }   -- letra do livro bem pequena

        it("letra pequena: o ícone fica no tamanho padrão legível", function()
            local b = Draw.marginBox(small_line, icon, { margin_x = 300, bar_gap = 4, plugin_path = "/p", fit_only = true }, false)
            assert.are.equal(Draw.MIN_ICON(), b.w)
        end)

        it("Automático com margem estreita demais: não aparece", function()
            local b = Draw.marginBox(rect, icon, { margin_x = 20, bar_gap = 4, plugin_path = "/p", fit_only = true }, false)
            assert.is_nil(b)
        end)

        it("Automático com margem um pouco estreita: encolhe até o mínimo", function()
            local b = Draw.marginBox(rect, icon, { margin_x = 45, bar_gap = 4, plugin_path = "/p", fit_only = true }, false)
            assert.is_true(b.w >= Draw.MIN_ICON() and b.w < 50)
        end)

        it("Sempre mostrar: nunca encolhe abaixo do padrão", function()
            local b = Draw.marginBox(small_line, icon, { margin_x = 10, bar_gap = 4, plugin_path = "/p" }, false)
            assert.are.equal(Draw.MIN_ICON(), b.w)
        end)
    end)

    it("o balão de nota nunca passa da borda da tela", function()
        local function fit(x, w) return Draw.fit_note_mark(x, 40, 10, 4, 4, 18, w) end
        assert.are.same({ 900, 40 }, { fit(900, 1000) }) -- cabe: não muda
        assert.are.same({ 956, 40 }, { fit(960, 1000) }) -- chega mais perto do texto
        assert.are.same({ 964, 32 }, { fit(970, 1000) }) -- e encolhe quando falta espaço
        assert.are.same({ 978, 18 }, { fit(998, 1000) }) -- margem quase zero: o menor, ainda inteiro
        assert.are.same({ 4, 32 }, { fit(-10, 1000) }) -- margem esquerda (tela espelhada)
        for x = -60, 1020 do
            local nx, n = fit(x, 1000)
            assert.is_true(nx >= 4 and nx + n <= 996)
        end
    end)
end)
