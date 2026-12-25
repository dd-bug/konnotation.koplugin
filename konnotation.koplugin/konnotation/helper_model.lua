--[[--
Ajudante de preset: o que ele sabe sobre os destaques de um livro.

Agrupa os destaques por estilo + cor, diz o nome de cada um no preset de origem (o do livro,
ou o Legacy) e no preset de destino, e guarda o que a pessoa escolheu mudar:
  - num grupo inteiro (todos os destaques daquele estilo + cor);
  - ou num destaque só (vale mais que a escolha do grupo).
A escolha também pode ser "apagar" (o grupo inteiro ou um destaque).
"Aplicar" muda só o estilo e a cor guardados no livro (textos e notas nunca são mexidos),
ou apaga. Devolve um registro para "Desfazer o último ajuste", que também traz de volta
os destaques apagados.

Não depende do KOReader: quem chama passa a função que grava cada destaque.

Preset adjust helper: groups a book's highlights and remaps style + color to a new preset.
--]]

local Preset = require("konnotation/preset")

local Helper = {}
Helper.__index = Helper

--- Chave que identifica um destaque no livro (para desfazer depois).
function Helper.key(a)
    local pos = a.pos0
    if type(pos) == "table" then
        pos = table.concat({ tostring(pos.page or ""), tostring(pos.x or ""), tostring(pos.y or "") }, ":")
    end
    return tostring(a.datetime or "") .. "|" .. tostring(pos or "")
end

