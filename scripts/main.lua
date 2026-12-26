local name, _GatherLite = ...;

local GFrame = LibStub("GatherLiteFrame");
local HBD = LibStub("HereBeDragons-2.0");

local minimapIcon = LibStub("LibDataBroker-1.1"):NewDataObject("GatherLiteMinimapIcon", {
    type = "data source",
    text = "Gatherlite",
    icon = "Interface\\Icons\\inv_misc_spyglass_02",

    OnClick = function(_, button)
        if button == "LeftButton" then
            -- Button drawers can hide the launcher before the menu receives the click.
            GatherLite:OpenTrackingMenu(UIParent, "minimap")
        elseif button == "RightButton" then
            if not GatherLite:IsGamepadUI() then Menu.GetManager():CloseMenus() end
            GatherLite:ShowSettings()
        end
    end,

    OnTooltipShow = function(tooltip)
        tooltip:SetText(_GatherLite.name .. " |cFF00FF00" .. _GatherLite.version .. "|r");
        tooltip:AddDoubleLine(GatherLite:Colorize(GatherLite:translate('mining'), "white"), GatherLite:tablelength(GatherLite.db.global.nodes.mining));
        tooltip:AddDoubleLine(GatherLite:Colorize(GatherLite:translate('herbalism'), "white"), GatherLite:tablelength(GatherLite.db.global.nodes.herbalism));

        if GatherLite.db.global.debug.enabled then
            tooltip:AddLine(" ");
            tooltip:AddLine("             -- Debugging --             ");
            tooltip:AddDoubleLine(GatherLite:Colorize("Used frames", "white"), GatherLite:tablelength(GFrame.usedFrames));
            tooltip:AddDoubleLine(GatherLite:Colorize("Unused frames", "white"), GatherLite:tablelength(GFrame.unusedFrames));
            tooltip:AddDoubleLine(GatherLite:Colorize("All frames", "white"), GatherLite:tablelength(GFrame.allFrames));

            local worldX, worldY, instanceID = HBD:GetPlayerWorldPosition()
            local zoneX, zoneY, mapID = HBD:GetPlayerZonePosition()
            local range = GatherLite.db.profile.minimap.range
            local types = { "mining", "herbalism", "containers", "fishing" }
            local totalInRange = 0

            if worldX and worldY and instanceID and zoneX and zoneY and mapID then
                for i = 1, #types do
                    local type = types[i]
                    local nodes = GatherLite:GetNearbyNodes(type, mapID, instanceID, zoneX, zoneY, range)
                    local count = 0
                    for j = 1, #nodes do
                        local node = nodes[j]
                        if node.instance == instanceID and GatherLite:IsNodeVisible("minimap", node) then
                            if not node.worldX or not node.worldY then
                                GatherLite:EnsureNodeWorld(node)
                            end
                            local _, distance = HBD:GetWorldVector(instanceID, worldX, worldY, node.worldX, node.worldY)
                            if distance and distance < range then
                                count = count + 1
                            end
                        end
                    end
                    totalInRange = totalInRange + count
                    tooltip:AddDoubleLine(GatherLite:Colorize("In range " .. type, "white"), count)
                end
                tooltip:AddDoubleLine(GatherLite:Colorize("In range total", "white"), totalInRange)
            else
                tooltip:AddDoubleLine(GatherLite:Colorize("In range total", "white"), "n/a")
            end

            local stats = GatherLite:GetNodeIndexStats()
            for i = 1, #types do
                local type = types[i]
                local stat = stats[type]
                if stat then
                    tooltip:AddLine(" ");
                    tooltip:AddLine(GatherLite:Colorize("Index " .. type, "white"))
                    tooltip:AddDoubleLine("Nodes", stat.nodes)
                    tooltip:AddDoubleLine("Map buckets", stat.byMap)
                    tooltip:AddDoubleLine("Cell buckets", stat.byCell)
                    tooltip:AddDoubleLine("Map/instance", stat.byMapInstance)
                    tooltip:AddDoubleLine("Instance buckets", stat.instanceBuckets)
                    tooltip:AddDoubleLine("Cache maps", stat.cacheMaps)
                    tooltip:AddDoubleLine("Cache instances", stat.cacheInstances)
                end
            end

            local debug = GatherLite.minimapDebug
            if debug then
                local now = GetTime()
                tooltip:AddLine(" ");
                tooltip:AddLine(GatherLite:Colorize("Minimap timing", "white"))
                if debug.lastForceUpdate and debug.lastForceUpdate > 0 then
                    tooltip:AddDoubleLine("Last force", string.format("%.1fs", now - debug.lastForceUpdate))
                end
                if debug.lastNodesUpdate and debug.lastNodesUpdate > 0 then
                    tooltip:AddDoubleLine("Last nodes", string.format("%.1fs", now - debug.lastNodesUpdate))
                end
                if debug.lastIconsUpdate and debug.lastIconsUpdate > 0 then
                    tooltip:AddDoubleLine("Last icons", string.format("%.1fs", now - debug.lastIconsUpdate))
                end
                tooltip:AddDoubleLine("Nodes tick", string.format("%.2fs", debug.lastNodesTick or 0))
                tooltip:AddDoubleLine("Icons tick", string.format("%.2fs", debug.lastIconsTick or 0))
            end
        end

        tooltip:AddLine(" ");
        tooltip:AddLine(GatherLite:Colorize(GatherLite:translate("settings.minimap.left_click"), 'gray') .. ": " .. GatherLite:translate("settings.minimap.left_click_text"));
        tooltip:AddLine(GatherLite:Colorize(GatherLite:translate("settings.minimap.right_click"), 'gray') .. ": " .. GatherLite:translate("settings.minimap.right_click_text"));
    end,
});

