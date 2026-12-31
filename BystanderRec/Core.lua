-- BystanderRec - rdzen: zbieranie danych z combat loga (WoW 3.3.5a)
local ADDON, ns = ...

local band = bit.band
local GetTime, UnitGUID, UnitName, UnitExists = GetTime, UnitGUID, UnitName, UnitExists
local UnitAffectingCombat, GetSpellInfo = UnitAffectingCombat, GetSpellInfo
local pairs, ipairs, wipe, max, min, floor = pairs, ipairs, wipe, math.max, math.min, math.floor
local tinsert, tremove = table.insert, table.remove

local GROUP_MASK = 0x7      -- moje / party / raid
local TYPE_PLAYER = 0x400
local TIME_KEPT = 3         -- z tylu ostatnich walk zostaja dane do wykresu
local PET_CONTROL = 0x100   -- steruje tym gracz
local END_DELAY = 2.5       -- sekundy bez walki, po ktorych segment sie konczy
local ACTIVE_GAP = 3.5      -- przerwa liczona jeszcze jako aktywnosc
local OWNER_TTL = 600
local IDLE_LIMIT = 30       -- tyle sekund bez obrazen konczy walke, nawet gdy ktos "utknal" w walce
local HOSTILE = 0x40
local DATA_VERSION = 1

-- Rodzaje postaci: ja, grupa, gracze spoza grupy, wrodzy gracze, pety, zwykle moby, elity, bossowie, nierozpoznane.
ns.KINDS = { "self", "group", "other", "hostile", "pet", "trivial", "elite", "boss", "unknown" }
local function kinds(list)
    local t = {}
    for _, k in ipairs(ns.KINDS) do t[k] = list:find(k, 1, true) and true or false end
    return t
end

ns.defaults = {
    mode = "damage", locked = false, shown = true, scale = 1, width = 280, height = 194, theme = "classic",
    minimap = true, minimapAngle = 215, reportCount = 10,
    fix = true, fixAggressive = false, fixVerbose = false,
    -- co zapisywac i co pokazywac
    show = kinds("self group other"), data = kinds("self group pet boss unknown"),
    time = kinds("self"), deaths = kinds("self group boss"),
    mergePets = true, mergeAbsorbs = true,
    zones = { none = true, party = true, raid = true, pvp = true, arena = true },
    groups = { solo = true, party = true, raid = true },
    collect = true, hideIdle = false,
    -- kasowanie
    delTime = true, delInstance = true, delInstanceNew = true, delInstanceAsk = true,
    delGroup = true, delGroupAsk = true, delRaid = true, delRaidAsk = true,
    bossOnly = false, maxFights = 15,
    -- okno i paski
    barHeight = 16, spacing = 1, totalBar = true, scrollbar = true, autoHide = false, clamp = true, strata = "LOW",
    buttons = { report = true, options = true, segment = true, reset = true, prev = true, next = true, close = true },
    rank = true, perSec = true, percent = true, numbers = "short", swap = false, font = "Arial Narrow", texture = "Bystander",
    colors = {
        title = { 1, 1, 1, 1 }, back = { 0.135, 0.128, 0.132, 0.96 }, titleText = { 1, 1, 1, 1 },
        title2 = { 1, 1, 1, 1 }, back2 = { 0.135, 0.128, 0.132, 0.96 }, titleText2 = { 1, 1, 1, 1 },
        barText = { 1, 1, 1, 1 }, total = { 0.42, 0.40, 0.41, 1 }, target = { 0.62, 0.16, 0.16, 1 }, mob = { 0.50, 0.20, 0.20, 1 },
    },
    realtime = {},
}

-- Uzupelnia brakujace ustawienia, takze w srodku tabel.
local function fill(t, from)
    for k, v in pairs(from) do
        if type(v) == "table" then
            if type(t[k]) ~= "table" then t[k] = {} end
            fill(t[k], v)
        elseif t[k] == nil then
            t[k] = v
        end
    end
