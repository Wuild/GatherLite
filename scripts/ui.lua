local _, addon = ...
local UI = {}
addon.UI = UI

function UI.ResourceName(object)
    if object.type == "fish" or object.objects then return object.name end
    return GatherLite:translate("node." .. object.name)
end

function UI.ResourceList(query, category, mapID)
    local available = mapID and addon.Routes:ZoneResources(mapID)
    local objects, names = {}, {}
    local function add(catalog)
        for _, object in ipairs(catalog) do
            if category == "all" or object.type == category or (category == "fishing" and object.type == "fish") then
                local inZone = not mapID or (object.type == "fish" and object.maps[mapID] ~= nil)
                if available and object.type ~= "fish" then
                    for _, id in ipairs(object.id or {}) do
                        if available[id] then inZone = true; break end
                    end
                end
                if inZone then
                    local name = UI.ResourceName(object)
                    local matches = query == "" or name:lower():find(query, 1, true) or object.type:find(query, 1, true)
                    for _, alias in ipairs(object.aliases or {}) do
                        if matches then break end
                        matches = GatherLite:translate("node." .. alias):lower():find(query, 1, true)
                    end
                    if matches then
                        objects[#objects + 1] = object
                        names[object] = name
                    end
                end
            end
        end
    end
    add(addon.nodeDB)
    add(addon.fishDB or {})
    table.sort(objects, function(a, b) return names[a] < names[b] end)
    return objects
end

-- Keep the map requirement tied to the same catalog values as node tooltips.
function UI.Requirement(object)
    if not object then return "" end
    if object.objects then return GatherLite:translate("window.requirement.combined") end
    if object.type=="fish" then return GatherLite:translate("window.requirement.fish") end
    local profession=({ore="mining",herb="herbalism",fishing="fishing",container="window.resource.lockpicking"})[object.type]
    local level=object.levels and object.levels[1]
    if profession and level then return GatherLite:translate("window.requirement.skill", GatherLite:translate(profession), level) end
    return object.type=="fishing" and GatherLite:translate("window.requirement.fishing_pool") or GatherLite:translate("window.requirement.none")
end

function UI.Text(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetText(text or "")
    label:SetJustifyH("LEFT")
    return label
end
function UI.Background(parent, r, g, b, a)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a or 1)
    return texture
end
function UI.HeaderBackground(parent)
    -- Tile a plain panel texture at its native scale; decorative title strips
    -- stretch their carved end caps and can obscure sibling header artwork.
    UI.Background(parent,.14,.115,.085,1)
    local texture=parent:CreateTexture(nil,"BACKGROUND",nil,1)
    texture:SetAllPoints()
    texture:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
    texture:SetHorizTile(true); texture:SetVertTile(true)
    local wash=parent:CreateTexture(nil,"BACKGROUND",nil,2)
    wash:SetAllPoints(); wash:SetColorTexture(.24,.19,.12,.32)
    local function resize()
        texture:SetTexCoord(0,math.max(1,parent:GetWidth())/64,0,math.max(1,parent:GetHeight())/64)
    end
    parent:HookScript("OnSizeChanged",resize)
    resize()
    local edge=parent:CreateTexture(nil,"BORDER")
    edge:SetColorTexture(.48,.37,.22,.65)
    edge:SetHeight(1); edge:SetPoint("BOTTOMLEFT"); edge:SetPoint("BOTTOMRIGHT")
    return texture
end

function UI.Border(parent, r, g, b, a, thickness)
    r, g, b, a = r or .42, g or .32, b or .18, a or .65
    thickness = thickness or 1
    for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = parent:CreateTexture(nil, "BORDER")
        line:SetColorTexture(r, g, b, a)
        if edge == "TOP" or edge == "BOTTOM" then
            line:SetPoint(edge .. "LEFT"); line:SetPoint(edge .. "RIGHT"); line:SetHeight(thickness)
        else
            line:SetPoint("TOP" .. edge); line:SetPoint("BOTTOM" .. edge); line:SetWidth(thickness)
        end
    end
end

local resourceCategories = {
    { "all", "window.resource.all", "Interface\\Icons\\INV_Misc_Bag_10" },
    { "ore", "mining", "Interface\\Icons\\Trade_Mining" },
    { "herb", "herbalism", "Interface\\Icons\\Trade_Herbalism" },
    { "container", "containers", "Interface\\AddOns\\GatherLite\\icons\\Open\\Chest" },
    { "fishing", "window.resource.fishing", "Interface\\Icons\\Trade_Fishing" },
}

function UI.ResourceCategories(parent, width, height, gap, onSelect)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(height)
    local buttons = {}
    for i, category in ipairs(resourceCategories) do
        local key, label, texture = unpack(category)
        local button = CreateFrame("Button", nil, bar)
        button:SetHeight(height)
        UI.Background(button, .09, .07, .04, 1)
        UI.Border(button)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("CENTER")
        button.icon:SetTexture(texture)
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

        local function showTip()
            GameTooltip:SetOwner(button, "ANCHOR_LEFT")
            GameTooltip:SetText(GatherLite:translate(label))
            GameTooltip:Show()
        end
        local function hideTip()
            if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        end
        button:SetScript("OnEnter", showTip)
        button:SetScript("OnLeave", hideTip)
        button:SetScript("OnHide", hideTip)
        button.OnSmartNavSelect, button.OnSmartNavDeselect = showTip, hideTip
        button.category = key
        button.selected = button:CreateTexture(nil, "OVERLAY")
        button.selected:SetColorTexture(1, .72, .15, 1)
        button.selected:SetHeight(3)
        button.selected:SetPoint("BOTTOMLEFT", 3, 1)
        button.selected:SetPoint("BOTTOMRIGHT", -3, 1)
        button.selected:SetShown(key == "all")
        button:SetScript("OnClick", function()
            for _, item in ipairs(buttons) do item.selected:SetShown(item.category == key) end
            onSelect(key)
        end)
        buttons[i] = button
    end
    function bar:ResizeButtons(width)
        self:SetWidth(width)
        local buttonWidth = (width - (#buttons - 1) * gap) / #buttons
        local iconSize = math.min(28, buttonWidth - 8)
        for i, button in ipairs(buttons) do
            button:SetWidth(buttonWidth)
            button:SetPoint("TOPLEFT", (i - 1) * (buttonWidth + gap), 0)
            button.icon:SetSize(iconSize, iconSize)
        end
    end
    bar:ResizeButtons(width)
    return bar, buttons
end

function UI.Parchment(parent)
    UI.Background(parent,.79,.71,.55,1)
    -- QuestBG contains transparent padding and a painted edge. Use a seamless
    -- tiled texture as faint grain so every part of the page has the same finish.
    local paper=parent:CreateTexture(nil,"BACKGROUND",nil,1)
    paper:SetAllPoints()
    paper:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
    paper:SetHorizTile(true); paper:SetVertTile(true)
    paper:SetAlpha(.07)
    local function resize()
        paper:SetTexCoord(0,math.max(1,parent:GetWidth())/64,0,math.max(1,parent:GetHeight())/64)
    end
    parent:HookScript("OnSizeChanged",resize)
    resize()
    UI.Border(parent)
end
function UI.InkText(parent,text,font)
    local label=UI.Text(parent,text,font)
    -- GameFont objects inherit black drop shadows intended for dark panels.
    label:SetShadowOffset(0,0)
    label:SetShadowColor(0,0,0,0)
    label:SetTextColor(.22,.16,.095)
    return label
end
function UI.Button(parent, text, width, action)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 26); button:SetText(text); button:SetScript("OnClick", action)
    return button
end
-- Draw a compass directly so it never depends on a missing client icon.
function UI.Compass(parent)
    local frame=CreateFrame("Frame",nil,parent)
    frame:SetSize(25,25); frame:SetPoint("LEFT",11,0)
    local function line(x1,y1,x2,y2,r,g,b,thickness)
        local stroke=frame:CreateLine(nil,"ARTWORK")
        stroke:SetColorTexture(r,g,b,1); stroke:SetThickness(thickness or 1.5)
        stroke:SetStartPoint("CENTER",x1,y1); stroke:SetEndPoint("CENTER",x2,y2)
    end
    for i=0,23 do
        local a,b=i*math.pi/12,(i+1)*math.pi/12
        line(math.cos(a)*11,math.sin(a)*11,math.cos(b)*11,math.sin(b)*11,.78,.61,.31)
    end
    line(-8,0,8,0,.47,.40,.28,1)
    line(0,-8,0,8,.47,.40,.28,1)
    line(0,0,3,8,.86,.18,.10,3)
    line(0,0,-3,-8,.95,.88,.66,3)
    return frame
end
function UI.NavButton(parent, text, width, action, icon)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 42)
    button.selected = UI.Background(button, .56, .37, .13, .4)
    button.selected:Hide()
    button.mark = button:CreateTexture(nil, "OVERLAY")
    button.mark:SetColorTexture(.95, .72, .28, 1)
    button.mark:SetPoint("TOPLEFT"); button.mark:SetPoint("BOTTOMLEFT"); button.mark:SetWidth(3)
    button.mark:Hide()
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local label = UI.Text(button, text, "GameFontNormal")
    label:SetPoint("LEFT", icon and 44 or 15, 0)
    label:SetWidth(width - (icon and 50 or 22))
    button.label = label
    if icon=="compass" then
        UI.Compass(button)
    elseif icon then
        local art = button:CreateTexture(nil, "ARTWORK")
        art:SetSize(25,25); art:SetPoint("LEFT",11,0); art:SetTexture(icon)
    end
    button:SetScript("OnClick", action)
    button.Select = function(self, selected)
        self.selected:SetShown(selected); self.mark:SetShown(selected)
        self.label:SetTextColor(selected and 1 or .77, selected and .84 or .72, selected and .47 or .62)
    end
    return button
end
function UI.Scroll(parent, name, width)
    local scroll = CreateFrame("ScrollFrame", name, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content); scroll.content = content
    local bar=CreateFrame("EventFrame",name and name.."ScrollBar",scroll,"MinimalScrollBar")
    bar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",10,0)
    bar:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",10,0)
    scroll.ScrollBar=bar
    scroll:EnableMouseWheel(true)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll,bar)
    scroll:SetPanExtent(32)
    local function updateVisibility(self)
        local range=math.max(0,self:GetVerticalScrollRange())
        bar:SetShown(range>0)
        if self:GetVerticalScroll()>range then self:SetVerticalScroll(range) end
    end
    scroll:HookScript("OnScrollRangeChanged",updateVisibility)
    scroll:HookScript("OnShow",function(self)
        self:GetScript("OnScrollRangeChanged")(self,0,self:GetVerticalScrollRange())
    end)
    return scroll
