--[[--
As setas de Início e Fim levam junto a pontuação colada na palavra.

O KOReader anda de palavra em palavra e deixa de fora o ponto, a vírgula, as aspas: encurtar um trecho tirava a
pontuação do fim. Aqui, a ponta que se move vai até o fim da pontuação que fecha (no Fim) ou que abre (no
Início). Mais um toque para dentro tira só a pontuação; o seguinte tira a palavra.
Em PDF a pontuação já faz parte da palavra, e nada disto é preciso.

When a passage end moves word by word, the punctuation attached to the word comes along.
--]]

local Punctuation = {}

local function set(s)
    local t = {}
    for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[c] = true end
    return t
end
-- As aspas entram nos dois lados: o mesmo sinal abre em um idioma e fecha em outro.
local QUOTES = "\"'“”‘’«»‹›„‚"
local CLOSE = set(".,;:!?…)]}。、！？" .. QUOTES)
local OPEN = set("([{¿¡" .. QUOTES)
-- Em francês, um espaço que não quebra a linha separa a palavra de « » ! ? ; :
local NBSP = { ["\194\160"] = true, ["\226\128\175"] = true }
local MOST = 6 -- sinais seguidos

local function is_letter(c)
    if c:match("^%a$") then return true end
    return #c > 1 and not CLOSE[c] and not OPEN[c] and not NBSP[c] and not c:match("^\226\128") -- traços e espaços
end

--- Até onde vai a pontuação colada em `pos`.
-- @param doc   o documento do KOReader
-- @param side  1 = fim do trecho, 0 = começo
-- @return a posição nova (ou a mesma, se não há o que levar)
function Punctuation.reach(doc, pos, side)
    local signs = side == 1 and CLOSE or OPEN
    local function step(p)
        local q
        if side == 1 then q = doc:getNextVisibleChar(p) else q = doc:getPrevVisibleChar(p) end
        if not q then return end
        local c = side == 1 and doc:getTextFromXPointers(p, q) or doc:getTextFromXPointers(q, p)
        return q, c or ""
    end
    local best, p, first = pos, pos, nil
    for _i = 1, MOST do
        local q, c = step(p)
        if not q then return best end
        if signs[c] then
            best, p, first = q, q, first or c
        elseif NBSP[c] then
            p = q
        else
            -- Apóstrofo no meio da palavra, ou ponto no meio de um número ou de uma sigla: não é o fim dela.
            if best ~= pos and p == best and (is_letter(c) or c:match("^%d$") and (first == "." or first == ",") and Punctuation.digit(doc, pos, side)) then
                return pos
            end
            return best
        end
    end
    return best
end

--- A letra do trecho encostada em `pos` é um número?
function Punctuation.digit(doc, pos, side)
    if side ~= 1 then return false end
    local q = doc:getPrevVisibleChar(pos)
    return q ~= nil and (doc:getTextFromXPointers(q, pos) or ""):match("^%d$") ~= nil
end

local MOVES = { [0] = { "getNextVisibleWordStart", "getPrevVisibleWordStart" }, { "getNextVisibleWordEnd", "getPrevVisibleWordEnd" } }

--- Chama fn() com as palavras do documento já levando a pontuação. É o KOReader que move a ponta, então o
-- texto, a página e o resto do destaque saem certos de uma vez.
function Punctuation.with(doc, side, fn, ...)
    local saved = {}
    for _i, name in ipairs(MOVES[side]) do
        local orig = doc[name]
        if type(orig) == "function" then
            saved[name] = { rawget(doc, name) }
            doc[name] = function(this, from)
                local to = orig(this, from)
                if not to then return to end
                local ok, far = pcall(Punctuation.reach, this, to, side)
                -- Voltou para onde estava: era a mesma palavra, e este toque tira só a pontuação dela.
                if not ok or far == from then return to end
                return far
            end
        end
    end
    local out = { pcall(fn, ...) }
    for name, v in pairs(saved) do doc[name] = v[1] end
    if not out[1] then error(out[2], 0) end
    return unpack(out, 2)
end

return Punctuation
