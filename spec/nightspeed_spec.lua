-- À noite nas telas em que o programa inverte as cores: pintar como de dia, e religar o que o LuaJIT desligou.
package.path = "konnotation.koplugin/?.lua;" .. package.path

describe("à noite, com a inversão feita pelo programa", function()
    local saved, Night
    setup(function()
        saved = package.loaded["ffi/blitbuffer"]
        package.loaded["ffi/blitbuffer"] = { TYPE_BB8 = 1, TYPE_BBRGB32 = 5 }
        Night = require("konnotation/nightspeed")
    end)
    teardown(function() package.loaded["ffi/blitbuffer"] = saved end)

    local function screen(inverse, kind, cbb)
        local bb = { inverse = inverse, flips = 0 }
        function bb:getInverse() return self.inverse end
        function bb:setInverse(v) self.inverse = v end
        function bb:getType() return kind or 5 end
        function bb:canUseCbb() return cbb ~= false and self.inverse == 0 end
        function bb:getWidth() return 10 end
        function bb:getHeight() return 20 end
        function bb:invertRect(x, y, w, h) assert.are.same({ 0, 0, 10, 20 }, { x, y, w, h }); self.flips = self.flips + 1 end
        return bb
    end

    it("vira a tela, pinta como de dia e desvira", function()
        local bb, seen = screen(1), nil
        assert.are.equal("cor", Night.asDay(bb, function(a, b) seen = { bb.inverse, bb.flips, a, b } return "cor" end, 7, 8))
        assert.are.same({ 0, 1, 7, 8 }, seen)
        assert.are.same({ 1, 2 }, { bb.inverse, bb.flips })
    end)

    it("de dia, ou sem a pintura rápida, nada muda", function()
        for _i, bb in ipairs({ screen(0), screen(1, 5, false), screen(1, 3) }) do
            local before = bb.inverse
            Night.asDay(bb, function() assert.are.equal(before, bb.inverse) end)
            assert.are.same({ before, 0 }, { bb.inverse, bb.flips })
        end
    end)

    it("um erro no meio não deixa a tela virada", function()
        local bb = screen(1)
        assert.is_false(pcall(Night.asDay, bb, function() error("ops") end))
        assert.are.same({ 1, 2 }, { bb.inverse, bb.flips })
    end)

    it("uma janela dentro da outra vira a tela uma vez só", function()
        local bb = screen(1)
        local W = { paintTo = function(_s, b) b.painted = b.inverse end }
        Night.fastNight(W)
        Night.asDay(bb, W.paintTo, W, bb, 0, 0)
        assert.are.same({ 0, 2 }, { bb.painted, bb.flips })
    end)

    describe("a vigia", function()
        local real, callback, flushed, on, queue, screen_now
        before_each(function()
            real, callback, flushed, on, queue, screen_now = _G.jit, nil, 0, {}, {}, { night_mode = true }
            _G.jit = { attach = function(f) callback = f end, flush = function() flushed = flushed + 1 end,
                on = function(f) on[#on + 1] = f end }
            package.loaded["jit.vmdef"] = { traceerr = { [3] = "loop", [9] = "blacklisted" } }
            package.loaded["konnotation/nightspeed"] = nil
        end)
        after_each(function() _G.jit = real; package.loaded["jit.vmdef"] = nil; package.loaded["konnotation/nightspeed"] = nil end)
        local UI = { nextTick = function(_s, f) queue[#queue + 1] = f end }
        local function device(hw)
            return { canHWInvert = function() return hw end, screen = screen_now }
        end

        it("não liga onde o aparelho inverte sozinho (Kindle)", function()
            assert.is_false(require("konnotation/nightspeed").start(device(true), UI))
            assert.is_nil(callback)
        end)

        it("religa as funções desligadas, uma vez por rodada, só à noite", function()
            assert.is_true(require("konnotation/nightspeed").start(device(false), UI))
            local f, g = function() end, function() end
            callback("abort", 1, f, 0, 3)
            callback("start", 1, f, 0, 9)
            assert.are.equal(0, #queue)
            callback("abort", 1, f, 0, 9)
            callback("abort", 1, g, 0, 9)
            assert.are.equal(1, #queue)
            queue[1]()
            assert.are.same({ 1, 2 }, { flushed, #on })
            screen_now.night_mode = false
            callback("abort", 1, f, 0, 9)
            assert.are.equal(1, #queue)
        end)
    end)
end)
