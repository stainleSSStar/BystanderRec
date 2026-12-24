-- BystanderRec - rdzen: zbieranie danych z combat loga (WoW 3.3.5a)
local ADDON, ns = ...

local band = bit.band
local GetTime, UnitGUID, UnitName, UnitExists = GetTime, UnitGUID, UnitName, UnitExists
local UnitAffectingCombat, GetSpellInfo = UnitAffectingCombat, GetSpellInfo
local pairs, ipairs, wipe, max, min = pairs, ipairs, wipe, math.max, math.min
local tinsert, tremove = table.insert, table.remove

local GROUP_MASK = 0x7      -- moje / party / raid
local TYPE_PLAYER = 0x400
local MAX_HISTORY = 15
local END_DELAY = 2.5       -- sekundy bez walki, po ktorych segment sie konczy
local ACTIVE_GAP = 3.5      -- przerwa liczona jeszcze jako aktywnosc
local OWNER_TTL = 600
local IDLE_LIMIT = 30       -- tyle sekund bez obrazen konczy walke, nawet gdy ktos "utknal" w walce
local HOSTILE = 0x40
local DATA_VERSION = 1

ns.defaults = {
    mode = "damage", locked = false, shown = true, barHeight = 16, scale = 1,
    width = 280, height = 194, minimap = true, minimapAngle = 215,
    fix = true, fixAggressive = false, fixVerbose = false, askReset = true, mergePets = true, reportCount = 10,
}

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff3333BystanderRec:|r " .. msg)
end

---------------------------------------------------------------------------
-- Sklad grupy, klasy i wlasciciele petow
---------------------------------------------------------------------------
local units, petUnits = {}, {}   -- aktualne unity grupy
local classes = {}               -- guid -> klasa
local members = {}               -- guidy graczy z grupy
local owners = {}                -- guid peta/totemu -> {guid, name, t}
ns.units, ns.owners = units, owners

local function setOwner(petGUID, ownerGUID, ownerName)
    if not petGUID or petGUID == ownerGUID then return end
    local o = owners[petGUID]
    if not o then o = {}; owners[petGUID] = o end
    o.guid, o.name, o.t = ownerGUID, ownerName, GetTime()
end

function ns.ScanRoster()
    wipe(units); wipe(petUnits); wipe(members)
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            units[i] = "raid" .. i
            petUnits[i] = "raidpet" .. i
        end
    else
        units[1], petUnits[1] = "player", "pet"
        for i = 1, GetNumPartyMembers() do
            units[i + 1] = "party" .. i
            petUnits[i + 1] = "partypet" .. i
        end
    end
    for i = 1, #units do
        local guid = UnitGUID(units[i])
        if guid then
            members[guid] = true
            local _, class = UnitClass(units[i])
            if class then classes[guid] = class end
            local pet = UnitGUID(petUnits[i])
            if pet then setOwner(pet, guid, (UnitName(units[i]))) end
        end
    end
end

local function groupInCombat()
    for i = 1, #units do
        if UnitAffectingCombat(units[i]) or UnitAffectingCombat(petUnits[i]) then return true end
    end
    return false
end

local function classOf(guid, flags)
    local c = classes[guid]
    if c then return c end
    if flags and band(flags, TYPE_PLAYER) ~= 0 then
        local _, class = GetPlayerInfoByGUID(guid)
        if class then classes[guid] = class end
        return class
    end
end

-- Zwraca guid i nazwe gracza, ktoremu przypisac zdarzenie, oraz nazwe peta.
local function resolve(guid, name, flags)
    if not guid then return end
    local inGroup = band(flags, GROUP_MASK) ~= 0
    local o = owners[guid]
    if o and band(flags, TYPE_PLAYER) == 0 then
        -- mob po zakonczonej kontroli umyslu znowu jest wrogiem, a nie petem
        if not inGroup and band(flags, HOSTILE) ~= 0 then return end
        local g, n = o.guid, o.name
        for _ = 1, 3 do             -- np. zywiolak -> totem -> szaman
            local up = owners[g]
            if not up then break end
            g, n = up.guid, up.name
        end
        if inGroup or members[g] then return g, n, name end
        return
    end
    if inGroup then return guid, name end
end

---------------------------------------------------------------------------
-- Segmenty
---------------------------------------------------------------------------
local cur              -- trwajaca walka albo nil
local lastCombat = 0
local targets2 = {}    -- {cur, total}

