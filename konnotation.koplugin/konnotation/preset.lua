--[[--
Lê e confere um preset (a tabela que veio do arquivo JSON).

Um preset nunca executa código: é só texto e escolhas de uma lista fechada.
Qualquer coisa fora do formato é recusada com uma mensagem que diz o que estava errado.

Reads and validates a preset table decoded from JSON.
--]]

local Palette = require("konnotation/palette")

local Preset = {}

Preset.FORMAT = 1

-- Posição do tipo = estilo que o KOReader guarda no livro.
Preset.DRAWERS = { "lighten", "underscore", "strikeout", "invert" }
Preset.SLOT_OF_DRAWER = { lighten = 1, underscore = 2, strikeout = 3, invert = 4 }
-- Disfarce que o KOReader faria sozinho em cada posição (sem disfarce).
Preset.NATIVE_MASK = { "highlighter", "underline", "strike", "invert" }

Preset.MASKS = {
    highlighter = true, underline = true, double = true, sidebar = true, wavy = true,
    zigzag = true, dashed = true, dotted = true, strike = true, outline = true,
    invert = true, none = true,
    thin = true, thick = true, frame = true, stripes = true, stripes2 = true, dots = true,
    waves = true, diagonal = true, grid = true, crosshatch = true,
}

Preset.ICONS = {
    warning = true, spoiler = true, heart = true, heartbreak = true, laugh = true, star = true,
    sparkle = true, gem = true, key = true, bolt = true, fire = true, flag = true,
    pin = true, place = true, person = true, footprints = true, swords = true, puzzle = true,
    search = true, question = true, lightbulb = true, eye = true, quotes = true,
    asterisk = true,
}

--- Ícones só de preset (não aparecem em nenhuma lista pra escolher): o brilho do KS special,
-- o Sparkles (✨) do Noto Emoji em negrito, tirado direto da fonte.
Preset.PRESET_ICONS = { ddbug_sparkle = true }

--- Ícone que um preset pode usar: um dos do plugin, ou um da pasta da pessoa ("my:nome.svg").
-- Ou um arquivo em outra pasta, pelo caminho inteiro ("file:/caminho/nome.svg").
function Preset.validIcon(name)
    if type(name) ~= "string" then return false end
    if Preset.ICONS[name] then return true end
    local file = name:match("^my:(.+)$")
    if file then
        return file:match("^[^/\\]+%.[SsPp][VvNn][Gg]$") ~= nil and not file:find("%.%.")
    end
    local path = name:match("^file:(/.+)$")
    return path ~= nil and path:match("%.[SsPp][VvNn][Gg]$") ~= nil and not path:find("/%.%./")
end

--- Rótulo: com 10 cores, as pílulas ainda cabem em 2 linhas do painel.
Preset.MAX_LABEL = 10
--- Nome da categoria: as 4 abas do painel cabem lado a lado.
Preset.MAX_NAME = 10
--- Texto do rótulo: até 2 linhas no guia, pras 10 cores caberem numa tela só.
Preset.MAX_SUPPORT = 100
Preset.MAX_AUTHOR = 40 -- apelido de quem criou ou adaptou
--- Texto da categoria: as 4 categorias cabem numa tela só do guia.
Preset.MAX_ABOUT = 270

--- Quantos caracteres o texto tem, se passar do limite (senão nil).
function Preset.tooLong(s, max)
    if type(s) ~= "string" then return nil end
    local _, n = s:gsub("[^\128-\191]", "")
    if n > max then return n end
end

--- É um ícone da pessoa (da pasta dela ou de outro lugar)?
function Preset.isUserIcon(name)
    return type(name) == "string" and (name:sub(1, 3) == "my:" or name:sub(1, 5) == "file:")
end

local MAX_TEXT = 2000   -- caracteres por texto
local MAX_LABELS = 10

local function utf8_len(s)
    local _, n = s:gsub("[^\128-\191]", "")
    return n
end

-- Os nomes que espelham -----------------------------------------------------------------------
-- No Vanilla+ e no preset em branco, a categoria tem o nome do disfarce e o rótulo tem o nome da cor.
-- Enquanto a pessoa não muda o nome (ele segue igual ao de fábrica em todos os idiomas), ele acompanha:
-- a categoria, o disfarce escolhido; o rótulo, o nome da cor no tema em uso. No arquivo fica sempre
-- o nome de fábrica da cor, para o preset servir com qualquer tema.

