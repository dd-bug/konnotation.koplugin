--[[--
O que a configuração rápida guarda enquanto a pessoa responde as telas.

Trabalha numa cópia do preset escolhido (o "rascunho"). Nada é gravado até "Concluir".
Ao concluir:
  - se o rascunho ficou igual ao preset original, nada é gravado (e uma cópia antiga com
    mudanças, feita por aqui, é apagada);
  - se mudou, o rascunho é gravado na pasta da pessoa com o mesmo id do preset. O arquivo do
    plugin nunca é alterado, e por isso "Desfazer minhas mudanças" sempre consegue voltar.

Não depende do KOReader: quem chama passa as funções de arquivo e de JSON.

Quick setup state: a draft copy of the chosen preset plus the options of each screen.
--]]

local Preset = require("konnotation/preset")

local Model = {}
Model.__index = Model

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
Model.copy = copy

local function equal(a, b)
    if type(a) ~= type(b) then
        -- Um texto vazio e um texto que não existe contam como iguais.
        local function empty(x) return x == nil or (type(x) == "table" and next(x) == nil) end
        return empty(a) and empty(b)
    end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
    for k, v in pairs(b) do if a[k] == nil and not equal(nil, v) then return false end end
    return true
end
Model.equal = equal

--- @param o table { store, preset_id, options, user_dir, write_file(path, text), remove_file(path), encode(table) }
function Model.new(o)
    local self = setmetatable({}, Model)
    self.store = o.store
    self.user_dir = o.user_dir
    self.write_file = o.write_file
    self.remove_file = o.remove_file
    self.encode = o.encode
    self.options = copy(o.options or {})
    self:choose(o.preset_id or self.store:defaultId())
    return self
end

--- Escolhe o ponto de partida. As mudanças feitas antes neste rascunho se perdem.
function Model:choose(id)
    local p = self.store:get(id)
    if not p then return false end
    self.blank = nil
    self.preset_id = id
    self.draft = copy(Preset.serialize(p))
    self.orig = copy(Preset.serialize(self.store:original(id) or p))
    return true
end

-- Começar em branco ------------------------------------------------------------------------