end
ns.Fill = fill

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. ns.Metal.Hex() .. "Bystander|r|cff" .. ns.Metal.Hex(true) .. "Rec|r: " .. msg)
end

---------------------------------------------------------------------------
-- Sklad grupy, klasy i wlasciciele petow
---------------------------------------------------------------------------
local units, petUnits = {}, {}   -- aktualne unity grupy
local classes = {}               -- guid -> klasa
local members = {}               -- guidy graczy z grupy
local me                         -- moj guid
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
    me = UnitGUID("player")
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
        if (inGroup or members[g]) and ns.db.data.pet and ns.db.data[g == me and "self" or "group"] then return g, n, name end
        return
    end
    if inGroup and ns.db.data[guid == me and "self" or "group"] then return guid, name end
end

---------------------------------------------------------------------------
-- Moby i gracze spoza grupy
---------------------------------------------------------------------------
local mobs = {}                  -- rodzaj moba po jego numerze w grze

-- GUID z 3.3.5: 0xF130 + numer moba + numer egzemplarza
local function mobID(guid) return #guid >= 18 and guid:sub(3, 12) or guid end

local function learn(unit)
    local guid = UnitExists(unit) and not UnitIsPlayer(unit) and not UnitPlayerControlled(unit) and UnitGUID(unit)
    if not guid or mobs[mobID(guid)] == "boss" then return end
    local class = UnitClassification(unit)
    mobs[mobID(guid)] = (class == "worldboss" or UnitLevel(unit) == -1 or unit:find("^boss")) and "boss"
        or (class == "elite" or class == "rareelite") and "elite" or "trivial"
end

-- Klucz, nazwa i rodzaj kogos spoza grupy, jesli jego dane maja byc zapisywane.
-- Nierozpoznany mob jest zapisywany na probe, a decyzja zapada, gdy ktos z grupy wezmie go w cel.
local function outsider(guid, name, flags)
    if not guid or not name or band(flags, GROUP_MASK) ~= 0 then return end
    local data, kind = ns.db.data
    if band(flags, TYPE_PLAYER) ~= 0 then
        kind = band(flags, HOSTILE) ~= 0 and "hostile" or "other"
        if data[kind] then return guid, name, kind end
        return
    end
    if band(flags, PET_CONTROL) ~= 0 then return end
    kind = mobs[mobID(guid)] or "unknown"
    if data[kind] or (kind == "unknown" and (data.trivial or data.elite or data.boss)) then
        return "mob:" .. name, name, kind, mobID(guid)
    end
end

---------------------------------------------------------------------------
-- Segmenty
---------------------------------------------------------------------------
local cur              -- trwajaca walka albo nil
local lastCombat = 0
local targets2 = {}    -- {cur, total} i ewentualnie dane zbierane, gdy pytanie o czyszczenie czeka na odpowiedz
local flow = {}         -- suma od poczatku sesji: pole -> liczba, dla wykresow na zywo
local watched = {}      -- to samo dla pojedynczych graczy: guid -> pole -> liczba
ns.flow, ns.watched = flow, watched

local function newSegment(name)
    return { name = name, players = {}, time = 0, damage = 0, heal = 0, taken = 0 }
end

-- Pola gracza; stare zapisy dostaja brakujace przy wczytaniu.
local NUMBERS = { "damage", "heal", "over", "absorb", "taken", "healed", "friendly", "deaths", "interrupts", "dispels",
    "ccbreaks", "res", "power", "active", "dot", "hot" }
local LISTS = { "dmg", "hl", "tk", "hd", "ff", "targets", "int", "dis", "cb", "rs", "en", "dt", "ht", "log", "pets" }

local function complete(p)
    for _, k in ipairs(NUMBERS) do p[k] = p[k] or 0 end
    for _, k in ipairs(LISTS) do p[k] = p[k] or {} end
    return p
end

