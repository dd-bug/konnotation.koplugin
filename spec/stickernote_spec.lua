package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("figurinha dentro da nota", function()
    local SN, painted
    local saved = {}
    local function mock(name, value)
        saved[name] = package.loaded[name] or false
        package.loaded[name] = value
    end
    setup(function()
        local Widget = {}
        function Widget:extend(o) o = o or {}; self.__index = self; return setmetatable(o, self) end
        function Widget:new(o) o = self.extend(self, o); return o end
        mock("ui/widget/widget", Widget)
        mock("ui/geometry", { new = function(_s, o) return o end })
        mock("logger", { warn = function() end, info = function() end })
        local Stickers = require("konnotation/stickers")
        mock("konnotation/av", { state = { plugin = {
            stickerOf = function(_s, note)
                local a, _b, pack, name = Stickers.parse(note)
                return a and { pack = pack, name = name } or nil
            end,
            stickerFigure = function(_s, _st, h, w)
                return { rect = { x = 0, y = 0, w = math.min(h, w or h), h = h } }
            end,
            paintSticker = function(_s, _bb, shape) painted[#painted + 1] = shape.rect.y end,
        } } })
        mock("konnotation/stickernote", nil)
        SN = require("konnotation/stickernote")
    end)
    before_each(function() painted = {} end)
    teardown(function() for k, v in pairs(saved) do package.loaded[k] = v or nil end end)

    it("tira o token do texto", function()
        local text, st = SN.split("Lorem ipsum\n[figurinha: carinhas/alegre]")
        assert.equals("Lorem ipsum", text)
        assert.equals("alegre", st.name)
    end)
    it("nota só com figurinha fica sem texto", function()
        assert.equals("", (SN.split("[figurinha: carinhas/alegre]")))
    end)
    it("nota comum não muda", function()
        assert.is_nil(SN.split("Lorem ipsum"))
        assert.equals("Lorem ipsum", (SN.forViewer("Lorem ipsum")))
    end)
    it("a janela de ler guarda lugar no fim e a imagem rola com o texto", function()
        local text, attach = SN.forViewer("Lorem\n[figurinha: carinhas/alegre]")
        assert.is_nil(text:find("figurinha", 1, true))
        local tw = { vertical_string_list = {}, virtual_line_num = 1, lines_per_page = 10,
            line_height_px = 20, width = 300, paintTo = function() end }
        for i = 1, 5 do tw.vertical_string_list[i] = {} end -- "Lorem" + 4 linhas da imagem
        attach({ box_widget = tw, init = function() end })
        local bb = { viewport = function(s) return s end }
        tw:paintTo(bb, 0, 0)
        assert.same({ 20 }, painted) -- logo abaixo da primeira linha
        tw.virtual_line_num = 2
        tw:paintTo(bb, 0, 0)
        assert.same({ 20, 0 }, painted)
    end)
end)