--- Preset em branco: categorias e disfarces nativos do KOReader, rótulo = nome da cor.
-- Os textos são só exemplo (placeholder) até a pessoa escrever os dela.
function Model.blankPreset()
    local Palette = require("konnotation/palette")
    local data = { format = Preset.FORMAT, id = "meu-preset",
        name = { en = "My preset", pt = "Meu preset", es = "Mi preset", fr = "Mon preset", it = "Il mio preset" }, types = {} }
    for i, mask in ipairs(Preset.NATIVE_MASK) do
        local t = { slot = i, tab = i, name = copy(Preset.MASK_NAMES[mask]), mask = mask, margin = { kind = "none" }, labels = {} }
        for _j, c in ipairs(Palette.slots) do
            t.labels[#t.labels + 1] = { color = c.key, label = copy(c.name) }
        end
        data.types[i] = t
    end
    return data
end

--- Começa um preset novo, em branco. Ao concluir ele é gravado como preset novo da pessoa.
function Model:startBlank()
    self.blank = true
    self.preset_id = nil
    self.draft = Model.blankPreset()
    self.orig = copy(self.draft)
    return true
end

--- Começou em branco e não mudou nada? Então é o próprio Vanilla+ (se a pessoa não tiver mexido nele).
function Model:isPlainVanilla()
    local id = self.store.FALLBACK_DEFAULT
    return self.blank == true and self:isOriginal() and self.store:get(id) ~= nil and not self.store:isModified(id)
end

-- Tipos -------------------------------------------------------------------------------------

--- Tipos do rascunho, na ordem das abas.
function Model:types()
    local out = {}
    for _i, t in ipairs(self.draft.types) do out[#out + 1] = t end
    table.sort(out, function(a, b) return (a.tab or a.slot) < (b.tab or b.slot) end)
    return out
end

function Model:enabledTypes()
    local out = {}
    for _i, t in ipairs(self:types()) do if t.enabled ~= false then out[#out + 1] = t end end
    return out
end

function Model:type(slot)
    for _i, t in ipairs(self.draft.types) do if t.slot == slot then return t end end
end

--- Muda um texto. O que a pessoa escreveu vale em todos os idiomas: as traduções antigas saem,
-- senão o texto dela sumiria ao trocar o idioma. Texto igual ao que já aparece não muda nada.
function Model.setText(owner, field, value, lang)
    local v = owner[field]
    if type(v) ~= "table" then v = { en = v } end
    if value == "" then value = nil end
    if value == Preset.text(v, lang) then return end
    owner[field] = { [lang] = value }
end

--- Nome do preset (no idioma da interface).
function Model:setPresetName(value, lang)
    if not value or value:match("^%s*$") then return false, "name_needed" end
    Model.setText(self.draft, "name", value, lang)
    return true
end

--- Autoria do preset criado do zero: o apelido de quem criou. Vazio tira a autoria.
function Model:setAuthor(value)
    local a = value and value:match("^%s*(.-)%s*$") or ""
    self.draft.author = a ~= "" and a or nil
    return true
end

function Model:setEnabled(slot, on)
    local t = self:type(slot)
    if not t then return false end
    if not on and #self:enabledTypes() <= 1 and t.enabled ~= false then return false, "one_needed" end
    t.enabled = on
    return true
end

function Model:setName(slot, value, lang)
    local t = self:type(slot)
    if not t then return false end
    if not value or value:match("^%s*$") then return false, "name_needed" end
    Model.setText(t, "name", value, lang)
    return true
end

function Model:setExplanation(slot, value, lang)
    local t = self:type(slot)
    if t then Model.setText(t, "explanation", value, lang) end
end

--- Troca o disfarce. A categoria que ainda tem o nome do disfarce antigo passa a ter o do novo.
function Model:setMask(slot, mask)
    local t = self:type(slot)
    if not (t and Preset.MASKS[mask]) then return end
    t.mask = mask
    if type(t.name) == "table" then t.name = Preset.mirrorName(t.name, mask) end
end

--- @param m table { kind = "none" } | { kind = "icon", icon = "warning" } | { kind = "tag", text = "TW" }
-- A cor do símbolo ("label": na cor do rótulo) continua a mesma ao trocar de ícone ou etiqueta;
-- color = false volta pro preto.
function Model:setMargin(slot, m)
    local t = self:type(slot)
    if not t then return end
    m = copy(m)
    if m.kind == "none" then m.color = nil
    elseif m.color == nil and t.margin then m.color = t.margin.color
    elseif m.color == false then m.color = nil end
    t.margin = m
end

-- Rótulos -----------------------------------------------------------------------------------

function Model:label(slot, key)
    local t = self:type(slot)
    if not t then return end
    for _i, l in ipairs(t.labels) do if l.color == key then return l end end
end

--- Muda o rótulo de uma cor num tipo. Rótulo vazio tira a cor do painel (ela segue nos ajustes, com o nome da cor).
-- @param f table { label, support } (textos no idioma da interface)
function Model:setLabel(slot, key, f, lang)
    local t = self:type(slot)
    if not t then return end
    local l = self:label(slot, key)
    if not f.label or f.label:match("^%s*$") then
        if l then
            for i, x in ipairs(t.labels) do if x == l then table.remove(t.labels, i) break end end
        end
        return
    end
    if not l then
        -- Entra no lugar dela, na ordem das cores.
        local order = {}
        for i, c in ipairs(require("konnotation/palette").slots) do order[c.key] = i end
        local at = #t.labels + 1
        for i, x in ipairs(t.labels) do
            if (order[x.color] or 0) > (order[key] or math.huge) then at = i break end
        end
        l = { color = key }
        table.insert(t.labels, at, l)
    end
    -- Só mexe nos campos que vieram.
    for _i, k in ipairs({ "label", "support" }) do
        if f[k] ~= nil then Model.setText(l, k, f[k], lang) end
    end
end

--- A cor aparece no painel nesta categoria?
function Model:isLabelOn(slot, key)
    local l = self:label(slot, key)
    return l ~= nil and l.enabled ~= false
end

--- Tira a cor do painel, guardando o rótulo e o texto, ou põe de volta. A que nunca teve rótulo entra com o nome da cor.
function Model:toggleLabel(slot, key, color_name, lang)
    local l = self:label(slot, key)
    if not l then
        self:setLabel(slot, key, { label = color_name }, lang)
        -- Fica o nome de fábrica: na tela ele acompanha o tema em uso.
        self:label(slot, key).label = copy(require("konnotation/palette").byKey(key).name)
        return
    end
    if l.enabled == false then l.enabled = nil else l.enabled = false end
end

-- Desfazer e comparar -----------------------------------------------------------------------

function Model:isOriginal()
    return equal(self.draft, self.orig)
end

-- Gravar ------------------------------------------------------------------------------------

local function own_path(self, id) return self.user_dir .. "/" .. id .. ".json" end

local function write_preset(self, path, data)
    local ok, text = pcall(self.encode, data)
    if not ok then return nil, text end
    local okw, err = self.write_file(path, text)
    if not okw then return nil, err end
    return true
end

--- Grava o que precisa ser gravado. Devolve o id do preset que vira o padrão.
-- @treturn string|nil id
-- @treturn string|nil erro
function Model:finish()
    if self:isPlainVanilla() then return self.store.FALLBACK_DEFAULT end
    if self.blank then
        local _path, id_or_err = self:saveAs(Preset.text(self.draft.name, self.lang or "en"), self.lang or "en")
        if not _path then return nil, id_or_err end
        return id_or_err
    end
    local p, err = Preset.normalize(copy(self.draft))
    if not p then return nil, err end
    local id = self.preset_id
    local source = self.store.source and self.store.source[id]
    local from_plugin_copy = source and source == own_path(self, id) and self.store:original(id) ~= self.store:get(id)
    if self:isOriginal() then
        -- Igual ao original: some a cópia com mudanças antigas (se foi feita por aqui).
        if from_plugin_copy and self.remove_file then self.remove_file(source) end
        return id
    end
    local current = self.store:get(id)
    if current and equal(self.draft, Preset.serialize(current)) then return id end
    -- Preset que só existe na pasta da pessoa: grava no próprio arquivo dele.
    local path = (self.store.fromUserFolder and self.store:fromUserFolder(id) and source) or own_path(self, id)
    local ok, werr = write_preset(self, path, self.draft)
    if not ok then return nil, werr end
    return id
end

--- Nome de arquivo e id a partir do nome que a pessoa deu.
function Model.slug(name)
    local map = {
        ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a",
        ["é"] = "e", ["ê"] = "e", ["è"] = "e", ["ë"] = "e",
        ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i",
        ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
        ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n",
    }
    local s = name:lower()
    for k, v in pairs(map) do s = s:gsub(k, v); s = s:gsub(k:upper(), v) end
    s = s:gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
    if s == "" then s = "meu-preset" end
    return s:sub(1, 48)
end

--- Código de 4 letras e números (sem os que se confundem, como 0/o e 1/l).
function Model.code(random)
    local chars = "23456789abcdefghjkmnpqrstuvwxyz"
    random = random or math.random
    local out = {}
    for i = 1, 4 do
        local k = random(1, #chars)
        out[i] = chars:sub(k, k)
    end
    return table.concat(out)
end

--- "Salvar como meu preset": grava um arquivo novo, que passa a ser o ponto de partida.
-- @treturn string|nil caminho do arquivo
function Model:saveAs(name, lang)
    if not name or name:match("^%s*$") then return nil, "name_needed" end
    -- O id leva um código curto aleatório, que ninguém vê: assim dois presets com o mesmo
    -- nome, feitos por pessoas diferentes, não se confundem quando um é compartilhado.
    local base = Model.slug(name)
    local id
    repeat id = base .. "-" .. Model.code(self.random) until not (self.store:get(id) or id == "legacy")
    local data = copy(self.draft)
    data.id = id
    data.name = { [lang] = name }
    local p, err = Preset.normalize(copy(data))
    if not p then return nil, err end
    local path = own_path(self, id)
    local ok, werr = write_preset(self, path, data)
    if not ok then return nil, werr end
    self.store:load()
    self.blank = nil
    self.preset_id = id
    self.draft = data
    self.orig = copy(data)
    return path, id
end

return Model
