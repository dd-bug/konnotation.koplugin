--[[--
Procurar atualização: pergunta ao GitHub qual é a release mais nova do repositório público, baixa o
zip dela (só a pasta do plugin) e troca a pasta instalada pela que vem dentro dele. Não pede chave nem conta.
]]

local Updater = {}

Updater.REPO = "dd-bug/konnotation.koplugin"
Updater.FOLDER = "konnotation.koplugin"
Updater.ASSET = "konnotation.koplugin.zip"

-- "v0.9.38" ou "0.9.38" → { 0, 9, 38 }
function Updater.parseVersion(s)
    if type(s) ~= "string" then return nil end
    local out = {}
    for n in s:gsub("^[vV]", ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
    return #out > 0 and out or nil
end

-- A versão a é mais nova que b?
function Updater.isNewer(a, b)
    local va, vb = Updater.parseVersion(a), Updater.parseVersion(b)
    if not va then return false end
    if not vb then return true end
    for i = 1, math.max(#va, #vb) do
        local x, y = va[i] or 0, vb[i] or 0
        if x ~= y then return x > y end
    end
    return false
end

-- O zip só pode ter a pasta do plugin, sem caminhos esquisitos.
function Updater.safeEntry(path)
    if type(path) ~= "string" or path == "" then return false end
    if path:find("%.%.") or path:sub(1, 1) == "/" or path:find("\\", 1, true) then return false end
    return path == Updater.FOLDER .. "/" or path:sub(1, #Updater.FOLDER + 1) == Updater.FOLDER .. "/"
end


-- ---------------------------------------------------------------- rede

-- Um pedido HTTPS. Sem seguir redirecionamento sozinho (o LuaSec não deixa); quem chama segue.
local function request(url, headers, sink)
    local https = require("ssl.https")
    local ltn12 = require("ltn12")
    local socket = require("socket")
    local socketutil = require("socketutil")
    local chunks = {}
    socketutil:set_timeout(socketutil.FILE_BLOCK_TIMEOUT, socketutil.FILE_TOTAL_TIMEOUT)
    local code, resp_headers, status = socket.skip(1, https.request{
        url = url, method = "GET", headers = headers,
        sink = sink or ltn12.sink.table(chunks),
    })
    socketutil:reset_timeout()
    -- Quando a conexão falha, "code" é o texto do erro: vai por último, pra quem quiser o motivo.
    return tonumber(code), type(resp_headers) == "table" and resp_headers or {}, table.concat(chunks), status, code
end

-- O que mudou, sem as marcas do Markdown e sem as instruções de instalar à mão.
function Updater.cleanNotes(body)
    if type(body) ~= "string" then return "" end
    body = body:gsub("\r", ""):gsub("%*%*Install:%*%*.*$", ""):gsub("%*%*", ""):gsub("`", "")
    return (body:gsub("\n\n\n+", "\n\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Da resposta do GitHub: { version, notes, url } ou nil. O zip só vale se vier deste repositório.
function Updater.parseRelease(data)
    if type(data) ~= "table" or type(data.tag_name) ~= "string" or not Updater.parseVersion(data.tag_name) then return nil end
    local base = "https://github.com/" .. Updater.REPO .. "/releases/download/"
    for _, a in ipairs(type(data.assets) == "table" and data.assets or {}) do
        local url = a.browser_download_url
        if a.name == Updater.ASSET and type(url) == "string" and url:sub(1, #base) == base then
            return { version = (data.tag_name:gsub("^[vV]", "")), notes = Updater.cleanNotes(data.body), url = url }
        end
    end
end

-- A release mais nova: { version = "0.9.40", notes = "o que mudou", url = "…zip" } ou nil, motivo ("net", "none").
function Updater.latest()
    local ok, code, _, body = pcall(request, "https://api.github.com/repos/" .. Updater.REPO .. "/releases/latest", {
        ["Accept"] = "application/vnd.github+json",
        ["X-GitHub-Api-Version"] = "2022-11-28",
        ["User-Agent"] = "KOnnotation-Suite",
    })
    if ok and code == 404 then return nil, "none" end
    if not ok or code ~= 200 then return nil, "net" end
    local okd, data = pcall(function() return require("json").decode(body) end)
    local rel = okd and Updater.parseRelease(data)
    if not rel then return nil, "none" end
    return rel
end

-- Uma tentativa de baixar. Volta true, ou false e o motivo ("net", "none" ou "disk").
local function downloadOnce(url, dest)
    local ltn12 = require("ltn12")
    for _ = 1, 5 do
        local f = io.open(dest, "wb")
        if not f then return false, "disk" end
        local ok, code, h, _body, _status, err = pcall(request, url, { ["User-Agent"] = "KOnnotation-Suite" }, ltn12.sink.file(f))
        if ok and code == 200 then return true end
        pcall(f.close, f)
        os.remove(dest)
        if not ok or not code then
            return false, tostring(err):lower():find("no space", 1, true) and "disk" or "net"
        end
        local loc = h.location or h.Location
        if (code == 301 or code == 302 or code == 307 or code == 308) and loc and loc:find("^https://") then
            url = loc
        elseif code == 401 or code == 403 or code == 404 then
            return false, "none"
        else
            return false, "net"
        end
    end
    return false, "net"
end

Updater.TRIES = 3

-- Baixa o zip da release pra dest. O GitHub manda pra outro endereço (redirecionamento).
-- Se a rede cair no meio, tenta de novo do começo.
function Updater.download(url, dest)
    local why
    for _ = 1, Updater.TRIES do
        local ok
        ok, why = downloadOnce(url, dest)
        if ok then return true end
        if why ~= "net" then break end
    end
    return false, why
end

-- ---------------------------------------------------------------- instalar

-- Troca a pasta do plugin pela que está no zip. Se algo der errado, volta a antiga.
function Updater.install(zip_path, plugin_dir)
    local Archiver = require("ffi/archiver")
    local lfs = require("libs/libkoreader-lfs")
    local ffiUtil = require("ffi/util")
    local parent = plugin_dir:match("^(.*)/[^/]+/*$") or "."
    local stage = parent .. "/.konnotation-update"
    local old = plugin_dir:gsub("/+$", "") .. ".old"
    if lfs.attributes(stage, "mode") then ffiUtil.purgeDir(stage) end
    if lfs.attributes(old, "mode") then ffiUtil.purgeDir(old) end
    lfs.mkdir(stage)

    local arc = Archiver.Reader:new()
    if not arc:open(zip_path) then return false, "zip" end
    -- Do zip, só a pasta do plugin.
    local has_meta, entries = false, {}
    for e in arc:iterate() do
        if e.path:find("%.%.") then arc:close(); ffiUtil.purgeDir(stage); return false, "zip" end
        local rel = e.path
        if Updater.safeEntry(rel) then
            if rel == Updater.FOLDER .. "/_meta.lua" then has_meta = true end
            if e.mode == "file" then entries[#entries + 1] = rel end
        end
    end
    if not has_meta then arc:close(); ffiUtil.purgeDir(stage); return false, "zip" end
    for _, p in ipairs(entries) do
        if not arc:extractToPath(p, stage .. "/" .. p) then
            arc:close(); ffiUtil.purgeDir(stage); return false, "write"
        end
    end
    arc:close()

    local new = stage .. "/" .. Updater.FOLDER
    if not os.rename(plugin_dir, old) then ffiUtil.purgeDir(stage); return false, "write" end
    if not os.rename(new, plugin_dir) then
        os.rename(old, plugin_dir)
        ffiUtil.purgeDir(stage)
        return false, "write"
    end
    ffiUtil.purgeDir(old)
    ffiUtil.purgeDir(stage)
    return true
end

return Updater
