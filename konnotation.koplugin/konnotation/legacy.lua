--[[--
O preset "Legacy": os nomes que já existiam no KOReader, sem disfarce.

É usado nos livros que já tinham destaques antes da instalação do plugin.
Os tipos têm os nomes dos estilos do KOReader e os rótulos são os nomes das cores,
inclusive cores que o usuário renomeou (no KOReader ou no ZenOS).

Builds the hidden "Legacy" preset from KOReader's own style and color names.
--]]

local Preset = require("konnotation/preset")

local Legacy = {}

--- Monta o preset.
-- @param style_names lista de 4 nomes (marca-texto, sublinhado, riscado, invertido) já traduzidos
-- @param colors lista de { id = "red", name = "Vermelho" } na ordem do KOReader
-- @param title nome do preset no idioma atual ("Legacy")
function Legacy.build(style_names, colors, title)
    local p = { id = "legacy", legacy = true,
        name = { en = title or "Legacy" }, description = {}, types = {} }
    for slot = 1, 4 do
        local t = { slot = slot, drawer = Preset.DRAWERS[slot], enabled = true,
            name = { en = style_names[slot] or Preset.DRAWERS[slot] }, explanation = {},
            mask = Preset.NATIVE_MASK[slot], margin = { kind = "none" },
            labels = {}, label_by_id = {} }
        for i, c in ipairs(colors) do
            if type(c.id) == "string" and not t.label_by_id[c.id] then
                local lab = { id = c.id, order = i, label = { en = c.name or c.id },
                    support = {} }
                t.labels[#t.labels + 1] = lab
                t.label_by_id[c.id] = lab
            end
        end
        p.types[slot] = t
    end
    return p
end

return Legacy