--- O nome curto de cada disfarce: cabe na aba (até MAX_NAME letras). O nome completo é o "d_…" dos textos.
Preset.MASK_NAMES = {
    highlighter = { en = "Highlight", pt = "Realce", es = "Resaltado", fr = "Surlignage", it = "Evidenzia" },
    sidebar = { en = "Side bar", pt = "Barra", es = "Barra", fr = "Barre", it = "Barra" },
    underline = { en = "Underline", pt = "Sublinhado", es = "Subrayado", fr = "Souligné", it = "Sottolinea" },
    thin = { en = "Thin line", pt = "Linha fina", es = "Línea fina", fr = "Trait fin", it = "Riga fine" },
    thick = { en = "Bold line", pt = "Grifo", es = "Grueso", fr = "Trait gras", it = "Riga forte" },
    double = { en = "Parallel", pt = "Paralelas", es = "Paralelas", fr = "Parallèles", it = "Parallele" },
    wavy = { en = "Wavy", pt = "Ondulado", es = "Ondulado", fr = "Ondulé", it = "Ondulato" },
    zigzag = { en = "Zigzag", pt = "Ziguezague", es = "Zigzag", fr = "Zigzag", it = "Zigzag" },
    dashed = { en = "Dashed", pt = "Tracejado", es = "Guiones", fr = "Tirets", it = "Tratteggio" },
    dotted = { en = "Dotted", pt = "Pontilhado", es = "Punteado", fr = "Pointillé", it = "Puntinato" },
    strike = { en = "Strikeout", pt = "Riscado", es = "Tachado", fr = "Barré", it = "Barrato" },
    outline = { en = "Outline", pt = "Contorno", es = "Contorno", fr = "Contour", it = "Contorno" },
    frame = { en = "Frame", pt = "Moldura", es = "Marco", fr = "Cadre", it = "Cornice" },
    stripes = { en = "Stripes", pt = "Listras", es = "Rayas", fr = "Rayures", it = "Strisce" },
    stripes2 = { en = "Veil", pt = "Véu", es = "Velo", fr = "Voile", it = "Velo" },
    dots = { en = "Dots", pt = "Pontinhos", es = "Puntos", fr = "Points", it = "Puntini" },
    waves = { en = "Waves", pt = "Ondas", es = "Ondas", fr = "Vagues", it = "Onde" },
    diagonal = { en = "Diagonal", pt = "Diagonal", es = "Diagonal", fr = "Diagonale", it = "Diagonale" },
    grid = { en = "Grid", pt = "Grade", es = "Cuadrícula", fr = "Grille", it = "Griglia" },
    crosshatch = { en = "Crosshatch", pt = "Trama", es = "Trama", fr = "Trame", it = "Trama" },
    invert = { en = "Invert", pt = "Invertido", es = "Invertido", fr = "Inversé", it = "Invertito" },
    none = { en = "None", pt = "Nenhum", es = "Ninguna", fr = "Aucun", it = "Nessuna" },
}

--- O nome da cor como aparece agora: function(key) -> texto. Quem põe é konnotation/themes.
Preset.colorName = nil

-- Só vale o par completo, inglês e português: um nome mudado pela pessoa fica num idioma só (Model.setText).
-- Os outros idiomas podem faltar (presets feitos antes deles) ou ser outros (feitos na página, ou gravados antes de
-- uma tradução ser corrigida): cada um responde por si e não muda o que aparece nos demais.
local function same_pair(a, b) return a.en == b.en and a.pt == b.pt end

local mask_by_en, color_by_en = {}, {}
for _mask, name in pairs(Preset.MASK_NAMES) do mask_by_en[name.en] = name end
for _i, c in ipairs(Palette.slots) do color_by_en[c.name.en] = c end
local OLD_HIGHLIGHT = { en = "Highlight", pt = "Marca-texto" } -- o nome até a 0.9

--- O nome da categoria segundo o disfarce, se ela ainda tem um nome de disfarce; senão, o nome que ela tem.
function Preset.mirrorName(name, mask)
    local known = mask_by_en[name.en]
    if not (known and same_pair(name, known)) and not same_pair(name, OLD_HIGHLIGHT) then return name end
    local new = {}
    for lang, v in pairs(Preset.MASK_NAMES[mask]) do
        local own = known and same_pair(name, known) and name[lang] ~= known[lang] and name[lang]
        new[lang] = own or v
    end
    return new
end

--- A cor que este rótulo espelha (a chave dela), se ele ainda tem o nome de fábrica de uma cor.
-- lang: o idioma em que vai aparecer; nele, um nome diferente do de fábrica fica como está.
function Preset.mirroredColor(label, lang)
    local c = type(label) == "table" and color_by_en[label.en]
    if not (c and same_pair(label, c.name)) then return end
    if lang and label[lang] and label[lang] ~= c.name[lang] then return end
    return c.key
