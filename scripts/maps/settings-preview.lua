local _, addon = ...
local HBD = LibStub("HereBeDragons-2.0")
local Preview = {}
addon.SettingsMapPreview = Preview

local previewWidth = 344
local previewMapID = 1429 -- Elwynn Forest
local previewRadius = 180 -- Keep the sample view inside the minimum marker range.
local centerX, centerY = .42, .65
local trackingKinds = { ore="mining", herb="herbalism", container="containers", fishing="fishing" }

-- Each sample has an offset relative to the minimap radius and a zone-map position.
local samplePoints = {
    { "mining",     -.12, -.09, .27, .73 },
    { "herbalism",   .19, -.10, .45, .60 },
    { "containers", -.24,  .18, .64, .48 },
    { "fishing",     .20,  .25, .48, .82 },
    { "mining",      .48,  .34, .57, .70 },
    { "herbalism",  -.54, -.28, .34, .53 },
    { "containers", -.64,  .37, .82, .64 },
    { "fishing",     .65, -.26, .76, .77 },
    { "mining",      .23, -.75, .70, .38 },
    { "herbalism",  -.11,  .81, .39, .87 },
    { "herbalism",  -.87, -.28, .23, .42 },
    { "mining",     1.06,  .08, .19, .58 },
    { "herbalism",  -.08, -1.06, .52, .33 },
    { "containers",-1.06,   .10, .23, .62 },
    { "fishing",     .06, 1.06, .63, .84 },
}

local function textureExtent(pixels, tileSize)
    local extent = 16
    while extent < pixels do extent = extent * 2 end
    return math.min(extent, tileSize)
end

local function buildArt(mapID)
    if not C_Map.GetMapArtLayers or not C_Map.GetMapArtLayerTextures then return end
    local layers = C_Map.GetMapArtLayers(mapID)
    local layer = layers and layers[1]
    if not layer or layer.layerWidth <= 0 or layer.layerHeight <= 0
        or layer.tileWidth <= 0 or layer.tileHeight <= 0 then return end

    local files = C_Map.GetMapArtLayerTextures(mapID, 1)
    if not files or #files == 0 then return end
    local art = { mapID = mapID, width = layer.layerWidth, height = layer.layerHeight, tiles = {} }
    local tileWidth, tileHeight = layer.tileWidth, layer.tileHeight
    local function addTiles(ids, x, y, width, height, explored)
        local columns = math.ceil(width / tileWidth)
        for i, file in ipairs(ids) do
            local dx, dy = ((i - 1) % columns) * tileWidth, math.floor((i - 1) / columns) * tileHeight
            local w, h = math.min(tileWidth, width - dx), math.min(tileHeight, height - dy)
            if w > 0 and h > 0 then
                art.tiles[#art.tiles + 1] = {
                    file = file, x = x + dx, y = y + dy, width = w, height = h,
                    textureWidth = explored and textureExtent(w, tileWidth) or tileWidth,
                    textureHeight = explored and textureExtent(h, tileHeight) or tileHeight,
                    explored = explored,
                }
            end
        end
    end

    addTiles(files, 0, 0, art.width, art.height, false)
    local exploration = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
    for _, area in ipairs(exploration and exploration(mapID) or {}) do
        if not area.isShownByMouseOver and area.textureWidth > 0 and area.textureHeight > 0 then
            addTiles(area.fileDataIDs, area.offsetX, area.offsetY, area.textureWidth, area.textureHeight, true)
        end
    end
    return art
end

