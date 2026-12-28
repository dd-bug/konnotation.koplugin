--[[--
Onde os presets moram e qual preset cada livro usa.

  - Presets que vêm com o plugin: <plugin>/presets/*.json
  - Presets do usuário:            koreader/konnotation/presets/*.json
    (um preset do usuário com o mesmo id de um do plugin vale no lugar dele)
  - Preset padrão:                 G_reader_settings "konnotation_default_preset"
  - Preset de cada livro:          doc_settings "konnotation_preset"
  - "legacy":                      livros que já tinham destaques antes da instalação

Este módulo não depende do KOReader: quem chama passa as funções de arquivo e de JSON.

Where presets live and which preset each book uses.
--]]

local Preset = require("konnotation/preset")

local Store = {}
Store.__index = Store

Store.LEGACY_ID = "legacy"
Store.FALLBACK_DEFAULT = "vanilla-plus" -- para quem pula a configuração rápida
Store.FIRST = "ks-special"             -- o sugerido: já vem marcado na configuração rápida, em cima da lista
-- A ordem nas listas. Os presets da pessoa entram depois destes e antes do Vanilla+, que é sempre o último.
Store.ORDER = { "ks-special", "notice-and-note-inspired", "how-to-mark-a-book-inspired" }
Store.KEY_DEFAULT = "konnotation_default_preset"
Store.KEY_BOOK = "konnotation_preset"
Store.KEY_INSTALLED = "konnotation_installed_at"

--- Novo depósito de presets.
-- @param o table com:
--   dirs        lista de pastas, da menos para a mais importante
--   list_dir    function(dir) -> lista de nomes de arquivo (ou nil)
--   read_file   function(path) -> conteúdo (ou nil, erro)
--   decode      function(text) -> tabela (pode lançar erro)
--   settings    objeto com readSetting/saveSetting (G_reader_settings)
--   legacy      function() -> preset "legacy" montado com as cores do KOReader
function Store.new(o)
    local self = setmetatable({}, Store)
    self.dirs = o.dirs or {}
    self.list_dir = o.list_dir
    self.read_file = o.read_file
    self.decode = o.decode
    self.settings = o.settings
    self.build_legacy = o.legacy
    self.presets, self.order, self.errors = {}, {}, {}
    return self
end

--- (Re)lê todas as pastas. Arquivos com problema vão para self.errors e são ignorados.
function Store:load()
    self.presets, self.order, self.errors, self.source = {}, {}, {}, {}
    self.base, self.dir_of = {}, {}
    for i, dir in ipairs(self.dirs) do
        local names = self.list_dir(dir) or {}
        table.sort(names)
        for _j, name in ipairs(names) do
            if name:match("%.json$") then
                local path = dir .. "/" .. name
                local p, err = self:loadFile(path)
                if p then
                    if not self.presets[p.id] then self.order[#self.order + 1] = p.id end
                    self.presets[p.id] = p
                    self.source[p.id] = path
                    self.dir_of[p.id] = i
                    -- O primeiro arquivo com esse id é o original (o do plugin, se houver).
                    -- Um segundo arquivo com o mesmo id é a versão modificada pela pessoa.
                    if not self.base[p.id] then
                        self.base[p.id] = p
                        if i > 1 then Preset.addLanguages(p) end
                    else
                        p.modified = true
                        Preset.addLanguages(p, self.base[p.id])
                    end
                else
                    self.errors[#self.errors + 1] = { file = path, reason = err }
                end
            end
        end
    end
    return self
end

--- Os arquivos da pasta da pessoa que não abrem e ainda não foram avisados.
-- @param told nomes já avisados ({ ["nome.json"] = true }) ou nil
-- @treturn table lista de nomes novos
-- @treturn table todos os que não abrem agora, para guardar
function Store.newlyBroken(errors, dir, told)
    local new, now = {}, {}
    for _i, e in ipairs(errors) do
        local name = e.file:match("[^/]+$")
        if e.file == dir .. "/" .. name then
            now[name] = true
            if not (type(told) == "table" and told[name]) then new[#new + 1] = name end
        end
    end
    return new, now
end

function Store:loadFile(path)
    local text, rerr = self.read_file(path)
    if not text then return nil, "não deu para ler: " .. tostring(rerr) end
    local ok, data = pcall(self.decode, text)
    if not ok or type(data) ~= "table" then return nil, "JSON inválido: " .. tostring(data) end
    return Preset.normalize(data)
end

--- O preset como veio, antes das mudanças da pessoa (para "Desfazer minhas mudanças").
function Store:original(id)
    return self.base and self.base[id] or self.presets[id]
end

--- O preset tem uma versão modificada (que dá pra jogar fora e voltar ao original)?
function Store:isModified(id)
    local p = self.presets[id]
    return p ~= nil and self.base ~= nil and self.base[id] ~= nil and self.base[id] ~= p
end

--- Arquivo da versão modificada (nil se não houver).
function Store:modifiedFile(id)
    if self:isModified(id) then return self.source[id] end
end

--- O preset veio da pasta da pessoa (e não do plugin)?
function Store:fromUserFolder(id)
    return self.dir_of ~= nil and (self.dir_of[id] or 1) > 1 and self.base[id] == self.presets[id]
end

local function same(a, b)
    if type(a) ~= type(b) then
        local function empty(x) return x == nil or x == "" or (type(x) == "table" and next(x) == nil) end
        return empty(a) and empty(b)
    end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k, v in pairs(b) do if a[k] == nil and not same(nil, v) then return false end end
    return true
end

--- As configurações do preset, sem o que só identifica (id e nome).
local function settings_of(p)
    local s = Preset.serialize(p)
    s.id, s.name = nil, nil
    return s
end

--- Presets da pasta da pessoa com as mesmas configurações de outro que já existe
--- (tudo igual, menos o id e o nome). Devolve { { id = repetido, same_as = o outro }, ... }.
function Store:duplicates()
    local out = {}
    for i, id in ipairs(self.order) do
        if self:fromUserFolder(id) then
            for j = 1, i - 1 do
                local other = self.order[j]
                if same(settings_of(self.presets[id]), settings_of(self.presets[other])) then
                    out[#out + 1] = { id = id, same_as = other }
                    break
                end
            end
        end
    end
    return out
end

--- Se outro preset tem o mesmo nome, qual é a posição deste entre eles (1, 2, 3…).
function Store:sameNameIndex(p, lang)
    local name = Preset.text(p.name, lang)
    local n = 0
    for _i, id in ipairs(self.order) do
        local o = self.presets[id]
        if o and Preset.text(o.name, lang) == name then
            n = n + 1
            if id == p.id then return n end
        end
    end
    return 1
end

--- Preset pelo id. "legacy" é montado na hora, com os nomes atuais do KOReader.
function Store:get(id)
    if id == Store.LEGACY_ID then
        return self.build_legacy and self.build_legacy() or nil
    end
    return self.presets[id]
end

--- Lista de presets para mostrar no menu (com o Legacy no fim, se pedir).
function Store:list(include_legacy)
    local out = {}
    local rank = {}
    for i, id in ipairs(self.order) do
        out[#out + 1] = self.presets[id]
        rank[self.presets[id]] = 100 + i
    end
    for i, id in ipairs(Store.ORDER) do if self.presets[id] then rank[self.presets[id]] = i end end
    local last = self.presets[Store.FALLBACK_DEFAULT]
    if last then rank[last] = math.huge end
    table.sort(out, function(a, b) return rank[a] < rank[b] end)
    if include_legacy and self.build_legacy then out[#out + 1] = self:get(Store.LEGACY_ID) end
    return out
end

--- Os presets para experimentar um tema de cores. O Vanilla+ é a configuração crua, sem rótulos de verdade:
--- só entra se estiver em uso (algum id de in_use) ou se a pessoa mudou alguma coisa nele.
function Store:listWithLabels(in_use)
    local keep = self:isModified(Store.FALLBACK_DEFAULT)
    for _i, id in ipairs(in_use or {}) do keep = keep or id == Store.FALLBACK_DEFAULT end
    local out = {}
    for _i, p in ipairs(self:list()) do
        if keep or p.id ~= Store.FALLBACK_DEFAULT then out[#out + 1] = p end
    end
    return out
end

function Store:defaultId()
    local id = self.settings:readSetting(Store.KEY_DEFAULT)
    if id and self.presets[id] then return id end
    if self.presets[Store.FALLBACK_DEFAULT] then return Store.FALLBACK_DEFAULT end
    return self.order[1]
end

--- O que já vem marcado na configuração rápida: o que a pessoa escolheu antes ou, na primeira vez, o sugerido.
function Store:suggestedId()
    local id = self.settings:readSetting(Store.KEY_DEFAULT)
    if id and self.presets[id] then return id end
    if self.presets[Store.FIRST] then return Store.FIRST end
    return self:defaultId()
end

function Store:setDefault(id)
    self.settings:saveSetting(Store.KEY_DEFAULT, id)
end

--- Id do preset que vale num livro (o do livro, se existir; senão o padrão).
function Store:bookPresetId(doc_settings)
    local id = doc_settings and doc_settings:readSetting(Store.KEY_BOOK)
    if id == Store.LEGACY_ID or (id and self.presets[id]) then return id end
    return self:defaultId()
end

function Store:bookPreset(doc_settings)
    return self:get(self:bookPresetId(doc_settings))
end

--- Escolhe o preset de um livro. nil = volta a seguir o padrão.
function Store:setBookPreset(doc_settings, id)
    if id == nil then doc_settings:delSetting(Store.KEY_BOOK)
    else doc_settings:saveSetting(Store.KEY_BOOK, id) end
end

--- Data da instalação (gravada na primeira vez que o plugin roda).
function Store:installedAt(now)
    local t = self.settings:readSetting(Store.KEY_INSTALLED)
    if not t then
        t = now or os.date("%Y-%m-%d %H:%M:%S")
        self.settings:saveSetting(Store.KEY_INSTALLED, t)
    end
    return t
end

--- O livro já tinha destaques antes da instalação?
-- Um destaque sem data também conta como antigo.
function Store.hasOldHighlights(annotations, installed_at)
    for _i, a in ipairs(annotations or {}) do
        if type(a) == "table" and a.drawer then
            if type(a.datetime) ~= "string" or a.datetime < installed_at then return true end
        end
    end
    return false
end

--- Na primeira vez que um livro abre com o plugin: se ele tinha destaques de antes,
-- passa a usar "legacy". Devolve true se o livro foi marcado agora.
function Store:assignLegacyIfNeeded(doc_settings, annotations)
    if not doc_settings or doc_settings:readSetting(Store.KEY_BOOK) ~= nil then return false end
    if doc_settings:readSetting("konnotation_checked") then return false end
    doc_settings:saveSetting("konnotation_checked", true)
    if Store.hasOldHighlights(annotations, self:installedAt()) then
        doc_settings:saveSetting(Store.KEY_BOOK, Store.LEGACY_ID)
        return true
    end
    return false
end

--- Quantos destaques de um livro mudam de nome se o livro trocar de preset.
function Store.countRenamed(annotations, from, to, lang)
    local n = 0
    for _i, a in ipairs(annotations or {}) do
        if type(a) == "table" and a.drawer then
            local ft, fl = Preset.resolve(from, a.drawer, a.color)
            local tt, tl = Preset.resolve(to, a.drawer, a.color)
            local before = (ft and Preset.text(ft.name, lang) or "") .. "|" .. (fl and Preset.text(fl.label, lang) or "")
            local after = (tt and Preset.text(tt.name, lang) or "") .. "|" .. (tl and Preset.text(tl.label, lang) or "")
            if before ~= after then n = n + 1 end
        end
    end
    return n
end

return Store