local function newSegment(name)
    return { name = name, players = {}, time = 0, damage = 0, heal = 0, taken = 0 }
end

local function getPlayer(seg, guid, name, flags)
    local p = seg.players[guid]
    if not p then
        p = {
            guid = guid, name = name or "?",
            damage = 0, heal = 0, over = 0, absorb = 0, taken = 0,
            deaths = 0, interrupts = 0, dispels = 0, active = 0,
            dmg = {}, hl = {}, tk = {}, targets = {}, int = {}, dis = {}, log = {}, pets = {},
        }
        seg.players[guid] = p
    end
    if not p.class then p.class = classOf(guid, flags) end
    if name and p.name ~= name and name ~= UNKNOWN then p.name = name end
    return p
end

-- Udzial peta w wyniku gracza. Suma gracza zawsze zawiera pety, a okno
-- odejmuje je dopiero przy wyswietlaniu, wiec opcja dziala tez wstecz.
local function getPet(p, name)
    if not p.pets then p.pets = {} end
    local q = p.pets[name]
    if not q then
        q = { damage = 0, heal = 0, over = 0, targets = {} }
        p.pets[name] = q
    end
    return q
end

local function getSpell(list, key, id)
    local s = list[key]
    if not s then
        s = { id = id, total = 0, n = 0, crit = 0, max = 0, miss = 0, over = 0, kinds = {} }
        list[key] = s
    end
    return s
end

-- kind: "hit", "crit", "glance"; do dolnej tabeli w oknie szczegolow
local function addHit(s, amount, kind)
    s.total, s.n = s.total + amount, s.n + 1
    if kind == "crit" then s.crit = s.crit + 1 end
    if amount > s.max then s.max = amount end
    local k = s.kinds[kind]
    if not k then
        k = { n = 0, total = 0, min = amount, max = amount }
        s.kinds[kind] = k
    end
    k.n, k.total = k.n + 1, k.total + amount
    if amount < k.min then k.min = amount end
    if amount > k.max then k.max = amount end
end

function ns.SegTime(seg)
    if seg == cur then return max(1, seg.last - seg.start) end
    if seg == ns.char.total and cur then
        return max(1, seg.time + max(1, cur.last - cur.start))
    end
    return max(1, seg.time)
end

function ns.GetCurrent() return cur or ns.char.history[1] end
function ns.InFight() return cur ~= nil end

local scanShields

local function startSegment()
    local now = GetTime()
    ns.ScanRoster()
    cur = newSegment(nil)
    cur.start, cur.last = now, now
    cur.clock = date("%H:%M")
    lastCombat = now
    targets2[1], targets2[2] = cur, ns.char.total
    for _, p in pairs(ns.char.total.players) do p.last = nil end
    scanShields()
end

-- Nazwa walki: boss, a jesli go nie bylo - cel, ktory dostal najwiecej obrazen.
function ns.SegName(seg)
    if seg.name then return seg.name end
    local sum, best, bestV = {}, nil, 0
    for _, p in pairs(seg.players) do
        for t, v in pairs(p.targets) do
            sum[t] = (sum[t] or 0) + v
            if sum[t] > bestV then best, bestV = t, sum[t] end
        end
    end
    return best or "Walka"
end

local function finishSegment()
    local seg = cur
    if not seg then return end
    local total = ns.char.total
    seg.time = max(1, seg.last - seg.start)
    seg.name = ns.SegName(seg)
    total.time = total.time + seg.time
    seg.start, seg.last = nil, nil
    cur = nil
    for _, p in pairs(seg.players) do p.last = nil end
    if seg.damage > 0 or seg.taken > 0 then
        tinsert(ns.char.history, 1, seg)
        while #ns.char.history > MAX_HISTORY do tremove(ns.char.history) end
    end
    local now = GetTime()
    for guid, o in pairs(owners) do
        if now - o.t > OWNER_TTL then owners[guid] = nil end
    end
    ns.ScanRoster()
    if ns.OnFightEnd then ns.OnFightEnd(seg) end
end
ns.FinishSegment = finishSegment

function ns.Reset()
    cur = nil
    ns.char.total = newSegment("Calosc")
    ns.char.history = {}
    if ns.OnReset then ns.OnReset() end
end