--- @param o table { annotations, from, to, lang, style_name = function(drawer), color_name = function(color) }
function Helper.new(o)
    local self = setmetatable({}, Helper)
    self.lang = o.lang
    self.from, self.to = o.from, o.to
    self.style_name, self.color_name = o.style_name, o.color_name
    self.delete_name = o.delete_name or "delete"
    self.items, self.groups, self.by_key = {}, {}, {}
    for i, a in ipairs(o.annotations or {}) do
        -- As palavras guardadas ficam de fora: são iguais em qualquer preset.
        if type(a) == "table" and a.drawer and not Preset.isWord(a.color) then
            local key = a.drawer .. "|" .. tostring(a.color or "")
            local g = self.by_key[key]
            if not g then
                g = { key = key, drawer = a.drawer, color = a.color, items = {} }
                self.by_key[key] = g
                self.groups[#self.groups + 1] = g
            end
            local it = { index = i, ann = a, group = g, drawer = a.drawer, color = a.color }
            g.items[#g.items + 1] = it
            self.items[#self.items + 1] = it
        end
    end
    -- Grupos maiores primeiro; empate: na ordem dos estilos e das cores.
    table.sort(self.groups, function(a, b)
        if #a.items ~= #b.items then return #a.items > #b.items end
        return a.key < b.key
    end)
    return self
end

--- Troca o preset de destino. As escolhas feitas continuam (são estilo + cor).
function Helper:setTarget(to) self.to = to end

--- "categoria › rótulo" de um estilo + cor num preset (com nomes de reserva).
function Helper:nameIn(p, drawer, color)
    local t, l
    if p then t, l = Preset.resolve(p, drawer, color) end
    local cat = t and Preset.text(t.name, self.lang)
        or (self.style_name and self.style_name(drawer)) or tostring(drawer)
    local lab = l and Preset.text(l.label, self.lang)
        or (self.color_name and self.color_name(color)) or tostring(color or "")
    return cat .. " › " .. lab
end

--- O destino de um grupo ou destaque: { drawer, color }.
function Helper:target(x)
    if x.target then return x.target end
    if x.group and x.group.target then return x.group.target end
    return { drawer = x.drawer, color = x.color }
end

function Helper:fromName(x) return self:nameIn(self.from, x.drawer, x.color) end
function Helper:toName(x)
    local t = self:target(x)
    if t.delete then return self.delete_name end
    return self:nameIn(self.to, t.drawer, t.color)
end

--- A escolha muda o estilo ou a cor guardados (ou apaga)?
function Helper:moves(x)
    local t = self:target(x)
    if t.delete then return true end
    return t.drawer ~= x.drawer or t.color ~= x.color
end

--- Vai ser apagado?
function Helper:deletes(x) return self:target(x).delete == true end

--- O que dá pra escolher no preset de destino: categorias ligadas e os rótulos de cada uma.
function Helper:choices()
    local out = {}
    if not self.to then return out end
    for _i, t in ipairs(Preset.enabledTypes(self.to)) do
        local c = { slot = t.slot, drawer = t.drawer, name = Preset.text(t.name, self.lang), labels = {} }
        for _j, l in ipairs(t.labels) do
            c.labels[#c.labels + 1] = { color = l.id, name = Preset.text(l.label, self.lang) }
        end
        out[#out + 1] = c
    end
    return out
end

--- Escolha para um grupo inteiro (desfaz as escolhas de um a um dentro dele).
-- drawer nil = manter como está; drawer "delete" = apagar todos.
function Helper:setGroup(g, drawer, color)
    if drawer == "delete" then g.target = { delete = true }
    else g.target = drawer and { drawer = drawer, color = color } or nil end
    for _i, it in ipairs(g.items) do it.target = nil end
end

--- Escolha para um destaque só. drawer nil = seguir o grupo; "delete" = apagar.
function Helper:setItem(it, drawer, color)
    if drawer == "delete" then it.target = { delete = true }
    else it.target = drawer and { drawer = drawer, color = color } or nil end
end

--- Destaques que vão mudar.
function Helper:changes()
    local out = {}
    for _i, it in ipairs(self.items) do
        if self:moves(it) then out[#out + 1] = it end
    end
    return out
end

--- Aplica. write(ann, drawer, color) grava um destaque; remove(ann) apaga um.
-- @treturn table registro para desfazer { { key, drawer, color } | { deleted = ann }, ... }
function Helper:apply(write, remove)
    local undo = {}
    local gone = {}
    for _i, it in ipairs(self:changes()) do
        local t = self:target(it)
        if t.delete then
            if remove then
                undo[#undo + 1] = { deleted = it.ann }
                remove(it.ann)
                gone[it] = true
            end
        else
            undo[#undo + 1] = { key = Helper.key(it.ann), drawer = it.drawer, color = it.color }
            write(it.ann, t.drawer, t.color)
            it.drawer, it.color, it.target = t.drawer, t.color, nil
        end
    end
    -- Tira os apagados das listas.
    if next(gone) then
        local keep = {}
        for _i, it in ipairs(self.items) do if not gone[it] then keep[#keep + 1] = it end end
        self.items = keep
        local groups = {}
        for _i, g in ipairs(self.groups) do
            local left = {}
            for _j, it in ipairs(g.items) do if not gone[it] then left[#left + 1] = it end end
            g.items = left
            if #left > 0 then groups[#groups + 1] = g end
        end
        self.groups = groups
    end
    for _i, g in ipairs(self.groups) do g.target = nil end
    return undo
end

--- Desfaz um registro. readd(ann) devolve um destaque apagado pelo ajudante.
-- Destaques que a pessoa apagou depois, por fora, são ignorados.
-- @treturn number quantos voltaram
function Helper.undo(annotations, record, write, readd)
    local by_key = {}
    for _i, a in ipairs(annotations or {}) do
        if type(a) == "table" and a.drawer then by_key[Helper.key(a)] = a end
    end
    local n = 0
    for _i, e in ipairs(record or {}) do
        if e.deleted then
            if readd and not by_key[Helper.key(e.deleted)] then
                readd(e.deleted)
                n = n + 1
            end
        else
            local a = by_key[e.key]
            if a then
                write(a, e.drawer, e.color)
                n = n + 1
            end
        end
    end
    return n
end

return Helper