local showLauncherTooltip = minimapIcon.OnTooltipShow

local function RefreshLauncherTooltip()
    if GatherLite.db.profile.minimap.tooltips == false then
        minimapIcon.OnTooltipShow = nil
        local tooltip = GatherLite.minimap.tooltip
        local button = GatherLite.minimap:GetMinimapButton("GatherLiteMinimapIcon")
        if tooltip and button and tooltip:IsOwned(button) then tooltip:Hide() end
    else
        minimapIcon.OnTooltipShow = showLauncherTooltip
    end
end

function GatherLite:GatherSlash(input)
    input = type(input) == "string" and string.trim(input, " ") or ""
    if input == "" then
        GatherLite:ShowSettings()
        return
    end

    if input == "mapdebug" then
        local map, openMap = WorldMapFrame, _GatherLite.OpenMap
        local stitched = openMap and openMap:IsStitched()
        local zoom = stitched and select(3, OpenMapAPI.GetView())
        local geometry = stitched and openMap:GetGeometry()
        local worldPins = 0
        for _, frame in pairs(GFrame.usedFrames) do
            if frame.type == "worldmap" and frame:IsVisible() then worldPins = worldPins + 1 end
        end
        local layer = stitched and openMap.layer
        GatherLite:print(("Map %s | combat %s | visible %s | stitched %s | combat canvas %s | zoom %s / %s | native pins %d | stitched pins %d | layer %s"):format(
            tostring(map:GetMapID()), tostring(not not InCombatLockdown()), tostring(map:IsVisible()),
            tostring(not not stitched), tostring(not not (geometry and geometry.combatView)),
            type(zoom) == "number" and ("%.2f"):format(zoom) or "-",
            stitched and tostring(openMap:GetMinPinZoom()) or "-", worldPins,
            stitched and GatherLite:tablelength(openMap.pins) or 0,
            layer and (layer:IsVisible() and ("level %d, alpha %.2f"):format(layer:GetFrameLevel(), layer:GetEffectiveAlpha())
                or "hidden") or "-"))
    elseif input == "debugging" then
        local debug = GatherLite.db and GatherLite.db.global and GatherLite.db.global.debug
        if not debug then return end
        debug.enabled = not debug.enabled
        GatherLite:print("debugging", GatherLite:Colorize(debug.enabled and "enabled" or "disabled", debug.enabled and "green" or "red"))
    end
