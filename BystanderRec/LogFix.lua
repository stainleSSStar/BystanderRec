-- BystanderRec - naprawa combat loga
--
-- Blad klienta 3.3.5: po jakims czasie (czesto po zmianie strefy albo w duzym
-- rajdzie) COMBAT_LOG_EVENT_UNFILTERED przestaje przychodzic. Pomaga
-- CombatLogClearEntries(). Zamiast czyscic log na okraglo, pilnujemy sygnalow
-- niezaleznych od loga: jesli grupa cos rzuca / obrywa, a log milczy, czyscimy.
local ADDON, ns = ...

local GetTime = GetTime
local SILENCE = 1.0          -- tyle sekund ciszy po sygnale uznajemy za zaciecie
local AGGRESSIVE_EVERY = 10

ns.fixCount = 0
ns.lastLog = 0

local pending                -- czas sygnalu, na ktory log jeszcze nie odpowiedzial
local clearAt                -- zaplanowane czyszczenie profilaktyczne
local nextAggressive = 0

local function groupUnit(unit)
    return unit and (unit == "player" or unit == "pet" or unit:find("^party") or unit:find("^raid"))
end

function ns.ClearLog()
    CombatLogClearEntries()
    pending = nil
end

local f = CreateFrame("Frame")
f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
f:RegisterEvent("UNIT_COMBAT")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_REGEN_ENABLED")

f:SetScript("OnEvent", function(_, event, unit)
    if not ns.db or not ns.db.fix then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_COMBAT" then
        if not pending and groupUnit(unit) and UnitAffectingCombat(unit) then pending = GetTime() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        clearAt = GetTime() + 4      -- po zapisaniu koncowki walki
    else
        clearAt = GetTime() + 0.5
    end
end)

local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.2 then return end
    acc = 0
    if not ns.db or not ns.db.fix then pending, clearAt = nil, nil return end
    local now = GetTime()

    if pending then
        if ns.lastLog >= pending - 0.3 then
            pending = nil
        elseif now - pending > SILENCE then
            ns.ClearLog()
            ns.fixCount = ns.fixCount + 1
            if ns.db.fixVerbose then ns.Print("combat log sie zacial - odblokowano.") end
        end
    end

    if clearAt and now >= clearAt then
        clearAt = nil
        ns.ClearLog()
    end

    if ns.db.fixAggressive and now >= nextAggressive and UnitAffectingCombat("player") then
        nextAggressive = now + AGGRESSIVE_EVERY
        ns.ClearLog()
    end
end)
