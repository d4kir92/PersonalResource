local _, PersonalResource = ...
local MAX_AURA_LIMIT = 32
local DEFAULT_AURA_SIZE = 22
local DEFAULT_AURA_SPACING = 2
local DEFAULT_AURA_MAX = 12
local AURA_KINDS = {"BUFFS", "DEBUFFS"}
local containers = {}
local buttons = {BUFFS = {}, DEBUFFS = {}}
local containerMeta = {}
local buttonTooltipData = {}
local auraScratch = {}
local dispelColorCurve = nil
local auraEventFrame = CreateFrame("Frame")
local auraLayoutPending = false
local function GetCfg(key, default)
    PersonalResourceG = PersonalResourceG or {}
    return PersonalResource:GV(PersonalResourceG, key, default)
end

local function CanModifyFrame(target)
    if not target then return false end
    if InCombatLockdown and InCombatLockdown() and target.IsProtected and target:IsProtected() then return false end
    return true
end

local function SetRegionVisible(target, shown)
    if not target then return end
    if CanModifyFrame(target) then
        target:SetShown(shown)
        target:SetAlpha(1)
    else
        target:SetAlpha(shown and 1 or 0)
    end
end

local function GetAuraFilter(kind)
    if kind == "DEBUFFS" then return "HARMFUL" end
    if GetCfg("BUFFSONLYPLAYER", false) then return "HELPFUL|PLAYER" end
    return "HELPFUL"
end

local function GetAuraSettings()
    local size = GetCfg("AURASIZE", DEFAULT_AURA_SIZE)
    if type(size) ~= "number" or size < 12 then size = DEFAULT_AURA_SIZE end
    local spacing = GetCfg("AURASPACING", DEFAULT_AURA_SPACING)
    if type(spacing) ~= "number" or spacing < 0 then spacing = DEFAULT_AURA_SPACING end
    local maxIcons = GetCfg("AURAMAXICONS", DEFAULT_AURA_MAX)
    if type(maxIcons) ~= "number" or maxIcons < 1 then maxIcons = DEFAULT_AURA_MAX end
    if maxIcons > MAX_AURA_LIMIT then maxIcons = MAX_AURA_LIMIT end
    return size, spacing, maxIcons
end

local function GetDispelColorCurve()
    if dispelColorCurve ~= nil then return dispelColorCurve or nil end
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step and CreateColor) then
        dispelColorCurve = false
        return nil
    end
    local curve = C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    local colors = DebuffTypeColor or {}
    local function AddDispelPoint(index, name, dr, dg, db)
        local c = colors[name]
        if c then
            curve:AddPoint(index, CreateColor(c.r, c.g, c.b, 1))
        else
            curve:AddPoint(index, CreateColor(dr, dg, db, 1))
        end
    end
    local enumTypes = Enum.AuraDispelType
    AddDispelPoint(enumTypes and enumTypes.None or 0, "none", 0.8, 0, 0)
    AddDispelPoint(enumTypes and enumTypes.Magic or 1, "Magic", 0.2, 0.6, 1)
    AddDispelPoint(enumTypes and enumTypes.Curse or 2, "Curse", 0.6, 0, 1)
    AddDispelPoint(enumTypes and enumTypes.Disease or 3, "Disease", 0.6, 0.4, 0)
    AddDispelPoint(enumTypes and enumTypes.Poison or 4, "Poison", 0, 0.6, 0)
    AddDispelPoint(enumTypes and enumTypes.Enrage or 9, "Enrage", 1, 0.4, 0)
    AddDispelPoint(enumTypes and enumTypes.Bleed or 11, "Bleed", 0.8, 0, 0)
    dispelColorCurve = curve
    return curve
end

local function SetBorderColor(button, r, g, b, a)
    local edges = button.borderEdges
    for i = 1, #edges do
        edges[i]:SetColorTexture(r, g, b, a or 1)
    end
end

local function ApplyDebuffBorderColor(button, aura)
    if PersonalResource:CanAccessValue(aura.dispelName) then
        local color = DebuffTypeColor and (DebuffTypeColor[aura.dispelName or "none"] or DebuffTypeColor["none"])
        if color then
            SetBorderColor(button, color.r, color.g, color.b, 1)
            return
        end
    elseif aura.auraInstanceID ~= nil and C_UnitAuras and C_UnitAuras.GetAuraDispelTypeColor then
        local curve = GetDispelColorCurve()
        if curve then
            local ok, color = pcall(C_UnitAuras.GetAuraDispelTypeColor, "player", aura.auraInstanceID, curve)
            if ok and color and color.GetRGBA then
                local r, g, b, a = color:GetRGBA()
                SetBorderColor(button, r, g, b, a or 1)
                return
            end
        end
    end
    SetBorderColor(button, 0.8, 0, 0, 1)
