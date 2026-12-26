local addon={}
local enabled,focused,cursorShown=true,true,true
local x,y=100,100
InputUtil={IsGamepadUIEnabled=function() return enabled end}
SoftCursor={IsVisible=function() return cursorShown end,
    GetCenter=function() return x,y end,GetEffectiveScale=function() return 1 end}
WorldMapFrame={scripts={},visible=true,currentPoIPins={},ScrollContainer={GetGamepadCursorPosition=function() return x,y end}}
function WorldMapFrame:IsVisible() return self.visible end
function WorldMapFrame:IsMapFocused() return focused end
function WorldMapFrame:HookScript(event,fn) self.scripts[event]=fn end
function CreateFrame()
    local f={scripts={}}
    function f:SetScript(event,fn) self.scripts[event]=fn end
    return f
end
GameTooltip={}
function GameTooltip:IsOwned(pin) return self.owner==pin end
local entered,left=0,0
local function pin(px,py)
    local p={shown=true,x=px,y=py,type="worldmap",node={}}
    function p:IsVisible() return self.shown end
    function p:GetWidth() return 16 end
    function p:GetCenter() return self.x,self.y end
    function p:GetScript(event)
        if event=="OnEnter" then return function(self) entered=entered+1; GameTooltip.owner=self end end
        return function() left=left+1; GameTooltip.owner=nil end
    end
    return p
end
assert(loadfile("scripts/maps/hover.lua"))("GatherLite",addon)
local H=addon.MapHover
local a,b=pin(102,100),pin(110,100)
H:Register(a,true); H:Register(b,true); H:Update()
assert(H.current==a and entered==1)
H:Update(); assert(entered==1,"stationary cursor rebuilt tooltip")
x=113; H:Update(); assert(H.current==b and left==1)
b.shown=false; x=200; H:Update(); assert(not H.current and left==2)
x=100; H:Update(); assert(H.current==a)
focused=false; H:Update(); assert(not H.current)
focused=true; enabled=false; H:Update(); assert(not H.current)
enabled=true
local decoration={}
WorldMapFrame.currentPoIPins={decoration}; H:Update()
assert(H.current==a,"decorative native pin must not block gathering tooltip")
GameTooltip.owner=decoration; H:Update()
assert(not H.current and GameTooltip.owner==decoration,"native POI tooltip was stolen")
GameTooltip.owner=nil
WorldMapFrame.currentPoIPins={}; H:Update(); assert(H.current==a)
a.type="minimap"; H:Update(); assert(not H.current,"recycled minimap pin got world-map hover")
a.type="worldmap"; H:Update()
assert(not WorldMapFrame.scripts.OnHide,"world map OnHide hook can taint protected controller cleanup")
assert(not WorldMapFrame.scripts.OnUpdate,"world map OnUpdate hook can taint protected map execution")
WorldMapFrame.visible=false; H:Update(); assert(not H.current)
WorldMapFrame.visible=true
H:Register(a,false); H:Update(); assert(not H.current)
print("Controller map cursor passed: nearest visible pin, mouse transition, native POI priority, recycling and cleanup")

-- Blizzard's GetGamepadCursorPosition uses the same UI coordinates as pin centers.
H:Register(a,true); a.x,a.y=50,50
function a:GetEffectiveScale() return 2 end
x,y=50,50; H:Update(); assert(H.current==a,"native gamepad coordinates missed node")
local before=entered
GameTooltip.owner=nil; H:Update(); assert(entered==before+1,"lost tooltip never recovered")
H:Clear()
-- The GatherLite window uses a separate cursor and pin collection.
local map={}
local w={map=map,object={},pins={b},mapOverlay={},mapCursor=SoftCursor,
    controllerNavigation={GetCurrentButton=function() return map end}}
