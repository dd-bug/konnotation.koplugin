-- Testes do ajudante de preset (agrupar, escolher, aplicar e desfazer).
package.path = "konnotation.koplugin/?.lua;" .. package.path
local Preset = require("konnotation/preset")
local Helper = require("konnotation/helper_model")

local function preset(id, types)
    local data = { format = 1, id = id, name = { pt = id }, types = types }
    return assert(Preset.normalize(data))
end

local FROM = preset("de", {
    { slot = 1, name = { pt = "marca" }, labels = { { color = "red", label = { pt = "ui" } } } },
    { slot = 2, name = { pt = "linha" }, labels = { { color = "lilac", label = { pt = "uau" } } } },
})
local TO = preset("para", {
    { slot = 1, name = { pt = "citação" }, labels = { { color = "red", label = { pt = "forte" } },
        { color = "blue", label = { pt = "triste" } } } },
    { slot = 2, name = { pt = "reação" }, labels = { { color = "lilac", label = { pt = ":O" } },
        { color = "green", label = { pt = "fofo" } } } },
})

local function anns()
    return {
        { drawer = "lighten", color = "red", text = "um", datetime = "1", pos0 = "a" },
        { drawer = "lighten", color = "red", text = "dois", datetime = "2", pos0 = "b" },
        { drawer = "underscore", color = "purple", text = "três", datetime = "3", pos0 = "c" },
        { text = "marcador sem disfarce" },
    }
end

local function write(a, drawer, color) a.drawer, a.color = drawer, color end

describe("ajudante de preset", function()
    it("agrupa por estilo e cor, o maior grupo primeiro, e ignora o que não é destaque", function()
        local h = Helper.new{ annotations = anns(), from = FROM, to = TO, lang = "pt" }
        assert.are.equal(3, #h.items)
        assert.are.equal(2, #h.groups)
        assert.are.equal(2, #h.groups[1].items)
        assert.are.equal("marca › ui", h:fromName(h.groups[1]))
        assert.are.equal("citação › forte", h:toName(h.groups[1]))
        assert.are.equal("reação › :O", h:toName(h.groups[2]))
    end)

    it("sem escolhas, nada muda", function()
        local h = Helper.new{ annotations = anns(), from = FROM, to = TO, lang = "pt" }
        assert.are.equal(0, #h:changes())
    end)

    it("grupo muda todos; um a um vale mais que o grupo", function()
        local a = anns()
        local h = Helper.new{ annotations = a, from = FROM, to = TO, lang = "pt" }
        local g = h.groups[1]
        h:setGroup(g, "lighten", "blue")
        assert.are.equal(2, #h:changes())
        h:setItem(g.items[2], "underscore", "green")
        assert.are.equal("reação › fofo", h:toName(g.items[2]))
        assert.are.equal("citação › triste", h:toName(g.items[1]))
        local undo = h:apply(write)
        assert.are.equal(2, #undo)
        assert.are.equal("blue", a[1].color)
        assert.are.equal("underscore", a[2].drawer)
        assert.are.equal("green", a[2].color)
        assert.are.equal("purple", a[3].color)
        assert.are.equal("três", a[3].text)
        -- Desfazer volta exatamente como era.
        assert.are.equal(2, Helper.undo(a, undo, write))
        assert.are.equal("lighten", a[2].drawer)
        assert.are.equal("red", a[2].color)
        assert.are.equal("red", a[1].color)
    end)

    it("escolher de novo o grupo apaga as escolhas de um a um dele", function()
        local h = Helper.new{ annotations = anns(), from = FROM, to = TO, lang = "pt" }
        local g = h.groups[1]
        h:setItem(g.items[1], "underscore", "green")
        h:setGroup(g, nil)
        assert.are.equal(0, #h:changes())
    end)

    it("lista categorias e rótulos do destino e usa nomes de reserva", function()
        local h = Helper.new{ annotations = anns(), from = nil, to = TO, lang = "pt",
            style_name = function(d) return "estilo " .. d end, color_name = function(c) return "cor " .. c end }
        local c = h:choices()
        assert.are.equal(2, #c)
        assert.are.equal("citação", c[1].name)
        assert.are.equal("triste", c[1].labels[2].name)
        assert.are.equal("estilo lighten › cor red", h:fromName(h.groups[1]))
    end)
    it("apagar um grupo: some da lista, e desfazer traz de volta", function()
        local a = anns()
        local h = Helper.new{ annotations = a, from = FROM, to = TO, lang = "pt", delete_name = "apagar" }
        local g = h.groups[1]
        h:setGroup(g, "delete")
        assert.are.equal("apagar", h:toName(g.items[1]))
        assert.is_true(h:deletes(g.items[2]))
        assert.are.equal(2, #h:changes())
        local removed = {}
        local undo = h:apply(write, function(ann)
            for i, x in ipairs(a) do if x == ann then table.remove(a, i) break end end
            removed[#removed + 1] = ann
        end)
        assert.are.equal(2, #removed)
        assert.are.equal(2, #a)
        assert.are.equal(1, #h.groups)
        assert.are.equal(1, #h.items)
        local n = Helper.undo(a, undo, write, function(ann) a[#a + 1] = ann end)
        assert.are.equal(2, n)
        assert.are.equal(4, #a)
    end)
end)
