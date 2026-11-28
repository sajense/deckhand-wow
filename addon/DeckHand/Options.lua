-- DeckHand: in-game settings page (Options → AddOns → DeckHand).
-- Uses Blizzard's own settings controls, so it works with gamepad
-- navigation just like the rest of the options menu.

local _, DH = ...
local O = DH:RegisterModule("Options", {})
DH.Options = O

-- Gamepad buttons offered for each modifier, with Deck-friendly names.
local BUTTON_CHOICES = {
    { "NONE",         "None" },
    { "PADLTRIGGER",  "L2 (left trigger)" },
    { "PADRTRIGGER",  "R2 (right trigger)" },
    { "PADLSHOULDER", "L1 (left bumper)" },
    { "PADRSHOULDER", "R1 (right bumper)" },
    { "PADLSTICK",    "L3 (left stick click)" },
    { "PADRSTICK",    "R3 (right stick click)" },
    { "PADBACK",      "View / Select" },
    { "PADPADDLE1",   "Paddle 1" },
    { "PADPADDLE2",   "Paddle 2" },
    { "PADPADDLE3",   "Paddle 3" },
    { "PADPADDLE4",   "Paddle 4" },
}

local PRESET_ORDER = { "triggers", "grips", "blizzard" }
local PRESET_LABELS = {
    triggers = "L2/R2 + grips",
    grips    = "Grips only",
    blizzard = "WoW default",
    custom   = "Custom",
}

local VAR_PREFIX = "DECKHAND_"
local function var(name) return VAR_PREFIX .. name end

local function currentPreset()
    local mods = DH.db.modifiers
    if not mods then return "custom" end
    for _, name in ipairs(PRESET_ORDER) do
        local p = DH.Modifiers.PRESETS[name]
        if mods.Shift == p.Shift and mods.Ctrl == p.Ctrl and mods.Alt == p.Alt then
            return name
        end
    end
    return "custom"
end

local function refreshModifierControls()
    Settings.NotifyUpdate(var("PRESET"))
    for _, key in ipairs(DH.Modifiers.KEYS) do
        Settings.NotifyUpdate(var("MOD_" .. key:upper()))
    end
end
O.Refresh = refreshModifierControls

local function buttonOptions(key)
    return function()
        local container = Settings.CreateControlTextContainer()
        local current = DH.db.modifiers and DH.db.modifiers[key]
        local listed = false
        for _, choice in ipairs(BUTTON_CHOICES) do
            container:Add(choice[1], choice[2])
            if choice[1] == current then listed = true end
        end
        -- Keep a value set some other way (e.g. /dh set) selectable.
        if current and not listed then
            container:Add(current, current)
        end
        return container:GetData()
    end
end

local function presetOptions()
    local container = Settings.CreateControlTextContainer()
    for _, name in ipairs(PRESET_ORDER) do
        container:Add(name, PRESET_LABELS[name], DH.Modifiers.PRESET_HELP[name])
    end
    container:Add("custom", PRESET_LABELS.custom, "Pick each modifier yourself below.")
    return container:GetData()
end

function O:Build()
    if self.category or not Settings or not Settings.RegisterVerticalLayoutCategory then
        return
    end

    local category = Settings.RegisterVerticalLayoutCategory("DeckHand")
    self.category = category

    -- Modifiers ------------------------------------------------------------

    local preset = Settings.RegisterProxySetting(category, var("PRESET"),
        -- Defaults (the panel's "Defaults" button) = WoW's own layout.
        Settings.VarType.String, "Modifier layout", "blizzard",
        currentPreset,
        function(value)
            if value ~= "custom" then
                DH.Modifiers:ApplyPreset(value)
            end
            refreshModifierControls()
        end)
    Settings.CreateDropdown(category, preset, presetOptions,
        "Which gamepad buttons act as Shift, Ctrl and Alt. Map the back grips to "
        .. "keyboard modifiers in Steam Input; they work alongside these.")

    for _, key in ipairs(DH.Modifiers.KEYS) do
        local setting = Settings.RegisterProxySetting(category, var("MOD_" .. key:upper()),
            Settings.VarType.String, key .. " button", DH.Modifiers.PRESETS.blizzard[key],
            function()
                return DH.db.modifiers and DH.db.modifiers[key] or "NONE"
            end,
            function(value)
                DH.db.manageModifiers = true
                DH.Modifiers:Set(key, value)
                Settings.NotifyUpdate(var("PRESET"))
            end)
        Settings.CreateDropdown(category, setting, buttonOptions(key),
            "Gamepad button that acts as " .. key .. ".")
    end

    local manage = Settings.RegisterProxySetting(category, var("MANAGE"),
        Settings.VarType.Boolean, "Re-apply at login", true,
        function() return DH.db.manageModifiers end,
        function(value)
            DH.db.manageModifiers = value
            if value then DH.Modifiers:Apply() end
        end)
    Settings.CreateCheckbox(category, manage,
        "Set the modifier buttons above every time you log in, in case "
        .. "something else changed them.")

    -- Indicator ------------------------------------------------------------

    local shown = Settings.RegisterProxySetting(category, var("INDICATOR_SHOWN"),
        Settings.VarType.Boolean, "Show modifier indicator", true,
        function() return DH.db.indicator.shown end,
        function(value)
            DH.db.indicator.shown = value
            DH.Indicator:ApplySettings()
        end)
    Settings.CreateCheckbox(category, shown,
        "A small bar that lights up SHIFT, CTRL and ALT while held.")

    local locked = Settings.RegisterProxySetting(category, var("INDICATOR_LOCKED"),
        Settings.VarType.Boolean, "Lock indicator position", false,
        function() return DH.db.indicator.locked end,
        function(value)
            DH.db.indicator.locked = value
            DH.Indicator:ApplySettings()
        end)
    Settings.CreateCheckbox(category, locked,
        "Unlock to drag the indicator with the touchscreen or trackpad.")

    local scale = Settings.RegisterProxySetting(category, var("INDICATOR_SCALE"),
        Settings.VarType.Number, "Indicator size", 1,
        function() return DH.db.indicator.scale or 1 end,
        function(value)
            DH.db.indicator.scale = value
            DH.Indicator:ApplySettings()
        end)
    local sliderOptions = Settings.CreateSliderOptions(0.5, 2, 0.1)
    sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return string.format("%d%%", math.floor(value * 100 + 0.5))
    end)
    Settings.CreateSlider(category, scale, sliderOptions)

    local reset = CreateSettingsButtonInitializer("", "Reset indicator position",
        function() DH.Indicator:ResetPosition() end,
        "Move the indicator back to its default spot.", true)
    SettingsPanel:GetLayout(category):AddInitializer(reset)

    Settings.RegisterAddOnCategory(category)
end

function O:Open()
    if self.category then
        Settings.OpenToCategory(self.category:GetID())
        return true
    end
    return false
end

function O:OnLogin()
    self:Build()
end