local function getPlayer(seg, guid, name, flags, kind, id)
    local p = seg.players[guid]
    if not p then
        p = complete({ guid = guid, name = name or "?" })
        seg.players[guid] = p
    end
    if kind then
        p.kind, p.id = kind, id
    elseif guid == me then
        p.kind = "self"
    elseif not p.kind or p.kind == "other" then
        p.kind = "group"
    end
    if not p.class then p.class = classOf(guid, flags) end
    if name and p.name ~= name and name ~= UNKNOWN then p.name = name end
    return p
end

-- Udzial peta w wyniku gracza. Suma gracza zawsze zawiera pety, a okno
-- odejmuje je dopiero przy wyswietlaniu, wiec opcja dziala tez wstecz.
local function getPet(p, name)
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

local last                 -- ostatnia walka, takze niezapisana na liste
function ns.GetCurrent() return cur or last or ns.char.history[1] end
function ns.HasData() return cur ~= nil or next(ns.char.total.players) ~= nil or #ns.char.history > 0 end
function ns.InFight() return cur ~= nil end

local scanShields

local function startSegment()
    local now = GetTime()
    ns.ScanRoster()
    cur = newSegment(nil)
    cur.start, cur.last = now, now
    cur.clock = date("%H:%M")
    lastCombat = now
    targets2[1], targets2[2], targets2[3] = cur, ns.char.total, ns.char.fresh
    for i = 2, #targets2 do
        for _, p in pairs(targets2[i].players) do p.last, p.lastDot, p.lastHot = nil, nil, nil end
    end
    scanShields()
end

-- Rozpoznane moby dostaja swoj rodzaj, a te, ktorych nie mamy zapisywac, znikaja z danych.
local function sortMobs(final)
    for i = 1, #targets2 do
        local players = targets2[i].players
        for key, p in pairs(players) do
            if p.kind == "unknown" then
                p.kind = mobs[p.id] or "unknown"
                if (p.kind ~= "unknown" or final) and not ns.db.data[p.kind] then players[key] = nil end
            end
        end
    end
end

function ns.TrimHistory()
    local h = ns.char.history
    while #h > ns.db.maxFights do tremove(h) end
    if ns.db.delTime then
        for i = TIME_KEPT + 1, #h do
            for _, p in pairs(h[i].players) do p.time = nil end
        end
    end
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

-- Historia ciosow przed smiercia: guid -> bufor cykliczny (bez smieci dla GC)
local RING, RING_TTL = 12, 20
local rings = {}

local function finishSegment()
    local seg = cur
    if not seg then return end
    sortMobs(true)
    seg.time = max(1, seg.last - seg.start)
    seg.name = ns.SegName(seg)
    for i = 2, #targets2 do targets2[i].time = targets2[i].time + seg.time end
    seg.start, seg.last = nil, nil
    cur = nil
    for i = 1, #targets2 do
        for _, p in pairs(targets2[i].players) do p.last, p.lastDot, p.lastHot = nil, nil, nil end
    end
    if seg.damage > 0 or seg.taken > 0 then
        last = seg
        ns.char.kept = nil
        if seg.boss or not ns.db.bossOnly then
            seg.fresh = ns.char.fresh and true or nil
            tinsert(ns.char.history, 1, seg)
            ns.TrimHistory()
        end
    end
    local now = GetTime()
    for guid, o in pairs(owners) do
        if now - o.t > OWNER_TTL then owners[guid] = nil end
    end
    for guid, r in pairs(rings) do
        if now - r[r.pos].t > RING_TTL then rings[guid] = nil end
    end
    ns.ScanRoster()
    if ns.OnFightEnd then ns.OnFightEnd(seg) end
end
ns.FinishSegment = finishSegment

function ns.Reset()
    cur, last = nil, nil
    ns.char.total = newSegment("Calosc")
    ns.char.history = {}
    ns.char.fresh, ns.char.asked = nil, nil
    if ns.OnReset then ns.OnReset() end
end

