local _, PersonalResource = ...
local prset = nil
local DEFAULT_WIDTH = 680
local DEFAULT_HEIGHT = 500
local ADDED = "2026-11-21"
local UI_ADDED = "2026-12-28"
local LANGUAGES = {{"English", "enUS"}, {"Deutsch", "deDE"}, {"Español (España)", "esES"}, {"Español (México)", "esMX"}, {"Français", "frFR"}, {"Italiano", "itIT"}, {"한국어", "koKR"}, {"Polski", "plPL"}, {"Português (Brasil)", "ptBR"}, {"Русский", "ruRU"}, {"Türkçe", "trTR"}, {"Українська", "ukUA"}, {"简体中文", "zhCN"}, {"繁體中文", "zhTW"}}
local languageNames = {}
for _, info in ipairs(LANGUAGES) do
    languageNames[info[2]] = info[1]
end

function PersonalResource:GetLanguage()
    local lang = type(PersonalResourceG) == "table" and PersonalResourceG["LANGUAGE"] or nil
    if lang ~= nil and languageNames[lang] ~= nil then return lang end
    if languageNames[GetLocale()] ~= nil then return GetLocale() end
    return "enUS"
end

PersonalResource.LibTrans = PersonalResource.Trans
function PersonalResource:Trans(key, lang, ...)
    return PersonalResource.LibTrans(self, key, lang or PersonalResource:GetLanguage(), ...)
end

function PersonalResource:SetLanguage(lang)
    if languageNames[lang] == nil or lang == PersonalResource:GetLanguage() then return end
    PersonalResourceG = PersonalResourceG or {}
    if lang == GetLocale() then
        PersonalResourceG["LANGUAGE"] = nil
    else
        PersonalResourceG["LANGUAGE"] = lang
    end

    if prset ~= nil then prset:RefreshLanguage() end
    if PersonalResource.WhatsNew then PersonalResource.WhatsNew:RefreshLanguage() end
end

local BARLABELS = {
    HEALTH = "LID_HEALTH",
    POWER = "LID_POWER",
    MANA = "LID_MANA",
    ENERGY = "LID_ALWAYSSHOWDRUIDENERGY",
    RAGE = "LID_ALWAYSSHOWDRUIDRAGE",
    COMBO = "LID_COMBOPOINTS",
    BUFFS = "LID_BUFFS",
    DEBUFFS = "LID_DEBUFFS"
}

function PersonalResource:ToggleSettings()
    if prset == nil then return end
    prset:Toggle()
end

local function GetCollapsed(key)
    if key == nil then return nil end
    if type(PersonalResourceG) ~= "table" then return nil end
    if type(PersonalResourceG["COLLAPSED"]) ~= "table" then return nil end
    return PersonalResourceG["COLLAPSED"][key]
end

local function SetCollapsed(key, collapsed)
    if key == nil then return end
    if type(PersonalResourceG) ~= "table" then return end
    if type(PersonalResourceG["COLLAPSED"]) ~= "table" then PersonalResourceG["COLLAPSED"] = {} end
    if collapsed then
        PersonalResourceG["COLLAPSED"][key] = true
    else
        PersonalResourceG["COLLAPSED"][key] = nil
    end
end

local function AddCategory(key, level, navIcon, navSection)
    prset:AddCategory({
        ["label"] = "LID_" .. key,
        ["key"] = key,
        ["search"] = key,
        ["level"] = level,
        ["navIcon"] = navIcon,
        ["navSection"] = navSection
    })
end

local function AddCheckbox(key, dbkey, default, func, added, tooltip)
    return prset:AddCheckbox({
        ["label"] = "LID_" .. key,
        ["search"] = key,
        ["added"] = added,
        ["tooltip"] = tooltip,
        ["value"] = PersonalResource:GV(PersonalResourceG, dbkey, default),
        ["func"] = function(value)
            PersonalResource:SV(PersonalResourceG, dbkey, value)
            if func then func(value) end
            prset:UpdateDependencies()
        end
    })
end

local function AddSlider(key, dbkey, default, vmin, vmax, step, decimals, func, added)
    return prset:AddSlider({
        ["label"] = "LID_" .. key,
        ["search"] = key,
        ["added"] = added,
        ["value"] = PersonalResource:GV(PersonalResourceG, dbkey, default),
        ["min"] = vmin,
        ["max"] = vmax,
        ["step"] = step,
        ["decimals"] = decimals,
        ["func"] = function(value)
            PersonalResource:SV(PersonalResourceG, dbkey, value)
            if func then func(value) end
        end
    })