end

--- Texto num idioma, com o inglês de reserva e, por fim, qualquer idioma que exista.
-- Um rótulo com o nome de fábrica da cor sai com o nome dela no tema em uso.
function Preset.text(t, lang)
    if type(t) ~= "table" then return t end
    local key = Preset.colorName and Preset.mirroredColor(t, lang)
    local shown = key and Preset.colorName(key, lang)
    if shown then return shown end
    if lang and t[lang] then return t[lang] end
    if t.en then return t.en end
    for _k, v in pairs(t) do return v end
end

-- Confere um campo de texto por idioma: { en = "...", pt = "..." }.
local function localized(v, where, required)
    if v == nil then
        if required then return nil, where .. ": faltando" end
        return {}
    end
    if type(v) == "string" then v = { en = v } end
    if type(v) ~= "table" then return nil, where .. ": deveria ser texto" end
    local out, any = {}, false
    for lang, s in pairs(v) do
        if type(lang) ~= "string" or not lang:match("^%a%a$") then
            return nil, where .. ": idioma inválido (" .. tostring(lang) .. ")"
        end
        if type(s) ~= "string" then return nil, where .. "." .. lang .. ": deveria ser texto" end
        if #s > MAX_TEXT then return nil, where .. "." .. lang .. ": texto longo demais" end
        if s ~= "" then out[lang:lower()] = s; any = true end
    end
    if required and not any then return nil, where .. ": vazio" end
    return out
end

local function check_margin(m, where)
    if m == nil then return { kind = "none" } end
    if type(m) ~= "table" then return nil, where .. ": deveria ser um objeto" end
    if m.kind == "none" or m.kind == nil then return { kind = "none" } end
    if m.kind == "icon" then
        if not Preset.validIcon(m.icon) then
            return nil, where .. ": ícone desconhecido (" .. tostring(m.icon) .. ")"
        end
        return { kind = "icon", icon = m.icon, color = (m.color == "label") and "label" or nil }
    end
    if m.kind == "tag" then
        if type(m.text) ~= "string" or m.text == "" or utf8_len(m.text) > 3 then
            return nil, where .. ": a etiqueta precisa ter de 1 a 3 caracteres"
        end
        return { kind = "tag", text = m.text, color = (m.color == "label") and "label" or nil }
    end
    return nil, where .. ": tipo de símbolo desconhecido (" .. tostring(m.kind) .. ")"
end

