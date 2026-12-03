local name, _GatherLite = ...
local MAJOR, MINOR = "GatherLiteFrame", 10
assert(LibStub, MAJOR .. " requires LibStub")

local GatherLiteFrame, oldversion = LibStub:NewLibrary(MAJOR, MINOR)
if not GatherLiteFrame then
    return
end

local Pins = LibStub("HereBeDragons-Pins-2.0");
local wipe = wipe or function(t)
    for k in pairs(t) do
        t[k] = nil
    end
    return t
end

GatherLiteFrame.numberOfFrames = 0;
GatherLiteFrame.unusedFrames = {}
GatherLiteFrame.usedFrames = {}
GatherLiteFrame.allFrames = {}

local _frame = {}

function GatherLiteFrame:getFrame(type)
    local returnFrame = tremove(GatherLiteFrame.unusedFrames)
    if returnFrame and returnFrame.frameId and GatherLiteFrame.usedFrames[returnFrame.frameId] then
        returnFrame = nil
    end
    if not returnFrame then
        returnFrame = GatherLiteFrame:createFrame()
    end

    returnFrame.type = type;
    returnFrame.texture:ClearAllPoints()
    returnFrame.texture:SetAllPoints(returnFrame)
    returnFrame.texture:Show()
    returnFrame.ring:Hide()
    if returnFrame.label then
        returnFrame.label:Hide()
    end
    returnFrame:SetHitRectInsets(0, 0, 0, 0)
    returnFrame:SetMouseMotionEnabled(true)
    returnFrame.mouseEnabled = true

    GatherLiteFrame.usedFrames[returnFrame.frameId] = returnFrame

    GatherLite:debug(_GatherLite.DEBUG_FRAME, "[GatherLiteFrame:getFrame]")

    returnFrame:FakeShow();

    return returnFrame
end

function GatherLiteFrame:EnsureLabel(frame)
    if frame.CreateFontString and not frame.label then
        local label = frame:CreateFontString(nil, "OVERLAY")
        if GameFontNormalSmall and GameFontNormalSmall.GetFont then
            local fontPath, fontSize = GameFontNormalSmall:GetFont()
            if fontPath then
                label:SetFont(fontPath, math.max(8, (fontSize or 10) - 2), "OUTLINE")
            elseif label.SetFontObject then
                label:SetFontObject(GameFontNormalSmall)
            end
        elseif label.SetFontObject then
            label:SetFontObject(GameFontNormalSmall)
        end
        label:SetTextColor(0.95, 0.95, 0.95, 0.85)
        label:SetPoint("LEFT", frame, "RIGHT", 2, 0)
        label:SetJustifyH("LEFT")
        label:Hide()
        frame.label = label
    end
end

function GatherLiteFrame:createFrame()
    GatherLiteFrame.numberOfFrames = GatherLiteFrame.numberOfFrames + 1

    local newFrame = GatherLiteFrame:newFrame(GatherLiteFrame.numberOfFrames)
    tinsert(GatherLiteFrame.allFrames, newFrame)

    GatherLite:debug(_GatherLite.DEBUG_FRAME, "[GatherLiteFrame:createFrame]")

    return newFrame
end

