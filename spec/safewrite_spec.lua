package.path = "konnotation.koplugin/?.lua;" .. package.path
local SafeWrite = require("konnotation/safewrite")

local function read(p) local f = io.open(p, "rb") if not f then return nil end local s = f:read("*a") f:close() return s end

describe("gravar sem arriscar o arquivo de antes", function()
    local path, open
    before_each(function() path, open = os.tmpname(), io.open end)
    after_each(function() io.open = open os.remove(path) os.remove(path .. ".novo") end)

    it("troca o conteúdo e não deixa sobra", function()
        assert.is_true(SafeWrite.write(path, "um"))
        assert.is_true(SafeWrite.write(path, "dois"))
        assert.equals("dois", read(path))
        assert.is_nil(read(path .. ".novo"))
    end)
    for _i, step in ipairs({ "write", "flush", "close" }) do
        it("aparelho cheio (" .. step .. "): o de antes fica inteiro e o erro volta", function()
            assert.is_true(SafeWrite.write(path, "bom"))
            io.open = function(p, m)
                local f = assert(open(p, m))
                local fake = {}
                for _j, k in ipairs({ "write", "flush", "close" }) do
                    fake[k] = function(_, ...)
                        local r = f[k](f, ...)
                        if k == step then return nil, "No space left on device" end
                        return r
                    end
                end
                return fake
            end
            local ok, err = SafeWrite.write(path, "metade")
            io.open = open
            assert.is_nil(ok)
            assert.equals("save_disk", err)
            assert.equals("bom", read(path))
            assert.is_nil(read(path .. ".novo"))
        end)
    end
    it("pasta que não existe: devolve o erro", function()
        assert.is_nil((SafeWrite.write(path .. "-nada/x.json", "a")))
    end)
end)