---------------------------------------------------------------------------
-- Pytanie o czyszczenie. Dopoki czeka, nowe walki licza sie tez osobno (fresh),
-- wiec "Wyczysc" po godzinie usuwa tylko to, co bylo przed pytaniem.
---------------------------------------------------------------------------
function ns.AskReset(why)
    ns.char.asked = why
    if not ns.char.fresh then
        finishSegment()
        ns.char.fresh = newSegment("Calosc")
    end
    ns.ShowAsk(why)
end

function ns.AnswerReset(yes)
    local char = ns.char
    local fresh = char.fresh
    char.fresh, char.asked = nil, nil
    if targets2[3] then targets2[3] = nil end
    if yes then
        char.total = fresh or newSegment("Calosc")
        if cur then targets2[2] = char.total end
        for i = #char.history, 1, -1 do
            if not (char.history[i].fresh and fresh) then tremove(char.history, i) end
        end
        last = char.history[1]
        if ns.OnReset then ns.OnReset() end
    else
        char.kept = true
    end
    for _, seg in ipairs(char.history) do seg.fresh = nil end
end

function ns.Forget(guid)         -- usuwa jedna postac ze wszystkich danych
    for _, seg in ipairs({ cur or false, last or false, ns.char.total, ns.char.fresh or false }) do
        if seg then seg.players[guid] = nil end
    end
    for _, seg in ipairs(ns.char.history) do seg.players[guid] = nil end
end

---------------------------------------------------------------------------
-- Zapisywanie zdarzen
---------------------------------------------------------------------------
local function touch(p, now)
    if p.last then p.active = p.active + min(ACTIVE_GAP, max(0, now - p.last)) end
    p.last = now
end

-- Do wykresow: na zywo (flow) i po walce (time, co sekunde, tylko dla wybranych rodzajow postaci).
local function pulse(guid, field, amount, kind)
    if kind == "self" or kind == "group" then flow[field] = (flow[field] or 0) + amount end
    local w = watched[guid]
    if w then w[field] = (w[field] or 0) + amount end
    if ns.db.time[kind] then
        local p = cur.players[guid]
        p.time = p.time or {}
        local t = p.time[field]
        if not t then t = {} p.time[field] = t end
        local s = floor(GetTime() - cur.start) + 1
        t[s] = (t[s] or 0) + amount
    end
end

-- Czas dzialania dotow i hotow: suma przerw miedzy tykami, a w liscie liczba tykow.
local function uptime(p, field, stamp, list, key, id, now)
    if p[stamp] then p[field] = p[field] + min(ACTIVE_GAP, max(0, now - p[stamp])) end
    p[stamp] = now
    local s = getSpell(p[list], key, id)
    s.total, s.n = s.total + 1, s.n + 1
end

local function spellKey(name, pet, dot)
    name = name or "?"
    if dot then name = name .. " (DoT)" end
    if pet then name = pet .. ": " .. name end
    return name
end

local function addDamage(guid, name, flags, pet, id, spell, dot, target, amount, kind, who, mob)
    local now, key = GetTime(), spellKey(spell, pet, dot)
    for i = 1, #targets2 do
        local seg = targets2[i]
        local p = getPlayer(seg, guid, name, flags, who, mob)
        if not who then seg.damage = seg.damage + amount end
        if dot then uptime(p, "dot", "lastDot", "dt", key, id, now) end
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
    pulse(guid, "damage", amount, cur.players[guid].kind)
end

local function addMiss(guid, name, flags, pet, id, spell, dot, why)
    local key = spellKey(spell, pet, dot)
    for i = 1, #targets2 do
        local s = getSpell(getPlayer(targets2[i], guid, name, flags).dmg, key, id)
        s.miss = s.miss + 1
        s.pet = pet
        why = why or "MISS"
        local k = s.kinds[why]
        if not k then k = { n = 0, miss = true }; s.kinds[why] = k end
        k.n = k.n + 1
    end
end