end

local function GetCooldownFontString(cooldown)
    if not cooldown or not cooldown.GetRegions then return nil end
    local regions = {cooldown:GetRegions()}
    for i = 1, #regions do
        local region = regions[i]
        if region and region.GetObjectType and region:GetObjectType() == "FontString" then return region end
    end
    return nil
end

local function OnAuraEnter(self)
    if not GetCfg("AURASHOWTOOLTIP", false) then return end
    local info = buttonTooltipData[self]
    if not info or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if info.instanceID ~= nil then
        if info.isDebuff and GameTooltip.SetUnitDebuffByAuraInstanceID then
            pcall(GameTooltip.SetUnitDebuffByAuraInstanceID, GameTooltip, "player", info.instanceID)
        elseif not info.isDebuff and GameTooltip.SetUnitBuffByAuraInstanceID then
            pcall(GameTooltip.SetUnitBuffByAuraInstanceID, GameTooltip, "player", info.instanceID)
        elseif GameTooltip.SetUnitAuraByAuraInstanceID then
            pcall(GameTooltip.SetUnitAuraByAuraInstanceID, GameTooltip, "player", info.instanceID)
        end
    elseif info.index ~= nil and GameTooltip.SetUnitAura then
        pcall(GameTooltip.SetUnitAura, GameTooltip, "player", info.index, info.filter)
    end
    GameTooltip:Show()
end

local function OnAuraLeave()
    if GameTooltip then GameTooltip:Hide() end
end

local function CreateAuraButton(parent)
    local button = CreateFrame("Frame", nil, parent)
    button:SetSize(DEFAULT_AURA_SIZE, DEFAULT_AURA_SIZE)
    button:EnableMouse(false)
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(button)
    bg:SetColorTexture(0, 0, 0, 0.85)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon)
    if cooldown.SetReverse then cooldown:SetReverse(true) end
    if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
    if cooldown.SetDrawBling then cooldown:SetDrawBling(false) end
    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(cooldown:GetFrameLevel() + 2)
    overlay:EnableMouse(false)
    local borderTop = overlay:CreateTexture(nil, "OVERLAY")
    borderTop:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    borderTop:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
    borderTop:SetHeight(1)
    local borderBottom = overlay:CreateTexture(nil, "OVERLAY")
    borderBottom:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    borderBottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    borderBottom:SetHeight(1)
    local borderLeft = overlay:CreateTexture(nil, "OVERLAY")
    borderLeft:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -1)
    borderLeft:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 1)
    borderLeft:SetWidth(1)
    local borderRight = overlay:CreateTexture(nil, "OVERLAY")
    borderRight:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, -1)
    borderRight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 1)
    borderRight:SetWidth(1)
    local count = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    count:SetJustifyH("RIGHT")
    button.icon = icon
    button.cooldown = cooldown
    button.cooldownText = GetCooldownFontString(cooldown)
    button.count = count
    button.borderEdges = {borderTop, borderBottom, borderLeft, borderRight}
    button:SetScript("OnEnter", OnAuraEnter)
    button:SetScript("OnLeave", OnAuraLeave)
    button:Hide()
    return button
end

local function ApplyButtonFontSize(button, size)
    local countFont = button.count and button.count:GetFont()
    if countFont then button.count:SetFont(countFont, math.max(8, math.floor(size * 0.42)), "OUTLINE") end
    if button.cooldownText then
        local cdFont = button.cooldownText:GetFont()
        if cdFont then button.cooldownText:SetFont(cdFont, math.max(8, math.floor(size * 0.48)), "OUTLINE") end
    end
end