end
function UI.Section(parent, text, width)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, 28)
    local label = UI.InkText(frame, text, "GameFontNormal")
    label:SetPoint("LEFT", 6, 3)
    local line = frame:CreateTexture(nil,"BORDER")
    line:SetColorTexture(.46,.34,.17,.35)
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
    return frame
end
local function value(v)
    if type(v) == "function" then return v() end
    return v
end
local help = {
    predefined = "settings.help.predefined",
    nodeMinimap = "settings.help.node_minimap",
    nodeWorldmap = "settings.help.node_worldmap",
    minimap = "settings.help.minimap",
    zoneTooltip = "settings.help.zone_tooltip",
    loot = "settings.help.loot",
    edge = "settings.help.edge",
    enabled = "settings.help.enabled",
}
local function settingsScroll(parent, name, withPreview)
    local scroll = UI.Scroll(parent, name, withPreview and 538 or 904)
    scroll:SetPoint("TOPLEFT", 204, -52)
    scroll:SetPoint("BOTTOMRIGHT", withPreview and -394 or -28, 12)
    scroll.controls = {}
    return scroll
end

local function settingsControl(scroll, frame, x, y)
    frame.settingsX, frame.settingsY = x, y
    scroll.controls[#scroll.controls + 1] = frame
    frame.OnSmartNavSelect = function()
        local y = frame.settingsY
        local bottom = y + frame:GetHeight() + 8
        local offset = scroll:GetVerticalScroll()
        if y < offset then offset = y
        elseif bottom > offset + scroll:GetHeight() then offset = bottom - scroll:GetHeight() end
        scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), offset)))
        local window = addon.Window
        if window and window.controllerNavigation then
            window.controllerNavigation:SetScrollFrameForFrame(window.frame, scroll)
        end
    end