end

local function mergeMissingSettings(target, source)
    for key, value in pairs(source) do
        if type(value) == "table" then
            if target[key] == nil then target[key] = {} end
            if type(target[key]) == "table" then mergeMissingSettings(target[key], value) end
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

local function migrateCharacterSettings(storage, currentKey, legacyKey)
    if not storage or not legacyKey or legacyKey == currentKey then return nil end
    local characters = storage.char
    local legacy = characters and characters[legacyKey]
    if legacy then
        if characters[currentKey] then
            mergeMissingSettings(characters[currentKey], legacy)
        else
            characters[currentKey] = legacy
        end
        characters[legacyKey] = nil
    end
    local profiles = storage.profileKeys
    local legacyProfile = profiles and profiles[legacyKey]
    if legacyProfile then
        profiles[currentKey] = legacyProfile
        profiles[legacyKey] = nil
    end
    return legacyProfile
end

_GatherLite.MigrateCharacterSettings = migrateCharacterSettings

local trackingKeys = { "ignore", "tracking", "professionTrackingInitialized", "professionTrackingManual" }
local displayGroups = { "minimap", "worldmap", "hud" }

-- Recover tracking from the character's active profile if an earlier build saved it there.
local function migrateProfileTracking(db)
    for character, name in pairs(db.sv.profileKeys) do
        local profile = db.profiles[name]
        if profile then
            local tracking = {}
            for _, key in ipairs(trackingKeys) do tracking[key] = profile[key] end
            for _, group in ipairs(displayGroups) do
                if profile[group] and profile[group].tracking then
                    tracking[group] = { tracking = profile[group].tracking }
                end
            end
            if next(tracking) then
                db.sv.char = db.sv.char or {}
                db.sv.char[character] = db.sv.char[character] or {}
                mergeMissingSettings(db.sv.char[character], tracking)
            end
        end
    end
    for _, profile in pairs(db.profiles) do
        for _, key in ipairs(trackingKeys) do profile[key] = nil end
        for _, group in ipairs(displayGroups) do
            if profile[group] then profile[group].tracking = nil end
        end
    end
end

-- Preserve legacy display preferences separately for each existing character.
local function migrateProfileSettings(db, saved)
    if not saved.professionTrackingInitialized and (next(saved.tracking or {})
        or next(saved.minimap and saved.minimap.tracking or {})
        or next(saved.worldmap and saved.worldmap.tracking or {})) then
        saved.professionTrackingManual = true
    end
    if saved.profileSettingsMigrated then return end

    local preferences = {}
    for _, group in ipairs(displayGroups) do
        local settings = saved[group]
        if settings then
            local display = {}
            for key, value in pairs(settings) do
                if key ~= "tracking" then display[key] = value end
            end
            if next(display) then
                preferences[group] = display
                saved[group] = settings.tracking and { tracking = settings.tracking } or nil
            end
        end
    end
    if next(preferences) then
        local previous = db:GetCurrentProfile()
        local baseName = db.keys.char
        if strlenutf8(baseName) > 40 then
            baseName = GatherLite:translate("settings.profiles.character")
        end
        local profile = baseName
        local existing = db.profiles
        local suffix = 2
        while existing[profile] or profile == previous do
            profile = baseName .. " (" .. suffix .. ")"
            suffix = suffix + 1
        end
        db:SetProfile(profile)
        if existing[previous] then db:CopyProfile(previous) end
        for key, value in pairs(preferences) do
            db.profile[key] = value
        end
    end
    saved.profileSettingsMigrated = true
end

