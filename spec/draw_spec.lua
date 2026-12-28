-- Testes do desenho dos disfarces, com uma "página" de mentira que anota cada retângulo pintado.
package.path = "konnotation.koplugin/?.lua;" .. package.path

local function stub()
    local function mod(name, v) package.loaded[name] = v end
    package.loaded["konnotation/draw"] = nil
    mod("ffi/blitbuffer", {
        ColorRGB32 = function(r, g, b) return { r = r, g = g, b = b } end,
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

    it("palavra guardada: o contorno termina logo depois da última letra, e as diagonais ficam dentro dele", function()
        local bb = page()
        Draw.line(bb, rect, "word", red, function() error("não chama o KOReader") end, {})
        local x1, x2, top = 1e9, 0, 1e9
        for _i, r in ipairs(bb.rects) do x1, x2, top = math.min(x1, r.x), math.max(x2, r.x + r.w), math.min(top, r.y) end
        assert.are.equal(rect.x - 5, x1)      -- traço de 4 e um ponto de folga
        assert.are.equal(rect.x + rect.w + 4, x2) -- só o traço
        assert.are.equal(rect.y, top)
        for _i, r in ipairs(bb.rects) do
            if r.c.r == 0xFF then
                assert.is_true(r.x >= x1 + 4 and r.x + r.w <= x2 - 4 and r.y >= rect.y + 4 and r.y + r.h <= rect.y + rect.h - 4)
            end
        end
        assert.are.equal(Draw.OUTLINE_HEIGHT, Draw.heightOf("word", "thick"))
    end)

    describe("tons:", function()
        local screen = require("device").screen
        local function rgb(r, g, b) return { r = r, g = g, b = b } end
        local function lum(c)
            local function f(v) v = v / 255; return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
        end
        local yellow, blue = rgb(255, 255, 51), rgb(0, 102, 255)
        after_each(function() screen.night_mode = nil; Draw.adjust = nil end)

        it("de dia, só as linhas claras e o quadriculado mudam", function()
            assert.are.same(yellow, Draw.tone(yellow, "fill"))
            assert.are.same(yellow, Draw.tone(yellow, "pattern"))
            assert.is_true(lum(Draw.tone(yellow, "line")) < 0.5)
            assert.are.same(blue, Draw.tone(blue, "line"))
            assert.is_true(lum(Draw.tone(blue, "grid")) > lum(blue))
        end)

        it("à noite, faixas e padrões não disputam com a letra branca", function()
            screen.night_mode = true
            for _i, role in ipairs({ "fill", "pattern", "grid" }) do
                assert.is_true(1.05 / (lum(Draw.tone(yellow, role)) + 0.05) > 4.5, role)
            end
            assert.are.same(yellow, Draw.tone(yellow, "line"))
        end)

        it("com o ajuste, a cor da pessoa só muda onde atrapalha", function()
            local navy = rgb(0x1A, 0x23, 0x7E)
            Draw.adjust = true
            assert.is_true(lum(Draw.tone(navy, "fill")) > 0.35)
            assert.are.same(navy, Draw.tone(navy, "line"))
            screen.night_mode = true
            assert.is_true(lum(Draw.tone(navy, "line")) > 0.14)
            assert.is_true(lum(Draw.tone(navy, "fill")) < 0.11)
            Draw.adjust = false
            assert.are.same(navy, Draw.tone(navy, "line"))
        end)

        it("um marca-texto em cima de outro não esconde a letra", function()
            local red, blue = rgb(0xFF, 0x7A, 0x7A), rgb(0x86, 0xB9, 0xF7)
            local a, b = Draw.tone(red, "fill"), Draw.overFill(Draw.tone(blue, "fill"), 1)
            assert.is_true(lum(rgb(a.r * b.r / 255, a.g * b.g / 255, a.b * b.b / 255)) > 0.2)
            screen.night_mode = true
            a, b = Draw.tone(red, "fill"), Draw.overFill(Draw.tone(blue, "fill"), 1)
            local function over(x, y) return 255 - (255 - x) * (255 - y) / 255 end
            assert.is_true(lum(rgb(over(a.r, b.r), over(a.g, b.g), over(a.b, b.b))) < 0.19)
        end)
    end)

    describe("altura dos disfarces:", function()
        it("sem escolha é a média; os contornos têm altura fixa", function()
            assert.are.equal(80, Draw.heightOf("stripes"))
            assert.are.equal(80, Draw.heightOf("highlighter"))
            assert.are.equal(100, Draw.heightOf("dots", "thick"))
            assert.are.equal(65, Draw.heightOf("grid", "slim"))
            assert.are.equal(80, Draw.heightOf("outline", "slim"))
            assert.are.equal(80, Draw.heightOf("frame", "slim"))
            assert.are.equal(80, Draw.heightOf("outline", "thick"))
            assert.are.equal(80, Draw.heightOf("frame"))
            for _i, m in ipairs({ "underline", "double", "wavy", "strike", "sidebar", "none" }) do
                assert.is_nil(Draw.heightOf(m, "slim"), m)
            end
        end)

        it("a daqui e a do KOReader são a mesma: quem mudou por último leva o outro", function()
            local old, g = rawget(_G, "G_reader_settings"), {}
            _G.G_reader_settings = { readSetting = function(_s, k) return g[k] end,
                saveSetting = function(_s, k, v) g[k] = v end, delSetting = function(_s, k) g[k] = nil end }
            assert.are.equal("medium", Draw.syncHeight())
            assert.are.equal(80, g.highlight_height_pct)
            g.highlight_height_pct = 65
            assert.are.equal("slim", Draw.syncHeight())
            g[Draw.KEY_HEIGHT] = "thick"
            Draw.syncHeight()
            assert.is_nil(g.highlight_height_pct)
            g.highlight_height_pct = 73
            assert.are.equal(73, Draw.syncHeight())
            assert.are.equal(73, Draw.heightNow("stripes"))
            g = { highlight_height_pct = 50 } -- na primeira vez, vale a do KOReader se só ela foi mexida
            assert.are.equal(50, Draw.syncHeight())
            g = { highlight_height_pct = 50, [Draw.KEY_HEIGHT] = "slim" }
            assert.are.equal("slim", Draw.syncHeight())
            assert.are.equal(65, g.highlight_height_pct)
            _G.G_reader_settings = old
        end)

        it("quem mudou a altura no KOReader continua com ela, até escolher uma aqui", function()
            assert.are.equal(50, Draw.heightOf("highlighter", nil, 50))
            assert.are.equal(50, Draw.heightOf("invert", nil, 50))
            assert.are.equal(80, Draw.heightOf("stripes", nil, 50))
            assert.are.equal(100, Draw.heightOf("highlighter", "thick", 50))
        end)

        it("os lados do contorno ficam fora do texto, com uma folga", function()
            local function sides(height, extra)
                local bb, ctx = page(), { margin_x = 60, bar_gap = 4, height = height }
                for k, v in pairs(extra or {}) do ctx[k] = v end
                Draw.line(bb, rect, "frame", red, function() end, ctx)
                local l, r = bb.rects[3], bb.rects[4]
                return l.x + l.w, r.x
            end
            assert.are.same({ 97, 403 }, { sides(80) })
            -- no meio de uma linha dividida em pedaços, não sai para o lado
            local inner = sides(80, { joins_left = true })
            assert.is_true(inner > 100)
        end)

        it("nas listas de anotações, a altura é a mesma da página", function()
            local old = rawget(_G, "G_reader_settings")
            _G.G_reader_settings = { readSetting = function() end }
            finally(function() _G.G_reader_settings = old end)
            for _i, m in ipairs({ "highlighter", "invert", "stripes", "frame" }) do
                local bb, inverted = page(), nil
                bb.invertRect = function(_s, _x, y, _w, h) inverted = { y = y, h = h } end
                Draw.inList(bb, rect, m, red, { margin_x = 60, bar_gap = 4 })
                local list = inverted and { inverted } or bb.rects
                assert.is_true(#list > 0, m)
                for _j, r in ipairs(list) do
                    assert.is_true(r.y >= 204 and r.y + r.h <= 236, m)
                end
            end
        end)

        it("o desenho fica no meio da linha, dentro da altura", function()
            for _i, m in ipairs({ "stripes", "stripes2", "dots", "waves", "diagonal", "grid", "crosshatch" }) do
                local bb = page()
                Draw.line(bb, rect, m, red, function() end, { margin_x = 60, bar_gap = 4, height = 80 })
                assert.is_true(#bb.rects > 0, m)
                for _j, r in ipairs(bb.rects) do
                    assert.is_true(r.y >= 204 and r.y + r.h <= 236, m)
                    assert.is_true(r.x >= 100 and r.x + r.w <= 400, m)
                end
            end
            local got
            Draw.line(page(), rect, "highlighter", red, function(n, r) got = { n, r } end, { height = 80 })
            assert.are.same({ "lighten", { x = 100, y = 204, w = 300, h = 32 } }, got)
            Draw.line(page(), rect, "highlighter", red, function(n, r) got = { n, r } end, {})
            assert.are.same({ "lighten" }, got)
            assert.are.equal(200, rect.y) -- a linha do livro não muda
        end)
    end)

    it("todos os desenhos funcionam sem erro e ficam perto da linha", function()
        local masks = { "highlighter", "underline", "double", "sidebar", "wavy", "zigzag",
            "dashed", "dotted", "strike", "outline", "invert", "none", "thin", "thick", "frame", "stripes", "stripes2",
            "dots", "waves", "diagonal", "grid", "crosshatch" }
        for _i, d in ipairs(masks) do
            local bb, native = page(), nil
            Draw.line(bb, rect, d, red, function(n) native = n end, { margin_x = 60, bar_gap = 4 })
            if d == "underline" or d == "strike" then
                -- Traço próprio; o KOReader só põe a marca de nota ("none").
                assert.are.equal("none", native)
                assert.are.equal(1, #bb.rects)
                assert.is_true(bb.rects[1].h >= (d == "underline" and 2 or 1))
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
        assert.is_true(Draw.marginBox(rect, icon, ctx, true).w >= 20)
        assert.is_not_nil(Draw.marginBox(rect, icon, ctx, false))
    end)

    describe("tamanho do símbolo", function()
        local icon = { kind = "icon", icon = "warning" }
        local small_line = { x = 400, y = 0, w = 100, h = 20 }   -- letra do livro bem pequena

        it("letra pequena: o ícone fica no tamanho padrão legível", function()
            local b = Draw.marginBox(small_line, icon, { margin_x = 300, bar_gap = 4, plugin_path = "/p", fit_only = true }, false)
            assert.are.equal(Draw.MIN_ICON(), b.w)
        end)

        it("margem fina: o ícone encolhe até caber, sem ir para cima do texto", function()
            local b = Draw.marginBox(rect, icon, { margin_x = 20, bar_gap = 4, plugin_path = "/p", fit_only = true }, false)
            assert.are.same({ 0, 20 }, { b.x, b.w })
        end)

        it("em \"Aumentar a margem\", o ícone fica do tamanho cheio, com ou sem barra", function()
            local wide = Draw.marginBox(rect, icon, { margin_x = 300, bar_gap = 8, plugin_path = "/p", fit_only = true }, true)
            local ctx = { margin_x = 2 * Draw.SYMBOL_ROOM, bar_gap = 8, plugin_path = "/p", fit_only = true }
            for _i, bar in ipairs({ true, false }) do
                local b = Draw.marginBox(rect, icon, ctx, bar)
                assert.is_true(b.w >= 0.9 * wide.w)
                assert.is_true(b.x >= 0 and b.x + b.w <= 2 * Draw.SYMBOL_ROOM - 8 - Draw.BAR_W())
            end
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

    describe("símbolos das cores na mesma linha", function()
        local rect = { x = 200, y = 100, w = 300, h = 54 }
        local function share(n, text_x)
            local boxes, icons = {}, {}
            for i = 1, n do boxes[i], icons[i] = { x = 30, y = 100, w = 60, h = 54 }, "i" .. i end
            Draw.shareLine(boxes, icons, rect, "/p", Draw.symbolsRight(n, text_x, 4, false))
            return boxes
        end

        it("diminuem conforme aparece mais um, sem se encostar nem sair da tela", function()
            local before
            for n = 1, 4 do
                local b = share(n, 106)
                if before then assert.is_true(b[1].w <= before) end
                before = b[1].w
                assert.is_true(b[1].x >= 0)
                assert.is_true(b[n].x + b[n].w <= 106)
                for i = 2, n do -- ao lado, ou embaixo (margem estreita para tantos)
                    assert.is_true(b[i].x > b[i - 1].x + b[i - 1].w or b[i].y >= b[i - 1].y + b[i - 1].h)
                end
                for i = 1, n do assert.is_true(b[i].y >= rect.y and b[i].y + b[i].h <= rect.y + rect.h) end
            end
        end)

        it("numa margem estreita, ficam um embaixo do outro em vez de virarem um borrão", function()
            local b = share(2, 40)
            assert.are.equal(b[1].x, b[2].x)
            assert.is_true(b[2].y >= b[1].y + b[1].h)
            assert.is_true(b[1].w >= 12)
            assert.is_true(b[2].y + b[2].h <= rect.y + rect.h)
        end)

        it("na margem mais fina, o símbolo fica dentro dela", function()
            local boxes = { { x = 0, y = 100, w = 60, h = 54 } }
            Draw.shareLine(boxes, { "i1" }, rect, "/p", Draw.symbolsRight(1, 20, 4, false), nil, 20)
            assert.are.same({ 0, 20 }, { boxes[1].x, boxes[1].w }) -- 10 pontos, na escala 2 daqui
        end)

        it("em \"Aumentar a margem\", um fica grande e dois cabem lado a lado, legíveis", function()
            local m = 2 * Draw.SYMBOL_ROOM
            assert.is_true(share(1, m)[1].w >= 0.85 * share(1, 300)[1].w)
            local b = share(2, m)
            assert.are.equal(b[1].y, b[2].y)
            assert.is_true(b[1].w >= 24)
        end)

        it("ficam na mesma coluna, com ou sem barra lateral, um ou dois na linha", function()
            local m = 106
            local right = Draw.symbolsRight(1, m, 4, true)
            assert.are.equal(right, Draw.symbolsRight(1, m, 4, false))
            assert.are.equal(right, Draw.symbolsRight(2, m, 4, false))
        end)

        it("sem margem (PDF), diz que não cabe em vez de desenhar um borrão", function()
            assert.is_true(Draw.symbolsFit(2, 106))
            assert.is_false(Draw.symbolsFit(1, 9))
        end)
    end)
end)