end

local function settingTooltip(control, option, description)
    if not description or description == "" then return end
    control:HookScript("OnEnter", function()
        GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
        GameTooltip:SetText(value(option.name))
        GameTooltip:AddLine(description, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    control:HookScript("OnLeave", function()
        if GameTooltip:IsOwned(control) then GameTooltip:Hide() end
    end)
end

local function executeSetting(option)
    if value(option.disabled) then return end
    if not option.confirm then option.func(); return end
    StaticPopupDialogs.GATHERLITE_CONFIRM_SETTING = {
        text = value(option.confirm), button1 = ACCEPT, button2 = CANCEL,
        timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(_, action) action() end,
    }
    StaticPopup_Show("GATHERLITE_CONFIRM_SETTING", nil, nil, option.func)
end

local function formatSliderValue(value, step)
    if step and step >= 1 then
        return string.format("%d", math.floor(value + .5))
    elseif step and step < .1 then
        return string.format("%.2f", value)
    end
    return string.format("%.1f", value)
end

UI.FormatSliderValue = formatSliderValue

function UI.SettingsGroup(parent, group, name)
    local preview = group.preview and addon.SettingsMapPreview.Create(parent, group.preview)
    local scroll = settingsScroll(parent, name, preview ~= nil)
    if preview then
        preview:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -28, -52)
        scroll:HookScript("OnHide", function() preview:Hide() end)
        scroll:HookScript("OnShow", function() preview:Show() end)
    end
    local content, cursor, column, refresh = scroll.content, 0, 0, {}
    local width, originX, originY = 904, 0, 0
    local function control(frame, x, y)
        settingsControl(scroll, frame, originX + x, originY + y)
    end
    local function flush()
        if column > 0 then cursor = cursor + 30; column = 0 end
    end
    local function render(args)
        local keys = {}
        for key, option in pairs(args) do
            if not value(option.hidden) then keys[#keys+1]=key end
        end
        table.sort(keys, function(a,b)
            local x,y=args[a].order or 0,args[b].order or 0
            if x~=y then return x<y end
            if a:match("^node_") and b:match("^node_") then
                return value(args[a].name)<value(args[b].name)
            end
            return a<b
        end)
        for _,key in ipairs(keys) do
            local option=args[key]
            if option.type=="group" then
                flush()
                if value(option.name)~="" then
                    UI.Section(content,value(option.name),width):SetPoint("TOPLEFT",0,-cursor)
                    cursor=cursor+34
                end
                render(option.args)
            elseif option.type=="header" then
                flush()
                if cursor>0 then cursor=cursor+12 end
                UI.Section(content,value(option.name),width):SetPoint("TOPLEFT",0,-cursor)
                cursor=cursor+34
            elseif option.type=="toggle" then
                local index=tonumber(key:match("^node_(%d+)$"))
                local object=index and addon.nodeDB[index]
                if not object then flush() end
                local description=value(option.desc)
                if not description and help[key] then description=GatherLite:translate(help[key]) end
                local rowWidth=object and math.floor(width/3)-8 or width
                local x=object and column*(rowWidth+8) or 0
                local row=CreateFrame("Frame",nil,content)
                row:SetPoint("TOPLEFT",x,-cursor)
                local check=CreateFrame("CheckButton",nil,row,"CheckboxWithLabelTemplate")
                check:SetSize(24,24); check:SetPoint("TOPLEFT",6,-3); check.Text:SetText("")
                local label=UI.InkText(row,value(option.name),"GameFontHighlight")
                label:SetPoint("TOPLEFT",object and 57 or 36,-9)
                label:SetWidth(rowWidth-(object and 64 or 44))
                if object and label.SetWordWrap then label:SetWordWrap(false) end
                label:SetTextColor(.20,.12,.055)
                if object then
                    local icon=row:CreateTexture(nil,"ARTWORK")
                    icon:SetSize(18,18); icon:SetPoint("LEFT",35,0); icon:SetTexture(object.icon)
                end
                local height=object and 30 or math.max(30, 16+label:GetStringHeight())
                row:SetSize(rowWidth,height)
                check:SetHitRectInsets(0,-(rowWidth-30),0,-(height-27))
                settingTooltip(check, option, description or (object and UI.Requirement(object)))
                control(check,x,cursor)
                check:SetScript("OnClick",function(self)
                    if value(option.disabled) then
                        self:SetChecked(option.get())
                        return
                    end
                    option.set(nil,self:GetChecked() and true or false)
                    if addon.Window then addon.Window:RefreshSettings() end
                end)
                refresh[#refresh+1]=function()
                    check:SetChecked(option.get())
                    if option.disabled then
                        local disabled = value(option.disabled) and true or false
                        if check.SetEnabled then check:SetEnabled(not disabled) end
                        if row.SetAlpha then row:SetAlpha(disabled and .48 or 1) end
                    end
                end
                if object then
                    column=column+1
                    if column==3 then column=0; cursor=cursor+30 end
                else cursor=cursor+height+4 end
            elseif option.type=="choice" then
                flush()
                local label=UI.InkText(content,value(option.name),"GameFontHighlight")
                label:SetPoint("TOPLEFT",8,-cursor-7)
                label:SetWidth(112)
                local dropdown=CreateFrame("DropdownButton",nil,content,"WowStyle1DropdownTemplate")
                dropdown:SetSize(width-132,30)
                dropdown:SetPoint("TOPLEFT",124,-cursor)
                control(dropdown,124,cursor)

                local entries, labels = {}, {}
                for i, choice in ipairs(option.choices) do
                    local text = GatherLite:translate(choice.label)
                    entries[i] = { id=choice.key, text=text }
                    labels[choice.key] = text
                end
                local function isSelected(key) return option.get()==key end
                local function chooseNative(key)
                    option.set(key)
                    scroll:Refresh(dropdown)
                    if addon.Window.RefreshController then addon.Window:RefreshController() end
                end
                dropdown:SetSelectionTranslator(function(selection) return labels[selection.data] end)
                dropdown:SetupMenu(function(_, root)
                    for _, entry in ipairs(entries) do
                        root:CreateRadio(entry.text,isSelected,chooseNative,entry.id)
                    end
                end)

                -- Keep controller navigation on the addon's private menu, as with Profiles.
                local function chooseWithController(_, key)
                    option.set(key)
                    addon.Window:RefreshSettings()
                end
                dropdown.OnSmartNavClick=function()
                    for _, entry in ipairs(entries) do
                        entry.selected=isSelected(entry.id)
                        entry.func=chooseWithController
                    end
                    addon.Window:OpenChoiceMenu(dropdown,dropdown,entries,dropdown:GetWidth())
                end
                function scroll:UpdateDropdownInput()
                    dropdown:EnableMouse(not (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() == true))
                end
                refresh[#refresh+1]=function(nativeSelection)
                    scroll:UpdateDropdownInput()
                    if nativeSelection~=dropdown then dropdown:GenerateMenu() end
                end
                cursor=cursor+40
            elseif option.type=="execute" then
                flush()
                local button=UI.Button(content,value(option.name),240,function() executeSetting(option) end)
                local swatch
                if option.color then
                    swatch=CreateFrame("Frame",nil,content)
                    swatch:SetSize(22,22)
                    swatch:SetPoint("LEFT",button,"RIGHT",10,0)
                    swatch.fill=UI.Background(swatch,1,1,1,1)
                    UI.Border(swatch)
                end
                if option.disabled or swatch then
                    refresh[#refresh+1]=function()
                        local disabled = option.disabled and (value(option.disabled) and true or false) or false
                        if option.disabled then button:SetEnabled(not disabled) end
                        if swatch then
                            local c = value(option.color)
                            if c then swatch.fill:SetColorTexture(c.r, c.g, c.b, 1) end
                            if swatch.SetAlpha then swatch:SetAlpha(disabled and .45 or 1) end
                        end
                    end
                end
                button:SetPoint("TOPLEFT",8,-cursor)
                control(button,0,cursor)
                settingTooltip(button, option, value(option.desc))
                cursor=cursor+34
            elseif option.type=="range" then
                flush()
                local label=UI.InkText(content,value(option.name),"GameFontHighlight")
                label:SetPoint("TOPLEFT",8,-cursor-9)
                label:SetWidth(width-16)
                label:SetTextColor(.20,.12,.055)
                local offset=math.max(22, label:GetStringHeight()+12)
                local slider=CreateFrame("Frame",nil,content,"MinimalSliderWithSteppersTemplate")
                -- Leave room for the template's steppers and our own in-card value.
                slider:SetPoint("TOPLEFT",20,-cursor-offset); slider:SetWidth(width-96)
                control(slider,20,cursor+offset)
                local amount=UI.InkText(content,"","GameFontHighlightSmall")
                amount:SetPoint("TOPRIGHT",content,"TOPRIGHT",-8,-cursor-offset-2)
                amount:SetWidth(50)
                amount:SetJustifyH("RIGHT")
                slider.smartNavigationCanFocus=true
                for _,child in ipairs({slider.Slider,slider.Back,slider.Forward}) do child.smartNavigationIgnored=true end
                slider.OnSmartNavClick=function()
                    if value(option.disabled) then return end
                    if addon.Window and addon.Window.BeginSliderEdit then addon.Window:BeginSliderEdit(slider) end
                end
                slider.OnSmartNavDeselect=function()
                    if addon.Window and addon.Window.editSlider==slider then addon.Window:EndSliderEdit() end
                end
                slider.AdjustBy=function(_,direction)
                    if value(option.disabled) then return end
                    local current=option.get()
                    local steps=math.floor((current-option.min)/option.step+.5)+direction
                    local nextValue=math.max(option.min,math.min(option.max,option.min+steps*option.step))
                    if math.abs(nextValue-current)>option.step*.001 then slider:SetValue(nextValue) end
                end
                local updating=false
                slider:Init(option.get(),option.min,option.max,math.floor((option.max-option.min)/option.step+.5),{})
                slider:RegisterCallback("OnValueChanged",function(_,v)
                    if updating then return end
                    option.set(nil,v)
                    if not option.handlesUpdate then GatherLite:Trigger("settings:update") end
                    label:SetText(value(option.name))
                    amount:SetText(formatSliderValue(option.get(),option.step))
                    if preview then preview:Refresh() end
                end,slider)
                settingTooltip(slider.Slider, option, value(option.desc))
                refresh[#refresh+1]=function()
                    local current = option.get()
                    updating=true; slider:SetValue(current); updating=false
                    label:SetText(value(option.name))
                    amount:SetText(formatSliderValue(current,option.step))
                    if option.disabled then
                        local disabled = value(option.disabled) and true or false
                        if slider.SetEnabled then slider:SetEnabled(not disabled) end
                        local alpha = disabled and .48 or 1
                        if slider.SetAlpha then slider:SetAlpha(alpha) end
                        if label.SetAlpha then label:SetAlpha(alpha) end
                        amount:SetAlpha(alpha)
                    end
                end
                cursor=cursor+offset+28
            end
        end
        flush()
    end
    local cards = {}
    if group.sections then
        local cardWidth = preview and 532 or (group.fullWidth and 898 or 440)
        for i, section in ipairs(group.sections) do
            local index = group.fullWidth and 1 or (i-1)%2+1
            local card = CreateFrame("Frame",nil,scroll.content)
            card:SetWidth(cardWidth)
            UI.Background(card,.94,.87,.70,.65)
            UI.Border(card)
            UI.Section(card,section.name,cardWidth-20):SetPoint("TOPLEFT",10,-5)

            content=CreateFrame("Frame",nil,card)
            content:SetPoint("TOPLEFT",10,-40)
            width, originX, originY, cursor = cardWidth-20, (index-1)*458+10, 40, 0
            local first = #scroll.controls+1
            render(section.args)
            content:SetSize(width,math.max(1,cursor))
            card:SetHeight(cursor+48)
            cards[i] = { frame=card, visible=section.visible, first=first, last=#scroll.controls, index=index, y=0 }
        end
    else
        render(group.args)
        scroll.content:SetHeight(math.max(cursor,1))
    end
    scroll.Refresh=function(_, nativeSelection)
        for _,fn in ipairs(refresh) do fn(nativeSelection) end
        if preview and preview:IsVisible() then preview:Refresh() end
        if not group.sections then return end

        local columnY = { 0, 0 }
        for _, card in ipairs(cards) do
            local shown = not card.visible or card.visible()
            card.frame:SetShown(shown)
            if shown then
                local index = card.index
                local y = columnY[index]
                card.frame:ClearAllPoints()
                card.frame:SetPoint("TOPLEFT",(index-1)*458,-y)
                for j=card.first,card.last do
                    local control = scroll.controls[j]
                    control.settingsY = control.settingsY+y-card.y
                end
                card.y = y
                columnY[index] = y+card.frame:GetHeight()+16
            end
        end
        scroll.content:SetHeight(math.max(1,unpack(columnY)))
    end
    scroll:HookScript("OnShow",scroll.Refresh); scroll:Hide()
    return scroll
end

function UI.ProfileSettings(parent, group, name)
    local scroll = settingsScroll(parent, name)
    local options = group.args
    local function card(x, y, width, height)
        local panel = CreateFrame("Frame", nil, scroll.content)
        panel:SetPoint("TOPLEFT", x, -y)
        panel:SetSize(width, height)
        UI.Background(panel, .94, .87, .70, .65)
        UI.Border(panel)
        return panel
    end
    local function label(panel, text, x, y, font, width)
        local line = UI.InkText(panel, text, font)
        line:SetPoint("TOPLEFT", x, -y)
        if width then line:SetWidth(width) end
        return line
    end
    local function action(panel, option, width, x, y, row, column)
        local button = UI.Button(panel, value(option.name), width, function() executeSetting(option) end)
        button:SetPoint("TOPLEFT", x, -y)
        settingsControl(scroll, button, column, row)
        return button
    end

    local saved = card(8, 6, 760, 158)
    local active = label(saved, "", 18, 14, "GameFontNormalLarge", 724)
    label(saved, value(options.selection.name), 18, 52, "GameFontHighlightSmall")
    local dropdown = CreateFrame("DropdownButton", nil, saved, "WowStyle1DropdownTemplate")
    dropdown:SetSize(436, 30)
    dropdown:SetPoint("TOPLEFT", 18, -72)

    local function profileEntries()
        local entries = {}
        local current = GatherLite.db:GetCurrentProfile()
        for id, text in pairs(value(options.selection.values)) do
            if id == current then text = GatherLite:translate("settings.profiles.current", text) end
            entries[#entries + 1] = { id = id, text = text }
        end
        table.sort(entries, function(a, b) return a.id < b.id end)
        return entries
    end

    local function isSelected(id)
        return options.selection.get() == id
    end

    local function selectNative(id)
        options.selection.set(nil, id)
        scroll:Refresh(true)
    end

    dropdown:SetSelectionTranslator(function(selection) return selection.data end)
    dropdown:SetupMenu(function(_, root)
        for _, entry in ipairs(profileEntries()) do
            root:CreateRadio(entry.text, isSelected, selectNative, entry.id)
        end
    end)

    -- Controller navigation uses the window's private menu to avoid Blizzard's shared bindings.
    local function selectWithController(_, id)
        options.selection.set(nil, id)
        addon.Window:RefreshSettings()
    end

    dropdown.OnSmartNavClick = function()
        local entries = profileEntries()
        for _, entry in ipairs(entries) do
            entry.selected = isSelected(entry.id)
            entry.func = selectWithController
        end
        addon.Window:OpenChoiceMenu(dropdown, dropdown, entries, dropdown:GetWidth())
    end

    function scroll:UpdateDropdownInput()
        dropdown:EnableMouse(not (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() == true))
    end

    settingsControl(scroll, dropdown, 26, 78)
    local switch = action(saved, options.switch, 184, 466, 74, 78, 474)
    local copy = action(saved, options.copy, 210, 18, 116, 122, 26)
    local delete = action(saved, options.delete, 210, 238, 116, 122, 246)

    local create = card(8, 182, 466, 124)
    label(create, value(options.create.name), 18, 15, "GameFontNormal")
    local edit = CreateFrame("EditBox", nil, create, "InputBoxTemplate")
    edit:SetSize(288, 26)
    edit:SetPoint("TOPLEFT", 22, -44)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(50)
    local errorText = label(create, "", 18, 80, "GameFontHighlightSmall", 424)
    errorText:SetTextColor(.54, .12, .08)
    errorText:SetWordWrap(true)
    local function save()
        local text = edit:GetText()
        local valid = options.create.validate(nil, text)
        if valid ~= true then errorText:SetText(valid); return end
        options.create.set(nil, text)
        edit:SetText("")
        edit:ClearFocus()
        errorText:SetText("")
        addon.Window:RefreshSettings()
    end
    local submit = UI.Button(create, GatherLite:translate("settings.profiles.add"), 106, save)
    submit:SetPoint("LEFT", edit, "RIGHT", 10, 0)
    edit:SetScript("OnEnterPressed", save)
    edit:SetScript("OnEscapePressed", function() edit:ClearFocus() end)
    edit:SetScript("OnTextChanged", function() errorText:SetText("") end)
    edit.OnSmartNavClick = function() edit:SetFocus() end
    edit.smartNavigationCanFocus = true
    settingsControl(scroll, edit, 30, 226)
    settingsControl(scroll, submit, 328, 226)

    local reset = card(490, 182, 278, 124)
    local resetHint = label(reset, GatherLite:translate("settings.profiles.confirm_reset"), 18, 17,
        "GameFontHighlightSmall", 242)
    resetHint:SetWordWrap(true)
    action(reset, options.reset, 242, 18, 64, 246, 508)

    scroll.content:SetHeight(318)
    function scroll:Refresh(nativeSelection)
        active:SetText(value(options.current.name))
        self:UpdateDropdownInput()
        if not nativeSelection then dropdown:GenerateMenu() end
        switch:SetEnabled(not value(options.switch.disabled))
        copy:SetEnabled(not value(options.copy.disabled))
        delete:SetEnabled(not value(options.delete.disabled))
    end
    scroll:HookScript("OnShow", scroll.Refresh)
    scroll:Hide()
    return scroll
end
