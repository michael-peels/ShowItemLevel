-- ============================================================================
-- ShowItemLevel.lua
-- Displays item level with tier detection based on item level (Midnight-ready)
-- Format: 276 (Hero)
-- ============================================================================

local ADDON_NAME = ...
if ADDON_NAME ~= "ShowItemLevel" then return end

local Addon = CreateFrame("Frame")
Addon:RegisterEvent("ADDON_LOADED")
Addon:RegisterEvent("INSPECT_READY")
Addon:RegisterEvent("UNIT_INVENTORY_CHANGED")

-- UI Elements
local InspectOverlayFrame = nil
local ItemLevelText = nil

-- Cache (per session)
local InspectCache = {}

-- ============================================================================
-- Tier Definitions
-- ============================================================================
local TIER_NAMES = {
    [1] = "Explorer",
    [2] = "Adventurer",
    [3] = "Veteran",
    [4] = "Champion",
    [5] = "Hero",
    [6] = "Myth",
}

local TIER_COLORS = {
    [1] = {0.6, 0.6, 0.6},
    [2] = {0.12, 1.0, 0.0},
    [3] = {0.0, 0.44, 0.87},
    [4] = {0.64, 0.21, 0.93},
    [5] = {1.0, 0.5, 0.0},
    [6] = {1.0, 0.84, 0.0},
}

-- ============================================================================
-- Item Level → Tier Mapping (Midnight)
-- ============================================================================
local ILVL_TRACKS = {
    { min = 0,   max = 219, tier = 1 }, -- Explorer
    { min = 220, max = 232, tier = 2 }, -- Adventurer
    { min = 233, max = 245, tier = 3 }, -- Veteran
    { min = 246, max = 258, tier = 4 }, -- Champion
    { min = 259, max = 272, tier = 5 }, -- Hero
    { min = 273, max = 289, tier = 6 }, -- Myth
}

local function GetItemTierFromILvl(ilvl)
    if not ilvl then return nil end

    for _, range in ipairs(ILVL_TRACKS) do
        if ilvl >= range.min and ilvl <= range.max then
            return range.tier
        end
    end

    return nil
end

-- ============================================================================
-- Tier Calculation (Dominant Tier)
-- ============================================================================
local function GetDominantTrackTier(unit)
    local tierCounts = {}
    local totalCount = 0

    for slot = 1, 17 do
        local itemLink = GetInventoryItemLink(unit, slot)
        if itemLink then
            local ilvl = C_Item.GetDetailedItemLevelInfo(itemLink)

            -- Safety: skip if item not ready yet
            if ilvl and ilvl > 0 then
                local tier = GetItemTierFromILvl(ilvl)
                if tier then
                    tierCounts[tier] = (tierCounts[tier] or 0) + 1
                    totalCount = totalCount + 1
                end
            end
        end
    end

    if totalCount == 0 then return nil end

    local bestTier, bestCount = nil, 0
    for tier, count in pairs(tierCounts) do
        if count > bestCount then
            bestTier = tier
            bestCount = count
        end
    end

    return bestTier
end

-- ============================================================================
-- UI Creation
-- ============================================================================
local function InitializeInspectUI()
    if not InspectFrame or not InspectModelFrame or InspectOverlayFrame then return end

    InspectOverlayFrame = CreateFrame("Frame", nil, InspectFrame)
    InspectOverlayFrame:SetFrameStrata("TOOLTIP")
    InspectOverlayFrame:SetAllPoints(InspectFrame)

    ItemLevelText = InspectOverlayFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")

    ItemLevelText:SetFont(STANDARD_TEXT_FONT, 17, "OUTLINE")
    ItemLevelText:SetShadowOffset(1, -1)
    ItemLevelText:SetShadowColor(0, 0, 0, 0.8)

    ItemLevelText:SetPoint("CENTER", InspectModelFrame, "BOTTOM", 0, 35)

    ItemLevelText:SetText("")
    ItemLevelText:Hide()

    InspectFrame:HookScript("OnHide", function()
        if ItemLevelText then
            ItemLevelText:Hide()
        end
    end)
end

-- ============================================================================
-- Apply Display
-- ============================================================================
local function ApplyDisplay(ilvl, tier)
    if not ItemLevelText then return end

    if ilvl and ilvl > 0 then
        local displayText = string.format("%.0f", ilvl)

        if tier then
            local tierName = TIER_NAMES[tier]
            local color = TIER_COLORS[tier]

            if tierName then
                displayText = string.format("%s (%s)", displayText, tierName)
            end

            if color then
                ItemLevelText:SetTextColor(unpack(color))
            else
                ItemLevelText:SetTextColor(1, 1, 1)
            end
        else
            ItemLevelText:SetTextColor(1, 1, 1)
        end

        ItemLevelText:SetText(displayText)
    else
        ItemLevelText:SetText("?")
        ItemLevelText:SetTextColor(1, 1, 1)
    end

    ItemLevelText:Show()
end

-- ============================================================================
-- Update Logic
-- ============================================================================
local function UpdateItemLevel(unit)
    if not unit or not UnitExists(unit) then return end

    local guid = UnitGUID(unit)
    if not guid then return end

    -- Cache hit
    if InspectCache[guid] then
        local cached = InspectCache[guid]
        ApplyDisplay(cached.ilvl, cached.tier)
        return
    end

    -- Cache miss
    C_Timer.After(0.1, function()
        if not UnitExists(unit) then return end

        local ilvl = C_PaperDollInfo.GetInspectItemLevel(unit)
        local tier = GetDominantTrackTier(unit)

        InspectCache[guid] = {
            ilvl = ilvl,
            tier = tier
        }

        ApplyDisplay(ilvl, tier)
    end)
end

-- ============================================================================
-- Event Handling
-- ============================================================================
Addon:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addonName = ...
        if addonName == "Blizzard_InspectUI" then
            InitializeInspectUI()
        end

    elseif event == "INSPECT_READY" then
        local guid = ...

        if not InspectFrame or not InspectFrame.unit then return end
        if UnitGUID(InspectFrame.unit) ~= guid then return end

        if not InspectOverlayFrame then
            InitializeInspectUI()
        end

        UpdateItemLevel(InspectFrame.unit)

    elseif event == "UNIT_INVENTORY_CHANGED" then
        local unit = ...
        if not unit then return end

        if InspectFrame and InspectFrame.unit == unit then
            local guid = UnitGUID(unit)
            if guid then
                InspectCache[guid] = nil
            end
        end
    end
end)


-- ============================================================================
-- Tooltip Integration (Midnight / modern WoW)
-- ============================================================================

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
    if not data or not data.guid then return end

    local guid = data.guid
    local cached = InspectCache[guid]

    if not cached or not cached.ilvl then return end

    local ilvl = cached.ilvl
    local tier = cached.tier

    local text = string.format("Item Level: %.0f", ilvl)

    if tier and TIER_NAMES[tier] then
        text = string.format("%s (%s)", text, TIER_NAMES[tier])
    end

    if tier and TIER_COLORS[tier] then
        tooltip:AddLine(text, unpack(TIER_COLORS[tier]))
    else
        tooltip:AddLine(text, 1, 1, 1)
    end
end)
