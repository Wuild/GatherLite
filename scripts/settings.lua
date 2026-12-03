local name, _GatherLite = ...

local GFrame = LibStub("GatherLiteFrame");

local function refreshMinimapPinLayout()
    local minimap = GatherLite.modules.Minimap
    if not minimap or not minimap.ApplyLayout then return end
    for _, frame in pairs(GFrame.usedFrames) do
        if frame.type == "minimap" then minimap.ApplyLayout(frame) end
    end
end

local function mapTrackingOptions(target)
    local group = {
        type = "group", name = GatherLite:translate("tracking"),
        inline = true, order = 8, args = {},
    }
    for order, kind in ipairs({ "mining", "herbalism", "containers", "fishing" }) do
        local nodeType = kind
        group.args[nodeType] = {
            name = GatherLite:translate(nodeType == "fishing" and "fish" or nodeType),
            type = "toggle", order = order, width = "full",
            set = function(_, value) GatherLite:SetNodeTracking(target, nodeType, value) end,
            get = function() return GatherLite:GetNodeTracking(target, nodeType) end,
        }
    end
    return group
end

local function hudSettings(profile, title, module, order, circular)
    local function options() return GatherLite.db.profile[profile] end
    local function label(key) return GatherLite:translate("settings.hud." .. key) end
    local function range(key, min, max, step, position)
        return {
            name = function() return label(key) end,
            type = "range", min = min, max = max, step = step, order = position, width = "full",
            set = function(_, value) options()[key] = value end,
            get = function() return options()[key] end,
        }
    end
    local function toggle(key, position, description)
        return {
            name = function() return label(key) end,
            desc = description and function() return label(key .. ".description") end,
            type = "toggle", order = position, width = "full",
            set = function(_, value)
                options()[key] = value
                GatherLite:Trigger("settings:update")
            end,
            get = function() return options()[key] end,
        }
    end
    local args = {
        enabled = toggle("enabled", 1, true),
        mirrorMinimap = toggle("mirrorMinimap", 1.5, true),
        move = {
            name = function() return label("move") end,
            type = "execute", order = 2, width = "full",
            func = function() GatherLite.modules[module]:ToggleMove() end,
        },
        reset = {
            name = function() return label("reset") end,
            type = "execute", order = 3, width = "full",
            func = function()
                local defaults = _GatherLite.configsDefaults.profile[profile]
                options().x, options().y = defaults.x, defaults.y
                GatherLite:Trigger("settings:update")
            end,
        },
        range = range("range", 50, 600, 25, 4),
        pinSize = range("pinSize", 8, 32, 1, 5.875),
        opacity = range("opacity", 0.2, 1, 0.1, 6),
        tracking = mapTrackingOptions(profile),
        visibility = {
            name = function() return label("visibility") end,
            type = "group", inline = true, order = 9,
            args = {
                hideInInstances = toggle("hideInInstances", 1),
                hideInCombat = toggle("hideInCombat", 2),
                hideOnWorldMap = toggle("hideOnWorldMap", 3),
            },
        },
    }
    args.tracking.name = function() return label("independent_tracking") end

    if circular then
        args.circleSize = range("circleSize", 160, 500, 10, 5)
        args.showRoute = toggle("showRoute", 7)
    else
        args.width = range("width", 240, 700, 10, 5)
        args.width.disabled = function() return options().fullWidth == true end
        args.fullWidth = toggle("fullWidth", 5.5)
        args.height = range("height", 16, 48, 1, 5.75)
        args.backgroundOpacity = range("backgroundOpacity", 0, 1, 0.1, 7.5)
        args.showBorder = toggle("showBorder", 7.75)
        args.backgroundColor = {
            name = function() return label("backgroundColor") end,
            color = function() return options().backgroundColor end,
            type = "execute", order = 7, width = "full",
            func = function()
                local picker = ColorPickerFrame
                if not picker or not picker.SetupColorPickerAndShow then return end
                local color = options().backgroundColor
                local r, g, b = color.r, color.g, color.b
                local function setColor(red, green, blue)
                    color.r, color.g, color.b = red, green, blue
                    GatherLite.modules[module]:UpdateAppearance()
                    if _GatherLite.Window then _GatherLite.Window:RefreshSettings() end
                end
                picker:Hide()
                picker:SetFrameStrata("FULLSCREEN_DIALOG")
                picker:SetupColorPickerAndShow({
                    r = r, g = g, b = b,
                    swatchFunc = function() setColor(picker:GetColorRGB()) end,
                    cancelFunc = function() setColor(r, g, b) end,
                })
            end,
        }
    end
    return { name = function() return GatherLite:translate(title) end,
        type = "group", order = order, args = args }