function GatherLiteFrame:newFrame(frameId)
    local newFrame = CreateFrame("Button", "GatherLite" .. frameId, nil)
    newFrame.frameId = frameId;

    if MBB_Ignore then
        table.insert(MBB_Ignore, "GatherLite" .. frameId)
    end

    --newFrame:SetFrameStrata("TOOLTIP");
    newFrame:SetWidth(16) -- Set these to whatever height/width is needed
    newFrame:SetHeight(16) -- for your Texture
    newFrame:SetPoint("CENTER", -8, -8)
    -- Pins only use hover tooltips. They must not swallow clicks on menus or maps.
    newFrame:SetMouseClickEnabled(false)
    newFrame:SetMouseMotionEnabled(true)

    function newFrame:FakeHide()
        if not self.hidden then
            self.shouldBeShowing = self:IsShown();
            self._show = self.Show;
            self.Show = function()
                self.shouldBeShowing = true;
            end
            self:Hide();
            self._hide = self.Hide;
            self.Hide = function()
                self.shouldBeShowing = false;
            end
            self.hidden = true
        end
    end

    function newFrame:FakeShow()
        if self.hidden then
            self.hidden = false
            self.Show = self._show;
            self.Hide = self._hide;
            self._show = nil
            self._hide = nil
            if self.shouldBeShowing then
                self:Show();
            end
        end
    end

    local texture = newFrame:CreateTexture(nil, "BACKGROUND")
    texture:SetWidth(16)
    texture:SetHeight(16)
    texture:SetAllPoints(newFrame)
    texture:SetTexelSnappingBias(0)
    texture:SetSnapToPixelGrid(false)

    newFrame.texture = texture;

    -- Optional hollow ring centred on the node. Minimap ring mode shows it so the
    -- game's tracking dot stays visible inside while the icon sits below.
    local ring = newFrame:CreateTexture(nil, "BORDER")
    ring:SetAllPoints(newFrame)
    ring:SetTexelSnappingBias(0)
    ring:SetSnapToPixelGrid(false)
    ring:Hide()
    newFrame.ring = ring

    newFrame.Unload = _frame.unload

    newFrame:Hide()

    GatherLite:debug(_GatherLite.DEBUG_FRAME, "[GatherLiteFrame:newFrame]")

    return newFrame
end

function GatherLiteFrame:recycleFrame(frame)
    if GatherLiteFrame.usedFrames[frame.frameId] ~= frame then return end
    GatherLiteFrame.usedFrames[frame.frameId] = nil
    tinsert(GatherLiteFrame.unusedFrames, frame)

    GatherLite:debug(_GatherLite.DEBUG_FRAME, "[GatherLiteFrame:recycleFrame]")
end

function _frame:unload()
    if GatherLiteFrame.usedFrames[self.frameId] ~= self then return end
    --self:SetFrameStrata("TOOLTIP");
    --self:SetFrameLevel(0);

    self:SetScript("OnUpdate", nil)
    self:SetScript("OnShow", nil)
    self:SetScript("OnHide", nil)
    self.texture:SetVertexColor(1, 1, 1, 1)
    self.texture:ClearAllPoints()
    self.texture:SetAllPoints(self)
    self.ring:Hide()
    self.ring:SetVertexColor(1, 1, 1, 1)
    if self.label then
        self.label:Hide()
        self.label:SetText("")
        self.label:SetTextColor(0.95, 0.95, 0.95, 0.85)
    end
    self.labelText = nil
    self.labelColor = nil
    self:SetHitRectInsets(0, 0, 0, 0)
    self:SetMouseMotionEnabled(false)
    self.mouseEnabled = nil
    self.ringLayout = nil
    self.floatOnEdge = nil
    self.clustered = nil
    self.onEdge = nil

    if self.type == "minimap" and self.node and self.node.loaded then
        self.node.loaded = false
    end

    if self.type == "worldmap" and self.node and self.node.loadedWorldmap then
        self.node.loadedWorldmap = false
    end

    self:SetScript("OnEnter", nil)
    self:SetScript("OnLeave", nil)
    self.node = nil
    self.object = nil
    self.nearby = nil
    if self.clusterNodes then
        wipe(self.clusterNodes)
    end
    self.type = nil
    self:Hide()

    local worldmap = GatherLite.modules.worldmap
    if not worldmap or not worldmap:RemovePrivatePin(self) then
        Pins:RemoveMinimapIcon(_GatherLite.name, self)
        Pins:RemoveWorldMapIcon(_GatherLite.name, self)
    end
    GatherLiteFrame:recycleFrame(self)
end
