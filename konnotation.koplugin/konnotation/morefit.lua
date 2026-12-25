--[[--
Quantos botões cabem no "Mais", pela largura do texto de cada um. Só contas: sem tela.

How many buttons fit in "More", from the width of each one's text.
--]]

local MoreFit = { LINES = 2 }

local function total(w, a, b, gap)
    local t = 0
    for i = a, b do t = t + w[i] + (i > a and gap or 0) end
    return t
end

--- Divide os botões em uma ou duas linhas, o mais parecidas possível.
-- @return { quantos na 1ª, quantos na 2ª }; nil se não couberem
function MoreFit.split(w, avail, gap)
    local n = #w
    if n == 0 then return {} end
    if total(w, 1, n, gap) <= avail then return { n } end
    local best, k
    for i = 1, n - 1 do
        local widest = math.max(total(w, 1, i, gap), total(w, i + 1, n, gap))
        if widest <= avail and (not best or widest < best) then best, k = widest, i end
    end
    return k and { k, n - k } or nil
end

--- Quantos dos primeiros cabem, sobrando lugar para o "Outros" quando ele é preciso.
-- @param others  largura do "Outros"
-- @param always  já há algo em "Outros", mesmo que todos estes caibam
function MoreFit.count(w, others, always, avail, gap)
    for n = #w, 1, -1 do
        local list = {}
        for i = 1, n do list[i] = math.min(w[i], avail) end
        if always or n < #w then list[n + 1] = others end
        if MoreFit.split(list, avail, gap) then return n end
    end
    return 0
end

return MoreFit