-- Earlier releases stored the launcher state under profile.minimap.
local function migrateMinimapIcons(db)
    for _, profile in pairs(db.profiles) do
        local minimap = profile.minimap
        if profile.minimapIcon == nil and minimap then
            local icon = { hide = minimap.hide, minimapPos = minimap.minimapPos, lock = minimap.lock }
            if next(icon) then
                profile.minimapIcon = icon
                minimap.hide, minimap.minimapPos, minimap.lock = nil, nil, nil
                if not next(minimap) then profile.minimap = nil end
            end
        end
    end
end

local function splitHUDSettings(profile)
    local gps = profile.hud
    if not gps or (not gps.circular and gps.circleSize == nil and gps.circleX == nil and gps.circleY == nil) then return end
    if not profile.circularHUD then
        local circle = { circleSize = gps.circleSize, x = gps.circleX, y = gps.circleY }
        if gps.circular then
            for _, key in ipairs({ "enabled", "range", "pinSize", "opacity", "hideInInstances",
                "hideInCombat", "hideOnWorldMap", "externalPins", "mirrorMinimap" }) do
                circle[key] = gps[key]
            end
            gps.enabled = nil
        end
        profile.circularHUD = circle
    end
    gps.circular, gps.circleSize, gps.circleX, gps.circleY = nil, nil, nil, nil
end

function _GatherLite.MigrateProfileSettings(db)
    migrateMinimapIcons(db)
    migrateProfileTracking(db)
    migrateProfileSettings(db, db.char)

    local migrateNearbyHiding = not db.global.nearbyHidingMigrated
    for _, profile in pairs(db.profiles) do
        splitHUDSettings(profile)
        local minimap = profile.minimap
        if minimap then
            if minimap.nearbyCircles or minimap.ringMarkers or minimap.nearbyRings then
                -- AceDB omitted the old false default for these alternate marker modes.
                if minimap.hideNearbyNodes == nil then minimap.hideNearbyNodes = false end
            elseif migrateNearbyHiding and minimap.hideNearbyNodes == false then
                -- Reset the old off state so these profiles inherit the enabled default.
                minimap.hideNearbyNodes = nil
            end
        end
    end
    db.global.nearbyHidingMigrated = true
end

function GatherLite:RefreshProfile()
    self.minimap:Refresh("GatherLiteMinimapIcon", self.db.profile.minimapIcon)
    self:Trigger("settings:update")
    LibStub("AceConfigRegistry-3.0"):NotifyChange("GatherLite")
end

BINDING_NAME_GATHERLITE_TOGGLE_MINIMAP = "Toggle game minimap"
BINDING_NAME_GATHERLITE_TOGGLE_MINIMAP_PINS = "Toggle minimap gathering markers"
BINDING_NAME_GATHERLITE_TOGGLE_WORLDMAP_PINS = "Toggle world map gathering markers"

function GatherLite:ToggleGameMinimap()
    if InCombatLockdown() then return end
    local map = MinimapCluster or Minimap
    if map then map:SetShown(not map:IsShown()) end
end

function GatherLite:ToggleMapMarkers(target)
    local settings = self.db and self.db.profile[target]
    if not settings then return end
    settings.enabled = not settings.enabled
    self:Trigger("settings:update")
end

local function legacyForeverCharacterKey()
    if not RegionalUniqueNamesEnabled or not RegionalUniqueNamesEnabled() then return nil end
    local ruleset
    if C_GameRules.IsGameRuleActive(Enum.GameRule.HardcoreRuleset) then
        ruleset = "Hardcore"
    elseif C_GameRules.IsGameRuleActive(Enum.GameRule.RPRuleset) then
        ruleset = "RP"
    elseif C_GameRules.IsGameRuleActive(Enum.GameRule.PvPRuleset) then
        ruleset = "PvP"
    else
        ruleset = "PvE"
    end
    return UnitName("player") .. " - " .. ruleset
end

