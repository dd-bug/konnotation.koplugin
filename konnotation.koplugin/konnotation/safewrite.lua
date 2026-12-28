--[[--
Grava um arquivo sem arriscar o que já existe: escreve ao lado, confere e só então troca.
Sem espaço no aparelho, ou se ele desligar no meio, o arquivo de antes continua inteiro.
]]

local SafeWrite = { FAILED = "save_disk" }

-- @treturn boolean|nil deu certo
-- @treturn string|nil SafeWrite.FAILED (a chave do aviso)
function SafeWrite.write(path, text)
    local tmp = path .. ".novo"
    local f = io.open(tmp, "wb")
    if not f then return nil, SafeWrite.FAILED end
    -- Com o aparelho cheio, o erro pode aparecer só ao descarregar ou ao fechar.
    local ok = f:write(text) and f:flush()
    if ok then
        local has, ffiUtil = pcall(require, "ffi/util")
        if has and ffiUtil.fsyncOpenedFile then pcall(ffiUtil.fsyncOpenedFile, f) end
    end
    ok = f:close() and ok
    if not ok or not os.rename(tmp, path) then
        os.remove(tmp)
        return nil, SafeWrite.FAILED
    end
    return true
end

return SafeWrite