local function CollectAuras(filter, maxIcons)
    local count = 0
    if C_UnitAuras and C_UnitAuras.GetUnitAuras then
        local ok, list = pcall(C_UnitAuras.GetUnitAuras, "player", filter, maxIcons)
        if ok and type(list) == "table" then
            local limit = math.min(#list, maxIcons)
            for i = 1, limit do
                local aura = list[i]
                if aura then
                    count = count + 1
                    auraScratch[count] = aura
                end
            end
            for i = count + 1, #auraScratch do
                auraScratch[i] = nil
            end
            return auraScratch, count
        end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraSlots and C_UnitAuras.GetAuraDataBySlot then
        local ok, slots = pcall(function() return {C_UnitAuras.GetAuraSlots("player", filter, maxIcons)} end)
        if ok and type(slots) == "table" then
            for i = 2, #slots do
                local aura = C_UnitAuras.GetAuraDataBySlot("player", slots[i])
                if aura then
                    count = count + 1
                    auraScratch[count] = aura
                    if count >= maxIcons then break end
                end
            end
            for i = count + 1, #auraScratch do
                auraScratch[i] = nil
            end
            return auraScratch, count
        end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, maxIcons do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, filter)
            if not ok or not aura then break end
            count = count + 1
            auraScratch[count] = aura
        end
    elseif UnitAura then
        for i = 1, maxIcons do
            local name, icon, applications, dispelName, duration, expirationTime = UnitAura("player", i, filter)
            if not name then break end
            count = count + 1
            auraScratch[count] = {
                icon = icon,
                applications = applications,
                dispelName = dispelName,
                duration = duration,
                expirationTime = expirationTime,
                index = i
            }
        end
    end
    for i = count + 1, #auraScratch do
        auraScratch[i] = nil
    end
    return auraScratch, count
end

local function ApplyAuraCooldown(cd, aura, showTimers, showSwipe)
    if cd.SetDrawSwipe then cd:SetDrawSwipe(showSwipe) end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(not showTimers) end
    if not (showSwipe or showTimers) then
        if cd.Clear then cd:Clear() end
        cd:SetAlpha(1)
        cd:Hide()
        return
    end
    local instanceID = aura.auraInstanceID
    if instanceID ~= nil and C_UnitAuras and C_UnitAuras.GetAuraDuration and cd.SetCooldownFromDurationObject then
        local okDur, durObj = pcall(C_UnitAuras.GetAuraDuration, "player", instanceID)
        if okDur and durObj ~= nil then
            cd:SetCooldownFromDurationObject(durObj)
            cd:Show()
            if not C_UnitAuras.DoesAuraHaveExpirationTime then
                cd:SetAlpha(1)
                return
            end
            local okExp, hasExp = pcall(C_UnitAuras.DoesAuraHaveExpirationTime, "player", instanceID)
            if not okExp then
                cd:SetAlpha(1)
            elseif cd.SetAlphaFromBoolean then
                cd:SetAlphaFromBoolean(hasExp, 1, 0)
            elseif PersonalResource:CanAccessValue(hasExp) and not hasExp then
                if cd.Clear then cd:Clear() end
                cd:SetAlpha(1)
                cd:Hide()
            else
                cd:SetAlpha(1)
            end
            return
        end
    end
    cd:SetAlpha(1)
    local dur = aura.duration
    local exp = aura.expirationTime
    if PersonalResource:CanAccessValues(dur, exp) and dur and dur > 0 and exp and exp > 0 then
        cd:SetCooldown(exp - dur, dur)
        cd:Show()
    else
        if cd.Clear then cd:Clear() end
        cd:Hide()
    end
end

local function ApplyAuraToButton(button, aura, isDebuff, showTimers, showSwipe, showTooltip, filter, index)
    button.icon:SetTexture(aura.icon)
    if isDebuff then
        ApplyDebuffBorderColor(button, aura)
    else
        SetBorderColor(button, 0.15, 0.15, 0.15, 0.9)
    end
    ApplyAuraCooldown(button.cooldown, aura, showTimers, showSwipe)
    local instanceID = aura.auraInstanceID
    if instanceID ~= nil and C_UnitAuras and C_UnitAuras.GetAuraApplicationDisplayCount then
        local okCount, text = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, "player", instanceID, 2)
        if okCount and text ~= nil then
            button.count:SetText(text)
        else
            button.count:SetText("")
        end
    elseif PersonalResource:CanAccessValue(aura.applications) and aura.applications and aura.applications > 1 then
        button.count:SetFormattedText("%d", aura.applications)
    else
        button.count:SetText("")
    end
    if showTooltip then
        local info = buttonTooltipData[button]
        if not info then
            info = {}
            buttonTooltipData[button] = info
        end
        info.instanceID = instanceID
        info.index = aura.index or index
        info.filter = filter
        info.isDebuff = isDebuff
        if CanModifyFrame(button) then button:EnableMouse(true) end
    else
        buttonTooltipData[button] = nil
        if CanModifyFrame(button) then button:EnableMouse(false) end
    end
    SetRegionVisible(button, true)
end

local function HideAuraButton(button)
    buttonTooltipData[button] = nil
    if CanModifyFrame(button) then button:EnableMouse(false) end
    if button.cooldown then
        if button.cooldown.Clear then button.cooldown:Clear() end
        button.cooldown:Hide()
    end
    button.count:SetText("")
    SetRegionVisible(button, false)