---------------------------------------------------------------------------
-- Zapisywanie zdarzen
---------------------------------------------------------------------------
local function touch(p, now)
    if p.last then p.active = p.active + min(ACTIVE_GAP, max(0, now - p.last)) end
    p.last = now
end

local function spellKey(name, pet, dot)
    name = name or "?"
    if dot then name = name .. " (DoT)" end
    if pet then name = pet .. ": " .. name end
    return name
end

local function addDamage(guid, name, flags, pet, id, spell, dot, target, amount, kind)
    local now, key = GetTime(), spellKey(spell, pet, dot)
    for i = 1, 2 do
        local seg = targets2[i]
        local p = getPlayer(seg, guid, name, flags)
        seg.damage = seg.damage + amount
        p.damage = p.damage + amount
        touch(p, now)
        local s = getSpell(p.dmg, key, id)
        addHit(s, amount, kind)
        target = target or "?"
        p.targets[target] = (p.targets[target] or 0) + amount
        if pet then
            local q = getPet(p, pet)
            s.pet = pet
            q.damage = q.damage + amount
            q.targets[target] = (q.targets[target] or 0) + amount
        end
    end
end

local function addMiss(guid, name, flags, pet, id, spell, dot, why)
    local key = spellKey(spell, pet, dot)
    for i = 1, 2 do
        local s = getSpell(getPlayer(targets2[i], guid, name, flags).dmg, key, id)
        s.miss = s.miss + 1
        s.pet = pet
        why = why or "MISS"
        local k = s.kinds[why]
        if not k then k = { n = 0, miss = true }; s.kinds[why] = k end
        k.n = k.n + 1
    end
end

local function addHeal(guid, name, flags, pet, id, spell, amount, over, kind, isAbsorb)
    local now, key = GetTime(), spellKey(spell, pet)
    for i = 1, 2 do
        local seg = targets2[i]
        local p = getPlayer(seg, guid, name, flags)
        seg.heal = seg.heal + amount
        p.heal = p.heal + amount
        p.over = p.over + over
        if isAbsorb then p.absorb = p.absorb + amount else touch(p, now) end
        local s = getSpell(p.hl, key, id)
        s.over = s.over + over
        if pet then
            local q = getPet(p, pet)
            s.pet = pet
            q.heal, q.over = q.heal + amount, q.over + over
        end
        addHit(s, amount, kind)
    end
end

local function addTaken(guid, name, flags, id, spell, source, amount, kind)
    local key = source and (spell .. " (" .. source .. ")") or spell
    for i = 1, 2 do
        local seg = targets2[i]
        local p = getPlayer(seg, guid, name, flags)
        seg.taken = seg.taken + amount
        p.taken = p.taken + amount
        local s = getSpell(p.tk, key, id)
        addHit(s, amount, kind)
    end
end

local function addCount(field, list, guid, name, flags, id, what)
    for i = 1, 2 do
        local p = getPlayer(targets2[i], guid, name, flags)
        p[field] = p[field] + 1
        local s = getSpell(p[list], what or "?", id)
        s.total, s.n = s.total + 1, s.n + 1
    end
end

