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

    checkbox(category, "GRIPS_SETUP", "Show grip setup", false,
        function() return DH.GripSetup:IsShown() end,
        function(value) DH.GripSetup:SetShown(value) end,
        "Opens a grid of all 16 grip slots (4 grips x alone/LT/RT/LT+RT) next "
        .. "to a list of your spells. Tap a slot, then tap a spell.")

    -- Dropdowns rather than sliders: the settings list reuses slider frames
    -- and doesn't always draw their handle until you move onto them.
    local function choice(key, label, default, field, values, fmt, tooltip)
        local setting = Settings.RegisterProxySetting(category, var(key),
            Settings.VarType.Number, label, default,
            function() return DH.db.grips[field] end,
            function(value)
                DH.db.grips[field] = value
                G:Refresh()
            end)
        local function options()
            local container = Settings.CreateControlTextContainer()
            local current, listed = DH.db.grips[field], false
            for _, v in ipairs(values) do
                container:Add(v, fmt(v))
                if v == current then listed = true end
            end
            -- Keep a value from an earlier version selectable.
            if current and not listed then container:Add(current, fmt(current)) end
            return container:GetData()
        end
        Settings.CreateDropdown(category, setting, options, tooltip)
    end
    local function px(v) return v == 0 and "0" or string.format("%+d", v) end
    choice("GRIPS_GAP", "Grip distance from crossbar", 12, "gap",
        { -40, -20, 0, 12, 24, 40, 60, 80, 120 }, px,
        "Space between the crossbar and the grip buttons on each side.")
    choice("GRIPS_HEIGHT", "Grip height", 0, "height",
        { -80, -60, -40, -20, 0, 20, 40, 60, 80 }, px,
        "Move the grip buttons up or down relative to the crossbar.")
    choice("GRIPS_SCALE", "Grip button size", 1, "scale",
        { 0.8, 0.9, 1, 1.1, 1.2, 1.3, 1.4 },
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end,
        "Size of the grip buttons.")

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
