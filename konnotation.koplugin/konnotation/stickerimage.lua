--[[--
Abre a imagem de uma figurinha e deixa no tamanho pedido, sem mudar o arquivo.
As miniaturas ficam guardadas na memória, para a janela abrir mais rápido da segunda vez.

Loads a sticker image, scaled to fit a box, keeping its transparency.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local Screen = require("device").screen
local ffi = require("ffi")

local Stickers = require("konnotation/stickers")

local StickerImage = {
    MIN_SIDE = 100,
    MAX_SIDE = 4000, -- maior que isso pode faltar memória no Kindle
    CACHE_MAX = 60,
}

local cache, cache_order = {}, {}

local function u16be(s, i) local a, b = s:byte(i, i + 1); return a and b and a * 256 + b end
local function u16le(s, i) local a, b = s:byte(i, i + 1); return a and b and b * 256 + a end
local function u24le(s, i) local a, b, c = s:byte(i, i + 2); return c and c * 65536 + b * 256 + a end

--- Largura e altura lidas do começo do arquivo, sem abrir a imagem (nil se não der).
function StickerImage.dimensions(data)
    if data:sub(1, 8) == "\137PNG\r\n\26\n" then
        local w1, w, h1, h = u16be(data, 17), u16be(data, 19), u16be(data, 21), u16be(data, 23)
        if h then return w1 * 65536 + w, h1 * 65536 + h end
    elseif data:sub(1, 4) == "RIFF" and data:sub(9, 12) == "WEBP" then
        local kind = data:sub(13, 16)
        if kind == "VP8X" then
            local w, h = u24le(data, 25), u24le(data, 28)
            if h then return w + 1, h + 1 end
        elseif kind == "VP8L" then
            local a, b, c, d = data:byte(22, 25)
            if d then
                return (b % 64) * 256 + a + 1, (d % 16) * 1024 + c * 4 + math.floor(b / 64) + 1
            end
        elseif kind == "VP8 " then
            local w, h = u16le(data, 27), u16le(data, 29)
            if h then return w % 16384, h % 16384 end
        end
    elseif data:sub(1, 2) == "\255\216" then
        local i = 3
        while i + 8 <= #data do
            if data:byte(i) ~= 255 then return end
            local m = data:byte(i + 1)
            if m == 255 then i = i + 1
            else
                if m >= 0xC0 and m <= 0xCF and m ~= 0xC4 and m ~= 0xC8 and m ~= 0xCC then
                    return u16be(data, i + 7), u16be(data, i + 5)
                end
                i = i + 2 + u16be(data, i + 2)
            end
        end
    end
end

-- Daqui em diante a imagem é sempre "cor + transparência", com a cor já multiplicada pela
-- transparência: 4 números por ponto (colorida) ou 2 (cinza). O último é a transparência.
local function channels(bb)
    local t = bb:getType()
    return t == Blitbuffer.TYPE_BBRGB32 and 4 or t == Blitbuffer.TYPE_BB8A and 2 or nil
end

local function row(bb, y) return ffi.cast("uint8_t*", bb.data) + y * tonumber(bb.stride) end

local function normalize(bb, straight)
    local n = channels(bb)
    local w, h = bb:getWidth(), bb:getHeight()
    if not n then
        -- Sem transparência (JPG): vira uma imagem toda cheia.
        local full = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB32)
        full:blitFrom(bb, 0, 0, 0, 0, w, h)
        for y = 0, h - 1 do
            local p = row(full, y)
            for x = 0, w - 1 do p[4 * x + 3] = 255 end
        end
        bb:free()
        return full
    end
    if straight then
        for y = 0, h - 1 do
            local p = row(bb, y)
            for _x = 1, w do
                local a = p[n - 1]
                for c = 0, n - 2 do p[c] = math.floor(p[c] * a / 255 + 0.5) end
                p = p + n
            end
        end
    end
    return bb
end

-- Limpeza para tela de tinta: o quase branco vira branco, o quase preto vira preto, e somem os
-- restos quase transparentes. As cores e os cinzas do meio ficam como estão.
local function clean(bb)
    local n = channels(bb)
    for y = 0, bb:getHeight() - 1 do
        local p = row(bb, y)
        for _x = 1, bb:getWidth() do
            local a = p[n - 1]
            if a < 16 then
                for c = 0, n - 1 do p[c] = 0 end
            elseif a > 0 then
                local lo, hi = 255, 0
                for c = 0, n - 2 do
                    local v = p[c]
                    if v < lo then lo = v end
                    if v > hi then hi = v end
                end
                if (hi - lo) * 255 < 30 * a then
                    local v = (hi + lo) / 2 * 255 / a
                    if v >= 225 then for c = 0, n - 2 do p[c] = a end
                    elseif v <= 60 then for c = 0, n - 2 do p[c] = 0 end end
                end
            end
            p = p + n
        end
    end
end

-- Troca a esquerda pela direita.
local function mirror(bb)
    local n, w = channels(bb), bb:getWidth()
    for y = 0, bb:getHeight() - 1 do
        local p = row(bb, y)
        for x = 0, math.floor(w / 2) - 1 do
            local a, b = x * n, (w - 1 - x) * n
            for c = 0, n - 1 do p[a + c], p[b + c] = p[b + c], p[a + c] end
        end
    end
end

-- Gira em volta do centro, misturando os 4 pontos vizinhos (sem serrilhado).
local function rotate(bb, degrees)
    local n = channels(bb)
    local w, h = bb:getWidth(), bb:getHeight()
    local ang = math.rad(degrees)
    local cos, sin = math.cos(ang), math.sin(ang)
    local nw = math.ceil(math.abs(w * cos) + math.abs(h * sin) - 1e-6)
    local nh = math.ceil(math.abs(w * sin) + math.abs(h * cos) - 1e-6)
    local out = Blitbuffer.new(nw, nh, bb:getType()) -- começa toda transparente
    local src, stride = ffi.cast("uint8_t*", bb.data), tonumber(bb.stride)
    for y = 0, nh - 1 do
        local d = row(out, y)
        local dy = y + 0.5 - nh / 2
        for x = 0, nw - 1 do
            local dx = x + 0.5 - nw / 2
            local sx, sy = dx * cos + dy * sin + w / 2 - 0.5, -dx * sin + dy * cos + h / 2 - 0.5
            local x0, y0 = math.floor(sx), math.floor(sy)
            local fx, fy = sx - x0, sy - y0
            for c = 0, n - 1 do
                local v = 0
                for j = 0, 1 do
                    for i = 0, 1 do
                        local px, py = x0 + i, y0 + j
                        if px >= 0 and px < w and py >= 0 and py < h then
                            v = v + src[py * stride + px * n + c]
                                * (i == 0 and 1 - fx or fx) * (j == 0 and 1 - fy or fy)
                        end
                    end
                end
                d[c] = math.min(255, math.floor(v + 0.5))
            end
            d = d + n
        end
    end
    bb:free()
    return out
end

-- Modo noturno: a tela inteira é invertida depois. Invertida aqui antes, a figurinha
-- continua com as cores dela (corpo branco, traço preto).
local function invert(bb)
    local n = channels(bb)
    for y = 0, bb:getHeight() - 1 do
        local p = row(bb, y)
        for _x = 1, bb:getWidth() do
            local a = p[n - 1]
            for c = 0, n - 2 do p[c] = math.max(0, a - p[c]) end
            p = p + n
        end
    end
end

-- Transparência: quanto sai do branco e quanto fica do resto está em Stickers.fadeParts.
local function fade_out(bb, percent)
    local n = channels(bb)
    local white, ink = Stickers.fadeParts(percent, Screen.night_mode)
    for y = 0, bb:getHeight() - 1 do
        local p = row(bb, y)
        for _x = 1, bb:getWidth() do
            local lo = 255
            for c = 0, n - 2 do lo = math.min(lo, p[c]) end
            for c = 0, n - 1 do p[c] = math.floor((p[c] - lo * white) * ink + 0.5) end
            p = p + n
        end
    end
end

--- Abre a imagem dentro de uma caixa w × h (w pode faltar), mantendo a proporção, e gira.
-- fade: transparência em % (nil ou 0 = cheia). flip: espelhada, antes de girar.
-- Devolve { bb, w, h } ou nil e o motivo ("open" | "small" | "huge").
function StickerImage.render(path, w, h, degrees, fade, flip)
    local bb, straight
    if path:lower():match("%.svg$") then
        local ok
        ok, bb, straight = pcall(RenderImage.renderSVGImageFile, RenderImage, path, w, h)
        if not ok or not bb then return nil, "open" end
    else
        local f = io.open(path, "rb")
        if not f then return nil, "open" end
        local data = f:read("*a")
        f:close()
        if not data or #data == 0 then return nil, "open" end
        local iw, ih = StickerImage.dimensions(data)
        if not iw or iw == 0 or ih == 0 then return nil, "open" end
        if math.max(iw, ih) < StickerImage.MIN_SIDE then return nil, "small" end
        if math.max(iw, ih) > StickerImage.MAX_SIDE then return nil, "huge" end
        local ok
        ok, bb = pcall(RenderImage.renderImageData, RenderImage, data, #data, false)
        if not ok or not bb then return nil, "open" end
        local bw, bh = bb:getWidth(), bb:getHeight()
        local k = math.min(w and w / bw or math.huge, h / bh)
        local tw, th = math.max(1, math.floor(bw * k)), math.max(1, math.floor(bh * k))
        local ok2, scaled = pcall(RenderImage.scaleBlitBuffer, RenderImage, bb, tw, th)
        if not ok2 or not scaled then return nil, "open" end
        bb = scaled
    end
    bb = normalize(bb, straight)
    if flip then mirror(bb) end
    if degrees and degrees % 360 ~= 0 then bb = rotate(bb, degrees) end
    clean(bb)
    if fade and fade > 0 then fade_out(bb, fade) end
    if Screen.night_mode then invert(bb) end
    return { bb = bb, w = bb:getWidth(), h = bb:getHeight() }
end

--- O mesmo, guardando na memória.
function StickerImage.get(item, w, h, degrees, fade, flip)
    local key = table.concat({ item.path, tostring(item.mtime), tostring(item.size), tostring(w), h, degrees or 0, fade or 0,
        flip and "flip" or "", tostring(Screen.night_mode and true or false) }, "|")
    if cache[key] then return cache[key] end
    local img, why = StickerImage.render(item.path, w, h, degrees, fade, flip)
    if not img then return nil, why end
    cache[key] = img
    cache_order[#cache_order + 1] = key
    if #cache_order > StickerImage.CACHE_MAX then
        -- Só solta a referência: o coletor de lixo libera quando ninguém mais usar.
        cache[table.remove(cache_order, 1)] = nil
    end
    return img
end

--- Pinta com o canto em (x, y): as partes transparentes deixam ver o fundo.
function StickerImage.paint(bb, img, x, y)
    if bb.getInverse and bb:getInverse() == 1 then
        -- À noite, em aparelhos onde quem inverte é o KOReader: a mistura das bordas erra a conta e fica
        -- serrilhada. Pinta com as cores que se veem, direto no que está na tela.
        if not img.seen then
            img.seen = img.bb:copy()
            invert(img.seen)
        end
        bb:invert()
        bb:pmulalphablitFrom(img.seen, x, y, 0, 0, img.w, img.h)
        bb:invert()
        return
    end
    bb:pmulalphablitFrom(img.bb, x, y, 0, 0, img.w, img.h)
end

return StickerImage