local function drawArt(viewport, textures, art, left, top, width, height)
    local right, bottom = left + width, top + height
    local sx, sy = viewport:GetWidth() / width, viewport:GetHeight() / height
    local used = 0
    for _, tile in ipairs(art.tiles) do
        local x1, y1 = math.max(left, tile.x), math.max(top, tile.y)
        local x2, y2 = math.min(right, tile.x + tile.width), math.min(bottom, tile.y + tile.height)
        if x1 < x2 and y1 < y2 then
            used = used + 1
            local texture = textures[used] or viewport:CreateTexture(nil, "BACKGROUND")
            textures[used] = texture
            texture:SetDrawLayer(tile.explored and "ARTWORK" or "BACKGROUND")
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", viewport, "TOPLEFT", (x1 - left) * sx, -(y1 - top) * sy)
            texture:SetSize((x2 - x1) * sx, (y2 - y1) * sy)
            texture:SetTexture(tile.file, nil, nil, "TRILINEAR")
            texture:SetTexCoord((x1 - tile.x) / tile.textureWidth, (x2 - tile.x) / tile.textureWidth,
                (y1 - tile.y) / tile.textureHeight, (y2 - tile.y) / tile.textureHeight)
            texture:Show()
        end
    end
    for i = used + 1, #textures do textures[i]:Hide() end
end

local function getSamples()
    local examples = {}
    for _, object in ipairs(addon.nodeDB) do
        local kind = trackingKinds[object.type]
        if kind and not examples[kind] and object.icon then examples[kind] = object end
    end

    local samples = {}
    for _, point in ipairs(samplePoints) do
        local kind, dx, dy, x, y = unpack(point)
        local object = examples[kind]
        if object then
            samples[#samples + 1] = {
                node = { type = kind }, object = object, x = x, y = y, dx = dx, dy = dy,
                radiusFraction = math.sqrt(dx * dx + dy * dy),
            }
        end
    end
    return samples
end

local function newPin(viewport, target)
    local pin = CreateFrame("Button", nil, viewport)
    pin.type = target
    pin:SetMouseClickEnabled(false)
    pin.texture = pin:CreateTexture(nil, "BACKGROUND")
    pin.texture:SetAllPoints()
    pin.ring = pin:CreateTexture(nil, "BORDER")
    pin.ring:SetAllPoints()
    pin.ring:Hide()
    pin:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
        GameTooltip:SetText(GatherLite:translate("node." .. self.object.name))
        GameTooltip:AddLine(GatherLite:translate("window.settings.map_preview.sample"), 1, 1, 1)
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    pin:SetScript("OnHide", pin:GetScript("OnLeave"))
    return pin
end

