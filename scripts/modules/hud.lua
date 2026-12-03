local _, addon = ...
local HBD = LibStub("HereBeDragons-2.0")
local Pins = LibStub("HereBeDragons-Pins-2.0", true)
-- Independent instances share drawing and pin discovery, not mutable state.
local function createHUD(profileKey, frameName, circular)
    local HUD = {}
    local kinds = { "mining", "herbalism", "containers", "fishing" }
    local directions = { "N", "W", "S", "E" }
    local halfArc, circle = math.pi / 2, 2 * math.pi
    local queryStep, queryPadding = 16, 32
    local frame, bar, compass, background, moveHint, options, ring, routeLayer, compassCenter
    local ringLines, ringSize = {}
    local ticks, borders, markers, spareMarkers, objects = {}, {}, {}, {}, {}
    local candidates, projected = {}, {}
    local external = {}
    local pinTime, pinScan = 0, 0
    local dirty, moving, dragging
    local queryX, queryY, queryMap, queryInstance
    local drawX, drawY, drawFacing, displayedFacing, drawnRoute
    local generation = 0
    local hoveredMarker

    local function angleDelta(angle, reference)
        return (angle - reference + math.pi) % circle - math.pi
    end

    local function refreshNodes(worldX, worldY, mapID, instance)
        dirty = false
        queryX, queryY, queryMap, queryInstance = worldX, worldY, mapID, instance
        wipe(candidates)
        if not worldX or not mapID then return end
        -- Read our nodes from the index so the HUD controls their visibility and size.
        local target = options.mirrorMinimap and "minimap" or profileKey
        if options.mirrorMinimap and (not GatherLite.db.profile.minimap.enabled or IsInInstance()) then return end
        local x, y = HBD:GetZoneCoordinatesFromWorldInstance(worldX, worldY, instance, mapID, true)
        if not x or not y then return end
        local range = options.range + queryPadding
        local limit = range * range
        for _, kind in ipairs(kinds) do
            if GatherLite:GetNodeTracking(target, kind) then
                local nodes = GatherLite:GetNearbyZoneNodes(kind, mapID, instance, x, y, range)
                for _, node in ipairs(nodes) do
                    if (not node.predefined or GatherLite.db.global.usePredefined)
                        and not GatherLite:IsIgnored(node.object)
                        and not (GatherLite.IsFilteredBySkill and GatherLite:IsFilteredBySkill(node.object)) then
                        if not node.worldX or not node.worldY then GatherLite:EnsureNodeWorld(node) end
                        if node.instance == instance and node.worldX and node.worldY
                            and (node.worldX - worldX)^2 + (node.worldY - worldY)^2 <= limit then
                            local object = objects[node.object]
                            if object == nil then
                                object = GatherLite:GetNodeObject(node.object) or false
                                objects[node.object] = object
                            end
                            if object then
                                candidates[#candidates + 1] = {
                                    key = node, worldX = node.worldX, worldY = node.worldY,
                                    object = object,
                                }
                            end
                        end
                    end
                end
            end
        end
    end

    local function findArt(...)
        for i = 1, select("#", ...) do
            local region = select(i, ...)
            if type(region) == "table" and region.GetTexture and region:IsVisible() and region:GetAlpha() > 0 then
                local atlas = region.GetAtlas and region:GetAtlas()
                local texture = region:GetTexture()
                if not addon.API.IsSecret(atlas) and not addon.API.IsSecret(texture) and (atlas or texture) then
                    local r, g, b, alpha = region:GetVertexColor()
                    if alpha ~= 0 then return region, atlas, texture, r, g, b end
                end
            end
        end
    end

    local function pinTitle(pin, fish)
        if fish and pin.fish then
            return #pin.fish == 1 and pin.fish[1].name or GatherLite:translate("window.resource.fish_catches")
        end
        local poi, data, waypoint = pin.POI, pin.data, pin.waypoint
        local tooltip = type(poi) == "table" and poi.tooltip
        local title = (type(poi) == "table" and poi.name)
            or (type(tooltip) == "table" and tooltip.title)
            or (type(data) == "table" and data.Name)
            or (type(waypoint) == "table" and waypoint.title)
        if not addon.API.IsSecret(title) and type(title) == "string" and title ~= "" then return title end
    end

    local function sameCoords(a, b)
        if #a ~= #b then return false end
        for i = 1, #a do
            if a[i] ~= b[i] then return false end
        end
        return true
    end

    local function refreshLibraryPins(library, worldX, worldY, instance, limit)
        local changed = false
        local active = library and library.activeMinimapPins
        if active then
            local registry = library.minimapPinRegistry or {}
            local own, fish = registry[addon.name], registry[addon.Fishing]
            -- Read the library's visible pins without running another addon's scripts.
            for pin, data in pairs(active) do
                local fishPin = fish and fish[pin]
                if type(data) == "table" and data.instanceID == instance
                    and not (own and own[pin]) and (options.mirrorMinimap or not fishPin)
                    and not pin.isFar and (not pin.IsForbidden or not pin:IsForbidden())
                    and type(data.x) == "number" and type(data.y) == "number"
                    and not addon.API.IsSecret(data.x) and not addon.API.IsSecret(data.y)
                    and (data.x - worldX)^2 + (data.y - worldY)^2 <= limit and pin:IsVisible() and pin:GetAlpha() > 0 then
                    local art, atlas, texture, r, g, b = findArt(pin.IconTexture, pin.texture, pin.icon, pin.Texture)
                    if not art and pin.GetRegions then art, atlas, texture, r, g, b = findArt(pin:GetRegions()) end
                    if art then
                        local title = pinTitle(pin, fishPin)
                        local coords = { art:GetTexCoord() }
                        local item = external[pin]
                        if not item or item.worldX ~= data.x or item.worldY ~= data.y or item.title ~= title
                            or item.atlas ~= atlas or item.texture ~= texture or item.r ~= r or item.g ~= g
                            or item.b ~= b or not sameCoords(item.coords, coords) then
                            item = {
                                key = pin, worldX = data.x, worldY = data.y, title = title, external = true,
                                atlas = atlas, texture = texture, r = r, g = g, b = b, coords = coords,
                            }
                            external[pin], changed = item, true
                        end
                        item.scan = pinScan
                    end
                end
            end
        end
        return changed
    end

    local function refreshVignette(guid, worldX, worldY, mapID, instance, limit)
        if addon.API.IsSecret(guid) then return end
        local info = C_VignetteInfo.GetVignetteInfo(guid)
        if not info or addon.API.IsSecret(info.onMinimap) or not info.onMinimap then return end
        local atlas = info.atlasName
        if addon.API.IsSecret(atlas) or type(atlas) ~= "string" or atlas == "" then return end
        local position = C_VignetteInfo.GetVignettePosition(guid, mapID)
        if not position then return end
        local x, y = position:GetXY()
        if addon.API.IsSecret(x) or addon.API.IsSecret(y) or not x or not y then return end
        local pinX, pinY, pinInstance = HBD:GetWorldCoordinatesFromZone(x, y, mapID)
        if not pinX or not pinY or pinInstance ~= instance or (pinX - worldX)^2 + (pinY - worldY)^2 > limit then return end

        local title = info.name
        if addon.API.IsSecret(title) then title = nil end
        local item = external[guid]
        if item and item.worldX == pinX and item.worldY == pinY and item.title == title and item.atlas == atlas then
            item.scan = pinScan
            return
        end
        external[guid] = { key = guid, worldX = pinX, worldY = pinY, title = title, external = true, atlas = atlas, scan = pinScan }
        return true
    end

    local function refreshExternal(worldX, worldY, mapID, instance)
        pinScan = pinScan + 1
        local changed = false
        if worldX and (options.externalPins or options.mirrorMinimap) then
            local limit = (options.range + queryPadding)^2
            changed = refreshLibraryPins(Pins, worldX, worldY, instance, limit)
            local questiePins = LibStub("HereBeDragonsQuestie-Pins-2.0", true)
            if questiePins ~= Pins and refreshLibraryPins(questiePins, worldX, worldY, instance, limit) then
                changed = true
            end
            local api = C_VignetteInfo
            if options.mirrorMinimap and mapID and api and api.GetVignettes and api.GetVignetteInfo and api.GetVignettePosition then
                for _, guid in ipairs(api.GetVignettes() or {}) do
                    if refreshVignette(guid, worldX, worldY, mapID, instance, limit) then changed = true end
                end
            end
        end
        for pin, item in pairs(external) do
            if item.scan ~= pinScan then external[pin], changed = nil, true end
        end
        return changed
    end

    local function hideTooltip(marker)
        if hoveredMarker == marker then hoveredMarker = nil end
        if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    end

    local function renderTooltip(marker, yards)
        marker.tooltipYards = yards
        local item = marker.item
        local title = item.object and GatherLite:translate("node." .. item.object.name)
            or item.title or GatherLite:translate("settings.hud.externalPin")
        GameTooltip:ClearLines()
        GameTooltip:SetText(title, 1, .82, 0)
        GameTooltip:AddLine(GatherLite:translate("settings.hud.distance", yards), 1, 1, 1)
        if not item.external then
            GameTooltip:AddLine(GatherLite:translate("tooltip.known_location"), .8, .8, .8, true)
        end
        GameTooltip:Show()
    end

    local function showTooltip(marker)
        hoveredMarker = marker
        GameTooltip:SetOwner(marker, "ANCHOR_CURSOR")
        renderTooltip(marker, math.floor(marker.distance + .5))
    end

    local function createMarker()
        local marker = CreateFrame("Frame", nil, compass)
        marker:SetMouseClickEnabled(false)
        marker:SetMouseMotionEnabled(true)
        marker:SetScript("OnEnter", showTooltip)
        marker:SetScript("OnLeave", hideTooltip)
        marker:SetScript("OnHide", hideTooltip)
        marker.icon = marker:CreateTexture(nil, "ARTWORK")
        marker.icon:SetAllPoints()
        marker.icon:SetSnapToPixelGrid(false)
        return marker
    end

    local function project(items, worldX, worldY, sin, cos, limit, span, scale)
        for _, item in pairs(items) do
            local dx, dy = item.worldX - worldX, item.worldY - worldY
            local distanceSq = dx * dx + dy * dy
            local forward = dx * sin + dy * cos
            if distanceSq <= limit and scale then
                item.x, item.y = (dy * sin - dx * cos) * scale, forward * scale
                item.distanceSq, item.edgeAlpha = distanceSq, 1
                projected[#projected + 1] = item
            elseif distanceSq <= limit and forward >= 0 then
                local angle = math.atan2(dy * sin - dx * cos, forward)
                local fade = math.min(1, (halfArc - math.abs(angle)) / .12)
                if fade > 0 then
                    item.x, item.y, item.distanceSq, item.edgeAlpha = angle * span, 0, distanceSq, fade
                    projected[#projected + 1] = item
                end
            end
        end
    end

    local function setArt(marker, item)
        if marker.item == item then return end
        local icon = marker.icon
        if item.atlas then
            icon:SetAtlas(item.atlas)
        else
            icon:SetTexture(item.object and item.object.icon or item.texture)
        end
        if item.coords then
            icon:SetTexCoord(unpack(item.coords))
        elseif not item.atlas then
            icon:SetTexCoord(0, 1, 0, 1)
        end
        icon:SetVertexColor(item.r or 1, item.g or 1, item.b or 1)
        marker.item = item
    end

    local function draw(worldX, worldY, facing, route)
        local iconSize = options.pinSize
        local span = (frame:GetWidth() / 2 - math.max(10, iconSize / 2 + 2)) / halfArc
        local range, cos, sin = options.range, math.cos(facing), math.sin(facing)
        local limit = range * range
        local scale = circular and frame:GetWidth() / (2 * range)
        wipe(projected)
        if worldX then
            project(candidates, worldX, worldY, sin, cos, limit, span, scale)
            project(external, worldX, worldY, sin, cos, limit, span, scale)
        end
        if circular then addon.Routes:DrawNearby(routeLayer, frame, route, worldX, worldY, range, facing) end
        -- Keep the same hover target as a node moves across the compass.
        generation = generation + 1
        for _, item in ipairs(projected) do
            local marker = markers[item.key]
            if not marker then
                marker = table.remove(spareMarkers) or createMarker()
                markers[item.key] = marker
            end
            setArt(marker, item)
            if marker:GetWidth() ~= iconSize then marker:SetSize(iconSize, iconSize) end
            marker.generation, marker.distance = generation, math.sqrt(item.distanceSq)
            if marker.offset ~= item.x or marker.y ~= item.y then
                marker:SetPoint("CENTER", compass, "CENTER", item.x, item.y)
                marker.offset, marker.y = item.x, item.y
            end
            if marker.edgeAlpha ~= item.edgeAlpha then
                marker:SetAlpha(item.edgeAlpha)
                marker.edgeAlpha = item.edgeAlpha
            end
            marker:Show()
        end
        for node, marker in pairs(markers) do
            if marker.generation ~= generation then
                marker:Hide()
                marker.item = nil
                markers[node] = nil
                spareMarkers[#spareMarkers + 1] = marker
            end
        end

        if hoveredMarker and GameTooltip:IsShown() and GameTooltip:IsOwned(hoveredMarker) then
            local yards = math.floor(hoveredMarker.distance + .5)
            if yards ~= hoveredMarker.tooltipYards then renderTooltip(hoveredMarker, yards) end
        end

        for i, tick in ipairs(ticks) do
            local angle = angleDelta(facing, (i - 1) * circle / #ticks)
            local visible = not circular and math.abs(angle) < halfArc
            tick:SetShown(visible)
            if visible then
                local x = angle * span
                local fade = math.min(1, (halfArc - math.abs(angle)) / .12)
                tick:SetPoint("CENTER", compass, "CENTER", x, tick.cardinal and 1 or 4 - options.height / 2)
                tick:SetAlpha(fade)
            end
        end
    end

    local function drawRing(size)
        if ringSize == size then return end
        ringSize = size
        local radius = size / 2 - 1
        local index = 0
        local function segment(x1, y1, x2, y2, heading)
            index = index + 1
            local line = ringLines[index]
            if not line then
                line = ring:CreateLine(nil, "ARTWORK")
                if heading then
                    line:SetThickness(2)
                    line:SetColorTexture(.79, .91, .82, .85)
                else
                    line:SetThickness(1.5)
                    line:SetColorTexture(.61, .78, .67, .55)
                end
                ringLines[index] = line
            end
            line:SetStartPoint("CENTER", x1, y1)
            line:SetEndPoint("CENTER", x2, y2)
        end
        -- Small breaks at the cardinal points keep the outline light.
        for quadrant = 0, 3 do
            local first = quadrant * halfArc + .025
            local step = (halfArc - .05) / 18
            local x, y = radius * math.cos(first), radius * math.sin(first)
            for i = 1, 18 do
                local angle = first + i * step
                local nextX, nextY = radius * math.cos(angle), radius * math.sin(angle)
                segment(x, y, nextX, nextY)
                x, y = nextX, nextY
            end
        end
        segment(-4, radius - 10, 0, radius - 5, true)
        segment(0, radius - 5, 4, radius - 10, true)
    end

    local function updateWidth()
        local screenWidth = UIParent:GetWidth()
        local width = math.min(circular and options.circleSize or options.width, screenWidth)
        if options.fullWidth and not circular then width = screenWidth end
        if width > 20 and frame:GetWidth() ~= width then
            frame:SetWidth(width)
            drawFacing = nil
        end
        if circular and width > 20 then
            if frame:GetHeight() ~= width then frame:SetHeight(width) end
            drawRing(width)
        end
    end

    local function update(_, elapsed)
        if options.fullWidth or circular then updateWidth() end
        if moving then return end
        local facing = GetPlayerFacing and GetPlayerFacing()
        local hidden = (options.hideInInstances and IsInInstance())
            or (options.hideInCombat and InCombatLockdown())
            or (options.hideOnWorldMap and WorldMapFrame and WorldMapFrame:IsVisible())
        local available = not hidden and not addon.API.IsSecret(facing) and type(facing) == "number"
        bar:SetShown(available)
        if not available then
            dirty, displayedFacing, drawFacing = true, nil, nil
            return
        end

        local worldX, worldY, instance = HBD:GetPlayerWorldPosition()
        local mapID = HBD:GetPlayerZone()
        if not worldX or not worldY or not instance then worldX, worldY, instance = nil, nil, nil end
        pinTime = pinTime + elapsed
        local locationChanged = mapID ~= queryMap or instance ~= queryInstance
        local mirrorPins = options.externalPins or options.mirrorMinimap
        if dirty or locationChanged or (mirrorPins and pinTime >= .2) then
            pinTime = 0
            if refreshExternal(worldX, worldY, mapID, instance) then drawFacing = nil end
        end
        if dirty or locationChanged
            or (worldX and (not queryX or (worldX - queryX)^2 + (worldY - queryY)^2 >= queryStep^2)) then
            refreshNodes(worldX, worldY, mapID, instance)
            drawFacing = nil
        end

        -- Ease over small heading steps and take the short path across north.
        if displayedFacing then
            local delta = angleDelta(facing, displayedFacing)
            displayedFacing = math.abs(delta) < .0002 and facing
                or (displayedFacing + delta * (1 - math.exp(-elapsed / .022))) % circle
        else
            displayedFacing = facing
        end
        local route
        if circular and options.showRoute ~= false and worldX and GatherLite.db.char.routeVisible ~= false then
            local routes = addon.Routes
            route = routes.byMap and routes.byMap[mapID] or routes.active
            if route and (route.mapID ~= mapID or route.points[1].instance ~= instance) then route = nil end
        end
        if displayedFacing ~= drawFacing or worldX ~= drawX or worldY ~= drawY or route ~= drawnRoute then
            draw(worldX, worldY, displayedFacing, route)
            drawX, drawY, drawFacing = worldX, worldY, displayedFacing
            drawnRoute = route
        end
    end

    local function anchor()
        frame:ClearAllPoints()
        if circular then
            frame:SetPoint("CENTER", UIParent, "CENTER", options.x, options.y)
        else
            frame:SetPoint("TOP", UIParent, "TOP", options.fullWidth and 0 or options.x, options.y)
        end
    end

    local function stopDrag()
        if not dragging then return end
        dragging = false
        frame:StopMovingOrSizing()
        local x, y = frame:GetCenter()
        if circular then
            local screenX, screenY = UIParent:GetCenter()
            if x and y and screenX and screenY then
                options.x, options.y = x - screenX, y - screenY
            end
        else
            local top = frame:GetTop()
            if x and top then
                if not options.fullWidth then options.x = x - UIParent:GetCenter() end
                options.y = top - UIParent:GetTop()
            end
        end
        frame:SetUserPlaced(false)
        anchor()
    end

    function HUD:UpdateAppearance()
        if not frame then return end
        if not circular then
            local color = options.backgroundColor
            local alpha = moving and math.max(.72, options.backgroundOpacity) or options.backgroundOpacity
            background:SetColorTexture(color.r, color.g, color.b, alpha)
            for _, border in ipairs(borders) do border:SetShown(options.showBorder) end
        end
        frame:SetAlpha(moving and 1 or options.opacity)
    end

    local function create()
        frame = CreateFrame("Frame", frameName, UIParent)
        frame:Hide()
        frame:SetMovable(true)
        frame:SetClampedToScreen(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", function()
            if not moving then return end
            dragging = true
            frame:StartMoving()
        end)
        frame:SetScript("OnDragStop", stopDrag)
        frame:SetScript("OnMouseUp", function(_, button)
            if moving and button == "RightButton" then HUD:ToggleMove() end
        end)
        frame:SetScript("OnUpdate", update)
        frame:SetScript("OnShow", function() dirty = true end)
        frame:SetScript("OnHide", stopDrag)

        bar = CreateFrame("Frame", nil, frame)
        bar:SetAllPoints()
        bar:Hide()
        if not circular then
            background = bar:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            for _, edge in ipairs({ "TOP", "BOTTOM" }) do
                local line = bar:CreateTexture(nil, "BORDER")
                line:SetPoint(edge .. "LEFT")
                line:SetPoint(edge .. "RIGHT")
                line:SetHeight(1)
                line:SetColorTexture(.65, .57, .42, .48)
                borders[#borders + 1] = line
            end
        end

        compass = CreateFrame("Frame", nil, bar)
        compass:SetAllPoints()
        if not circular then
            compassCenter = compass:CreateTexture(nil, "OVERLAY")
            compassCenter:SetSize(2, 4)
            compassCenter:SetPoint("TOP", compass, "TOP", 0, 0)
            compassCenter:SetColorTexture(.92, .75, .42, 1)
            for i = 0, 23 do
                local tick
                if i % 6 == 0 then
                    tick = compass:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    tick:SetText(directions[i / 6 + 1])
                    tick.cardinal = true
                else
                    tick = compass:CreateTexture(nil, "ARTWORK")
                    tick:SetSize(1, i % 3 == 0 and 4 or 2)
                    tick:SetColorTexture(.8, .72, .57, .65)
                    tick:SetSnapToPixelGrid(false)
                end
                ticks[#ticks + 1] = tick
            end
        end

        moveHint = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        moveHint:SetPoint("CENTER")
        moveHint:SetText(GatherLite:translate("settings.hud.move_hint"))
    end

    local function createCircle()
        ring = CreateFrame("Frame", nil, bar)
        ring:SetAllPoints()
        ring:EnableMouse(false)
        routeLayer = CreateFrame("Frame", nil, bar)
        routeLayer:SetAllPoints()
        routeLayer:EnableMouse(false)
        routeLayer.lines = {}
        compass:SetFrameLevel(routeLayer:GetFrameLevel() + 1)
    end

    local function applySettings()
        options = GatherLite.db.profile[profileKey]
        if not options or (not options.enabled and not moving) then
            if frame then
                stopDrag()
                frame:Hide()
            end
            return
        end

        if not frame then create() end
        if circular and not ring then createCircle() end
        if not dragging then anchor() end
        updateWidth()
        if not circular then frame:SetHeight(options.height) end
        HUD:UpdateAppearance()
        frame:SetFrameStrata(moving and "DIALOG" or "BACKGROUND")
        frame:EnableMouse(moving or false)
        moveHint:SetShown(moving or false)
        compass:SetShown(not moving)
        if compassCenter then compassCenter:SetShown(not circular) end
        if routeLayer then routeLayer:SetShown(circular == true and not moving) end
        if moving then bar:Show() end
        dirty, displayedFacing, drawFacing = true, nil, nil
        frame:Show()
    end

    function HUD:Toggle()
        local profile = GatherLite.db and GatherLite.db.profile[profileKey]
        if not profile then return end
        stopDrag()
        moving = false
        profile.enabled = not profile.enabled
        applySettings()
        if addon.Window then addon.Window:RefreshSettings() end
    end

    function HUD:ToggleMove()
        stopDrag()
        moving = not moving
        applySettings()
    end

    function HUD.setup()
        GatherLite:On("settings:update", applySettings)
        GatherLite:On("nodes:added", function() dirty = true end)
        applySettings()
    end
    return HUD
end

GatherLite.modules.HUD = createHUD("hud", "GatherLiteHUD", false)
GatherLite.modules.CircularHUD = createHUD("circularHUD", "GatherLiteCircularHUD", true)

BINDING_NAME_GATHERLITE_TOGGLE_HUD = "Toggle circular route HUD"
BINDING_NAME_GATHERLITE_TOGGLE_GPS = "Toggle compass GPS"

function GatherLite:ToggleHUD()
    self.modules.CircularHUD:Toggle()
end

function GatherLite:ToggleGPS()
    self.modules.HUD:Toggle()
end