end

local hoverCheckboxes = {}
local function UpdateHoverCheckbox(prefix)
    local cb = hoverCheckboxes[prefix]
    if cb == nil then return end
    local enabled = false
    for _, key in ipairs({"HIDEWHENFULLHP", "HIDEWHENFULLPOWER", "HIDEWHENFULLENERGY", "HIDEWHENEMPTYRAGE", "HIDEWHENEMPTYCOMBO"}) do
        if PersonalResource:GV(PersonalResourceG, prefix .. key, false) == true then enabled = true end
    end
    cb:SetEnabled(enabled)
    local p = PersonalResource:GetUIPalette()
    local c = enabled and (p.labelText or p.text) or p.disabled
    cb.Label:SetTextColor(c[1], c[2], c[3], 1)
end

local CLASSPOWERS = {
    ENERGY = {DRUID = true, ROGUE = true, MONK = true},
    RAGE = {DRUID = true, WARRIOR = true},
    COMBO = {DRUID = true, ROGUE = true},
    ONLYSPECIAL = {ROGUE = true, WARRIOR = true}
}

local function ClassHas(kind)
    local _, class = UnitClass("player")
    return CLASSPOWERS[kind][class] == true
end

local function AddVisibilityOptions(prefix)
    local function UpdateHide()
        UpdateHoverCheckbox(prefix)
        PersonalResource:UpdateAll()
    end

    local powerDefault = PersonalResource:GV(PersonalResourceG, prefix .. "HIDEWHENFULLPOWER", false)
    AddCategory(prefix .. "AUTOHIDE", 2)
    AddCheckbox(prefix .. "HIDEWHENFULLHP", prefix .. "HIDEWHENFULLHP", false, UpdateHide)
    if prefix ~= "" or not ClassHas("ONLYSPECIAL") then AddCheckbox(prefix .. "HIDEWHENFULLPOWER", prefix .. "HIDEWHENFULLPOWER", false, UpdateHide) end
    if prefix == "" and ClassHas("ENERGY") then AddCheckbox("HIDEWHENFULLENERGY", "HIDEWHENFULLENERGY", powerDefault, UpdateHide, ADDED) end
    if prefix == "" and ClassHas("RAGE") then AddCheckbox("HIDEWHENEMPTYRAGE", "HIDEWHENEMPTYRAGE", powerDefault, UpdateHide, ADDED) end
    if prefix == "" and ClassHas("COMBO") then AddCheckbox("HIDEWHENEMPTYCOMBO", "HIDEWHENEMPTYCOMBO", false, UpdateHide, "2026-12-11") end
    AddCategory(prefix .. "SHOWANYWAY", 2)
    hoverCheckboxes[prefix] = AddCheckbox(prefix .. "SHOWONHOVER", prefix .. "SHOWONHOVER", false, function() PersonalResource:UpdateAll() end)
    AddCheckbox(prefix .. "SHOWINCOMBAT", prefix .. "SHOWINCOMBAT", false, function() PersonalResource:UpdateAll() end, ADDED)
end