b.shown=true; b.node=nil; b.x,b.y=100,100
x,y=100,100
H:UpdateWindow(w); assert(H.windowState.current==b and GameTooltip.owner==b)
b.point={}; before=entered; H:UpdateWindow(w)
assert(entered==before+1,"reused pin must refresh tooltip data")
w.controllerNavigation.GetCurrentButton=function() return nil end
H:UpdateWindow(w); assert(not H.windowState.current and not GameTooltip.owner)
print("Both map cursors passed: decorative pins, tooltip recovery, scaled coordinates and window focus cleanup")

w.controllerNavigation.GetCurrentButton=function() return map end
w.mapOverlay.GetRect=function() return 0,0,50,50 end
H:UpdateWindow(w); assert(not H.windowState.current,"cursor outside viewport triggered tooltip")
w.mapOverlay.GetRect=nil; cursorShown=false
H:UpdateWindow(w); assert(not H.windowState.current,"hidden cursor triggered tooltip")

-- Some clients expose InputUtil without the gamepad API.
cursorShown=true
local inputUtil=InputUtil
for _,missing in ipairs({{},false}) do
    InputUtil=inputUtil
    x,y=50,50; H:Update(); assert(H.current==a)
    local worldLeft=left
    InputUtil=missing or nil
    H.driver.scripts.OnUpdate(nil,.05)
    assert(not H.current and not GameTooltip.owner and left==worldLeft+1,
        "missing gamepad API must clear world-map hover")
    InputUtil=inputUtil
    x,y=100,100; H:UpdateWindow(w); assert(H.windowState.current==b)
    local windowLeft=left
    InputUtil=missing or nil
    H:UpdateWindow(w)
    assert(not H.windowState.current and not GameTooltip.owner and left==windowLeft+1,
        "missing gamepad API must clear window hover")
end
InputUtil=inputUtil
H:UpdateWindow(w); assert(H.windowState.current==b,"hover did not recover when gamepad API returned")
H:ClearWindow()
print("Missing gamepad API passed: world-map update hook, window hover, cleanup and recovery")

-- The hover update driver stays hidden when WorldMap is closed or gamepad UI is off.
do
    local gatedAddon={}
    local watcher
    local origCreateFrame=CreateFrame
    CreateFrame=function(_,_,parent)
        local f={scripts={},events={},shown=true,parent=parent}
        function f:SetScript(ev,fn) self.scripts[ev]=fn end
        function f:RegisterEvent(ev) self.events[ev]=true end
        function f:Show() self.shown=true end
        function f:Hide() self.shown=false end
        function f:IsShown() return self.shown end
        if parent==WorldMapFrame then watcher=f end
        return f
    end
    assert(loadfile("scripts/maps/hover.lua"))("GatherLite",gatedAddon)
    local G=gatedAddon.MapHover
    enabled=false; WorldMapFrame.visible=false
    G:Register(a,false)
    assert(not G.driver,"minimap pin registration must not create world-map hover driver")
    G:Register(a,true)
    assert(G.driver and not G.driver:IsShown(),"hover driver must stay hidden when map is closed")
    assert(not WorldMapFrame.scripts.OnHide and not WorldMapFrame.scripts.OnUpdate,
        "hover driver gating must not hook WorldMapFrame scripts")
    WorldMapFrame.visible=true; watcher.scripts.OnShow(watcher)
    assert(not G.driver:IsShown(),"hover driver must stay hidden when gamepad UI is disabled")
    enabled=true; G.driver.scripts.OnEvent(G.driver,"GAME_PAD_ACTIVE_CHANGED")
    assert(G.driver:IsShown(),"hover driver must wake on gamepad activation while map is visible")
    WorldMapFrame.visible=false; watcher.scripts.OnHide(watcher)
    assert(not G.driver:IsShown(),"hover driver must hide immediately when closed with no active hover")
    CreateFrame=origCreateFrame
    print("Hover driver gating passed: idle hide, gamepad wake, map close sleep and zero WorldMap hooks")
end
