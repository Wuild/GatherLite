-- Run from the repository root with Lua 5.1: lua tools/test_compat.lua
local tests = 0
local function check(value, message)
    assert(value, message)
    tests = tests + 1
end

local addon = { name = "GatherLite", version = "test", DEBUG_NODE = 2 }
assert(loadfile("scripts/compat.lua"))("GatherLite", addon)
local API = addon.API
local secret = setmetatable({}, {
    __tostring = function() error("secret inspected") end,
    __index = function() error("secret inspected") end,
    __concat = function() error("secret inspected") end,
})
issecretvalue = function(value) return rawequal(value, secret) end

local spellNames = { [2575] = "Mining", [2576] = "Mining", [2366] = "Herbalism", [3365] = "Opening", [1804] = "Pick Lock" }
C_Spell = { GetSpellName = function(id) return spellNames[id] end }
check(API.GetSpellName(2575) == "Mining", "modern spell API")
check(API.GetSpellName(secret) == nil, "restricted spell ignored")

C_SkillInfo = {
    GetNumSkillLines = function() return 2 end,
    GetSkillLineInfo = function(i)
        if i == 1 then return { name = "Professions", isHeader = true } end
        return { name = "Mining", rank = 50, modifier = 5 }
    end,
}
check(API.GetProfessionLevel("MINING") == 55, "Forever skill rank plus modifier")
C_SkillInfo.GetSkillLineInfoByID = function(id)
    if id == 182 then return { name = "Herbalism", rank = 75, modifier = 15 } end
end
check(API.GetProfessionLevel("Herbalism") == 90, "collapsed profession by ID")
check(API.GetProfessionLevel(secret) == 0, "restricted profession ignored")
C_SkillInfo = nil
check(API.GetProfessionLevel("Mining") == 0, "missing skill API")

local position = { 0.5, 0.5, 1429 }
local HBD = {
    GetPlayerZonePosition = function() return unpack(position) end,
    GetWorldCoordinatesFromZone = function(_, x, y) return x * 1000, y * 1000, 0 end,
}
local locale = {}
local libraries = {
    ["HereBeDragons-2.0"] = HBD,
    ["HereBeDragons-Pins-2.0"] = {},
    ["GatherLiteFrame"] = {},
    ["Semver"] = {},
    ["AceLocale-3.0"] = { GetLocale = function() return locale end, NewLocale = function() return locale end },
    ["LibDataBroker-1.1"] = { NewDataObject = function(_, _, obj) return obj end },
}
LibStub = function(name) return assert(libraries[name], name) end
CreateFrame = function() return {} end
GatherLite = { db = { global = { usePredefined = false, nodes = { mining = {}, herbalism = {}, containers = {}, fishing = {} } } } }
GatherLite.SendMessage = function() end
GatherLite.Trigger = function() end
UIDropDownMenu_Initialize = function() end
assert(loadfile("scripts/locales/enUS.lua"))("GatherLite", addon)
assert(loadfile("scripts/nodes.lua"))("GatherLite", addon)
C_Spell = nil
assert(loadfile("scripts/methods.lua"))("GatherLite", addon)
assert(loadfile("scripts/main.lua"))("GatherLite", addon)
check(true, "addon methods load without any spell lookup API")
C_Spell = { GetSpellName = function(id) return spellNames[id] end }
check(GatherLite:findSpellType(2575) == "mining", "direct spell ID")
check(GatherLite:findSpellType(2576) == "mining", "higher gathering rank")
check(GatherLite:findSpellType(999) == nil, "uncached spell name")
check(GatherLite:findSpellType(secret) == nil, "restricted event spell")