end

local tracking = {
    skillFilterHeader = {
        name = function()
            return GatherLite:translate("settings.tracking.skill_filter")
        end,
        type = "header",
        order = -3,
    },
    hideAboveSkill = {
        name = function()
            return GatherLite:translate("settings.tracking.hide_above_skill")
        end,
        desc = function()
            return GatherLite:translate("settings.tracking.hide_above_skill.description")
        end,
        type = "toggle",
        width = "full",
        order = -2,
        set = function(_, val)
            GatherLite.db.char.skillFilter = GatherLite.db.char.skillFilter or {}
            GatherLite.db.char.skillFilter.hideAboveSkill = val
            GatherLite:Trigger("settings:update")
        end,
        get = function()
            local filter = GatherLite.db and GatherLite.db.char and GatherLite.db.char.skillFilter
            return filter and filter.hideAboveSkill == true or false
        end,
    },
    hideGreyNodes = {
        name = function()
            return GatherLite:translate("settings.tracking.hide_grey")
        end,
        desc = function()
            return GatherLite:translate("settings.tracking.hide_grey.description")
        end,
        type = "toggle",
        width = "full",
        order = -1,
        set = function(_, val)
            GatherLite.db.char.skillFilter = GatherLite.db.char.skillFilter or {}
            GatherLite.db.char.skillFilter.hideGreyNodes = val
            GatherLite:Trigger("settings:update")
        end,
        get = function()
            local filter = GatherLite.db and GatherLite.db.char and GatherLite.db.char.skillFilter
            return filter and filter.hideGreyNodes == true or false
        end,
    },
    header = {
        name = function()
            return GatherLite:translate("mining");
        end,
        type = "header",
        order = 0,
    }
}

local function checkAllIgnored(type)
    local ignored = false
    for index, object in pairs(_GatherLite.nodeDB) do
        if object.type == type and GatherLite:IsIgnored(object.id[1]) then
            ignored = true
        end
    end
    return ignored
end

tracking["toggleOres"] = {
    name = function()
        return GatherLite:translate("settings.tracking.toggle_all_ores");
    end,
    type = "toggle",
    width = "full",
    order = 0,
    set = function(info, val)

        local ignored = checkAllIgnored("ore")

        for index, object in pairs(_GatherLite.nodeDB) do
            if object.type == "ore" then
                GatherLite:SetIgnored(object, not ignored)
            end
        end
        GatherLite:Trigger("settings:update")
    end,
    get = function(info)
        return not checkAllIgnored("ore")
    end
}

for index, object in pairs(_GatherLite.nodeDB) do
    if object.type == "ore" then
        tracking["node_" .. index] = {
            name = function()
                return GatherLite:translate("node." .. object.name);
            end,
            type = "toggle",
            order = 2,
            set = function(info, val)
                GatherLite:SetIgnored(object, not GatherLite:IsIgnored(object.id[1]))
                GatherLite:Trigger("settings:update")
            end,
            get = function(info)
                return not GatherLite:IsIgnored(object.id[1])
            end
        }
    end
end

tracking["header2"] = {
    name = function()
        return GatherLite:translate("herbalism");
    end,
    type = "header",
    order = 3,
}

tracking["toggleHerbs"] = {
    name = function()
        return GatherLite:translate("settings.tracking.toggle_all_herbs");
    end,
    type = "toggle",
    width = "full",
    order = 4,
    set = function(info, val)

        local ignored = checkAllIgnored("herb")

        for index, object in pairs(_GatherLite.nodeDB) do
            if object.type == "herb" then
                GatherLite:SetIgnored(object, not ignored)
            end
        end
        GatherLite:Trigger("settings:update")
    end,
    get = function(info)
        return not checkAllIgnored("herb")
    end
}