local function addHeal(guid, name, flags, pet, id, spell, amount, over, kind, isAbsorb, who, mob, hot)
    local now, key = GetTime(), spellKey(spell, pet)
    for i = 1, #targets2 do
        local seg = targets2[i]
        local p = getPlayer(seg, guid, name, flags, who, mob)
        if not who then seg.heal = seg.heal + amount end
        if hot then uptime(p, "hot", "lastHot", "ht", key, id, now) end
        p.heal = p.heal + amount
        p.over = p.over + over
        if isAbsorb then p.absorb = p.absorb + amount else touch(p, now) end
        local s = getSpell(p.hl, key, id)
        s.over = s.over + over
        s.absorb = isAbsorb or nil
        if pet then
            local q = getPet(p, pet)
            s.pet = pet
            q.heal, q.over = q.heal + amount, q.over + over
        end
        addHit(s, amount, kind)
    end
    pulse(guid, "heal", amount, cur.players[guid].kind)
end

local function addTaken(guid, name, flags, id, spell, source, amount, kind, who, mob)
    local key = source and (spell .. " (" .. source .. ")") or spell
    for i = 1, #targets2 do
        local seg = targets2[i]
        local p = getPlayer(seg, guid, name, flags, who, mob)
        if not who then seg.taken = seg.taken + amount end
        p.taken = p.taken + amount
        local s = getSpell(p.tk, key, id)
        addHit(s, amount, kind)
    end
    pulse(guid, "taken", amount, cur.players[guid].kind)
end

-- Zwykly licznik: field to pole gracza, list to jego spis czarow.
local function addCount(field, list, guid, name, flags, id, what, amount, kind)
    amount = amount or 1
    for i = 1, #targets2 do
        local p = getPlayer(targets2[i], guid, name, flags)
        p[field] = p[field] + amount
        local s = getSpell(p[list], what or "?", id)
        if kind then addHit(s, amount, kind) else s.total, s.n = s.total + amount, s.n + 1 end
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
-- Ostatnie ciosy i smierc
---------------------------------------------------------------------------
local function ringAdd(guid, spell, source, amount, heal)
    local r = rings[guid]
    if not r then r = { pos = 0 }; rings[guid] = r end
    r.pos = r.pos % RING + 1
    local e = r[r.pos]
    if not e then e = {}; r[r.pos] = e end
    e.t, e.spell, e.source, e.amount, e.heal = GetTime(), spell, source, amount, heal
end

local function addDeath(guid, name, flags, ring, who, mob)
    local now, r = GetTime(), rings[ring]
    local death = { clock = date("%H:%M:%S"), at = now - cur.start, log = {} }
    if r then
        for i = 0, RING - 1 do -- od najnowszego
            local e = r[(r.pos - 1 - i) % RING + 1]
            if e and now - e.t < RING_TTL then
                tinsert(death.log, { t = now - e.t, spell = e.spell, source = e.source, amount = e.amount, heal = e.heal })
            end
        end
        rings[ring] = nil
    end
    for i = 1, #targets2 do
        local p = getPlayer(targets2[i], guid, name, flags, who, mob)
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

    if not cur then
        -- walki nie zaczyna dot, upadek, obrazenia od swoich ani ciosy obcych
        if not (attack or hurt) or dot or env or (hurt and g) then return end
        startSegment()
    end
    if (attack or hurt) and not env then cur.last = GetTime() end

    if amount > 0 then
        if attack then
            addDamage(g, n, sf, pet, id, spell, dot, dn, amount, kind)
        elseif not g then
            local key, name, who, mob = outsider(sg, sn, sf or 0)
            if key and sg ~= dg then addDamage(key, name, sf, nil, id, spell, dot, dn, amount, kind, who, mob) end
        elseif hurt and sg ~= dg then
            addCount("friendly", "ff", g, n, sf, id, spellKey(spell, pet) .. " > " .. (dn or "?"), amount, kind)
        end
        if hurt then
            if ns.db.data[dg == me and "self" or "group"] then addTaken(dg, dn, df, id, spell, sn, amount, kind) end
            ringAdd(dg, spell, sn, amount, false)
        elseif not dstGroup then
            local key, name, who, mob = outsider(dg, dn, df or 0)
            if key then
                addTaken(key, name, df, id, spell, sn, amount, kind, who, mob)
                if ns.db.deaths[who] or who == "unknown" then ringAdd(dg, spell, sn, amount, false) end
            end
        end
    end
    if hurt and absorbed and absorbed > 0 then creditAbsorb(dg, absorbed, school) end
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