function GatherLite:OnInitialize()
    -- AceDB removes default values on logout. Non-default saved filter values
    -- are existing user overrides and must survive the profession-based defaults.
    -- Ask AceDB for its character key before registering defaults; Forever
    -- uses a ruleset/global-name key rather than the literal realm name.
    self.db = LibStub("AceDB-3.0"):New("GatherLiteSettings", nil, true)
    local legacyProfile = migrateCharacterSettings(GatherLiteSettings, self.db.keys.char,
        legacyForeverCharacterKey())
    if legacyProfile and legacyProfile ~= self.db.keys.profile then
        self.db:SetProfile(legacyProfile)
    end
    _GatherLite.MigrateProfileSettings(self.db)
    self.db:RegisterDefaults(_GatherLite.configsDefaults)
    self.minimap = LibStub("LibDBIcon-1.0")
    self:RegisterSettingsLauncher()

    GatherLite:print(GatherLite:Colorize(_GatherLite.version, "blue"), "has been loaded");
    GatherLite:print("use |cFF00FF00/gather|r or |cFF00FF00/gatherlite|r to access addon settings");
    GatherLite:print("Support GatherLite on " .. _GatherLite.supportLabel .. ": " .. GatherLite:Colorize(_GatherLite.supportUrl, "cyan"));

    self.minimap:Register("GatherLiteMinimapIcon", minimapIcon, self.db.profile.minimapIcon)
    RefreshLauncherTooltip()
    self:On("settings:update", RefreshLauncherTooltip)
    self.db.RegisterCallback(self, "OnProfileChanged", "RefreshProfile")
    self.db.RegisterCallback(self, "OnProfileCopied", "RefreshProfile")
    self.db.RegisterCallback(self, "OnProfileReset", "RefreshProfile")

    GatherLite:RegisterEvent("UNIT_SPELLCAST_SENT", "EventHandler")
    local spellcastFrame = CreateFrame and CreateFrame("Frame")
    if spellcastFrame and spellcastFrame.RegisterUnitEvent then
        spellcastFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        spellcastFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
        spellcastFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
        spellcastFrame:SetScript("OnEvent", function(_, event, ...)
            GatherLite:EventHandler(event, ...)
        end)
        self.spellcastFrame = spellcastFrame
    else
        GatherLite:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", "EventHandler")
        GatherLite:RegisterEvent("UNIT_SPELLCAST_FAILED", "EventHandler")
        GatherLite:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED", "EventHandler")
    end
    GatherLite:RegisterEvent("UI_ERROR_MESSAGE", "EventHandler")
    GatherLite:RegisterEvent("LOOT_OPENED", "EventHandler")
    GatherLite:RegisterEvent("PLAYER_LOGIN", "EventHandler")
    GatherLite:RegisterEvent("ZONE_CHANGED", "EventHandler")

    self:RegisterGatheringTooltipHooks()

    GatherLite:RegisterChatCommand("gather", "GatherSlash")
    GatherLite:RegisterChatCommand("gatherlite", "GatherSlash")
    GatherLite:RegisterChatCommand("gatherhud", "ToggleHUD")
    GatherLite:RegisterChatCommand("gathergps", "ToggleGPS")

    GatherLite:RegisterComm(_GatherLite.name .. "Ver", "VersionCheck")
    GatherLite:ScheduleRepeatingTimer("SendVersionCheck", 3600)
end

local function tooltipLeftLine(tooltip, index)
    return (tooltip.GetLeftLine and tooltip:GetLeftLine(index)) or _G["GameTooltipTextLeft" .. index]
end

local function uncoloredTooltipText(text)
    return text:match("^|c%x%x%x%x%x%x%x%x(.+)|r$") or text
end