for index, object in pairs(_GatherLite.nodeDB) do
    if object.type == "herb" then
        tracking["node_" .. index] = {
            name = function()
                return GatherLite:translate("node." .. object.name);
            end,
            type = "toggle",
            order = 5,
            set = function(info, val)
                GatherLite:SetIgnored(object, not GatherLite:IsIgnored(object.id[1]))
                GatherLite:Trigger("settings:update")
            end,
            get = function(info)
                return not GatherLite:IsIgnored(object.id[1])
            end
        }
    end
end

tracking["header3"] = {
    name = function()
        return GatherLite:translate("containers");
    end,
    type = "header",
    order = 6,
}

tracking["toggleContainers"] = {
    name = function()
        return GatherLite:translate("settings.tracking.toggle_all_containers");
    end,
    type = "toggle",
    width = "full",
    order = 7,
    set = function(info, val)

        local ignored = checkAllIgnored("container")

        for index, object in pairs(_GatherLite.nodeDB) do
            if object.type == "container" then
                GatherLite:SetIgnored(object, not ignored)
            end
        end
        GatherLite:Trigger("settings:update")
    end,
    get = function(info)
        return not checkAllIgnored("container")
    end
}

for index, object in pairs(_GatherLite.nodeDB) do
    if object.type == "container" then
        tracking["node_" .. index] = {
            name = function()
                return GatherLite:translate("node." .. object.name);
            end,
            type = "toggle",
            order = 8,
            set = function(info, val)
                GatherLite:SetIgnored(object, not GatherLite:IsIgnored(object.id[1]))
                GatherLite:Trigger("settings:update")
            end,
            get = function(info)
                return not GatherLite:IsIgnored(object.id[1])
            end
        }
    end
end

