package.path = "konnotation.koplugin/?.lua;" .. package.path
local json = require("dkjson")
local K = require("konnotation/stickers")

local function files(...)
    local out = {}
    for _i, f in ipairs({ ... }) do out[#out + 1] = { file = f, size = 1000, path = "x/" .. f } end
    return out
end
local function names(pack)
    local out = {}
    for _i, it in ipairs(pack.items) do out[#out + 1] = it.name end
    return table.concat(out, ",")
end

describe("nomes das figurinhas", function()
    it("não diferenciam acento, maiúscula, espaço, hífen e sublinhado", function()
        assert.equals("coracao-partido", K.norm("Coração Partido"))
        assert.equals("coracao-partido", K.norm("coracao_partido"))
        assert.equals("coracao-partido", K.norm("CORAC\204\167A\204\131O-PARTIDO")) -- acento separado (Mac)
    end)
    it("não aceitam colchetes nem barra", function()
        assert.is_false(K.validName("a[b]"))
        assert.is_false(K.validName("a/b"))
        assert.is_false(K.validName("--"))
        assert.is_true(K.validName("Meu gato_1"))
    end)
    it("aparecem com espaço", function() assert.equals("mãos na cintura", K.pretty("mãos-na_cintura")) end)
end)

describe("pacote", function()
    it("só com imagens: ordem alfabética, capa é a primeira", function()
        local p = K.build("Flores", files("rosa.png", "cravo.WEBP", "lista.txt", "anim.gif", "íris.svg"))
        assert.equals("cravo,íris,rosa", names(p))
        assert.equals("cravo", p.cover.name)
    end)
    it("nomes que dão no mesmo: vale o primeiro", function()
        assert.equals(1, #K.build("x", files("meu gato.png", "meu-gato.png")).items)
    end)
    it("deixa de fora e avisa: pesada demais, nome com colchete, mais de 200", function()
        local list, w = files("a[1].png"), {}
        list[2] = { file = "b.png", size = 3 * 1024 * 1024 }
        for i = 1, 201 do list[#list + 1] = { file = "z" .. i .. ".png", size = 1 } end
        local p = K.build("x", list, nil, function(c) w[c] = true end)
        assert.equals(200, #p.items)
        assert.same({ name = true, big = true, many = true }, w)
    end)
    it("pack.json: ordem, capa e nomes; quem não está na ordem vai pro fim", function()
        local info = assert(K.checkInfo{ name = { pt = "Gatos", en = "Cats" }, cover = "Feliz",
            order = { "feliz", "sumiu" }, labels = { dormindo = { es = "durmiendo" } }, author = "fulana", feat = { "ciclano" } })
        local p = K.build("gatos", files("dormindo.png", "bravo.png", "feliz.png"), info)
        assert.equals("feliz,bravo,dormindo", names(p))
        assert.equals("feliz", p.cover.name)
        assert.equals("Cats", K.packName(p, "fr"))
        assert.equals("durmiendo", K.itemName(p, p.items[3], "pt"))
        assert.equals("fulana feat. ciclano", K.credit(p))
    end)
    it("pack.json: um nome só vale para todos os idiomas", function()
        local info = assert(K.checkInfo{ name = "Gatos", labels = { dormindo = "soneca" } })
        local p = K.build("gatos", files("dormindo.png"), info)
        for _i, lang in ipairs{ "pt", "en", "es" } do
            assert.equals("Gatos", K.packName(p, lang))
            assert.equals("soneca", K.itemName(p, p.items[1], lang))
        end
    end)
    it("pack.json com erro não passa", function()
        assert.is_nil((K.checkInfo("oi")))
        assert.is_nil((K.checkInfo{ format = 2 }))
        assert.is_nil((K.checkInfo{ order = "feliz" }))
        assert.is_nil((K.checkInfo{ name = { portugues = "x" } }))
    end)
    it("o pacote reactions: 36, e o pack.json bate com os arquivos", function()
        local dir = "konnotation.koplugin/figurinhas/reactions/"
        local f = assert(io.open(dir .. "pack.json"))
        local info = assert(K.checkInfo(json.decode(f:read("*a"))))
        f:close()
        local list = {}
        for _i, n in ipairs(info.order) do
            local g = assert(io.open(dir .. n .. ".png", "rb"), n)
            list[#list + 1] = { file = n .. ".png", size = g:seek("end") }
            g:close()
        end
        local p = K.build("reactions", list, info)
        assert.equals(36, #p.items)
        assert.equals("enchanted", p.cover.name)
        assert.equals("Reactions", K.packName(p, "pt")) -- um nome só, em inglês
        assert.equals("enchanted", K.itemName(p, p.cover, "pt"))
    end)
end)

describe("procurar e recentes", function()
    local a = K.build("gatos", files("feliz.png", "bravo.png"))
    local b = K.build("carinhas", files("feliz.png"))
    it("com pacote, e só com o nome quando é único", function()
        assert.equals(b, (K.find({ a, b }, "Carinhas", "FELIZ")))
        assert.equals(a, (K.find({ a, b }, nil, "bravo")))
        assert.is_nil((K.find({ a, b }, nil, "feliz")))
        assert.is_nil((K.find({ a, b }, "sumiu", "feliz")))
    end)
    it("recentes e mais usados: não se repetem e pulam as que sumiram", function()
        local list = {}
        for i = 1, 8 do list[i] = "f" .. i .. ".png" end
        local p = K.build("x", files(unpack(list)))
        local u
        for _i, n in ipairs({ 1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 8 }) do u = K.countUse(u, "x/f" .. n) end
        u = K.countUse(u, "sumiu/y")
        local recent, top = K.favorites({ p }, u)
        local function show(l) local o = {}; for i, e in ipairs(l) do o[i] = e.item.name end; return table.concat(o, ",") end
        assert.equals("f8,f7,f6,f5,f4", show(recent))
        assert.equals("f1,f2,f3", show(top))
    end)
end)

describe("token na nota", function()
    it("acha nos dois idiomas, com maiúsculas e espaços", function()
        local function p(n) local _a, _b, pk, nm = K.parse(n); return pk, nm end
        assert.same({ "gatos", "feliz" }, { p("oi [figurinha: gatos/feliz]") })
        assert.same({ "Gatos", "meu gato" }, { p("[ STICKER :  Gatos / meu gato ] oi") })
        assert.same({ [2] = "feliz" }, { [2] = select(2, p("[figurinha: feliz]")) })
        assert.same({ "a", "b" }, { p("[1] [nota: x] [sticker: a/b] [sticker: c/d]") })
        assert.is_nil((K.parse("nada [aqui]")))
    end)
    it("entra na última linha, troca a atual e sai sem mexer no texto", function()
        local t = K.token("gatos/feliz", "pt")
        assert.equals("[figurinha: gatos/feliz]", t)
        assert.equals(t, K.withToken(nil, t))
        assert.equals("Lorem\n" .. t, K.withToken("Lorem\n", t))
        assert.equals("a [sticker: b/c] d", K.withToken("a [figurinha: x/y] d", K.token("b/c", "en")))
        assert.equals("Lorem", K.withoutToken("Lorem\n" .. t))
        assert.equals("Lorem\nipsum", K.withoutToken("Lorem\n" .. t .. "\nipsum"))
        assert.is_nil(K.withoutToken(t))
    end)
end)

describe("tamanho e lugar", function()
    it("− e + vão de ¼ em ¼, de ½ a 6 linhas", function()
        assert.equals(2.25, K.step(2, 1))
        assert.equals(0.5, K.step(0.5, -1))
        assert.equals(6, K.step(6, 1))
    end)
    it("o balãozinho nunca cobre o trecho, nem a figurinha, em qualquer lugar da tela", function()
        local w, h, sw, sh = 340, 90, 600, 800
        for ey = 0, 700, 50 do
            local ex = { { x = 40, y = ey, w = 520, h = 30 }, { x = 40, y = ey + 30, w = 300, h = 30 } }
            for sx = 0, 540, 90 do
                for sy = 0, 740, 74 do
                    local st = { x = sx, y = sy, w = 60, h = 60 }
                    local x, y = K.placeBubble(w, h, st, ex, sw, sh, 6)
                    local r = { x = x, y = y, w = w, h = h }
                    assert.equals(0, K.overlap(r, ex[1]) + K.overlap(r, ex[2]) + K.overlap(r, st))
                    assert.is_true(x >= 0 and y >= 0 and x + w <= sw and y + h <= sh)
                end
            end
        end
    end)
    it("o balãozinho fica parado enquanto o lugar serve", function()
        local x, y = K.placeBubble(300, 90, { x = 0, y = 0, w = 60, h = 60 }, {}, 600, 800, 6, { x = 200, y = 600 })
        assert.same({ 200, 600 }, { x, y })
    end)
    it("o cartão foge do trecho no alto, embaixo e nos dois", function()
        assert.equals(720, K.cardSpots(20, 560, 60, { { x = 40, y = 30, w = 500, h = 30 } }, 800, 20)[1])
        assert.equals(20, K.cardSpots(20, 560, 60, { { x = 40, y = 730, w = 500, h = 30 } }, 800, 20)[1])
        local both = { { x = 40, y = 30, w = 500, h = 30 }, { x = 40, y = 730, w = 500, h = 30 } }
        for _i, y in ipairs(K.cardSpots(20, 560, 60, both, 800, 20)) do
            for _j, b in ipairs(both) do assert.equals(0, K.overlap({ x = 20, y = y, w = 560, h = 60 }, b)) end
        end
    end)
end)

describe("zip", function()
    it("só entram imagens e o pack.json, sempre dentro da pasta do pacote", function()
        local function z(p) return table.concat({ K.zipEntry(p, "flores") }, "|") end
        assert.equals("gatos|feliz.png", z("gatos/feliz.png"))
        assert.equals("flores|rosa.png", z("rosa.png"))
        assert.equals("gatos|pack.json", z("gatos/pack.json"))
        for _i, p in ipairs({ "../feliz.png", "/etc/x.png", "gatos/sub/x.png", "gatos/x.lua", "__MACOSX/x.png",
            "gatos/._x.png", "gatos\\x.png", "gatos/../../x.png" }) do assert.equals("", z(p), p) end
    end)
end)

describe("autoria escrita no aparelho", function()
    local json = require("dkjson")
    local codec = { decode = function(t) local v, _p, e = json.decode(t); if e then error(e) end; return v end, encode = json.encode }
    it("grava no pack.json sem mexer no resto", function()
        local dir = os.tmpname(); os.remove(dir); os.execute("mkdir " .. dir)
        assert.is_true(K.saveCredit(dir, { author = " fulana ", license = "", link = "" }, codec))
        local function read() local f = io.open(dir .. "/pack.json"); local t = f:read("*a"); f:close(); return json.decode(t) end
        assert.are.same({ format = 1, author = "fulana" }, read())
        local f = io.open(dir .. "/pack.json", "w"); f:write('{"format":1,"author":"a","cover":"feliz","order":["b","a"]}'); f:close()
        assert.is_true(K.saveCredit(dir, { author = "", license = "CC BY 4.0" }, codec))
        assert.are.same({ format = 1, license = "CC BY 4.0", cover = "feliz", order = { "b", "a" } }, read())
        assert.is_nil(K.saveCredit(dir, { author = ("x"):rep(41) }, codec))
        f = io.open(dir .. "/pack.json", "w"); f:write("quebrado"); f:close()
        assert.is_nil(K.saveCredit(dir, { author = "b" }, codec))
        f = io.open(dir .. "/pack.json"); assert.equals("quebrado", f:read("*a")); f:close()
        os.execute("rm -r " .. dir)
    end)
end)

describe("zip que pode ser apagado", function()
    local function whole(...)
        local list = { ... }
        package.loaded["ffi/archiver"] = { Reader = { new = function() return {
            open = function() return true end, close = function() end,
            iterate = function()
                local i = 0
                return function() i = i + 1; return list[i] end
            end } end } }
        local packs, all = K.zipPacks("/x/flores.zip")
        package.loaded["ffi/archiver"] = nil
        return all, #packs
    end
    local function f(path, size) return { mode = "file", path = path, size = size or 10 } end
    it("só quando tudo o que há nele entra nos pacotes", function()
        assert.is_true((whole({ mode = "directory", path = "gatos/" }, f("gatos/a.png"), f("gatos/pack.json"))))
        assert.is_true((whole(f("gatos/a.png"), f("__MACOSX/gatos/._a.png"), f("gatos/.DS_Store"), f("gatos/Thumbs.db"))))
        assert.is_false((whole(f("gatos/a.png"), f("gatos/leia.txt"))))
        assert.is_false((whole(f("gatos/a.png"), f("gatos/sub/b.png"))))
        assert.is_false((whole(f("gatos/a.png"), f("gatos/b.png", K.MAX_BYTES + 1))))
        assert.is_false((whole(f("a.png"), f("flores/A.png"))))
        assert.is_false((whole(f("gatos/pack.json"))))
    end)
end)

describe("fileira de capas", function()
    it("ganha setas quando há pacotes demais", function()
        for _i, m in ipairs({ "ui/widget/iconwidget", "ui/renderimage", "konnotation/stickerimage" }) do package.loaded[m] = package.loaded[m] or {} end
        local function W() local w = {}; w.extend = function(_s, o) return setmetatable(o or {}, { __index = w }) end; return w end
        for _i, m in ipairs({ "ffi/blitbuffer", "ui/geometry", "ui/gesturerange", "ui/widget/container/inputcontainer",
            "ui/widget/textboxwidget", "ui/widget/textwidget", "ui/uimanager" }) do package.loaded[m] = W() end
        package.loaded["device"] = { screen = {} }
        package.loaded["konnotation/uifont"] = {}
        local P = require("konnotation/stickerpicker")
        assert.equals(7, #P.strip(6, 1, 7))
        local c, first = P.strip(10, 99, 7)
        assert.equals(7, first)
        assert.equals(10, c[6].tab)
        assert.is_true(c[7].off)
    end)
end)