local function heal(hot, sg, sn, sf, dg, dn, df, id, spell, _, amount, over, _, crit)
    if not cur then return end
    local g, n, pet = resolve(sg, sn, sf or 0)
    over = over or 0
    local eff, kind = max(0, amount - over), crit and "crit" or "hit"
    if g then
        addHeal(g, n, sf, pet, id, spell, eff, over, kind, nil, nil, nil, hot)
    else
        local key, name, who, mob = outsider(sg, sn, sf or 0)
        if key then addHeal(key, name, sf, nil, id, spell, eff, over, kind, nil, who, mob, hot) end
    end
    if eff > 0 and band(df or 0, GROUP_MASK) ~= 0 and band(df, TYPE_PLAYER) ~= 0 then
        ringAdd(dg, spell, sn, eff, true)
        if ns.db.data[dg == me and "self" or "group"] then
            addCount("healed", "hd", dg, dn, df, id, spell .. " (" .. (sn or "?") .. ")", eff, kind)
            pulse(dg, "healed", eff, cur.players[dg].kind)
        end
    end
end
local function spellHeal(...) heal(false, ...) end
local function periodicHeal(...) heal(true, ...) end

local function energize(sg, sn, sf, dg, dn, df, id, spell, _, amount)
    if not cur or band(df or 0, GROUP_MASK) == 0 or not amount or amount <= 0 then return end
    local g, n = resolve(dg, dn, df)
    if g then addCount("power", "en", g, n, df, id, spell .. (sn and sn ~= dn and " (" .. sn .. ")" or ""), amount, "hit") end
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
    SPELL_HEAL = spellHeal, SPELL_PERIODIC_HEAL = periodicHeal,
    SPELL_ENERGIZE = energize, SPELL_PERIODIC_ENERGIZE = energize,
    SPELL_INTERRUPT = function(sg, sn, sf, dg, dn, df, _, _, _, exId, exName)
        if not cur then return end
        local g, n = resolve(sg, sn, sf or 0)
        if g then addCount("interrupts", "int", g, n, sf, exId, exName) end
    end,
    -- przerwana kontrola: polimorfia, worek, pulapka...
    SPELL_AURA_BROKEN_SPELL = function(sg, sn, sf, dg, dn, df, _, aura)
        if not cur or band(df or 0, GROUP_MASK) ~= 0 then return end
        local g, n = resolve(sg, sn, sf or 0)
        if g then addCount("ccbreaks", "cb", g, n, sf, nil, (aura or "?") .. " (" .. (dn or "?") .. ")") end
    end,
    SPELL_RESURRECT = function(sg, sn, sf, _, dn, _, id, spell)
        if not cur then return end
        local g, n = resolve(sg, sn, sf or 0)
        if g then addCount("res", "rs", g, n, sf, id, (spell or "?") .. " (" .. (dn or "?") .. ")") end
    end,
    SPELL_DISPEL = dispel, SPELL_STOLEN = dispel,
    SPELL_SUMMON = summon, SPELL_CREATE = summon,
    SPELL_AURA_APPLIED = aura, SPELL_AURA_REFRESH = aura,
    SPELL_AURA_REMOVED = function(_, _, _, dg, _, _, _, spell)
        local s = shieldInfo[spell] and shields[dg] and shields[dg][spell]
        if s then s.gone = GetTime() end
    end,
    UNIT_DIED = function(_, _, _, dg, dn, df)
        if not cur then return end
        if band(df or 0, GROUP_MASK) ~= 0 then
            if band(df, TYPE_PLAYER) ~= 0 and ns.db.deaths[dg == me and "self" or "group"] and not UnitIsFeignDeath(dn) then
                addDeath(dg, dn, df, dg)
            end
            return
        end
        local key, name, who, mob = outsider(dg, dn, df or 0)
        if key and ns.db.deaths[who] and cur.players[key] then addDeath(key, name, df, dg, who, mob) end
    end,
}
handlers.SPELL_AURA_BROKEN = handlers.SPELL_AURA_BROKEN_SPELL
handlers.RANGE_MISSED = handlers.SPELL_MISSED
handlers.DAMAGE_SHIELD_MISSED = handlers.SPELL_MISSED