_GatherLite.SettingsOptions = {
    type = "group",
    childGroups = "tab",
    args = {
        tracking = {
            name = function()
                return GatherLite:translate("settings.tracking");
            end,
            type = "group",
            order = 1,
            args = tracking
        },
        general = {
            name = function()
                return GatherLite:translate("settings.general");
            end,
            type = "group",
            order = 1,
            args = {

                nodeheader = {
                    name = function()
                        return GatherLite:translate("settings.node");
                    end,
                    type = "header",
                    order = 1,
                },

                predefined = {
                    name = function()
                        return GatherLite:translate("settings.node.predefined");
                    end,
                    type = "toggle",
                    order = 4,
                    width = "full",
                    set = function(info, val)
                        GatherLite.db.global.usePredefined = val;
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function(info)
                        return GatherLite.db.global.usePredefined
                    end
                },

                nodeMinimap = {
                    name = function()
                        return GatherLite:translate("settings.node.minimap");
                    end,
                    type = "toggle",
                    order = 2,
                    width = "full",
                    set = function(info, val)
                        GatherLite.db.profile.minimap.enabled = val;
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function(info)
                        return GatherLite.db.profile.minimap.enabled;
                    end
                },

                nodeWorldmap = {
                    name = function()
                        return GatherLite:translate("settings.node.worldmap");
                    end,
                    type = "toggle",
                    order = 2,
                    width = "full",
                    set = function(info, val)
                        GatherLite.db.profile.worldmap.enabled = val;
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function(info)
                        return GatherLite.db.profile.worldmap.enabled;
                    end
                },

                header = {
                    name = function()
                        return GatherLite:translate("settings.general");
                    end,
                    type = "header",
                    order = 5,
                },
                minimap = {
                    name = function()
                        return GatherLite:translate("settings.general.minimap");
                    end,
                    type = "toggle",
                    order = 6,
                    set = function(info, val)
                        GatherLite.db.profile.minimapIcon.hide = not val;
                        if GatherLite.db.profile.minimapIcon.hide then
                            GatherLite.minimap:Hide("GatherLiteMinimapIcon");
                        else
                            GatherLite.minimap:Show("GatherLiteMinimapIcon");
                        end
                    end,
                    get = function(info)
                        return not GatherLite.db.profile.minimapIcon.hide
                    end
                },
                Spacer_1 = {
                    type = "description",
                    order = 7,
                    name = " ",
                    fontSize = "large",
                },

            }
        },
        worldmap = {
            name = function()
                return GatherLite:translate("settings.map");
            end,
            type = "group",
            order = 2,
            args = {
                tracking = mapTrackingOptions("worldmap"),
                neighbors = {
                    name = function() return GatherLite:translate("settings.map.neighbors") end,
                    desc = function() return GatherLite:translate("settings.map.neighbors.description") end,
                    type = "toggle", order = 5, width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.worldmap.neighbors = value
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.worldmap.neighbors end,
                },
                zoneTooltip = {
                    name = function() return GatherLite:translate("settings.map.zone_tooltip") end,
                    type = "toggle",
                    order = 4,
                    width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.worldmap.zoneTooltip = value
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.worldmap.zoneTooltip end,
                },
                header = {
                    name = function()
                        return GatherLite:translate("settings.map");
                    end,
                    type = "header",
                    order = 1,
                },
                loot = {
                    name = function()
                        return GatherLite:translate("settings.map.loot");
                    end,
                    type = "toggle",
                    order = 3,
                    width = "full",
                    set = function(info, val)
                        GatherLite.db.profile.worldmap.loot = val;
                    end,
                    get = function(info)
                        return GatherLite.db.profile.worldmap.loot
                    end
                },
                sliders = {
                    type = "group",
                    name = "",
                    inline = true,
                    order = 5,
                    args = {
                        iconSize = {
                            name = function()
                                return GatherLite:translate("settings.map.size");
                            end,
                            type = "range",
                            min = 4,
                            max = 30,
                            step = .1,
                            order = 5,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.worldmap.size = val;
                                for i, frame in ipairs(GFrame.allFrames) do
                                    if frame.type == "worldmap" then
                                        frame:SetSize(val, val)
                                    end
                                end
                            end,
                            get = function(info)
                                return GatherLite.db.profile.worldmap.size
                            end
                        },
                        openMapPinZoom = {
                            name = function() return GatherLite:translate("settings.map.openmap_pin_zoom") end,
                            hidden = function() return not (OpenMapAPI and OpenMapAPI.major == 1) end,
                            type = "range", min = 1, max = 16, step = 1, order = 7, width = "full",
                            set = function(_, value) GatherLite.db.profile.worldmap.openMapPinZoom = value end,
                            get = function() return GatherLite.db.profile.worldmap.openMapPinZoom end,
                        },
                        iconOpacity = {
                            name = function()
                                return GatherLite:translate("settings.map.opacity");
                            end,
                            type = "range",
                            min = 0.1,
                            step = 0.1,
                            max = 1.0,
                            order = 6,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.worldmap.opacity = val;
                                for i, frame in ipairs(GFrame.allFrames) do
                                    if frame.type == "worldmap" then
                                        frame:SetAlpha(val)
                                    end
                                end
                            end,
                            get = function(info)
                                return GatherLite.db.profile.worldmap.opacity
                            end
                        }
                    }
                }
            }
        },
        minimap = {
            name = function()
                return GatherLite:translate("settings.minimap");
            end,
            type = "group",
            order = 3,
            args = {
                tracking = mapTrackingOptions("minimap"),
                hideNearbyNodes = {
                    name = function() return GatherLite:translate("settings.minimap.hide_nearby") end,
                    desc = function() return GatherLite:translate("settings.minimap.hide_nearby.description") end,
                    type = "toggle",
                    order = 5,
                    width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.hideNearbyNodes = value
                        if value then
                            GatherLite.db.profile.minimap.nearbyCircles = false
                            GatherLite.db.profile.minimap.ringMarkers = false
                        end
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.hideNearbyNodes == true end,
                },
                nearbyCircles = {
                    name = function() return GatherLite:translate("settings.minimap.nearby_circles") end,
                    desc = function() return GatherLite:translate("settings.minimap.nearby_circles.description") end,
                    type = "toggle",
                    order = 4,
                    width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.nearbyCircles = value
                        if value then
                            GatherLite.db.profile.minimap.hideNearbyNodes = false
                            GatherLite.db.profile.minimap.ringMarkers = false
                        end
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.nearbyCircles == true end,
                },
                ringMarkers = {
                    name = function() return GatherLite:translate("settings.minimap.ring_markers") end,
                    desc = function() return GatherLite:translate("settings.minimap.ring_markers.description") end,
                    type = "toggle",
                    order = 4.5,
                    width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.ringMarkers = value
                        if value then
                            GatherLite.db.profile.minimap.hideNearbyNodes = false
                            GatherLite.db.profile.minimap.nearbyCircles = false
                        end
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.ringMarkers == true end,
                },
                ringDifficultyColors = {
                    name = function() return GatherLite:translate("settings.minimap.ring_difficulty") end,
                    desc = function() return GatherLite:translate("settings.minimap.ring_difficulty.description") end,
                    disabled = function() return GatherLite.db.profile.minimap.ringMarkers ~= true end,
                    type = "toggle",
                    order = 4.6,
                    width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.ringDifficultyColors = value
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.ringDifficultyColors == true end,
                },
                ringShowIcon = {
                    name = function() return GatherLite:translate("settings.minimap.ring_icon") end,
                    desc = function() return GatherLite:translate("settings.minimap.ring_icon.description") end,
                    disabled = function() return GatherLite.db.profile.minimap.ringMarkers ~= true end,
                    type = "toggle",
                    order = 4.7,
                    width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.ringShowIcon = value
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.ringShowIcon ~= false end,
                },
                ringCustomColor = {
                    name = function() return GatherLite:translate("settings.minimap.ring_custom_color") end,
                    desc = function() return GatherLite:translate("settings.minimap.ring_custom_color.description") end,
                    disabled = function() return GatherLite.db.profile.minimap.ringMarkers ~= true end,
                    type = "toggle", order = 4.8, width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.ringCustomColor = value
                        refreshMinimapPinLayout()
                    end,
                    get = function() return GatherLite.db.profile.minimap.ringCustomColor == true end,
                },
                ringColor = {
                    name = function() return GatherLite:translate("settings.minimap.ring_color") end,
                    color = function() return GatherLite.db.profile.minimap.ringColor end,
                    disabled = function()
                        local minimap = GatherLite.db.profile.minimap
                        return minimap.ringMarkers ~= true or minimap.ringCustomColor ~= true
                    end,
                    type = "execute", order = 4.9, width = "full",
                    func = function()
                        local picker = ColorPickerFrame
                        if not picker or not picker.SetupColorPickerAndShow then return end
                        local color = GatherLite.db.profile.minimap.ringColor
                        local r, g, b = color.r, color.g, color.b
                        local function setColor(red, green, blue)
                            color.r, color.g, color.b = red, green, blue
                            refreshMinimapPinLayout()
                            if _GatherLite.Window then _GatherLite.Window:RefreshSettings() end
                        end
                        picker:Hide()
                        picker:SetFrameStrata("FULLSCREEN_DIALOG")
                        picker:SetupColorPickerAndShow({
                            r = r, g = g, b = b,
                            swatchFunc = function() setColor(picker:GetColorRGB()) end,
                            cancelFunc = function() setColor(r, g, b) end,
                        })
                    end,
                },
                routeColor = {
                    name = function() return GatherLite:translate("settings.minimap.route_color") end,
                    desc = function() return GatherLite:translate("settings.minimap.route_color.description") end,
                    type = "execute", order = 5.1, width = "full",
                    func = function()
                        local picker = ColorPickerFrame
                        if not picker or not picker.SetupColorPickerAndShow then return end
                        local color = GatherLite.db.profile.minimap.routeColor
                        local r, g, b = color.r, color.g, color.b
                        local function setColor(red, green, blue)
                            color.r, color.g, color.b = red, green, blue
                        end
                        picker:Hide()
                        picker:SetFrameStrata("FULLSCREEN_DIALOG")
                        picker:SetupColorPickerAndShow({
                            r = r, g = g, b = b,
                            swatchFunc = function() setColor(picker:GetColorRGB()) end,
                            cancelFunc = function() setColor(r, g, b) end,
                        })
                    end,
                },
                tooltips = {
                    name = function() return GatherLite:translate("settings.minimap.tooltips") end,
                    type = "toggle", order = 5.5, width = "full",
                    set = function(_, value)
                        GatherLite.db.profile.minimap.tooltips = value
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.tooltips ~= false end,
                },
                showLabels = {
                    name = function() return GatherLite:translate("settings.minimap.show_labels") end,
                    desc = function() return GatherLite:translate("settings.minimap.show_labels.description") end,
                    type = "toggle",
                    order = 5.25,
                    width = "full",
                    set = function(_, value)
                        local minimap = GatherLite.db.profile.minimap
                        minimap.showLabels = value
                        if value and minimap.hideNearbyNodes == true then
                            minimap.hideNearbyNodes = false
                            minimap.nearbyCircles = false
                            minimap.ringMarkers = true
                        end
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function() return GatherLite.db.profile.minimap.showLabels == true end,
                },
                header = {
                    name = function()
                        return GatherLite:translate("settings.minimap");
                    end,
                    type = "header",
                    width = "full",
                    order = 1,
                },
                edge = {
                    name = function()
                        return GatherLite:translate("settings.minimap.edge");
                    end,
                    type = "toggle",
                    order = 2,
                    width = "full",
                    set = function(info, val)
                        GatherLite.db.profile.minimap.edge = val;
                        GatherLite:Trigger("settings:update")
                    end,
                    get = function(info)
                        return GatherLite.db.profile.minimap.edge
                    end
                },
                loot = {
                    name = function()
                        return GatherLite:translate("settings.minimap.loot");
                    end,
                    type = "toggle",
                    order = 3,
                    width = "full",
                    set = function(info, val)
                        GatherLite.db.profile.minimap.loot = val;
                    end,
                    get = function(info)
                        return GatherLite.db.profile.minimap.loot
                    end
                },
                sliders = {
                    type = "group",
                    name = "",
                    inline = true,
                    order = 6,
                    args = {
                        nodeRange = {
                            name = function()
                                return GatherLite:translate("settings.minimap.threshold", GatherLite.db.profile.minimap.range);
                            end,
                            type = "range",
                            min = 200,
                            max = 1000,
                            step = 1,
                            order = 4,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.minimap.range = val;
                                GatherLite:Trigger("settings:update")
                            end,
                            get = function(info)
                                return GatherLite.db.profile.minimap.range
                            end
                        },
                        iconSize = {
                            name = function()
                                return GatherLite:translate("settings.minimap.size");
                            end,
                            type = "range",
                            min = 4,
                            max = 30,
                            step = .1,
                            order = 5,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.minimap.size = val;
                                local applyLayout = GatherLite.modules.Minimap and GatherLite.modules.Minimap.ApplyLayout
                                for i, frame in ipairs(GFrame.allFrames) do
                                    if frame.type == "minimap" then
                                        if applyLayout then applyLayout(frame) else frame:SetSize(val, val) end
                                    end
                                end
                            end,
                            get = function(info)
                                return GatherLite.db.profile.minimap.size
                            end
                        },
                        ringSize = {
                            name = function()
                                return GatherLite:translate("settings.minimap.ring_size");
                            end,
                            disabled = function() return GatherLite.db.profile.minimap.ringMarkers ~= true end,
                            type = "range",
                            min = 8,
                            max = 40,
                            step = 1,
                            order = 5.5,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.minimap.ringSize = val;
                                local applyLayout = GatherLite.modules.Minimap and GatherLite.modules.Minimap.ApplyLayout
                                if not applyLayout then return end
                                for i, frame in ipairs(GFrame.allFrames) do
                                    if frame.type == "minimap" then applyLayout(frame) end
                                end
                            end,
                            get = function(info)
                                return GatherLite.db.profile.minimap.ringSize or 18
                            end
                        },
                        iconOpacity = {
                            name = function()
                                return GatherLite:translate("settings.minimap.opacity");
                            end,
                            type = "range",
                            min = 0.1,
                            step = 0.1,
                            max = 1.0,
                            order = 6,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.minimap.opacity = val;
                                for i, frame in ipairs(GFrame.allFrames) do
                                    if frame.type == "minimap" then
                                        frame:SetAlpha(val)
                                    end
                                end
                            end,
                            get = function(info)
                                return GatherLite.db.profile.minimap.opacity
                            end
                        },
                        ringOpacity = {
                            name = function() return GatherLite:translate("settings.minimap.ring_opacity") end,
                            disabled = function() return GatherLite.db.profile.minimap.ringMarkers ~= true end,
                            type = "range", min = 0, max = 1, step = 0.05, order = 6.5, width = "full",
                            set = function(_, value)
                                GatherLite.db.profile.minimap.ringOpacity = value
                                refreshMinimapPinLayout()
                            end,
                            get = function() return GatherLite.db.profile.minimap.ringOpacity or 1 end,
                        },
                        routeOpacity = {
                            name = function() return GatherLite:translate("settings.minimap.route_opacity") end,
                            type = "range", min = 0.1, max = 1, step = 0.05, order = 6.6, width = "full",
                            set = function(_, value) GatherLite.db.profile.minimap.routeOpacity = value end,
                            get = function() return GatherLite.db.profile.minimap.routeOpacity or 1 end,
                        },
                        iconRange = {
                            name = function()
                                return GatherLite:translate("settings.minimap.range", GatherLite.db.profile.minimap.distance);
                            end,
                            desc = function()
                                return GatherLite:translate("settings.minimap.range.description");
                            end,
                            type = "range",
                            min = 0,
                            max = 200,
                            step = 1,
                            order = 7,
                            width = "full",
                            set = function(info, val)
                                GatherLite.db.profile.minimap.distance = val;
                                GatherLite:Trigger("settings:update")
                            end,
                            get = function(info)
                                return GatherLite.db.profile.minimap.distance
                            end
                        }
                    }
                }
            }
        },
        hud = hudSettings("hud", "settings.hud", "HUD", 4, false),
        circularHUD = hudSettings("circularHUD", "settings.circular_hud", "CircularHUD", 4.5, true),
        debugging = {
            name = function()
                return GatherLite:translate("settings.debugging");
            end,
            type = "group",
            order = 6,
            args = {
                resetOnboarding = {
                    name = function() return GatherLite:translate("settings.debugging.reset_onboarding") end, type = "execute", order = 4,
                    desc = function() return GatherLite:translate("settings.debugging.reset_onboarding.description") end,
                    func = function()
                        GatherLite.db.global.controlsGuideSeen=nil
                        if _GatherLite.Window then _GatherLite.Window:ShowFirstLogin() end
                    end,
                },
                enabled = {
                    name = function() return GatherLite:translate("settings.debugging.enable") end,
                    type = "toggle",
                    order = 3,
                    set = function(info, val)
                        GatherLite.db.global.debug.enabled = val;
                    end,
                    get = function(info)
                        return GatherLite.db.global.debug.enabled
                    end
                },

                debugging = {
                    type = "group",
                    name = function() return GatherLite:translate("settings.debugging") end,
                    inline = true,
                    order = 7,
                    args = {
                        nodes = {
                            name = function() return GatherLite:translate("settings.debugging.nodes") end,
                            type = "toggle",
                            order = 3,
                            set = function(info, val)
                                GatherLite.db.global.debug.types[_GatherLite.DEBUG_NODE] = val;
                            end,
                            get = function(info)
                                return GatherLite.db.global.debug.types[_GatherLite.DEBUG_NODE]
                            end
                        },
                        frames = {
                            name = function() return GatherLite:translate("settings.debugging.frames") end,
                            type = "toggle",
                            order = 3,
                            set = function(info, val)
                                GatherLite.db.global.debug.types[_GatherLite.DEBUG_FRAME] = val;
                            end,
                            get = function(info)
                                return GatherLite.db.global.debug.types[_GatherLite.DEBUG_FRAME]
                            end
                        },
                        p2p = {
                            name = function()
                                return "p2p"
                            end,
                            type = "toggle",
                            order = 3,
                            set = function(info, val)
                                GatherLite.db.global.debug.types[_GatherLite.DEBUG_P2P] = val;
                            end,
                            get = function(info)
                                return GatherLite.db.global.debug.types[_GatherLite.DEBUG_P2P]
                            end
                        },
                    }
                },
            }
        },
    }
}

