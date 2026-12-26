local _, addon = ...
local Pins = LibStub("HereBeDragons-Pins-2.0")
local HBD = LibStub("HereBeDragons-2.0")
local WorldMap = GatherLite.modules.worldmap
local Fishing = { visible=true, frames={} }
addon.Fishing = Fishing
GatherLite.plugins.Fishing = Fishing

-- Representatives are original catch coordinates, chosen independently of zoom/pan.
function Fishing:Cluster(cells,x,y,u,v)
    local cx,cy=math.floor(x),math.floor(y)
    for dx=-1,1 do
        local col=cells[cx+dx]
        if col then
            for dy=-1,1 do
                local bucket=col[cy+dy]
                if bucket then
                    for i=1,#bucket do
                        local candidate=bucket[i]
                        if (candidate.x-x)^2+(candidate.y-y)^2<1 then return candidate,false end
                    end
                end
            end
        end
    end
    local group={u=u,v=v,x=x,y=y,fish={},ids={}}
    local col=cells[cx]
    if not col then col={}; cells[cx]=col end
    local bucket=col[cy]
    if not bucket then bucket={}; col[cy]=bucket end
    bucket[#bucket+1]=group
    return group,true
end
function Fishing:ThinLocations(locations)
    local result={}
    for mapID,points in pairs(locations) do
        local cells={}
        result[mapID]={}
        for _,point in ipairs(points) do
            local _,fresh=self:Cluster(cells,point.u*1000/34,point.v*668/34,point.u,point.v)
            if fresh then result[mapID][#result[mapID]+1]=point end
        end
    end
    return result
end

function Fishing:ClearPins()
    Pins:RemoveAllWorldMapIcons(self)
    Pins:RemoveAllMinimapIcons(self)
    for _,frame in ipairs(self.frames) do
        if not WorldMap:RemovePrivatePin(frame) then frame:Hide() end
    end
end
function Fishing:Select(object)
    self.object=object
    self.visible=true
    GatherLite.db.char.fishItem=object and object.itemID or nil
    self:Refresh()
end
local function fishingModes()
    local selected = Fishing.object
    if selected and not Fishing.visible then return false, false end
    local db = GatherLite.db
    if not db then return false, false end
    local worldOptions, miniOptions = db.profile.worldmap, db.profile.minimap
    -- Explicit searches show the chosen fish. Otherwise use each map's Fishing filter.
    local reference = selected or db.global.usePredefined
    local worldEnabled = reference and worldOptions.enabled and
        (selected or (not addon.worldMapRouteSelection and GatherLite:GetNodeTracking("worldmap", "fishing"))) and true or false
    local miniEnabled = reference and miniOptions.enabled and
        (selected or GatherLite:GetNodeTracking("minimap", "fishing")) and true or false
    return worldEnabled, miniEnabled
end

function Fishing:SyncDriver()
    local driver = self.driver
    if not driver or not driver.Show or not driver.Hide then return end
    if not self.restored then driver:Show(); return end
    local worldEnabled, miniEnabled = fishingModes()
    if not worldEnabled then self.lastWorld = false end
    local worldShown = WorldMapFrame and WorldMapFrame:IsShown()
    if miniEnabled or (worldEnabled and (worldShown or self.lastWorld)) then
        driver:Show()
    else
        driver:Hide()
    end
end

function Fishing:Refresh()
    self:ClearPins()
    local selected=self.object
    local worldEnabled, miniEnabled = fishingModes()
    if not worldEnabled and not miniEnabled then
        self:SyncDriver()
        return
    end
    local worldOptions,miniOptions=GatherLite.db.profile.worldmap,GatherLite.db.profile.minimap
    local worldMap=WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
    self.lastWorld = worldEnabled and worldMap or false
    local mapInfoCache={}
    local function getMapInfo(id)
        local cached=mapInfoCache[id]
        if cached==nil then
            cached=C_Map.GetMapInfo(id) or false
            mapInfoCache[id]=cached
        end
        return cached or nil
    end
    local worldInfo=worldMap and getMapInfo(worldMap)
    local privatePins=WorldMap:UsesPrivatePins()
    local _,_,playerMap=HBD:GetPlayerZonePosition()
    local groups={}
    local function add(fish,mapID,u,v,target,x,y)
        groups[mapID]=groups[mapID] or {world={},mini={}}
        local cells=groups[mapID][target]
        local group=Fishing:Cluster(cells,x,y,u,v)
        if not group.ids[fish.itemID] then
            group.ids[fish.itemID]=true
            group.fish[#group.fish+1]=fish
        end
    end
    for _,fish in ipairs(selected and {selected} or addon.fishDB) do
        for mapID,coords in pairs(fish.maps) do
            local info=getMapInfo(mapID)
            local showWorld=worldEnabled and worldInfo and worldInfo.mapType==3 and (selected or worldMap==mapID or
                (worldInfo and worldInfo.mapType<3 and worldOptions.continent))
            local showMini=miniEnabled and mapID==playerMap
            if info and info.mapType==3 and (showWorld or showMini) then
                for i=1,#coords,2 do
                    local u,v=coords[i],coords[i+1]
                    -- Fixed geographic catch areas; zoom never picks a different anchor.
                    if showWorld then add(fish,mapID,u,v,"world",u*1000/34,v*668/34) end
                    if showMini then
                        local x,y=HBD:GetWorldCoordinatesFromZone(u,v,mapID)
                        -- 60-yard catch areas keep the minimap useful at walking scale.
                        if x and y then add(fish,mapID,u,v,"mini",x/60,y/60) end
                    end
                end
            end
        end
    end
    local count=0
    local function pin(mapID,group,mini)
        count=count+1
        local frame=self.frames[count]
        if not frame then
            frame=CreateFrame("Frame",nil,UIParent)
            frame:EnableMouse(false)
            frame:SetMouseMotionEnabled(true); frame:SetMouseClickEnabled(false)
            frame.icon=frame:CreateTexture(nil,"ARTWORK"); frame.icon:SetAllPoints()
            frame:SetScript("OnEnter",function(p)
                GameTooltip:SetOwner(p,"ANCHOR_RIGHT")
                GameTooltip:SetText(#p.fish==1 and p.fish[1].name or GatherLite:translate("window.resource.fish_catches"))
                local info=C_Map.GetMapInfo(p.mapID)
                GameTooltip:AddLine(string.format("%s: %.1f, %.1f",info and info.name or "",p.u*100,p.v*100),1,1,1)
                if #p.fish>1 then
                    for _,fish in ipairs(p.fish) do GameTooltip:AddLine(fish.name,1,1,1) end
                end
                GameTooltip:AddLine(GatherLite:translate("window.tooltip.reported_catch"),.8,.8,.8,true)
                GameTooltip:Show()
            end)
            frame:SetScript("OnLeave",function() GameTooltip:Hide() end)
            self.frames[count]=frame
        end
        local options = mini and miniOptions or worldOptions
        frame:SetSize(options.size, options.size)
        frame:SetAlpha(options.opacity)
        frame.mapID,frame.u,frame.v,frame.fish=mapID,group.u,group.v,group.fish
        frame.icon:SetTexture(group.fish[1].icon)
        if addon.MapHover then addon.MapHover:Register(frame, not mini) end
        if mini then
            Pins:AddMinimapIconMap(self,frame,mapID,group.u,group.v,false,false)
        elseif privatePins then
            if mapID==worldMap then
                WorldMap:AddPrivatePin(frame,group.u,group.v)
            else
                -- Match HBD's SHOW_PARENT rule for selected fish on parent zones.
                local info=getMapInfo(mapID)
                while info and info.parentMapID and info.parentMapID>0 do
                    if info.parentMapID==worldMap then
                        local x,y=HBD:TranslateZoneCoordinates(group.u,group.v,mapID,worldMap)
                        if x and y then WorldMap:AddPrivatePin(frame,x,y) end
                        break
                    end
                    info=getMapInfo(info.parentMapID)
                end
            end
        else
            Pins:AddWorldMapIconMap(self,frame,mapID,group.u,group.v,1)
        end
    end
    for mapID,targets in pairs(groups) do
        for target,cells in pairs(targets) do
            for _,col in pairs(cells) do
                for _,bucket in pairs(col) do
                    for i=1,#bucket do
                        local group=bucket[i]
                        table.sort(group.fish,function(a,b) return a.name<b.name end)
                        pin(mapID,group,target=="mini")
                    end
                end
            end
        end
    end
    self:SyncDriver()
end
function Fishing.setup()
    GatherLite:On("worldmap:route-selection",function() Fishing:Refresh() end)
    GatherLite:On("settings:update",function() Fishing:Refresh() end)
    -- Child watcher wakes the driver on WorldMap visibility changes without hooking WorldMapFrame.
    local mapWatcher = WorldMapFrame and CreateFrame("Frame", nil, WorldMapFrame)
    local frame,elapsedTotal,lastPlayer=CreateFrame("Frame"),0
    Fishing.driver, Fishing.restored, Fishing.lastWorld = frame, false, nil
    if mapWatcher and mapWatcher.SetScript and frame.Show and frame.Hide then
        mapWatcher:SetScript("OnShow", function() Fishing:SyncDriver() end)
        mapWatcher:SetScript("OnHide", function() Fishing:SyncDriver() end)
    end
    frame:SetScript("OnUpdate",function(_,elapsed)
        if not GatherLite:IsLoaded() then return end
        local refresh=false
        if not Fishing.restored then
            Fishing.restored=true
            for _,fish in ipairs(addon.fishDB) do
                if fish.itemID==GatherLite.db.char.fishItem then Fishing.object=fish; break end
            end
            local _,_,player=HBD:GetPlayerZonePosition()
            lastPlayer=player
            refresh=true
        end
        local worldEnabled, miniEnabled = fishingModes()
        if worldEnabled then
            -- Match gathering pins: opening, closing and browsing maps react next frame.
            local world=WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
            if world~=Fishing.lastWorld then
                Fishing.lastWorld=world
                refresh=true
            end
        else
            Fishing.lastWorld=false
        end
        -- Player-zone polling stays throttled; unchanged maps never rebuild pins.
        if miniEnabled then
            elapsedTotal=elapsedTotal+elapsed
            if elapsedTotal>=.25 then
                elapsedTotal=0
                local _,_,player=HBD:GetPlayerZonePosition()
                if player~=lastPlayer then
                    lastPlayer=player
                    refresh=true
                end
            end
        else
            elapsedTotal=0
        end
        if refresh then
            Fishing:Refresh()
        else
            Fishing:SyncDriver()
        end
    end)
end