local function AddBarOrder(prefix, category, order)
    local items = {}
    local native = PersonalResource:UsesNativeDisplay()
    for _, key in ipairs(order) do
        local label = BARLABELS[key]
        if prefix == "DRUIDBARSLOT" and key == "POWER" then
            label = "LID_ALTERNATEPOWER"
        elseif prefix == "DRUIDBARSLOT" and key == "MANA" then
            label = "LID_POWER"
        elseif native and prefix == "BARSLOT" then
            if key == "MANA" then label = "LID_ALTERNATEPOWER" end
            if key == "COMBO" then label = "LID_CLASSRESOURCE" end
        end
        items[#items + 1] = {key = key, label = label, checkable = false}
    end
    prset:AddOrderList({
        label = "LID_" .. category,
        search = category,
        items = items,
        func = function(orderedItems)
            for index, item in ipairs(orderedItems) do
                PersonalResource:SV(PersonalResourceG, prefix .. index, item.key)
            end
            PersonalResource:UpdateAll()
        end
    })
end

function PersonalResource:InitSettings()
    PersonalResourceG = PersonalResourceG or {}
    PersonalResource:InitAddonDesign({
        ["getDB"] = function()
            PersonalResourceG = PersonalResourceG or {}
            return PersonalResourceG
        end,
        ["default"] = "modern",
        ["onChange"] = function()
            UpdateHoverCheckbox("")
            UpdateHoverCheckbox("PET")
        end
    })
    local title = format("|T%s:16:16:0:0|t PersonalResource v%s", PersonalResource:GetAddonIcon(), PersonalResource:GetVersion())
    prset = PersonalResource:CreateUIWindow({
        ["name"] = "PersonalResourceSettings",
        ["pTab"] = {"CENTER"},
        ["navigation"] = "pages",
        ["navWidth"] = 192,
        ["design"] = PersonalResource:GetDesign(),
        ["width"] = math.max(PersonalResource:GV(PersonalResourceG, "WINDOWWIDTH", DEFAULT_WIDTH), 600),
        ["height"] = PersonalResource:GV(PersonalResourceG, "WINDOWHEIGHT", DEFAULT_HEIGHT),
        ["minWidth"] = 600,
        ["minHeight"] = 300,
        ["onResize"] = function(width, height)
            PersonalResource:SV(PersonalResourceG, "WINDOWWIDTH", width)
            PersonalResource:SV(PersonalResourceG, "WINDOWHEIGHT", height)
        end,
        ["getCollapsed"] = function(key) return GetCollapsed(key) end,
        ["setCollapsed"] = function(key, collapsed) SetCollapsed(key, collapsed) end,
        ["title"] = title
    })

    PersonalResourceG["WHATSNEW"] = PersonalResourceG["WHATSNEW"] or {}
    PersonalResource.WhatsNew = PersonalResource:CreateUIWhatsNew({
        ["name"] = "PersonalResourceWhatsNew",
        ["title"] = title,
        ["db"] = PersonalResourceG["WHATSNEW"],
        ["since"] = ADDED,
        ["getSettings"] = function() return prset end
    })

    prset:SuspendLayout()
    prset:AddSearch()
    prset:AddDiscordFooter("https://discord.gg/HCZnVS769k")
    AddCategory("BARS", 1, "Interface\\Icons\\Spell_Holy_PowerWordShield", "LID_NAV_BARS")
    if not PersonalResource:UsesNativeDisplay() then
        AddCheckbox("LOCKED", "LOCKED", false, function() PersonalResource:UpdateAll() end)
    end
    AddSlider("WIDTH", "BARWIDTH", 200, 40, 400, 1, 0, function() PersonalResource:UpdateAll() end)
    AddSlider("HEIGHT", "BARHEIGHT", 19, 4, 64, 1, 0, function() PersonalResource:UpdateAll() end)
    AddSlider("SPACING", "BARSPACING", 0, 0, 32, 1, 0, function() PersonalResource:UpdateAll() end)
    AddVisibilityOptions("")
    if PersonalResource:IsDruid() then
        AddCategory("DRUID", 2)
        local function UpdateDruidBars()
            PersonalResource:UpdateDruidPowerVisibility()
            PersonalResource:UpdateAll()
        end
        AddCheckbox("ALWAYSSHOWDRUIDENERGY", "ALWAYSSHOWDRUIDENERGY", PersonalResource:AlwaysShowDruidResource("ENERGY"), UpdateDruidBars)
        AddCheckbox("ALWAYSSHOWDRUIDRAGE", "ALWAYSSHOWDRUIDRAGE", PersonalResource:AlwaysShowDruidResource("RAGE"), UpdateDruidBars)
    end
    AddCategory("COMBOPOINTS", 2)
    local comboCB = AddCheckbox("SHOWCOMBOPOINTS", "SHOWCOMBOPOINTS", true, function() PersonalResource:UpdateAll() end)
    if PersonalResource:IsDruid() then
        AddCheckbox("ALWAYSSHOWDRUIDCOMBO", "ALWAYSSHOWDRUIDCOMBO", false, function()
            PersonalResource:UpdateDruidPowerVisibility()
            PersonalResource:UpdateAll()
        end)
    end
    local comboSize = AddSlider("COMBOSIZE", "COMBOPOINTSIZE", 20, 6, 48, 1, 0, function() PersonalResource:UpdateAll() end)
    local comboSpacing = AddSlider("COMBOSPACING", "COMBOPOINTSPACING", 4, 0, 32, 1, 0, function() PersonalResource:UpdateAll() end)
    for _, dep in ipairs({comboSize, comboSpacing}) do
        prset:AddRequirement(dep, comboCB)
        prset:AddDependency(dep, function() return PersonalResource:GV(PersonalResourceG, "SHOWCOMBOPOINTS", true) == true or (PersonalResource:IsDruid() and PersonalResource:GV(PersonalResourceG, "ALWAYSSHOWDRUIDCOMBO", false) == true) end)
    end
    AddCategory("BARORDER", 2)
    AddBarOrder(PersonalResource:GetBarOrderPrefix(), "BARORDER", PersonalResource:GetBarOrder())
    AddCategory("AURAS", 1, "Interface\\Icons\\Spell_Holy_MagicalSentry", "LID_NAV_DISPLAY")
    local buffsCB = AddCheckbox("SHOWBUFFS", "SHOWBUFFS", false, function() PersonalResource:UpdateAll() end, "2026-12-13")
    local buffsOnlyPlayer = AddCheckbox("BUFFSONLYPLAYER", "BUFFSONLYPLAYER", false, function() PersonalResource:UpdateAuras() end, "2026-12-13", "LID_BUFFSONLYPLAYERTOOLTIP")
    prset:AddRequirement(buffsOnlyPlayer, buffsCB)
    prset:AddDependency(buffsOnlyPlayer, function() return PersonalResource:GV(PersonalResourceG, "SHOWBUFFS", false) == true end)
    AddCheckbox("SHOWDEBUFFS", "SHOWDEBUFFS", false, function() PersonalResource:UpdateAll() end, "2026-12-13")
    AddSlider("AURASIZE", "AURASIZE", 22, 12, 48, 1, 0, function() PersonalResource:UpdateAll() end, "2026-12-13")
    AddSlider("AURASPACING", "AURASPACING", 2, 0, 16, 1, 0, function() PersonalResource:UpdateAll() end, "2026-12-13")
    AddSlider("AURAMAXICONS", "AURAMAXICONS", 12, 1, 32, 1, 0, function() PersonalResource:UpdateAll() end, "2026-12-13")
    AddCheckbox("AURASHOWTIMERS", "AURASHOWTIMERS", true, function() PersonalResource:UpdateAuras() end, "2026-12-13", "LID_AURASHOWTIMERSTOOLTIP")
    AddCheckbox("AURASHOWSWIPE", "AURASHOWSWIPE", true, function() PersonalResource:UpdateAuras() end, "2026-12-13", "LID_AURASHOWSWIPETOOLTIP")
    AddCheckbox("AURASHOWTOOLTIP", "AURASHOWTOOLTIP", false, function() PersonalResource:UpdateAuras() end, "2026-12-13", "LID_AURASHOWTOOLTIPTOOLTIP")
    AddCategory("TEXT", 1, "Interface\\Icons\\INV_Scroll_03", "LID_NAV_DISPLAY")
    AddCategory("HEALTH", 2)
    AddCheckbox("SHOWHEALTHVALUE", "SHOWHEALTHVALUE", true, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWMAXHEALTHVALUE", "SHOWMAXHEALTHVALUE", false, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWHEALTHPERCENTAGE", "SHOWHEALTHPERCENTAGE", true, function() PersonalResource:UpdateAll() end)
    AddCategory("POWER", 2)
    AddCheckbox("SHOWPOWERVALUE", "SHOWPOWERVALUE", true, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWMAXPOWERVALUE", "SHOWMAXPOWERVALUE", false, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWPOWERPERCENTAGE", "SHOWPOWERPERCENTAGE", true, function() PersonalResource:UpdateAll() end)
    AddCategory("COLORS", 1, "Interface\\Icons\\INV_Misc_Gem_Variety_01", "LID_NAV_APPEARANCE")
    AddCheckbox("USECLASSCOLOR", "USECLASSCOLOR", true, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SMARTWARNINGCOLORS", "SMARTWARNINGCOLORS", false, function() PersonalResource:UpdateAll() end, nil, "LID_SMARTWARNINGCOLORSTOOLTIP")
    AddCategory("PET", 1, "Interface\\Icons\\Ability_Hunter_BeastCall", "LID_NAV_FRAMES")
    if PersonalResource:UsesNativeDisplay() then
        AddCheckbox("LOCKED", "LOCKED", false, function() PersonalResource:UpdateAll() end)
    end
    local petCB = AddCheckbox("SHOWPETFRAME", "SHOWPETFRAME", true, function() PersonalResource:UpdateAll() end)
    local petWidth = AddSlider("PETWIDTH", "PETBARWIDTH", 150, 40, 400, 1, 0, function() PersonalResource:UpdateAll() end)
    local petHeight = AddSlider("PETHEIGHT", "PETBARHEIGHT", 14, 4, 64, 1, 0, function() PersonalResource:UpdateAll() end)
    local petSpacing = AddSlider("PETSPACING", "PETBARSPACING", 0, 0, 32, 1, 0, function() PersonalResource:UpdateAll() end)
    for _, dep in ipairs({petWidth, petHeight, petSpacing}) do
        prset:AddRequirement(dep, petCB)
        prset:AddDependency(dep, function() return PersonalResource:GV(PersonalResourceG, "SHOWPETFRAME", true) == true end)
    end
    AddVisibilityOptions("PET")
    AddCategory("PETBARORDER", 2)
    AddBarOrder("PETBARSLOT", "PETBARORDER", PersonalResource:GetPetBarOrder())
    AddCategory("PETTEXT", 1, "Interface\\Icons\\INV_Misc_Note_01", "LID_NAV_FRAMES")
    AddCategory("PETHEALTH", 2)
    AddCheckbox("SHOWPETHEALTHVALUE", "SHOWPETHEALTHVALUE", true, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWPETMAXHEALTHVALUE", "SHOWPETMAXHEALTHVALUE", false, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWPETHEALTHPERCENTAGE", "SHOWPETHEALTHPERCENTAGE", true, function() PersonalResource:UpdateAll() end)
    AddCategory("PETPOWER", 2)
    AddCheckbox("SHOWPETPOWERVALUE", "SHOWPETPOWERVALUE", true, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWPETMAXPOWERVALUE", "SHOWPETMAXPOWERVALUE", false, function() PersonalResource:UpdateAll() end)
    AddCheckbox("SHOWPETPOWERPERCENTAGE", "SHOWPETPOWERPERCENTAGE", true, function() PersonalResource:UpdateAll() end)
    AddCategory("GENERAL", 1, "Interface\\Icons\\Trade_Engineering", "LID_NAV_ADDON")
    prset:AddAddonGeneralSettings({
        ["getDB"] = function()
            PersonalResourceG = PersonalResourceG or {}
            return PersonalResourceG
        end,
        ["designAdded"] = UI_ADDED,
        ["mmBtnName"] = "PersonalResource",
        ["mmBtnKey"] = "MMBTN",
        ["compAdded"] = UI_ADDED,
        ["whatsNew"] = PersonalResource.WhatsNew,
        ["whatsNewAdded"] = ADDED
    })
    prset:UpdateDependencies()
    prset:ResumeLayout()
    C_Timer.After(3, function()
        if not InCombatLockdown() and PersonalResource.WhatsNew then PersonalResource.WhatsNew:ShowIfNew() end
    end)
    UpdateHoverCheckbox("")
    UpdateHoverCheckbox("PET")
    PersonalResource:CreateMinimapButton({
        ["name"] = "PersonalResource",
        ["icon"] = PersonalResource:GetAddonIcon(),
        ["dbtab"] = PersonalResourceG,
        ["vTT"] = {{format("|T%s:16:16:0:0|t PersonalResource", PersonalResource:GetAddonIcon()),"v" .. PersonalResource:GetVersion()}, {PersonalResource:Trans("LID_LEFTCLICK"), PersonalResource:Trans("LID_OPENSETTINGS")}, {PersonalResource:Trans("LID_RIGHTCLICK"), PersonalResource:Trans("LID_OPENSETTINGS")}, {PersonalResource:Trans("LID_SHIFTRIGHTCLICK"), PersonalResource:Trans("LID_HIDEMINIMAPBUTTON")}},
        ["funcL"] = function() PersonalResource:ToggleSettings() end,
        ["funcR"] = function() PersonalResource:ToggleSettings() end,
        ["funcSR"] = function()
            PersonalResource:SV(PersonalResourceG, "MMBTN", false)
            PersonalResource:MSG("Minimap Button is now hidden.")
            PersonalResource:HideMMBtn("PersonalResource")
        end,
        ["dbkey"] = "MMBTN",
        ["addoncompEnabled"] = PersonalResourceG["ADDONCOMPARTMENT"] ~= false
    })

    PersonalResource:AddSlash("pr", PersonalResource.ToggleSettings)
    PersonalResource:AddSlash("PersonalResource", PersonalResource.ToggleSettings)
end
