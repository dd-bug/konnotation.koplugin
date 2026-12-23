package.path = "konnotation.koplugin/?.lua;" .. package.path
local json = require("dkjson")
local Preset = require("konnotation/preset")

describe("presets de exemplo", function()
    for _i, id in ipairs({ "whos-who", "genre-shelf", "book-club", "language-learner", "writers-eye" }) do
        it(id .. " é válido e cabe nos limites", function()
            local f = assert(io.open("docs/presets-de-exemplo/" .. id .. ".json"))
            local p = assert(Preset.normalize(json.decode(f:read("*a"))))
            f:close()
            assert.are.equal(id, p.id)
            for _s, t in pairs(p.types) do
                for _l, lang in ipairs({ "en", "pt" }) do
                    assert.is_nil(Preset.tooLong(t.name[lang], Preset.MAX_NAME))
                    assert.is_nil(Preset.tooLong(t.explanation[lang], Preset.MAX_ABOUT))
                    for _j, l in ipairs(t.labels) do
                        assert.is_nil(Preset.tooLong(l.label[lang], Preset.MAX_LABEL))
                        assert.is_nil(Preset.tooLong(l.support[lang], Preset.MAX_SUPPORT))
                    end
                end
            end
        end)
    end
end)
