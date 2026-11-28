-- DeckHand: in-game settings page (Options → AddOns → DeckHand).
-- Uses Blizzard's own settings controls, so it works with gamepad
-- navigation just like the rest of the options menu.

local _, DH = ...
local O = DH:RegisterModule("Options", {})
DH.Options = O

local VAR_PREFIX = "DECKHAND_"
local function var(name) return VAR_PREFIX .. name end

function O.Refresh()
    Settings.NotifyUpdate(var("SETUP"))
    for b = 1, #DH.GripBars.BARS do
        Settings.NotifyUpdate(var("BAR" .. b))
    end
end

local function checkbox(category, key, label, default, get, set, tooltip)
    local setting = Settings.RegisterProxySetting(category, var(key),
        Settings.VarType.Boolean, label, default, get, set)
    Settings.CreateCheckbox(category, setting, tooltip)
    return setting
end

function O:Build()
    if self.category or not Settings or not Settings.RegisterVerticalLayoutCategory then
        return
    end
    local G = DH.GripBars
    local category = Settings.RegisterVerticalLayoutCategory("DeckHand")
    self.category = category

    -- Grip bars -------------------------------------------------------------

    checkbox(category, "SETUP", "Show grip bars to set them up", false,
        function() return G:IsSetupShown() end,
        function(value) G:SetSetupShown(value) end,
        "Shows all grip bars so you can drag spells, items or macros onto them "
        .. "(touchscreen or trackpad). Drag a spell off to remove it. "
        .. "Turn this off again to play.")

    for b, info in ipairs(G.BARS) do
        checkbox(category, "BAR" .. b,
            string.format("%s bar (%s)", info.grip, info.mods), true,
            function() return DH.db.gripBars.bars[b] == nil or DH.db.gripBars.bars[b].enabled end,
            function(value) G:SetBarEnabled(b, value) end,
            string.format("Hold %s to show this bar; the D-pad and face buttons "
                .. "then use its slots. Steam Input must map %s to %s.",
                info.grip, info.grip, info.mods))
    end

    local scale = Settings.RegisterProxySetting(category, var("BAR_SCALE"),
        Settings.VarType.Number, "Grip bar size", 1,
        function() return DH.db.gripBars.scale or 1 end,
        function(value)
            DH.db.gripBars.scale = value
            G:Refresh()
        end)
    local scaleOptions = Settings.CreateSliderOptions(0.6, 1.6, 0.1)
    scaleOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return string.format("%d%%", math.floor(value * 100 + 0.5))
    end)
    Settings.CreateSlider(category, scale, scaleOptions)

    local height = Settings.RegisterProxySetting(category, var("BAR_HEIGHT"),
        Settings.VarType.Number, "Grip bar height", 220,
        function() return DH.db.gripBars.position[5] end,
        function(value)
            DH.db.gripBars.position[5] = value
            G:Refresh()
        end)
    local heightOptions = Settings.CreateSliderOptions(0, 600, 10)
    heightOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
    Settings.CreateSlider(category, height, heightOptions,
        "Distance of the grip bars from the bottom of the screen.")

    -- Indicator ---------------------------------------------------------------

    checkbox(category, "INDICATOR_SHOWN", "Show modifier indicator", true,
        function() return DH.db.indicator.shown end,
        function(value)
            DH.db.indicator.shown = value
            DH.Indicator:ApplySettings()
        end,
        "Lights up SHIFT, CTRL and ALT while held. Handy for checking that "
        .. "Steam Input sends the right keys for each grip.")

    checkbox(category, "INDICATOR_LOCKED", "Lock indicator position", false,
        function() return DH.db.indicator.locked end,
        function(value)
            DH.db.indicator.locked = value
            DH.Indicator:ApplySettings()
        end,
        "Unlock to drag the indicator with the touchscreen or trackpad.")

    local reset = CreateSettingsButtonInitializer("", "Reset indicator position",
        function() DH.Indicator:ResetPosition() end,
        "Move the indicator back to its default spot.", true)
    SettingsPanel:GetLayout(category):AddInitializer(reset)

    Settings.RegisterAddOnCategory(category)
end

function O:Open()
    -- Opening the settings panel from add-on code is restricted in combat.
    if not self.category or InCombatLockdown() then
        return false
    end
    Settings.OpenToCategory(self.category:GetID())
    return true
end

function O:OnLogin()
    self:Build()
end