---------------------------------------------------------------------------
-- Tarcze: w 3.3.5 log nie podaje, czyja tarcza pochlonela cios,
-- wiec przypisujemy pochloniecie na podstawie aktywnych aur (szacunek).
---------------------------------------------------------------------------
local MAGIC = 126 -- wszystko poza fizycznymi
local shieldInfo, shieldNames = {}, {}
do
    local list = { -- id, maska szkol (nil = wszystko); kolejnosc = priorytet
        { 48707, MAGIC }, { 50461, MAGIC },              -- Anti-Magic Shell / Zone
        { 43010, 4 }, { 43012, 16 }, { 47891, 32 },      -- Fire / Frost / Shadow Ward
        { 58597 }, { 47753 }, { 48066 }, { 64413 },      -- Sacred Shield, Divine Aegis, PW:S, Val'anyr
        { 47986 }, { 62606 }, { 43039 }, { 43020 },      -- Sacrifice, Savage Defense, Ice Barrier, Mana Shield
    }
    for i, v in ipairs(list) do
        local name = GetSpellInfo(v[1])
        if name and not shieldInfo[name] then
            shieldInfo[name] = { prio = i, school = v[2], id = v[1] }
            shieldNames[#shieldNames + 1] = name
        end
    end
end

local shields = {} -- guid celu -> nazwa tarczy -> {guid, name, flags, t, gone}

local function shieldOn(dst, spell, guid, name, flags)
    local list = shields[dst]
    if not list then list = {}; shields[dst] = list end
    local s = list[spell]
    if not s then s = {}; list[spell] = s end
    s.guid, s.name, s.flags, s.t, s.gone = guid, name, flags, GetTime(), nil
end

function scanShields()
    for i = 1, #units do
        local guid = UnitGUID(units[i])
        if guid then
            for _, n in ipairs(shieldNames) do
                local name, _, _, _, _, _, _, caster = UnitBuff(units[i], n)
                if name and caster and UnitGUID(caster) then
                    shieldOn(guid, n, UnitGUID(caster), (UnitName(caster)), TYPE_PLAYER + 4)
                end
            end
        end
    end
end

local function creditAbsorb(dst, amount, school)
    local list = shields[dst]
    if not list then return end
    local now = GetTime()
    local best, bestName, bestScore
    for n, s in pairs(list) do
        local info = shieldInfo[n]
        if (s.gone and now - s.gone > 0.4) or now - s.t > 65 then
            list[n] = nil
        elseif not info.school or band(info.school, school or 1) ~= 0 then
            -- tarcza zdjeta przed chwila pekla wlasnie od tego ciosu
            local score = info.prio - (s.gone and 100 or 0)
            if not bestScore or score < bestScore then best, bestName, bestScore = s, n, score end
        end
    end
    if best then
        local g, n = resolve(best.guid, best.name, best.flags)
        if g then addHeal(g, n, best.flags, nil, shieldInfo[bestName].id, bestName, amount, 0, "hit", true) end
    end
end

---------------------------------------------------------------------------
-- Historia ciosow przed smiercia (bufor cykliczny, bez smieci dla GC)
---------------------------------------------------------------------------
local RING = 12
local rings = {}

local function ringAdd(guid, spell, source, amount, heal)
    local r = rings[guid]
    if not r then r = { pos = 0 }; rings[guid] = r end
    r.pos = r.pos % RING + 1
    local e = r[r.pos]
    if not e then e = {}; r[r.pos] = e end
    e.t, e.spell, e.source, e.amount, e.heal = GetTime(), spell, source, amount, heal
end

local function addDeath(guid, name, flags)
    local now, r = GetTime(), rings[guid]
    local death = { clock = date("%H:%M:%S"), at = now - cur.start, log = {} }
    if r then
        for i = 0, RING - 1 do -- od najnowszego
            local e = r[(r.pos - 1 - i) % RING + 1]
            if e and now - e.t < 20 then
                tinsert(death.log, { t = now - e.t, spell = e.spell, source = e.source, amount = e.amount, heal = e.heal })
            end
        end
        rings[guid] = nil
    end
    for i = 1, 2 do
        local p = getPlayer(targets2[i], guid, name, flags)
        p.deaths = p.deaths + 1
        tinsert(p.log, 1, death)
        while #p.log > 5 do tremove(p.log) end
    end
end

---------------------------------------------------------------------------
-- Obsluga combat loga
---------------------------------------------------------------------------
local MELEE = "Auto-atak"
local ENV = { FALLING = "Upadek", DROWNING = "Utoniecie", FATIGUE = "Zmeczenie",
              FIRE = "Ogien", LAVA = "Lawa", SLIME = "Szlam" }

local function damage(sg, sn, sf, dg, dn, df, id, spell, dot, amount, school, absorbed, kind, env)
    amount = amount or 0
    local dstGroup = band(df or 0, GROUP_MASK) ~= 0
    local g, n, pet = resolve(sg, sn, sf or 0)
    local attack = g and not dstGroup
    local hurt = dstGroup and band(df, TYPE_PLAYER) ~= 0
    if not attack and not hurt then return end

    if not cur then
        -- walki nie zaczyna dot, upadek ani obrazenia od swoich
        if dot or env or (hurt and g) then return end
        startSegment()
    end
    if not env then cur.last = GetTime() end

    if attack then
        if amount > 0 then addDamage(g, n, sf, pet, id, spell, dot, dn, amount, kind) end
    else
        if amount > 0 then
            addTaken(dg, dn, df, id, spell, sn, amount, kind)
            ringAdd(dg, spell, sn, amount, false)
        end
        if absorbed and absorbed > 0 then creditAbsorb(dg, absorbed, school) end
    end
end

local function missed(sg, sn, sf, dg, dn, df, id, spell, dot, school, kind, amount)
    if band(df or 0, GROUP_MASK) ~= 0 then
        if cur and kind == "ABSORB" and amount and amount > 0 then creditAbsorb(dg, amount, school) end
        return
    end
    local g, n, pet = resolve(sg, sn, sf or 0)
    if g and cur then addMiss(g, n, sf, pet, id, spell, dot, kind) end
end

local function spellDamage(sg, sn, sf, dg, dn, df, id, spell, _, amount, _, school, _, _, absorbed, crit)
    damage(sg, sn, sf, dg, dn, df, id, spell, false, amount, school, absorbed, crit and "crit" or "hit")
end

local function spellHeal(sg, sn, sf, dg, dn, df, id, spell, _, amount, over, _, crit)
    if not cur then return end
    local g, n, pet = resolve(sg, sn, sf or 0)
    if not g then return end
    over = over or 0
    local eff = max(0, amount - over)
    addHeal(g, n, sf, pet, id, spell, eff, over, crit and "crit" or "hit")
    if eff > 0 and band(df or 0, GROUP_MASK) ~= 0 and band(df, TYPE_PLAYER) ~= 0 then
        ringAdd(dg, spell, sn, eff, true)
    end
end

local function dispel(sg, sn, sf, dg, dn, df, _, _, _, exId, exName)
    if not cur then return end
    local g, n = resolve(sg, sn, sf or 0)
    if g then addCount("dispels", "dis", g, n, sf, exId, exName) end
end

local function summon(sg, sn, sf, dg)
    if sg and (band(sf or 0, GROUP_MASK) ~= 0 or owners[sg]) then setOwner(dg, sg, sn) end
end

local function aura(sg, sn, sf, dg, _, df, _, spell)
    if shieldInfo[spell] and band(df or 0, GROUP_MASK) ~= 0 then shieldOn(dg, spell, sg, sn, sf or 0) end
end

local handlers = {
    SWING_DAMAGE = function(sg, sn, sf, dg, dn, df, amount, _, school, _, _, absorbed, crit, glancing)
        damage(sg, sn, sf, dg, dn, df, 6603, MELEE, false, amount, school, absorbed,
            crit and "crit" or glancing and "glance" or "hit")
    end,
    SPELL_DAMAGE = spellDamage, RANGE_DAMAGE = spellDamage, DAMAGE_SHIELD = spellDamage,
    DAMAGE_SPLIT = spellDamage, SPELL_BUILDING_DAMAGE = spellDamage,
    SPELL_PERIODIC_DAMAGE = function(sg, sn, sf, dg, dn, df, id, spell, _, amount, _, school, _, _, absorbed, crit)
        damage(sg, sn, sf, dg, dn, df, id, spell, true, amount, school, absorbed, crit and "crit" or "hit")
    end,
    ENVIRONMENTAL_DAMAGE = function(_, _, _, dg, dn, df, kind, amount, _, school, _, _, absorbed)
        damage(nil, nil, 0, dg, dn, df, nil, ENV[kind] or "Otoczenie", false, amount, school, absorbed, "hit", true)
    end,
    SWING_MISSED = function(sg, sn, sf, dg, dn, df, kind, amount)
        missed(sg, sn, sf, dg, dn, df, 6603, MELEE, false, 1, kind, amount)
    end,
    SPELL_MISSED = function(sg, sn, sf, dg, dn, df, id, spell, school, kind, amount)
        missed(sg, sn, sf, dg, dn, df, id, spell, false, school, kind, amount)
    end,
    SPELL_PERIODIC_MISSED = function(sg, sn, sf, dg, dn, df, id, spell, school, kind, amount)
        missed(sg, sn, sf, dg, dn, df, id, spell, true, school, kind, amount)
    end,
    SPELL_HEAL = spellHeal, SPELL_PERIODIC_HEAL = spellHeal,
    SPELL_INTERRUPT = function(sg, sn, sf, dg, dn, df, _, _, _, exId, exName)
        if not cur then return end
        local g, n = resolve(sg, sn, sf or 0)
        if g then addCount("interrupts", "int", g, n, sf, exId, exName) end
    end,
    SPELL_DISPEL = dispel, SPELL_STOLEN = dispel,
    SPELL_SUMMON = summon, SPELL_CREATE = summon,
    SPELL_AURA_APPLIED = aura, SPELL_AURA_REFRESH = aura,
    SPELL_AURA_REMOVED = function(_, _, _, dg, _, _, _, spell)
        local s = shieldInfo[spell] and shields[dg] and shields[dg][spell]
        if s then s.gone = GetTime() end
    end,
    UNIT_DIED = function(_, _, _, dg, dn, df)
        if cur and band(df or 0, GROUP_MASK) ~= 0 and band(df, TYPE_PLAYER) ~= 0
            and not UnitIsFeignDeath(dn) then
            addDeath(dg, dn, df)
        end
    end,
}
handlers.RANGE_MISSED = handlers.SPELL_MISSED
handlers.DAMAGE_SHIELD_MISSED = handlers.SPELL_MISSED

function ns.OnLogEvent(_, event, ...)
    local h = handlers[event]
    if h then h(...) end
end

---------------------------------------------------------------------------
-- Rytm: koniec walki, wykrywanie bossa
---------------------------------------------------------------------------
local function findBoss()
    for i = 1, 4 do
        if UnitExists("boss" .. i) then return (UnitName("boss" .. i)) end
    end
    for i = 1, #units do
        local t = units[i] .. "target"
        if UnitExists(t) and UnitClassification(t) == "worldboss" and UnitAffectingCombat(t) then
            return (UnitName(t))
        end
    end
end

function ns.Tick()
    if not cur then return end
    local now = GetTime()
    if not cur.boss then
        local boss = findBoss()
        if boss then cur.boss, cur.name = true, boss end
    end
    if now - cur.last > IDLE_LIMIT then
        finishSegment()
    elseif groupInCombat() then
        lastCombat = now
    elseif now - lastCombat > END_DELAY and now - cur.last > END_DELAY then
        finishSegment()
    end
end

---------------------------------------------------------------------------
-- Zdarzenia
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
ns.frame = f
local ev = {}

function ev.ADDON_LOADED(name)
    if name ~= ADDON then return end
    BystanderRecDB = BystanderRecDB or {}
    BystanderRecCharDB = BystanderRecCharDB or {}
    ns.db, ns.char = BystanderRecDB, BystanderRecCharDB
    for k, v in pairs(ns.defaults) do
        if ns.db[k] == nil then ns.db[k] = v end
    end
    if ns.char.version ~= DATA_VERSION then
        wipe(ns.char)
        ns.char.version = DATA_VERSION
    end
    ns.char.total = ns.char.total or newSegment("Calosc")
    ns.char.history = ns.char.history or {}
    ns.BuildUI()
    f:UnregisterEvent("ADDON_LOADED")
    for _, e in ipairs({ "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT",
        "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "UNIT_PET",
        "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
        f:RegisterEvent(e)
    end
end

function ev.PLAYER_ENTERING_WORLD()
    ns.ScanRoster()
    local name, kind = GetInstanceInfo()
    if kind == "party" or kind == "raid" then
        if ns.char.instance ~= name then
            ns.char.instance = name
            if ns.db.askReset and #ns.char.history > 0 then StaticPopup_Show("BYSTANDERREC_RESET") end
        end
    end
end

-- Dane testowe nie sa prawdziwa walka: nie trzymamy ich obok siebie ani w zapisie.
local function dropTest()
    for i = #ns.char.history, 1, -1 do
        if ns.char.history[i].test then tremove(ns.char.history, i) end
    end
end

function ev.PLAYER_LOGOUT()
    finishSegment()
    dropTest()
end
ev.RAID_ROSTER_UPDATE = ns.ScanRoster
ev.PARTY_MEMBERS_CHANGED = ns.ScanRoster
ev.UNIT_PET = ns.ScanRoster
ev.UNIT_ENTERED_VEHICLE = ns.ScanRoster
ev.UNIT_EXITED_VEHICLE = ns.ScanRoster

f:SetScript("OnEvent", function(_, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        ns.lastLog = GetTime()
        return ns.OnLogEvent(...)
    end
    ev[event](...)
end)
f:RegisterEvent("ADDON_LOADED")

local acc = 0
f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    if ns.db then ns.Tick() end
end)

---------------------------------------------------------------------------
-- Dane testowe (/brec test)
---------------------------------------------------------------------------
local function fakeHits(s, total, n, crits)
    local avg = total / (n + crits)          -- kryt = 2x zwykle trafienie
    s.total, s.n, s.crit, s.max = total, n, crits, floor(avg * 2.3)
    s.kinds.hit = { n = n - crits, total = avg * (n - crits), min = floor(avg * 0.8), max = floor(avg * 1.2) }
    if crits > 0 then
        s.kinds.crit = { n = crits, total = avg * 2 * crits, min = floor(avg * 1.7), max = floor(avg * 2.3) }
    end
end

function ns.LoadTest()
    if cur then return false end
    dropTest()
    local seg = newSegment("Test: Lord Marrowgar")
    seg.time, seg.clock, seg.boss, seg.test = 214, date("%H:%M"), true, true
    local roster = {
        { "Zabojca", "ROGUE", 2210000, 0 }, { "Magnus", "MAGE", 2090000, 0 },
        { "Lodowa", "DEATHKNIGHT", 1980000, 21000 }, { "Strzelec", "HUNTER", 1840000, 0 },
        { "Czarnoksa", "WARLOCK", 1795000, 32000 }, { "Rozpruwacz", "WARRIOR", 1610000, 0 },
        { "Piorunek", "SHAMAN", 1420000, 64000 }, { "Tarczownik", "PALADIN", 690000, 118000 },
        { "Swiatlosc", "PRIEST", 42000, 1390000 }, { "Lisciasta", "DRUID", 11000, 1520000 },
    }
    for i, r in ipairs(roster) do
        local p = getPlayer(seg, "test" .. i, r[1], 0)
        p.class, p.damage, p.heal, p.active = r[2], r[3], r[4], 214 - i * 4
        p.over, p.taken = floor(r[4] * 0.3), 60000 + i * 9000
        p.targets["Lord Marrowgar"] = floor(r[3] * 0.85)
        p.targets["Bone Spike"] = r[3] - p.targets["Lord Marrowgar"]
        for k, share in ipairs({ 0.45, 0.35, 0.2 }) do
            local key = k == 1 and MELEE or ("Zdolnosc " .. k)
            local s = getSpell(p.dmg, key, 6603)
            fakeHits(s, floor(r[3] * share), 90, 34)
            if k == 1 then s.miss = 7; s.kinds.DODGE = { n = 4, miss = true }; s.kinds.MISS = { n = 3, miss = true } end
            if r[4] > 0 then
                local h = getSpell(p.hl, "Leczenie " .. k, 48071)
                fakeHits(h, floor(r[4] * share), 60, 18)
                h.over = floor(p.over * share)
            end
        end
        if r[2] == "HUNTER" then
            local s, q = getSpell(p.dmg, "Wilk: Zdolnosc 3", 6603), getPet(p, "Wilk")
            fakeHits(s, p.dmg["Zdolnosc 3"].total, 90, 34)
            p.dmg["Zdolnosc 3"] = nil
            s.pet, q.damage = "Wilk", s.total
            q.targets["Lord Marrowgar"] = s.total
        end
        local t = getSpell(p.tk, "Bone Storm (Lord Marrowgar)", 69076)
        fakeHits(t, p.taken, 12, 0)
        p.interrupts, p.dispels = i % 3, i % 4
        if p.interrupts > 0 then getSpell(p.int, "Shadow Bolt", 47809).total = p.interrupts end
        if p.dispels > 0 then getSpell(p.dis, "Curse of Agony", 47864).total = p.dispels end
        seg.damage, seg.heal, seg.taken = seg.damage + r[3], seg.heal + r[4], seg.taken + p.taken
    end
    local v = seg.players.test1
    v.deaths = 1
    v.log[1] = { clock = date("%H:%M:%S"), at = 180, log = {
        { t = 0.1, spell = "Coldflame", source = "Lord Marrowgar", amount = 9200 },
        { t = 0.9, spell = "Flash Heal", source = "Swiatlosc", amount = 5100, heal = true },
        { t = 1.4, spell = "Bone Storm", source = "Lord Marrowgar", amount = 11000 } } }
    tinsert(ns.char.history, 1, seg)
    while #ns.char.history > MAX_HISTORY do tremove(ns.char.history) end
    return true
end
