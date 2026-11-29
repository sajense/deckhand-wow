-- DeckHand: in-game settings page (Options → AddOns → DeckHand).
-- Uses Blizzard's own settings controls, so it works with gamepad
-- navigation just like the rest of the options menu.

local _, DH = ...
local O = DH:RegisterModule("Options", {})
DH.Options = O

local VAR_PREFIX = "DECKHAND_"
local function var(name) return VAR_PREFIX .. name end

function O.Refresh()
    Settings.NotifyUpdate(var("GRIPS_ENABLED"))
    Settings.NotifyUpdate(var("GRIPS_SETUP"))
    Settings.NotifyUpdate(var("TESTER_SHOWN"))
    Settings.NotifyUpdate(var("TESTER_LOCKED"))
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
    local T = DH.GripTester
    local G = DH.Grips
    local category = Settings.RegisterVerticalLayoutCategory("DeckHand")
    self.category = category

    -- Grips -----------------------------------------------------------------

    checkbox(category, "GRIPS_ENABLED", "Use back grips", true,
        function() return DH.db.grips.enabled end,
        function(value) G:SetEnabled(value) end,
        "L4, R4, L5 and R5 cast the spells you put on them. Hold LT, RT or "
        .. "both while pressing a grip for its other layers. Needs DeckHand's "
        .. "Steam Input template (installed from the DeckHand Decky plugin).")

    checkbox(category, "GRIPS_SETUP", "Show DeckHand window", false,
        function() return DH.GripSetup:IsShown() end,
        function(value) DH.GripSetup:SetShown(value) end,
        "The DeckHand window has two tabs at the bottom. Grips: all 16 grip "
        .. "slots next to your spells, macros and bag items. Macros: create and "
        .. "edit macros with the D-pad.")

    local macros = CreateSettingsButtonInitializer("", "Open macro editor",
        function() DH.GripSetup:ShowTab(2) end,
        "Opens the DeckHand window on its Macros tab.", true)
    SettingsPanel:GetLayout(category):AddInitializer(macros)

    local function slider(key, label, default, min, max, step, field, fmt, tooltip)
        local setting = Settings.RegisterProxySetting(category, var(key),
            Settings.VarType.Number, label, default,
            function() return DH.db.grips[field] end,
            function(value)
                DH.db.grips[field] = value
                G:Refresh()
            end)
        local options = Settings.CreateSliderOptions(min, max, step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, fmt)
        Settings.CreateSlider(category, setting, options, tooltip)
    end
    slider("GRIPS_GAP", "Grip distance from crossbar", 12, -60, 300, 4, "gap", nil,
        "Space between the crossbar and the grip buttons on each side.")
    slider("GRIPS_HEIGHT", "Grip height", 0, -200, 200, 4, "height", nil,
        "Move the grip buttons up or down relative to the crossbar.")
    -- Size in whole percent steps (60-160) so the slider never lands between
    -- steps; stored as a scale factor.
    local size = Settings.RegisterProxySetting(category, var("GRIPS_SCALE"),
        Settings.VarType.Number, "Grip button size", 100,
        function() return math.floor((DH.db.grips.scale or 1) * 100 + 0.5) end,
        function(value)
            DH.db.grips.scale = value / 100
            G:Refresh()
        end)
    local sizeOptions = Settings.CreateSliderOptions(60, 160, 10)
    sizeOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return string.format("%d%%", value)
    end)
    Settings.CreateSlider(category, size, sizeOptions, "Size of the grip buttons.")

    -- Grip tester -------------------------------------------------------------

    checkbox(category, "TESTER_SHOWN", "Show grip tester", false,
        function() return DH.db.tester.shown end,
        function(value)
            DH.db.tester.shown = value
            T:ApplySettings()
        end,
        "Lights up L4, R4, L5 and R5 while held (keys F6-F9 from DeckHand's "
        .. "Steam Input template) and shows the last key WoW received.")

    checkbox(category, "TESTER_LOCKED", "Lock grip tester position", false,
        function() return DH.db.tester.locked end,
        function(value)
            DH.db.tester.locked = value
            T:ApplySettings()
        end,
        "Unlock to drag the tester with the touchscreen or trackpad.")

    local reset = CreateSettingsButtonInitializer("", "Reset tester position",
        function() T:ResetPosition() end,
        "Move the grip tester back to its default spot.", true)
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