local now, inInstance, lootItems = 100, false, 0
GetTime = function() return now end
IsInInstance = function() return inInstance end
date = os.date
GetNumLootItems = function() return lootItems end
GetLootSlotInfo = function() return 1, "Copper Ore", 2, nil, 1, false, false end
GetLootSlotType = function() return 1 end
GetLootSlotLink = function() return "item:2770" end
local function event(name, ...) GatherLite:EventHandler(name, ...) end
local function sent(guid) event("UNIT_SPELLCAST_SENT", "player", "Copper Vein", guid, 2575) end
local function succeeded(guid) event("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 2575) end
local function count() return #GatherLite.db.global.nodes.mining end
sent("cast1")
check(count() == 0, "cast start does not record")
event("UNIT_SPELLCAST_SUCCEEDED", "party1", "cast1", 2575)
check(count() == 0, "another unit cannot finish cast")
succeeded("unrelated")
check(count() == 0, "unrelated cast cannot finish gathering")
event("UNIT_SPELLCAST_FAILED", "party1", "cast1", 2575)
succeeded("cast1")
check(count() == 1, "matching successful player cast records")
local node = GatherLite.db.global.nodes.mining[1]
check(#node.loot == 0, "loot is not read before LOOT_OPENED")
lootItems = 1
event("LOOT_OPENED")
check(#node.loot == 1 and node.loot[1].count == 2, "loot recorded once")
event("LOOT_OPENED")
check(node.loot[1].count == 2, "tracker consumed after loot")

position = { 0.6, 0.6, 1429 }
sent("cast2")
event("UNIT_SPELLCAST_INTERRUPTED", "player", "cast2", 2575)
succeeded("cast2")
check(count() == 1, "interrupted gathering is not recorded")
sent("cast3")
event("UNIT_SPELLCAST_FAILED", "player", "cast3", 2575)
succeeded("cast3")
check(count() == 1, "failed gathering is not recorded")
sent("cast4")
event("UNIT_SPELLCAST_SENT", "player", secret, "cast5", 2575)
succeeded("cast4")
check(count() == 1, "restricted new cast clears stale gathering")
event("UNIT_SPELLCAST_SENT", secret, secret, secret, secret)
event("UNIT_SPELLCAST_SENT", "player", "Copper Vein", secret, secret)
check(count() == 1, "restricted payloads ignored")
position = {}
sent("cast6")
succeeded("cast6")
check(count() == 1, "missing map position ignored")
position = { 0.6, 0.6, 1429 }
inInstance = true
sent("cast7")
succeeded("cast7")
check(count() == 1, "instance gathering ignored")
inInstance = false

-- The seventh loot field is the quest flag; the sixth is the lock flag.
GetLootSlotInfo = function() return 1, "Quest Ore", 1, nil, 1, false, true end
sent("cast8")
succeeded("cast8")
event("LOOT_OPENED")
check(#GatherLite.db.global.nodes.mining[2].loot == 0, "quest loot skipped")

-- Loot stays attached to the gathering location if the player moves before it opens.
GetLootSlotInfo = function() return 1, "Copper Ore", 2, nil, 1, false, false end
position = { 0.7, 0.7, 1429 }
sent("cast9")
succeeded("cast9")
position = { 0.8, 0.8, 1429 }
event("LOOT_OPENED")
check(GatherLite.db.global.nodes.mining[3].loot[1].count == 2, "loot uses captured position")
sent("cast10")
succeeded("cast10")
now = now + 2
event("LOOT_OPENED")
check(#GatherLite.db.global.nodes.mining[4].loot == 0, "expired gathering does not collect unrelated loot")

local tooltipText, skillText = secret, "Mining"
local bodyLines, tooltipLayoutCount, laidOutBodyLine = {}, 0, nil
local owner
Minimap, WorldFrame, UIParent = {}, {}, {}
GameTooltip = {
    NumLines = function() return (skillText and 2 or 1) + #bodyLines end,
    GetLeftLine = function(_, index)
        if index > (skillText and 2 or 1) then return bodyLines[index - (skillText and 2 or 1)] end
    end,
    GetOwner = function() return owner end,
    AddLine = function(_, text, r, g, b)
        bodyLines[#bodyLines + 1] = { GetText = function() return text end, color = { r, g, b } }
    end,
    Show = function()
        tooltipLayoutCount = tooltipLayoutCount + 1
        laidOutBodyLine = bodyLines[#bodyLines]
    end,
}
GameTooltipTextLeft1 = { GetText = function() return tooltipText end }
GameTooltipTextLeft2 = { GetText = function() return skillText end }
GatherLite.ModifyTooltip()
check(#bodyLines == 0, "restricted tooltip title ignored")
tooltipText, skillText = "Copper Vein", secret
GatherLite.ModifyTooltip()
check(#bodyLines == 0 and tooltipLayoutCount == 0, "restricted tooltip skill ignored")
skillText = "Mining"
GatherLite.ModifyTooltip()
check(#bodyLines == 1 and bodyLines[1]:GetText() == "Requires Mining (1)", "gathering requirement added to the body")
check(tooltipLayoutCount == 1 and laidOutBodyLine == bodyLines[1], "tooltip resizes after adding the requirement")
GatherLite.ModifyTooltip()
check(#bodyLines == 1 and tooltipLayoutCount == 1, "tooltip update is idempotent")
local nativeColor
bodyLines[1].SetTextColor = function(_, ...) nativeColor = {...} end
C_SkillInfo = {
    GetNumSkillLines = function() return 0 end,
    GetSkillLineInfo = function() end,
    GetSkillLineInfoByID = function(id)
        if id == 186 then return { name = "Mining", rank = 45, modifier = 5 } end
    end,
}
GatherLite.ModifyTooltip()
check(#bodyLines == 1 and nativeColor[1] == 0.12 and nativeColor[2] == 1 and nativeColor[3] == 0,
    "existing world requirement uses effective gathering skill without adding a duplicate")
bodyLines = {}
GatherLite.ModifyTooltip()
check(#bodyLines == 1 and tooltipLayoutCount == 2, "rebuilt tooltip gets the requirement again")
C_SkillInfo = {
    GetNumSkillLines = function() return 0 end,
    GetSkillLineInfo = function() end,
    GetSkillLineInfoByID = function() return { name = "Mining", rank = 300 } end,
}
ITEM_MIN_SKILL = "%s skill needed (%d)"
tooltipText, bodyLines = "Cold Iron Deposit", {}
GatherLite.ModifyTooltip()
check(bodyLines[1]:GetText() == "Mining skill needed (125)", "uses the client requirement format")
local color = bodyLines[1].color
check(color[1] == 1 and color[2] == 1 and color[3] == 1, "unknown skill-up tiers use normal body text color")
ITEM_MIN_SKILL = nil
C_SkillInfo = nil
bodyLines = {}
GatherLite.ModifyTooltip()
color = bodyLines[1].color
check(color[1] == 1 and color[2] == 0 and color[3] == 0, "below minimum gathering skill still turns red")
tooltipText, skillText, bodyLines = "Peacebloom", "Herbalism", {}
GatherLite.ModifyTooltip()
check(bodyLines[1]:GetText() == "Requires Herbalism (1)", "herbalism requirement added to the body")

for _, context in ipairs({ Minimap, WorldFrame, UIParent }) do
    owner, tooltipText, skillText, bodyLines = context, "|cffffff00Poor Copper Vein|r", nil, {}
    GatherLite.ModifyTooltip(GameTooltip)
    check(#bodyLines == 1 and bodyLines[1]:GetText() == "Requires Mining (1)",
        "native title-only hover recognizes a gathering alias and adds its requirement")
    GatherLite.ModifyTooltip(GameTooltip)
    check(#bodyLines == 1, "native title-only hover does not duplicate the requirement")
end
owner, skillText, bodyLines = Minimap, secret, {}
GatherLite.ModifyTooltip(GameTooltip)
check(#bodyLines == 0, "native hover with a restricted body is ignored")
owner, skillText = {}, nil
GatherLite.ModifyTooltip(GameTooltip)
check(#bodyLines == 0, "unrelated title-only tooltip is ignored")
owner, tooltipText = WorldFrame, "Unrecognized Object"
GatherLite.ModifyTooltip(GameTooltip)
check(#bodyLines == 0, "unrecognized world objects are ignored")

owner, tooltipText, skillText = WorldFrame, "Copper Vein", "|cff00ff00Requires Mining (1)|r"
local worldLine = GameTooltipTextLeft2
worldLine.SetText = function(_, value) skillText = value end
worldLine.SetTextColor = function(_, ...) nativeColor = {...} end
GatherLite.ModifyTooltip(GameTooltip)
check(#bodyLines == 0 and skillText == "Requires Mining (1)"
    and nativeColor[1] == 1 and nativeColor[2] == 0 and nativeColor[3] == 0,
    "embedded colors on existing world requirements are updated without adding a second line")

local callbacks = {}
local previousEnum = Enum
Enum = { TooltipDataType = { Object = 0, MinimapMouseover = 21 } }
TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, callback) callbacks[kind] = callback end,
}
local setterPostHook
local tooltipVisible = true
GameTooltip.IsShown = function() return tooltipVisible end
GameTooltip.SetMinimapMouseover = function() end
hooksecurefunc = function(target, method, callback)
    check(target == GameTooltip and method == "SetMinimapMouseover", "hook the native minimap setter")
    setterPostHook = callback
end
GatherLite:RegisterGatheringTooltipHooks()
local trackingPostCall = assert(callbacks[Enum.TooltipDataType.MinimapMouseover])
local objectPostCall = assert(callbacks[Enum.TooltipDataType.Object])
local trackingData = { lines = { { leftText = "|A:TrackingAbove:12:12|a |cffffff00Tin Vein|r" } } }
owner, tooltipText, skillText = {}, nil, nil
local layoutBefore = tooltipLayoutCount
for _ = 1, 2 do
    bodyLines = {}
    trackingPostCall(GameTooltip, trackingData)
    check(#bodyLines == 1 and bodyLines[1]:GetText() == "Requires Mining (65)" and bodyLines[1].color[2] == 0,
        "native minimap rebuild adds the Tin Vein requirement even with an inline atlas")
    trackingPostCall(GameTooltip, trackingData)
    check(#bodyLines == 1, "reprocessing the same minimap lines must not duplicate the requirement")
end
check(tooltipLayoutCount == layoutBefore, "native post-calls leave layout to Blizzard")
bodyLines = {}
objectPostCall(GameTooltip, { lines = { { leftText = "Peacebloom" } } })
check(#bodyLines == 1 and bodyLines[1]:GetText() == "Requires Herbalism (1)",
    "native world object post-call adds the gathering requirement")
bodyLines = {}
trackingPostCall(GameTooltip, { lines = { { leftText = secret } } })
objectPostCall(GameTooltip, secret)
trackingPostCall({}, trackingData)
check(#bodyLines == 0, "restricted native data and other tooltip frames are ignored")
local layoutBeforeSetter = tooltipLayoutCount
tooltipText = "Iron Deposit"
setterPostHook(GameTooltip)
check(#bodyLines == 1 and bodyLines[1]:GetText() == "Requires Mining (125)"
    and tooltipLayoutCount == layoutBeforeSetter + 1,
    "finished native minimap tooltip gets a requirement even when no data callback fired")
setterPostHook(GameTooltip)
check(#bodyLines == 1 and tooltipLayoutCount == layoutBeforeSetter + 1,
    "setter hook leaves an existing requirement alone")
bodyLines = {}
tooltipVisible = false
setterPostHook(GameTooltip)
check(#bodyLines == 0, "setter hook cannot reopen a hidden tooltip")
Enum, TooltipDataProcessor, hooksecurefunc = previousEnum, nil, nil
check(GatherLite:GetObject("Cold Iron Deposit").icon == "Interface\\AddOns\\GatherLite\\icons\\Ore\\iron", "Forever nodes use bundled transparent icons")
local newOres = { [439558] = "Cold Iron Deposit", [439628] = "Fool's Gold Vein",
    [439778] = "Starsilver Vein", [439815] = "Greater Moonstone Formation" }
local newHerbs = { [439557] = "Nightmare Moss", [439627] = "Dreamroot",
    [439810] = "Moonroot", [439762] = "Star Lotus" }
for _, group in ipairs({ newOres, newHerbs }) do
    for id, title in pairs(group) do
        check(GatherLite:GetObject(title).id[1] == id, "new object recognized by gathering name: " .. title)
    end
end
event("UNIT_SPELLCAST_SENT", "player", "Cold Iron Deposit", "newOre", 2575)
event("UNIT_SPELLCAST_SUCCEEDED", "player", "newOre", 2575)
check(GatherLite:FindExistingNode("mining", 1429, 0.8, 0.8, 439558) ~= nil, "new ore recorded after successful gathering")
event("UNIT_SPELLCAST_SENT", "player", "Nightmare Moss", "newHerb", 2366)
event("UNIT_SPELLCAST_SUCCEEDED", "player", "newHerb", 2366)
check(GatherLite:FindExistingNode("herbalism", 1429, 0.8, 0.8, 439557) ~= nil, "new herb recorded after successful gathering")
GameTooltip.IsForbidden = function() return true end
GameTooltipTextLeft1.GetText = function() error("forbidden tooltip accessed") end
GatherLite.ModifyTooltip()
check(true, "forbidden tooltip ignored")

local metadata = { __index = { type = "mining", object = 1731, mapID = 1429, predefined = true } }
local compactNode = setmetatable({ posX = 0.95, posY = 0.95 }, metadata)
GatherLite:LoadTable("mining", { compactNode })
local runtimeCount = #addon.nodes.mining
local savedCount = count()
GatherLite:RegisterNode("mining", 1731, 1429, 0.95, 0.95)
GatherLite:UpdateNode("mining", 1731, 1429, 0.95, 0.95)
local history = GatherLite:FindExistingNode("mining", 1429, 0.95, 0.95)
check(count() == savedCount + 1 and #addon.nodes.mining == runtimeCount, "gathered predefined pin saved without duplicate runtime pin")
check(history.loot[1].count == 2 and history.date, "compact pin loot and visit persisted")
check(getmetatable(history) == nil and history.object == 1731, "saved record has explicit metadata")
check(not compactNode.predefined and metadata.__index.predefined, "gathered pin remains visible with predefined hidden")
GatherLite:RegisterNode("mining", 1731, 1429, 0.95, 0.95)
check(count() == savedCount + 1, "gathering same predefined pin twice does not duplicate history")
GatherLite:RegisterNode("mining", 1733, 1429, 0.95, 0.95)
check(count() == savedCount + 2, "different ore at same position keeps its own history")
check(GatherLite:FindExistingNode("mining", 1429, 0.95, 0.95, 1733).object == 1733, "saved spatial index distinguishes object IDs")
-- World-object lockpicking records a pin even when a practice chest has no loot.
position = { 0.2, 0.2, 1433 }
local chests = GatherLite.db.global.nodes.containers
local chestCount = #chests
check(GatherLite:findSpellType(1804) == "containers", "Pick Lock is a container interaction")
event("UNIT_SPELLCAST_SENT", "player", "Practice Lockbox", "pick1", 1804)
check(#chests == chestCount, "starting lockpicking does not record the chest")
event("UNIT_SPELLCAST_FAILED", "player", "pick1", 1804)
event("UNIT_SPELLCAST_SUCCEEDED", "player", "pick1", 1804)
check(#chests == chestCount, "failed lockpicking does not create a pin")
event("UNIT_SPELLCAST_SENT", "player", "Practice Lockbox", "pick2", 1804)
event("UNIT_SPELLCAST_SUCCEEDED", "player", "pick2", 1804)
check(#chests == chestCount + 1 and chests[#chests].object == 178244, "successful practice lock recorded by canonical object ID")
GetNumLootItems = function() return 0 end
event("LOOT_OPENED")
check(#chests[#chests].loot == 0, "empty training chest remains valid history")
event("UNIT_SPELLCAST_SENT", "player", "Practice Lockbox", "open1", 3365)
event("UNIT_SPELLCAST_SUCCEEDED", "player", "open1", 3365)
check(#chests == chestCount + 1, "opening an unlocked training chest does not duplicate its pin")
event("UNIT_SPELLCAST_SENT", "player", "Iron Lockbox", "inventory1", 1804)
event("UNIT_SPELLCAST_SUCCEEDED", "player", "inventory1", 1804)
check(#chests == chestCount + 1, "inventory lockboxes are not mapped as world objects")
for _, id in ipairs({ 178244, 178245, 178246, 123330, 123331, 123332, 123333,
    179486, 179488, 179490, 179487, 179489, 179491, 179492, 179494, 179496, 179493, 179497, 179498 }) do
    check(GatherLite:GetNodeObject(id).type == "container", "training chest alias has a container definition")
end
-- Gathering-name aliases work even when the source uses a different canonical name.
local aliasX = 0.45
for _, variant in ipairs({
    { "Weak Copper Vein", 2575, "mining", 1731 },
    { "Wilted Peacebloom", 2366, "herbalism", 1618 },
    { "Poor Copper Vein", 2575, "mining", 1731 },
    { "Ooze Covered Silver Vein", 2575, "mining", 1733 },
    { "Ooze Covered Gold Vein", 2575, "mining", 1734 },
    { "Ooze Covered Mithril Deposit", 2575, "mining", 2040 },
    { "Ooze Covered Truesilver Deposit", 2575, "mining", 2047 },
    { "Ooze Covered Thorium Vein", 2575, "mining", 324 },
    { "Ooze Covered Rich Thorium Vein", 2575, "mining", 175404 },
}) do
    local title, spell, kind, id = unpack(variant)
    aliasX = aliasX + 0.02
    position = { aliasX, 0.42, 1429 }
    check(GatherLite:findNodeType(string.upper(title)) == id, "starter alias matches case-insensitively")
    event("UNIT_SPELLCAST_SENT", "player", title, "starter-failed", spell)
    event("UNIT_SPELLCAST_FAILED", "player", "starter-failed", spell)
    event("UNIT_SPELLCAST_SUCCEEDED", "player", "starter-failed", spell)
    check(not GatherLite:FindExistingNode(kind, 1429, aliasX, 0.42, id), "failed starter gather ignored")
    event("UNIT_SPELLCAST_SENT", "player", title, "starter-success", spell)
    event("UNIT_SPELLCAST_SUCCEEDED", "player", "starter-success", spell)
    check(GatherLite:FindExistingNode(kind, 1429, aliasX, 0.42, id) ~= nil, "starter gather saved under base resource")
    check(GatherLite:GetObject(title) == nil, "unverified starter requirements must not override native tooltip")
end
check(GatherLite:findNodeType("Imaginary Copper Vein") == nil, "unknown variants must not match by substring")
check(GatherLite:findNodeType(secret) == nil, "restricted gathering names ignored")

local function loadGatheringLocale(code)
    for key in pairs(locale) do locale[key] = nil end
    assert(loadfile("scripts/locales/enUS.lua"))("GatherLite", addon)
    if code ~= "enUS" then
        assert(loadfile("scripts/locales/" .. code .. ".lua"))("GatherLite", addon)
    end
end

-- Use client object names so a bad translation cannot also change the expected result.
for index, example in ipairs({
    { "enUS", "Buccaneer’s Strongbox", 1804, "containers", 123330 },
    { "deDE", "Robuste Truhe", 3365, "containers", 2850 },
    { "deDE", "Golddorn", 2366, "herbalism", 2046 },
    { "deDE", "Goldener Sansam", 2366, "herbalism", 176583 },
    { "esES", "FILÓN DE COBRE", 2575, "mining", 1731 },
    { "esMX", "Mostacho de Khadgar", 2366, "herbalism", 2043 },
    { "frFR", "Coffre endommagé", 3365, "containers", 106319 },
    { "frFR", "Calot de glace", 2366, "herbalism", 176588 },
    { "frFR", "Tombeline", 2366, "herbalism", 1628 },
    { "frFR", "ÉGLANTINE", 2366, "herbalism", 1621 },
    { "frFR", "Eglantine", 2366, "herbalism", 1621 },
    { "frFR", "Étouffante", 2366, "herbalism", 2045 },
    { "frFR", "Etouffante", 2366, "herbalism", 2045 },
    { "frFR", "Doulourante", 2366, "herbalism", 1622 },
    { "frFR", "Pâlerette", 2366, "herbalism", 2042 },
    { "frFR", "Pacifique", 2366, "herbalism", 1618 },
    { "frFR", "Terrestrine", 2366, "herbalism", 1619 },
    { "itIT", "Fogliargenta", 2366, "herbalism", 1617 },
    { "itIT", "Foglia Eterea", 2366, "herbalism", 2042 },
    { "itIT", "Erbalivida", 2366, "herbalism", 1622 },
    { "itIT", "Erbacieca", 2366, "herbalism", 142143 },
    { "frFR", "Demonsage", 2366, "herbalism", 566786 },
    { "frFR", "Coffre de l’Alliance", 3365, "containers", 3714 },
    { "ruRU", "Большой сундук, окованный мифрилом", 3365, "containers", 153468 },
    { "koKR", "찌그러진 궤짝", 3365, "containers", 626718, 2521 },
    { "koKR", "찌그러진 궤짝", 3365, "containers", 106319 },
    { "koKR", "대합", 3365, "containers", 2744 },
    { "koKR", "황금가시", 2366, "herbalism", 2046 },
    { "ptBR", "Veio de Ouro de Tolo", 2575, "mining", 439628 },
    { "ruRU", "МЕДНАЯ ЖИЛА", 2575, "mining", 1731 },
    { "zhCN", "愚人金矿脉", 2575, "mining", 439628 },
    { "deDE", "Mithrilablagerung", 2575, "mining", 2040 },
    { "zhCN", "真银矿脉", 2575, "mining", 2047 },
    { "zhTW", "愚人的黃金礦脈", 2575, "mining", 439628 },
    { "zhTW", "堅固的大箱子", 3365, "containers", 74448 },
    { "zhTW", "被砸過的箱子", 1804, "containers", 179492 },
}) do
    local code, title, spell, kind, id, mapID = unpack(example)
    loadGatheringLocale(code)
    local guid = "localized-" .. index
    local x, y = 0.1 + index * 0.02, 0.67
    mapID = mapID or 1429
    position = { x, y, mapID }
    check(GatherLite:findNodeType(title, mapID) == id, code .. " resolves " .. title)
    event("UNIT_SPELLCAST_SENT", "player", title, guid, spell)
    event("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spell)
    check(GatherLite:FindExistingNode(kind, mapID, x, y, id), code .. " records " .. title)
end
loadGatheringLocale("enUS")

-- Recreate runtime state as on a UI reload, retaining only personal saved data.
local personal = GatherLite.db.global.nodes
local visits, totals = {}, {}
for kind, nodes in pairs(personal) do
    totals[kind] = #nodes
    for _, saved in ipairs(nodes) do
        visits[saved] = { date = saved.date, loot = saved.loot, coins = saved.coins }
        -- Only persisted fields should be needed to reconstruct the indexes.
        saved.worldX, saved.worldY, saved.instance = nil, nil, nil
        saved.loaded, saved.loadedWorldmap = nil, nil
    end
end
assert(loadfile("scripts/methods.lua"))("GatherLite", addon)
GatherLite.modules, GatherLite.plugins = {}, {}
GatherLite:Load()
for kind, nodes in pairs(personal) do
    check(#addon.nodes[kind] == totals[kind], "reload restores personal " .. kind .. " without predefined data")
    for _, saved in ipairs(nodes) do
        check(GatherLite:FindExistingNode(kind, saved.mapID, saved.posX, saved.posY, saved.object) == saved,
            "reload restores saved spatial index")
        check(GatherLite:findExistingLocalNode(kind, saved.mapID, saved.posX, saved.posY, saved.object) == saved,
            "reload restores visible spatial index")
        check(saved.predefined == false and saved.worldX and saved.worldY and saved.instance == 0,
            "reload resolves personal world coordinates and origin")
        check(saved.date == visits[saved].date and saved.loot == visits[saved].loot and saved.coins == visits[saved].coins,
            "reload retains loot, coins and visit history")
        GatherLite:RegisterNode(kind, saved.object, saved.mapID, saved.posX, saved.posY)
    end
    check(#nodes == totals[kind], "post-reload gather does not duplicate history")
end
position = { .5, .5, 1429 }
GetNumLootItems = function() return 1 end
sent("after-reload"); succeeded("after-reload"); event("LOOT_OPENED")
check(personal.mining[1].loot[1].count == 4, "post-reload gather continues existing loot history")

-- Low-skill node interaction learning via UI_ERROR_MESSAGE
GameTooltip.IsForbidden = function() return false end
GameTooltip.IsShown = function() return true end
GameTooltipTextLeft1 = { GetText = function() return tooltipText end }
GameTooltipTextLeft2 = { GetText = function() return skillText end }

-- 1. Live world tooltip + matching Requires Mining (65) records Tin Vein
position = { 0.31, 0.31, 1429 }
owner, tooltipText, skillText = WorldFrame, "|cffffff00Tin Vein|r", nil
event("UI_ERROR_MESSAGE", 50, "Requires Mining (65)")
check(GatherLite:FindExistingNode("mining", 1429, 0.31, 0.31, 1732) ~= nil,
    "low-skill click with live world tooltip records Tin Vein")

-- 2. Mismatched required skill prevents mis-recording an adjacent node
position = { 0.33, 0.33, 1429 }
owner, tooltipText = WorldFrame, "Copper Vein"
event("UI_ERROR_MESSAGE", 50, "Requires Mining (65)")
check(GatherLite:FindExistingNode("mining", 1429, 0.33, 0.33, 1731) == nil,
    "mismatched required skill does not mis-record hovered Copper Vein")

-- 3. Mismatched profession (e.g. Herbalism error while hovering ore) is rejected
event("UI_ERROR_MESSAGE", 50, "Requires Herbalism (1)")
check(GatherLite:FindExistingNode("mining", 1429, 0.33, 0.33, 1731) == nil,
    "wrong profession error does not record ore node")

-- 4. Minimap tooltip hover never triggers world node learning
position = { 0.35, 0.35, 1429 }
owner, tooltipText = Minimap, "Tin Vein"
GatherLite.ModifyTooltip(GameTooltip, nil, false, false)
event("UI_ERROR_MESSAGE", 50, "Requires Mining (65)")
check(GatherLite:FindExistingNode("mining", 1429, 0.35, 0.35, 1732) == nil,
    "minimap tooltip does not falsely learn a world node")

-- 5. Recently hovered world object (via TooltipDataType.Object) still records after tooltip hides
position = { 0.37, 0.37, 1429 }
owner = {}
GameTooltip.IsShown = function() return false end
GatherLite.ModifyTooltip(GameTooltip, { lines = { { leftText = "Mageroyal" } } }, false, true)
event("UI_ERROR_MESSAGE", 50, "Requires Herbalism (50)")
check(GatherLite:FindExistingNode("herbalism", 1429, 0.37, 0.37, 1620) ~= nil,
    "recent world object hover records Mageroyal on low-skill click")

-- 6. Expired hover window does not record stale nodes
position = { 0.39, 0.39, 1429 }
GatherLite.ModifyTooltip(GameTooltip, { lines = { { leftText = "Mageroyal" } } }, false, true)
now = now + 5
event("UI_ERROR_MESSAGE", 50, "Requires Herbalism (50)")
check(GatherLite:FindExistingNode("herbalism", 1429, 0.39, 0.39, 1620) == nil,
    "expired world object hover is ignored")

-- 7. Positional/reversed locale format string (%2$d ... %1$s) and unlearned profession error
position = { 0.41, 0.41, 1429 }
ERR_USE_LOCKED_WITH_SPELL_KNOWN_SI = "%2$d %1$s needed"
GatherLite.ModifyTooltip(GameTooltip, { lines = { { leftText = "Iron Deposit" } } }, false, true)
event("UI_ERROR_MESSAGE", 50, "125 Mining needed")
check(GatherLite:FindExistingNode("mining", 1429, 0.41, 0.41, 1735) ~= nil,
    "reversed positional GlobalString format records Iron Deposit")
ERR_USE_LOCKED_WITH_SPELL_KNOWN_SI = nil

position = { 0.43, 0.43, 1429 }
GatherLite.ModifyTooltip(GameTooltip, { lines = { { leftText = "Peacebloom" } } }, false, true)
event("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
check(GatherLite:FindExistingNode("herbalism", 1429, 0.43, 0.43, 1618) ~= nil,
    "unlearned profession error records hovered world herb")

-- 8. Gamepad/controller softinteract target records node even without mouse tooltip
position = { 0.45, 0.45, 1429 }
UnitName = function(unit) return unit == "softinteract" and "Silver Vein" or nil end
event("UI_ERROR_MESSAGE", 50, "Requires Mining (75)")
check(GatherLite:FindExistingNode("mining", 1429, 0.45, 0.45, 1733) ~= nil,
    "softinteract target records Silver Vein on low-skill click")

-- 9. Secret error message and instance errors are safely ignored
position = { 0.47, 0.47, 1429 }
event("UI_ERROR_MESSAGE", 50, secret)
inInstance = true
event("UI_ERROR_MESSAGE", 50, "Requires Mining (75)")
inInstance = false
UnitName = nil
check(GatherLite:FindExistingNode("mining", 1429, 0.47, 0.47, 1733) == nil,
    "secret error messages and instance clicks are ignored")

-- Runtime bug regressions: global leak, version check channels (#187), slash command, circularHUD tracking, skill modifier
check(_G.dump == nil, "methods.lua must not leak a global dump function")

local sentChannels = {}
GatherLite.Serialize = function(_, v) return v end
GatherLite.SendCommMessage = function(_, _, _, channel) sentChannels[#sentChannels + 1] = channel end
libraries["Semver"].Parse = function(_, v) return type(v) == "string" and v:match("^%d+%.%d+%.%d+$") and v or nil end
IsInGuild = function() return true end
IsInRaid = function() return false end
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
IsInGroup = function(cat) return cat == LE_PARTY_CATEGORY_INSTANCE end
addon.version = "@project-version@"
GatherLite:SendVersionCheck()
check(#sentChannels == 0, "dev version skips version check broadcast")
addon.version = "8.4.21"
GatherLite.NewVersionExists = false
GatherLite:SendVersionCheck()
check(#sentChannels == 2 and sentChannels[1] == "GUILD" and sentChannels[2] == "INSTANCE_CHAT",
    "version check uses GUILD and INSTANCE_CHAT and never YELL or BATTLEGROUND")
GatherLite.NewVersionExists = true
sentChannels = {}
GatherLite:SendVersionCheck()
check(#sentChannels == 0, "version check stops broadcasting once an update is detected")
GatherLite.NewVersionExists = false

local settingsOpened = 0
string.trim = function(s) return s:match("^%s*(.-)%s*$") end
GatherLite.ShowSettings = function() settingsOpened = settingsOpened + 1 end
GatherLite.db.global.debug = { enabled = false, types = {} }
GatherLite:GatherSlash(nil)
check(settingsOpened == 1, "slash command handles nil input safely")
GatherLite:GatherSlash("debugging")
check(GatherLite.db.global.debug.enabled == true, "/gather debugging toggles db.global.debug.enabled")

GatherLite.db.char = { professionTrackingManual = nil }
GatherLite:SetNodeTracking("circularHUD", "mining", false)
check(GatherLite.db.char.professionTrackingManual == nil, "circularHUD tracking does not lock profession auto-tracking")

C_SkillInfo = { GetSkillLineInfoByID = function(id) return id == 182 and { name = "Herbalism", rank = 50, modifier = 15 } end }
check(API.GetProfessionLevelByID(182) == 65, "GetProfessionLevelByID includes skill modifier")

print("Passed " .. tests .. " Forever checks")