function Preview.Create(parent, target)
    local UI = addon.UI
    local function text(key) return GatherLite:translate(key) end
    local minimap = target == "minimap"
    local card = CreateFrame("Frame", nil, parent)
    card:SetWidth(previewWidth)
    UI.Background(card, .94, .87, .70, .65)
    UI.Border(card)
    UI.Section(card, text("window.settings.map_preview"), previewWidth - 24):SetPoint("TOPLEFT", 12, -6)

    local zone = UI.InkText(card, "", "GameFontHighlight")
    zone:SetPoint("TOPLEFT", 14, -43)
    zone:SetWidth(previewWidth - 28)
    zone:SetWordWrap(false)

    local viewport = CreateFrame("Frame", nil, card)
    viewport:SetClipsChildren(true)
    viewport:SetPoint("TOP", card, "TOP", 0, -66)
    local backdrop = UI.Background(viewport, .15, .12, .09, 1)
    backdrop:SetDrawLayer("BACKGROUND", -8)
    if minimap then
        local center = viewport:CreateTexture(nil, "OVERLAY")
        center:SetPoint("CENTER")
        center:SetSize(8, 8)
        center:SetColorTexture(1, .9, .45, 1)
        center:SetRotation(math.pi / 4)
    end

    local status = UI.InkText(card, "", "GameFontHighlightSmall")
    status:SetWidth(previewWidth - 28)
    status:SetWordWrap(true)
    local textures, pins, samples = {}, {}, getSamples()
    local art

    function card:Refresh()
        local redraw = not art
        if not art then
            art = buildArt(previewMapID)
            local current = not art and C_Map.GetBestMapForUnit("player")
            if current and current ~= previewMapID then art = buildArt(current) end
        end
        viewport:SetShown(art ~= nil)
        if not art then
            zone:SetText("")
            status:ClearAllPoints()
            status:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -54)
            status:SetText(text("window.settings.map_preview.unavailable"))
            card:SetHeight(88)
            return
        end
        local info = C_Map.GetMapInfo(art.mapID)
        zone:SetText(info and info.name or "")

        local viewWidth, viewHeight = previewWidth - 24, 230
        if minimap then
            viewHeight = viewWidth
        else
            local scale = math.min(viewWidth / art.width, viewHeight / art.height)
            viewWidth, viewHeight = art.width * scale, art.height * scale
        end
        if redraw then
            local left, top, width, height = 0, 0, 1, 1
            if minimap then
                local zoneWidth, zoneHeight = HBD:GetZoneSize(art.mapID)
                width = zoneWidth > 0 and math.min(1, 2 * previewRadius / zoneWidth) or .20
                height = zoneHeight > 0 and math.min(1, 2 * previewRadius / zoneHeight) or .20
                left, top = math.min(1 - width, centerX - width / 2), math.min(1 - height, centerY - height / 2)
                left, top = math.max(0, left), math.max(0, top)
            end
            viewport:SetSize(viewWidth, viewHeight)
            drawArt(viewport, textures, art, left * art.width, top * art.height, width * art.width, height * art.height)
        end

        local settings = GatherLite.db.profile[target]
        local edgeInset = (settings.size + 4) / viewWidth
        local count, hasEdge = 0, false
        if settings.enabled then
            for _, sample in ipairs(samples) do
                local distance = minimap and sample.radiusFraction * previewRadius
                local edge = minimap and sample.radiusFraction > 1
                if edge and settings.hideNearbyNodes then
                    distance = math.max(distance, settings.distance)
                end
                local inRange = not minimap or (distance < settings.range and (not edge or settings.edge))
                if inRange and GatherLite:GetNodeTracking(target, sample.node.type) then
                    local pin = pins[count + 1] or newPin(viewport, target)
                    pins[count + 1] = pin
                    if pin.object ~= sample.object and GameTooltip:IsOwned(pin) then GameTooltip:Hide() end
                    pin.node, pin.object = sample.node, sample.object
                    local visible = true
                    if minimap then
                        visible = GatherLite.modules.Minimap.ApplyPreviewPin(pin, distance, edge)
                    else
                        pin:SetSize(settings.size, settings.size)
                        pin.texture:SetTexture(sample.object.icon)
                    end
                    if visible then
                        local x, y = sample.x, sample.y
                        if minimap then
                            local scale = edge and (1 - edgeInset) / sample.radiusFraction or 1
                            x, y = .5 + sample.dx * scale / 2, .5 + sample.dy * scale / 2
                        end
                        pin:SetAlpha(settings.opacity)
                        pin:ClearAllPoints()
                        pin:SetPoint("CENTER", viewport, "TOPLEFT", x * viewWidth, -y * viewHeight)
                        pin:SetMouseMotionEnabled(not minimap or settings.tooltips ~= false)
                        pin:Show()
                        hasEdge = hasEdge or edge
                        count = count + 1
                    end
                end
            end
        end
        for i = count + 1, #pins do pins[i]:Hide() end

        status:ClearAllPoints()
        status:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -76 - viewHeight)
        local caption = "window.settings.map_preview.samples"
        if count == 0 then
            caption = "window.settings.map_preview.empty"
        elseif minimap and settings.edge and not hasEdge then
            caption = "window.settings.map_preview.no_edge"
        end
        status:SetText(text(caption))
        card:SetHeight(112 + viewHeight)
    end

    card:RegisterEvent("MAP_EXPLORATION_UPDATED")
    if minimap then
        card:RegisterEvent("SKILL_LINES_CHANGED")
    end
    card:SetScript("OnEvent", function(self, event)
        if event == "MAP_EXPLORATION_UPDATED" then art = nil end
        if self:IsVisible() then self:Refresh() end
    end)
    card:Hide()
    return card
end
