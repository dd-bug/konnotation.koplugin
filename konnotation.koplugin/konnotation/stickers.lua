--[[--
Pacotes de figurinhas: uma pasta com imagens já é um pacote. O nome da pasta é o nome do pacote
e o nome de cada imagem é o nome da figurinha. O pack.json é opcional.

  - Pacotes da pessoa:            koreader/konnotation/figurinhas/<pacote>/*.png
  - Pacotes que vêm com o plugin: <plugin>/figurinhas/<pacote>/*.png

As regras completas estão em docs/guia-para-criar-figurinhas.md.
Aqui só se lê (e se abre .zip); nenhuma imagem da pessoa é mudada nem apagada. O .zip sai da pasta
depois de aberto, mas só se tudo o que havia nele foi para os pacotes.

Sticker packs: a folder with images is a pack; pack.json is optional.
--]]

local Stickers = {
    FORMAT = 1,
    LOOSE = "minhas",          -- pacote das imagens soltas direto em figurinhas/
    MAX_BYTES = 2 * 1024 * 1024,
    MAX_IMAGES = 200,
    MAX_NAME = 80,
    MAX_AUTHOR = 40,
    KEY_MINE = "konnotation_sticker_mine",         -- pacotes com a autoria escrita neste aparelho
    RECENT_MAX = 5,            -- uma fileira da janela
    TOP_MAX = 15,              -- as outras três
    MIN_SIZE = 0.5, MAX_SIZE = 6, STEP = 0.25, -- em linhas de texto
    TURN = 15,                 -- graus de cada toque em Girar
    KEY_USAGE = "konnotation_sticker_usage",
    KEY_LAST = "konnotation_sticker_last_pack",
    KEY_HIDDEN = "konnotation_sticker_hidden",
    KEY_ZIPS = "konnotation_sticker_zips",
}

local EXT = { png = true, webp = true, svg = true, jpg = true, jpeg = true }

-- Nomes ---------------------------------------------------------------------------------

local FOLD = {}
for base, list in pairs({
    a = "áàâãäåāÁÀÂÃÄÅĀ", c = "çćčÇĆČ", e = "éèêëēęÉÈÊËĒĘ", i = "íìîïīÍÌÎÏĪ", n = "ñńÑŃ",
    o = "óòôõöøōÓÒÔÕÖØŌ", u = "úùûüūÚÙÛÜŪ", y = "ýÿÝ", s = "śšŚŠ", z = "źżžŹŻŽ", l = "łŁ",
}) do
    for ch in list:gmatch("[\194-\244][\128-\191]*") do FOLD[ch] = base end
end

--- Nome para comparar: sem acento, em minúsculas, e com espaço, hífen e sublinhado iguais.
function Stickers.norm(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("[\194-\244][\128-\191]*", function(ch)
        -- Acento separado da letra (nomes de arquivo vindos do Mac).
        if ch:match("^\204[\128-\191]$") or ch:match("^\205[\128-\175]$") then return "" end
        return FOLD[ch] or ch
    end)
    s = s:lower():gsub("[%s%-_]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
    return s
end

--- Nome de arquivo ou pasta como aparece na tela.
function Stickers.pretty(s)
    return (s:gsub("[%-_]+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

--- O nome serve para o token da nota?
function Stickers.validName(s)
    return type(s) == "string" and s ~= "" and not s:find("[%[%]/\\\n\r]") and s ~= "." and s ~= ".."
        and Stickers.norm(s) ~= ""
end

--- Arquivo a ignorar sem avisar: ocultos e restos de computador.
function Stickers.isJunk(name)
    return name:sub(1, 1) == "." or name == "__MACOSX" or name:lower() == "thumbs.db"
        or name:lower() == "desktop.ini"
end

--- "feliz.png" → "feliz", "png" (nil se não for uma imagem aceita).
function Stickers.imageName(file)
    local name, ext = file:match("^(.+)%.([^%.]+)$")
    if not name or not EXT[ext:lower()] then return nil end
    return name, ext:lower()
end

-- pack.json -----------------------------------------------------------------------------

local function utf8_len(s) return select(2, s:gsub("[^\128-\191]", "")) end

local function localized(v, where)
    if type(v) == "string" then v = { en = v } end
    if type(v) ~= "table" then return nil, where .. ": deveria ser texto" end
    local out
    for lang, s in pairs(v) do
        if type(lang) ~= "string" or not lang:match("^%a%a$") then return nil, where .. ": idioma inválido" end
        if type(s) ~= "string" then return nil, where .. "." .. lang .. ": deveria ser texto" end
        if utf8_len(s) > Stickers.MAX_NAME then return nil, where .. "." .. lang .. ": texto longo demais" end
        if s:match("%S") then out = out or {}; out[lang:lower()] = s end
    end
    return out or {}
end

local function nick(v, where)
    if type(v) ~= "string" then return nil, where .. ": precisa ser um texto (apelido)" end
    v = v:match("^%s*(.-)%s*$")
    if utf8_len(v) > Stickers.MAX_AUTHOR then return nil, where .. ": no máximo " .. Stickers.MAX_AUTHOR .. " letras" end
    return v
end

--- Confere os dados do pack.json. Devolve os dados limpos, ou nil e o erro.
function Stickers.checkInfo(data)
    if type(data) ~= "table" then return nil, "não é um pack.json" end
    local out, err = { labels = {}, order = {} }, nil
    if data.format ~= nil and data.format ~= Stickers.FORMAT then return nil, "format: só a versão 1 é aceita" end
    if data.name ~= nil then
        out.name, err = localized(data.name, "name")
        if not out.name then return nil, err end
    end
    if data.author ~= nil then
        out.author, err = nick(data.author, "author")
        if not out.author then return nil, err end
        if out.author == "" then out.author = nil end
    end
    if data.feat ~= nil then
        local list = type(data.feat) == "string" and { data.feat } or data.feat
        if type(list) ~= "table" then return nil, "feat: precisa ser uma lista de apelidos" end
        for i, f in ipairs(list) do
            local n
            n, err = nick(f, "feat[" .. i .. "]")
            if not n then return nil, err end
            if n ~= "" then out.feat = out.feat or {}; out.feat[#out.feat + 1] = n end
        end
    end
    for _i, k in ipairs({ "license", "link", "cover" }) do
        if data[k] ~= nil then
            if type(data[k]) ~= "string" or #data[k] > 300 then return nil, k .. ": deveria ser um texto curto" end
            if data[k]:match("%S") then out[k] = data[k] end
        end
    end
    if data.order ~= nil then
        if type(data.order) ~= "table" then return nil, "order: precisa ser uma lista de nomes" end
        for i, n in ipairs(data.order) do
            if type(n) ~= "string" then return nil, "order[" .. i .. "]: deveria ser texto" end
            out.order[#out.order + 1] = Stickers.norm(n)
        end
    end
    if data.labels ~= nil then
        if type(data.labels) ~= "table" then return nil, "labels: formato inválido" end
        for n, v in pairs(data.labels) do
            if type(n) ~= "string" then return nil, "labels: formato inválido" end
            local t
            t, err = localized(v, "labels." .. n)
            if not t then return nil, err end
            out.labels[Stickers.norm(n)] = t
        end
    end
    return out
end

--- Texto no idioma da pessoa; se faltar, inglês; se não houver, o primeiro em ordem alfabética.
function Stickers.text(t, lang)
    if type(t) ~= "table" then return nil end
    if t[lang] then return t[lang] end
    if t.en then return t.en end
    local first
    for k in pairs(t) do if not first or k < first then first = k end end
    return first and t[first]
end

--- Nome do pacote na tela.
function Stickers.packName(pack, lang)
    return Stickers.text(pack.info.name, lang) or Stickers.pretty(pack.id)
end

--- Nome da figurinha na tela.
function Stickers.itemName(pack, item, lang)
    return Stickers.text(pack.info.labels[item.key], lang) or Stickers.pretty(item.name)
end

--- "fulana feat. ciclano" (nil sem autoria).
function Stickers.credit(pack)
    local i = pack.info
    if not i.feat then return i.author end
    return (i.author or "unknown") .. " feat. " .. table.concat(i.feat, ", ")
end

--- Grava autoria, licença e link no pack.json do pacote; o resto do arquivo continua igual.
-- values = { author, license, link }: texto vazio apaga o campo. Devolve true, ou nil e o erro.
function Stickers.saveCredit(dir, values, codec)
    local path, data = dir .. "/pack.json", { format = Stickers.FORMAT }
    local f = io.open(path, "rb")
    if f then
        local text = (f:read("*a") or ""):gsub("^\239\187\191", "")
        f:close()
        local ok, old = pcall(codec.decode, text)
        if not ok then return nil, "não é um JSON válido" end
        local good, err = Stickers.checkInfo(old)
        if not good then return nil, err end
        data = old
    end
    for _i, k in ipairs({ "author", "license", "link" }) do
        local v = (values[k] or ""):match("^%s*(.-)%s*$")
        data[k] = v ~= "" and v or nil
    end
    local good, err = Stickers.checkInfo(data)
    if not good then return nil, err end
    local ok, text = pcall(codec.encode, data)
    if not ok then return nil, tostring(text) end
    -- Primeiro num arquivo ao lado: se algo falhar no meio, o de antes continua inteiro.
    local out = io.open(path .. ".novo", "wb")
    if not out then return nil, path end
    local wrote = out:write(text)
    out:close()
    if not wrote or not os.rename(path .. ".novo", path) then
        os.remove(path .. ".novo")
        return nil, path
    end
    return true
end

-- Montar um pacote ------------------------------------------------------------------------

--- Monta o pacote a partir da lista de arquivos ({ file, size, path }) e dos dados do pack.json.
-- warn(código, nome) recebe o que ficou de fora.
function Stickers.build(id, files, info, warn)
    warn = warn or function() end
    local pack = { id = id, key = Stickers.norm(id), info = info or { labels = {}, order = {} }, items = {}, by_key = {} }
    local list = {}
    for _i, f in ipairs(files) do
        local name = Stickers.imageName(f.file)
        if name then
            if not Stickers.validName(name) then warn("name", f.file)
            elseif f.size and f.size > Stickers.MAX_BYTES then warn("big", f.file)
            else list[#list + 1] = { name = name, key = Stickers.norm(name), path = f.path, size = f.size, mtime = f.mtime, file = f.file } end
        end
    end
    table.sort(list, function(a, b)
        if a.key ~= b.key then return a.key < b.key end
        return a.file < b.file
    end)
    for _i, it in ipairs(list) do
        if not pack.by_key[it.key] then -- nomes iguais: vale o primeiro
            if #pack.items >= Stickers.MAX_IMAGES then warn("many", id) break end
            pack.items[#pack.items + 1] = it
            pack.by_key[it.key] = it
        end
    end
    local pos = {}
    for i, k in ipairs(pack.info.order) do pos[k] = pos[k] or i end
    local far = #pack.info.order + 1
    for i, it in ipairs(pack.items) do it.alpha = i end
    table.sort(pack.items, function(a, b)
        local pa, pb = pos[a.key] or far, pos[b.key] or far
        if pa ~= pb then return pa < pb end
        return a.alpha < b.alpha
    end)
    pack.cover = pack.info.cover and pack.by_key[Stickers.norm(pack.info.cover)] or pack.items[1]
    return pack
end

--- Tira uma figurinha que não abriu.
function Stickers.drop(pack, item)
    for i, it in ipairs(pack.items) do
        if it == item then table.remove(pack.items, i) break end
    end
    if pack.by_key[item.key] == item then pack.by_key[item.key] = nil end
    if pack.cover == item then pack.cover = pack.items[1] end
end

-- Ler as pastas ---------------------------------------------------------------------------

local function read_info(dir, warn)
    local path = dir .. "/pack.json"
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    text = text:gsub("^\239\187\191", "") -- marca que alguns editores põem no começo
    local json = require("json")
    local ok, data = pcall(json.decode, text)
    local info, err
    if ok then info, err = Stickers.checkInfo(data) else err = "não é um JSON válido" end
    if not info then warn("json", dir:match("([^/]+)$") .. "/pack.json", err) end
    return info
end

local function list_images(lfs, dir)
    local files = {}
    local ok, iter, obj = pcall(lfs.dir, dir)
    if not ok then return files end
    for f in iter, obj do
        if not Stickers.isJunk(f) and Stickers.imageName(f) then
            local a = lfs.attributes(dir .. "/" .. f)
            if a and a.mode == "file" then
                files[#files + 1] = { file = f, size = a.size, mtime = a.modification, path = dir .. "/" .. f }
            end
        end
    end
    return files
end

--- Lê todos os pacotes: os da pessoa (em ordem alfabética), depois os do plugin.
-- Com o mesmo nome, vale o da pessoa. Devolve a lista e os avisos ({ code, name, detail }).
function Stickers.scan(user_dir, plugin_dir)
    local lfs = require("libs/libkoreader-lfs")
    local packs, seen, warnings = {}, {}, {}
    local function warn(code, name, detail) warnings[#warnings + 1] = { code = code, name = name, detail = detail } end
    local function read_root(root, builtin)
        if not root or lfs.attributes(root, "mode") ~= "directory" then return end
        local dirs = {}
        for d in lfs.dir(root) do
            if d ~= "." and d ~= ".." and not Stickers.isJunk(d) and lfs.attributes(root .. "/" .. d, "mode") == "directory" then
                dirs[#dirs + 1] = d
            end
        end
        table.sort(dirs, function(a, b)
            local na, nb = Stickers.norm(a), Stickers.norm(b)
            if na ~= nb then return na < nb end
            return a < b
        end)
        local loose = not builtin and list_images(lfs, root) or {}
        local function add(id, files, info, dir)
            local pack = Stickers.build(id, files, info, warn)
            if seen[pack.key] then return end
            pack.builtin, pack.dir = builtin, dir
            if #pack.items > 0 then
                seen[pack.key] = true
                packs[#packs + 1] = pack
            end
        end
        for _i, d in ipairs(dirs) do
            if not Stickers.validName(d) then
                warn("name", d)
            else
                local files = list_images(lfs, root .. "/" .. d)
                if Stickers.norm(d) == Stickers.LOOSE then -- junta com as imagens soltas
                    for _j, f in ipairs(loose) do files[#files + 1] = f end
                    loose = {}
                end
                if #files > 0 then add(d, files, read_info(root .. "/" .. d, warn), root .. "/" .. d) end
            end
        end
        if #loose > 0 then add(Stickers.LOOSE, loose) end
    end
    read_root(user_dir, false)
    read_root(plugin_dir, true)
    return packs, warnings
end

--- Pacotes que aparecem na escolha (sem os escondidos).
function Stickers.visible(packs, hidden)
    local out = {}
    for _i, p in ipairs(packs) do
        if not (type(hidden) == "table" and hidden[p.key]) then out[#out + 1] = p end
    end
    return out
end

--- Procura "pacote", "nome". Sem pacote, só vale se houver uma única imagem com esse nome.
function Stickers.find(packs, pack_name, name)
    local key = Stickers.norm(name)
    if pack_name then
        local pk = Stickers.norm(pack_name)
        for _i, p in ipairs(packs) do
            if p.key == pk then return p.by_key[key] and p or nil, p.by_key[key] end
        end
        return nil
    end
    local fp, fi
    for _i, p in ipairs(packs) do
        if p.by_key[key] then
            if fi then return nil end
            fp, fi = p, p.by_key[key]
        end
    end
    return fp, fi
end

--- Nome completo, como vai na nota: "reactions/crying".
function Stickers.ref(pack, item) return pack.id .. "/" .. item.name end

--- Conta um uso. usage = { n = { [nome] = vezes }, t = { [nome] = quando }, recent = {...}, clock }.
function Stickers.countUse(usage, ref)
    usage = type(usage) == "table" and usage or {}
    usage.n, usage.t = usage.n or {}, usage.t or {}
    usage.clock = (usage.clock or 0) + 1
    usage.n[ref] = (usage.n[ref] or 0) + 1
    usage.t[ref] = usage.clock
    local recent = { ref }
    for _i, r in ipairs(usage.recent or {}) do
        if r ~= ref and #recent < 2 * Stickers.RECENT_MAX then recent[#recent + 1] = r end
    end
    usage.recent = recent
    return usage
end

--- Recentes e Mais usados: duas listas de { pack, item }, só com as que ainda existem.
-- Mais usados: mais vezes na frente (empate, a usada por último), sem repetir as Recentes.
function Stickers.favorites(packs, usage)
    usage = type(usage) == "table" and usage or {}
    local n, t = usage.n or {}, usage.t or {}
    local seen, recent, top = {}, {}, {}
    local function add(list, ref, limit)
        if #list >= limit then return end
        local pn, name = tostring(ref):match("^([^/]+)/(.+)$")
        if not pn then return end
        local p, it = Stickers.find(packs, pn, name)
        if it and not seen[it] then
            seen[it] = true
            list[#list + 1] = { pack = p, item = it }
        end
    end
    for _i, ref in ipairs(usage.recent or {}) do add(recent, ref, Stickers.RECENT_MAX) end
    local used = {}
    for ref in pairs(n) do used[#used + 1] = ref end
    table.sort(used, function(a, b)
        if n[a] ~= n[b] then return n[a] > n[b] end
        return (t[a] or 0) > (t[b] or 0)
    end)
    for _i, ref in ipairs(used) do add(top, ref, Stickers.TOP_MAX) end
    return recent, top
end

-- Token na nota ---------------------------------------------------------------------------

local WORDS = { figurinha = true, sticker = true }

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

--- Procura o primeiro token. Devolve onde começa, onde termina, o pacote (ou nil) e o nome.
function Stickers.parse(note)
    if type(note) ~= "string" then return nil end
    local from = 1
    while true do
        local a, b, word, ref = note:find("%[%s*(%a+)%s*:%s*([^%[%]\n]+)%]", from)
        if not a then return nil end
        if WORDS[word:lower()] then
            local pack, name = ref:match("^([^/]+)/(.+)$")
            pack, name = pack and trim(pack), trim(name or ref)
            if name ~= "" then return a, b, pack, name end
        end
        from = b + 1
    end
end

function Stickers.token(ref, lang)
    return "[" .. (lang == "pt" and "figurinha" or "sticker") .. ": " .. ref .. "]"
end

--- A nota com esta figurinha: troca a que já existe, ou põe na última linha.
function Stickers.withToken(note, token)
    note = note or ""
    local a, b = Stickers.parse(note)
    if a then return note:sub(1, a - 1) .. token .. note:sub(b + 1) end
    note = note:gsub("%s+$", "")
    return note == "" and token or (note .. "\n" .. token)
end

--- A nota sem a figurinha (o texto continua igual). nil se não sobrar nada.
function Stickers.withoutToken(note)
    local a, b = Stickers.parse(note)
    if not a then return note end
    local before, after = note:sub(1, a - 1), note:sub(b + 1)
    -- O token sozinho numa linha: a linha sai junto.
    if (before == "" or before:match("\n[ \t]*$")) and after:match("^[ \t]*\n") then
        after = after:gsub("^[ \t]*\n", "", 1)
    elseif after:match("^%s*$") then
        before, after = before:gsub("%s+$", ""), ""
    end
    local out = before .. after
    return out:match("%S") and out or nil
end

-- Tamanho e lugar -------------------------------------------------------------------------

--- Um passo de − ou +, de ¼ em ¼ de linha.
function Stickers.step(size, dir)
    local v = math.floor(size / Stickers.STEP + 0.5) * Stickers.STEP + dir * Stickers.STEP
    return math.max(Stickers.MIN_SIZE, math.min(Stickers.MAX_SIZE, v))
end

--- Quanto dois retângulos se cobrem (área).
function Stickers.overlap(a, b)
    local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
    local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
    return (w > 0 and h > 0) and w * h or 0
end

local function covered(r, list, pad)
    local total = 0
    for _i, b in ipairs(list) do
        total = total + Stickers.overlap(r, { x = b.x - pad, y = b.y - pad, w = b.w + 2 * pad, h = b.h + 2 * pad })
    end
    return total
end

--- Onde pôr o balãozinho (w × h): o mais perto possível da figurinha, sem cobrir ela
-- e, acima de tudo, sem cobrir o trecho dono dela. `keep` = lugar atual, se ainda servir.
function Stickers.placeBubble(w, h, sticker, excerpt, sw, sh, pad, keep)
    local function cost(x, y)
        local r = { x = x, y = y, w = w, h = h }
        return covered(r, excerpt, pad) * 1e6 + covered(r, { sticker }, pad) * 1e3
    end
    if keep and cost(keep.x, keep.y) == 0 then return keep.x, keep.y end
    local cx, cy = sticker.x + sticker.w / 2, sticker.y + sticker.h / 2
    local best, bx, by
    local xs = { cx - w / 2, sticker.x + sticker.w + pad + 1, sticker.x - w - pad - 1, pad, sw - w - pad }
    local ys = { sticker.y + sticker.h + pad + 1, sticker.y - h - pad - 1, cy - h / 2 }
    for _i, b in ipairs(excerpt) do
        ys[#ys + 1] = b.y + b.h + pad + 1
        ys[#ys + 1] = b.y - h - pad - 1
    end
    for y = pad, sh - h - pad, math.max(4, math.floor(h / 6)) do ys[#ys + 1] = y end
    for _i, y in ipairs(ys) do
        for _j, x in ipairs(xs) do
            local px = math.floor(math.max(pad, math.min(sw - w - pad, x)))
            local py = math.floor(math.max(pad, math.min(sh - h - pad, y)))
            -- Longe da figurinha custa pouco; em caso de empate, embaixo dela.
            local dx = math.max(0, math.abs(px + w / 2 - cx) - (w + sticker.w) / 2)
            local dy = math.max(0, math.abs(py + h / 2 - cy) - (h + sticker.h) / 2)
            local c = cost(px, py) + dx + dy + math.abs(px + w / 2 - cx) / 100 + (py < cy and 1 or 0)
            if not best or c < best then best, bx, by = c, px, py end
        end
    end
    return bx, by
end

--- O espaço que a figurinha pode vir a ocupar (até G, ou uma linha a mais, em qualquer giro).
function Stickers.reserve(r, size, line)
    local side = math.max(r.w, r.h, 1.3 * math.max(3, size + 1) * line)
    return { x = r.x + r.w / 2 - side / 2, y = r.y + r.h / 2 - side / 2, w = side, h = side }
end

--- Alturas em que o cartão do modo de colar não cobre o trecho: alto, baixo, e coladas ao trecho.
-- Se nada servir (o trecho ocupa a página), fica a que cobre menos.
function Stickers.cardSpots(x, w, h, excerpt, sh, pad)
    local list = { pad, sh - h - pad }
    for _i, b in ipairs(excerpt) do
        list[#list + 1] = b.y + b.h + pad
        list[#list + 1] = b.y - h - pad
    end
    local out, least, spot = {}, nil, nil
    for i, y in ipairs(list) do
        y = math.floor(y)
        if y >= pad and y + h + pad <= sh then
            local c = covered({ x = x, y = y, w = w, h = h }, excerpt, math.floor(pad / 2))
            if not least or c < least then least, spot = c, y end
            -- Colado ao trecho só interessa quando o alto ou o baixo não servem.
            if c == 0 and (i <= 2 or #out < 2) then out[#out + 1] = y end
        end
    end
    if #out == 0 then out[1] = spot or pad end
    return out
end

-- Zip -------------------------------------------------------------------------------------

--- Onde fica cada arquivo do zip: pacote e nome do arquivo (nil = não interessa).
-- "gatos/feliz.png" → "gatos", "feliz.png". Imagem solta no zip: o pacote ganha o nome do zip.
function Stickers.zipEntry(path, zip_name)
    if type(path) ~= "string" or path:find("\\", 1, true) or path:sub(1, 1) == "/" then return nil end
    path = path:gsub("^%./", "")
    local pack, file = path:match("^([^/]+)/([^/]+)$")
    if not pack then pack, file = zip_name, path:match("^([^/]+)$") end
    if not file or Stickers.isJunk(pack) or Stickers.isJunk(file) or not Stickers.validName(pack) then return nil end
    if file == "pack.json" then return pack, file end
    local name = Stickers.imageName(file)
    if not name or not Stickers.validName(name) then return nil end
    return pack, file
end

--- Zips que ainda não foram abertos. `done` guarda os já vistos ({ [arquivo] = "tamanho:data" }).
function Stickers.newZips(user_dir, done)
    local lfs = require("libs/libkoreader-lfs")
    local out = {}
    if lfs.attributes(user_dir, "mode") ~= "directory" then return out end
    for f in lfs.dir(user_dir) do
        if f:lower():match("%.zip$") and not Stickers.isJunk(f) then
            local a = lfs.attributes(user_dir .. "/" .. f)
            if a and a.mode == "file" then
                local mark = a.size .. ":" .. a.modification
                if not (type(done) == "table" and done[f] == mark) then
                    out[#out + 1] = { file = f, path = user_dir .. "/" .. f, mark = mark }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.file < b.file end)
    return out
end

--- Lixo que o computador põe no zip sozinho (não conta como algo deixado para trás).
local function computerJunk(path)
    local name = path:match("([^/]+)/*$") or ""
    return path:match("^__MACOSX/") ~= nil or name:sub(1, 1) == "." or name:lower() == "thumbs.db" or name:lower() == "desktop.ini"
end

--- Pacotes dentro de um zip, sem tirar nada. nil se não abrir.
-- O segundo valor diz se tudo o que há nele entra nos pacotes (só então o zip pode ser apagado).
function Stickers.zipPacks(zip_path)
    local Archiver = require("ffi/archiver")
    local arc = Archiver.Reader:new()
    if not arc:open(zip_path) then return nil end
    local zip_name = zip_path:match("([^/]+)%.[^%.]+$") or "zip"
    local out, by, whole = {}, {}, true
    for e in arc:iterate() do
        local pack, file = nil, nil
        if e.mode == "file" then pack, file = Stickers.zipEntry(e.path, zip_name) end
        if pack and (not e.size or e.size <= Stickers.MAX_BYTES) then
            local k = Stickers.norm(pack)
            if not by[k] then by[k] = { id = pack, key = k, entries = {}, images = 0 }; out[#out + 1] = by[k] end
            local p = by[k]
            -- Dois arquivos com o mesmo nome: um cobriria o outro, então o zip fica.
            p.names = p.names or {}
            if p.names[file:lower()] then whole = false end
            p.names[file:lower()] = true
            if file == "pack.json" then
                p.entries[#p.entries + 1] = { e.path, file }
            elseif p.images < Stickers.MAX_IMAGES then
                p.images = p.images + 1
                p.entries[#p.entries + 1] = { e.path, file }
            else
                whole = false
            end
        elseif e.mode ~= "directory" and not computerJunk(e.path) then
            whole = false
        end
    end
    arc:close()
    for i = #out, 1, -1 do if out[i].images == 0 then table.remove(out, i); whole = false end end
    return out, whole
end

--- Tira um pacote do zip para dentro da pasta dele (troca a antiga só depois que deu tudo certo).
function Stickers.unzip(zip_path, zpack, user_dir)
    local Archiver = require("ffi/archiver")
    local lfs = require("libs/libkoreader-lfs")
    local ffiUtil = require("ffi/util")
    local stage, old = user_dir .. "/.abrindo", user_dir .. "/.antigo"
    if lfs.attributes(stage, "mode") then ffiUtil.purgeDir(stage) end
    if lfs.attributes(old, "mode") then ffiUtil.purgeDir(old) end
    if not lfs.mkdir(stage) then return false end
    local arc = Archiver.Reader:new()
    if not arc:open(zip_path) then ffiUtil.purgeDir(stage) return false end
    for _e in arc:iterate() do end -- o leitor só acha um arquivo pelo nome depois de passar por todos
    for _i, e in ipairs(zpack.entries) do
        if not arc:extractToPath(e[1], stage .. "/" .. e[2]) then
            arc:close()
            ffiUtil.purgeDir(stage)
            return false
        end
    end
    arc:close()
    -- A pasta que já existe pode ter o nome escrito de outro jeito (Gatos / gatos).
    local target = zpack.id
    for d in lfs.dir(user_dir) do
        if not Stickers.isJunk(d) and Stickers.norm(d) == zpack.key and lfs.attributes(user_dir .. "/" .. d, "mode") == "directory" then
            target = d
            break
        end
    end
    local dest = user_dir .. "/" .. target
    local had = lfs.attributes(dest, "mode") == "directory"
    if had and not os.rename(dest, old) then ffiUtil.purgeDir(stage) return false end
    if not os.rename(stage, dest) then
        if had then os.rename(old, dest) end
        ffiUtil.purgeDir(stage)
        return false
    end
    if had then ffiUtil.purgeDir(old) end
    return true
end

return Stickers
