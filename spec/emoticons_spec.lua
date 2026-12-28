local function lines(path)
    local list = {}
    for line in io.lines(path) do
        if line ~= "" then list[#list + 1] = line end
    end
    return list
end

-- Só sinais do teclado comum e alguns acentos europeus (que quase toda letra tem).
local SAFE_EXTRA = { ["ô"] = true, ["ó"] = true, ["ò"] = true, ["¬"] = true }

local function safe(s)
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if #ch > 1 and not SAFE_EXTRA[ch] then return false, ch end
    end
    return true
end

describe("listas de emoticons", function()
    it("Kaomoji tem 20 (4 × 5) e Clássicos tem 25 (5 × 5)", function()
        assert.equals(20, #lines("konnotation.koplugin/emoticons/kaomoji.txt"))
        assert.equals(25, #lines("konnotation.koplugin/emoticons/classic.txt"))
    end)

    it("só usam caracteres seguros", function()
        for _i, f in ipairs({ "kaomoji.txt", "classic.txt" }) do
            for _j, e in ipairs(lines("konnotation.koplugin/emoticons/" .. f)) do
                local ok, ch = safe(e)
                assert.is_true(ok, e .. " tem " .. tostring(ch))
            end
        end
    end)

    it("começam com (^_^)b e :)", function()
        assert.equals("(^_^)b", lines("konnotation.koplugin/emoticons/kaomoji.txt")[1])
        assert.equals(":)", lines("konnotation.koplugin/emoticons/classic.txt")[1])
    end)
end)

-- Aba Emojis: listas, contagem do grupo ⭐ e o tamanho do emoji.
local function load_picker()
    local function mod(name, v) package.loaded[name] = v end
    local function widget()
        local W = {}
        function W:new(o) o = o or {}; setmetatable(o, { __index = W }); return o end
        function W:extend(o) o = o or {}; setmetatable(o, { __index = W }); return o end
        return W
    end
    mod("ffi/blitbuffer", {})
    mod("device", { screen = { scaleBySize = function(_s, x) return x end } })
    mod("ui/geometry", widget())
    mod("ui/gesturerange", widget())
    mod("ui/widget/container/inputcontainer", widget())
    mod("ui/widget/iconwidget", widget())
    mod("ui/widget/textboxwidget", widget())
    mod("ui/widget/textwidget", widget())
    mod("ui/uimanager", {})
    mod("konnotation/i18n", { tr = function(k) return k end })
    mod("konnotation/uifont", { face = function() return {} end })
    package.loaded["konnotation/emoticons"] = nil
    return require("konnotation/emoticons")
end

describe("aba Emojis", function()
    local E = load_picker()
    local data = E.loadEmoji("konnotation.koplugin/emoticons/emoji.txt")

    it("tem 360 emojis em 8 grupos, sem repetir, e 32 na lista inicial do ⭐", function()
        assert.equals(8, #data.groups)
        local seen, total = {}, 0
        for _i, g in ipairs(data.groups) do
            for _j, e in ipairs(g.list) do
                assert.is_nil(seen[e], "repetido: " .. e)
                seen[e] = true
                total = total + 1
            end
        end
        assert.equals(360, total)
        assert.equals(80, #data.groups[1].list) -- Rostos: 2 páginas
        for i = 2, 8 do assert.equals(40, #data.groups[i].list) end
        assert.equals(32, #data.fav)
        for _i, e in ipairs(data.fav) do assert.is_true(seen[e], "fora dos grupos: " .. e) end
    end)

    it("ícones dos grupos na ordem combinada", function()
        local icons = {}
        for _i, g in ipairs(data.groups) do icons[#icons + 1] = g.icon end
        assert.equals("⭐", data.fav_icon)
        assert.same({ "😊", "🙋", "🐻", "🍓", "🚗", "🎉", "💡", "❗" }, icons)
    end)

    it("abas na ordem Emojis · Kaomoji · Clássicos, abrindo em Emojis", function()
        assert.equals("emo_emoji", E.TABS[1].key)
        assert.equals("emo_kaomoji", E.TABS[2].key)
        assert.equals("emo_classic", E.TABS[3].key)
        assert.equals(1, E.tab)
    end)

    it("sem uso: sem Recentes, e Mais usados é a lista inicial", function()
        local recent, top = E.favorites(nil, data.fav)
        assert.equals(0, #recent)
        assert.same(data.fav, top)
    end)

    it("o que a pessoa usa entra na frente; Recentes não se repete em Mais usados", function()
        local u = nil
        for _i, e in ipairs({ "🍕", "🍕", "🍕", "🐱", "🐱", "😂" }) do u = E.countUse(u, e) end
        local recent, top = E.favorites(u, data.fav)
        assert.same({ "😂", "🐱", "🍕" }, recent)
        for _i, e in ipairs(top) do
            assert.is_true(e ~= "😂" and e ~= "🐱" and e ~= "🍕")
        end
        assert.equals("😍", top[1]) -- 😂 está em Recentes; segue a lista inicial
    end)

    it("ordem por vezes; empate, o usado por último", function()
        local u = nil
        for i = 1, 8 do u = E.countUse(u, data.groups[2].list[i]) end -- enche os Recentes
        for _i, e in ipairs({ "🍕", "🍕", "🐱", "🌮", "🐱" }) do u = E.countUse(u, e) end
        for i = 1, 8 do u = E.countUse(u, data.groups[3].list[i]) end -- empurra os outros pra fora
        local recent, top = E.favorites(u, data.fav)
        assert.equals(8, #recent)
        assert.equals("🐱", top[1]) -- 2 vezes, usado por último
        assert.equals("🍕", top[2]) -- 2 vezes
        assert.equals(32, #top)
    end)

    it("Recentes guarda só os 8 últimos", function()
        local u = nil
        for i = 1, 12 do u = E.countUse(u, data.groups[4].list[i]) end
        assert.equals(8, #u.recent)
        assert.equals(data.groups[4].list[12], u.recent[1])
    end)
end)

describe("apagar na janela de emojis", function()
    local E = load_picker()
    local faces = { "(^_^)b", ":)", ":'(", "^_^" }
    -- Apaga antes do fim do texto e devolve o que sobra.
    local function back(text, last)
        local c = E.chars(text)
        local n = E.backCount(c, #c + 1, last, faces)
        return table.concat(c, "", 1, #c - n)
    end

    it("tira o que acabou de entrar, com o espaço que veio junto", function()
        assert.equals("Lorem", back("Lorem 🐱", " 🐱"))
        assert.equals("Lorem ", back("Lorem 🐱", "🐱"))
        assert.equals("Lorem", back("Lorem (^_^)b", " (^_^)b"))
    end)

    it("uma carinha antiga sai inteira, mas só se estiver separada do texto", function()
        assert.equals("Lorem ", back("Lorem (^_^)b"))
        assert.equals("", back(":)"))
        assert.equals("Lorem (ipsum:", back("Lorem (ipsum:)"))
    end)

    it("o que não é carinha sai um de cada vez; emoji composto sai inteiro", function()
        assert.equals("Lore", back("Lorem"))
        assert.equals("a", back("a❤️"))
        assert.equals("a", back("a👍🏽"))
        assert.equals("a", back("a👩‍🚀"))
        assert.equals("a👍", back("a👍🐱"))
    end)

    it("no começo da nota, não faz nada", function()
        assert.equals(0, E.backCount({}, 1))
        assert.equals(0, E.backCount({ "a" }, 1))
    end)
end)

describe("fonte de emojis", function()
    local EmojiFont = require("konnotation/emojifont")

    it("tamanho: a letra × a porcentagem; letra pequena cresce até 16 (no máximo +15%)", function()
        assert.equals(16, EmojiFont.size(16, 100))
        assert.is_true(math.abs(EmojiFont.size(20, 130) - 26) < 1e-9)
        assert.equals(16, EmojiFont.size(14, 100)) -- 14 × 1,15 = 16,1
        assert.is_true(math.abs(EmojiFont.size(12, 100) - 13.8) < 1e-9)
        assert.is_true(math.abs(EmojiFont.size(16, 130) - 20.8) < 1e-9)
        assert.equals(115, EmojiFont.scale())
    end)

    it("o emoji maior vale só nas janelas do plugin, e a barra de status fica como a do KOReader", function()
        local ours, other = "fonts/NotoEmoji-KOnnotation.ttf", "symbols.ttf"
        local function face(name, size)
            local f = { realname = name, orig_size = size }
            f.getFallbackFont = function(n)
                if n == 0 then return f end
                return ({ { realname = other }, { realname = ours, orig_size = size } })[n] or false
            end
            return f
        end
        local before = package.loaded["ui/font"]
        package.loaded["ui/font"] = { fallbacks = { other, ours },
            getFace = function(_s, name, size) return face(name, size) end,
            getAdjustedFace = function(_s, f, bold) return f, bold end }
        local normal = face("NotoSans", 20)
        local big = EmojiFont.big(normal)
        assert.equals(other, big.getFallbackFont(1).realname)
        assert.is_true(math.abs(big.getFallbackFont(2).orig_size - 23) < 1e-9)
        assert.is_false(big.getFallbackFont(3))
        assert.equals(20, normal.getFallbackFont(2).orig_size) -- a letra do KOReader não muda
        local footer = { updateFooterFont = function(self)
            self.footer_text_face = normal
            self.footer_text = { face = normal, bold = false }
        end }
        EmojiFont.leaveFooter(footer)
        assert.equals(other, footer.footer_text.face.getFallbackFont(1).realname)
        assert.is_false(footer.footer_text.face.getFallbackFont(2))
        assert.is_false(footer.footer_text_face.getFallbackFont(2))
        package.loaded["ui/font"] = before
    end)

    it("entra no fim das fontes de reserva, sem tirar nenhuma, até 4", function()
        local list, st = EmojiFont.withOurs({ "a.ttf" }, "./fonts/NotoEmoji-KOnnotation.ttf")
        assert.equals("ok", st)
        assert.same({ "a.ttf", "./fonts/NotoEmoji-KOnnotation.ttf" }, list)
        local _l, st2 = EmojiFont.withOurs(list, "./fonts/NotoEmoji-KOnnotation.ttf")
        assert.equals("already", st2)
        local full = { "a", "b", "c", "d" }
        local same, st3 = EmojiFont.withOurs(full, "x/NotoEmoji-KOnnotation.ttf")
        assert.equals("full", st3)
        assert.same({ "a", "b", "c", "d" }, same)
    end)
end)
