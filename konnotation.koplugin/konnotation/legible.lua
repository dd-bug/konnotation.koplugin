--[[--
"Ajustar cores para leitura": quando a pessoa troca o código de uma cor (no ZenOS, num patch...),
a cor escolhida vale sempre que der. Só muda onde ela atrapalha a leitura, e só o bastante:

  de dia    marca-texto e padrões escuros clareiam (a letra é preta); os claros demais ganham
            um pouco de cor, para aparecer no papel, e nas linhas não viram cinza.
  à noite   linhas e padrões escuros clareiam, para não sumir no preto. O brilho máximo já é
            limitado em draw.lua.

O matiz não muda: azul continua azul. As cores do plugin já estão dentro destes limites.

Color math only (no KOReader modules), so it can be tested on its own.
--]]

local Legible = {}

-- Claridade mínima (luminância, de 0 a 1) de cada uso. A de dia é a das cores mais escuras do plugin.
local DAY = { fill = 0.36, pattern = 0.36, grid = 0.36 }
local NIGHT = { fill = 0.03, pattern = 0.045, grid = 0.07, strike = 0.12, frame = 0.12, line = 0.15 }

-- Um tom clarinho (creme, rosa-bebê) quase não aparece no papel, e escurecido viraria cinza.
-- Ele ganha cor: { claridade, saturação máxima }. Uma cor viva, como o amarelo puro, já aparece bem.
local PALE, VIVID = 0.74, 128
local WIDE, THIN = { PALE, 0.8 }, { 0.45, 0.55 }
local PALE_DAY = { fill = WIDE, pattern = WIDE, grid = WIDE, strike = THIN, frame = THIN, line = THIN }
local PALE_NIGHT = { fill = THIN, pattern = THIN, grid = THIN, strike = THIN, frame = THIN }

local function linear(v)
    v = v / 255
    return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end

--- Luminância de uma cor (0 = preto, 1 = branco), com r, g, b de 0 a 255.
function Legible.lum(r, g, b) return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) end

local function to_hsl(r, g, b)
    r, g, b = r / 255, g / 255, b / 255
    local hi, lo = math.max(r, g, b), math.min(r, g, b)
    local l, d = (hi + lo) / 2, hi - lo
    if d == 0 then return 0, 0, l end
    local h
    if hi == r then h = ((g - b) / d) % 6
    elseif hi == g then h = (b - r) / d + 2
    else h = (r - g) / d + 4 end
    return h, d / (1 - math.abs(2 * l - 1)), l
end

local function from_hsl(h, s, l)
    local c = (1 - math.abs(2 * l - 1)) * s
    local x, m = c * (1 - math.abs(h % 2 - 1)), l - c / 2
    local r, g, b
    if h < 1 then r, g, b = c, x, 0
    elseif h < 2 then r, g, b = x, c, 0
    elseif h < 3 then r, g, b = 0, c, x
    elseif h < 4 then r, g, b = 0, x, c
    elseif h < 5 then r, g, b = x, 0, c
    else r, g, b = c, 0, x end
    local function out(v) return math.max(0, math.min(255, math.floor((v + m) * 255 + 0.5))) end
    return out(r), out(g), out(b)
end

--- A cor pronta para um uso, com o mesmo matiz.
-- @param role   "fill", "pattern", "grid", "strike", "frame" ou "line" (veja Draw.tone)
-- @return r, g, b e se mudou
function Legible.fit(r, g, b, role, night)
    local floor = (night and NIGHT or DAY)[role]
    local pale = (night and PALE_NIGHT or PALE_DAY)[role]
    local y = Legible.lum(r, g, b)
    local h, s = to_hsl(r, g, b)
    local goal
    if floor and y < floor then goal = floor
    elseif pale and y > PALE and math.max(r, g, b) - math.min(r, g, b) < VIVID then
        goal, s = pale[1], math.min(s, pale[2])
    else return r, g, b, false end
    local lo, hi = 0, 1
    for _i = 1, 12 do
        local mid = (lo + hi) / 2
        if Legible.lum(from_hsl(h, s, mid)) < goal then lo = mid else hi = mid end
    end
    r, g, b = from_hsl(h, s, hi)
    return r, g, b, true
end

--- Só clareia uma cor escura até a letra preta aparecer em cima dela; as outras ficam como estão.
-- @return r, g, b e se mudou
function Legible.lighten(r, g, b)
    if Legible.lum(r, g, b) >= DAY.fill then return r, g, b, false end
    return Legible.fit(r, g, b, "fill", false)
end

--- A letra em cima desta cor deve ser clara?
function Legible.lightInk(r, g, b)
    -- Os cinzas do plugin ficam todos com a letra preta.
    return Legible.lum(r, g, b) < (r == g and g == b and 0.17 or 0.2)
end

return Legible