local function check_type(t, i)
    local where = "types[" .. i .. "]"
    if type(t) ~= "table" then return nil, where .. ": deveria ser um objeto" end
    local slot = t.slot
    if type(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > 4 then
        return nil, where .. ".slot: deveria ser 1, 2, 3 ou 4"
    end
    local out = { slot = slot, drawer = Preset.DRAWERS[slot], enabled = t.enabled ~= false }
    -- Posição da aba no painel (1 = primeira). Sem "tab", vale a ordem do estilo guardado.
    local tab = t.tab == nil and slot or t.tab
    if type(tab) ~= "number" or tab ~= math.floor(tab) or tab < 1 or tab > 4 then
        return nil, where .. ".tab: deveria ser 1, 2, 3 ou 4"
    end
    out.tab = tab
    local err
    out.name, err = localized(t.name, where .. ".name", true); if err then return nil, err end
    out.explanation, err = localized(t.explanation, where .. ".explanation"); if err then return nil, err end
    local mask = t.mask or Preset.NATIVE_MASK[slot]
    if type(mask) ~= "string" or not Preset.MASKS[mask] then
        return nil, where .. ".mask: disfarce desconhecido (" .. tostring(mask) .. ")"
    end
    out.mask = mask
    out.name = Preset.mirrorName(out.name, mask)
    out.margin, err = check_margin(t.margin, where .. ".margin"); if err then return nil, err end

    -- hidden: os rótulos fora do painel ("enabled": false), guardados com o texto para voltarem iguais.
    out.labels, out.hidden, out.label_by_id = {}, {}, {}
    local seen = {}
    local labels = t.labels or {}
    if type(labels) ~= "table" then return nil, where .. ".labels: deveria ser uma lista" end
    if #labels > MAX_LABELS then return nil, where .. ".labels: no máximo " .. MAX_LABELS end
    for j, l in ipairs(labels) do
        local lw = where .. ".labels[" .. j .. "]"
        if type(l) ~= "table" then return nil, lw .. ": deveria ser um objeto" end
        local slot_info = Palette.byKey(l.color)
        if not slot_info then return nil, lw .. ".color: cor desconhecida (" .. tostring(l.color) .. ")" end
        if seen[slot_info.id] then return nil, lw .. ".color: cor repetida (" .. l.color .. ")" end
        local lab = { key = slot_info.key, id = slot_info.id, order = slot_info.index }
        lab.label, err = localized(l.label, lw .. ".label", true); if err then return nil, err end
        lab.support, err = localized(l.support, lw .. ".support"); if err then return nil, err end
        seen[lab.id] = true
        if l.enabled == false then
            out.hidden[#out.hidden + 1] = lab
        else
            out.labels[#out.labels + 1] = lab
            out.label_by_id[lab.id] = lab
        end
    end
    for alias, id in pairs(Palette.ALIAS) do out.label_by_id[alias] = out.label_by_id[id] end
    -- Sempre na ordem das 10 cores, não importa a ordem do arquivo.
    local function by_order(a, b) return a.order < b.order end
    table.sort(out.labels, by_order)
    table.sort(out.hidden, by_order)
    return out
end

--- Confere uma tabela decodificada do JSON e devolve o preset pronto para uso.
-- @treturn table|nil preset
-- @treturn string|nil motivo, se recusado
function Preset.normalize(data)
    if type(data) ~= "table" then return nil, "o arquivo não é um objeto JSON" end
    if data.format ~= Preset.FORMAT then
        return nil, "formato " .. tostring(data.format) .. " não suportado (esperado " .. Preset.FORMAT .. ")"
    end
    if type(data.id) ~= "string" or not data.id:match("^[%w][%w%-_]*$") or #data.id > 64 then
        return nil, "id inválido (use letras, números, - e _)"
    end
    if data.id == "legacy" then return nil, "o id \"legacy\" é reservado" end
    local p = { id = data.id, types = {} }
    local err
    p.name, err = localized(data.name, "name", true); if err then return nil, err end
    p.description, err = localized(data.description, "description"); if err then return nil, err end
    -- Autoria: apelido de quem criou (author) e de quem adaptou depois (feat).
    if data.author ~= nil then
        if type(data.author) ~= "string" then return nil, "author: precisa ser um texto (apelido)" end
        local a = data.author:match("^%s*(.-)%s*$")
        if utf8_len(a) > Preset.MAX_AUTHOR then return nil, "author: no máximo " .. Preset.MAX_AUTHOR .. " letras" end
        if a ~= "" then p.author = a end
    end
    if data.feat ~= nil then
        local list = type(data.feat) == "string" and { data.feat } or data.feat
        if type(list) ~= "table" then return nil, "feat: precisa ser uma lista de apelidos" end
        p.feat = {}
        for i, f in ipairs(list) do
            if type(f) ~= "string" then return nil, "feat[" .. i .. "]: precisa ser um texto" end
            f = f:match("^%s*(.-)%s*$")
            if utf8_len(f) > Preset.MAX_AUTHOR then return nil, "feat[" .. i .. "]: no máximo " .. Preset.MAX_AUTHOR .. " letras" end
            if f ~= "" then p.feat[#p.feat + 1] = f end
        end
        if #p.feat == 0 then p.feat = nil end
    end
    if data.icon ~= nil then
        if type(data.icon) ~= "string" or not (Preset.ICONS[data.icon] or Preset.PRESET_ICONS[data.icon]) then
            return nil, "icon: ícone desconhecido (" .. tostring(data.icon) .. ")"
        end
        p.icon = data.icon
    end
    if type(data.types) ~= "table" or #data.types == 0 then return nil, "types: precisa ter pelo menos 1 tipo" end
    if #data.types > 4 then return nil, "types: no máximo 4 tipos" end
    for i, t in ipairs(data.types) do
        local nt
        nt, err = check_type(t, i)
        if not nt then return nil, err end
        if p.types[nt.slot] then return nil, "types[" .. i .. "].slot: posição " .. nt.slot .. " repetida" end
        for _s, other in pairs(p.types) do
            if other.tab == nt.tab then return nil, "types[" .. i .. "].tab: aba " .. nt.tab .. " repetida" end
        end
        p.types[nt.slot] = nt
    end
    return p
end

--- Autoria pronta para mostrar: "dd-bug feat. fulana, ciclano" (nil se o preset não tem).
-- Adaptado de um preset sem autor: "unknown feat. fulana".
function Preset.credit(p)
    if not p.feat or #p.feat == 0 then return p.author end
    return (p.author or "unknown") .. " feat. " .. table.concat(p.feat, ", ")
end

--- Tipos ligados, na ordem das abas do painel.
function Preset.enabledTypes(p)
    local out = {}
    for slot = 1, 4 do
        local t = p.types[slot]
        if t and t.enabled then out[#out + 1] = t end
    end
    table.sort(out, function(a, b) return (a.tab or a.slot) < (b.tab or b.slot) end)
    return out
end

--- Tipo e rótulo de um destaque guardado (estilo + cor do KOReader).
-- O rótulo pode ser nil (cor sem rótulo neste tipo); o tipo é nil se a posição não existir.
--- Dá ao texto de fábrica intacto (inglês e português) os idiomas que surgiram depois que o preset foi gravado.
-- Só acrescenta. O que a pessoa muda no plugin fica num idioma só (Model.setText) e aparece em todos. Um texto em
-- vários idiomas, diferente do original, foi escrito na página ou é de antes de uma correção: não dá para saber
-- qual dos dois, então fica como está, e cada idioma mostra o seu.
local function fill_languages(t, base)
    if type(t) ~= "table" or type(base) ~= "table" then return end
    if not (base.en and base.pt and t.en == base.en and t.pt == base.pt) then return end
    for lang, s in pairs(base) do t[lang] = t[lang] or s end
end

--- Aplica fill_languages no preset todo. base: o preset original (nil = feito a partir do branco).
function Preset.addLanguages(p, base)
    if base then fill_languages(p.name, base.name); fill_languages(p.description, base.description) end
    for slot, t in pairs(p.types) do
        local bt = base and base.types[slot]
        if base then
            if bt then fill_languages(t.name, bt.name); fill_languages(t.explanation, bt.explanation) end
        else
            fill_languages(t.name, Preset.MASK_NAMES[t.mask])
        end
        local all, in_base = {}, {}
        for _i, list in ipairs({ t.labels, t.hidden or {} }) do for _j, l in ipairs(list) do all[#all + 1] = l end end
        for _i, list in ipairs(bt and { bt.labels, bt.hidden or {} } or {}) do for _j, l in ipairs(list) do in_base[l.id] = l end end
        for _i, l in ipairs(all) do
            local bl = in_base[l.id]
            if bl then
                for _j, f in ipairs({ "label", "support" }) do fill_languages(l[f], bl[f]) end
            elseif not base then
                fill_languages(l.label, Palette.byId(l.id).name)
            end
        end
    end
    return p
end

--- A palavra guardada com o significado (veja meaning.lua): categoria, cor e disfarce só dela.
-- Vale em qualquer preset e não aparece no painel, nos presets nem na lista de disfarces.
-- No livro ela é um sublinhado com uma destas cores: a cor diz de qual dicionário veio.
Preset.WORDS = {
    kn_word = { id = "kn_word", label = { pt = "KOReader", en = "KOReader" } },
    kn_word_fd = { id = "kn_word_fd", label = { pt = "FloatDict", en = "FloatDict" } },
}
Preset.WORD = { word = true, enabled = true, slot = 2, drawer = "underscore", mask = "word", margin = { kind = "none" },
    name = { en = "Meaning", pt = "Significado", es = "Significado", fr = "Sens", it = "Significato" }, labels = {}, label_by_id = Preset.WORDS }

function Preset.isWord(color) return type(color) == "string" and Preset.WORDS[color] ~= nil end

function Preset.resolve(p, drawer, color)
    if drawer == Preset.WORD.drawer and Preset.isWord(color) then return Preset.WORD, Preset.WORDS[color] end
    local slot = Preset.SLOT_OF_DRAWER[drawer]
    local t = slot and p.types[slot]
    if not t then return nil, nil end
    return t, color and t.label_by_id[color] or nil
end

--- Transforma o preset de volta numa tabela pronta para virar JSON (para "Salvar como meu preset").
function Preset.serialize(p)
    local out = { format = Preset.FORMAT, id = p.id, name = p.name, description = p.description,
        author = p.author, feat = p.feat, icon = p.icon, types = {} }
    for slot = 1, 4 do
        local t = p.types[slot]
        if t then
            local labels = {}
            for _i, l in ipairs(t.labels) do
                labels[#labels + 1] = { color = l.key, label = l.label, support = l.support }
            end
            for _i, l in ipairs(t.hidden or {}) do
                labels[#labels + 1] = { color = l.key, label = l.label, support = l.support, enabled = false }
            end
            table.sort(labels, function(a, b) return Palette.byKey(a.color).index < Palette.byKey(b.color).index end)
            out.types[#out.types + 1] = { slot = slot, tab = t.tab, enabled = t.enabled, name = t.name,
                explanation = t.explanation, mask = t.mask,
                margin = t.margin, labels = labels }
        end
    end
    return out
end

return Preset
