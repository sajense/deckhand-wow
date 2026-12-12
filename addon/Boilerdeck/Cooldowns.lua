-- Boilerdeck: cooldown swipes on grip buttons, like the crossbar's.
--
-- Each grip shows the cooldown (and global cooldown) of the action on the
-- layer you're holding. Under Forever's add-on restrictions cooldown
-- numbers can be secret in combat, so the swipe is set from a duration
-- object, which needs no numbers at all; plain numbers are the fallback.

local _, DH = ...
local C = DH:RegisterModule("Cooldowns", {})
DH.Cooldowns = C

-- At login, out of combat: a Cooldown frame covering the grip button.
function C:Attach(button)
    if button.cooldown then return end
    local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:SetAllPoints(button)
    cd:SetDrawEdge(false)
    button.cooldown = cd
end

local function secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

local function fromNumbers(cd, start, duration, enabled)
    if start and duration and not secret(start) and not secret(duration)
        and enabled ~= false and enabled ~= 0 and duration > 0 then
        cd:SetCooldown(start, duration)
    else
        cd:Clear()
    end
end

local function fromDuration(cd, id)
    local d = C_Spell.GetSpellCooldownDuration(id)
    if d then cd:SetCooldownFromDurationObject(d) else cd:Clear() end
end

local function spellCooldown(cd, id)
    -- No closures here: this runs on every cooldown event in combat.
    if pcall(fromDuration, cd, id) then return end
    local info = C_Spell.GetSpellCooldown(id)
    if info then fromNumbers(cd, info.startTime, info.duration, info.isEnabled) else cd:Clear() end
end

function C:Update(button, action)
    local cd = button.cooldown
    if not cd then return end
    if not pcall(C.Apply, cd, action) then cd:Clear() end
end

function C.Apply(cd, action)
    if not action then
        cd:Clear()
    elseif action.kind == "spell" then
        spellCooldown(cd, DH.Grips.EffectiveSpell(action))
    elseif action.kind == "item" then
        fromNumbers(cd, C_Item.GetItemCooldown(action.id))
    elseif action.kind == "macro" then
        local spellID = not action.missing and GetMacroSpell(action.id)
        if spellID then spellCooldown(cd, spellID) else cd:Clear() end
    end
end

-- All grips, for the layer you're holding now.
function C:UpdateAll()
    local G = DH.Grips
    if not G.buttons then return end
    local layer = G:CurrentLayer()
    for g, button in ipairs(G.buttons) do
        self:Update(button, G:GetAction(g, layer))
    end
end

local function updateAll() C:UpdateAll() end
DH:On("SPELL_UPDATE_COOLDOWN", updateAll)
DH:On("BAG_UPDATE_COOLDOWN", updateAll)
DH:On("ACTIONBAR_UPDATE_COOLDOWN", updateAll)
