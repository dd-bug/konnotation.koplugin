--[[--
Nas telas em que é o programa que inverte as cores à noite (alguns Kobo, PocketBook, reMarkable), o KOReader
pinta ponto por ponto. O LuaJIT acelera essas funções, mas depois de muitas tentativas pode desistir de uma
delas até o KOReader fechar, e cada tela passa a levar segundos. Aqui essa desistência é percebida e desfeita.
No Kindle, e onde o aparelho inverte sozinho, nada disto é ligado.

On screens where night mode is inverted in software, LuaJIT may blacklist KOReader's pixel functions, which
makes every repaint take seconds. This notices it and turns them back on.
--]]

local NightSpeed = { on = false }

--- Pintar à noite nas telas em que é o programa que inverte as cores (alguns Kobo, PocketBook, reMarkable).
-- Ali o KOReader pinta ponto por ponto, e depois de um tempo de uso isso podia ficar muito lento. Aqui a tela é
-- virada de uma vez, paint(...) desenha como de dia, e tudo é virado de volta: o mesmo que o Kindle faz sozinho.
-- De dia, ou com a inversão feita pelo aparelho, nada muda.
function NightSpeed.asDay(bb, paint, ...)
    local BB = require("ffi/blitbuffer")
    local kind = bb.getInverse and bb:getInverse() == 1 and bb:getType()
    if not kind or kind ~= BB.TYPE_BB8 and kind ~= BB.TYPE_BBRGB32 then return paint(...) end
    bb:setInverse(0)
    if not bb:canUseCbb() then
        bb:setInverse(1)
        return paint(...)
    end
    local w, h = bb:getWidth(), bb:getHeight()
    bb:invertRect(0, 0, w, h)
    local ok, res = pcall(paint, ...)
    bb:invertRect(0, 0, w, h)
    bb:setInverse(1)
    if not ok then error(res, 0) end
    return res
end

--- Uma janela inteira pintada assim.
function NightSpeed.fastNight(class)
    local paint = class.paintTo
    class.paintTo = function(self, bb, ...) return NightSpeed.asDay(bb, paint, self, bb, ...) end
end

--- Liga a vigia, uma vez só. Devolve true se este aparelho precisa dela.
function NightSpeed.start(device, UIManager)
    if NightSpeed.on then return true end
    if not device or type(device.canHWInvert) ~= "function" or device:canHWInvert() then return false end
    local ok, gave_up = pcall(function()
        for code, text in pairs(require("jit.vmdef").traceerr) do
            if text == "blacklisted" then return code end
        end
    end)
    if not ok or not gave_up or type(jit) ~= "table" or not jit.attach then return false end
    local asleep, waiting = {}, false
    NightSpeed.on = pcall(jit.attach, function(what, _trace, func, _pc, err)
        if what ~= "abort" or err ~= gave_up or type(func) ~= "function" then return end
        if not (device.screen and device.screen.night_mode) then return end
        asleep[func] = true
        if waiting then return end
        waiting = true
        UIManager:nextTick(function()
            waiting = false
            jit.flush() -- esquece as tentativas que falharam
            for f in pairs(asleep) do jit.on(f) end
            asleep = {}
        end)
    end, "trace")
    return NightSpeed.on
end

return NightSpeed