function ns.OnLogEvent(_, event, ...)
    local h = handlers[event]
    if h and (ns.collecting or event == "SPELL_SUMMON" or event == "SPELL_CREATE") then h(...) end
end

---------------------------------------------------------------------------
-- Filtr miejsca i skladu: gdzie w ogole liczyc
---------------------------------------------------------------------------
ns.collecting = true
function ns.UpdateCollecting()
    if not UnitIsGhost("player") then            -- duch biega po cmentarzu, a nie po instancji
        local _, zone = IsInInstance()
        if zone == "none" and GetZonePVPInfo() == "combat" then zone = "pvp" end      -- Wintergrasp
        local group = GetNumRaidMembers() > 0 and "raid" or GetNumPartyMembers() > 0 and "party" or "solo"
        local db = ns.db
        ns.collecting = db.collect and db.zones[zone or "none"] ~= false and db.groups[group] or false
        if not ns.collecting then finishSegment() end
    end
    if ns.UpdateShown then ns.UpdateShown() end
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
    if #targets2 > 0 then
        for i = 1, 4 do learn("boss" .. i) end
        for i = 1, #units do learn(units[i] .. "target") end
        sortMobs()
    end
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

-- Zapis ze starszej wersji nie ma nowych licznikow.
function ns.Upgrade()
    for _, p in pairs(ns.char.total.players) do complete(p) end
    for _, seg in ipairs(ns.char.history) do for _, p in pairs(seg.players) do complete(p) end end
    if ns.char.fresh then for _, p in pairs(ns.char.fresh.players) do complete(p) end end
end