local function profileValues()
    local values = {}
    for _, name in ipairs(GatherLite.db:GetProfiles()) do values[name] = name end
    return values
end

local selectedProfile
local function getSelectedProfile()
    local current = GatherLite.db:GetCurrentProfile()
    local values = profileValues()
    if not values[selectedProfile] then selectedProfile = current end
    return selectedProfile
end

local function canUseOtherProfile()
    return getSelectedProfile() ~= GatherLite.db:GetCurrentProfile()
end

local function validateProfileName(_, value)
    local name = value:match("^%s*(.-)%s*$")
    if name == "" or strlenutf8(name) > 50 or name:find("[%c|]") then
        return GatherLite:translate("settings.profiles.invalid")
    end
    if profileValues()[name] then return GatherLite:translate("settings.profiles.exists") end
    return true
end

local function profileLabel(key)
    return function() return GatherLite:translate("settings.profiles." .. key) end
end

_GatherLite.SettingsOptions.args.profiles = {
    type = "group", name = profileLabel("title"), order = 7,
    args = {
        current = {
            type = "description", order = 1, width = "full",
            name = function()
                return GatherLite:translate("settings.profiles.current", GatherLite.db:GetCurrentProfile())
            end,
        },
        create = {
            type = "input", name = profileLabel("create"), order = 2, width = "full",
            get = function() return "" end,
            validate = validateProfileName,
            set = function(_, value)
                local name = value:match("^%s*(.-)%s*$")
                selectedProfile = name
                GatherLite.db:SetProfile(name)
            end,
        },
        selection = {
            type = "select", name = profileLabel("selection"), order = 3, width = "full",
            values = profileValues, get = getSelectedProfile,
            set = function(_, value) selectedProfile = value end,
        },
        switch = {
            type = "execute", name = profileLabel("switch"), order = 4,
            disabled = function() return not canUseOtherProfile() end,
            func = function() GatherLite.db:SetProfile(getSelectedProfile()) end,
        },
        copy = {
            type = "execute", name = profileLabel("copy"), order = 5,
            disabled = function() return not canUseOtherProfile() end,
            confirm = profileLabel("confirm_copy"),
            func = function() GatherLite.db:CopyProfile(getSelectedProfile()) end,
        },
        reset = {
            type = "execute", name = profileLabel("reset"), order = 6,
            confirm = profileLabel("confirm_reset"),
            func = function() GatherLite.db:ResetProfile() end,
        },
        delete = {
            type = "execute", name = profileLabel("delete"), order = 7,
            disabled = function() return not canUseOtherProfile() end,
            confirm = profileLabel("confirm_delete"),
            func = function()
                GatherLite.db:DeleteProfile(getSelectedProfile())
                if _GatherLite.Window then _GatherLite.Window:RefreshSettings() end
                LibStub("AceConfigRegistry-3.0"):NotifyChange("GatherLite")
            end,
        },
    },
}

-- Keep the Blizzard launcher and expose the same profile options there.
function GatherLite:RegisterSettingsLauncher()
    LibStub("AceConfig-3.0"):RegisterOptionsTable("GatherLite", {
        type = "group",
        name = "GatherLite",
        args = {
            profiles = _GatherLite.SettingsOptions.args.profiles,
            openSettings = {
                type = "execute",
                name = GatherLite:translate("window.action.open_settings"),
                desc = "Open the GatherLite window to configure your gathering preferences.",
                order = 1,
                width = "full",
                func = function()
                    local window = _GatherLite.Window
                    if window and window:ShowSettings() and SettingsPanel then HideUIPanel(SettingsPanel) end
                end,
            },
        },
    })
    LibStub("AceConfigDialog-3.0"):AddToBlizOptions("GatherLite", "GatherLite")
end
