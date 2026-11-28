-- DeckHand: cast animation on grip buttons, like the crossbar's.
--
-- Uses Blizzard's own ActionButtonCastingAnimFrameTemplate (the fill sweep,
-- inner glow and finishing burst every action button has), with the art
-- and sizes the gamepad crossbar uses for its square buttons
-- (Blizzard_GamepadActionBars, square style, expanded).

local _, DH = ...
local C = DH:RegisterModule("CastAnim", {})
DH.CastAnim = C

local ART = {
    castGlow = "gamepad-actionbar-squareslot-casting",
    channelGlow = "gamepad-actionbar-squareslot-channel",
    castFill = "gamepad-hud-actionbar-cast-fill",
    channelFill = "gamepad-hud-actionbar-channel-fill",
    castBurst = "gamepad-hud-actionbar-casting-complete-glow",
    channelBurst = "gamepad-hud-actionbar-channel-complete-glow",
    fillMask = "UI-HUD-ActionBar-IconFrame-Mask",
    endMask = "gamepad-actionbar-squareslot-castend-mask",
}
-- Size offsets for the expanded square button (castingAnimData in Blizzard's code).
local OFFSET = { innerGlow = -6, castFill = -6, fillMask = 10, endMask = 17 }

-- Attach the animation frame to a grip button.
function C:Attach(button)
    if button.castAnim then return end
    local ok, anim = pcall(CreateFrame, "Frame", nil, button, "ActionButtonCastingAnimFrameTemplate")
    if not ok or not anim or not anim.Fill then return end
    -- Blizzard's OnHide resets an action button's cooldown; grips have none.
    anim:SetScript("OnHide", nil)
    anim:SetAllPoints(button)
    anim:Hide()
    button.castAnim = anim
end

local function layout(button, channel)
    local anim = button.castAnim
    local fill, burst = anim.Fill, anim.EndBurst
    local w, h = button:GetWidth(), button:GetHeight()

    fill.InnerGlowTexture:SetAtlas(channel and ART.channelGlow or ART.castGlow, true)
    fill.CastFill:SetAtlas(channel and ART.channelFill or ART.castFill)
    fill.FillMask:SetAtlas(ART.fillMask)
    burst.GlowRing:SetAtlas(channel and ART.channelBurst or ART.castBurst)
    burst.EndMask:SetAtlas(ART.endMask)

    fill.InnerGlowTexture:ClearAllPoints()
    fill.InnerGlowTexture:SetPoint("CENTER", button)
    fill.InnerGlowTexture:SetSize(w + OFFSET.innerGlow, h + OFFSET.innerGlow)

    -- Casts fill from the left, channels drain from the right.
    local from = channel and w or -w
    fill.CastFill:ClearAllPoints()
    fill.CastFill:SetPoint("CENTER", button, from, 0)
    fill.CastFill:SetSize(w + OFFSET.castFill, h + OFFSET.castFill)
    fill.CastingAnim.CastFillTranslation:SetOffset(-from, 0)

    fill.FillMask:ClearAllPoints()
    fill.FillMask:SetPoint("CENTER", button)
    fill.FillMask:SetSize(w + OFFSET.fillMask, h + OFFSET.fillMask)

    burst.EndMask:ClearAllPoints()
    burst.EndMask:SetPoint("CENTER", button)
    burst.EndMask:SetSize(w + OFFSET.endMask, h + OFFSET.endMask)
end

-- Cast length in seconds. Cast info can be a secret value under Forever's
-- add-on restrictions; fall back to the spell's listed cast time.
local function castSeconds(channel, spellID)
    local ok, seconds = pcall(function()
        local _, _, _, startMs, endMs
        if channel then
            _, _, _, startMs, endMs = UnitChannelInfo("player")
        else
            _, _, _, startMs, endMs = UnitCastingInfo("player")
        end
        return (endMs - startMs) / 1000
    end)
    if ok and seconds and seconds > 0 then return seconds end
    local info = spellID and C_Spell.GetSpellInfo(spellID)
    return info and info.castTime and info.castTime / 1000 or 0
end

function C:Play(button, channel, spellID)
    local anim = button.castAnim
    if not anim then return end
    anim.Fill.CastingAnim:Stop()
    anim.EndBurst.FinishCastAnim:Stop()
    anim.EndBurst:Hide()
    layout(button, channel)
    anim.Fill.CastingAnim.CastFillTranslation:SetDuration(castSeconds(channel, spellID))
    anim.Fill.CastingAnim:Play()
    anim:Show()
    button.casting = true
end

-- Finished normally: play the burst (Blizzard's anim group shows it).
function C:Finish(button)
    local anim = button.castAnim
    if not anim or not button.casting then return end
    button.casting = nil
    if anim.Fill.CastingAnim:IsPlaying() then
        anim.Fill.CastingAnim:Stop()
        anim.EndBurst:Show()
        anim.EndBurst.FinishCastAnim:Play()
    end
end

-- Interrupted or failed: just stop.
function C:Stop(button)
    if button.castAnim then button.castAnim:Hide() end
    button.casting = nil
end

-- Grip buttons whose current layer holds this spell (any rank).
local function buttonsFor(spellID)
    local G = DH.Grips
    local found = {}
    if not G.buttons then return found end
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    if not ok then return found end
    local layer = G:CurrentLayer()
    for g, button in ipairs(G.buttons) do
        local action = G:GetAction(g, layer)
        if action and action.kind == "spell"
            and (action.id == spellID or (name and (action.name or C_Spell.GetSpellName(action.id)) == name)) then
            found[#found + 1] = button
        end
    end
    return found
end

local function forEachGrip(spellID, fn)
    local ok, list = pcall(buttonsFor, spellID)
    if not ok then return end
    for _, button in ipairs(list) do fn(button) end
end

local function allGrips(fn)
    for _, button in ipairs(DH.Grips.buttons or {}) do fn(button) end
end

function C:OnLogin()
    local f = CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    f:SetScript("OnEvent", function(_, event, _, _, spellID)
        if event == "UNIT_SPELLCAST_START" then
            forEachGrip(spellID, function(b) C:Play(b, false, spellID) end)
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
            forEachGrip(spellID, function(b) C:Play(b, true, spellID) end)
        elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            allGrips(function(b) C:Finish(b) end)
        else
            allGrips(function(b) C:Stop(b) end)
        end
    end)
    self.eventFrame = f
end
