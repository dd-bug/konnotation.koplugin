--[[--
KOnnotation Suite

Liga as peças ao KOReader:
  - o painel ao selecionar um trecho (ou pelo botão de destacar do menu que a pessoa já usa);
  - o mesmo painel ao tocar num destaque que já existe (trocar tipo e rótulo, nota, apagar);
  - o aviso "destaque apagado · desfazer";
  - o menu do plugin (preset do livro, preset padrão, comportamento ao selecionar).

Glue between KOReader's ReaderHighlight and the KOnnotation Suite panel and presets.
Everything is hooked on the ReaderHighlight *instance* of each opened book, so other
plugins/patches that replace class methods keep working, and a failure falls back to KOReader.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("konnotation/notice").Ask
local DataStorage = require("datastorage")
local Screen = require("device").screen
local Event = require("ui/event")
local IconWidget = require("ui/widget/iconwidget")
local InfoMessage = require("konnotation/notice").Info
local Clean = require("konnotation/cleanclose")
local Notice = require("konnotation/notice")
local ReaderHighlight = require("apps/reader/modules/readerhighlight")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local T = require("ffi/util").template

local I18n = require("konnotation/i18n")
local Legacy = require("konnotation/legacy")
local Draw = require("konnotation/draw")
local Margin = require("konnotation/stickermargin")
local Stickers = require("konnotation/stickers")
local Palette = require("konnotation/palette")
local quiet = require("konnotation/quiet")
local Panel = require("konnotation/panel")
local Symbols = require("konnotation/symbols")
local ColorSync = require("konnotation/colorsync")
local Themes = require("konnotation/themes")
local Meaning = require("konnotation/meaning")
local Names = require("konnotation/names")
local Preset = require("konnotation/preset")
local Store = require("konnotation/store")
local Memory = require("konnotation/memory")
local UndoPill = require("konnotation/undo")

local TAG = "KOnnotation:"
local KEY_LAST = "konnotation_last"             -- { slot = 1, color = "red" }
local KEY_SYMBOLS_ASKED = "konnotation_color_symbols_asked" -- já perguntou, em tela sem cor
local KEY_SETUP_DONE = "konnotation_setup_done"   -- a configuração rápida já apareceu
-- A configuração rápida abre sozinha uma vez, na primeira vez ("Usar o padrão" fecha na hora).
local AUTO_SETUP = true
local KEY_LEGACY_TOLD = "konnotation_legacy_told" -- (no livro) já apareceu o aviso de que ele tinha destaques antigos
local KEY_MARGIN_SPACE = "konnotation_margin_space" -- "auto" (padrão: manter a margem) ou "always" (aumentar)
local KEY_ICONS = "konnotation_margin_icons"      -- os símbolos das categorias na margem (padrão: ligado)
local KEY_SELECT = Meaning.KEY_SELECT             -- ao selecionar: "ask" (menu, padrão), "panel" ou "mark" (Smart Highlight)
local KEY_MORE_OPEN = "konnotation_more_open"     -- o painel de marcar já abre com o "Mais" aberto (padrão: não)
local KEY_MORE_OPEN_CARD = "konnotation_more_open_card" -- a ficha já abre com o "Mais" aberto (padrão: não)
local KEY_MORE = "konnotation_more_buttons"      -- os botões do "Mais": { order = {chaves}, direct = {chave = bool} }
local KEY_UNDO_NOTICE = "konnotation_undo_notice" -- o aviso "desfazer" ao apagar pela ficha (padrão: ligado)
local KEY_EXTRA_AV = "konnotation_extra_av"       -- extras no Annotation Viewer (padrão: ligado)
local KEY_NEWS, NEWS_ID = "konnotation_news_seen", 2 -- o guia de novidades já visto (aumente o número para mostrar de novo)
local KEY_LANG = "konnotation_lang"               -- idioma do plugin: auto (segue o KOReader), en, pt
local KEY_HEIGHT = "konnotation_mask_height"     -- altura dos disfarces em faixa: "thick", "medium" (padrão) ou "slim"
local KEY_ZEN_TAB = "konnotation_zen_tab"            -- mostrar a aba também no Zen mode do ZenOS (padrão: sim)
local KEY_ADJUST = "konnotation_adjust_colors"    -- ajustar cores para leitura (padrão: ligado)
local KEY_ORIG_MARGINS = "konnotation_orig_margins" -- margens do livro antes do "Sempre mostrar"
local KEY_THREE = "konnotation_symbols_three"     -- (no livro, até a 0.10.0) três na mesma linha; só para apagar
local plugin_store -- a lista de presets (pros nomes repetidos, em preset_name)
local KEY_BROKEN_PRESETS = "konnotation_broken_presets" -- arquivos de preset que não abrem e já foram avisados
local KEY_KNOWN_PRESETS = "konnotation_known_presets" -- ids de presets já vistos (pra avisar de repetidos)
local KEY_ADJUST_UNDO = "konnotation_adjust_undo"   -- (no livro) último ajuste do ajudante, pra desfazer
local MANY_HIGHLIGHTS = 30                          -- acima disso, "em grupos" é o recomendado
local DEFAULTS = {
    [KEY_UNDO_NOTICE] = true,
    [KEY_SELECT] = "ask", [KEY_MORE_OPEN] = false, [KEY_MORE_OPEN_CARD] = false, [KEY_MARGIN_SPACE] = "auto", [KEY_ICONS] = true, [KEY_EXTRA_AV] = true, [KEY_LANG] = "auto",
    [KEY_ADJUST] = true, [KEY_HEIGHT] = "medium",
}
local USER_DIR = DataStorage:getDataDir() .. "/konnotation"
local USER_PRESETS = USER_DIR .. "/presets"
local USER_ICONS = USER_DIR .. "/icons"
local USER_STICKERS = USER_DIR .. "/figurinhas"
Draw.USER_ICONS = USER_ICONS

local tr = I18n.tr
local function txt(v) return Preset.text(v, I18n.lang()) or "" end
local function trim(v) return ((v or ""):gsub("^%s+", ""):gsub("%s+$", "")) end


-- Cores --------------------------------------------------------------------------------
-- A 10ª cor (marrom) não existe no KOReader: entra na lista de cores, como as outras.
-- O "olive" do KOReader é o rosa dos presets. As outras cores ganham tons mais suaves;
-- um tom trocado depois por outro patch ou plugin continua valendo.
local function register_colors()
    for _i, s in ipairs(Palette.slots) do
        if s.custom then
            local found = false
            for _j, e in ipairs(ReaderHighlight.highlight_colors) do
                if type(e) == "table" and e[2] == s.id then found = true break end
            end
            if not found then
                table.insert(ReaderHighlight.highlight_colors, { tr("color_" .. s.id), s.id })
            end
        end
    end
    -- As da palavra guardada ficam fora da lista de cores: ninguém as escolhe à mão.
    for id in pairs(Preset.WORDS) do Blitbuffer.HIGHLIGHT_COLORS[id] = Draw.WORD end
end

--- A tela mostra cores? (Aparelho sem cor, ou cor desligada no KOReader: não.)
local function color_screen()
    if type(Screen.isColorEnabled) ~= "function" then return true end
    local ok, on = pcall(Screen.isColorEnabled, Screen)
    return not ok or on and true or false
end

-- Com os símbolos das cores ligados, valem as cores do plugin: assim cada símbolo combina sempre
-- com a mesma cor. Sem os símbolos, valem as do tema escolhido, se houver um.
-- As que a pessoa trocou (no ZenOS, num patch) ficam guardadas e voltam ao desligar.
local kept_tone
local function unlock_tones()
    if not kept_tone then return end
    local C = Blitbuffer.HIGHLIGHT_COLORS
    for id, v in pairs(kept_tone) do C[id] = v or nil end
    kept_tone = nil
end
--- A cor sem símbolos nem tema: a do plugin, ou a que a pessoa trocou.
local function base_tone(id)
    local kept = kept_tone and kept_tone[id]
    if kept == nil then kept = Blitbuffer.HIGHLIGHT_COLORS[id] end
    return kept or nil
end
local function lock_tones()
    local tones = not Symbols.current() and Themes.tones(base_tone)
    if not tones and not Symbols.current() then return unlock_tones() end
    kept_tone = kept_tone or {}
    local C = Blitbuffer.HIGHLIGHT_COLORS
    local function lock(id, slot)
        local want = slot.hex
        if tones then want = tones[slot.id] end
        if C[id] ~= want then
            kept_tone[id] = C[id] or false
            C[id] = want
        end
    end
    for _i, s in ipairs(Palette.slots) do lock(s.id, s) end
    for alias, id in pairs(Palette.ALIAS) do lock(alias, Palette.byId(id)) end
end

-- Os tons do plugin. Muda só como a cor aparece; o livro continua guardando a cor.
-- Depois da primeira vez, só troca um tom que ainda seja o nosso.
local set_tone, orig_tone, alias_tone = {}, {}, {}
local function apply_tones()
    unlock_tones()
    Draw.adjust = G_reader_settings:readSetting(KEY_ADJUST) ~= false
    local C = Blitbuffer.HIGHLIGHT_COLORS
    for _i, s in ipairs(Palette.slots) do
        local id = s.id
        local first = set_tone[id] == nil
        if first then orig_tone[id] = C[id] end
        if first and Palette.isCustom(s, C[id]) then
            set_tone[id] = false -- um patch já escolheu esta cor: fica a dele
        elseif first or C[id] == set_tone[id] then
            C[id] = s.hex or orig_tone[id]
            set_tone[id] = C[id] or false
        end
    end
    for alias, id in pairs(Palette.ALIAS) do
        -- O rosa de um patch: se a pessoa mudou o código dele, o nosso rosa acompanha.
        local slot = Palette.byId(id)
        if alias_tone[alias] == nil and set_tone[id] ~= false and Palette.isCustom(slot, C[alias]) then
            C[id], set_tone[id] = C[alias], false
        end
        C[alias] = C[id]
        alias_tone[alias] = true
    end
    lock_tones()
end

--- Estas cores voltam à do plugin: o que outro plugin tinha escrito saiu. A de um patch fica.
local function reset_tones(ids)
    unlock_tones()
    local C = Blitbuffer.HIGHLIGHT_COLORS
    for id, old in pairs(ids) do
        local s = Palette.byId(id)
        local hex = C[id]
        if hex ~= s.hex and (not Palette.isCustom(s, hex) or hex:upper() == old) then
            C[id] = s.hex
            set_tone[id] = s.hex or false
        end
    end
    for alias, id in pairs(Palette.ALIAS) do C[alias] = C[id] end
    lock_tones()
end

--- As cores daqui, do ZenOS, do Appearance e do Aleph ficam iguais; depois, valem na tela.
local function sync_tones(ui)
    pcall(Themes.settle, base_tone)
    local ok, changed = pcall(ColorSync.run, { base = base_tone, reset = reset_tones, ui = ui })
    if not ok then logger.warn(TAG, "cores dos outros plugins:", changed) end
    lock_tones()
    if ok and changed and ui and ui.view and type(ui.view.resetHighlightBoxesCache) == "function" then
        ui.view:resetHighlightBoxesCache()
    end
end

-- Extras no Annotation Viewer: pega o plugin quando o KOReader criar ele.
local AVX = require("konnotation/av")
local ZAV = require("konnotation/zenav")
local ok_av, err_av = pcall(AVX.install)
if not ok_av then logger.warn(TAG, "extras do Annotation Viewer não ligados:", err_av) end

-- Orelhinha do marcador de página: alguns plugins que trocam o desenho dela (como o
-- Book Nook Charms 1.1.0) apagam a orelhinha quando a margem muda mas ela continua do
-- mesmo tamanho, e o KOReader não desenha outra. Ao marcar a página, o KOReader procura
-- a orelhinha, não acha e fecha. Esta proteção desenha de novo quando ela some.
-- Funciona antes ou depois do outro plugin trocar o desenho.
local function guard_dogear()
    local RD = require("apps/reader/modules/readerdogear")
    if RD._kn_guard then return end
    RD._kn_guard = true
    local orig_setup = RD.setupDogear
    RD.setupDogear = function(rd, size, ...)
        local res = orig_setup(rd, size, ...)
        if rd.icon == nil then
            logger.info(TAG, "a orelhinha do marcador sumiu; desenhando de novo")
            rd.dogear_size = nil
            res = orig_setup(rd, size, ...)
        end
        return res
    end
end
local ok_dog, err_dog = pcall(guard_dogear)
if not ok_dog then logger.warn(TAG, "proteção da orelhinha não ligada:", err_dog) end

local ok_colors, err_colors = pcall(function() register_colors(); apply_tones() end)
if not ok_colors then logger.warn(TAG, "cores não registradas:", err_colors) end

-- Presets ------------------------------------------------------------------------------
local function list_dir(dir)
    if lfs.attributes(dir, "mode") ~= "directory" then return nil end
    local out = {}
    for name in lfs.dir(dir) do
        if name ~= "." and name ~= ".." then out[#out + 1] = name end
    end
    return out
end

local function read_file(path)
    local f, err = io.open(path, "rb")
    if not f then return nil, err end
    local text = f:read("*a")
    f:close()
    return text
end

local decode
do
    local ok, rapidjson = pcall(require, "rapidjson")
    if ok and rapidjson and rapidjson.decode then
        decode = function(text) return rapidjson.decode(text) end
    else
        local json = require("json")
        decode = function(text) return json.decode(text) end
    end
end

--- Nome de um ícone da margem para os menus.
local function icon_name(icon)
    if Preset.isUserIcon(icon) then return tr("ic_mine") end
    return tr("ic_" .. (icon or "warning"))
end

-- Itens da aba, na ordem em que menuItems() monta a lista.
local TAB_ITEMS = { "konnotation_book", "konnotation_guide", "konnotation_adjust", "konnotation_masks",
    "konnotation_colors", "konnotation_marking", "konnotation_plugins", "konnotation_text", "konnotation_help",
    "konnotation_stickers", "konnotation_margin" }

local SEP = "----------------------------"

-- Ordem da aba: em cima, o que é do preset e deste livro; no meio, o que vale em todos os livros;
-- embaixo, o plugin em si.
local TAB_ORDER = { "konnotation_book", "konnotation_guide", "konnotation_masks", "konnotation_margin", "konnotation_adjust", SEP,
    "konnotation_colors", "konnotation_marking", "konnotation_plugins", "konnotation_stickers", "konnotation_text", SEP,
    "konnotation_help" }

-- Explicação ao segurar o dedo, pros itens que ainda não têm uma.
local ITEM_HELP = {
    konnotation_book = "book_preset_help", konnotation_help = "about_help",
}

-- A aba entra na ordem do menu de leitura logo depois de Ferramentas.
local function extend_reader_menu_order()
    local ok, order = pcall(require, "ui/elements/reader_menu_order")
    if not ok or type(order) ~= "table" or type(order["KOMenu:menu_buttons"]) ~= "table" then return end
    local buttons = order["KOMenu:menu_buttons"]
    for _i, id in ipairs(buttons) do if id == "konnotation_tab" then return end end
    local pos = #buttons + 1
    for i, id in ipairs(buttons) do if id == "tools" then pos = i + 1 break end end
    -- Nunca na 1ª posição: é lá que o KOReader joga itens sem lugar.
    if pos < 2 then pos = 2 end
    table.insert(buttons, pos, "konnotation_tab")
    order.konnotation_tab = TAB_ORDER
end

-- Uma instância por livro aberto (e uma no gerenciador de arquivos).
local KOnnotation = WidgetContainer:extend{
    name = "konnotation",
    is_doc_only = false,
}

--- Idioma do plugin: "auto" segue o KOReader; um código ("en", "pt", "es"...) vale só para o plugin.
local function apply_language(v)
    I18n.setLang((type(v) == "string" and v ~= "auto") and v or nil)
end

--- Nomes das cores que o plugin troca:
-- o "olive" do KOReader é desenhado em rosa, então vira Rosa;
-- o "cyan" é desenhado em turquesa, então vira Turquesa.
-- Só troca o nome de fábrica (do KOReader ou do ZenOS, em qualquer idioma); se a pessoa
-- já deu outro nome, fica o dela.
local RENAME = {
    olive = { key = "color_olive", match = { "oliv" } },
    cyan = { key = "color_cyan", match = { "cyan", "cian", "ciano" } },
}

local function name_pink()
    for _i, e in ipairs(ReaderHighlight.highlight_colors or {}) do
        local r = type(e) == "table" and RENAME[e[2]]
        if r and type(e[1]) == "string" then
            local low = e[1]:lower()
            local hit = e[1] == e.kn_name
            for _j, m in ipairs(r.match) do
                if low:find(m, 1, true) then hit = true end
            end
            if hit then
                e[1] = tr(r.key)
                e.kn_name = e[1]
            end
        end
    end
end

--- A nossa aba no menu do livro já montado, ou nil. O Zen mode guarda à parte as que esconde.
local function find_tab(menu)
    for _i, tab in ipairs(menu and menu.tab_item_table or {}) do
        if tab.id == "konnotation_tab" then return tab end
    end
    for _i, e in ipairs(menu and menu._zen_mode_removed_tabs or {}) do
        if type(e.tab) == "table" and e.tab.id == "konnotation_tab" then return e.tab, true end
    end
end

--- O Zen mode do ZenOS só deixa as abas dele. A nossa volta, ao lado do Launcher, se a pessoa não desligar a opção.
-- A troca vale só para a janela que está abrindo: a lista de abas do ZenOS não muda.
local function show_tab_in_zen()
    local ReaderMenu = require("apps/reader/modules/readermenu")
    if ReaderMenu._kn_zen_tab then return end
    ReaderMenu._kn_zen_tab = true
    local show = ReaderMenu.onShowMenu
    ReaderMenu.onShowMenu = function(menu, ...)
        if G_reader_settings:readSetting(KEY_ZEN_TAB) == false then return show(menu, ...) end
        local TouchMenu = require("ui/widget/touchmenu")
        local own, new = rawget(TouchMenu, "new"), TouchMenu.new
        rawset(TouchMenu, "new", function(class, o, ...)
            rawset(TouchMenu, "new", own)
            local tab, hidden = find_tab(menu)
            if hidden and type(o) == "table" and o.tab_item_table == menu.tab_item_table then
                local tabs, at = {}, 1
                for i, t in ipairs(o.tab_item_table) do
                    tabs[i] = t
                    if t.id == "app_launcher" then at = i end
                end
                table.insert(tabs, math.min(at, #tabs) + 1, tab)
                o.tab_item_table = tabs
            end
            return new(class, o, ...)
        end)
        local res = { pcall(show, menu, ...) }
        rawset(TouchMenu, "new", own)
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end
end

function KOnnotation:setLanguage(v)
    G_reader_settings:saveSetting(KEY_LANG, v)
    apply_language(v)
    pcall(name_pink)
    self:refreshNames()
    pcall(self.refreshTab, self)
end

function KOnnotation:init()
    Notice.path = self.path
    if self.path then I18n.setDir(self.path) end
    apply_language(self:setting(KEY_LANG))
    -- O antigo "Nunca" virou uma chave à parte.
    if G_reader_settings:readSetting(KEY_MARGIN_SPACE) == "never" then
        G_reader_settings:saveSetting(KEY_ICONS, false)
        G_reader_settings:delSetting(KEY_MARGIN_SPACE)
    end
    pcall(name_pink)
    pcall(apply_tones) -- a cor da tela pode ter sido ligada ou desligada desde o último livro
    pcall(sync_tones, self.ui)
    pcall(function() require("konnotation/emojifont").leaveFooter(self.ui.view.footer) end)
    -- À noite, nas telas em que é o programa que inverte as cores, a pintura não pode ficar lenta.
    pcall(function() require("konnotation/nightspeed").start(require("device"), UIManager) end)
    if self.ui and self.ui.document then
        local ok, err = pcall(show_tab_in_zen)
        if not ok then logger.warn(TAG, "aba no Zen mode:", err) end
    end
    -- As novidades aparecem ao reiniciar, onde o KOReader abrir (um instante depois, por cima da tela inicial).
    if AUTO_SETUP and self:newsPending() then self:whenFree(function() self:showNews() end) end
    -- A configuração rápida, na primeira vez, também.
    if self:setupPending() then self:whenFree(function() self:firstSetup() end) end
    AVX.setPlugin(self)
    -- A exportação do KOReader com a categoria e o rótulo (os outros plugins carregam neste mesmo instante).
    UIManager:nextTick(function()
        local ok, err = pcall(Names.hookExporter, self.ui and self.ui.exporter, function(file) return self:exportNoter(file) end)
        if not ok then logger.warn(TAG, "exportação:", err) end
    end)
    -- A lista de anotações do ZenOS (o Zen carrega depois de nós: espera um instante).
    UIManager:nextTick(function() pcall(ZAV.install) end)
    self.store = Store.new{
        dirs = { self.path .. "/presets", USER_PRESETS },
        list_dir = list_dir,
        read_file = read_file,
        decode = decode,
        settings = G_reader_settings,
        legacy = function() return self:buildLegacy() end,
    }
    self.store:load()
    plugin_store = self.store
    self.store:installedAt()
    for _i, e in ipairs(self.store.errors) do logger.warn(TAG, "preset ignorado:", e.file, e.reason) end
    -- No livro: aba própria. Na biblioteca: uma linha em Ferramentas que abre os Ajustes.
    if self.ui and self.ui.document and self.ui.menu then
        pcall(extend_reader_menu_order)
        self.ui.menu:registerToMainMenu(self)
    elseif self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end
    if self.ui and self.ui.highlight then
        local ok, err = pcall(self.hookHighlight, self, self.ui.highlight)
        if not ok then logger.warn(TAG, "não consegui ligar o painel neste livro:", err) end
    end
    if self.ui and self.ui.view and self.ui.document then
        local ok, err = pcall(self.hookView, self, self.ui.view)
        if not ok then logger.warn(TAG, "não consegui ligar os disfarces neste livro:", err) end
        -- Toque no símbolo da margem (antes do toque em destaque e da virada de página).
        local ok_z, err_z = pcall(function()
            self.ui:registerTouchZones({
                {
                    id = "konnotation_margin_tap",
                    ges = "tap",
                    screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
                    overrides = { "readerhighlight_tap", "tap_forward", "tap_backward",
                        "readermenu_tap", "readermenu_ext_tap", "readerconfigmenu_tap",
                        "readerconfigmenu_ext_tap", "readerfooter_tap" },
                    handler = function(ges) return self:onMarginTap(ges) end,
                },
            })
        end)
        if not ok_z then logger.warn(TAG, "toque na margem:", err_z) end
    end
    -- As ações "Guia do preset" e "Símbolos das cores" no gerenciador de gestos do KOReader (pra qualquer outro gesto).
    pcall(function()
        require("dispatcher"):registerAction("konnotation_guide", {
            category = "none", event = "KOnnotationGuide", title = tr("guide_action"), reader = true,
        })
        require("dispatcher"):registerAction("konnotation_symbols", {
            category = "none", event = "KOnnotationSymbols", title = tr("sym_action"), reader = true,
        })
    end)
end

-- O que o BookOrbit não devolve quando um livro é apagado e baixado de novo (veja memory.lua).
function KOnnotation:memory()
    if not KOnnotation._memory then
        KOnnotation._memory = Memory.new(require("luasettings"):open(USER_DIR .. "/memoria.lua"))
    end
    return KOnnotation._memory
end

--- Como o livro aberto é reconhecido: o conteúdo do arquivo e, se ele mudou, título com autor.
function KOnnotation:memoryKey()
    local doc = self.ui and self.ui.doc_settings
    if not doc then return end
    local props = doc:readSetting("doc_props") or {}
    local title = props.title and props.title ~= "" and (props.title .. "|" .. (props.authors or "")) or nil
    return doc:readSetting("partial_md5_checksum"), title
end

--- O livro abriu: devolve o preset (se a pasta do livro é nova), o marrom e as figurinhas.
function KOnnotation:recall(anns)
    local doc = self.ui.doc_settings
    local mem = self:memory()
    local b = mem:book(self:memoryKey())
    if not b then return end
    if not doc:readSetting(Memory.KEY_KNOWN) and doc:readSetting(Store.KEY_BOOK) == nil then
        if b.preset then doc:saveSetting(Store.KEY_BOOK, b.preset) end
        doc:saveSetting("konnotation_checked", true) -- já era um livro do plugin, não é Legacy
    end
    local changed = false
    for _i, a in ipairs(anns or {}) do
        if mem:restoreItem(b, a, function(note) return self:stickerOf(note) ~= nil end) then changed = true end
    end
    if changed then self:refreshPage() end
end

--- A categoria e o rótulo guardados nos destaques (names.lua). Só percorre o livro se algum nome mudou.
function KOnnotation:refreshNames()
    local ui = self.ui
    if not (ui and ui.document and ui.doc_settings and ui.annotation) then return end
    local ok, err = pcall(function()
        Names.refresh(self:currentPreset(), ui.annotation.annotations, ui.doc_settings, I18n.lang(), Themes.colorName)
    end)
    if not ok then logger.warn(TAG, "nomes nos destaques:", err) end
end

--- Monta as notas de um livro para a exportação, com os nomes de agora. O livro fechado não é alterado.
function KOnnotation:exportNoter(file)
    local open = self.ui.document and self.ui.document.file
    local preset
    if open and (file == nil or file == open) then
        self:refreshNames()
        preset = self:currentPreset()
    elseif file then
        preset = Names.closedPreset(self.store, require("docsettings"):open(file))
    end
    local lang = I18n.lang()
    local function sticker_text(name) return tr("export_sticker", (name:gsub("%-", " "))) end
    return function(a) return Names.exportNote(preset, a, lang, Themes.colorName, sticker_text) end
end

--- Um destaque mudou. Vindo do BookOrbit (ou de fora), devolve o que faltar; mudado pela pessoa, anota.
function KOnnotation:onAnnotationsModified(args)
    local a = type(args) == "table" and args[1]
    -- Apagou a última figurinha de um lado (ou o destaque dela)? Avisa quando a margem volta. Espera o KOReader
    -- terminar e, se o "desfazer" estiver na tela, espera ele sair: a pessoa pode desfazer.
    UIManager:nextTick(function()
        UIManager:scheduleIn(self._undo_until and math.max(0, self._undo_until - os.time()) or 0, function()
            if not (self.ui and self.ui.document and self.ui.annotation) then return end
            local ok, err = pcall(self.tellStickerRelease, self)
            if not ok then logger.warn(TAG, "margem:", err) end
        end)
    end)
    if type(a) ~= "table" or (args.nb_highlights_added or 0) < 0 then return end
    local ok, err = pcall(function()
        local mem = self:memory()
        local md5, title = self:memoryKey()
        if args.index_modified and not args.kn_own then
            if mem:restoreItem(mem:book(md5, title), a, function(note) return self:stickerOf(note) ~= nil end) then
                self:refreshPage()
            end
        elseif md5 then
            mem:update(md5, a)
        end
    end)
    if not ok then logger.warn(TAG, "memória do livro:", err) end
    local ok_n, err_n = pcall(Names.write, self:currentPreset(), a, I18n.lang(), Themes.colorName)
    if not ok_n then logger.warn(TAG, "nome no destaque:", err_n) end
end

-- Mudou a letra ou a margem: em livros grandes, o KOReader rearruma o texto por partes e, até terminar, usa o lugar
-- antigo dos destaques, que ficam fora das palavras. Aqui eles são medidos de novo a cada parte rearrumada.
local function measure_again(self)
    local view = self.ui.view
    if view and type(view.resetHighlightBoxesCache) == "function" then view:resetHighlightBoxesCache() end
end

function KOnnotation:onDocumentPartiallyRerendered() measure_again(self) end

function KOnnotation:onPageUpdate()
    local rolling = self.ui.rolling
    local parts = type(rolling) == "table" and rolling.nb_partial_rerenderings or nil
    if parts == self._parts_rearranged then return end
    self._parts_rearranged = parts
    measure_again(self)
end
KOnnotation.onPosUpdate = KOnnotation.onPageUpdate

function KOnnotation:onSaveSettings()
    local doc = self.ui and self.ui.doc_settings
    if not doc then return end
    self:shelveSticker()
    self:refreshNames()
    local ok_m, err_m = pcall(self.rememberStickerRelease, self)
    if not ok_m then logger.warn(TAG, "margem:", err_m) end
    local ok, err = pcall(function()
        local md5, title = self:memoryKey()
        local anns = self.ui.annotation and self.ui.annotation.annotations
        local mem = self:memory()
        mem:remember(md5, title, doc:readSetting(Store.KEY_BOOK), anns)
        doc:saveSetting(Memory.KEY_KNOWN, true)
        if lfs.attributes(USER_DIR, "mode") == "directory" then mem:save() end
    end)
    if not ok then logger.warn(TAG, "memória do livro:", err) end
end

function KOnnotation:onReaderReady()
    local anns = self.ui.annotation and self.ui.annotation.annotations
    local ok_r, err_r = pcall(self.recall, self, anns)
    if not ok_r then logger.warn(TAG, "memória do livro:", err_r) end
    local ok, err = pcall(self.store.assignLegacyIfNeeded, self.store, self.ui.doc_settings, anns)
    if not ok then logger.warn(TAG, "verificação do Legacy falhou:", err) end
    self:refreshNames()
    local ok_m, err_m = pcall(self.adjustMargins, self)
    if not ok_m then logger.warn(TAG, "margem:", err_m) end
    pcall(self.checkDuplicates, self)
    local ok_w, err_w = pcall(Meaning.install, self)
    if not ok_w then logger.warn(TAG, "palavra guardada:", err_w) end
    -- Uma janela de cada vez: na primeira vez, só a configuração rápida (ela abre ao reiniciar, no init).
    if not self:setupPending() then
        pcall(self.tellBroken, self)
        pcall(self.offerSymbols, self)
        pcall(self.offerBookPreset, self)
    end
end

--- A configuração rápida ainda não apareceu, ou a pasta koreader/konnotation foi apagada (é o jeito de
-- começar do zero sem computador)?
function KOnnotation:setupPending()
    return AUTO_SETUP and not (G_reader_settings:readSetting(KEY_SETUP_DONE)
        and lfs.attributes(USER_DIR, "mode") == "directory")
end

--- A tela está livre: só a biblioteca, o livro ou outra tela inteira (a inicial do ZenOS), sem janela por cima?
function KOnnotation:screenFree()
    local top = UIManager:getTopmostVisibleWidget()
    if not top or top == self.ui then return true end
    return top.covers_fullscreen == true and top.name ~= "ScreenSaver"
end

--- Abre uma janela nossa que aparece sozinha, sem passar na frente de ninguém: olha de segundo em segundo, por
-- até dez minutos, e só abre com a tela livre. Se não der, ou se a pessoa sair daqui, a próxima tela tenta de novo.
function KOnnotation:whenFree(open)
    local tries = 0
    local function try()
        if self.gone then return end
        tries = tries + 1
        if self:screenFree() then
            local ok, err = pcall(open)
            if not ok then logger.warn(TAG, "janela automática:", err) end
        elseif tries < 600 then
            UIManager:scheduleIn(1, try)
        end
    end
    UIManager:scheduleIn(1, try)
end

--- Primeira vez com o plugin: abre a configuração rápida, na biblioteca ou no livro, onde o KOReader abrir.
function KOnnotation:firstSetup()
    if self.gone or not self:setupPending() then return end -- a pessoa já saiu desta tela: a próxima cuida disso
    if G_reader_settings:readSetting(KEY_SETUP_DONE) then
        local ok, err = pcall(self.startOver, self)
        if not ok then logger.warn(TAG, "recomeçar:", err) end
    end
    self:openSetup(true)
end

function KOnnotation:onCloseWidget()
    self.gone = true
end

--- Tela sem cor: oferece, uma vez só, um símbolo para cada cor (ao concluir a configuração rápida ou, para quem
-- já usava o plugin, ao abrir um livro).
function KOnnotation:offerSymbols()
    if color_screen() or Symbols.current() or G_reader_settings:readSetting(KEY_SYMBOLS_ASKED) then return end
    if self:newsPending() then return end -- uma janela de cada vez: fica para o próximo livro
    self:whenFree(function()
        if G_reader_settings:readSetting(KEY_SYMBOLS_ASKED) then return end
        G_reader_settings:saveSetting(KEY_SYMBOLS_ASKED, true)
        self:openSymbols()
    end)
end

--- A janela dos símbolos das cores: a legenda (qual símbolo é de qual cor), o conjunto, ligar e desligar.
-- Abre pelo menu Cores e acessibilidade, por um gesto e, em tela sem cor, sozinha uma vez.
function KOnnotation:openSymbols(touchmenu)
    local Offer = require("konnotation/symbols_offer")
    local now = Symbols.current()
    self:showWindow(Offer:new{
        plugin = self,
        highlight = self.ui and self.ui.highlight,
        lang = I18n.lang(),
        on = now ~= nil,
        set = now or Symbols.SETS[1],
        has_color = color_screen(),
        on_choose = function(set)
            if set == Symbols.current() then return end
            if set then G_reader_settings:saveSetting(Symbols.KEY, set)
            else G_reader_settings:delSetting(Symbols.KEY) end
            apply_tones()
            sync_tones(self.ui)
            self:applyChanges()
            if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
        end,
    })
end

--- A janela dos temas de cores: a lista e a prévia de cada um.
function KOnnotation:openThemes(touchmenu)
    self.store:load()
    sync_tones(self.ui)
    local book = self.ui and self.ui.document and self:currentPreset()
    local Window = require("konnotation/themes_window")
    local base = ColorSync.cleanBase(base_tone)
    self:showWindow(Window:new{
        plugin = self,
        highlight = self.ui and self.ui.highlight,
        lang = I18n.lang(),
        store = self.store,
        default_id = self.store:defaultId(),
        book_id = book and book.id ~= Store.LEGACY_ID and book.id or nil,
        base = base,
        symbols_on = Symbols.current() ~= nil,
        on_choose = function(id, order)
            Themes.choose(id, order, base)
            apply_tones()
            sync_tones(self.ui)
            self:applyChanges()
            if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
        end,
    })
end

--- Ação do gerenciador de gestos do KOReader.
function KOnnotation:onKOnnotationSymbols()
    if self.ui and self.ui.document then self:openSymbols() end
    return true
end

--- Chegou na pasta um preset com as mesmas configurações de outro que a pessoa já tem
--- (por exemplo, alguém compartilhou um preset que ela já tinha)? Pergunta se apaga o repetido.
--- Os ids já vistos ficam guardados, pra perguntar uma vez só.
function KOnnotation:checkDuplicates()
    self.store:load()
    local known = G_reader_settings:readSetting(KEY_KNOWN_PRESETS)
    local now = {}
    for _i, id in ipairs(self.store.order) do now[id] = true end
    G_reader_settings:saveSetting(KEY_KNOWN_PRESETS, now)
    if type(known) ~= "table" then return end -- primeira vez: só anota o que existe
    for _i, d in ipairs(self.store:duplicates()) do
        -- O novo é o que ainda não tinha sido visto (pode ser qualquer um dos dois).
        local new, old
        if not known[d.id] then new, old = d.id, d.same_as
        elseif not known[d.same_as] and self.store:fromUserFolder(d.same_as) then new, old = d.same_as, d.id end
        if new then
            local p, other = self.store:get(new), self.store:get(old)
            local path = self.store.source[new]
            UIManager:show(ConfirmBox:new{
                text = T(tr("dup_text"), Preset.text(p.name, I18n.lang()), Preset.text(other.name, I18n.lang())),
                ok_text = tr("dup_delete"),
                cancel_text = tr("dup_keep"),
                ok_callback = function()
                    os.remove(path)
                    self.store:load()
                end,
            })
            return -- uma pergunta de cada vez; as outras ficam pra próxima abertura
        end
    end
end

--- Um preset da pessoa não abre (arquivo incompleto, por exemplo)? Avisa, uma vez para cada arquivo, que ele ficou
-- de fora. Se for consertado e estragar de novo, avisa de novo.
function KOnnotation:tellBroken()
    if self:newsPending() then return end -- uma janela de cada vez: fica para o próximo livro
    local told = G_reader_settings:readSetting(KEY_BROKEN_PRESETS)
    local new, now = Store.newlyBroken(self.store.errors, USER_PRESETS, told)
    if #new == 0 then
        if told and next(told) then G_reader_settings:saveSetting(KEY_BROKEN_PRESETS, now) end
        return
    end
    self:whenFree(function()
        G_reader_settings:saveSetting(KEY_BROKEN_PRESETS, now)
        local shown = {}
        for i = 1, math.min(#new, 5) do shown[i] = "• " .. new[i] end
        if #new > 5 then shown[6] = "• +" .. (#new - 5) end
        UIManager:show(InfoMessage:new{ text = tr("preset_broken", table.concat(shown, "\n")) })
    end)
end

--- Mostra uma janela por cima do livro.
-- A tela pisca do jeito escolhido em "Piscar a tela": só na área da janela (padrão),
-- a tela toda, ou nada. Cores vão com dithering, pra ficarem limpas em tela colorida.
-- No Kindle, o menu do topo às vezes redesenha o livro depois que a janela abriu, e ela
-- ficava "por trás". Por isso, um instante depois a janela é redesenhada de novo (sem piscar).
local function show_window(widget, mode)
    mode = mode or "flashui"
    widget.flash_mode = mode
    if mode == "full" then
        UIManager:show(widget, "full")
    else
        UIManager:show(widget, function() return mode, widget.dimen, true end)
    end
    UIManager:scheduleIn(0.4, function()
        local shown = UIManager.isWidgetShown and UIManager:isWidgetShown(widget)
        if UIManager.isWidgetShown == nil then shown = not widget.closed end
        if shown then UIManager:setDirty(widget, function() return "ui", widget.dimen, true end) end
    end)
end

--- Pasta dos ícones da pessoa (criada se ainda não existir).
function KOnnotation:userIconsDir()
    local util = require("util")
    pcall(util.makePath, USER_ICONS)
    return USER_ICONS
end

--- "+ meu": explica o formato e deixa escolher um arquivo de ícone para a margem.
-- Da pasta koreader/konnotation/icons o preset guarda "my:nome.svg"; de outra pasta,
-- o caminho inteiro ("file:/caminho/nome.svg"). Nada é copiado.
function KOnnotation:chooseMyIcon(slot, touchmenu)
    local dir = self:userIconsDir()
    UIManager:show(ConfirmBox:new{
        text = tr("s8_my_icon_help", (dir:gsub("^.*/koreader/", "koreader/"))),
        ok_text = tr("s8_my_icon_pick"),
        cancel_text = tr("cancel"),
        ok_callback = function()
            local ok, PathChooser = pcall(require, "ui/widget/pathchooser")
            if not ok then return end
            UIManager:show(PathChooser:new{
                select_directory = false,
                select_file = true,
                path = lfs.attributes(dir, "mode") == "directory" and dir or G_reader_settings:readSetting("lastdir") or "/",
                file_filter = function(f) return f:match("%.[Ss][Vv][Gg]$") ~= nil or f:match("%.[Pp][Nn][Gg]$") ~= nil end,
                onConfirm = function(path)
                    local name = path:match("([^/]+)$") or ""
                    local icon
                    if path == dir .. "/" .. name and Preset.validIcon("my:" .. name) then
                        icon = "my:" .. name
                    elseif Preset.validIcon("file:" .. path) then
                        icon = "file:" .. path
                    end
                    if not icon then
                        UIManager:show(InfoMessage:new{ text = tr("s8_my_icon_failed"), timeout = 3 })
                        return
                    end
                    Draw.freeCache()
                    self:editPreset(function(m) m:setMargin(slot, { kind = "icon", icon = icon }) end, touchmenu)
                end,
            })
        end,
    })
end


function KOnnotation:showWindow(widget)
    show_window(widget, "flashui")
end

--- Há novidades para mostrar? Só para quem já usava uma versão anterior. Quem instala agora, ou apagou a pasta
-- koreader/konnotation para começar do zero, vê só a configuração rápida.
function KOnnotation:newsPending()
    if not G_reader_settings:readSetting(KEY_SETUP_DONE) or lfs.attributes(USER_DIR, "mode") ~= "directory" then
        G_reader_settings:saveSetting(KEY_NEWS, NEWS_ID)
        return false
    end
    return (tonumber(G_reader_settings:readSetting(KEY_NEWS)) or 0) < NEWS_ID
end

function KOnnotation:showNews(again)
    if not again and not self:newsPending() then return end
    local News = require("konnotation/news")
    -- Quem já viu o guia da 0.10.0 vê só uma tela, com o que mudou desde então.
    local brief = not again and (tonumber(G_reader_settings:readSetting(KEY_NEWS)) or 0) == NEWS_ID - 1
    G_reader_settings:saveSetting(KEY_NEWS, NEWS_ID)
    self.store:load()
    local base = ColorSync.cleanBase(base_tone)
    local book = self.ui and self.ui.document and self:currentPreset()
    self:showWindow(News:new{
        plugin = self, store = self.store, lang = I18n.lang(), base = base, brief = brief,
        highlight = self.ui and self.ui.highlight,
        preset_id = book and book.id ~= Store.LEGACY_ID and book.id or self.store:defaultId(),
        options = { symbols = Symbols.current() or false },
        in_book = self.ui ~= nil and self.ui.document ~= nil,
        has_color = color_screen(),
        floatdict = Meaning.floatdict(self.ui) ~= nil,
        on_symbols = function(set)
            G_reader_settings:saveSetting(KEY_SYMBOLS_ASKED, true) -- já escolheu aqui: não pergunta de novo
            if set then G_reader_settings:saveSetting(Symbols.KEY, set) else G_reader_settings:delSetting(Symbols.KEY) end
            apply_tones()
            sync_tones(self.ui)
            self:applyChanges()
        end,
        on_theme = function(id)
            Themes.choose(id, nil, base)
            apply_tones()
            sync_tones(self.ui)
            self:applyChanges()
        end,
        on_setup = function() UIManager:nextTick(function() self:openSetup() end) end,
    })
end

--- Abre a configuração rápida. Nada muda até "Concluir".
function KOnnotation:openSetup(first_run)
    G_reader_settings:saveSetting(KEY_SETUP_DONE, true)
    pcall(util.makePath, USER_DIR) -- a pasta da pessoa (apagar ela = começar do zero)
    local Setup = require("konnotation/setup")
    self.store:load()
    local how, ko_only = Meaning.selectMode(self)
    self:showWindow(Setup:new{
        plugin = self,
        store = self.store,
        highlight = self.ui and self.ui.highlight,
        lang = I18n.lang(),
        first_run = first_run,
        wide = true,
        screen = first_run and 1 or 2, -- quem refaz já conhece as boas-vindas
        options = {
            margin_space = self:setting(KEY_MARGIN_SPACE),
            extra_av = self:setting(KEY_EXTRA_AV),
            sticker_sides = self:stickerSidesAll(),
            select_mode = not ko_only and how or nil, -- a do KOReader que não existe aqui só muda se a pessoa escolher
            more_open = self:setting(KEY_MORE_OPEN) == true,
            -- Na primeira vez, em tela sem cor, os símbolos já vêm sugeridos.
            symbols = Symbols.current() or (first_run and not color_screen() and Symbols.SETS[1]) or false,
        },
        user_dir = USER_PRESETS,
        on_finish = function(preset_id, options) self:finishSetup(preset_id, options) end,
    })
end

--- Textos de apoio do preset em uso (o do livro; se for o Legacy, o padrão). Grava só o preset, sem mexer nas opções.
function KOnnotation:openSupportTexts(slot, guide_tab)
    self.store:load()
    local p = self:currentPreset()
    local id = p and p.id
    if not id or id == Store.LEGACY_ID then id = self.store:defaultId() end
    pcall(util.makePath, USER_DIR)
    local Setup = require("konnotation/setup")
    self:showWindow(Setup:new{
        plugin = self,
        store = self.store,
        highlight = self.ui and self.ui.highlight,
        lang = I18n.lang(),
        adjust = true,
        support_only = true,
        preset_id = id,
        start_slot = slot,
        options = {},
        user_dir = USER_PRESETS,
        on_finish = function()
            self:applyChanges()
            UIManager:show(InfoMessage:new{ text = tr("sup_saved"), timeout = 2 })
        end,
    })
end

--- Abre o guia do preset. draft: o rascunho da configuração rápida (opcional); sem ele, o preset do livro.
function KOnnotation:openGuide(draft, tab)
    -- Sem rascunho (lendo um livro): a visão geral do preset, que mostra e edita tudo.
    if not draft then return self:openSupportTexts() end
    local p
    if draft then p = require("konnotation/preset").normalize(draft) end
    p = p or self:currentPreset()
    if not p then return end
    local Guide = require("konnotation/guide")
    self:showWindow(Guide:new{
        plugin = self,
        preset = p,
        tab = tab,
        editable = draft == nil,
        highlight = self.ui and self.ui.highlight,
        lang = I18n.lang(),
    })
end

--- "Concluir": grava o que foi escolhido e redesenha o livro.
function KOnnotation:finishSetup(preset_id, o)
    local function put(key, v)
        if v == nil then G_reader_settings:delSetting(key) else G_reader_settings:saveSetting(key, v) end
    end
    put(KEY_MARGIN_SPACE, o.margin_space)
    put(KEY_EXTRA_AV, o.extra_av)
    -- Vale para as próximas figurinhas: nenhuma margem muda só por concluir.
    if o.sticker_sides then self:saveStickerSidesAll(o.sticker_sides) end
    -- O que vier vazio fica como estava (quem fecha e usa o padrão não escolheu nada disso).
    if o.more_open ~= nil then put(KEY_MORE_OPEN, o.more_open or nil) end
    if o.select_mode and o.select_mode ~= Meaning.selectMode(self) then Meaning.setSelectMode(self, o.select_mode) end
    if o.symbols ~= nil then
        G_reader_settings:saveSetting(KEY_SYMBOLS_ASKED, true) -- já escolheu: a janela dos símbolos não abre depois
        if (o.symbols or nil) ~= Symbols.current() then
            put(Symbols.KEY, o.symbols or nil)
            apply_tones()
            sync_tones(self.ui)
        end
    end
    self.store:load()
    if preset_id then self.store:setDefault(preset_id) end
    self._icon_cache = nil
    Draw.freeCache()
    pcall(self.adjustMargins, self)
    self:refreshPage()
    pcall(self.offerSymbols, self)
end

--- Outro plugin está instalado? Procura na pasta onde este está e na pasta de plugins da pessoa.
-- (Pelo texto do caminho: a pasta deste plugin pode ser um atalho.)
function KOnnotation:pluginInstalled(name)
    local dirs = { (self.path or ""):match("^(.*)/[^/]+/*$") or "plugins", DataStorage:getDataDir() .. "/plugins" }
    for _i, dir in ipairs(dirs) do
        if lfs.attributes(dir .. "/" .. name .. ".koplugin", "mode") == "directory" then return true end
    end
    return false
end

--- Versão de outro plugin (lida do _meta.lua dele), ou nil.
function KOnnotation:pluginVersion(name)
    local dirs = { (self.path or ""):match("^(.*)/[^/]+/*$") or "plugins", DataStorage:getDataDir() .. "/plugins" }
    for _i, dir in ipairs(dirs) do
        local fn = loadfile(dir .. "/" .. name .. ".koplugin/_meta.lua")
        if fn then
            -- Roda o _meta.lua sem carregar nada: qualquer require devolve um "tradutor" de mentira.
            local id = function(x) return x end
            local stub = setmetatable({}, { __call = function(_s, x) return x end, __index = function() return id end })
            setfenv(fn, setmetatable({ require = function() return stub end }, { __index = _G }))
            local ok, meta = pcall(fn)
            if ok and type(meta) == "table" and meta.version then return tostring(meta.version) end
        end
    end
end

--- Mostra se os extras estão ligados no Annotation Viewer e na lista do Zen, e o preset do
--- livro aberto (pra descobrir por que a categoria e o rótulo não aparecem).
function KOnnotation:showExtrasCheck()
    local AVX = require("konnotation/av")
    local ok_z, ZAV = pcall(require, "konnotation/zenav")
    local function status(st, installed)
        if not installed then return tr("check_not_installed") end
        if self:setting(KEY_EXTRA_AV) == false then return tr("check_off") end
        local v = st and st.status
        if v == "on" then return tr("check_on") end
        if v == nil then return tr("check_not_seen") end
        return tr("check_problem") .. " (" .. v .. ")"
    end
    local lines = {}
    lines[#lines + 1] = tr("plugin_name") .. " " .. self:versionText()
    local av_v = self:pluginVersion("annotationsviewer")
    lines[#lines + 1] = I18n.pair("Annotations Viewer" .. (av_v and (" " .. av_v) or ""),
        status(AVX.state, self:pluginInstalled("annotationsviewer")))
    local zen_v = self:pluginVersion("zenos") or self:pluginVersion("zen_ui")
    lines[#lines + 1] = I18n.pair("ZenOS" .. (zen_v and (" " .. zen_v) or ""),
        status(ok_z and ZAV.state, self:pluginInstalled("zenos") or self:pluginInstalled("zen_ui")))
    local doc = self.ui and self.ui.doc_settings
    if doc then
        local id = doc:readSetting(Store.KEY_BOOK)
        local p = self.store:bookPreset(doc)
        if id == Store.LEGACY_ID or not p then
            lines[#lines + 1] = tr("check_book_legacy")
        else
            lines[#lines + 1] = tr("check_book_preset", Preset.text(p.name, I18n.lang()) or p.id)
        end
        local n = Memory.unknownColors(self.ui.annotation and self.ui.annotation.annotations)
        lines[#lines + 1] = n > 0 and tr("check_colors_lost", n) or tr("check_colors_ok")
    end
    lines[#lines + 1] = tr("check_folder", tostring(self.path))
    UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n\n") })
end

--- O preset "Legacy" com os nomes de estilo e de cor que o KOReader mostra agora.
function KOnnotation:buildLegacy()
    local colors = {}
    local h = self.ui and self.ui.highlight
    local ok, list = false, nil
    if h then ok, list = pcall(h.getHighlightColorList, h) end
    -- Em algumas versões do KOReader a lista traz só as cores (sem nome e id): aí usa a lista de nomes.
    if ok and type(list) == "table" then
        for _i, c in ipairs(list) do
            if type(c) == "table" and type(c[2]) == "string" then colors[#colors + 1] = { id = c[2], name = c[1] } end
        end
    end
    if #colors == 0 then
        for _i, e in ipairs(ReaderHighlight.highlight_colors or {}) do
            if type(e) == "table" and type(e[2]) == "string" then colors[#colors + 1] = { id = e[2], name = e[1] } end
        end
    end
    local styles = { tr("style_lighten"), tr("style_underscore"), tr("style_strikeout"), tr("style_invert") }
    return Legacy.build(styles, colors, tr("legacy_name"))
end

function KOnnotation:currentPreset()
    local p = self.store:bookPreset(self.ui and self.ui.doc_settings)
    if not p then
        self.store:load()
        p = self.store:bookPreset(self.ui and self.ui.doc_settings)
    end
    return p
end

-- Ícones dos botões --------------------------------------------------------------------
-- 1) os da pessoa: koreader/icons/konnotation/<id>.svg (ou .png)
-- 2) os do pacote de ícones da interface (ZenOS, SimpleUI, Aleph, Icon Pack Manager ou
--    qualquer outra que troque os ícones do KOReader), quando o pacote tem esse ícone
-- 3) os que vêm com o plugin (Phosphor, licença MIT)
local BUNDLED = {
    note = "ui-note-pencil", pin = "ui-push-pin", trash = "ui-trash", more = "ui-dots-three-vertical",
    sticker = "ui-sticker", -- Phosphor
}
-- Nomes que os pacotes de ícones costumam usar para cada botão, na ordem de preferência.
-- Os primeiros são os do menu de destaque do Zen (o "editar" é a nota dele); depois vêm
-- os nomes do próprio KOReader, que é o que as outras interfaces trocam.
local PACK_NAMES = {
    dictionary = { "lookup.dictionary", "dictionary" },
    search = { "lookup.search", "appbar.search", "search" },
    note = { "edit", "note" },
    pin = { "pin" },
    trash = { "trash", "delete" },
    more = { "more_vertical", "more" },
}

--- Arquivo do ícone pelo pacote de ícones do Zen (o pacote escolhido, completado pelo
-- Solar quando falta algum), como o Zen faz no menu dele. nil sem Zen.
local function zen_icon_file(name)
    if not package.loaded["common/plugin_root"] then return nil end
    local ok, path = pcall(function()
        local root = require("common/plugin_root")
        local packs = require("common/icon_packs")
        return packs.resolve(name, root .. "/icons/")
    end)
    if ok and type(path) == "string" and lfs.attributes(path, "mode") == "file" then return path end
end

--- Arquivo que o KOReader usaria hoje para um nome de ícone (já com o que a interface trocou).
local function koreader_icon_file(name)
    local ok, w = pcall(IconWidget.new, IconWidget, { icon = name, width = 4, height = 4 })
    if not ok or not w then return nil end
    local file = w.file
    pcall(w.free, w)
    if type(file) == "string" and not file:find("icon%-not%-found") then return file end
end


--- O arquivo vem de um pacote (e não dos ícones que já vêm com o KOReader)?
local function from_pack(file)
    return not file:find("^resources/") and not file:find("/resources/icons/")
end

--- Arquivo do pacote de ícones da interface para um botão; nil se o pacote não tiver.
local function pack_icon_file(id)
    for _i, name in ipairs(PACK_NAMES[id] or {}) do
        local f = zen_icon_file(name)
        if f then return f end
        f = koreader_icon_file(name)
        if f and from_pack(f) then return f end
    end
end

function KOnnotation:iconFor(id)
    self._icon_cache = self._icon_cache or {}
    if self._icon_cache[id] then return self._icon_cache[id] end
    local spec
    for _i, ext in ipairs({ ".svg", ".png" }) do
        local f = DataStorage:getDataDir() .. "/icons/konnotation/" .. id .. ext
        if lfs.attributes(f, "mode") == "file" then spec = { id = id, file = f } break end
    end
    if not spec then
        local f = pack_icon_file(id)
        if f then spec = { id = id, file = f } end
    end
    if not spec then spec = { id = id, file = self.path .. "/icons/" .. BUNDLED[id] .. ".svg" } end
    self._icon_cache[id] = spec
    return spec
end

--- O "fixar página" do Zen (o alfinete do menu de destaque dele); nil sem esse recurso.
local function zen_references(ui)
    if not package.loaded["common/plugin_root"] then return nil end
    local ok, R = pcall(require, "modules/reader/references")
    if ok and type(R) == "table" and type(R.enabled) == "function" and type(R.setPin) == "function"
            and type(R.isPinned) == "function" and type(R.selectionPage) == "function" then
        local ok2, on = pcall(R.enabled, ui)
        if ok2 and on then return R end
    end
end

-- Ajudantes de destaque ----------------------------------------------------------------
local function annotations(h)
    return h.ui and h.ui.annotation and h.ui.annotation.annotations or {}
end

local function index_of(h, item)
    for i, a in ipairs(annotations(h)) do if a == item then return i end end
end

-- Devolve true se o KOReader já avisou da mudança (as versões novas avisam em applyHighlightChanges).
local function redraw(h, item)
    -- O KOReader guarda os retângulos da página com o estilo antigo: limpa para redesenhar.
    if h.view and type(h.view.resetHighlightBoxesCache) == "function" then
        pcall(h.view.resetHighlightBoxesCache, h.view)
    end
    if type(h.applyHighlightChanges) == "function" then
        local ok, err = pcall(h.applyHighlightChanges, h, item)
        if ok then return true end
        logger.warn(TAG, "applyHighlightChanges:", err)
    end
    UIManager:setDirty(h.dialog, "ui")
end

--- A pessoa mudou um destaque que já existia (cor, estilo, figurinha): avisa o KOReader, que anota a
-- data da mudança. É por essa data que o BookOrbit e o AnnotationSync sabem o que levar.
function KOnnotation:itemChanged(item)
    self.ui:handleEvent(Event:new("AnnotationsModified", { item }))
end

local function save_last(slot, color)
    G_reader_settings:saveSetting(KEY_LAST, { slot = slot, color = color })
end

--- A combinação marcada (✓) quando o painel abre: a última usada, se ainda existir no preset.
local function initial_choice(preset)
    local last = G_reader_settings:readSetting(KEY_LAST)
    if type(last) == "table" then
        local t = preset.types[last.slot]
        if t and t.enabled and t.label_by_id[last.color] then return { slot = last.slot, color = last.color } end
    end
    for _i, t in ipairs(Preset.enabledTypes(preset)) do
        if t.labels[1] then return { slot = t.slot, color = t.labels[1].id } end
    end
end

--- Um destaque que já existe exatamente no mesmo trecho, com o mesmo estilo e cor.
local function same_pos(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    return a.page == b.page and a.x == b.x and a.y == b.y
end
local function find_same(h, sel, drawer, color)
    if not (sel and sel.pos0 and sel.pos1) then return nil end
    for _i, a in ipairs(annotations(h)) do
        if a.drawer == drawer and a.color == color and same_pos(a.pos0, sel.pos0) and same_pos(a.pos1, sel.pos1) then
            return a
        end
    end
end

--- Devolve um destaque apagado (desfazer).
local function readd(h, item)
    local index = h.ui.annotation:addItem(item)
    if h.ui.paging then
        quiet(h.writePdfAnnotation, h, "save", item)
        if item.note then pcall(h.writePdfAnnotation, h, "content", item, item.note) end
    end
    -- kn_own: foi a pessoa, pelo painel (veja onAnnotationsModified)
    local args = { item, index_modified = index, kn_own = true }
    if item.note then args.nb_notes_added = 1 else args.nb_highlights_added = 1 end
    h.ui:handleEvent(Event:new("AnnotationsModified", args))
    UIManager:setDirty(h.dialog, "ui")
    return index
end

--- Botões do menu de destaque do KOReader que o painel já tem: ficam fora do "Outros".
local PANEL_HAS = { ["01_select"] = true, ["02_highlight"] = true, ["04_add_note"] = true }
-- Os que já são do KOReader; o resto é de outro plugin (como o X-Ray).
local KOREADER_OWN = { copy = true, wikipedia = true, dictionary = true, translate = true, search = true,
    select = true, share_text = true, view_html = true, user_dict = true, follow_link = true, generate_qr_code = true,
    ["0_make_handmade_toc_item"] = true }
local PIN = "zen_pin" -- o "Fixar página" do Zen, que não vem do menu de destaque
local EXTEND = "extend" -- "Estender trecho", nosso
local MAX_TEXT = 24   -- um nome maior que isso só sai de "Outros" se a pessoa pedir

--- Os botões extras (os de outros plugins e os do KOReader que o painel não tem), na ordem da pessoa.
-- Precisa de h.selected_text.
-- Vão direto no "Mais" os que a pessoa marcou, até encher duas linhas (depende do texto e da tela).
-- @param draft  só há uma seleção: entra também o "Selecionar" do KOReader (trecho em várias páginas)
-- @return os que ficam direto no "Mais", os que ficam em "Outros" e todos; cada um é
--         { key, text, want } com `button` (do menu de destaque) ou `action` (ação do nosso painel)
local function extra_buttons(h, index, draft)
    local found = {}
    if zen_references(h.ui) then found[PIN] = { key = PIN, action = "pin", text = tr("panel_pin"), rank = "0" } end
    if not draft then found[EXTEND] = { key = EXTEND, action = "extend", text = tr("panel_extend"), rank = "00" } end
    for key, fn in pairs(type(h._highlight_buttons) == "table" and h._highlight_buttons or {}) do
        if (not PANEL_HAS[key] or draft and key == "01_select") and type(fn) == "function" then
            local ok, b = pcall(fn, h, index)
            if ok and type(b) == "table" and b.text and b.enabled ~= false then
                local show = true
                if b.show_in_highlight_dialog_func then
                    local ok2, res = pcall(b.show_in_highlight_dialog_func)
                    show = ok2 and res and true or false
                end
                local own = KOREADER_OWN[tostring(key):match("^%d+_(.*)$") or key]
                if show then
                    found[key] = { key = key, text = b.text, button = b, own = own, rank = (own and "2" or "1") .. tostring(key) }
                end
            end
        end
    end
    local saved = G_reader_settings:readSetting(KEY_MORE) or {}
    local place = {}
    for i, key in ipairs(saved.order or {}) do place[key] = i end
    local all = {}
    for _key, e in pairs(found) do all[#all + 1] = e end
    -- Sem lugar guardado (um plugin novo, por exemplo): depois dos outros, na ordem de fábrica.
    table.sort(all, function(a, b)
        local pa, pb = place[a.key] or math.huge, place[b.key] or math.huge
        if pa ~= pb then return pa < pb end
        return a.rank < b.rank
    end)
    -- Enquanto a pessoa não arruma os botões, todos nascem fora de "Outros". O que não couber vai para lá,
    -- de trás para a frente: os nossos, os de outros plugins, os mais usados do KOReader e o resto.
    -- Um nome muito comprido ocuparia uma linha quase inteira: ele fica por último.
    local USED = { dictionary = 1, translate = 2, wikipedia = 3, search = 4, copy = 5 }
    local fresh = not saved.direct and not saved.order
    if fresh then
        for _i, e in ipairs(all) do
            local name = tostring(e.key):match("^%d+_(.*)$") or e.key
            e.turn = (e.key == EXTEND and 0 or e.key == PIN and 1 or not e.own and 2 or 10 + (USED[name] or 9))
                + (#e.text > MAX_TEXT and 100 or 0)
        end
        table.sort(all, function(x, y)
            if x.turn ~= y.turn then return x.turn < y.turn end
            return x.rank < y.rank
        end)
    end
    local direct, rest, texts = {}, {}, {}
    for _i, e in ipairs(all) do
        e.want = saved.direct and saved.direct[e.key]
        if e.want == nil then e.want = fresh or not e.own and #e.text <= MAX_TEXT end
        if e.want then texts[#texts + 1] = e.text end
    end
    local room = Panel.fitMore(texts, tr("panel_others"), #texts < #all)
    for _i, e in ipairs(all) do
        local to = e.want and #direct < room and direct or rest
        to[#to + 1] = e
    end
    return direct, rest, all
end

--- Um destaque que já existe vira a "seleção" do KOReader, pros botões de outros plugins
-- (que leem h.selected_text) funcionarem nele.
local function as_selection(h, item)
    if type(item) ~= "table" then return end
    if h.selected_text and h.selected_text.text == item.text then return end
    h.selected_text = { text = item.text, pos0 = item.pos0, pos1 = item.pos1, datetime = item.datetime }
end

--- Para usar um botão num destaque que já existe: solta a palavra que estava segurada e empresta o destaque.
-- Sem soltar, o próximo toque na página faria o KOReader procurar as caixas da palavra, que o destaque não tem.
local function lend_selection(h, item)
    if type(item) ~= "table" then return end
    if h.hold_pos then pcall(h.clear, h) end
    as_selection(h, item)
    h._kn_lent = true -- o próximo h:clear() devolve (veja hookHighlight)
end

--- As palavras do trecho e as vizinhas da ponta que mudou (side 0 = começo, 1 = fim), para mostrar no painel.
local function around(h, it, side)
    if h.ui.rolling then
        local ok, before, text, after = pcall(require("konnotation/adjust").context, { highlight = h, item = it })
        if ok then return { side = side, before = before, text = text, after = after } end
        return
    end
    -- Em PDF: estica uma cópia algumas palavras para fora e vê o que entrou.
    local text = util.cleanupSelectedText(it.text or "")
    local copy = {}
    for k, v in pairs(it) do copy[k] = v end
    copy.pos0, copy.pos1 = util.tableDeepCopy(it.pos0), util.tableDeepCopy(it.pos1)
    copy.pboxes = it.pboxes and util.tableDeepCopy(it.pboxes)
    for _i = 1, 4 do pcall(h.updateHighlightPaging, h, copy, side, side == 0 and -1 or 1) end
    local wide = util.cleanupSelectedText(copy.text or "")
    local extra = ""
    if side == 0 and wide:sub(-#text) == text then extra = wide:sub(1, #wide - #text)
    elseif side == 1 and wide:sub(1, #text) == text then extra = wide:sub(#text + 1) end
    return { side = side, before = side == 0 and extra or "", text = text, after = side == 1 and extra or "" }
end

--- Desenha na página uma seleção que ainda não virou destaque.
-- @return a página, se o desenho precisa ser tirado depois (no EPUB, h:clear() tira)
local function draw_selection(h, sel, hold)
    local page
    local doc = h.ui.document
    if h.ui.rolling then
        pcall(doc.clearSelection, doc)
        pcall(doc.getTextFromXPointers, doc, sel.pos0, sel.pos1, true)
    else
        page = (h.hold_pos or hold) and (h.hold_pos or hold).page
        local boxes = sel.sboxes or sel.pboxes
        if page and boxes and h.view and h.view.highlight then h.view.highlight.temp[page] = boxes end
    end
    UIManager:setDirty(h.dialog, "ui")
    return page
end

--- O começo do destaque mudou: ele pode ter passado na frente de outro, e a lista fica na ordem do livro.
local function in_book_order(h, item)
    local ann = h.ui.annotation
    local index = index_of(h, item)
    if not index or type(ann.getInsertionIndex) ~= "function" then return end
    table.remove(ann.annotations, index)
    local ok, place = pcall(ann.getInsertionIndex, ann, item)
    table.insert(ann.annotations, ok and type(place) == "number" and place or index, item)
end

-- O painel -----------------------------------------------------------------------------
-- Abre de dois jeitos:
--   o.sel  um trecho recém-selecionado (botão "Destacar" do menu do KOReader ou do Zen).
--          Com "Ao tocar fora: salvar com a última" (padrão), o destaque já é salvo ao abrir,
--          com a última combinação, e o painel fica pra conferir e trocar.
--          Com o.draft (painel direto ao selecionar), nada é marcado até a pessoa tocar num
--          rótulo: abre na última categoria usada e, enquanto isso, continua só uma seleção.
--   o.item um destaque que já existe. Com nota, abre na forma "consultar" (a nota pra ler);
--          sem nota, na forma "marcar".
-- A forma "anotar" é a janela de nota (openNoteEditor).
function KOnnotation:openPanel(h, o)
    sync_tones(self.ui)
    local preset = self:currentPreset()
    if not preset then return false, "nenhum preset" end
    self:stopExtend()
    local item = o.item
    local sel, hold
    local keep_last = true
    local choice, tab
    if item then
        if type(item) ~= "table" or not item.drawer then return false, "não é um destaque" end
        local slot = Preset.SLOT_OF_DRAWER[item.drawer]
        local t = slot and preset.types[slot]
        choice = { slot = slot, color = Palette.ALIAS[item.color] or item.color }
        -- Se a categoria deste destaque está desligada no preset, abre na primeira aba ligada.
        tab = (t and t.enabled) and slot or nil
        if not tab then
            local first = Preset.enabledTypes(preset)[1]
            tab = first and first.slot
        end
    else
        if h.hold_pos and not h.selected_text then pcall(h.highlightFromHoldPos, h) end
        sel, hold = h.selected_text, h.hold_pos
        if not (sel and sel.pos0 and sel.pos1) then return false, "sem seleção" end
        keep_last = true -- tocar fora salva com a última escolha
        choice = initial_choice(preset)
        if o.draft then tab, choice, keep_last = choice and choice.slot, nil, false end
    end
    local panel
    local reused -- o trecho já tinha um destaque igual: ele não é deste painel, então não some ao desfazer
    local extend = o.extend
    local temp_page -- página da seleção que o plugin redesenhou ao tirar a cor

    local function drop_temp()
        if temp_page and h.view and h.view.highlight and h.view.highlight.temp then
            h.view.highlight.temp[temp_page] = nil
        end
        temp_page = nil
    end

    local function restore_selection()
        if sel and not h.selected_text then h.selected_text, h.hold_pos = sel, h.hold_pos or hold end
    end

    -- Marca (ou troca) a categoria e a cor.
    local function commit(slot, color)
        if not slot then return end
        drop_temp()
        local drawer = Preset.DRAWERS[slot]
        save_last(slot, color)
        if item then
            return self:setStyle(h, item, drawer, color)
        end
        local before = #annotations(h)
        item = self:saveSelection(h, sel, hold, drawer, color, extend)
        reused = item ~= nil and #annotations(h) == before
    end

    -- Garante que existe um destaque (pra nota, ajustar, fixar): marca com o que está escolhido.
    local function ensure()
        if not item then
            local c = (panel and panel.choice) or initial_choice(preset)
            if c then commit(c.slot, c.color) end
        end
        return item
    end

    -- Volta ao estado "só seleção".
    local function discard()
        if item then
            local i = index_of(h, item)
            if i and not reused then pcall(h.deleteHighlight, h, i) end
            item = nil
        end
        restore_selection()
    end

    -- O trecho aparece selecionado na página, como antes de marcar.
    local function show_selection()
        temp_page = draw_selection(h, sel, hold)
    end
    local actions -- antes da tabela: "Outros" chama as ações daqui
    actions = {
        -- Figurinha: escolher e colar; se o destaque já tem uma, abre o cartão dela.
        sticker = function()
            if item and self:stickerOf(item.note) then
                panel:close()
                local saved = item
                UIManager:nextTick(function() self:editSticker(h, saved) end)
                return
            end
            self:pickSticker(function(pack, image)
                local saved = ensure()
                panel:close()
                -- Espera a página ser pintada: é ela que diz onde está o trecho.
                if saved then UIManager:scheduleIn(0.1, function() self:placeNewSticker(h, saved, pack, image) end) end
            end)
        end,
        note = function()
            ensure()
            panel:close()
            local saved = item
            if saved then UIManager:nextTick(function() self:openNoteEditor(h, saved) end) end
        end,
        read_note = function()
            if not item then return end
            panel:close()
            self:readNote(h, item)
        end,
        extend = function()
            ensure()
            panel:close()
            local saved = item
            if saved then UIManager:nextTick(function() self:startExtend(h, saved) end) end
        end,
        pin = function()
            -- O alfinete do Zen: fixa a página do trecho (ou solta).
            local R = zen_references(h.ui)
            local page = R and select(2, pcall(R.selectionPage, h, item and index_of(h, item)))
            if not item then discard(); pcall(h.clear, h) end
            panel:close()
            UIManager:setDirty(h.dialog, "ui")
            if R and type(page) == "number" then
                UIManager:nextTick(function()
                    local ok, err = pcall(function() R.setPin(h.ui, page, R.isPinned(h.ui, page)) end)
                    if not ok then logger.warn(TAG, "alfinete:", err) end
                end)
            end
        end,
        trash = function()
            local existed = o.item ~= nil or reused
            local i = item and index_of(h, item)
            panel:close()
            if not i then
                discard(); pcall(h.clear, h)
                UIManager:setDirty(h.dialog, "ui")
                return
            end
            local gone = item
            item = nil
            h:deleteHighlight(i)
            if not existed then
                -- Painel de marcação (trecho novo): a lixeira só desfaz a marcação, sem aviso.
                pcall(h.clear, h)
                UIManager:setDirty(h.dialog, "ui")
                return
            end
            -- Painel de consulta (destaque que já existia): apaga com o aviso "desfazer"
            -- (ou na hora, se a pessoa desligou o aviso em Ao marcar).
            if not self:setting(KEY_UNDO_NOTICE) then return end
            self._undo_until = os.time() + (UndoPill.timeout or 5) + 1
            UIManager:show(UndoPill:new{
                on_undo = function()
                    local ok, err = pcall(readd, h, gone)
                    if not ok then logger.warn(TAG, "desfazer:", err) end
                end,
            })
        end,
        -- "Outros": só os botões do menu de destaque que o painel não tem.
        others = function()
            if not o.draft then ensure() end -- só consultar não marca
            panel:close()
            local saved = item
            UIManager:nextTick(function()
                local i = saved and index_of(h, saved)
                local had = h.selected_text
                lend_selection(h, saved)
                local _direct, list = extra_buttons(h, i, o.draft)
                if #list == 0 then return end
                local rows, row = {}, {}
                for _j, e in ipairs(list) do
                    row[#row + 1] = e.button or { text = e.text, callback = function()
                        UIManager:close(h.highlight_dialog)
                        h.selected_text = had
                        actions[e.action]()
                    end }
                    if #row == 2 then rows[#rows + 1] = row; row = {} end
                end
                if #row > 0 then rows[#rows + 1] = row end
                local d
                d = ButtonDialog:new{ buttons = rows,
                    tap_close_callback = function() pcall(h.clear, h) end }
                h.highlight_dialog = d -- os botões fecham a janela pelo próprio KOReader
                UIManager:show(d)
                if o.draft and not saved then draw_selection(h, sel, hold) end
            end)
        end,
    }

    -- Ajustar trecho e a lixeira ficam à vista, no trecho novo e no destaque que já existe.
    local more = {}
    local had = h.selected_text
    as_selection(h, item)
    local direct, rest = extra_buttons(h, item and index_of(h, item), o.draft)
    h.selected_text = had
    for _k, e in ipairs(direct) do
        local id = e.action or "extra_" .. e.key
        more[#more + 1] = { id = id, text = e.text }
        actions[id] = actions[id] or function()
            if not o.draft then ensure() end -- só consultar não marca
            panel:close()
            local saved = item
            UIManager:nextTick(function()
                lend_selection(h, saved)
                local ok, b = pcall(h._highlight_buttons[e.key], h, saved and index_of(h, saved))
                if ok and type(b) == "table" and type(b.callback) == "function" then ok, b = pcall(b.callback) end
                if not ok then logger.warn(TAG, "botão extra:", e.key, b) end
            end)
        end
    end
    -- "Outros" só aparece se sobrar algum botão.
    if #rest > 0 then more[#more + 1] = { id = "others", text = tr("panel_others") } end

    local boxes
    if item then
        local i = index_of(h, item)
        local okb, b = pcall(h.getHighlightVisibleBoxes, h, i)
        if okb then boxes = b end
        -- Em PDF, o KOReader guarda as caixas na medida da página, não da tela.
        if type(boxes) == "table" and h.ui.paging and item.pos0 and item.pos0.page then
            local on_screen = {}
            for _j, box in ipairs(boxes) do
                on_screen[#on_screen + 1] = h.view:pageToScreenTransform(item.pos0.page, box) or nil
            end
            boxes = on_screen
        end
    end

    -- As setas de Início e Fim, sem sair do painel.
    -- Como o trecho estava antes do primeiro toque nas setas, para o "Cancelar" do painel.
    local before_adjust
    local function cancel_adjust()
        local b = before_adjust
        before_adjust = nil
        if not b then return end
        if item and b.item then
            local changed = util.tableDeepCopy(item)
            for k in pairs(item) do if b.item[k] == nil then item[k] = nil end end
            for k, v in pairs(b.item) do item[k] = v end
            in_book_order(h, item)
            pcall(h.writePdfAnnotation, h, "delete", changed)
            quiet(h.writePdfAnnotation, h, "save", item)
            h.ui:handleEvent(Event:new("AnnotationsModified", { item, changed }))
            if h.view and type(h.view.resetHighlightBoxesCache) == "function" then pcall(h.view.resetHighlightBoxesCache, h.view) end
            UIManager:setDirty(h.dialog, "ui")
        end
        if sel then
            sel, extend = b.sel, b.extend
            if not item then
                h.selected_text = sel
                temp_page = draw_selection(h, sel, hold)
            end
        end
        panel.anchor = b.anchor
    end

    local function adjust_now(side, dir)
        -- A pontuação colada na palavra vai junto (no PDF ela já faz parte da palavra).
        local function with_signs(fn, ...)
            if not h.ui.rolling then return fn(...) end
            return require("konnotation/punctuation").with(h.ui.document, side, fn, ...)
        end
        if not panel.peek then
            before_adjust = { item = item and util.tableDeepCopy(item), sel = sel and util.tableDeepCopy(sel),
                extend = extend, anchor = panel.anchor }
        end
        local target = item
        if item then
            local i = index_of(h, item)
            if not i then return end
            local ok, err = quiet(with_signs, h.updateHighlight, h, i, side, dir, false)
            if not ok then logger.warn(TAG, "ajustar:", err) end
            if h.view and type(h.view.resetHighlightBoxesCache) == "function" then pcall(h.view.resetHighlightBoxesCache, h.view) end
        else
            target = {}
            for k, v in pairs(sel) do target[k] = v end
            target.pboxes = sel.pboxes and util.tableDeepCopy(sel.pboxes)
            local fn = h.ui.rolling and h.updateHighlightRolling or h.updateHighlightPaging
            local ok, moved = pcall(with_signs, fn, h, target, side, dir, false)
            if not (ok and moved) then return end
        end
        local anchor
        if h.ui.rolling then
            local doc = h.ui.document
            local ok, boxes = pcall(doc.getScreenBoxesFromPositions, doc, target.pos0, target.pos1, true)
            if ok and type(boxes) == "table" then anchor = { sboxes = boxes } end
        else
            anchor = { pboxes = target.pboxes, pos0 = target.pos0 }
        end
        -- Antes de redesenhar a seleção: no EPUB, ler as palavras vizinhas apaga o desenho dela.
        local peek = around(h, target, side)
        if sel then
            -- Ajustado à mão: vale exatamente isto, também se o rótulo for tirado depois.
            local new = {}
            for k, v in pairs(sel) do new[k] = v end
            new.pos0, new.pos1, new.text = target.pos0, target.pos1, target.text
            new.pboxes = target.pboxes and util.tableDeepCopy(target.pboxes)
            new.sboxes = anchor and anchor.sboxes or new.pboxes
            sel, extend = new, false
            if not item then
                h.selected_text, h.hold_pos = sel, h.hold_pos or hold
                temp_page = draw_selection(h, sel, hold)
            end
        end
        panel:moveAnchor(anchor, peek)
    end

    panel = Panel:new{
        on_adjust = adjust_now,
        on_adjust_cancel = cancel_adjust,
        highlight = h,
        preset = preset,
        lang = I18n.lang(),
        plugin_path = self.path,
        -- Sem lugar para o símbolo da cor (PDF sem margem): a ficha curta diz o que é, mesmo sem nota.
        form = o.form or (item and (item.note or Symbols.current() and self._no_symbol and self._no_symbol[item])
            and "view" or "mark"),
        choice = choice,
        tab = tab,
        note = item and item.note,
        note_button = (item and item.note)
            and { id = "note", text = tr("panel_edit_note"), icon = self:iconFor("note") }
            or { id = "note", text = tr("panel_write_note"), icon = self:iconFor("note") },
        sticker_button = { id = "sticker", text = tr("panel_sticker"), icon = self:iconFor("sticker") },
        show_adjust = not o.no_buttons,
        more = o.no_buttons and {} or more,
        start_open = self:setting(o.item and KEY_MORE_OPEN_CARD or KEY_MORE_OPEN),
        show_icons = true,
        -- A lixeira, no canto de cima.
        trash_icon = not o.no_buttons and self:iconFor("trash") or nil,
        anchor = sel or (boxes and { sboxes = boxes }) or nil,
        on_choose = function(slot, color) commit(slot, color) end,
        -- Tocar na cor já marcada (trecho novo): o destaque sai e fica só a seleção.
        on_unchoose = (not o.item) and function()
            discard()
            show_selection()
        end or nil,
        on_hold = function(kind, slot, color)
            if kind == "button" then
                UIManager:show(require("ui/widget/notification"):new{ text = tr((color and "tip_edit_" or "tip_add_") .. slot) })
            else
                self:showTip(kind, slot, color, panel)
            end
        end,
        on_close = function()
            if temp_page then
                drop_temp()
                UIManager:setDirty(h.dialog, "ui")
            end
            if o.on_close then pcall(o.on_close, item) end
        end,
        on_button = function(id)
            local fn = actions[id]
            if fn then
                local ok, err = pcall(fn)
                if not ok then logger.warn(TAG, "botão", id, err) end
            end
        end,
        on_dismiss = function()
            if not o.item then
                if keep_last and not item and panel.choice then commit(panel.choice.slot, panel.choice.color) end
                if not item then pcall(h.clear, h) end
            end
            UIManager:setDirty(h.dialog, "ui")
        end,
    }
    if o.no_buttons then panel.note_button = nil; panel.sticker_button = nil; panel:relayout() end
    -- Salvar com a última: o destaque já aparece no texto enquanto o painel está aberto.
    if not item and keep_last and choice then commit(choice.slot, choice.color) end
    UIManager:show(panel, "ui", panel.dimen)
    -- Acabou de ser estendido: mostra o trecho novo, com Cancelar e Pronto.
    if item and o.extended_from then
        before_adjust = { item = o.extended_from, anchor = panel.anchor }
        panel:moveAnchor(nil, around(h, item, o.extended_side or 1))
    end
    return true
end

--- Estender trecho: espera a pessoa segurar a palavra até onde o destaque deve ir (pode virar a página).
function KOnnotation:startExtend(h, item)
    self:stopExtend()
    local pill = UndoPill:new{
        text = tr("extend_hint"), action = tr("extend_cancel"), stay = true, below = h.ui,
        on_undo = function() self._extending = nil end,
    }
    self._extending = { item = item, pill = pill }
    UIManager:show(pill, "ui", pill.dimen)
end

function KOnnotation:stopExtend()
    local e = self._extending
    self._extending = nil
    if e then e.pill:dismiss() end
    return e
end

--- A palavra foi escolhida: o destaque cresce até ela, e a ficha volta mostrando o trecho.
-- O KOReader calcula o trecho (também em PDF e entre páginas), mas apagaria o destaque e faria outro:
-- aqui ele continua o mesmo, com a nota e o lugar da figurinha.
function KOnnotation:endExtend(h)
    local e = self:stopExtend()
    local item = e and e.item
    local index = item and index_of(h, item)
    if not (index and h.selected_text) then return end
    local before = util.tableDeepCopy(item)
    h.highlight_idx = index
    local own = rawget(h, "deleteHighlight")
    h.deleteHighlight = function() end
    local ok, err = pcall(h.extendSelection, h)
    h.deleteHighlight = own
    local new = h.selected_text
    if not (ok and new and new.pos0 and new.pos1) then
        logger.warn(TAG, "estender:", err)
        pcall(h.clear, h)
        return
    end
    local text = util.cleanupSelectedText(new.text or "")
    local moved_start = new.pos0 ~= item.pos0 -- sem mudança, o KOReader devolve a mesma posição
    item.pos0, item.pos1, item.text = new.pos0, new.pos1, text
    item.page = h.ui.paging and new.pos0.page or new.pos0
    if h.ui.paging then item.pboxes, item.ext = new.pboxes, new.ext end
    pcall(h.clear, h)
    if moved_start then
        if h.ui.paging then item.pageno = item.page
        else
            local okn, n = pcall(function() return h.ui.document:getPageFromXPointer(item.page) end)
            if okn and n then item.pageno = n end
        end
        local okr, ref = pcall(function() return h.ui.annotation:getPageRef(item.page, item.pageno) end)
        if okr then item.pageref = ref end
        local okt, title = pcall(function() return h.ui.toc:getTocTitleByPage(item.page) end)
        if okt then item.chapter = title end
        in_book_order(h, item)
    end
    pcall(h.writePdfAnnotation, h, "delete", before)
    quiet(h.writePdfAnnotation, h, "save", item)
    h.ui:handleEvent(Event:new("AnnotationsModified", { item, before }))
    redraw(h, item)
    UIManager:nextTick(function()
        self:openPanel(h, { item = item, extended_from = before, extended_side = moved_start and 0 or 1 })
    end)
end

--- Os botões do "Mais" que esta pessoa teria agora, para o treino da configuração rápida.
-- @return a lista { id, text }, ou nil sem livro aberto (os botões são feitos pelo livro)
function KOnnotation:previewMore(draft)
    local h = self.ui and self.ui.highlight
    if not (h and self.ui.document) then return nil end
    local had = h.selected_text
    h.selected_text = { text = "", pos0 = "", pos1 = "" }
    local ok, direct, rest = pcall(extra_buttons, h, nil, draft)
    h.selected_text = had
    if not ok then logger.warn(TAG, "treino:", direct); return nil end
    local out = {}
    for _i, e in ipairs(direct) do out[#out + 1] = { id = e.action or "extra_" .. e.key, text = e.text } end
    if #rest > 0 then out[#out + 1] = { id = "others", text = tr("panel_others") } end
    return out
end

--- Escolher a ordem dos botões do "Mais" e quais ficam à vista (marcados) ou em "Outros".
function KOnnotation:openMoreButtons()
    local h = self.ui.highlight
    -- Os botões são feitos para um trecho: empresta um só para saber o nome deles.
    local function named()
        local had = h.selected_text
        h.selected_text = had or { text = "Lorem ipsum", pos0 = "", pos1 = "" }
        local direct, rest, all = extra_buttons(h)
        h.selected_text = had
        return direct, rest, all
    end
    local on, items = {}, {}
    local function save()
        local old = G_reader_settings:readSetting(KEY_MORE) or {}
        local new = { order = {}, direct = old.direct or {} }
        local listed = {}
        for _i, it in ipairs(items) do
            new.order[#new.order + 1] = it.key
            new.direct[it.key] = on[it.key] == true
            listed[it.key] = true
        end
        -- O de um plugin que não está aberto agora continua guardado.
        for _i, key in ipairs(old.order or {}) do
            if not listed[key] then new.order[#new.order + 1] = key end
        end
        G_reader_settings:saveSetting(KEY_MORE, new)
    end
    local function add(e, is_on)
        on[e.key] = is_on
        items[#items + 1] = {
            key = e.key,
            text = e.text,
            checked_func = function() return on[e.key] end,
            callback = function()
                on[e.key] = not on[e.key]
                save()
                if not on[e.key] then return end
                local _d, rest = named()
                for _i, r in ipairs(rest) do
                    if r.key == e.key then UIManager:show(InfoMessage:new{ text = tr("more_buttons_full") }) end
                end
            end,
        }
    end
    for _i, e in ipairs((select(3, named()))) do add(e, e.want) end
    local function order()
        local keys = {}
        for i, it in ipairs(items) do keys[i] = it.key end
        return table.concat(keys, "\n")
    end
    local before = order()
    local SortWidget = require("ui/widget/sortwidget")
    UIManager:show(SortWidget:new{
        title = tr("more_buttons_title"),
        item_table = items,
        callback = save,
        -- Sair também guarda a ordem nova (a marcação já vale na hora). Só olhar não muda nada: os
        -- botões continuam se arrumando sozinhos.
        onClose = function(this)
            if order() ~= before then save() end
            return SortWidget.onClose(this)
        end,
    })
end

--- Salva o trecho selecionado como destaque (ou usa um igual que já existe no mesmo lugar).
function KOnnotation:saveSelection(h, sel, hold, drawer, color, extend)
    if sel and not h.selected_text then h.selected_text, h.hold_pos = sel, h.hold_pos or hold end
    if not h.selected_text then return end
    local same = find_same(h, h.selected_text, drawer, color)
    if same then
        pcall(h.clear, h)
        return same
    end
    h.selected_text.drawer, h.selected_text.color = drawer, color
    local ok, index = quiet(h.saveHighlight, h, extend)
    if not ok then
        logger.warn(TAG, "saveHighlight:", index)
        return
    end
    local item = type(index) == "number" and annotations(h)[index] or nil
    if item and (item.drawer ~= drawer or item.color ~= color) then
        item.drawer, item.color = drawer, color
    end
    pcall(h.clear, h)
    if item then redraw(h, item) end
    return item
end

--- Troca a categoria e a cor de um destaque que já existe.
function KOnnotation:setStyle(h, item, drawer, color)
    item.drawer, item.color = drawer, color
    if not redraw(h, item) then self:itemChanged(item) end
end

--- "categoria › rótulo" de um destaque, no preset em uso.
function KOnnotation:describe(item)
    local preset = self:currentPreset()
    local t, l
    if preset and item then t, l = Preset.resolve(preset, item.drawer, item.color) end
    if not t then return "" end
    return txt(t.name) .. (l and (" › " .. txt(l.label)) or "")
end

--- Lê a nota inteira (sem editar).
function KOnnotation:readNote(h, item)
    local TextViewer = require("ui/widget/textviewer")
    local NoteStyle = require("konnotation/notestyle")
    local Font = require("ui/font")
    local align, justified = NoteStyle.boxOptions()
    -- O tamanho e o alinhamento das notas (menu "Notas"), só nesta janela.
    local tt = G_reader_settings:readSetting("textviewer_text_types")
    if type(tt) == "table" and tt.konnotation_note then
        tt.konnotation_note = nil
        G_reader_settings:saveSetting("textviewer_text_types", tt)
    end
    -- A letra das notas: a janela pede "x_smallinfofont"; enquanto ela se monta, vem a escolhida.
    local orig_getFace = Font.getFace
    local family = NoteStyle.font()
    if family then
        Font.getFace = function(f, name, size, ...)
            if name == "x_smallinfofont" then
                local face = require("konnotation/uifont").faceOf(family, size)
                if face then return face end
            end
            return orig_getFace(f, name, size, ...)
        end
    end
    local viewer
    local text, attach_sticker = require("konnotation/stickernote").forViewer(item.note or "")
    local ok, err = pcall(function()
    viewer = TextViewer:new{
        title = self:describe(item),
        text = text,
        text_type = "konnotation_note",
        text_types = { konnotation_note = { monospace_font = false, font_size = NoteStyle.size(20), justified = justified } },
        alignment = align,
        -- Janela do tamanho da nota (no máximo 3/4 da tela), não a tela inteira.
        width = math.floor(Screen:getWidth() * 0.9),
        height = self:noteViewerHeight(text),
        buttons_table = { {
            { text = tr("panel_edit_note"), callback = function()
                UIManager:close(viewer)
                self:openNoteEditor(h, item)
            end },
            { text = tr("close"), callback = function() UIManager:close(viewer) end },
        } },
    }
    end)
    Font.getFace = orig_getFace
    if not ok then
        logger.warn(TAG, "ler nota:", err)
        return
    end
    local ok_s, err_s = pcall(attach_sticker, viewer)
    if not ok_s then logger.warn(TAG, "figurinha na nota:", err_s) end
    UIManager:show(viewer)
end

--- Pede licença e instala a fonte de emojis. `after` roda se a pessoa não instalar agora.
function KOnnotation:askEmojiFont(after)
    local ConfirmBox = require("konnotation/notice").Ask
    local EmojiFont = require("konnotation/emojifont")
    UIManager:show(ConfirmBox:new{
        text = tr("emo_font_ask"),
        ok_text = tr("emo_font_ok"),
        cancel_text = tr("emo_font_no"),
        ok_callback = function()
            local status = EmojiFont.install(self.path)
            if status == "full" then
                UIManager:show(InfoMessage:new{ text = tr("emo_font_full") })
                if after then after() end
            elseif status == "copy" then
                UIManager:show(InfoMessage:new{ text = tr("emo_font_copy_fail") })
                if after then after() end
            else
                if after then after() end
                Notice.restart(tr("emo_font_done"))
            end
        end,
        cancel_callback = function()
            G_reader_settings:saveSetting(EmojiFont.KEY_ASKED, true)
            if after then after() end
        end,
    })
end

--- "note", "highlight" ou "bookmark", como no KOReader. A função dele mudou de lugar nas versões
-- novas (de ReaderBookmark para BookmarkBrowser), por isso a conta é feita aqui.
local function note_kind(item)
    if not item.drawer then return "bookmark" end
    return item.note and "note" or "highlight"
end

--- Grava a nota de um destaque (nil ou "" = sem nota) e avisa o KOReader.
function KOnnotation:setNote(h, item, value)
    local i = index_of(h, item)
    if not i then return end
    local before = note_kind(item)
    if value == "" then value = nil end
    pcall(h.writePdfAnnotation, h, "content", item, value or "")
    item.note = value
    -- Apagou a figurinha do texto da nota: o lugar dela na página também se apaga.
    if not self:stickerOf(value) then item.kn_sticker = nil end
    local after = note_kind(item)
    if before ~= after then
        if before == "highlight" then
            h.ui:handleEvent(Event:new("AnnotationsModified", { item, nb_highlights_added = -1, nb_notes_added = 1 }))
        else
            h.ui:handleEvent(Event:new("AnnotationsModified", { item, nb_highlights_added = 1, nb_notes_added = -1 }))
        end
    else
        h.ui:handleEvent(Event:new("AnnotationsModified", { item }))
    end
    UIManager:setDirty(h.dialog, "ui")
end

--- Anotar: a janela de nota, com "categoria › rótulo" em cima pra conferir e trocar.
-- o.new_item: o destaque foi criado só pra esta nota (Cancelar apaga).
function KOnnotation:openNoteEditor(h, item, o)
    o = o or {}
    local InputDialog = require("ui/widget/inputdialog")
    local d
    local function save(value) self:setNote(h, item, value) end
    local function save_and_close()
        local v = d:getInputText()
        UIManager:close(d)
        -- A janela sai da tela antes: junto com a página que a nota redesenha, piscaria tudo.
        pcall(UIManager.forceRePaint, UIManager)
        save(v)
    end
    local function drop()
        UIManager:close(d)
        if o.new_item then
            local i = index_of(h, item)
            if i then pcall(h.deleteHighlight, h, i) end
        end
    end
    d = InputDialog:new{
        title = tr("note_title"),
        input = o.text or item.note or "",
        allow_newline = true,
        input_face = require("konnotation/emojifont").big(require("ui/font"):getFace("x_smallinfofont")), -- emojis no nosso tamanho
        -- Janela pequena (umas 5 linhas), não da altura da tela.
        text_height = Screen:scaleBySize(150),
        buttons = { {
            -- "categoria › rótulo ▾": tocar troca a categoria e o rótulo sem perder o texto.
            { text = self:describe(item) .. "  ▾", callback = function()
                -- Trocar categoria e rótulo: o painel por cima, só com abas e pílulas.
                local typed = d:getInputText()
                UIManager:close(d)
                self:openPanel(h, { item = item, form = "mark", no_buttons = true, on_close = function()
                    UIManager:nextTick(function()
                        self:openNoteEditor(h, item, { text = typed, new_item = o.new_item })
                    end)
                end })
            end },
            -- Emoji: emojis, kaomoji e carinhas, inseridos no cursor como texto normal.
            { text = tr("emo_button"), callback = function()
                local Emoticons = require("konnotation/emoticons")
                -- O teclado fecha enquanto o seletor está aberto (senão fica por cima dele) e
                -- volta quando o seletor fecha. Enquanto isso, um toque fora não fecha a nota.
                local had_kb = d:isKeyboardVisible()
                if had_kb then d:onCloseKeyboard() end
                d.deny_keyboard_hiding = true
                local EmojiFont = require("konnotation/emojifont")
                local typed = d:getInputText()
                local frame = d.dialog_frame and d.dialog_frame.dimen
                local picker = Emoticons:new{ plugin_path = self.path,
                    settings = G_reader_settings,
                    avoid_bottom = frame and frame.y and frame.h and (frame.y + frame.h) or nil,
                    font_state = EmojiFont.isActive() and "on" or (EmojiFont.isOn() and "restart" or "off"),
                    -- Instalar a fonte: a nota fecha (com o texto guardado) e o pedido aparece.
                    on_install = function()
                        UIManager:close(d)
                        self:askEmojiFont(function()
                            self:openNoteEditor(h, item, { text = typed, new_item = o.new_item })
                        end)
                    end,
                    on_pick = function(str)
                        local iw = d._input_widget
                        local prev = iw and iw.charlist and iw.charpos and iw.charlist[iw.charpos - 1]
                        local added = Emoticons.withSpace(str, prev)
                        d:addTextToInput(added)
                        return added
                    end,
                    -- Apagar: tira da nota o que vem antes do cursor, um emoji ou uma carinha por vez.
                    on_delete = function(last, faces)
                        local iw = d._input_widget
                        if not (iw and iw.charlist and iw.charpos) then return end
                        local n = Emoticons.backCount(iw.charlist, iw.charpos, last, faces)
                        if n < 1 then return end
                        for _i = 2, n do
                            iw.charpos = iw.charpos - 1
                            table.remove(iw.charlist, iw.charpos)
                        end
                        iw:delChar() -- o último, pelo próprio KOReader, que redesenha a nota
                    end,
                    on_closed = function()
                        d.deny_keyboard_hiding = nil
                        if had_kb then d:onShowKeyboard() end
                    end,
                }
                UIManager:show(picker, "ui", picker.dimen)
            end },
        }, {
            { text = tr("cancel"), id = "close", callback = function() d:cancelNote() end },
            { text = tr("s_save"), is_enter_default = true, callback = function() d:saveNote() end },
        } },
    }
    self:keepWriting(d, item, save_and_close, drop)
    self:keepClear(d, h, item)
    -- Ao fechar, pisca só o lugar da nota e do teclado, como nas outras janelas do plugin. Com o teclado aberto,
    -- quem pisca esse lugar já é o KOReader: aqui, só sem ele.
    local on_close = d.onCloseWidget
    function d.onCloseWidget(this, ...)
        local area = this.dialog_frame and this.dialog_frame.dimen
        if area and not this:isKeyboardVisible() then Clean.wipe({ area }) end
        return on_close(this, ...)
    end
    UIManager:show(d)
    d:onShowKeyboard()
end

--- O que a pessoa escreveu não se perde: tocar fora da janela, voltar ou ir para o início salva sozinho, e Cancelar
-- pergunta antes de descartar a mudança numa nota que já existia (numa nota nova, só fecha). Se ela apagou todo o
-- texto de uma nota, pergunta sempre. Sem mudança, só fecha.
function KOnnotation:keepWriting(d, item, save, drop)
    local close, home = d.onCloseDialog, d.onHome
    local function empty(text) return not text:find("%S") end
    local function changed()
        local now, before = d:getInputText(), item.note or ""
        return now ~= before and not (empty(now) and empty(before))
    end
    local function ask(leave)
        local erased = empty(d:getInputText())
        d:onCloseKeyboard() -- senão ele fica por cima da pergunta
        UIManager:show(Notice.Ask:new{
            text = tr(erased and "note_emptied" or "note_unsaved"),
            ok_text = tr(erased and "stk_delete" or "s_save"),
            ok_callback = function() save() leave() end,
            cancel_text = tr("note_keep"),
            cancel_callback = function() d:onShowKeyboard() end,
            other_buttons = { { { text = tr(erased and "note_restore" or "note_discard"), callback = function() drop() leave() end } } },
        })
        return true
    end
    local function stay() end
    local function leave_note(leave)
        if empty(d:getInputText()) then return ask(leave) end
        save() leave()
        return true
    end
    function d.cancelNote()
        if changed() and not empty(item.note or "") then return ask(stay) end
        drop()
    end
    function d.saveNote()
        if changed() and empty(d:getInputText()) then return ask(stay) end
        save()
    end
    function d.onCloseDialog(this, ...)
        if changed() then return leave_note(stay) end
        return close(this, ...)
    end
    -- O primeiro toque fora só recolhe o teclado, e o segundo sai, como no KOReader. O ZenOS troca esse toque por
    -- um que fecha tudo de uma vez, sem passar pelo Cancelar: por isso a janela da nota cuida do seu.
    function d.onTap(this, _arg, ges)
        if this.deny_keyboard_hiding then return end
        if this:isKeyboardVisible() then
            local kb = this._input_widget and this._input_widget.keyboard
            if kb and kb.dimen and ges.pos:notIntersectWith(kb.dimen) then this:onCloseKeyboard() end
        elseif ges.pos:notIntersectWith(this.dialog_frame.dimen) then
            this:onCloseDialog()
        end
    end
    if not home then return end -- KOReader sem esse caminho
    function d.onHome(this, ...)
        if not changed() then return home(this, ...) end
        -- A ida para o início fecha as janelas com a tela parada: volta a mostrar, para a pergunta aparecer.
        if UIManager.getSuspendRepaints and UIManager:getSuspendRepaints() then
            UIManager:setSuspendRepaints(false)
            UIManager:setDirty("all", "ui")
        end
        return leave_note(function()
            UIManager:nextTick(function() UIManager:sendEvent(Event:new("Home")) end)
        end)
    end
end

--- Onde o trecho está na tela: topo e base (ou nil).
function KOnnotation:itemScreenRange(h, item)
    local i = index_of(h, item)
    if not i then return end
    local ok, boxes = pcall(h.getHighlightVisibleBoxes, h, i)
    if not ok or type(boxes) ~= "table" or not boxes[1] then return end
    local y0, y1
    for _j, b in ipairs(boxes) do
        if h.ui.paging and item.pos0 and item.pos0.page then
            b = h.view:pageToScreenTransform(item.pos0.page, b) or b
        end
        y0 = math.min(y0 or b.y, b.y)
        y1 = math.max(y1 or (b.y + b.h), b.y + b.h)
    end
    return y0, y1
end

--- Põe a janela de nota (InputDialog) num lugar que não cobre o trecho: abaixo dele, ou
-- acima, sempre na parte da tela que o teclado deixa livre.
function KOnnotation:keepClear(d, h, item)
    if not (d and d.movable and d.dialog_frame) then return end
    local y0, y1 = self:itemScreenRange(h, item)
    if not y0 then return end
    local sh = Screen:getHeight()
    local kb = 0
    pcall(function()
        if d.keyboard_visible ~= false then kb = d._input_widget:getKeyboardDimen().h end
    end)
    local avail = sh - kb
    local dh = d.dialog_frame:getSize().h
    local margin = Screen:scaleBySize(8)
    local center = math.floor((avail - dh) / 2)
    local top
    if y1 + margin + dh <= avail then
        top = y1 + margin                      -- abaixo do trecho
    elseif y0 - margin - dh >= 0 then
        top = y0 - margin - dh                 -- acima do trecho
    elseif (y0 + y1) / 2 > avail / 2 then
        top = 0                                -- não cabe inteiro: no lado com mais espaço
    else
        top = math.max(0, avail - dh)
    end
    -- Se o centro já não cobre o trecho, deixa no centro.
    if center + dh <= y0 or center >= y1 then return end
    d.movable:setMovedOffset({ x = 0, y = top - center })
end

--- O botão "Nota" do menu de seleção: marca com a última combinação e abre a nota.
function KOnnotation:noteFromSelection(h)
    if h.hold_pos and not h.selected_text then pcall(h.highlightFromHoldPos, h) end
    local sel, hold = h.selected_text, h.hold_pos
    if not (sel and sel.pos0 and sel.pos1) then return false end
    local preset = self:currentPreset()
    local c = preset and initial_choice(preset)
    if not c then return false end
    local before = #annotations(h)
    local item = self:saveSelection(h, sel, hold, Preset.DRAWERS[c.slot], c.color, true)
    if not item then return false end
    save_last(c.slot, c.color)
    UIManager:nextTick(function()
        self:openNoteEditor(h, item, { new_item = #annotations(h) > before and not item.note })
    end)
    return true
end

--- Segurar uma aba ou uma pílula: o texto dela e "Editar"; na pílula, também "Desativar em (categoria)".
function KOnnotation:showTip(kind, slot, color, panel)
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local UIFont = require("konnotation/uifont")
    local preset = self:currentPreset()
    local t = preset and preset.types[slot]
    if not t then return end
    local title, lines
    local l = kind == "pill" and t.label_by_id[color] or nil
    if l then
        title = txt(l.label)
        lines = { txt(l.support) }
    else
        title = txt(t.name)
        lines = { txt(t.explanation) }
    end
    local body = {}
    for _i, s in ipairs(lines) do if s ~= "" then body[#body + 1] = s end end
    if #body == 0 then body[1] = tr("tip_empty") end
    local dialog
    local editable = self:presetEditable()
    -- O painel aberto mostra a mudança na hora.
    local function refresh()
        if not panel or panel.closed then return end
        panel.preset = self:currentPreset() or panel.preset
        panel.types = Preset.enabledTypes(panel.preset)
        panel:relayout()
    end
    local rows = {}
    if l and editable then
        rows[1] = { { text = tr("tip_off", txt(t.name)), callback = function()
            UIManager:close(dialog)
            self:editPreset(function(m) m:toggleLabel(slot, l.key, nil, I18n.lang()) end)
            refresh()
            UIManager:show(InfoMessage:new{ text = tr("tip_off_done", title, txt(t.name)), timeout = 4 })
        end } }
    end
    rows[#rows + 1] = {
        { text = tr("close"), callback = function() UIManager:close(dialog) end },
        { text = tr("tip_edit"), enabled = editable, callback = function()
            UIManager:close(dialog)
            if l then
                self:editLabelMenu(slot, l.key, self:presetModel(self:editablePreset().id):label(slot, l.key) or {}, refresh)
            else
                self:editTypeTexts(slot, refresh)
            end
        end },
    }
    dialog = ButtonDialog:new{
        title = title,
        title_align = "left",
        use_info_style = false,
        title_face = UIFont.face(18, true),
        buttons = rows,
    }
    dialog:addWidget(TextBoxWidget:new{
        text = table.concat(body, "\n\n"),
        face = UIFont.face(16),
        width = dialog:getAddedWidgetAvailableWidth(),
        not_focusable = true,
    })
    UIManager:show(dialog)
end

--- O nome e o texto de uma categoria. after: chamada depois de salvar.
function KOnnotation:editTypeTexts(slot, after)
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local t = self:presetModel(self:editablePreset().id):type(slot)
    if not t then return end
    local d
    d = MultiInputDialog:new{
        title = txt(t.name),
        fields = {
            { text = txt(t.name), hint = tr("ov_f_name"),
                description = tr("ov_f_name") .. " · " .. tr("support_limit", Preset.MAX_NAME) },
            { text = txt(t.explanation), hint = tr("text_field"),
                description = tr("text_field") .. " · " .. tr("support_limit", Preset.MAX_ABOUT) },
        },
        buttons = { {
            { text = tr("cancel"), id = "close", callback = function() UIManager:close(d) end },
            { text = tr("s_save"), is_enter_default = true, callback = function()
                local f = d:getFields()
                local renamed = f[1] ~= "" and f[1] ~= txt(t.name)
                for i, lim in ipairs({ { Preset.MAX_NAME, "too_long_name" }, { Preset.MAX_ABOUT, "too_long_support" } }) do
                    -- O nome que já estava lá não impede de mudar só o texto.
                    local n = (i ~= 1 or renamed) and Preset.tooLong(f[i], lim[1])
                    if n then
                        UIManager:show(InfoMessage:new{ text = tr(lim[2], n, lim[1]), timeout = 4 })
                        return
                    end
                end
                UIManager:close(d)
                self:editPreset(function(m)
                    if renamed then
                        local ok, err = m:setName(slot, f[1], I18n.lang())
                        if not ok then return false, err and "s5_" .. err end
                    end
                    m:setExplanation(slot, f[2], I18n.lang())
                end)
                if after then after() end
            end },
        } },
    }
    UIManager:show(d)
    d:onShowKeyboard()
end

--- Altura da janela de ler a nota: o texto mais título e botões, até 3/4 da tela.
function KOnnotation:noteViewerHeight(text)
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local w = math.floor(Screen:getWidth() * 0.9) - Screen:scaleBySize(40)
    local box = TextBoxWidget:new{ text = text, face = require("konnotation/notestyle").face(20), width = w }
    local h = box:getSize().h
    box:free()
    return math.min(math.floor(Screen:getHeight() * 0.75), h + Screen:scaleBySize(160))
end

-- Ganchos no ReaderHighlight deste livro -----------------------------------------------

--- Troca o callback do botão de destacar de outro menu por "abrir o painel".
function KOnnotation:panelCallback(h, original, get_extend)
    return function(...)
        local args = { ... }
        local sel, hold = h.selected_text, h.hold_pos
        local dialog = h.highlight_dialog
        if dialog then
            -- Fecha o menu sem perder a seleção.
            local controller = rawget(h, "_zen_highlight_handles")
            if type(controller) == "table" then controller.reopening = true end
            UIManager:close(dialog)
            if h.highlight_dialog == dialog then h.highlight_dialog = nil end
        end
        if not h.selected_text and sel then h.selected_text, h.hold_pos = sel, h.hold_pos or hold end
        local ok, opened, why = pcall(self.openPanel, self, h, { extend = get_extend() })
        if ok and opened then return end
        logger.warn(TAG, "painel não abriu, destacando do jeito do KOReader:", ok and why or opened)
        if not h.selected_text and sel then h.selected_text, h.hold_pos = sel, h.hold_pos or hold end
        if type(original) == "function" then return original(unpack(args)) end
    end
end

-- ZenOS: o botão com o ícone "lookup.highlight".
function KOnnotation:swapZenButton(h, buttons)
    local found = 0
    for _r, row in ipairs(buttons) do
        if type(row) == "table" then
            for _c, btn in ipairs(row) do
                if type(btn) == "table" and btn.icon == "lookup.highlight" then
                    found = found + 1
                    if not btn._konnotation then
                        btn._konnotation = true
                        btn.callback = self:panelCallback(h, btn.callback, function()
                            return not (h.selected_text and h.selected_text._zen_resized)
                        end)
                    end
                end
            end
        end
    end
    return found
end

--- Ao selecionar um trecho, a pessoa pode pular o menu: abrir o painel direto ou destacar na hora.
-- @return true se já cuidou da seleção; senão, o menu de sempre abre.
function KOnnotation:afterSelect(h)
    local how = Meaning.selectMode(self)
    if how == "panel" then return (self:openPanel(h, { extend = true, draft = true })) end
    -- Smart Highlight: segurar o trecho por mais tempo mostra o menu.
    return how == "mark" and not self._long_hold and self:markDirect(h)
end

--- Marca a seleção na hora, com a última combinação usada (o Significado nunca conta como última).
function KOnnotation:markDirect(h)
    if not h.selected_text then return false end
    local preset = self:currentPreset()
    local c = preset and initial_choice(preset)
    if not c then return false end
    local drawer = Preset.DRAWERS[c.slot]
    -- O mesmo trecho já está destacado: ele muda, e a nota fica. Outro trecho por cima ganha o próprio destaque.
    local item = Meaning.existing(self, h.selected_text)
    if item then
        if item.drawer ~= drawer or item.color ~= c.color then self:setStyle(h, item, drawer, c.color) end
        pcall(h.clear, h)
        return true
    end
    return self:saveSelection(h, h.selected_text, h.hold_pos, drawer, c.color, true) ~= nil
end

function KOnnotation:hookHighlight(h)
    local plugin = self

    -- Um destaque emprestado a um botão (lend_selection) não pode ficar como seleção: sem palavra segurada, o
    -- KOReader não o solta, e segurar depois uma imagem ou uma parte vazia da página daria erro.
    local clear = h.clear
    if type(clear) == "function" then
        h.clear = function(this, clear_id, ...)
            if clear_id and clear_id ~= this.clear_id then return clear(this, clear_id, ...) end
            local lent = this._kn_lent
            this._kn_lent = nil
            local res = clear(this, clear_id, ...)
            if lent then this.selected_text = nil end
            return res
        end
    end

    -- 1) Ao selecionar um trecho.
    -- Com "Estender trecho" à espera, segurar uma palavra não abre o dicionário nem o menu.
    local release = h.onHoldRelease
    if type(release) == "function" then
        h.onHoldRelease = function(this, ...)
            if plugin._skip_release then return true end
            -- O KOReader procuraria no dicionário um trecho que não é mais uma palavra (depois de "Selecionar" e
            -- "Copiar", por exemplo) e daria erro, porque esse trecho não tem as caixas da palavra: só solta.
            local held = this.selected_text
            if this.is_word_selection and not this.select_mode and held and not held.sboxes then
                pcall(this._resetHoldTimer, this, true)
                pcall(this.clear, this)
                return true
            end
            if not (plugin._extending and this.selected_text) then
                plugin._long_hold = this.long_hold_reached
                pcall(Meaning.selectMode, plugin) -- a escolha pode ter mudado em outro lugar
                plugin._releasing = true
                local ok, res = pcall(release, this, ...)
                plugin._releasing = nil
                if not ok then error(res, 0) end
                return res
            end
            pcall(this._resetHoldTimer, this, true)
            local ok, err = pcall(plugin.endExtend, plugin, this)
            if not ok then logger.warn(TAG, "estender:", err) end
            return true
        end
    end

    h.onShowHighlightMenu = function(this, index, ...)
        local class_fn = ReaderHighlight.onShowHighlightMenu
        if index ~= nil then return class_fn(this, index, ...) end
        local done_ok, done = pcall(plugin.afterSelect, plugin, this)
        if done_ok and done then return true end
        if not done_ok then logger.warn(TAG, "ao selecionar:", done) end
        -- O menu de seleção é o do KOReader (ou do Zen): o botão de destacar abre o painel.
        local current_new = ButtonDialog.new
        local raw_new = rawget(ButtonDialog, "new")
        ButtonDialog.new = function(class, spec, ...)
            if type(spec) == "table" and type(spec.buttons) == "table" then
                pcall(plugin.swapZenButton, plugin, this, spec.buttons)
            end
            return current_new(class, spec, ...)
        end
        local ok, res = pcall(class_fn, this, index, ...)
        rawset(ButtonDialog, "new", raw_new)
        if not ok then error(res, 0) end
        return res
    end

    -- Menu do KOReader: o botão "Destacar" (_highlight_buttons["02_highlight"]).
    if type(h._highlight_buttons) == "table" then
        for key, fn in pairs(h._highlight_buttons) do
            local name = type(key) == "string" and (key:match("^%d+_(.*)$") or key)
            if name == "highlight" and type(fn) == "function" then
                h._highlight_buttons[key] = function(this, index, ...)
                    local btn = fn(this, index, ...)
                    if type(btn) == "table" and index == nil and type(btn.callback) == "function" then
                        btn.callback = plugin:panelCallback(this, btn.callback, function() return true end)
                    end
                    return btn
                end
                break
            end
        end
    end

    -- Botão "Nota" do menu de seleção (KOReader e Zen chamam addNote): marca com a última
    -- combinação e abre a janela de nota do plugin.
    h.addNote = function(this, text, ...)
        if text == nil and this.selected_text then
            local ok, done = pcall(plugin.noteFromSelection, plugin, this)
            if ok and done then
                -- O menu de seleção fecha, como no KOReader: sem o trecho, os botões dele dão erro.
                if this.highlight_dialog then
                    UIManager:close(this.highlight_dialog)
                    this.highlight_dialog = nil
                end
                return
            end
            if not ok then logger.warn(TAG, "nota:", done) end
        end
        -- A nota do KOReader (por exemplo, a da tradução) salva o destaque sem perguntar.
        this._konnotation_native = true
        local res = { pcall(ReaderHighlight.addNote, this, text, ...) }
        this._konnotation_native = nil
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end

    -- Botão de destacar de outros plugins (como o do FloatDict): abre o painel. Sem aviso de
    -- volta (callback) é o próprio KOReader destacando direto, por escolha da pessoa.
    h.showHighlightPrompt = function(this, callback, prompt, ...)
        -- O KOReader vai marcar ao soltar o dedo (a ação padrão dele é "Highlight"): é o Smart Highlight.
        if plugin._releasing and callback == nil and prompt == nil and not this._konnotation_native
                and G_reader_settings:readSetting("highlight_prompt") == nil
                and G_reader_settings:readSetting("default_highlight_action") == "highlight" then
            local ok, done = pcall(plugin.markDirect, plugin, this)
            if ok and done then return end
            if not ok then logger.warn(TAG, "Smart Highlight:", done) end
        end
        if type(callback) == "function" and prompt == nil and not this._konnotation_native then
            -- O mesmo trecho já está destacado: abre a ficha dele.
            local known = Meaning.existing(plugin, this.selected_text)
            local ok, opened, why = pcall(plugin.openPanel, plugin, this, { item = known, extend = true, on_close = function(item)
                local index
                for i, a in ipairs(annotations(this)) do if a == item then index = i break end end
                callback(index)
            end })
            if ok and opened then return end
            logger.warn(TAG, "painel não abriu para outro plugin:", ok and why or opened)
        end
        return ReaderHighlight.showHighlightPrompt(this, callback, prompt, ...)
    end

    -- 2) Ao tocar num destaque que já existe.
    h.showHighlightNoteOrDialog = function(this, index, ...)
        local ok, opened, why = pcall(plugin.openPanel, plugin, this, { item = annotations(this)[index] })
        if ok and opened then return end
        logger.warn(TAG, "painel de edição não abriu:", ok and why or opened)
        return ReaderHighlight.showHighlightNoteOrDialog(this, index, ...)
    end
end

-- Disfarces ----------------------------------------------------------------------------
local function bar_gap() return math.max(2, Screen:scaleBySize(4)) end

--- Num PDF, onde começa a linha do livro em que o destaque está: o símbolo fica antes dela, e não em cima
-- das palavras que vêm antes do trecho.
local function pdf_line_left(v, rect, a)
    local left = rect.x
    pcall(function()
        local page = a and (a.pos0 and a.pos0.page or a.page) or v.state.page
        local mid = rect.y + rect.h / 2
        for _i, line in ipairs(v.document:getTextBoxes(page) or {}) do
            if line.x0 and line.y0 then
                local r = v:pageToScreenTransform(page, require("ui/geometry"):new{ x = line.x0, y = line.y0,
                    w = line.x1 - line.x0, h = line.y1 - line.y0 })
                if r and mid >= r.y and mid <= r.y + r.h and r.x < left and rect.x <= r.x + r.w then left = r.x end
            end
        end
    end)
    return left
end

--- Uma configuração do plugin, com o valor padrão se a pessoa nunca escolheu.
function KOnnotation:setting(key)
    local v = G_reader_settings:readSetting(key)
    if v == nil then return DEFAULTS[key] end
    return v
end

--- A margem esquerda que os símbolos pedem neste livro (nil = nenhuma: eles cabem na que existe).
-- Vale igual para os símbolos das cores e os das categorias.
function KOnnotation:symbolNeed()
    local doc = self.ui and self.ui.doc_settings
    if self:setting(KEY_MARGIN_SPACE) ~= "always" or (doc and doc:readSetting(Margin.KEY_OWN)) then return nil end
    if not (Symbols.current() or self:setting(KEY_ICONS)) then return nil end
    local preset = self:currentPreset()
    if not preset or preset.legacy then return nil end
    for slot = 1, 4 do
        local t = preset.types[slot]
        if t and t.enabled and (Symbols.current() or t.margin and t.margin.kind ~= "none") then return Draw.SYMBOL_ROOM end
    end
end

--- A pessoa mudou à mão uma margem que as figurinhas tinham aberto? Naquele lado vale a escolha dela, sem
-- perguntar de novo. Devolve a resposta deste livro.
function KOnnotation:marginByHand(m, orig, applied)
    local doc, answer = self.ui.doc_settings, self:stickerAnswer()
    local asked = orig and applied and Margin.wants(answer)
    if not asked then return answer end
    if not ((asked.left and applied[1] ~= m[1]) or (asked.right and applied[2] ~= m[2])) then return answer end
    local fit = G_reader_settings:nilOrTrue(Margin.KEY_FIT)
    local sides = require("util").tableDeepCopy(Margin.sides(answer, fit))
    local rest = fit and "shrink" or "none"
    if asked.left and applied[1] ~= m[1] then sides.left, asked.left = rest, nil end
    if asked.right and applied[2] ~= m[2] then sides.right, asked.right = rest, nil end
    answer = { sides = sides, left = asked.left, right = asked.right, back = answer.back }
    doc:saveSetting(Margin.KEY, answer)
    return answer
end

--- A pessoa escolheu uma margem no menu do KOReader: neste livro vale a dela, mesmo menor que a do plugin.
function KOnnotation:onSetPageHorizMargins(margins)
    local doc = self.ui and self.ui.rolling and self.ui.doc_settings
    if self._own_margins or not doc or type(margins) ~= "table" then return end
    local ok, err = pcall(self.marginByHand, self, margins, doc:readSetting(KEY_ORIG_MARGINS), doc:readSetting(Margin.KEY_APPLIED))
    if not ok then logger.warn(TAG, "margem:", err) end
    local need = self:symbolNeed()
    if need and (tonumber(margins[1]) or need) < need then doc:saveSetting(Margin.KEY_OWN, true) end
    doc:delSetting(KEY_ORIG_MARGINS)
    doc:delSetting(Margin.KEY_APPLIED)
end

--- Põe a margem que os símbolos ("Aumentar a margem") e as figurinhas ("Abrir espaço") pedem, guardando a
-- original. Se ninguém pede mais nada, devolve a guardada.
-- @param new_answer  a resposta das figurinhas acabou de mudar
-- @param opening     o livro está abrindo e ainda não foi arrumado: a margem entra antes, e o texto é arrumado
--   uma vez só. Posta depois de aberto, ela rearrumava o livro a cada abertura e, nos que o KOReader reabre
--   sozinho, sem parar.
-- O número vai também para as margens do KOReader neste livro: o menu, o rodapé e a próxima abertura seguem o mesmo.
function KOnnotation:adjustMargins(new_answer, opening)
    local ui = self.ui
    local typeset = ui and ui.rolling and ui.typeset
    local doc = ui and ui.doc_settings
    if not (typeset and doc and typeset.unscaled_margins) then return end
    local wants_list = {}
    local need = self:symbolNeed()
    if need then wants_list[1] = { left = need } end
    -- As margens originais são uma só para os símbolos e as figurinhas: vale a maior pedida, e
    -- desligar um não desfaz o outro.
    local all = typeset.unscaled_margins
    local now = { all[1], all[3] }
    local orig, applied = doc:readSetting(KEY_ORIG_MARGINS), doc:readSetting(Margin.KEY_APPLIED)
    local m = opening and Margin.opening(now, orig, applied) or now
    local answer
    if new_answer then answer = self:stickerAnswer() else answer = self:marginByHand(m, orig, applied) end
    wants_list[#wants_list + 1] = Margin.wants(answer)
    local to, keep = Margin.plan(m, orig, applied, wants_list)
    if keep then
        doc:saveSetting(KEY_ORIG_MARGINS, keep)
        doc:saveSetting(Margin.KEY_APPLIED, to)
    else
        doc:delSetting(KEY_ORIG_MARGINS)
        doc:delSetting(Margin.KEY_APPLIED)
    end
    local own = ui.document and ui.document.configurable
    local shown = own and own.h_page_margins
    if (keep or orig) and shown and (shown[1] ~= to[1] or shown[2] ~= to[2]) then
        own.h_page_margins = { to[1], to[2] } -- tabela nova: a de antes pode ser a do padrão de todos os livros
    end
    if to[1] == now[1] and to[2] == now[2] then return end
    if opening then
        typeset.unscaled_margins = { to[1], all[2], to[2], all[4] }
        ui:handleEvent(Event:new("SetPageMargins", typeset.unscaled_margins))
    else
        self._own_margins = true
        local ok, err = pcall(ui.handleEvent, ui, Event:new("SetPageHorizMargins", { to[1], to[2] }))
        self._own_margins = nil
        if not ok then error(err, 0) end
    end
end

--- O livro está abrindo (antes de o texto ser arrumado).
function KOnnotation:onReadSettings()
    local ok, err = pcall(function()
        if not (self.ui and self.ui.rolling and self.ui.doc_settings) then return end
        self.ui.doc_settings:delSetting(KEY_THREE)
        self:applyStickerRelease()
        self:adjustMargins(false, true)
    end)
    if not ok then logger.warn(TAG, "margem:", err) end
end

-- Enquanto o KOReader desenha os destaques guardados, cada linha passa pelo disfarce da categoria.
-- Qualquer erro desliga os disfarces neste livro e o KOReader volta a desenhar sozinho.
--- O sinal de "destaque com nota" do KOReader (opção "marca lateral", na margem direita):
-- um balão de fala no lugar do lapisinho, com o rabinho apontando para o texto.
-- Ícone Lucide "message-circle-text" (licença ISC, veja icons/LICENSE-lucide.txt).
function KOnnotation:hookNoteMark(view)
    local orig = view.setupNoteMarkPosition
    if type(orig) ~= "function" then return end
    local file = self.path .. "/icons/ui-message-circle-text.svg"
    view.setupNoteMarkPosition = function(v, ...)
        local res = { orig(v, ...) }
        local sign = v.note_mark_sign
        if sign and not sign._kn_balloon then
            local ok = pcall(function()
                local sz = sign:getSize()
                -- Maior que o lapisinho (que é pequeno): mais ou menos a altura de uma linha.
                local size = math.max(Screen:scaleBySize(22), math.floor(sz.h * 1.4))
                local gap, near, edge = Screen:scaleBySize(5), Screen:scaleBySize(2), Screen:scaleBySize(2)
                local least = Screen:scaleBySize(10)
                local icons = {} -- um por tamanho: ele encolhe em margem estreita
                local box = { w = size, h = sz.h }
                v.note_mark_sign = {
                    _kn_balloon = true,
                    getWidth = function() return size end,
                    getSize = function() return box end,
                    paintTo = function(_self, bb, x, y)
                        local nx, n = Draw.fit_note_mark(x, size, gap, near, edge, least, Screen:getWidth())
                        icons[n] = icons[n] or IconWidget:new{ file = file, width = n, height = n, alpha = true }
                        icons[n]:paintTo(bb, nx, y + math.floor((sz.h - n) / 2))
                    end,
                    free = function()
                        for _, icon in pairs(icons) do icon:free() end
                        icons = {}
                    end,
                }
                sign:free()
            end)
            if not ok then v.note_mark_sign = sign
            else res = { orig(v, ...) } end -- posição de novo, com a largura do balão
        end
        return unpack(res)
    end
    if view.highlight and view.highlight.note_mark == "sidemark" then
        if view.note_mark_sign and not view.note_mark_sign._kn_balloon then
            pcall(view.note_mark_sign.free, view.note_mark_sign)
            view.note_mark_sign = nil
        end
        pcall(view.setupNoteMarkPosition, view)
    end
end

function KOnnotation:hookView(view)
    local plugin = self
    pcall(self.hookNoteMark, self, view)
    local orig_saved = view.drawSavedHighlight
    local orig_rect = view.drawHighlightRect
    local failed = false

    view.drawSavedHighlight = function(v, bb, x, y, ...)
        if failed then return orig_saved(v, bb, x, y, ...) end
        local ok_p, preset = pcall(plugin.currentPreset, plugin)
        if not ok_p or not preset or preset.legacy then
            local res = orig_saved(v, bb, x, y, ...)
            local ok_s, any = pcall(plugin.paintStickers, plugin, bb)
            if not ok_s then logger.warn(TAG, "figurinhas:", any) end
            return (ok_s and any) or res
        end
        local by_drawer = {}
        for slot = 1, 4 do
            local t = preset.types[slot]
            if t then by_drawer[t.drawer] = t end
        end
        local margin_x
        if v.ui.rolling then
            local okm, m = pcall(v.document.getPageMargins, v.document)
            margin_x = okm and type(m) == "table" and m.left or nil
        end
        pcall(sync_tones, v.ui) -- outro plugin pode ter trocado uma cor agora há pouco
        pcall(Draw.syncHeight) -- e o KOReader, a altura
        v._kn_ctx = { by_drawer = by_drawer, seen = {}, bottom = {}, margin_x = margin_x,
            bar_gap = bar_gap(), plugin_path = plugin.path, screen_w = Screen:getWidth(),
            margins = (Symbols.current() or plugin:setting(KEY_ICONS)) and {} or nil, fit_only = true,
            thick = true, drawn = {} }
        plugin._margin_hits = {}
        local ok, res = pcall(orig_saved, v, bb, x, y, ...)
        local ctx = v._kn_ctx
        v._kn_ctx = nil
        if ok and ctx.margins then
            local ok_m, err_m = pcall(plugin.paintMargins, plugin, bb, ctx)
            if not ok_m then logger.warn(TAG, "símbolos da margem:", err_m) end
        end
        if ok and plugin._sel_index then
            pcall(plugin.paintSelection, plugin, v, bb, plugin._sel_index)
        end
        if ok then
            local ok_s, any = pcall(plugin.paintStickers, plugin, bb)
            if not ok_s then logger.warn(TAG, "figurinhas:", any) end
            if ok_s and any then res = true end -- imagem na tela: pede o modo de cor e meio-tom
        end
        if not ok then
            failed = true
            logger.warn(TAG, "disfarces desligados neste livro:", res)
            -- Redesenha a página inteira do jeito do KOReader, sem restos do desenho que falhou.
            UIManager:nextTick(function() plugin:refreshPage() end)
            return
        end
        return res
    end
    local draw_saved = view.drawSavedHighlight
    view.drawSavedHighlight = function(v, bb, ...)
        local list = plugin.ui.annotation and plugin.ui.annotation.annotations
        if not list or #list == 0 then return draw_saved(v, bb, ...) end
        return require("konnotation/nightspeed").asDay(bb, draw_saved, v, bb, ...)
    end

    view.drawHighlightRect = function(v, bb, x, y, rect, drawer, color, draw_mark, ...)
        local ctx = v._kn_ctx
        if draw_mark then
            -- Nota só com figurinha: sem o balão de nota na margem (a figurinha já mostra que tem algo).
            local list = v.highlight.visible_boxes
            local last = list and list[#list]
            local a = last and last.index and plugin.ui.annotation and plugin.ui.annotation.annotations[last.index]
            if a and a.note and Stickers.parse(a.note) and not Stickers.withoutToken(a.note) then draw_mark = nil end
        end
        local t = ctx and ctx.by_drawer[drawer]
        local vis = v.highlight.visible_boxes
        local cur = vis and vis[#vis]
        local ann = ctx and cur and cur.index and plugin.ui.annotation and plugin.ui.annotation.annotations[cur.index]
        if ann and ann.drawer == drawer and Preset.isWord(ann.color) then t = Preset.WORD end
        if not t then return orig_rect(v, bb, x, y, rect, drawer, color, draw_mark, ...) end
        local args = { ... }
        local native_pct = G_reader_settings:readSetting("highlight_height_pct")
        local function draw_native(r, native)
            return orig_rect(v, bb, x, y, r, native, color, draw_mark, unpack(args))
        end
        -- Com a altura do plugin, a do KOReader não pode encolher a linha de novo.
        local function draw_short(r, native)
            if native_pct == nil then return draw_native(r, native) end
            G_reader_settings:delSetting("highlight_height_pct")
            local ok, err = pcall(draw_native, r, native)
            G_reader_settings:saveSetting("highlight_height_pct", native_pct)
            if not ok then error(err, 0) end
        end
        local function orig(native, short)
            if short then return draw_short(short, native) end
            return draw_native(rect, native)
        end
        -- O KOReader acabou de pôr esta linha em visible_boxes: dali vem qual destaque é.
        local vb = v.highlight.visible_boxes
        local hb = vb and vb[#vb]
        local key = hb and hb.index or rect
        local first = not ctx.seen[key]
        ctx.seen[key] = true
        -- Margem esquerda da página (nos PDFs, o começo da linha).
        local mx = ctx.margin_x
        if not mx then mx = rect.x
        elseif rect.x >= ctx.screen_w / 2 and v.document.getVisiblePageCount
                and v.document:getVisiblePageCount() > 1 then
            mx = math.floor(ctx.screen_w / 2) + ctx.margin_x
        end
        -- Outro destaque da mesma categoria já passou por esta linha? Só o pedaço que coincide
        -- vai colado nele (dobrado); o resto da linha fica no lugar de sempre.
        local segments = { { x1 = rect.x, x2 = rect.x + rect.w, stack = 0 } }
        -- A palavra guardada só se junta com outra palavra guardada.
        local pile = t.word and t.mask or drawer
        if ctx.thick then
            local minh = rect.h / 2
            local over = {}
            for _i, o in ipairs(ctx.drawn) do
                if o.key ~= key and o.drawer == pile
                        and rect.x < o.x + o.w and o.x < rect.x + rect.w
                        and math.min(rect.y + rect.h, o.y + o.h) - math.max(rect.y, o.y) >= minh then
                    over[#over + 1] = o
                end
            end
            ctx.drawn[#ctx.drawn + 1] = { key = key, drawer = pile, x = rect.x, y = rect.y, w = rect.w, h = rect.h }
            if #over > 0 then segments = Draw.segments(rect, over) end
        end
        local lctx = { margin_x = mx, bar_gap = ctx.bar_gap, plugin_path = ctx.plugin_path,
            prev_bottom = ctx.bottom[key], fit_only = ctx.fit_only, stack = 0,
            height = Draw.heightNow(t.mask) }
        if #segments == 1 then
            lctx.stack = segments[1].stack
            Draw.line(bb, rect, t.mask, color, orig, lctx)
        else
            for i, sg in ipairs(segments) do
                local r = { x = sg.x1, y = rect.y, w = sg.x2 - sg.x1, h = rect.h }
                local c = {}
                for k, val in pairs(lctx) do c[k] = val end
                c.stack = sg.stack
                c.joins_left, c.joins_right = i > 1, i < #segments
                Draw.line(bb, r, t.mask, color, function(native, short)
                    if short then return draw_short(short, native) end
                    return draw_native(r, native)
                end, c)
            end
        end
        ctx.bottom[key] = rect.y + rect.h
        -- A marca de nota do KOReader continua aparecendo nos disfarces próprios.
        if draw_mark ~= nil and not Draw.NATIVE[t.mask] and v.highlight.note_mark ~= nil then
            pcall(orig_rect, v, bb, x, y, { x = rect.x, y = rect.y, w = 0, h = rect.h }, "none", color, draw_mark, unpack(args))
        end
        -- O símbolo é desenhado no fim, quando já se sabe quem marcou primeiro.
        local a = hb and hb.index and plugin.ui.annotation and plugin.ui.annotation.annotations[hb.index]
        local margin = first and ctx.margins and Symbols.margin(t.margin, a and a.color)
        if margin and margin.kind ~= "none" then
            if not ctx.margin_x and Symbols.current() then lctx.margin_x, lctx.tight = pdf_line_left(v, rect, a), true end
            ctx.margins[#ctx.margins + 1] = { rect = rect, margin = margin, ctx = lctx,
                has_bar = t.mask == "sidebar", index = hb and hb.index, color = color, mask = t.mask }
        end
    end
end

--- Os símbolos das cores: aparecem todos, mesmo com dois ou mais destaques na mesma linha.
-- Eles diminuem para caber na margem do livro; em "Aumentar a margem", crescem com ela.
-- Num PDF sem lugar para o símbolo, a ficha curta diz a categoria e o rótulo.
function KOnnotation:paintSymbols(bb, ctx)
    local rows = {}
    local anns = self.ui.annotation and self.ui.annotation.annotations or {}
    self._no_symbol = setmetatable({}, { __mode = "k" })
    for _i, m in ipairs(ctx.margins) do
        local box = Draw.marginBox(m.rect, m.margin, m.ctx, m.has_bar)
        if box then
            local row
            for _j, r in ipairs(rows) do
                -- Mesma linha do livro, na mesma coluna (com duas páginas lado a lado, há duas margens).
                if math.abs(r.rect.y - m.rect.y) < m.rect.h / 2 and r.margin_x == m.ctx.margin_x then row = r break end
            end
            if not row then
                row = { rect = m.rect, margin_x = m.ctx.margin_x, list = {} }
                rows[#rows + 1] = row
            end
            row.list[#row.list + 1] = { box = box, m = m }
        end
    end
    for _i, row in ipairs(rows) do
        table.sort(row.list, function(a, b)
            if a.m.rect.x ~= b.m.rect.x then return a.m.rect.x < b.m.rect.x end
            return (a.m.index or 0) < (b.m.index or 0)
        end)
        local boxes, icons = {}, {}
        for i, e in ipairs(row.list) do boxes[i], icons[i] = e.box, e.m.margin.icon end
        local bar = false
        for _j, e in ipairs(row.list) do bar = bar or e.m.has_bar end
        local right = Draw.symbolsRight(#boxes, row.margin_x, ctx.bar_gap, bar)
        if row.list[1].m.ctx.tight and not Draw.symbolsFit(#boxes, right) then
            for _j, e in ipairs(row.list) do
                local a = anns[e.m.index]
                if a then self._no_symbol[a] = true end
            end
            row.list = {}
        else
            Draw.shareLine(boxes, icons, row.rect, ctx.plugin_path, right,
                Screen.night_mode and Symbols.outlinedAtNight(),
                bar and row.margin_x - ctx.bar_gap - Draw.BAR_W() or row.margin_x)
        end
        for _j, e in ipairs(row.list) do
            local box, m = e.box, e.m
            if box.edge then
                -- A tela inverte tudo no fim: o branco daqui aparece preto, e o preto, branco.
                Draw.paintOutlined(bb, box.widget, box.x + box.edge, box.y + box.edge, box.w - 2 * box.edge, box.edge,
                    Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_BLACK)
            else
                box.widget:paintTo(bb, box.x, box.y)
            end
            if m.index and self._margin_hits then
                self._margin_hits[#self._margin_hits + 1] = { x = box.x, y = box.y, w = box.w, h = box.h,
                    index = m.index, none = m.mask == "none" }
            end
        end
    end
end

--- Desenha os símbolos da margem. Quando dois caem na mesma linha, fica o do destaque
-- marcado primeiro; o outro aparece quando tiver espaço.
function KOnnotation:paintMargins(bb, ctx)
    if Symbols.current() then return self:paintSymbols(bb, ctx) end
    local anns = self.ui.annotation and self.ui.annotation.annotations or {}
    local list = ctx.margins
    local function when(m)
        local a = m.index and anns[m.index]
        return type(a) == "table" and type(a.datetime) == "string" and a.datetime or ""
    end
    table.sort(list, function(a, b)
        local wa, wb = when(a), when(b)
        if wa ~= wb then return wa < wb end
        return (a.index or 0) < (b.index or 0)
    end)
    local taken = {}
    for _i, m in ipairs(list) do
        local box = Draw.marginBox(m.rect, m.margin, m.ctx, m.has_bar)
        if box then
            local free = true
            for _j, o in ipairs(taken) do
                if box.y < o.y + o.h and o.y < box.y + box.h and box.x < o.x + o.w and o.x < box.x + box.w then
                    free = false break
                end
            end
            if free then
                if m.margin.color == "label" and m.color then
                    Draw.paintColored(bb, box, m.color)
                else
                    box.widget:paintTo(bb, box.x, box.y)
                end
                taken[#taken + 1] = box
                if m.index and self._margin_hits then
                    self._margin_hits[#self._margin_hits + 1] = { x = box.x, y = box.y, w = box.w, h = box.h,
                        index = m.index, none = m.mask == "none" }
                end
            end
        end
    end
end

--- O trecho de um destaque sem disfarce, em cinza como a seleção do KOReader
-- (enquanto o painel dele está aberto, depois de tocar no símbolo da margem).
function KOnnotation:paintSelection(v, bb, index)
    local factor = G_reader_settings:readSetting("highlight_selection_lighten_factor") or 0.2
    local page = v.ui.paging and v.state and v.state.page
    for _i, box in ipairs(v.highlight.visible_boxes or {}) do
        if box.index == index then
            local r = box.rect
            if page then r = v:pageToScreenTransform(page, r) end
            if r then bb:darkenRect(r.x, r.y, r.w, r.h, factor) end
        end
    end
end

--- Ação do gerenciador de gestos do KOReader.
function KOnnotation:onKOnnotationGuide()
    if self.ui and self.ui.document then self:openGuide() end
    return true
end

--- Toque num símbolo da margem: abre o painel daquele destaque. Se a categoria não
-- tem disfarce, o trecho aparece em cinza (como a seleção) enquanto o painel está aberto.
function KOnnotation:onMarginTap(ges)
    local hits = self._margin_hits
    local h = self.ui and self.ui.highlight
    if not (hits and h and ges and ges.pos) then return false end
    -- No meio do "Selecionar", o KOReader guarda o número do destaque em andamento: apagar outro
    -- pela ficha mudaria a ordem, e a seleção terminaria no destaque errado.
    if h.select_mode then return false end
    local pad = Screen:scaleBySize(10)
    local px, py = ges.pos.x, ges.pos.y
    for _i, b in ipairs(hits) do
        if px >= b.x - pad and px <= b.x + b.w + pad and py >= b.y - pad and py <= b.y + b.h + pad then
            local index = b.index
            local opts
            if b.none then
                self._sel_index = index
                UIManager:setDirty(h.dialog, "ui")
                opts = { on_close = function()
                    self._sel_index = nil
                    UIManager:setDirty(h.dialog, "ui")
                end }
            end
            local ok, opened = pcall(self.openPanel, self, h, { item = annotations(h)[index], on_close = opts and opts.on_close })
            if not (ok and opened) then
                self._sel_index = nil
                return false
            end
            return true
        end
    end
    return false
end

--- Apagar a pasta koreader/konnotation faz o plugin voltar a como era na primeira vez,
-- ao abrir o próximo livro: presets originais, opções no padrão e a configuração rápida de novo.
-- Ficam: presets próprios da pessoa, ícones dela, destaques, e o Legacy dos livros antigos.
function KOnnotation:startOver()
    -- O que é a mesma opção em outros lugares volta ao padrão lá também.
    pcall(Meaning.setSelectMode, self, "ask")
    pcall(self.setOption, self, KEY_HEIGHT, "medium")
    -- A margem do livro volta ao que era antes do "Aumentar a margem".
    G_reader_settings:delSetting(KEY_MARGIN_SPACE)
    pcall(self.adjustMargins, self)
    for id in pairs(self.store.base or {}) do
        local file = self.store:modifiedFile(id)
        if file then
            local ok, err = os.remove(file)
            if not ok then logger.warn(TAG, "recomeçar: não apaguei", file, err) end
        end
    end
    for _i, key in ipairs({ KEY_LAST, KEY_SETUP_DONE, KEY_SYMBOLS_ASKED, KEY_EXTRA_AV, KEY_LANG, KEY_ADJUST, KEY_HEIGHT, KEY_ZEN_TAB,
            KEY_SELECT, KEY_MORE_OPEN, KEY_MORE_OPEN_CARD, KEY_MORE, KEY_UNDO_NOTICE, Symbols.KEY, Themes.KEY, Themes.KEY_ORDER, Themes.KEY_NAMES, Themes.KEY_CUSTOM, Names.KEY_EXPORT,
            Store.KEY_DEFAULT, KEY_KNOWN_PRESETS, KEY_BROKEN_PRESETS }) do
        G_reader_settings:delSetting(key)
    end
    -- As opções guardadas pelos outros arquivos do plugin (letra, notas, figurinhas, contagens).
    for _i, m in ipairs({ require("konnotation/uifont"), require("konnotation/notestyle"),
            require("konnotation/emoticons"), Stickers, Margin, Meaning, Clean }) do
        for k, key in pairs(m) do
            if type(k) == "string" and k:match("^KEY") and type(key) == "string" then G_reader_settings:delSetting(key) end
        end
    end
    local doc = self.ui and self.ui.doc_settings
    if doc then doc:delSetting(Margin.KEY_OWN) end
    if doc and doc:readSetting(Store.KEY_BOOK) ~= Store.LEGACY_ID then doc:delSetting(Store.KEY_BOOK) end
    apply_language(self:setting(KEY_LANG))
    Themes.rev = Themes.rev + 1
    pcall(apply_tones)
    pcall(sync_tones, self.ui)
    self.store:load()
    self:applyChanges()
end

--- "Recomeçar do zero": o mesmo que apagar a pasta koreader/konnotation, sem computador.
function KOnnotation:wipeUserDir()
    local purge = require("ffi/util").purgeDir
    local names, failed = {}, nil
    if lfs.attributes(USER_DIR, "mode") == "directory" then
        for f in lfs.dir(USER_DIR) do names[#names + 1] = f end
    end
    for _i, f in ipairs(names) do
        local path = USER_DIR .. "/" .. f
        if f ~= "." and f ~= ".." then
            local ok, err
            if lfs.attributes(path, "mode") == "directory" then ok, err = purge(path) else ok, err = os.remove(path) end
            if not ok then failed = failed or tostring(err or path) end
        end
    end
    if not failed then os.remove(USER_DIR) end
    KOnnotation._memory = nil -- o que estava na memória também vai
    self._sticker_packs = nil
    Draw.freeCache()
    return failed == nil, failed
end

function KOnnotation:askStartOver()
    UIManager:show(ConfirmBox:new{
        text = tr("zero_ask"),
        danger = true,
        ok_text = tr("zero_ok"),
        ok_callback = function()
            local ok, err = self:wipeUserDir()
            self:startOver()
            G_reader_settings:flush()
            if not ok then
                UIManager:show(InfoMessage:new{ text = tr("zero_fail", err) })
            elseif self.ui and self.ui.document then
                UIManager:nextTick(function() self:openSetup(true) end)
            else
                UIManager:show(InfoMessage:new{ text = tr("zero_done") })
            end
        end,
    })
end

--- Redesenha a página (depois de trocar o preset do livro).
function KOnnotation:refreshPage()
    local view = self.ui and self.ui.view
    if view and view.resetHighlightBoxesCache then pcall(view.resetHighlightBoxesCache, view) end
    UIManager:setDirty(self.ui and self.ui.dialog or "all", "ui")
end

function KOnnotation:onCloseDocument()
    self._sticker_draft = nil
    self:stopExtend()
    Draw.freeCache()
end

-- Menu ---------------------------------------------------------------------------------
-- Número da versão (vem do _meta.lua), para saber qual zip está instalado.
-- O KOReader já copia o "version" do _meta.lua para self.version.
-- Procurar atualização no GitHub (konnotation/updater.lua faz o trabalho).
function KOnnotation:checkUpdate()
    local Updater = require("konnotation/updater")
    local NetworkMgr = require("ui/network/manager")
    NetworkMgr:runWhenOnline(function()
        local wait = InfoMessage:new{ text = tr("upd_looking") }
        UIManager:show(wait)
        UIManager:forceRePaint()
        local rel, why = Updater.latest()
        UIManager:close(wait)
        if not rel then
            if why == "none" then
                UIManager:show(InfoMessage:new{ text = tr("upd_none") })
            else
                UIManager:show(InfoMessage:new{ text = tr("upd_net") })
            end
            return
        end
        local current = self:versionText()
        local newest = rel.version
        if not Updater.isNewer(newest, current) then
            UIManager:show(InfoMessage:new{ text = T(tr("upd_latest"), current) })
            return
        end
        local notes = (rel.notes or ""):gsub("\r", "")
        if #notes > 600 then notes = notes:sub(1, 600):gsub("[\128-\191]*$", "") .. "…" end
        UIManager:show(ConfirmBox:new{
            text = T(tr("upd_found"), newest, current) .. (notes ~= "" and ("\n\n" .. notes) or ""),
            ok_text = tr("upd_install"), cancel_text = tr("upd_later"),
            ok_callback = function()
                local busy = InfoMessage:new{ text = tr("upd_downloading") }
                UIManager:show(busy)
                UIManager:forceRePaint()
                local zip = DataStorage:getDataDir() .. "/cache/konnotation-update.zip"
                require("libs/libkoreader-lfs").mkdir(DataStorage:getDataDir() .. "/cache")
                local ok, err = Updater.download(rel.url, zip)
                if ok then ok, err = Updater.install(zip, self.path) end
                os.remove(zip)
                UIManager:close(busy)
                local FAIL = { zip = "upd_bad_zip", net = "upd_fail_net", disk = "upd_fail_disk", write = "upd_fail_write" }
                if ok then
                    Notice.restart(T(tr("upd_done"), newest))
                else
                    UIManager:show(InfoMessage:new{ text = tr(FAIL[err] or "upd_fail") })
                end
            end,
        })
    end)
end


function KOnnotation:versionText()
    if type(self.version) == "string" then return self.version end
    local ok, meta = pcall(dofile, (self.path or ".") .. "/_meta.lua")
    return ok and type(meta) == "table" and meta.version or "?"
end

--- Itens da aba por chave, com a explicação de segurar o dedo.
function KOnnotation:keyedItems()
    local items, out = self:menuItems(), {}
    for i, key in ipairs(TAB_ITEMS) do
        local it = items[i]
        it.separator = nil
        if not it.help_text and ITEM_HELP[key] then it.help_text = tr(ITEM_HELP[key]) end
        Notice.menu({ it })
        out[key] = it
    end
    return out
end

--- Outro idioma: troca só os nossos itens. Montar o menu inteiro outra vez dá erro no KOReader.
function KOnnotation:refreshTab()
    local tab = find_tab(self.ui and self.ui.menu)
    if not tab then return end
    tab.text = tr("plugin_name")
    local fresh = self:keyedItems()
    for _i, it in ipairs(tab) do
        local new = fresh[it.id]
        if new then
            local id, separator = it.id, it.separator
            for k in pairs(it) do it[k] = nil end
            for k, v in pairs(new) do it[k] = v end
            it.id, it.separator = id, separator
        end
    end
end

--- Ferramentas → KOnnotation Suite (na biblioteca): os mesmos itens da aba, menos o que é de um livro.
function KOnnotation:toolItems()
    local has_book = self.ui and self.ui.document ~= nil
    local items = self:keyedItems()
    local list = {}
    for _i, key in ipairs(TAB_ORDER) do
        if key ~= SEP and (has_book or key ~= "konnotation_adjust") then
            list[#list + 1] = items[key]
        elseif key == SEP and #list > 0 then
            list[#list].separator = true
        end
    end
    return list
end

function KOnnotation:addToMainMenu(menu_items)

    -- Na biblioteca: Ferramentas → KOnnotation Suite. Dentro do livro: só a aba do plugin.
    if not (self.ui and self.ui.document) then
        menu_items.konnotation_tools = {
            text = tr("plugin_name"),
            sorting_hint = "tools",
            sub_item_table_func = function() return self:toolItems() end,
        }
        return
    end
    menu_items.konnotation_tab = { icon = Notice.symbol(self.path) or "appbar.textsize", text = tr("plugin_name") }
    for key, it in pairs(self:keyedItems()) do menu_items[key] = it end
end

local function preset_name(p)
    local name = Preset.text(p.name, I18n.lang())
    -- Dois presets com o mesmo nome (de pessoas diferentes): o segundo ganha um número.
    local n = plugin_store and plugin_store:sameNameIndex(p, I18n.lang()) or 1
    if n > 1 then name = name .. " (" .. n .. ")" end
    if p.modified then name = name .. " (" .. tr("modified") .. ")" end
    return name
end

--- Escolhe um arquivo de preset em qualquer pasta, copia pra pasta de presets e devolve o id.
function KOnnotation:browsePreset(on_done)
    local ok, PathChooser = pcall(require, "ui/widget/pathchooser")
    if not ok then return end
    UIManager:show(PathChooser:new{
        select_directory = false,
        select_file = true,
        path = G_reader_settings:readSetting("lastdir") or "/",
        file_filter = function(f) return f:match("%.[Jj][Ss][Oo][Nn]$") ~= nil end,
        onConfirm = function(path)
            local p, err = self.store:loadFile(path)
            if not p then
                UIManager:show(InfoMessage:new{ text = tr("s3_import_bad", err) })
                return
            end
            local f = io.open(path, "rb")
            local text = f and f:read("*a")
            if f then f:close() end
            pcall(util.makePath, USER_PRESETS)
            local dest = USER_PRESETS .. "/" .. (path:match("([^/]+)$") or (p.id .. ".json"))
            if dest ~= path then
                local okw, werr = require("konnotation/safewrite").write(dest, text or "")
                if not okw then
                    UIManager:show(InfoMessage:new{ text = tr(werr) })
                    return
                end
            end
            self.store:load()
            UIManager:show(InfoMessage:new{ text = tr("s3_import_ok", Preset.text(p.name, I18n.lang())), timeout = 2 })
            pcall(self.checkDuplicates, self)
            if on_done then on_done(p.id) end
        end,
    })
end

--- "Salvar como meu preset": uma cópia com outro nome, que passa a ser a deste livro
-- (na biblioteca, a dos livros novos).
function KOnnotation:savePresetAs(touchmenu)
    local p = self:editablePreset()
    if not p then return end
    self:askText(tr("s11_save_name"), "", function(name)
        name = trim(name)
        if name == "" then return end
        local path, id = self:presetModel(p.id):saveAs(name, I18n.lang())
        if not path then
            UIManager:show(InfoMessage:new{ text = id == require("konnotation/safewrite").FAILED and tr(id) or tr("s11_save_failed", tostring(id)) })
            return
        end
        self.store:load()
        local doc = self.ui and self.ui.document and self.ui.doc_settings
        if doc then self.store:setBookPreset(doc, id) else self.store:setDefault(id) end
        self:refreshNames()
        self:refreshPage()
        if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
        UIManager:show(InfoMessage:new{ text = tr("s11_saved", name) })
    end)
end

--- O livro já tinha destaques antes do plugin (Legacy): conta, uma vez por livro, como ter categorias e rótulos nele.
-- Uma janela de cada vez: com a configuração rápida, as novidades ou qualquer outro aviso na tela, fica para a
-- próxima vez que o livro abrir.
function KOnnotation:offerBookPreset()
    local doc = self.ui.doc_settings
    if doc:readSetting(Store.KEY_BOOK) ~= Store.LEGACY_ID or doc:readSetting(KEY_LEGACY_TOLD) then return end
    if self:newsPending() then return end
    UIManager:scheduleIn(2, function()
        if not self.ui.document or UIManager:getTopmostVisibleWidget() ~= self.ui then return end
        if doc:readSetting(Store.KEY_BOOK) ~= Store.LEGACY_ID then return end
        doc:saveSetting(KEY_LEGACY_TOLD, true)
        UIManager:show(Notice.Ask:new{
            text = tr("legacy_offer"),
            ok_text = tr("legacy_choose"),
            cancel_text = tr("stk_back_keep"),
            ok_callback = function() UIManager:nextTick(function() self:pickBookPreset() end) end,
        })
    end)
end

--- A lista de presets para este livro, com o padrão primeiro.
function KOnnotation:pickBookPreset()
    local d
    local function row(text, id)
        return { { text = text, align = "left", callback = function()
            UIManager:close(d)
            self:changeBookPreset(id)
        end } }
    end
    local default = self.store:defaultId()
    local rows = { row(tr("follows_default", preset_name(self.store:get(default))), nil) }
    for _i, p in ipairs(self.store:list()) do
        if p.id ~= default then rows[#rows + 1] = row(preset_name(p), p.id) end
    end
    d = ButtonDialog:new{ title = tr("book_preset"), title_align = "center", buttons = rows, rows_per_page = 10 }
    UIManager:show(d)
end

function KOnnotation:changeBookPreset(id, touchmenu)
    local doc = self.ui.doc_settings
    local lang = I18n.lang()
    local from = self.store:bookPreset(doc)
    local to = id and self.store:get(id) or self.store:get(self.store:defaultId())
    local function apply()
        self.store:setBookPreset(doc, id)
        doc:saveSetting(KEY_LEGACY_TOLD, true) -- já sabe trocar: o aviso dos livros antigos não aparece aqui
        self:refreshNames()
        if touchmenu then touchmenu:updateItems() end
        self:refreshPage()
    end
    local n = (from and to) and Store.countRenamed(annotations(self.ui.highlight), from, to, lang) or 0
    local total = self:countHighlights()
    -- Voltar ao Legacy é só trocar: ele mostra os destaques como estão, não há o que ajustar.
    if total == 0 or from == to or id == Store.LEGACY_ID then return apply() end
    -- O livro já tem destaques: só trocar, ajustar em grupos, um a um, ou cancelar.
    local few = total <= MANY_HIGHLIGHTS
    local d
    local function close_menu()
        UIManager:close(d)
        if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
    end
    d = ButtonDialog:new{
        title = tr("chg_title", preset_name(to), total),
        title_align = "center",
        buttons = {
            { { text = tr("chg_auto"), callback = function() UIManager:close(d); apply() end } },
            { { text = few and tr("chg_groups") or tr("chg_rec", tr("chg_groups")), callback = function()
                close_menu()
                UIManager:nextTick(function() self:openHelper{ target = id or false, mode = "groups" } end)
            end } },
            { { text = few and tr("chg_rec", tr("chg_items")) or tr("chg_items"), callback = function()
                close_menu()
                UIManager:nextTick(function() self:openHelper{ target = id or false, mode = "items" } end)
            end } },
            { { text = tr("cancel"), callback = function() UIManager:close(d) end } },
        },
    }
    UIManager:show(d)
    return n
end

--- Quantos destaques (com disfarce) o livro tem.
function KOnnotation:countHighlights()
    local n = 0
    for _i, a in ipairs(annotations(self.ui and self.ui.highlight or {})) do
        if type(a) == "table" and a.drawer then n = n + 1 end
    end
    return n
end

-- Ajudante de preset --------------------------------------------------------------------

--- Grava estilo e cor de um destaque (como o KOReader faz ao trocar estilo ou cor).
local function write_highlight(h, a, drawer, color)
    if h.writePdfAnnotation then pcall(h.writePdfAnnotation, h, "delete", a) end
    a.drawer, a.color = drawer, color
    if h.ui and h.ui.paging and h.writePdfAnnotation then
        quiet(h.writePdfAnnotation, h, "save", a)
        if a.note then pcall(h.writePdfAnnotation, h, "content", a, a.note) end
    end
end

--- Avisa o KOReader (lista de destaques, Annotation Viewer...) e redesenha a página.
function KOnnotation:highlightsChanged(list)
    local h = self.ui.highlight
    self:refreshNames()
    for _i, a in ipairs(list) do
        pcall(function() self.ui:handleEvent(Event:new("AnnotationsModified", { a })) end)
    end
    if h and h.view and h.view.resetHighlightBoxesCache then pcall(h.view.resetHighlightBoxesCache, h.view) end
    self:refreshPage()
end

--- Abre o ajudante. o.target: id do preset que o livro vai usar (false = seguir o padrão;
-- nil = o que o livro usa agora). o.mode: "groups" | "items".
function KOnnotation:openHelper(o)
    o = o or {}
    local doc = self.ui and self.ui.doc_settings
    local hl = self.ui and self.ui.highlight
    if not (doc and hl) then return end
    local HelperModel = require("konnotation/helper_model")
    local HelperUI = require("konnotation/helper")
    local target = o.target
    if target == nil then target = doc:readSetting(Store.KEY_BOOK) or false end
    local function target_preset()
        return (target and self.store:get(target)) or self.store:get(self.store:defaultId())
    end
    local from = self.store:bookPreset(doc)
    local model = HelperModel.new{
        annotations = annotations(hl),
        from = from,
        to = target_preset(),
        lang = I18n.lang(),
        style_name = function(drawer) return tr("style_" .. tostring(drawer)) end,
        color_name = function(c)
            local slot = Palette.byId(c)
            return slot and Themes.colorName(slot.key) or tostring(c)
        end,
        delete_name = tr("hp_delete_short"),
    }
    local rec = doc:readSetting(KEY_ADJUST_UNDO)
    local w
    local function target_name()
        local p = target_preset()
        local name = p and preset_name(p) or "?"
        if not target then name = tr("follows_default", name) end
        return name
    end
    w = HelperUI:new{
        plugin = self,
        highlight = hl,
        lang = I18n.lang(),
        model = model,
        mode = o.mode or "groups",
        from_name = from and preset_name(from) or "?",
        to_name = target_name(),
        undo_count = type(rec) == "table" and #(rec.items or {}) or 0,
        on_undo = type(rec) == "table" and function()
            w:close()
            self:undoAdjust()
        end or nil,
        on_target = function()
            local d
            local rows = { { { text = tr("follows_default", preset_name(self.store:get(self.store:defaultId()))),
                align = "left", callback = function()
                    UIManager:close(d); target = false
                    model:setTarget(target_preset()); w.to_name = target_name(); w:rebuild()
                end } } }
            for _i, p in ipairs(self.store:list()) do
                if p.id ~= Store.LEGACY_ID then
                    local id = p.id
                    rows[#rows + 1] = { { text = preset_name(p), align = "left", callback = function()
                        UIManager:close(d); target = id
                        model:setTarget(target_preset()); w.to_name = target_name(); w:rebuild()
                    end } }
                end
            end
            d = ButtonDialog:new{ title = tr("hp_to"), title_align = "center", buttons = rows, rows_per_page = 10 }
            UIManager:show(d)
        end,
        switching = function() return (doc:readSetting(Store.KEY_BOOK) or false) ~= target end,
        on_apply = function(m)
            local changed = {}
            local undo = m:apply(function(a, drawer, color)
                write_highlight(hl, a, drawer, color)
                changed[#changed + 1] = a
            end, function(a)
                local i = index_of(hl, a)
                if i then pcall(hl.deleteHighlight, hl, i) end
            end)
            local before = doc:readSetting(Store.KEY_BOOK)
            local switched = (before or false) ~= target
            if #undo > 0 or switched then
                doc:saveSetting(KEY_ADJUST_UNDO, { items = undo, preset = before or false })
            end
            self.store:setBookPreset(doc, target or nil)
            w:close()
            self:highlightsChanged(changed)
            -- Mudados e apagados contados à parte, com o "desfazer" ali mesmo.
            local gone = 0
            for _i, e in ipairs(undo) do if e.deleted then gone = gone + 1 end end
            local parts = {}
            local function count(n, key) if n > 0 then parts[#parts + 1] = tr(n == 1 and key .. "_1" or key, n) end end
            count(#undo - gone, "hp_changed")
            count(gone, "hp_gone")
            if switched then parts[#parts + 1] = tr("hp_now", preset_name(target_preset())) end
            if #parts == 0 then return end
            UIManager:show(UndoPill:new{ text = table.concat(parts, ", "), on_undo = function() self:undoAdjust() end })
        end,
    }
    self:showWindow(w)
end

--- Desfaz o último ajuste do ajudante (destaques e preset do livro).
function KOnnotation:undoAdjust()
    local doc = self.ui and self.ui.doc_settings
    local hl = self.ui and self.ui.highlight
    local rec = doc and doc:readSetting(KEY_ADJUST_UNDO)
    if type(rec) ~= "table" then return end
    local HelperModel = require("konnotation/helper_model")
    local changed = {}
    local n = HelperModel.undo(annotations(hl), rec.items, function(a, drawer, color)
        write_highlight(hl, a, drawer, color)
        changed[#changed + 1] = a
    end, function(a) readd(hl, a) end)
    self.store:setBookPreset(doc, rec.preset or nil)
    doc:delSetting(KEY_ADJUST_UNDO)
    self:highlightsChanged(changed)
    UIManager:show(InfoMessage:new{ text = tr("hp_undone", n), timeout = 3 })
end

-- Ajustes pontuais pela aba -------------------------------------------------------------

--- Preset que os ajustes da aba mudam: o do livro aberto (ou o padrão).
function KOnnotation:editablePreset()
    local doc = self.ui and self.ui.document and self.ui.doc_settings
    if doc then return self.store:bookPreset(doc) end
    return self.store:get(self.store:defaultId())
end

--- Rascunho de um preset (o mesmo da configuração rápida), para ler e mudar.
function KOnnotation:presetModel(id)
    local Model = require("konnotation/setup_model")
    return Model.new{
        store = self.store,
        preset_id = id,
        options = {},
        user_dir = USER_PRESETS,
        write_file = function(path, text)
            util.makePath(path:match("^(.*)/[^/]+$"))
            return require("konnotation/safewrite").write(path, text)
        end,
        remove_file = function(path) os.remove(path) end,
        encode = function(t) return require("rapidjson").encode(t, { pretty = true, sort_keys = true }) end,
    }
end

--- O preset do livro pode ser mudado pela aba? (O Legacy é montado sozinho: não.)
function KOnnotation:presetEditable()
    local p = self:editablePreset()
    return p ~= nil and p.id ~= Store.LEGACY_ID
end

--- Redesenha tudo depois de uma mudança de preset ou de opção.
function KOnnotation:applyChanges()
    self.store:load()
    self._icon_cache = nil
    Draw.freeCache()
    self:refreshNames()
    pcall(self.adjustMargins, self)
    self:refreshPage()
end

--- Muda o preset em uso e grava na hora (como o "Concluir" da configuração rápida).
-- fn(model) devolve false, "chave_do_aviso" quando não dá.
function KOnnotation:editPreset(fn, touchmenu)
    local p = self:editablePreset()
    if not p or p.id == Store.LEGACY_ID then return end
    local m = self:presetModel(p.id)
    local ok, why = fn(m)
    if ok == false then
        if why then UIManager:show(InfoMessage:new{ text = tr(why), timeout = 3 }) end
        return
    end
    local id, err = m:finish()
    if not id then
        UIManager:show(InfoMessage:new{ text = err == require("konnotation/safewrite").FAILED and tr(err) or tr("s11_invalid", tostring(err)) })
        return
    end
    self:applyChanges()
    if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
end

--- Joga fora a versão modificada de um preset e volta ao original (com confirmação).
function KOnnotation:revertPreset(id, touchmenu, after)
    local file = self.store:modifiedFile(id)
    if not file then return end
    local orig = self.store:original(id)
    UIManager:show(ConfirmBox:new{
        danger = true,
        text = tr("revert_confirm", orig and Preset.text(orig.name, I18n.lang()) or id),
        ok_text = tr("revert_ok"),
        cancel_text = tr("cancel"),
        ok_callback = function()
            local ok, err = os.remove(file)
            if not ok then
                UIManager:show(InfoMessage:new{ text = tostring(err) })
                return
            end
            self:applyChanges()
            if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
            if after then after() end
        end,
    })
end

--- Muda uma opção geral e redesenha.
function KOnnotation:setOption(key, v, touchmenu)
    if v == nil then G_reader_settings:delSetting(key) else G_reader_settings:saveSetting(key, v) end
    if key == KEY_HEIGHT then Draw.syncHeight() end
    self:applyChanges()
    if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
end

--- Pede um texto curto (nome do tipo, etiqueta).
function KOnnotation:askText(title, value, on_save, description, limit, limit_key)
    local InputDialog = require("ui/widget/inputdialog")
    local d
    d = InputDialog:new{
        title = title,
        input = value or "",
        description = description,
        buttons = { {
            { text = tr("cancel"), id = "close", callback = function() UIManager:close(d) end },
            { text = tr("s_save"), is_enter_default = true, callback = function()
                local v = d:getInputText()
                local n = limit and Preset.tooLong(v, limit)
                if n then
                    UIManager:show(InfoMessage:new{ text = tr(limit_key or "too_long", n, limit), timeout = 4 })
                    return
                end
                UIManager:close(d)
                on_save(v)
            end },
        } },
    }
    UIManager:show(d)
    d:onShowKeyboard()
end


--- Submenu de uma categoria: ligada, nome, disfarce, símbolo na margem, rótulos.
function KOnnotation:typeMenu(slot)
    local Setup = require("konnotation/setup")
    local function cur() return self:presetModel(self:editablePreset().id):type(slot) end
    local sub = {}
    -- Disfarce
    sub[#sub + 1] = {
        text_func = function() return I18n.pair(tr("menu_mask"), tr("d_" .. cur().mask)) end,
        help_text = tr("mask_help"),
        -- Abre a tela com as amostras de todos os disfarces (a mesma da configuração rápida).
        keep_menu_open = true,
        callback = function(touchmenu) self:openMaskPicker(slot, touchmenu) end,
    }
    -- Símbolo na margem
    local function margin() return cur().margin or { kind = "none" } end
    sub[#sub + 1] = {
        text_func = function()
            local m = margin()
            local v = tr("m_" .. m.kind)
            if m.kind == "icon" then v = v .. " (" .. icon_name(m.icon) .. ")"
            elseif m.kind == "tag" then v = v .. " " .. (m.text or "") end
            return I18n.pair(tr("s8_title"), v)
        end,
        enabled_func = function() return not Symbols.current() end, -- com os símbolos das cores, não faz efeito
        help_text_func = function() return tr(Symbols.current() and "sym_paused" or "mark_help") end, -- segurar diz por quê
        sub_item_table_func = function()
            local list = {
                {
                    text = tr("m_none"),
                    radio = true,
                    checked_func = function() return margin().kind == "none" end,
                    callback = function(touchmenu)
                        self:editPreset(function(m) m:setMargin(slot, { kind = "none" }) end, touchmenu)
                    end,
                },
                {
                    text_func = function()
                        local m = margin()
                        return m.kind == "icon" and I18n.pair(tr("m_icon"), icon_name(m.icon)) or tr("m_icon")
                    end,
                    checked_func = function() return margin().kind == "icon" end,
                    sub_item_table_func = function()
                        local icons = {}
                        for _i, name in ipairs(Setup.ICON_ORDER) do
                            icons[#icons + 1] = {
                                text = tr("ic_" .. name),
                                radio = true,
                                checked_func = function() local m = margin(); return m.kind == "icon" and m.icon == name end,
                                callback = function(touchmenu)
                                    self:editPreset(function(m) m:setMargin(slot, { kind = "icon", icon = name }) end, touchmenu)
                                end,
                            }
                        end
                        icons[#icons + 1] = {
                            text_func = function()
                                local m = margin()
                                if m.kind == "icon" and Preset.isUserIcon(m.icon) then
                                    return I18n.pair(tr("ic_mine"), (m.icon:match("([^/:]+)$") or ""))
                                end
                                return tr("s8_my_icon")
                            end,
                            radio = true,
                            checked_func = function() local m = margin(); return m.kind == "icon" and Preset.isUserIcon(m.icon) end,
                            keep_menu_open = true,
                            callback = function(touchmenu) self:chooseMyIcon(slot, touchmenu) end,
                        }
                        return icons
                    end,
                },
                {
                    text_func = function()
                        local m = margin()
                        return m.kind == "tag" and I18n.pair(tr("m_tag"), m.text or "") or tr("m_tag")
                    end,
                    checked_func = function() return margin().kind == "tag" end,
                    keep_menu_open = true,
                    callback = function(touchmenu)
                        local m0 = margin()
                        self:askText(tr("s8_tag_text"), m0.kind == "tag" and m0.text or "TW", function(v)
                            v = trim(v)
                            local _, n = v:gsub("[^\128-\191]", "")
                            if n < 1 or n > 3 then
                                UIManager:show(InfoMessage:new{ text = tr("s8_tag_long"), timeout = 3 })
                                return
                            end
                            self:editPreset(function(m) m:setMargin(slot, { kind = "tag", text = v }) end, touchmenu)
                        end)
                    end,
                },
            }
            -- Em tela sem cor, o símbolo só ficaria cinza.
            if color_screen() then
                list[#list].separator = true
                list[#list + 1] = {
                    text = tr("s8_color_label"),
                    help_text = tr("s8_color_label_sub"),
                    enabled_func = function() return margin().kind ~= "none" end,
                    checked_func = function() return margin().color == "label" end,
                    callback = function(touchmenu)
                        local m0 = margin()
                        local nm = { kind = m0.kind, icon = m0.icon, text = m0.text, color = (m0.color ~= "label") and "label" or false }
                        self:editPreset(function(m) m:setMargin(slot, nm) end, touchmenu)
                    end,
                }
            end
            return list
        end,
    }
    if #sub > 0 then sub[#sub].separator = true end
    sub[#sub + 1] = {
        text = tr("menu_type_on"),
        help_text = tr("type_on_help"),
        checked_func = function() local t = cur(); return t ~= nil and t.enabled ~= false end,
        callback = function(touchmenu)
            local t = cur()
            self:editPreset(function(m)
                local ok, why = m:setEnabled(slot, t.enabled == false)
                if not ok then return false, why == "one_needed" and "s5_one_needed" or nil end
            end, touchmenu)
        end,
    }
    return sub
end

--- Escolher o disfarce de uma categoria vendo as amostras; grava na hora, como o menu.
function KOnnotation:openMaskPicker(slot, touchmenu)
    local p = self:editablePreset()
    if not p or p.id == Store.LEGACY_ID then return end
    self.store:load()
    local Setup = require("konnotation/setup")
    self:showWindow(Setup:new{
        plugin = self,
        store = self.store,
        highlight = self.ui and self.ui.highlight,
        lang = I18n.lang(),
        adjust = true,
        mask_only = slot,
        preset_id = p.id,
        options = {},
        user_dir = USER_PRESETS,
        on_mask = function(name)
            self:editPreset(function(m) m:setMask(slot, name) end, touchmenu)
        end,
    })
end

--- Rótulo de uma cor numa categoria: o nome e o texto.
function KOnnotation:editLabelMenu(slot, key, l, after)
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local c = Palette.byKey(key)
    local d
    d = MultiInputDialog:new{
        title = txt(l.label) ~= "" and txt(l.label) or c and Themes.colorName(key) or key,
        description = tr("s6_empty_removes", c and Themes.colorName(key) or key),
        fields = {
            { text = txt(l.label), hint = tr("s6_f_label"), description = tr("s6_f_label") .. " · " .. tr("support_limit", Preset.MAX_LABEL) },
            { text = txt(l.support), hint = tr("text_field"),
                description = tr("text_field") .. " · " .. tr("support_limit", Preset.MAX_SUPPORT) },
        },
        buttons = { {
            { text = tr("cancel"), id = "close", callback = function() UIManager:close(d) end },
            { text = tr("s_save"), is_enter_default = true, callback = function()
                local f = d:getFields()
                for i, lim in ipairs({ { Preset.MAX_LABEL, "too_long_label" }, { Preset.MAX_SUPPORT, "too_long_support" } }) do
                    local n = Preset.tooLong(f[i], lim[1])
                    if n then
                        UIManager:show(InfoMessage:new{ text = tr(lim[2], n, lim[1]), timeout = 4 })
                        return
                    end
                end
                UIManager:close(d)
                self:editPreset(function(m)
                    m:setLabel(slot, key, { label = f[1], support = f[2] }, I18n.lang())
                end)
                if after then after() end
            end },
        } },
    }
    UIManager:show(d)
    d:onShowKeyboard()
end

--- "Margem do livro": tudo o que mexe nela, num lugar só.
-- No livro aberto, os símbolos mostram o que está valendo nele: quem pôs a própria margem no KOReader vê "Manter".
function KOnnotation:marginMenu()
    local function current()
        local doc = self.ui and self.ui.document and self.ui.doc_settings
        if doc and doc:readSetting(Margin.KEY_OWN) then return "auto" end
        return self:setting(KEY_MARGIN_SPACE)
    end
    local function space(v)
        return {
            text = v == "always" and tr("mg_suggested", tr("mg_always")) or tr("mg_" .. v),
            help_text = tr("mg_" .. v .. "_help"),
            radio = true,
            checked_func = function() return current() == v end,
            callback = function(touchmenu)
                if current() == v then return end -- já é o que vale: não mexe nos outros livros
                local doc = self.ui and self.ui.document and self.ui.doc_settings
                if doc then doc:delSetting(Margin.KEY_OWN) end -- escolheu de novo: vale também neste livro
                self:setOption(KEY_MARGIN_SPACE, v, touchmenu)
            end,
        }
    end
    local list = {
        {
            text_func = function() return I18n.pair(tr("mg_symbols"), tr("mg_" .. current())) end,
            help_text = tr("mg_symbols_help"),
            sub_item_table = { space("auto"), space("always") },
        },
        {
            text = tr("mg_stickers"),
            help_text = tr("stk_margin_help"),
            sub_item_table_func = function() return self:stickerMarginMenu() end,
            separator = true,
        },
    }
    if not (self.ui and self.ui.document) then return list end
    local function original() return self:bookMargins() and self.ui.doc_settings:readSetting(KEY_ORIG_MARGINS) end
    if self:bookMargins() then
        list[#list + 1] = {
            text = tr("mg_restore"),
            help_text = tr("mg_restore_help"),
            enabled_func = function() return original() ~= nil end,
            callback = function(touchmenu)
                self:restoreBookMargins()
                self:refreshPage()
                if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
            end,
        }
    end
    list[#list + 1] = {
        text_func = function()
            local now, orig = self:bookMargins(), original()
            if not now then return tr("mg_pdf") end
            if not orig then return tr("mg_same", now[1], now[2]) end
            return tr("mg_now", now[1], now[2], orig[1], orig[2])
        end,
        help_text = tr("mg_now_help"),
        enabled_func = function() return false end,
    }
    return list
end

--- "Disfarces e símbolos" e os itens de "Cores e acessibilidade": { themes, adjust, symbols }.
function KOnnotation:adjustItems()
    local masks = {
        text = tr("menu_masks"),
        enabled_func = function() return self:presetEditable() end,
        help_text = tr("menu_types_help"),
        sub_item_table_func = function()
            local p = self:editablePreset()
            local list = {}
            for _i, t in ipairs(self:presetModel(p.id):types()) do
                local slot = t.slot
                list[#list + 1] = {
                    text_func = function()
                        local ct = self:presetModel(self:editablePreset().id):type(slot)
                        local name = txt(ct.name)
                        if ct.enabled == false then return name .. " (" .. tr("menu_type_off") .. ")" end
                        return I18n.pair(name, tr("d_" .. (ct.mask or "none")))
                    end,
                    help_text = tr("type_help"),
                    sub_item_table_func = function() return self:typeMenu(slot) end,
                }
            end
            if #list > 0 then list[#list].separator = true end
            list[#list + 1] = {
                text_func = function()
                    local now = Draw.syncHeight()
                    return I18n.pair(tr("height_menu"), type(now) == "number" and now .. "%" or tr("height_" .. now))
                end,
                help_text = tr("height_help"),
                sub_item_table_func = function()
                    local heights = {}
                    for _i, v in ipairs({ "thick", "medium", "slim" }) do
                        heights[#heights + 1] = {
                            text = tr("height_" .. v),
                            help_text = tr("height_help"),
                            radio = true,
                            checked_func = function() return Draw.syncHeight() == v end,
                            callback = function(touchmenu) self:setOption(KEY_HEIGHT, v, touchmenu) end,
                        }
                    end
                    -- Uma altura escolhida no KOReader que não é nenhuma das três.
                    local pct = Draw.syncHeight()
                    if type(pct) == "number" then
                        heights[#heights + 1] = {
                            text = pct .. "% (KOReader)", radio = true,
                            checked_func = function() return Draw.syncHeight() == pct end,
                            callback = function(touchmenu) self:setOption(KEY_HEIGHT, pct, touchmenu) end,
                        }
                    end
                    return heights
                end,
            }
            list[#list + 1] = {
                text = tr("mg_icons"),
                help_text_func = function() return tr(Symbols.current() and "sym_paused" or "mg_icons_help") end,
                enabled_func = function() return not Symbols.current() end, -- os das cores aparecem sempre
                checked_func = function() return Symbols.current() ~= nil or self:setting(KEY_ICONS) end,
                callback = function(touchmenu) self:setOption(KEY_ICONS, not self:setting(KEY_ICONS), touchmenu) end,
            }
            return list
        end,
    }
    local themes = {
        text_func = function()
            pcall(sync_tones, self.ui)
            return tr("themes_menu_now", Themes.current().name)
        end,
        help_text = tr("themes_help"),
        keep_menu_open = true,
        callback = function(touchmenu) self:openThemes(touchmenu) end,
    }
    local adjust = {
        text = tr("adjust_on"),
        help_text = tr("adjust_help"),
        checked_func = function() return self:setting(KEY_ADJUST) end,
        callback = function(touchmenu)
            Draw.adjust = not self:setting(KEY_ADJUST)
            self:setOption(KEY_ADJUST, Draw.adjust, touchmenu)
        end,
    }
    local symbols = {
        text_func = function() return I18n.pair(tr("sym_menu"), tr("sym_" .. (Symbols.current() or "off"))) end,
        help_text = tr("sym_help"),
        keep_menu_open = true,
        callback = function(touchmenu) self:openSymbols(touchmenu) end,
    }
    return masks, { themes = themes, adjust = adjust, symbols = symbols }
end

--- Abre a janela de escolher letra (com amostras). on_choose(nome) — nil = a padrão.
function KOnnotation:pickFont(title, default_text, current, on_choose)
    local FontPicker = require("konnotation/fontpicker")
    -- Um instante depois: o menu termina de se redesenhar antes, e a janela fica por cima.
    UIManager:nextTick(function()
        UIManager:show(FontPicker:new{
            title = title, default_text = default_text, current = current,
            families = require("konnotation/uifont").families(), on_choose = on_choose,
        })
    end)
end

--- "Notas no painel de consulta": letra, tamanho, alinhamento e linhas da nota pra ler.
function KOnnotation:noteStyleMenu()
    local NoteStyle = require("konnotation/notestyle")
    local function choice(key, value, text)
        return {
            text = text, radio = true,
            checked_func = function() return G_reader_settings:readSetting(key) == value end,
            callback = function()
                if value == nil then G_reader_settings:delSetting(key) else G_reader_settings:saveSetting(key, value) end
            end,
        }
    end
    local function current(key, default_text, fmt)
        local v = G_reader_settings:readSetting(key)
        if v == nil then return default_text end
        return fmt and fmt(v) or tostring(v)
    end
    local align_name = { left = tr("align_left"), justify = tr("align_justify"), center = tr("align_center") }
    return {
        text = tr("notes_menu"),
        help_text = tr("notes_menu_help"),
        sub_item_table = {
            {
                text_func = function() return I18n.pair(tr("note_font"), current(NoteStyle.KEY_FONT, tr("note_font_default"))) end,
                keep_menu_open = true,
                callback = function(touchmenu)
                    self:pickFont(tr("note_font"), tr("note_font_default"), NoteStyle.font(), function(name)
                        if name then G_reader_settings:saveSetting(NoteStyle.KEY_FONT, name)
                        else G_reader_settings:delSetting(NoteStyle.KEY_FONT) end
                        if touchmenu then touchmenu:updateItems() end
                    end)
                end,
            },
            {
                text_func = function() return I18n.pair(tr("note_size"), current(NoteStyle.KEY_SIZE, tr("note_size_default"))) end,
                keep_menu_open = true,
                callback = function(touchmenu)
                    -- Setas pra escolher, e "Padrão" volta ao tamanho do painel.
                    local SpinWidget = require("ui/widget/spinwidget")
                    local default = 17 -- a letra do painel
                    UIManager:nextTick(function() UIManager:show(SpinWidget:new{
                        title_text = tr("note_size"),
                        info_text = tr("note_size_info"),
                        value = NoteStyle.size(default),
                        value_min = 12, value_max = 36, value_step = 1, value_hold_step = 4,
                        default_value = default,
                        ok_text = tr("s_save"), cancel_text = tr("close"),
                        callback = function(spin)
                            if spin.value == default then G_reader_settings:delSetting(NoteStyle.KEY_SIZE)
                            else G_reader_settings:saveSetting(NoteStyle.KEY_SIZE, spin.value) end
                            if touchmenu then touchmenu:updateItems() end
                        end,
                    }) end)
                end,
            },
            {
                text_func = function()
                    return I18n.pair(tr("note_align"), current(NoteStyle.KEY_ALIGN, tr("align_left"), function(v) return align_name[v] or v end))
                end,
                sub_item_table_func = function()
                    return {
                        choice(NoteStyle.KEY_ALIGN, nil, tr("align_left")),
                        choice(NoteStyle.KEY_ALIGN, "justify", tr("align_justify")),
                        choice(NoteStyle.KEY_ALIGN, "center", tr("align_center")),
                    }
                end,
            },
            {
                text_func = function() return I18n.pair(tr("note_lines"), current(NoteStyle.KEY_LINES, tr("note_lines_default"))) end,
                help_text = tr("note_lines_help"),
                sub_item_table_func = function()
                    local list = { choice(NoteStyle.KEY_LINES, nil, tr("note_lines_default")) }
                    list[1].separator = true
                    for _i, n in ipairs(NoteStyle.LINES) do list[#list + 1] = choice(NoteStyle.KEY_LINES, n, tostring(n)) end
                    return list
                end,
            },
        },
    }
end

--- A fonte de emojis: ligar (com licença) ou desligar.
function KOnnotation:emojiMenu()
    return {
        text_func = function()
            local EmojiFont = require("konnotation/emojifont")
            local state = EmojiFont.isActive() and "emo_font_state_on"
                or (EmojiFont.isOn() and "emo_font_state_restart" or "emo_font_state_off")
            return I18n.pair(tr("emo_font_menu"), tr(state))
        end,
        help_text = tr("emo_font_help"),
        keep_menu_open = true,
        callback = function(touchmenu)
            local EmojiFont = require("konnotation/emojifont")
            if EmojiFont.isOn() then
                local ConfirmBox = require("konnotation/notice").Ask
                UIManager:show(ConfirmBox:new{
                    text = tr("emo_font_off_ask"),
                    ok_text = tr("emo_font_off_ok"),
                    ok_callback = function()
                        EmojiFont.uninstall()
                        if touchmenu then touchmenu:updateItems() end
                        Notice.restart(tr("emo_font_off_done"))
                    end,
                })
            else
                self:askEmojiFont(function() if touchmenu then touchmenu:updateItems() end end)
            end
        end,
    }
end

-- Figurinhas ------------------------------------------------------------------------------

for name, fn in pairs(require("konnotation/stickerpage")) do KOnnotation[name] = fn end
for name, fn in pairs(Margin.methods) do KOnnotation[name] = fn end

--- As pastas dos pacotes: a da pessoa e a do plugin.
function KOnnotation:stickerDirs() return USER_STICKERS, self.path .. "/figurinhas" end

--- Tamanho de uma figurinha nova, em linhas.
function KOnnotation:stickerStartSize()
    return 2 -- M: dá para mudar cada uma no cartão
end

local warned_stickers = {} -- cada aviso aparece uma vez só, até reiniciar o KOReader

--- Avisa o que ficou de fora. list = { { code, name, detail }, ... }
local function warn_stickers(list)
    local lines = {}
    for _i, w in ipairs(list) do
        local k = w.code .. "|" .. tostring(w.name)
        if not warned_stickers[k] then
            warned_stickers[k] = true
            if #lines < 6 then lines[#lines + 1] = "• " .. T(tr("stk_warn_" .. w.code), w.name, w.detail or "") end
            logger.info(TAG, "figurinhas:", w.code, w.name, w.detail or "")
        end
    end
    if #lines > 0 then
        UIManager:show(InfoMessage:new{ text = tr("stk_warn_title") .. "\n\n" .. table.concat(lines, "\n") })
    end
end

--- Abre os .zip novos da pasta e chama `after`. Pergunta antes de trocar um pacote que já existe.
function KOnnotation:openStickerZips(after)
    local done = G_reader_settings:readSetting(Stickers.KEY_ZIPS) or {}
    local jobs, bad = {}, {}
    local zips = Stickers.newZips(USER_STICKERS, done)
    if #zips == 0 then return after(bad) end
    local packs = self:stickerPacks(true)
    local have = {}
    for _i, p in ipairs(packs) do have[p.key] = p end
    for _i, z in ipairs(zips) do
        done[z.file] = z.mark -- se o zip ficar na pasta, aqui fica anotado que ele já foi visto
        local zp, whole = Stickers.zipPacks(z.path)
        z.can_delete, z.left = whole, zp and #zp or 0
        if not zp or #zp == 0 then bad[#bad + 1] = { code = "zip", name = z.file } end
        for _j, p in ipairs(zp or {}) do jobs[#jobs + 1] = { zip = z, pack = p } end
    end
    G_reader_settings:saveSetting(Stickers.KEY_ZIPS, done)
    local function step(i)
        local j = jobs[i]
        if not j then
            return after(bad)
        end
        local function open()
            local ok, res = pcall(Stickers.unzip, j.zip.path, j.pack, USER_STICKERS)
            if not ok or not res then
                logger.warn(TAG, "figurinhas: zip", j.zip.file, res)
                bad[#bad + 1] = { code = "zip", name = j.zip.file }
            else
                have[j.pack.key] = j.pack
                -- Abriu tudo: o zip não serve mais. Se algo ficou de fora, ele continua na pasta.
                j.zip.left = j.zip.left - 1
                if j.zip.can_delete and j.zip.left == 0 and os.remove(j.zip.path) then
                    done[j.zip.file] = nil
                    G_reader_settings:saveSetting(Stickers.KEY_ZIPS, done)
                end
            end
            step(i + 1)
        end
        if not have[j.pack.key] then return open() end
        UIManager:show(ConfirmBox:new{
            text = T(tr("stk_zip_replace"), Stickers.pretty(j.pack.id), j.zip.file),
            ok_text = tr("stk_zip_replace_ok"),
            cancel_text = tr("stk_zip_keep"),
            ok_callback = open,
            cancel_callback = function() step(i + 1) end,
        })
    end
    step(1)
end

--- A autoria de um pacote pode ser escrita aqui? Só nos da pessoa, e nunca por cima da de outra.
function KOnnotation:canCreditPack(pack)
    if pack.builtin or not pack.dir then return false end
    local mine = G_reader_settings:readSetting(Stickers.KEY_MINE)
    return Stickers.credit(pack) == nil or (type(mine) == "table" and mine[pack.key] == pack.info.author)
end

--- Dados do pacote (segurar a capa, ou o nome no menu). on_change(pack): a autoria mudou.
function KOnnotation:showStickerPack(pack, on_change)
    local lines = { Stickers.packName(pack, I18n.lang()), "" }
    local by = Stickers.credit(pack)
    lines[#lines + 1] = by == "unknown" and tr("stk_unknown_line") or I18n.pair(tr("w5_author"), by or tr("stk_no_license"))
    lines[#lines + 1] = T(tr("stk_license"), pack.builtin and pack.key == "reactions" and tr("stk_reactions_license")
        or pack.info.license or tr("stk_no_license"))
    if pack.info.link then lines[#lines + 1] = pack.info.link end
    lines[#lines + 1] = #pack.items == 1 and tr("stk_count_one") or T(tr("stk_count"), #pack.items)
    lines[#lines + 1] = tr(pack.builtin and "stk_builtin" or "stk_yours")
    if not self:canCreditPack(pack) then
        UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n") })
        return
    end
    local dialog
    dialog = ButtonDialog:new{
        title = table.concat(lines, "\n"),
        title_align = "left",
        buttons = { {
            { text = tr("close"), callback = function() UIManager:close(dialog) end },
            { text = tr("stk_credit_btn"), callback = function()
                UIManager:close(dialog)
                self:editStickerCredit(pack, on_change)
            end },
        } },
    }
    UIManager:show(dialog)
end

--- Escrever a autoria, a licença e o link de um pacote da pessoa.
function KOnnotation:editStickerCredit(pack, on_change)
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local d
    d = MultiInputDialog:new{
        title = I18n.pair(tr("w5_author"), Stickers.packName(pack, I18n.lang())),
        fields = {
            { text = pack.info.author or "", hint = tr("stk_credit_author"), description = tr("stk_credit_tip") },
            { text = pack.info.license or "", hint = tr("stk_credit_license") },
            { text = pack.info.link or "", hint = tr("stk_credit_link") },
        },
        buttons = { {
            { text = tr("cancel"), id = "close", callback = function() UIManager:close(d) end },
            { text = tr("s_save"), is_enter_default = true, callback = function()
                local f = d:getFields()
                local author = f[1]:match("^%s*(.-)%s*$")
                local n = Preset.tooLong(author, Stickers.MAX_AUTHOR)
                if n then
                    UIManager:show(InfoMessage:new{ text = tr("too_long", n, Stickers.MAX_AUTHOR), timeout = 4 })
                    return
                end
                local rapidjson = require("rapidjson")
                local ok, err = Stickers.saveCredit(pack.dir, { author = author, license = f[2], link = f[3] }, {
                    decode = rapidjson.decode,
                    encode = function(t) return rapidjson.encode(t, { pretty = true, sort_keys = true }) end,
                })
                if not ok then
                    UIManager:show(InfoMessage:new{ text = tr("stk_credit_fail", err) })
                    return
                end
                local mine = G_reader_settings:readSetting(Stickers.KEY_MINE) or {}
                mine[pack.key] = author ~= "" and author or nil
                G_reader_settings:saveSetting(Stickers.KEY_MINE, mine)
                local function text(v) return v:match("%S") and v:match("^%s*(.-)%s*$") or nil end
                pack.info.author, pack.info.license, pack.info.link = text(author), text(f[2]), text(f[3])
                UIManager:close(d)
                if on_change then on_change(pack) end
                self:showStickerPack(pack, on_change)
            end },
        } },
    }
    UIManager:show(d)
    d:onShowKeyboard()
end

--- Abre a janela de figurinhas. on_pick(pack, item).
function KOnnotation:pickSticker(on_pick, on_cancel)
    pcall(util.makePath, USER_STICKERS)
    self:openStickerZips(function(bad_zips)
        local packs, warnings = self:stickerPacks(true)
        for _i, w in ipairs(bad_zips) do warnings[#warnings + 1] = w end
        local shown = Stickers.visible(packs, G_reader_settings:readSetting(Stickers.KEY_HIDDEN))
        local recents, top = Stickers.favorites(shown, G_reader_settings:readSetting(Stickers.KEY_USAGE))
        local Picker = require("konnotation/stickerpicker")
        local picker = Picker:new{
            packs = shown,
            recents = recents,
            top = top,
            start_pack = G_reader_settings:readSetting(Stickers.KEY_LAST),
            user_dir = USER_STICKERS,
            star_file = self.path .. "/icons/margin-star.svg",
            on_cancel = on_cancel,
            on_tab = function(pack) G_reader_settings:saveSetting(Stickers.KEY_LAST, pack.key) end,
            on_pack_info = function(pack)
                self:showStickerPack(pack, function() UIManager:setDirty("all", "ui") end)
            end,
            on_bad = function(list)
                local w = {}
                for _i, b in ipairs(list) do w[#w + 1] = { code = b.why, name = b.item.file } end
                warn_stickers(w)
            end,
            on_pick = function(pack, item)
                G_reader_settings:saveSetting(Stickers.KEY_LAST, pack.key)
                -- A contagem fica só no aparelho, como a dos emojis.
                G_reader_settings:saveSetting(Stickers.KEY_USAGE,
                    Stickers.countUse(G_reader_settings:readSetting(Stickers.KEY_USAGE), Stickers.ref(pack, item)))
                if on_pick then on_pick(pack, item) end
            end,
        }
        UIManager:show(picker, "ui", picker.dimen)
        warn_stickers(warnings)
    end)
end

--- Menu "Pacotes de figurinhas": como adicionar, e mostrar ou esconder cada pacote.
function KOnnotation:stickerMenu()
    pcall(util.makePath, USER_STICKERS)
    local packs = self:stickerPacks(true)
    local sub = {
        {
            text = tr("stk_add"),
            help_text = tr("stk_add_help"),
            keep_menu_open = true,
            callback = function()
                UIManager:show(InfoMessage:new{ text = T(tr("stk_add_how"), USER_STICKERS) })
            end,
        },
    }
    sub[#sub].separator = true
    for _i, p in ipairs(packs) do
        sub[#sub + 1] = {
            text = T("%1 (%2)", Stickers.packName(p, I18n.lang()), #p.items),
            checked_func = function()
                local h = G_reader_settings:readSetting(Stickers.KEY_HIDDEN)
                return not (h and h[p.key])
            end,
            callback = function()
                local h = G_reader_settings:readSetting(Stickers.KEY_HIDDEN) or {}
                h[p.key] = not h[p.key] and true or nil
                G_reader_settings:saveSetting(Stickers.KEY_HIDDEN, h)
            end,
            hold_callback = function() self:showStickerPack(p) end,
        }
    end
    return sub
end

function KOnnotation:menuItems()
    local items = {}
    local doc = self.ui and self.ui.document and self.ui.doc_settings

    -- Os presets que dá pra escolher pros livros novos.
    local function newBooksItem()
        return {
            text_func = function()
                local d = self.store:get(self.store:defaultId())
                local name = tr("default_preset") .. " (" .. tr("for_new_books") .. ")"
                return d and I18n.pair(name, preset_name(d)) or name
            end,
            help_text = tr("default_preset_help"),
            sub_item_table_func = function()
                local sub = {}
                for _i, p in ipairs(self.store:list(false)) do
                    local id = p.id
                    sub[#sub + 1] = {
                        text = preset_name(p),
                        radio = true,
                        checked_func = function() return self.store:defaultId() == id end,
                        callback = function() self.store:setDefault(id) end,
                    }
                end
                return sub
            end,
        }
    end
    -- Salvar uma cópia, voltar ao original (só aparece se o preset foi mudado) e presets com problema.
    local function presetExtras(sub)
        local p = self:editablePreset()
        if p then
            sub[#sub].separator = true
            sub[#sub + 1] = {
                text = tr("s11_save_as"),
                help_text = tr("s11_save_as_sub", (USER_PRESETS:gsub("^.*/koreader/", "koreader/"))),
                keep_menu_open = true,
                callback = function(touchmenu) self:savePresetAs(touchmenu) end,
            }
        end
        if p and self.store:isModified(p.id) then
            sub[#sub + 1] = {
                text = tr("revert_preset"),
                help_text = tr("revert_preset_help"),
                keep_menu_open = true,
                callback = function(touchmenu) self:revertPreset(self:editablePreset().id, touchmenu) end,
            }
        end
        if #self.store.errors > 0 then
            sub[#sub + 1] = {
                text = tr("preset_errors", #self.store.errors),
                keep_menu_open = true,
                callback = function()
                    local lines = {}
                    for _i, e in ipairs(self.store.errors) do
                        lines[#lines + 1] = e.file:match("[^/]+$") .. "\n  " .. tostring(e.reason)
                    end
                    UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n\n") })
                end,
            }
        end
        return sub
    end

    -- 1. Preset deste livro (na biblioteca: o dos livros novos)
    if doc then
        items[#items + 1] = {
            text_func = function()
                local p = self.store:bookPreset(doc)
                return p and I18n.pair(tr("book_preset"), preset_name(p)) or tr("book_preset")
            end,
            sub_item_table_func = function()
                local sub = {
                    {
                        text_func = function()
                            local d = self.store:get(self.store:defaultId())
                            return tr("follows_default", d and preset_name(d) or "?")
                        end,
                        radio = true,
                        checked_func = function() return doc:readSetting(Store.KEY_BOOK) == nil end,
                        callback = function(touchmenu) self:changeBookPreset(nil, touchmenu) end,
                        separator = true,
                    },
                }
                local list = self.store:list()
                local current = doc:readSetting(Store.KEY_BOOK)
                -- O Legacy fica na lista mesmo depois da troca, para dar para voltar a ele.
                if current == Store.LEGACY_ID
                    or Store.hasOldHighlights(annotations(self.ui.highlight), self.store:installedAt()) then
                    list[#list + 1] = self.store:get(Store.LEGACY_ID)
                end
                for _i, p in ipairs(list) do
                    local id = p.id
                    sub[#sub + 1] = {
                        text = preset_name(p),
                        radio = true,
                        checked_func = function() return doc:readSetting(Store.KEY_BOOK) == id end,
                        callback = function(touchmenu) self:changeBookPreset(id, touchmenu) end,
                        help_text = id == Store.LEGACY_ID and tr("legacy_help") or nil,
                    }
                end
                sub[#sub + 1] = {
                    text = tr("s3_browse"),
                    help_text = tr("browse_book_help"),
                    keep_menu_open = true,
                    callback = function(touchmenu)
                        self:browsePreset(function(id) self:changeBookPreset(id, touchmenu) end)
                    end,
                    separator = true,
                }
                sub[#sub + 1] = newBooksItem()
                return presetExtras(sub)
            end,
        }
    else
        items[#items + 1] = newBooksItem()
        local item = items[#items]
        local list_func = item.sub_item_table_func
        item.sub_item_table_func = function()
            local sub = list_func()
            if #sub > 0 then sub[#sub].separator = true end
            sub[#sub + 1] = {
                text = tr("s3_browse"),
                help_text = tr("browse_book_help"),
                keep_menu_open = true,
                callback = function(touchmenu)
                    self:browsePreset(function(id)
                        self.store:setDefault(id)
                        if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
                    end)
                end,
            }
            return presetExtras(sub)
        end
    end

    -- 2. Visão geral do preset (nomes e textos; tocar ou segurar edita; o nome do preset também)
    items[#items + 1] = {
        text = tr("menu_labels"),
        help_text = tr("ov_help"),
        callback = function(touchmenu)
            if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
            UIManager:nextTick(function() self:openGuide() end)
        end,
    }

    -- 3. Ajustar destaques deste livro (ajudante de preset)
    items[#items + 1] = {
        text = tr("menu_adjust"),
        help_text = tr("menu_adjust_help"),
        enabled_func = function() return doc ~= nil and self:countHighlights() > 0 end,
        callback = function(touchmenu)
            if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
            UIManager:nextTick(function()
                self:openHelper{ mode = self:countHighlights() <= MANY_HIGHLIGHTS and "items" or "groups" }
            end)
        end,
        separator = true,
    }

    -- 4. Disfarces e símbolos do preset, por categoria
    local masks, more = self:adjustItems()
    items[#items + 1] = masks

    -- Annotation Viewer (patch): ligar e desligar (em Dicionário e plugins)
    local av_item = {
        text = tr("menu_av_extras"),
        help_text = tr("av_patch_help"),
        checked_func = function() return self:setting(KEY_EXTRA_AV) ~= false end,
        callback = function(touchmenu)
            self:setOption(KEY_EXTRA_AV, self:setting(KEY_EXTRA_AV) == false, touchmenu)
        end,
    }

    -- Idioma do plugin (em Configuração e ajuda)
    local function lang_item(v, text)
        return {
            text = text,
            radio = true,
            checked_func = function() return self:setting(KEY_LANG) == v end,
            callback = function(touchmenu)
                if self:setting(KEY_LANG) == v then return end
                self:setLanguage(v)
                if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
            end,
        }
    end
    local lang_menu = {
        help_text = tr("lang_help"),
        text_func = function()
            local v = self:setting(KEY_LANG)
            return I18n.pair(tr("lang"), (v == nil or v == "auto") and tr("lang_auto_short") or I18n.languageName(v))
        end,
        sub_item_table_func = function()
            -- Um item por arquivo em lang/ (quem traduzir pra outro idioma já aparece aqui).
            local sub = { lang_item("auto", tr("lang_auto")) }
            for _i, l in ipairs(I18n.available()) do sub[#sub + 1] = lang_item(l.code, l.name) end
            return sub
        end,
        separator = true,
    }

    local function group(name, build)
        items[#items + 1] = { text = tr(name), help_text = tr(name .. "_help"), sub_item_table_func = build }
    end

    -- 5. Cores e acessibilidade. Sem cor na tela, os símbolos vêm primeiro.
    group("colors_menu", function()
        if color_screen() then return { more.themes, more.symbols, more.adjust } end
        return { more.symbols, more.themes, more.adjust }
    end)

    -- 6. Ao marcar
    group("marking_menu", function()
        return {
            {
                text_func = function() return I18n.pair(tr("select_menu"), Meaning.selectName(self)) end,
                help_text = tr("select_help"),
                sub_item_table_func = function()
                    local sub = {}
                    for _i, how in ipairs({ "ask", "panel", "mark" }) do
                        sub[#sub + 1] = {
                            text = tr("select_" .. how),
                            radio = true,
                            checked_func = function()
                                local now, ko_only = Meaning.selectMode(self)
                                return now == how and not ko_only
                            end,
                            callback = function() Meaning.setSelectMode(self, how) end,
                        }
                    end
                    -- A pessoa escolheu no KOReader uma ação que não existe aqui: ela aparece, marcada.
                    if select(2, Meaning.selectMode(self)) then
                        sub[#sub + 1] = {
                            text = Meaning.selectName(self), radio = true,
                            checked_func = function() return select(2, Meaning.selectMode(self)) ~= nil end,
                            enabled_func = function() return select(2, Meaning.selectMode(self)) ~= nil end,
                            callback = function() end,
                        }
                    end
                    return sub
                end,
            },
            {
                text = tr("more_open"),
                help_text = tr("more_open_help"),
                checked_func = function() return self:setting(KEY_MORE_OPEN) or self:setting(KEY_MORE_OPEN_CARD) end,
                sub_item_table_func = function()
                    local sub = {}
                    for _i, o in ipairs({ { KEY_MORE_OPEN, "more_open_panel" }, { KEY_MORE_OPEN_CARD, "more_open_card" } }) do
                        sub[#sub + 1] = {
                            text = tr(o[2]),
                            checked_func = function() return self:setting(o[1]) end,
                            callback = function() G_reader_settings:saveSetting(o[1], not self:setting(o[1])) end,
                        }
                    end
                    return sub
                end,
            },
            {
                text = tr("more_buttons"),
                help_text = tr("more_buttons_help"),
                enabled_func = function() return self.ui and self.ui.highlight ~= nil and self.ui.document ~= nil end,
                keep_menu_open = true,
                callback = function() self:openMoreButtons() end,
            },
            {
                text = tr("undo_notice"),
                help_text = tr("undo_notice_help"),
                checked_func = function() return self:setting(KEY_UNDO_NOTICE) end,
                callback = function() G_reader_settings:saveSetting(KEY_UNDO_NOTICE, not self:setting(KEY_UNDO_NOTICE)) end,
            },
            {
                text = tr("clean_close"),
                help_text = tr("clean_close_help"),
                checked_func = Clean.isOn,
                callback = function() G_reader_settings:saveSetting(Clean.KEY_CLEAN, not Clean.isOn()) end,
            },
        }
    end)

    -- 7. Dicionário e plugins
    group("plugins_menu", function()
        local list = { Meaning.menuItem() }
        list[#list + 1] = Meaning.fdMenuItem(self) -- só para quem usa o FloatDict
        if self:pluginInstalled("annotationsviewer") then list[#list + 1] = av_item end
        if package.loaded["modules/menu/patches/zen_mode"] then -- só para quem usa o ZenOS
            list[#list + 1] = {
                text = tr("zen_tab"),
                help_text = tr("zen_tab_help"),
                checked_func = function() return G_reader_settings:readSetting(KEY_ZEN_TAB) ~= false end,
                callback = function()
                    G_reader_settings:saveSetting(KEY_ZEN_TAB, G_reader_settings:readSetting(KEY_ZEN_TAB) == false)
                end,
            }
        end
        list[#list + 1] = {
            text = tr("export_names"),
            help_text = tr("export_names_help"),
            checked_func = Names.exportOn,
            callback = function() G_reader_settings:saveSetting(Names.KEY_EXPORT, not Names.exportOn()) end,
        }
        return list
    end)

    -- 8. Letra e notas
    group("text_menu", function()
        return {
            {
                -- Letra das telas do plugin: a do KOReader ou uma das letras que ele já tem.
                text_func = function()
                    local UIFont = require("konnotation/uifont")
                    local name = UIFont.current()
                    return I18n.pair(tr("ui_font"), name == UIFont.KOREADER and tr("ui_font_default") or name)
                end,
                help_text = tr("ui_font_help"),
                keep_menu_open = true,
                callback = function(touchmenu)
                    local UIFont = require("konnotation/uifont")
                    local now = UIFont.current()
                    self:pickFont(tr("ui_font"), tr("ui_font_default"), now ~= UIFont.KOREADER and now or nil, function(name)
                        UIFont.choose(name)
                        Draw.freeCache() -- as etiquetas da margem usam a mesma letra
                        if self.ui.document then self:refreshPage() end
                        if touchmenu then touchmenu:updateItems() end
                    end)
                end,
            },
            self:noteStyleMenu(),
            self:emojiMenu(),
        }
    end)

    local setup_item = {
        text = tr("setup_menu"),
        help_text = tr("setup_menu_help"),
        callback = function(touchmenu)
            if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
            UIManager:nextTick(function() self:openSetup() end)
        end,
    }

    -- 9. Configuração e ajuda: configuração rápida, idioma, versão, atualização, verificar os extras
    items[#items + 1] = {
        text_func = function() return T("%1 · v%2", tr("about"), self:versionText()) end,
        sub_item_table_func = function()
            return {
                setup_item,
                {
                    text = tr("news_title"),
                    help_text = tr("news_help"),
                    callback = function(touchmenu)
                        if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
                        UIManager:nextTick(function() self:showNews(true) end)
                    end,
                },
                lang_menu,
                {
                    text = T("%1 v%2", tr("plugin_name"), self:versionText()),
                    help_text = tr("version_help"),
                    keep_menu_open = true,
                    callback = function()
                        UIManager:show(InfoMessage:new{
                            text = T("%1 v%2\n\n%3\n\n%4", tr("plugin_name"), self:versionText(),
                                tr("plugin_description"), tr("hold_tip")),
                        })
                    end,
                },
                {
                    text = tr("upd_check"),
                    help_text = tr("upd_help"),
                    keep_menu_open = true,
                    callback = function() self:checkUpdate() end,
                },
                {
                    text = tr("check_extras"),
                    help_text = tr("check_extras_help"),
                    keep_menu_open = true,
                    callback = function() self:showExtrasCheck() end,
                    separator = true,
                },
                {
                    text = tr("zero_menu"),
                    help_text = tr("zero_help"),
                    callback = function(touchmenu)
                        if touchmenu and touchmenu.closeMenu then touchmenu:closeMenu() end
                        UIManager:nextTick(function() self:askStartOver() end)
                    end,
                },
            }
        end,
    }

    -- 10. Pacotes de figurinhas (no menu, fica depois de Dicionário e plugins)
    items[#items + 1] = {
        text = tr("stk_menu"),
        help_text = tr("stk_menu_help"),
        sub_item_table_func = function() return self:stickerMenu() end,
    }

    -- 11. Margem do livro (no menu, fica depois de Disfarces e símbolos)
    items[#items + 1] = {
        text = tr("mg_menu"),
        help_text = tr("mg_menu_help"),
        sub_item_table_func = function() return self:marginMenu() end,
    }
    return items
end

return KOnnotation