end

function PersonalResource:IsAuraEnabled(kind)
    if kind == "BUFFS" then return GetCfg("SHOWBUFFS", false) == true end
    if kind == "DEBUFFS" then return GetCfg("SHOWDEBUFFS", false) == true end
    return false
end

function PersonalResource:HasAnyAuraEnabled()
    return PersonalResource:IsAuraEnabled("BUFFS") or PersonalResource:IsAuraEnabled("DEBUFFS")
end

local function SyncAuraEvents()
    if PersonalResource:HasAnyAuraEnabled() then
        PersonalResource:RegisterEvent(auraEventFrame, "UNIT_AURA", "player")
        auraEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        auraEventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        auraEventFrame:UnregisterAllEvents()
        if auraLayoutPending then auraEventFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
    end
end

function PersonalResource:GetAuraFrame(kind, parent)
    if not PersonalResource:IsAuraEnabled(kind) then
        local existing = containers[kind]
        if existing and CanModifyFrame(existing) then existing:Hide() end
        return nil
    end
    local container = containers[kind]
    if not container then
        if not parent then return nil end
        local name = kind == "BUFFS" and "PersonalResourceBuffsFrame" or "PersonalResourceDebuffsFrame"
        container = CreateFrame("Frame", name, parent)
        container:EnableMouse(false)
        containers[kind] = container
        containerMeta[kind] = {}
    end
    return container
end

function PersonalResource:LayoutAuraContainer(kind, parent, width, growDir)
    local container = PersonalResource:GetAuraFrame(kind, parent)
    if not container then return 0 end
    local size, spacing, maxIcons = GetAuraSettings()
    if not CanModifyFrame(container) then
        auraLayoutPending = true
        return size
    end
    local perRow = math.max(1, math.floor((width + spacing) / (size + spacing)))
    container:SetSize(width, size)
    container:Show()
    local pool = buttons[kind]
    for i = 1, maxIcons do
        local button = pool[i]
        if not button then
            button = CreateAuraButton(container)
            pool[i] = button
        end
        if CanModifyFrame(button) then
            button:SetSize(size, size)
            local col = (i - 1) % perRow
            local row = math.floor((i - 1) / perRow)
            local x = col * (size + spacing)
            local y = row * (size + spacing)
            button:ClearAllPoints()
            if growDir == "UP" then
                button:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", x, y)
            else
                button:SetPoint("TOPLEFT", container, "TOPLEFT", x, -y)
            end
        end
        ApplyButtonFontSize(button, size)
    end
    for i = maxIcons + 1, #pool do
        HideAuraButton(pool[i])
    end
    local meta = containerMeta[kind]
    meta.width = width
    meta.size = size
    meta.spacing = spacing
    meta.maxIcons = maxIcons
    meta.growDir = growDir
    return size
end

function PersonalResource:UpdateAuraKind(kind)
    local container = containers[kind]
    if not PersonalResource:IsAuraEnabled(kind) then
        if container then
            local pool = buttons[kind]
            for i = 1, #pool do
                HideAuraButton(pool[i])
            end
            SetRegionVisible(container, false)
        end
        return
    end
    if not container then return end
    local _, _, maxIcons = GetAuraSettings()
    local showTimers = GetCfg("AURASHOWTIMERS", true)
    local showSwipe = GetCfg("AURASHOWSWIPE", true)
    local showTooltip = GetCfg("AURASHOWTOOLTIP", false)
    local filter = GetAuraFilter(kind)
    local isDebuff = kind == "DEBUFFS"
    local list, count = CollectAuras(filter, maxIcons)
    local pool = buttons[kind]
    for i = 1, maxIcons do
        local button = pool[i]
        if not button and CanModifyFrame(container) then
            button = CreateAuraButton(container)
            pool[i] = button
        end
        if button then
            local aura = i <= count and list[i] or nil
            if aura then
                ApplyAuraToButton(button, aura, isDebuff, showTimers, showSwipe, showTooltip, filter, i)
            else
                HideAuraButton(button)
            end
        end
    end
    for i = maxIcons + 1, #pool do
        HideAuraButton(pool[i])
    end
end

function PersonalResource:UpdateAuras()
    SyncAuraEvents()
    for i = 1, #AURA_KINDS do
        PersonalResource:UpdateAuraKind(AURA_KINDS[i])
    end
end

auraEventFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if auraLayoutPending then
            auraLayoutPending = false
            PersonalResource:UpdateFrames()
        end
        PersonalResource:UpdateAuras()
        return
    end
    PersonalResource:UpdateAuras()
end)
