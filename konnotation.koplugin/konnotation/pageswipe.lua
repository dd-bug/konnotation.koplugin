--[[--
Deslizar para os lados nas janelas de figurinhas e de emojis, emoticons e kaomojis: passa a página.

Vale o deslize rápido, o um pouco torto e o devagar (que o KOReader chama de "arrastar").
A janela diz o que fazer em turn(1) (seguinte) e turn(-1) (anterior).

Swipe sideways to turn the page, fast or slow.
--]]

local PageSwipe = {}

--- Para onde o dedo foi: 1 = página seguinte, -1 = anterior, nil = não foi para os lados.
function PageSwipe.direction(dx, dy, least)
    if math.abs(dx) < least or math.abs(dx) <= math.abs(dy) then return nil end
    return dx < 0 and 1 or -1
end

--- Os gestos, para juntar aos da janela.
function PageSwipe.events(range)
    local GestureRange, out = require("ui/gesturerange"), {}
    for name, ges in pairs({ PageSwipe = "swipe", PagePan = "pan", PagePanEnd = "pan_release" }) do
        out[name] = { GestureRange:new{ ges = ges, range = range } }
    end
    return out
end

--- Põe na janela o que responde a esses gestos.
function PageSwipe.attach(Window)
    local function least() return require("device").screen:scaleBySize(40) end
    local function go(self, dx, dy)
        self.pan_from = nil
        local dir = PageSwipe.direction(dx, dy, least())
        if dir then self:turn(dir) end
        return true
    end
    function Window:onPageSwipe(_a, ges)
        if ges.end_pos then return go(self, ges.end_pos.x - ges.pos.x, ges.end_pos.y - ges.pos.y) end
        local d = ges.direction or ""
        return go(self, d:find("west") and -least() or d:find("east") and least() or 0, 0)
    end
    function Window:onPagePan(_a, ges)
        if not self.pan_from then
            local rel = ges.relative or { x = 0, y = 0 }
            self.pan_from = ges.start_pos or { x = ges.pos.x - rel.x, y = ges.pos.y - rel.y }
        end
        return true
    end
    function Window:onPagePanEnd(_a, ges)
        local from = self.pan_from
        if not from then return true end
        return go(self, ges.pos.x - from.x, ges.pos.y - from.y)
    end
end

return PageSwipe