function ev.ADDON_LOADED(name)
    if name ~= ADDON then return end
    BystanderRecDB = BystanderRecDB or {}
    BystanderRecCharDB = BystanderRecCharDB or {}
    ns.db, ns.char = BystanderRecDB, BystanderRecCharDB
    if ns.db.askReset == false then             -- wylaczone pytanie z wersji 1.3
        ns.db.delInstance, ns.db.delGroup, ns.db.delRaid = false, false, false
    end
    ns.db.askReset = nil
    local old = ns.db.show == nil and ns.db.mergePets == false
    fill(ns.db, ns.defaults)
    ns.Metal.UseTheme(ns.db)
    if old then ns.db.show.pet = true end
    if ns.char.version ~= DATA_VERSION then
        wipe(ns.char)
        ns.char.version = DATA_VERSION
    end
    ns.char.total = ns.char.total or newSegment("Calosc")
    ns.char.history = ns.char.history or {}
    ns.Upgrade()
    ns.BuildUI()
    f:UnregisterEvent("ADDON_LOADED")
    for _, e in ipairs({ "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGOUT",
        "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "UNIT_PET", "LFG_PROPOSAL_SHOW", "CHAT_MSG_SYSTEM",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
        f:RegisterEvent(e)
    end
end

---------------------------------------------------------------------------
-- Nowa instancja albo nowa druzyna. Sprawdzane chwile po zdarzeniu, bo zaraz po ekranie
-- ladowania gra nie zna jeszcze nazwy miejsca i nickow, a sklad zmienia sie po jednej osobie.
---------------------------------------------------------------------------
local due

local tries = 0

-- Nicki pozostalych graczy; nil, gdy gra jeszcze ktoregos nie zna. Po kilku probach juz na niego nie czekamy.
local function mates()
    local t, n = {}, 0
    for i = 1, #units do
        if UnitGUID(units[i]) ~= me then
            local name = UnitName(units[i])
            if name and name ~= UNKNOWN then
                t[name], n = true, n + 1
            elseif tries < 4 then
                tries = tries + 1
                return
            end
        end
    end
    tries = 0
    return t, n
end

local function checkPlace()
    ns.ScanRoster()
    ns.UpdateCollecting()
    local char, db, now = ns.char, ns.db, GetTime()
    local list, count = mates()
    local place, kind, mode = GetInstanceInfo()
    local inside = IsInInstance() and true or false
    if not list or (inside and (not place or place == "")) then due = now + 2 return end
    if UnitIsGhost("player") then due = now + 5 return end       -- powrot po zwloki to nie nowe wejscie

    -- Nowa druzyna: mniej niz polowa znajomych twarzy. Po wyjsciu z grupy sklad pamietamy,
    -- zeby powrot do tych samych ludzi nie wygladal na nowa druzyne.
    local newGroup = false
    if not char.mates then
        char.mates = list
    elseif count > 0 then
        local known = 0
        for name in pairs(list) do if char.mates[name] then known = known + 1 end end
        newGroup = known * 2 < count
        char.mates = list
    end

    local why, ask
    if inside then
        local key = place .. (kind == "party" and mode == 2 and " HC" or "")
        local entered = not char.inside
        if db.delInstance and (key ~= char.instance or newGroup or (entered and not db.delInstanceNew)) then
            why, ask = "Nowa instancja: " .. key, db.delInstanceAsk
        end
        char.instance = key
    end
    char.inside = inside
    if newGroup and not why then
        if GetNumRaidMembers() > 0 then
            if db.delRaid then why, ask = "Nowy rajd", db.delRaidAsk end
        elseif db.delGroup then
            why, ask = "Nowa druzyna", db.delGroupAsk
        end
    end

    if char.fresh then
        ns.ShowAsk(why or char.asked)            -- pytanie wciaz czeka, takze po /reload
        char.asked = why or char.asked
    elseif why and ns.HasData() and not char.kept then
        if ask then ns.AskReset(why) else ns.Reset() ns.Print("dane wyczyszczone. " .. why .. ".") end
    end
end

local function soon(wait) due = GetTime() + (wait or 1.5) end
ns.CheckPlace = checkPlace

function ev.PLAYER_ENTERING_WORLD()
    ns.ScanRoster()
    soon(2)
end
function ev.ZONE_CHANGED_NEW_AREA() soon() end

-- Ten sam loch jeszcze raz: nowa kolejka albo zresetowana instancja, choc nazwa bedzie ta sama.
function ev.LFG_PROPOSAL_SHOW()
    if not IsInInstance() then ns.char.instance = nil end
end
local RESET_TEXT = INSTANCE_RESET_SUCCESS and "^" .. INSTANCE_RESET_SUCCESS:gsub("[%-%.%(%)%+%?%*%[%]%^%$]", "%%%0"):gsub("%%s", ".+")
function ev.CHAT_MSG_SYSTEM(msg)
    if RESET_TEXT and msg and msg:find(RESET_TEXT) then ns.char.instance = nil end
end

function ev.PLAYER_REGEN_DISABLED() if ns.UpdateShown then ns.UpdateShown(true) end end
function ev.PLAYER_REGEN_ENABLED() if ns.UpdateShown then ns.UpdateShown(false) end end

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
function ev.PARTY_MEMBERS_CHANGED()
    ns.ScanRoster()
    soon()
end
ev.RAID_ROSTER_UPDATE = ev.PARTY_MEMBERS_CHANGED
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
    if not ns.db then return end
    ns.Tick()
    if due and GetTime() >= due then
        due = nil
        checkPlace()
    end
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
    -- przebieg walki do wykresu
    local t = {}
    for i = 1, 214 do t[i] = floor(v.damage / 214 * (1 + 0.5 * math.sin(i / 11) + 0.35 * math.sin(i / 3.1))) end
    v.time = { damage = t }
    tinsert(ns.char.history, 1, seg)
    ns.TrimHistory()
    return true
end
