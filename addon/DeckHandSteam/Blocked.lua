-- DeckHand: report blocked actions.
--
-- When WoW blocks an add-on, the popup doesn't say what was blocked. The
-- ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN events do: print it in chat
-- and keep the last few, so problems can be pinned down.

local ADDON_NAME, DH = ...
local B = DH:RegisterModule("Blocked", {})
DH.Blocked = B

local function onBlocked(event, addon, func)
    if addon ~= ADDON_NAME then return end
    local list = DH.db and DH.db.blocked
    if list then
        table.insert(list, 1, {
            event = event,
            func = tostring(func),
            combat = InCombatLockdown() and true or false,
            setup = DH.GripSetup and DH.GripSetup:IsShown() or false,
            version = DH.version,
        })
        while #list > 5 do table.remove(list) end
    end
    DH:Print("|cffff6060was blocked calling %s%s.|r Please report this.", tostring(func),
        InCombatLockdown() and " (in combat)" or "")
end

DH:On("ADDON_ACTION_BLOCKED", onBlocked)
DH:On("ADDON_ACTION_FORBIDDEN", onBlocked)