function GatherLite:RegisterGatheringTooltipHooks()
    local types = Enum and Enum.TooltipDataType
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and types and types.MinimapMouseover and types.Object then
        -- The client rebuilds tracking tooltips on minimap updates.
        TooltipDataProcessor.AddTooltipPostCall(types.MinimapMouseover, function(tooltip, data)
            if tooltip == GameTooltip then GatherLite.ModifyTooltip(tooltip, data, false, false) end
        end)
        TooltipDataProcessor.AddTooltipPostCall(types.Object, function(tooltip, data)
            if tooltip == GameTooltip then GatherLite.ModifyTooltip(tooltip, data, false, true) end
        end)
        if hooksecurefunc and GameTooltip.SetMinimapMouseover then
            -- Use the finished tooltip as well when the native setter does not
            -- deliver a matching data callback or its title is only rendered.
            hooksecurefunc(GameTooltip, "SetMinimapMouseover", function(tooltip)
                if tooltip:IsShown() and GatherLite.ModifyTooltip(tooltip, nil, true, false) then
                    tooltip:Show()
                end
            end)
        end
    else
        GameTooltip:HookScript("OnShow", GatherLite.ModifyTooltip)
        GameTooltip:HookScript("OnUpdate", function(tooltip) GatherLite.ModifyTooltip(tooltip) end)
    end
end

local lastTooltipName, lastTooltipID, lastTooltipObject

function GatherLite.ModifyTooltip(tooltip, data, nativeHover, isWorldObject)
    tooltip = tooltip or GameTooltip
    local API = _GatherLite.API
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end

    if API.IsSecret(data) then return end
    local name
    if data then
        local lines = data.lines
        if API.IsSecret(lines) or not lines then return end
        local title = lines[1]
        if API.IsSecret(title) or not title then return end
        name = title.leftText
    else
        local title = tooltipLeftLine(tooltip, 1)
        name = title and title:GetText()
    end
    if API.IsSecret(name) or type(name) ~= "string" then return end
    if name ~= lastTooltipName then
        lastTooltipName = name
        -- Tracking names can include an above/below indicator as an inline atlas.
        local plainName = _GatherLite.StripTooltipText(name)
        lastTooltipID = GatherLite:findNodeType(plainName)
        lastTooltipObject = lastTooltipID and GatherLite:GetNodeObject(lastTooltipID)
    end
    local object = lastTooltipObject
    if not object then return end

    local deferLayout = data ~= nil or nativeHover
    local owner
    if isWorldObject == nil or not deferLayout then
        owner = tooltip.GetOwner and tooltip:GetOwner()
        if API.IsSecret(owner) then owner = nil end
    end
    if isWorldObject == nil then
        isWorldObject = owner ~= nil and (owner == WorldFrame or owner == UIParent)
    end
    if isWorldObject and lastTooltipID then
        GatherLite:RememberHoveredWorldNode(lastTooltipID, object)
    end

    local requirement, profession = GatherLite:GetNodeSkillRequirement(object)
    if not requirement then return end

    nativeHover = deferLayout
    if not nativeHover then
        nativeHover = owner ~= nil and (owner == Minimap or owner == WorldFrame or owner == UIParent)
    end
    local hasProfessionLine, hasRestrictedLine = false, false
    for i = 2, tooltip:NumLines() do
        local line = tooltipLeftLine(tooltip, i)
        local text = line and line:GetText()
        if API.IsSecret(text) then
            hasRestrictedLine = true
        elseif type(text) == "string" then
            local plain = uncoloredTooltipText(text)
            if plain == requirement then
                local r, g, b = GatherLite:GetNodeSkillRequirementColor(object, profession)
                -- Preserve client difficulty colors when only the minimum is known.
                if (g ~= 1 or b ~= 1) and line.SetTextColor then
                    if plain ~= text and line.SetText then line:SetText(plain) end
                    line:SetTextColor(r, g, b)
                end
                return
            elseif plain == profession then
                hasProfessionLine = true
            end
        end
    end
    if hasRestrictedLine or not (hasProfessionLine or nativeHover) then return end

    tooltip:AddLine(requirement, GatherLite:GetNodeSkillRequirementColor(object, profession))
    -- The tooltip processor shows and lays out its native tooltip after post-calls.
    if not deferLayout then tooltip:Show() end
    return true
end
