--[[--
Textos da interface. Cada idioma é um arquivo em lang/ (en.json, pt.json...).
Inglês é a base: o que faltar num idioma aparece em inglês. Para traduzir para outro
idioma, copie lang/en.json com o código de duas letras (de.json, nl.json...) e troque
os textos; "_language_name" é o nome do idioma como aparece no menu.

UI strings. Each language is a file in lang/ (en.json, pt.json...). English is the
base: anything missing falls back to English. To translate, copy lang/en.json to the
two-letter code (de.json, nl.json...) and change the texts.
--]]

local I18n = {}

-- Pasta do plugin (a que tem lang/), achada a partir deste arquivo.
local function guess_dir()
    local src = debug.getinfo(1, "S").source or ""
    local file = src:match("^@(.*)$") or ""
    local dir = file:match("^(.*)/konnotation/i18n%.lua$")
    if dir == "" then dir = "." end
    return dir or "."
end

local plugin_dir = guess_dir()
local cache = {}   -- idioma → tabela de textos (false se não existe)
local extra = {}   -- textos juntados por I18n.add (testes)
local forced_lang

local function decoder()
    for _i, name in ipairs({ "rapidjson", "json", "dkjson" }) do
        local ok, m = pcall(require, name)
        if ok and type(m) == "table" and m.decode then return m.decode end
    end
end

local function read_lang(l)
    if cache[l] ~= nil then return cache[l] end
    cache[l] = false
    local f = io.open(plugin_dir .. "/lang/" .. l .. ".json", "r")
    if not f then return false end
    local text = f:read("*a")
    f:close()
    local decode = decoder()
    if decode then
        local ok, t = pcall(decode, text)
        if ok and type(t) == "table" then cache[l] = t end
    end
    return cache[l]
end

--- Para quando a pasta do plugin é outra (main.lua passa self.path).
function I18n.setDir(dir)
    if dir and dir ~= plugin_dir then
        plugin_dir = dir
        cache = {}
    end
end

--- Idioma da interface do KOReader (duas letras).
function I18n.lang()
    if forced_lang then return forced_lang end
    local l
    local ok, GetText = pcall(require, "gettext")
    if ok and type(GetText) == "table" then l = GetText.current_lang end
    if (type(l) ~= "string" or l == "" or l == "C") and rawget(_G, "G_reader_settings") then
        l = G_reader_settings:readSetting("language")
    end
    return tostring(l or "en"):lower():match("^(%a%a)") or "en"
end

--- Idiomas que têm arquivo em lang/: { {code="en", name="English"}, ... }.
function I18n.available()
    local list, seen = {}, {}
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok then ok, lfs = pcall(require, "lfs") end
    if ok and lfs and lfs.dir then
        pcall(function()
            for name in lfs.dir(plugin_dir .. "/lang") do
                local code = name:match("^(%a%a)%.json$")
                if code then seen[code] = true end
            end
        end)
    end
    if not next(seen) then seen = { en = true, es = true, fr = true, it = true, pt = true } end
    for code in pairs(seen) do
        local t = read_lang(code)
        if t then list[#list + 1] = { code = code, name = t._language_name or code } end
    end
    table.sort(list, function(a, b) return a.code < b.code end)
    return list
end

--- Nome de um idioma pelo código ("pt" → "Português").
function I18n.languageName(code)
    local t = read_lang(code)
    return t and t._language_name or code
end

--- Junta mais textos ({ chave = { en = "...", pt = "..." } }), por cima dos arquivos.
function I18n.add(t)
    for k, v in pairs(t) do extra[k] = v end
end

--- Para testes: força um idioma (nil volta ao normal).
function I18n.setLang(l) forced_lang = l end

local function lookup(key, l)
    local e = extra[key]
    if e and e[l] then return e[l] end
    local t = read_lang(l)
    return t and t[key]
end

--- Texto traduzido. "%1", "%2"... são trocados pelos argumentos.
function I18n.tr(key, ...)
    local text = lookup(key, I18n.lang()) or lookup(key, "en")
    if not text then return key end
    local args = { ... }
    if #args > 0 then
        text = text:gsub("%%(%d)", function(n)
            local v = args[tonumber(n)]
            return v ~= nil and tostring(v) or ""
        end)
    end
    return text
end

--- "Nome: valor", como nas linhas do menu. Em francês, os dois-pontos têm um espaço antes (que não quebra a linha).
function I18n.pair(name, value)
    return name .. (I18n.lang() == "fr" and "\194\160: " or ": ") .. value
end

return I18n
