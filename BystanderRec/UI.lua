-- BystanderRec - okna w stylu Recounta (wersja czarna), menu, raporty
local ADDON, ns = ...

local MEDIA = "Interface\\AddOns\\BystanderRec\\media\\"
local BAR_TEX = MEDIA .. "bar"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT, BAR = "Fonts\\ARIALN.TTF", BAR_TEX     -- wybrane w opcjach
local TITLE_H = 20
local floor, max, min = math.floor, math.max, math.min
local tinsert, tremove, sort, wipe = table.insert, table.remove, table.sort, wipe

local RED = { 1, 0.25, 0.25 }
local GREY = { r = 0.45, g = 0.45, b = 0.48 }
-- kolory klinow na wykresach kolowych
local PALETTE = {
    { 0.85, 0.22, 0.22 }, { 0.25, 0.55, 0.90 }, { 0.95, 0.75, 0.20 }, { 0.35, 0.75, 0.35 },
    { 0.65, 0.40, 0.85 }, { 0.95, 0.50, 0.15 }, { 0.25, 0.75, 0.75 }, { 0.90, 0.45, 0.65 },
    { 0.60, 0.60, 0.30 }, { 0.55, 0.55, 0.60 },
}

local db
local win                    -- glowne okno
local bars, rows = {}, {}
local offset = 0
local lastTotal              -- calosc, ktora ostatnio pokazywalismy
local viewSeg                -- nil = biezaca walka; inaczej konkretny segment
local refresh, refreshDetail

---------------------------------------------------------------------------
-- Pomocnicze
---------------------------------------------------------------------------
local function short(n)
    local how = db.numbers
    if how == "full" then return ("%d"):format(n) end
    if how == "spaces" then
        local s, k = ("%d"):format(n)
        repeat s, k = s:gsub("^(%-?%d+)(%d%d%d)", "%1 %2") until k == 0
        return s
    end
    if n >= 1e6 then return ("%.2fM"):format(n / 1e6) end
    if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
    return ("%d"):format(n)
end

local function clock(s) return ("%d:%02d"):format(floor(s / 60), floor(s % 60)) end
local function pct(a, b) return b > 0 and a / b * 100 or 0 end
-- Kolory z opcji: { r, g, b, a } -> tabela z polami r, g, b
local shades = {}
local function shade(c)
    local t = shades[c]
    if not t then t = {} shades[c] = t end
    t.r, t.g, t.b = c[1], c[2], c[3]
    return t
end
local function classColor(class)
    local own = class and db.colors["class" .. class]
    return own and shade(own) or class and RAID_CLASS_COLORS[class] or GREY
end
local MOBS = { trivial = true, elite = true, boss = true, unknown = true, hostile = true }
local function colorOf(p) return MOBS[p.kind] and not p.class and shade(db.colors.mob) or classColor(p.class) end
local function visible(p) return db.show[p.kind or "group"] end

local texts = {}             -- napisy okien; zmieniaja czcionke razem z opcja
local function text(parent, size, justify)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFont(FONT, size)
    t.size = size
    texts[#texts + 1] = t
    t:SetShadowColor(0, 0, 0, 1)
    t:SetShadowOffset(1, -1)
    t:SetJustifyH(justify or "LEFT")
    return t
end

---------------------------------------------------------------------------
-- Tryby
---------------------------------------------------------------------------
-- perSec: glowna wartosc to wartosc na sekunde; list: tabela szczegolow gracza
local MODES = {
    { key = "damage",  name = "Obrazenia",            field = "damage", list = "dmg", rate = true },
    { key = "dps",     name = "DPS",                  field = "damage", list = "dmg", rate = true, perSec = true },
    { key = "targets", name = "Obrazenia wg celu",    field = "damage", targets = true, rate = true },
    { key = "friendly", name = "Ogien do swoich",     field = "friendly", list = "ff" },
    { key = "taken",   name = "Otrzymane obrazenia",  field = "taken", list = "tk", rate = true },
    { key = "heal",    name = "Leczenie i tarcze",    field = "heal", list = "hl", rate = true },
    { key = "hps",     name = "HPS",                  field = "heal", list = "hl", rate = true, perSec = true },
    { key = "absorb",  name = "Tarcze (szacunek)",    field = "absorb", list = "hl", rate = true, shields = true },
    { key = "over",    name = "Nadmiar leczenia",     field = "over", list = "hl", listField = "over" },
    { key = "healed",  name = "Otrzymane leczenie",   field = "healed", list = "hd", rate = true },
    { key = "deaths",  name = "Smierci",              field = "deaths", deaths = true, count = true },
    { key = "int",     name = "Przerwane czary",      field = "interrupts", list = "int", count = true },
    { key = "dis",     name = "Rozproszenia",         field = "dispels", list = "dis", count = true },
    { key = "cc",      name = "Zerwana kontrola",     field = "ccbreaks", list = "cb", count = true },
    { key = "res",     name = "Wskrzeszenia",         field = "res", list = "rs", count = true },
    { key = "power",   name = "Odzyskana mana i energia", field = "power", list = "en" },
    { key = "dot",     name = "Czas dzialania dotow", field = "dot", list = "dt", count = true, clock = true },
    { key = "hot",     name = "Czas dzialania hotow", field = "hot", list = "ht", count = true, clock = true },
    { key = "active",  name = "Aktywnosc",            field = "active", clock = true },
}
local MODE_BY_KEY = {}
for i, m in ipairs(MODES) do m.index = i; MODE_BY_KEY[m.key] = m end

local KIND_NAMES = {
    hit = "Zwykle", crit = "Krytyczne", glance = "Slizgajace",
    MISS = "Pudlo", DODGE = "Unik", PARRY = "Parowanie", BLOCK = "Blok", RESIST = "Odparcie",
    ABSORB = "Pochloniecie", IMMUNE = "Odpornosc", EVADE = "Unikniecie", REFLECT = "Odbicie", DEFLECT = "Zbicie",
}

local function mode() return MODE_BY_KEY[db.mode] or MODES[1] end
local function segment() return viewSeg or ns.GetCurrent() end

local function segLabel(seg)
    if not seg then return "Brak danych" end
    if seg == ns.char.total then return "Calosc" end
    return ns.SegName(seg)
end

---------------------------------------------------------------------------
-- Pety: which = nil (gracz razem z petami), false (sam gracz), nazwa (sam pet)
---------------------------------------------------------------------------
local NO_PETS = {}
local SPLIT = { damage = true, heal = true, over = true }   -- tylko te pola maja udzial petow

local function amountOf(p, field, which)
    if which then return p.pets[which][field] end
    local v = p[field]
    if field == "heal" and not db.mergeAbsorbs then v = v - p.absorb end
    if which == false then
        for _, q in pairs(p.pets or NO_PETS) do v = v - q[field] end
    end
    return v
end

local function targetOf(p, target, which)
    if which then return p.pets[which].targets[target] or 0 end
    local v = p.targets[target] or 0
    if which == false then
        for _, q in pairs(p.pets or NO_PETS) do v = v - (q.targets[target] or 0) end
    end
    return v
end

local function spellFits(s, which, m)
    if m.shields then return s.absorb end
    if s.absorb and m.field == "heal" and not db.mergeAbsorbs then return false end
    if which == nil then return true end
    return (s.pet or false) == which
end

local petColors = {}
local function petColor(class)
    local c = classColor(class)
    local d = petColors[c]
    if not d then
        d = { r = c.r * 0.65, g = c.g * 0.65, b = c.b * 0.65 }
        petColors[c] = d
    end
    return d
end

---------------------------------------------------------------------------
-- Budowanie wierszy. Kazda lista ma wlasna pule, zeby nie smiecic pamieci.
---------------------------------------------------------------------------
local pools = {}
local function clear(list)
    local pool = pools[list]
    if not pool then pool = {}; pools[list] = pool end
    for i = #list, 1, -1 do
        pool[#pool + 1] = list[i]
        list[i] = nil
    end
end

local function newRow(list)
    local r = tremove(pools[list]) or {}
    wipe(r)
    list[#list + 1] = r
    return r
end

local function byValue(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return tostring(a.label) < tostring(b.label)
end

local function valueText(m, value, total, time)
    if m.clock then return ("%s (%d%%)"):format(clock(value), min(100, pct(value, time))) end
    if m.count then return ("%d"):format(value) end
    local share = db.percent and ("%.1f%%"):format(pct(value, total))
    if m.perSec then return short(value / time) .. (share and " (" .. share .. ")" or "") end
    local rate = m.rate and db.perSec and short(value / time)
    if not rate and not share then return short(value) end
    return ("%s (%s%s%s)"):format(short(value), rate or "", rate and share and ", " or "", share or "")
end

local function finishRows(list, m, total, time)
    sort(list, byValue)
    for i = 1, #list do
        list[i].rank = i
        list[i].text = valueText(m, list[i].value, total, time)
    end
end

local function buildMain(seg)
    clear(rows)
    if not seg then return 0 end
    local m, total = mode(), 0
    if m.targets then
        local sum = {}
        for _, p in pairs(seg.players) do
            if visible(p) then
                for t, v in pairs(p.targets) do sum[t] = (sum[t] or 0) + v end
            end
        end
        for t, v in pairs(sum) do
            local r = newRow(rows)
            r.label, r.value, r.target, r.color = t, v, t, shade(db.colors.target)
            total = total + v
        end
    else
        local split = not db.mergePets and SPLIT[m.field]
        for guid, p in pairs(seg.players) do
            local which
            if split then which = false end
            local seen = visible(p)
            local v = seen and amountOf(p, m.field, which) or 0
            if v > 0 then
                local r = newRow(rows)
                r.label, r.value, r.player, r.guid, r.color = p.name, v, p, guid, colorOf(p)
                r.pet = which
                total = total + v
            end
            if split and seen and db.show.pet then
                for name, q in pairs(p.pets or NO_PETS) do
                    if q[m.field] > 0 then
                        local e = newRow(rows)
                        e.label, e.value, e.player, e.guid = name .. " (" .. p.name .. ")", q[m.field], p, guid
                        e.color, e.pet = db.colors.pet and shade(db.colors.pet) or petColor(p.class), name
                        total = total + e.value
                    end
                end
            end
        end
    end
    finishRows(rows, m, total, ns.SegTime(seg))
    return total
end

---------------------------------------------------------------------------
-- Dymek
---------------------------------------------------------------------------
local function topOf(list, getter, count)
    local t = {}
    for k, v in pairs(list) do
        local n = getter(v, k)
        if n > 0 then t[#t + 1] = { label = k, value = n } end
    end
    sort(t, byValue)
    for i = #t, count + 1, -1 do t[i] = nil end
    return t
end

local function showTip(bar)
    local r, seg, m = bar.row, segment(), mode()
    if not r or not seg then return end
    GameTooltip:SetOwner(win, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    if (win:GetLeft() or 0) > 260 then
        GameTooltip:SetPoint("TOPRIGHT", win, "TOPLEFT", -4, 0)
    else
        GameTooltip:SetPoint("TOPLEFT", win, "TOPRIGHT", 4, 0)
    end
    GameTooltip:AddLine(r.label, r.color.r, r.color.g, r.color.b)
    local p = r.player
    if p then
        local which = r.pet
        if not which then
            GameTooltip:AddDoubleLine("Aktywnosc", ("%d%%"):format(min(100, pct(p.active, ns.SegTime(seg)))), 0.7, 0.7, 0.7, 1, 1, 1)
        end
        if m.list == "hl" then
            local over = amountOf(p, "over", which)
            GameTooltip:AddDoubleLine("Nadmiar leczenia", ("%.1f%%"):format(pct(over, over + amountOf(p, "heal", which))), 0.7, 0.7, 0.7, 1, 1, 1)
            if p.absorb > 0 and not which then
                GameTooltip:AddDoubleLine("Tarcze (szacunek)", short(p.absorb), 0.7, 0.7, 0.7, 1, 1, 1)
            end
        end
        if m.list then
            local field = m.listField or "total"
            GameTooltip:AddLine(" ")
            for _, e in ipairs(topOf(p[m.list], function(s) return spellFits(s, which, m) and s[field] or 0 end, 5)) do
                GameTooltip:AddDoubleLine(e.label, m.count and e.value or ("%s (%.1f%%)"):format(short(e.value), pct(e.value, r.value)),
                    1, 1, 1, 0.85, 0.85, 0.85)
            end
        end
        if m.field == "damage" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Cele", 0.7, 0.7, 0.7)
            for _, e in ipairs(topOf(p.targets, function(_, t) return targetOf(p, t, which) end, 3)) do
                GameTooltip:AddDoubleLine(e.label, ("%s (%.1f%%)"):format(short(e.value), pct(e.value, r.value)),
                    1, 1, 1, 0.85, 0.85, 0.85)
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Lewy klik: szczegoly", 0.5, 0.5, 0.5)
    if p then
        GameTooltip:AddLine("Shift + klik: wykres walki", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Ctrl + klik: wykres na zywo", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Ctrl + Alt + klik: usun z danych", 0.5, 0.5, 0.5)
    end
    GameTooltip:AddLine("Prawy klik: wybor trybu", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Wspolne elementy okien
---------------------------------------------------------------------------
local function iconButton(parent, icon, tip, onClick, prev)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(15); b:SetHeight(16)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", 0, 0) else b:SetPoint("RIGHT", -3, 0) end
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetPoint("CENTER")
    t:SetWidth(12); t:SetHeight(12)
    t:SetTexture(MEDIA .. icon)
    t:SetVertexColor(0.70, 0.70, 0.72)
    b:SetScript("OnEnter", function(self)
        t:SetVertexColor(RED[1], RED[2], RED[3])
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() t:SetVertexColor(0.70, 0.70, 0.72); GameTooltip:Hide() end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Okno z belka tytulowa; onMoved wywolywane po przesunieciu.
local windows = {}
local function createWindow(name, onMoved)
    local f = CreateFrame("Frame", name, UIParent)
    ns.Metal.Window(f)
    windows[#windows + 1] = f
    f:SetClampedToScreen(db.clamp)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    local h = CreateFrame("Frame", nil, f)
    f.header = h
    h:SetPoint("TOPLEFT", 1, -1)
    h:SetPoint("TOPRIGHT", -1, -1)
    h:SetHeight(TITLE_H - 1)
    f.bar = h:CreateTexture(nil, "BACKGROUND")
    f.bar:SetAllPoints()
    f.heat = ns.Metal.Head(f.bar, f)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function() if not db.locked then f:StartMoving() end end)
    h:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        f:SetUserPlaced(false)        -- pozycje pamietamy sami, nie w layout-cache
        if onMoved then onMoved() end
    end)
    f.title = text(h, 12)
    f.title:SetHeight(14)
    f.title:SetPoint("LEFT", 6, 0)
    if ns.PaintWindow then ns.PaintWindow(f) end
    return f
end

---------------------------------------------------------------------------
-- Paski glownego okna
---------------------------------------------------------------------------
local openModeMenu, openDetail

local function barClick(bar, button)
    if button == "RightButton" then return openModeMenu(win) end
    local r = bar.row
    if not r then return end
    if r.player and IsControlKeyDown() and IsAltKeyDown() then
        ns.Forget(r.guid)
        GameTooltip:Hide()
        refresh()
    elseif r.player and IsControlKeyDown() then
        ns.OpenRealtime("p:" .. r.guid, r.player.name)
    elseif r.player and IsShiftKeyDown() then
        ns.OpenGraph(segment(), r.guid, mode().field)
    else
        openDetail(segment(), mode(), r)
    end
end

local function createBar(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.sb = CreateFrame("StatusBar", nil, b)
    b.sb:SetAllPoints(b)
    b.sb:SetStatusBarTexture(BAR)
    b.sb:SetMinMaxValues(0, 1)
    b.sb:SetValue(0)
    b.sb.cur, b.sb.goal = 0, 0
    b.sb:SetScript("OnUpdate", function(self, elapsed)
        if self.cur == self.goal then return end
        self.cur = self.cur + (self.goal - self.cur) * min(1, elapsed * 9)
        if math.abs(self.goal - self.cur) < 0.002 then self.cur = self.goal end
        self:SetValue(self.cur)
    end)
    b.hl = b.sb:CreateTexture(nil, "OVERLAY")
    b.hl:SetAllPoints(b.sb)
    b.hl:SetTexture(1, 1, 1, 0.12)
    b.hl:Hide()
    b.right = text(b.sb, 11, "RIGHT")
    b.right:SetPoint("RIGHT", -3, 0)
    b.left = text(b.sb, 11)
    b.left:SetPoint("LEFT", 3, 0)
    b.left:SetPoint("RIGHT", b.right, "LEFT", -4, 0)
    b:SetScript("OnEnter", function(self) self.hl:Show(); showTip(self) end)
    b:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
    b:SetScript("OnClick", barClick)
    return b
end

-- Pierwszy wiersz zajmuje pasek "razem", jesli jest wlaczony.
local function visibleBars()
    return max(1, floor((win:GetHeight() - TITLE_H - 2) / (db.barHeight + db.spacing)) - (db.totalBar and 1 or 0))
end

local function placeBar(b, slot)
    local h = db.barHeight
    local size = max(7, min(20, floor(h * 0.75)))
    local y = -(TITLE_H + 1) - slot * (h + db.spacing)
    b:ClearAllPoints()
    b:SetHeight(h)
    b:SetPoint("TOPLEFT", win, "TOPLEFT", 2, y)
    b:SetPoint("TOPRIGHT", win, "TOPRIGHT", win.scroll:IsShown() and -11 or -2, y)
    b.left:SetFont(FONT, size)
    b.right:SetFont(FONT, size)
    b.left:SetHeight(size + 2)
    b.sb:SetStatusBarTexture(BAR)
end

local function layoutBars()
    local n, first = visibleBars(), db.totalBar and 1 or 0
    placeBar(win.totalBar, 0)
    for i = 1, max(n, #bars) do
        if not bars[i] then bars[i] = createBar(win) end
        placeBar(bars[i], i - 1 + first)
        if i > n then bars[i]:Hide(); bars[i].row = nil end
    end
end

-- Kolor paska i napisow; przy zamianie pasek dostaje kolor tekstu, a tekst kolor klasy.
local function paintBar(b, c)
    local t = db.colors.barText
    if db.swap then
        b.sb:SetStatusBarColor(t[1] * 0.35, t[2] * 0.35, t[3] * 0.35, 1)
        b.left:SetTextColor(c.r, c.g, c.b)
        b.right:SetTextColor(c.r, c.g, c.b)
    else
        b.sb:SetStatusBarColor(c.r * 0.8, c.g * 0.8, c.b * 0.8, 1)
        b.left:SetTextColor(t[1], t[2], t[3])
        b.right:SetTextColor(t[1], t[2], t[3])
    end
end
ns.PaintBar, ns.ClassColor = paintBar, classColor

-- Suwak pojawia sie, gdy nie wszystko sie miesci.
local function updateScroll(n)
    local s, over = win.scroll, max(0, #rows - n)
    local show = db.scrollbar and over > 0
    if show ~= (s:IsShown() and true or false) then
        if show then s:Show() else s:Hide() end
        layoutBars()
    end
    if show then
        s.quiet = true
        s:SetMinMaxValues(0, over)
        s:SetValue(offset)
        s.quiet = nil
    end
end

function refresh()
    if not win or not win:IsShown() then return end
    local seg, m = segment(), mode()
    local total = buildMain(seg)
    local n = visibleBars()
    offset = max(0, min(offset, #rows - n))
    updateScroll(n)
    local top = rows[1] and rows[1].value or 0
    for i = 1, n do
        local r, b = rows[i + offset], bars[i]
        b.row = r
        if r then
            b.sb.goal = top > 0 and r.value / top or 0
            paintBar(b, r.color)
            b.left:SetText(db.rank and r.rank .. ". " .. r.label or r.label)
            b.right:SetText(r.text)
            b:Show()
        else
            b.sb.cur = 0
            b:Hide()
        end
    end

    win.title:SetText(m.name)
    win.empty:SetText(ns.collecting and "Brak danych" or db.collect and "Tutaj nie licze (Opcje, Gdzie liczyc)" or "Zbieranie danych wstrzymane")
    if #rows == 0 then win.empty:Show() else win.empty:Hide() end
    local tb = win.totalBar
    if seg and #rows > 0 and db.totalBar then
        local time = ns.SegTime(seg)
        local live = ns.InFight() and (seg == ns.GetCurrent() or seg == ns.char.total)
        tb.left:SetText(("%s (%s%s|r)"):format(segLabel(seg), live and "|cffff5555" or "|cffffffff", clock(time)))
        if m.clock then
            tb.right:SetText("")
        elseif m.count then
            tb.right:SetText(("%d"):format(total))
        elseif m.perSec then
            tb.right:SetText(short(total / time))
        elseif m.rate then
            tb.right:SetText(db.perSec and ("%s (%s)"):format(short(total), short(total / time)) or short(total))
        else
            tb.right:SetText(short(total))
        end
        tb:Show()
    else
        tb:Hide()
    end
end

---------------------------------------------------------------------------
-- Wykres kolowy: 100 klinow po 1%, kazdy obrocony wspolrzednymi tekstury
---------------------------------------------------------------------------
local function createPie(parent, size)
    local pie = { size = size }
    for i = 1, 100 do
        local t = parent:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "wedge")
        -- klin ma promien 1/4 tekstury, wiec tekstura jest 2x wieksza od kola
        t:SetWidth(size * 2); t:SetHeight(size * 2)
        local a = math.rad((i - 0.5) * 3.6)
        local s, c = math.sin(a), math.cos(a)
        local function uv(x, y) return 0.5 + x * c + y * s, 0.5 - x * s + y * c end
        local ulx, uly = uv(-0.5, -0.5)
        local llx, lly = uv(-0.5, 0.5)
        local urx, ury = uv(0.5, -0.5)
        local lrx, lry = uv(0.5, 0.5)
        t:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
        t:Hide()
        pie[i] = t
    end
    return pie
end

-- slices: lista {value=, tint=}; total > 0
local function drawPie(pie, slices, total)
    local i, sum = 1, 0
    for _, s in ipairs(slices) do
        sum = sum + s.value
        local last = total > 0 and floor(sum / total * 100 + 0.5) or 0
        while i <= last and i <= 100 do
            pie[i]:SetVertexColor(s.tint[1], s.tint[2], s.tint[3])
            pie[i]:Show()
            i = i + 1
        end
    end
    for j = i, 100 do pie[j]:Hide() end
end

---------------------------------------------------------------------------
-- Okno szczegolow
---------------------------------------------------------------------------
local DW, TOP_ROWS, BOT_ROWS, ROW_H = 470, 9, 7, 15
local detail                 -- {seg, mode, guid/target, name, pick}
local dwin
local top, bot = {}, {}      -- wiersze gornej i dolnej tabeli
local dOffset = 0

local function buildDetail()
    clear(top); clear(bot)
    local d = detail
    local m, seg, total = d.mode, d.seg, 0
    if d.target then
        for _, p in pairs(seg.players) do if visible(p) then
            local which
            if not db.mergePets then
                which = false
                for name, q in pairs(p.pets or NO_PETS) do
                    local v = q.targets[d.target] or 0
                    if v > 0 then
                        local r = newRow(top)
                        r.label, r.value = name .. " (" .. p.name .. ")", v
                        total = total + v
                    end
                end
            end
            local v = targetOf(p, d.target, which)
            if v > 0 then
                local r = newRow(top)
                r.label, r.value = p.name, v
                total = total + v
            end
        end end
    else
        local p = seg.players[d.guid]
        if not p then return 0 end
        if m.deaths then
            for _, x in ipairs(p.log) do
                local h = newRow(top)
                h.label, h.value, h.header, h.text = ("Smierc o %s (%s od poczatku walki)"):format(x.clock, clock(x.at)), 0, true, ""
                for _, e in ipairs(x.log) do
                    local r = newRow(top)
                    r.label = ("-%.1f s   %s%s"):format(e.t, e.spell, e.source and (" (" .. e.source .. ")") or "")
                    r.value, r.death = e.amount, true
                    r.text = (e.heal and "|cff66ff66+" or "|cffff6666-") .. short(e.amount) .. "|r"
                end
            end
            return p.deaths
        end
        local field = m.listField or "total"
        for name, s in pairs(p[m.list]) do
            -- czary, ktore tylko chybialy, tez warto pokazac
            if spellFits(s, d.pet, m) and (s[field] > 0 or (field == "total" and s.miss > 0)) then
                local r = newRow(top)
                r.label, r.value, r.spell = name, s[field], s
                total = total + s[field]
            end
        end
    end
    finishRows(top, m.clock and MODE_BY_KEY.int or m, total, ns.SegTime(seg))
    for i, r in ipairs(top) do r.tint = PALETTE[min(i, #PALETTE)] end

    -- dolna tabela: rodzaje trafien wybranego czaru
    local pick
    for _, r in ipairs(top) do if r.label == d.pick then pick = r end end
    pick = pick or top[1]
    d.current = pick
    if pick and pick.spell and not m.count then
        local n = 0
        for kind, k in pairs(pick.spell.kinds) do
            local r = newRow(bot)
            r.label, r.value, r.kind = KIND_NAMES[kind] or kind, k.n, k
            n = n + k.n
        end
        sort(bot, byValue)
        for i, r in ipairs(bot) do
            r.tint = PALETTE[min(i, #PALETTE)]
            r.share = pct(r.value, n)
        end
        d.hits = n
    end
    return total
end

local function tableRow(parent, columns, y, clickable)
    local r = CreateFrame(clickable and "Button" or "Frame", nil, parent)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 112, y)
    r:SetPoint("TOPRIGHT", -6, y)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints(r)
    r.sel:SetTexture(1, 1, 1, 0.12)
    r.sel:Hide()
    r.key = r:CreateTexture(nil, "ARTWORK")
    r.key:SetTexture(FLAT)
    r.key:SetWidth(8); r.key:SetHeight(8)
    r.key:SetPoint("LEFT", 3, 0)
    for _, c in ipairs(columns) do
        local t = text(r, 11, c.left and "LEFT" or "RIGHT")
        t:SetHeight(13)
        if c.left then
            t:SetPoint("LEFT", 16, 0)
            t:SetWidth(c.width)
        else
            t:SetPoint("RIGHT", c.right, 0)
        end
        r[c.id] = t
    end
    return r
end

local TOP_COLUMNS = {
    { id = "name", label = "Nazwa", left = true, width = 175 },
    { id = "count", label = "Trafienia", right = -122 },
    { id = "amount", label = "Suma", right = -56 },
    { id = "share", label = "%", right = -4 },
}
local BOT_COLUMNS = {
    { id = "name", label = "Rodzaj", left = true, width = 85 },
    { id = "count", label = "Ilosc", right = -198 },
    { id = "min", label = "Min", right = -148 },
    { id = "avg", label = "Srednio", right = -98 },
    { id = "max", label = "Maks", right = -48 },
    { id = "share", label = "%", right = -4 },
}

local function headerRow(columns, y)
    local h = tableRow(dwin, columns, y)
    h.key:Hide()
    ns.Metal.Head(h.sel)
    h.sel:Show()
    for _, c in ipairs(columns) do
        h[c.id]:SetText(c.label)
        h[c.id]:SetTextColor(RED[1], RED[2], RED[3])
    end
    return h
end

local openReport, refreshReportTitle

local function buildDetailWindow()
    dwin = createWindow("BystanderRecDetail")
    dwin:Hide()
    dwin:SetFrameStrata(db.strata == "LOW" and "MEDIUM" or db.strata)
    dwin:SetWidth(DW)
    dwin:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    tinsert(UISpecialFrames, "BystanderRecDetail")
    local b = iconButton(dwin.header, "close", "Zamknij", function() dwin:Hide() end)
    b = iconButton(dwin.header, "report", "Raport na czat", function() openReport(true) end, b)
    dwin.title:SetPoint("RIGHT", b, "LEFT", -4, 0)

    local y = -(TITLE_H + 4)
    dwin.topHead = headerRow(TOP_COLUMNS, y)
    dwin.topRows = {}
    for i = 1, TOP_ROWS do
        local r = tableRow(dwin, TOP_COLUMNS, y - i * ROW_H - 1, true)
        r:SetScript("OnClick", function(self)
            if self.row and self.row.spell then
                detail.pick = self.row.label
                refreshDetail()
            end
        end)
        dwin.topRows[i] = r
    end
    dwin.topPie = createPie(dwin, 92)
    dwin.topPieY = y - (TOP_ROWS + 1) * ROW_H / 2
    for i = 1, 100 do dwin.topPie[i]:SetPoint("CENTER", dwin, "TOPLEFT", 57, dwin.topPieY) end

    y = y - (TOP_ROWS + 1) * ROW_H - 8
    dwin.pickName = text(dwin, 12)
    dwin.pickName:SetPoint("TOPLEFT", 115, y)
    y = y - 17
    dwin.botHead = headerRow(BOT_COLUMNS, y)
    dwin.botRows = {}
    for i = 1, BOT_ROWS do dwin.botRows[i] = tableRow(dwin, BOT_COLUMNS, y - i * ROW_H - 1) end
    dwin.botPie = createPie(dwin, 92)
    for i = 1, 100 do dwin.botPie[i]:SetPoint("CENTER", dwin, "TOPLEFT", 57, y - (BOT_ROWS + 1) * ROW_H / 2) end
    dwin.fullHeight = -y + (BOT_ROWS + 1) * ROW_H + 7
    dwin.shortHeight = TITLE_H + 4 + (TOP_ROWS + 1) * ROW_H + 8

    dwin:SetScript("OnMouseWheel", function(_, delta) dOffset = dOffset - delta; refreshDetail() end)
end

local function num(v) return v and short(v) or "-" end

function refreshDetail()
    if not dwin or not dwin:IsShown() or not detail then return end
    local d, m = detail, detail.mode
    local total = buildDetail()
    dwin.title:SetText(("%s |cff9a9a9a- %s - %s|r"):format(d.name, m.name, segLabel(d.seg)))
    dOffset = max(0, min(dOffset, #top - TOP_ROWS))

    local head = dwin.topHead
    head.name:SetText(m.deaths and "Ostatnie ciosy" or d.target and "Gracz" or "Nazwa")
    head.count:SetText((m.deaths or m.count or d.target) and "" or "Trafienia")
    head.amount:SetText(m.deaths and "" or m.count and "Ilosc" or "Suma")
    head.share:SetText(m.deaths and "" or "%")

    for i = 1, TOP_ROWS do
        local w, r = dwin.topRows[i], top[i + dOffset]
        w.row = r
        if r then
            w.name:SetText(r.label)
            w.name:SetWidth(m.deaths and 285 or 175)
            if r.header then w.name:SetTextColor(RED[1], RED[2], RED[3]) else w.name:SetTextColor(1, 1, 1) end
            w.count:SetText(r.spell and not m.count and r.spell.n or "")
            if m.deaths then
                w.key:Hide()
                w.amount:SetText("")
                w.share:SetText(r.text)
            else
                w.key:Show()
                w.key:SetVertexColor(r.tint[1], r.tint[2], r.tint[3])
                w.amount:SetText(m.count and r.value or short(r.value))
                w.share:SetText(("%.1f"):format(pct(r.value, total)))
            end
            if r == d.current and r.spell and not m.count then w.sel:Show() else w.sel:Hide() end
            w:Show()
        else
            w:Hide()
        end
    end
    if m.deaths then drawPie(dwin.topPie, bot, 0) else drawPie(dwin.topPie, top, total) end

    local full = #bot > 0
    for i = 1, BOT_ROWS do
        local w, r = dwin.botRows[i], bot[i]
        if r then
            local k = r.kind
            w.key:SetVertexColor(r.tint[1], r.tint[2], r.tint[3])
            w.name:SetText(r.label)
            w.count:SetText(k.n)
            w.min:SetText(num(k.min))
            w.avg:SetText(num(k.total and k.total / k.n))
            w.max:SetText(num(k.max))
            w.share:SetText(("%.1f"):format(r.share))
            w:Show()
        else
            w:Hide()
        end
    end
    drawPie(dwin.botPie, bot, full and d.hits or 0)
    if full then
        dwin.botHead:Show(); dwin.pickName:Show()
        dwin.pickName:SetText(d.current.label)
    else
        dwin.botHead:Hide(); dwin.pickName:Hide()
    end
    dwin:SetHeight(full and dwin.fullHeight or dwin.shortHeight)
end

function openDetail(seg, m, row)
    if not seg then return end
    if m.key == "active" then m = MODE_BY_KEY[row.player.heal > row.player.damage and "heal" or "damage"] end
    if not dwin then buildDetailWindow() end
    detail = { seg = seg, mode = m, guid = row.guid, target = row.target, pet = row.pet, name = row.label }
    dOffset = 0
    dwin:Show()
    refreshDetail()
    refreshReportTitle()
end

local function refreshAll() refresh(); refreshDetail() end


---------------------------------------------------------------------------
-- Wlasne menu (bez UIDropDownMenu, zeby nie psuc bezpiecznych ramek)
---------------------------------------------------------------------------
local menu

local function hideMenu() if menu then menu:Hide() end end

local function showMenu(anchor, title, items)
    if not menu then
        local blocker = CreateFrame("Button", nil, UIParent)
        blocker:SetAllPoints(UIParent)
        blocker:SetFrameStrata("FULLSCREEN")
        blocker:RegisterForClicks("AnyUp")
        blocker:SetScript("OnClick", hideMenu)
        menu = CreateFrame("Frame", "BystanderRecMenu", UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        ns.Metal.Window(menu)
        menu.blocker, menu.items = blocker, {}
        menu.title = text(menu, 12)
        menu.title:SetPoint("TOPLEFT", 8, -7)
        ns.Metal.Label(menu.title, RED[1], RED[2], RED[3])
        menu:SetScript("OnHide", function(self) if not self:IsShown() then self.blocker:Hide() end end)
        tinsert(UISpecialFrames, "BystanderRecMenu") -- zamykanie klawiszem Esc
    end
    menu.title:SetText(title)
    local width = menu.title:GetStringWidth()
    for i, it in ipairs(items) do
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(18)
            b:SetPoint("TOPLEFT", 1, -24 - (i - 1) * 18)
            b:SetPoint("TOPRIGHT", -1, -24 - (i - 1) * 18)
            b.hl = b:CreateTexture(nil, "BACKGROUND")
            b.hl:SetAllPoints(b)
            b.hl:SetTexture(1, 1, 1, 0.14)
            b.hl:Hide()
            b:SetScript("OnEnter", function(self) self.hl:Show() end)
            b:SetScript("OnLeave", function(self) self.hl:Hide() end)
            b.mark = b:CreateTexture(nil, "ARTWORK")
            b.mark:SetWidth(4); b.mark:SetHeight(10)
            b.mark:SetPoint("LEFT", 5, 0)
            b.mark:SetTexture(RED[1], RED[2], RED[3], 1)
            b.text = text(b, 12)
            b.text:SetPoint("LEFT", 15, 0)
            menu.items[i] = b
        end
        b.text:SetText(it.text)
        if it.checked then b.mark:Show() else b.mark:Hide() end
        b:SetScript("OnClick", function()
            if not it.again then hideMenu() end
            it.func()
            if it.again then it.again() end
        end)
        b:Show()
        width = max(width, b.text:GetStringWidth() + 10)
    end
    for i = #items + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetWidth(width + 26)
    menu:SetHeight(#items * 18 + 30)
    menu:ClearAllPoints()
    if anchor == win then
        menu:SetPoint("TOPRIGHT", win, "TOPLEFT", -4, 0)
    else
        menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    end
    menu.blocker:Show()
    menu:Show()
end

local function setMode(key)
    db.mode, offset = key, 0
    refresh()
    refreshReportTitle()
end

local function stepMode(delta)
    setMode(MODES[(mode().index - 1 + delta) % #MODES + 1].key)
end

function openModeMenu(anchor)
    local items = {}
    for _, m in ipairs(MODES) do
        tinsert(items, { text = m.name, checked = m == mode(), func = function() setMode(m.key) end })
    end
    showMenu(anchor, "Tryb", items)
end

local function setSegment(seg)
    viewSeg, offset = seg, 0
    refresh()
end

local function openSegmentMenu(anchor)
    local items = {
        { text = "Biezaca walka", checked = viewSeg == nil, func = function() setSegment(nil) end },
        { text = "Calosc", checked = viewSeg == ns.char.total, func = function() lastTotal = ns.char.total setSegment(ns.char.total) end },
    }
    for _, seg in ipairs(ns.char.history) do
        tinsert(items, {
            text = ("%s%s|r  |cff909090%s  %s|r"):format(seg.boss and "|cffff7766" or "|cffffffff", ns.SegName(seg), clock(seg.time), seg.clock or ""),
            checked = viewSeg == seg, func = function() setSegment(seg) end,
        })
    end
    showMenu(anchor, "Walka", items)
end

---------------------------------------------------------------------------
-- Raport na czat. Linie ida pojedynczo, zeby nie zlapac wyciszenia za spam.
---------------------------------------------------------------------------
local REPORT_DELAY = 0.3
local queue = {}
local sending                -- nick, do ktorego idzie szept
local sender = CreateFrame("Frame")
sender:Hide()
sender.wait = 0
-- Zly albo nieobecny nick: przerywamy, zamiast dostac ten sam blad przy kazdej linii.
sender:RegisterEvent("CHAT_MSG_SYSTEM")
sender:SetScript("OnEvent", function(_, _, msg)
    if sending and msg and msg:lower() == ERR_CHAT_PLAYER_NOT_FOUND_S:format(sending):lower() then
        sending = nil
        wipe(queue)
    end
end)
sender:SetScript("OnUpdate", function(self, elapsed)
    self.wait = self.wait - elapsed
    if self.wait > 0 then return end
    local e = tremove(queue, 1)
    if not e then self.wait = 0; self:Hide() return end
    self.wait = REPORT_DELAY
    if e[2] == "WHISPER" then sending = e[3] else sending = nil end
    SendChatMessage(e[1], e[2], nil, e[3])
end)

local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "/")) end

function ns.Report(channel, count, target, fromDetail)
    if #queue > 0 then return ns.Print("poprzedni raport jeszcze sie wysyla.") end
    local seg, m, list, who
    if fromDetail then
        if not detail then return end
        buildDetail()
        seg, m, list, who = detail.seg, detail.mode, top, detail.name
    else
        seg, m, list = segment(), mode(), rows
        buildMain(seg)
    end
    if not seg or #list == 0 then return ns.Print("brak danych do raportu.") end
    local function add(line) queue[#queue + 1] = { plain(line):sub(1, 250), channel, target } end
    add(("BystanderRec: %s%s - %s (%s)"):format(m.name, who and (" - " .. who) or "", segLabel(seg), clock(ns.SegTime(seg))))
    for i = 1, min(count, #list) do
        local r = list[i]
        add(("%s%s  %s"):format(r.rank and (r.rank .. ". ") or "", r.label, r.text))
    end
    sender:Show()
    refreshAll()
    return true
end

---------------------------------------------------------------------------
-- Okno raportu
---------------------------------------------------------------------------
local RW, RROW_H, RLIST_Y = 230, 17, 78
local rwin
local dests = {}             -- lista kanalow: {key, label, channel, target, off}
local picked                 -- klucz wybranego kanalu
local reportDetail           -- true = raport z okna szczegolow

local function buildDests()
    wipe(dests)
    local function add(key, label, channel, target, off)
        dests[#dests + 1] = { key = key, label = label, channel = channel, target = target, off = off }
    end
    add("SAY", "Mow (say)", "SAY")
    local _, kind = IsInInstance()
    if kind == "pvp" then
        add("BATTLEGROUND", "Pole bitwy", "BATTLEGROUND")
    else
        if GetNumPartyMembers() > 0 then add("PARTY", "Grupa", "PARTY") end
        if GetNumRaidMembers() > 0 then add("RAID", "Rajd", "RAID") end
    end
    if IsInGuild() then
        add("GUILD", "Gildia", "GUILD")
        add("OFFICER", "Oficerowie", "OFFICER")
    end
    add("WHISPER", "Szept (nick wpisz nizej)", "WHISPER")
    -- pozycja jest zawsze, zeby zmiana celu nie przestawila po cichu kanalu
    if UnitIsPlayer("target") and UnitIsFriend("player", "target") then
        local name, realm = UnitName("target")
        if realm and realm ~= "" then name = name .. "-" .. realm end
        add("TARGET", "Szept do celu: " .. name, "WHISPER", name)
    else
        add("TARGET", "Szept do celu: (brak)", "WHISPER", nil, true)
    end
    local list = { GetChannelList() }          -- pary: numer, nazwa
    for i = 1, #list - 1, 2 do
        add("#" .. list[i + 1], list[i] .. ". " .. list[i + 1], "CHANNEL", list[i])
    end
end

local function findDest(key)
    for _, d in ipairs(dests) do if d.key == key then return d end end
end

local function pick(key)
    picked, db.reportTo = key, key
    for i, d in ipairs(dests) do
        if d.key == key then rwin.rows[i].dot:Show() else rwin.rows[i].dot:Hide() end
    end
end

local function reportRow(i)
    local b = CreateFrame("Button", nil, rwin)
    b:SetHeight(RROW_H)
    b:SetPoint("TOPLEFT", 6, -RLIST_Y - (i - 1) * RROW_H)
    b:SetPoint("TOPRIGHT", -6, -RLIST_Y - (i - 1) * RROW_H)
    local box = b:CreateTexture(nil, "BACKGROUND")
    box:SetPoint("LEFT", 2, 0)
    ns.Metal.Box(box, false)
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetPoint("LEFT", 2, 0)
    ns.Metal.Box(b.dot, true)
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints(b)
    b.hl:SetTexture(1, 1, 1, 0.10)
    b.hl:Hide()
    b.text = text(b, 12)
    b.text:SetHeight(14)
    b.text:SetPoint("LEFT", 20, 0)
    b.text:SetPoint("RIGHT", -2, 0)
    b:SetScript("OnEnter", function(self) self.hl:Show() end)
    b:SetScript("OnLeave", function(self) self.hl:Hide() end)
    b:SetScript("OnClick", function()
        pick(dests[i].key)
        if picked == "WHISPER" then rwin.name:SetFocus() else rwin.name:ClearFocus() end
    end)
    rwin.rows[i] = b
    return b
end

local function updateReportWindow()
    buildDests()
    for i, d in ipairs(dests) do
        local b = rwin.rows[i] or reportRow(i)
        b.text:SetText(d.label)
        if d.off then b.text:SetTextColor(0.5, 0.5, 0.5) else b.text:SetTextColor(1, 1, 1) end
        if d.key == picked then b.dot:Show() else b.dot:Hide() end
        b:Show()
    end
    for i = #dests + 1, #rwin.rows do rwin.rows[i]:Hide() end
    rwin:SetHeight(RLIST_Y + #dests * RROW_H + 66)
end

function refreshReportTitle()
    if not rwin or not rwin:IsShown() then return end
    if reportDetail and detail then
        rwin.title:SetText(("Raport |cff9a9a9a- %s - %s|r"):format(detail.name, detail.mode.name))
    else
        rwin.title:SetText(("Raport |cff9a9a9a- %s|r"):format(mode().name))
    end
end

local function sendReport()
    local d = findDest(picked)
    if not d then return ns.Print("wybierz kanal z listy.") end
    local target = d.target
    if d.key == "WHISPER" then
        target = rwin.name:GetText():gsub("%s+", "")
        if target == "" then
            rwin.name:SetFocus()
            return ns.Print("wpisz nick, do ktorego wyslac szept.")
        end
        db.reportName = target
    elseif d.off then
        return ns.Print("najpierw wez w cel gracza ze swojej frakcji.")
    end
    if ns.Report(d.channel, db.reportCount, target, reportDetail) then rwin:Hide() end
end

local function buildReportWindow()
    rwin = createWindow("BystanderRecReport")
    rwin:Hide()
    rwin:SetFrameStrata("HIGH")
    rwin:SetWidth(RW)
    rwin:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    tinsert(UISpecialFrames, "BystanderRecReport")
    rwin.rows = {}
    local b = iconButton(rwin.header, "close", "Zamknij", function() rwin:Hide() end)
    rwin.title:SetPoint("RIGHT", b, "LEFT", -4, 0)

    local label = text(rwin, 12)
    label:SetPoint("TOPLEFT", 9, -26)
    local slider = CreateFrame("Slider", nil, rwin)
    rwin.slider = slider
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", 9, -42)
    slider:SetPoint("TOPRIGHT", -9, -42)
    slider:SetHeight(12)
    slider:EnableMouse(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT"); track:SetPoint("RIGHT")
    track:SetHeight(4)
    track:SetTexture(0.28, 0.28, 0.30, 1)
    slider:SetThumbTexture(FLAT)
    local thumb = slider.GetThumbTexture and slider:GetThumbTexture()
    if thumb then
        thumb:SetWidth(8); thumb:SetHeight(12)
        thumb:SetVertexColor(RED[1], RED[2], RED[3])
    end
    slider:SetMinMaxValues(1, 25)
    slider:SetValueStep(1)
    slider:SetScript("OnValueChanged", function(self)
        db.reportCount = floor(self:GetValue() + 0.5)
        label:SetText("Ile pozycji: |cffff5555" .. db.reportCount .. "|r")
    end)
    label:SetText("Ile pozycji: |cffff5555" .. db.reportCount .. "|r")
    slider:SetValue(db.reportCount)

    local to = text(rwin, 12)
    to:SetPoint("TOPLEFT", 9, -61)
    to:SetTextColor(RED[1], RED[2], RED[3])
    to:SetText("Wyslij do")

    local who = text(rwin, 12)
    who:SetPoint("BOTTOMLEFT", 9, 41)
    who:SetText("Nick:")
    local e = CreateFrame("EditBox", nil, rwin)
    rwin.name = e
    e:SetAutoFocus(false)
    e:SetFont(FONT, 12)
    e:SetTextInsets(5, 5, 0, 0)
    e:SetMaxLetters(48)
    e:SetHeight(18)
    e:SetPoint("BOTTOMLEFT", 40, 38)
    e:SetPoint("BOTTOMRIGHT", -9, 38)
    ns.Metal.Face(e, ns.Metal.WELL)
    e:SetText(db.reportName or "")
    e:SetScript("OnEditFocusGained", function(self) pick("WHISPER"); self:HighlightText() end)
    e:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); sendReport() end)

    local send = CreateFrame("Button", nil, rwin)
    rwin.send = send
    send:SetHeight(22)
    send:SetPoint("BOTTOMLEFT", 9, 9)
    send:SetPoint("BOTTOMRIGHT", -9, 9)
    ns.Metal.Face(send)
    local st = text(send, 12, "CENTER")
    st:SetPoint("CENTER")
    st:SetText("Wyslij raport")
    send:SetScript("OnEnter", function(self) self:SetBackdropColor(ns.Metal.LIT[1], ns.Metal.LIT[2], ns.Metal.LIT[3], 1) end)
    send:SetScript("OnLeave", function(self) self:SetBackdropColor(ns.Metal.FACE[1], ns.Metal.FACE[2], ns.Metal.FACE[3], 1) end)
    send:SetScript("OnClick", sendReport)

    rwin:SetScript("OnHide", function() e:ClearFocus() end)
    -- sklad grupy, cel i kanaly moga sie zmienic przy otwartym oknie
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED",
        "PLAYER_GUILD_UPDATE", "CHANNEL_UI_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        rwin:RegisterEvent(event)
    end
    rwin:SetScript("OnEvent", function(self) if self:IsShown() then updateReportWindow() end end)
end

function openReport(fromDetail)
    if not rwin then buildReportWindow() end
    reportDetail = fromDetail and detail ~= nil
    buildDests()
    picked = db.reportTo
    if not findDest(picked) then
        picked = findDest("BATTLEGROUND") and "BATTLEGROUND" or findDest("RAID") and "RAID"
            or findDest("PARTY") and "PARTY" or "SAY"
    end
    updateReportWindow()
    rwin:Show()
    refreshReportTitle()
end
ns.OpenReport = openReport

-- dla Config.lua i Graph.lua
ns.ui = { window = function(...) return createWindow(...) end, text = text, icon = iconButton, short = short, clock = clock,
    segLabel = segLabel, refresh = function() refresh() end, red = RED }

---------------------------------------------------------------------------
-- Wyglad z opcji
---------------------------------------------------------------------------
local function applyLock()
    if db.locked then win.grip:Hide() else win.grip:Show() end
end

function ns.PaintWindow(f)
    local k = f == win and "" or "2"
    local t, b, x = db.colors["title" .. k], db.colors["back" .. k], db.colors["titleText" .. k]
    if ns.Metal.IsPrism() then
        local background, title = ns.defaults.colors["back" .. k], ns.defaults.colors["titleText" .. k]
        if b[1] == background[1] and b[2] == background[2] and b[3] == background[3] then
            b = { ns.Metal.PLATE[1], ns.Metal.PLATE[2], ns.Metal.PLATE[3], b[4] }
        end
        if x[1] == title[1] and x[2] == title[2] and x[3] == title[3] then x = ns.Metal.HOVER end
    end
    f.bar:SetVertexColor(t[1], t[2], t[3], t[4])
    f:SetBackdropColor(b[1], b[2], b[3], b[4])
    f.title:SetTextColor(x[1], x[2], x[3])
end

ns.Metal.OnTheme(function()
    if db then for _, frame in ipairs(windows) do ns.PaintWindow(frame) end end
end)

local function placeButtons()
    local x = -3
    for _, b in ipairs(win.buttons) do
        if db.buttons[b.key] then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", x, 0)
            b:Show()
            x = x - 15
        else
            b:Hide()
        end
    end
    win.title:ClearAllPoints()
    win.title:SetPoint("LEFT", 6, 0)
    win.title:SetPoint("RIGHT", x - 4, 0)
end

function ns.ApplyLook()
    FONT, BAR = ns.FontPath(db.font), ns.BarPath(db.texture)
    for _, t in ipairs(texts) do t:SetFont(FONT, t.size) end
    for _, f in ipairs(windows) do
        ns.PaintWindow(f)
        f:SetClampedToScreen(db.clamp)
    end
    win:SetScale(db.scale)
    win:SetFrameStrata(db.strata)
    if dwin then dwin:SetFrameStrata(db.strata == "LOW" and "MEDIUM" or db.strata) end
    placeButtons()
    applyLock()
    local c = db.colors.total
    win.totalBar.sb:SetStatusBarColor(c[1], c[2], c[3], c[4])
    layoutBars()
    refresh()
end

local function resetPosition()
    db.point, db.scale = nil, 1
    db.width, db.height, db.barHeight = ns.defaults.width, ns.defaults.height, ns.defaults.barHeight
    win:ClearAllPoints()
    win:SetPoint("RIGHT", UIParent, "RIGHT", -40, -60)
    win:SetWidth(db.width); win:SetHeight(db.height)
    ns.ApplyLook()
end
ns.ResetPosition = resetPosition

-- Okno znika samo w walce albo tam, gdzie nic nie liczymy. /brec pokazuje je mimo to do nastepnej zmiany.
local fighting, forced = false, false
function ns.UpdateShown(combat)
    if combat ~= nil then fighting, forced = combat, false end
    local hide = (db.autoHide and fighting) or (db.hideIdle and not ns.collecting)
    if not hide then forced = false end
    if db.shown and (forced or not hide) then
        if not win:IsShown() then win:Show() refresh() end
    else
        win:Hide()
    end
end

function ns.Toggle()
    if win:IsShown() then
        db.shown, forced = false, false
    else
        db.shown, forced = true, true
    end
    ns.UpdateShown()
end

-- Dane pod innym katem: otwarte szczegoly moglyby pokazywac cos, czego juz nie ma na liscie.
function ns.RefreshData()
    offset = 0
    if dwin then dwin:Hide() end
    refresh()
end

---------------------------------------------------------------------------
-- Pytanie o czyszczenie: wlasne okno, bo okienka gry potrafia zniknac przy ladowaniu albo pod innymi
---------------------------------------------------------------------------
local awin

local function bigButton(parent, label, func)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24)
    ns.Metal.Face(b)
    b.label = text(b, 13, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b:SetScript("OnEnter", function(self) self:SetBackdropColor(ns.Metal.LIT[1], ns.Metal.LIT[2], ns.Metal.LIT[3], 1) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropColor(ns.Metal.FACE[1], ns.Metal.FACE[2], ns.Metal.FACE[3], 1) end)
    b:SetScript("OnClick", func)
    return b
end

-- why: powod (nowa instancja, nowa druzyna); bez niego pyta gracz przyciskiem i kasowane jest wszystko.
function ns.ShowAsk(why)
    if not awin then
        awin = createWindow("BystanderRecAsk")
        awin:SetFrameStrata("DIALOG")
        awin:SetWidth(300)
        awin:SetHeight(112)
        awin:SetPoint("TOP", UIParent, "TOP", 0, -170)
        awin.why = text(awin, 14, "CENTER")
        awin.why:SetPoint("TOP", 0, -28)
        awin.why:SetTextColor(1, 0.69, 0.18)
        awin.ask = text(awin, 13, "CENTER")
        awin.ask:SetPoint("TOP", 0, -48)
        awin.yes = bigButton(awin, "Wyczysc", function()
            awin:Hide()
            if awin.manual then ns.Reset() else ns.AnswerReset(true) end
        end)
        awin.yes:SetPoint("BOTTOMLEFT", 10, 10)
        awin.yes:SetPoint("BOTTOMRIGHT", awin, "BOTTOM", -4, 10)
        awin.no = bigButton(awin, "Zostaw", function()
            awin:Hide()
            if not awin.manual then ns.AnswerReset(false) elseif ns.char.fresh then ns.ShowAsk(ns.char.asked) end
        end)
        awin.no:SetPoint("BOTTOMRIGHT", -10, 10)
        awin.no:SetPoint("BOTTOMLEFT", awin, "BOTTOM", 4, 10)
        ns.askWin = awin
    end
    awin.manual = not why
    awin.title:SetText("BystanderRec")
    awin.why:SetText(why or "Czyszczenie danych")
    awin.ask:SetText(why and "Wyczyscic dane sprzed tej chwili?" or "Usunac wszystkie zebrane dane?")
    awin:Show()
end

function ns.OnReset()
    viewSeg, offset, detail = viewSeg and viewSeg == lastTotal and ns.char.total or nil, 0, nil
    lastTotal = ns.char.total
    if dwin then dwin:Hide() end
    if rwin then rwin:Hide() end
    if awin and not ns.char.fresh then awin:Hide() end
    refresh()
end

function ns.OnFightEnd() refreshAll() end

function ns.Test()
    if not ns.LoadTest() then return ns.Print("poczekaj na koniec walki.") end
    if not win:IsShown() then ns.Toggle() end
    setSegment(ns.char.history[1])
end

---------------------------------------------------------------------------
-- Glowne okno
---------------------------------------------------------------------------
local function savePosition()
    local p, _, rp, x, y = win:GetPoint()
    db.point = { p, rp, x, y }
end

local function buildMinimap()
    local b = CreateFrame("Button", "BystanderRecMinimapButton", Minimap)
    b:SetWidth(31); b:SetHeight(31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetWidth(21); icon:SetHeight(21)
    icon:SetPoint("TOPLEFT", 6, -5)
    icon:SetTexture(MEDIA .. "logo")
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetWidth(53); border:SetHeight(53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local function place()
        local a = math.rad(db.minimapAngle)
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", 80 * math.cos(a), 80 * math.sin(a))
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            db.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then ns.OpenConfig() else ns.Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("BystanderRec", RED[1], RED[2], RED[3])
        GameTooltip:AddLine("Lewy klik: pokaz / ukryj", 1, 1, 1)
        GameTooltip:AddLine("Prawy klik: opcje", 1, 1, 1)
        if db.fix then
            GameTooltip:AddLine("Interwencje naprawy loga: " .. ns.fixCount, 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    function ns.UpdateMinimap() if db.minimap then b:Show() else b:Hide() end end
    ns.UpdateMinimap()
end

function ns.BuildUI()
    db = ns.db
    win = createWindow("BystanderRecFrame", savePosition)
    ns.win = win
    win:SetWidth(db.width); win:SetHeight(db.height)
    if db.point then
        win:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    else
        win:SetPoint("RIGHT", UIParent, "RIGHT", -40, -60)
    end
    win:SetResizable(true)
    win:SetMinResize(160, 60)
    win:SetMaxResize(700, 800)

    local function rightClick(_, button) if button == "RightButton" then openModeMenu(win) end end
    win:SetScript("OnMouseUp", rightClick)
    win.header:SetScript("OnMouseUp", rightClick)

    -- od prawej
    local h = win.header
    win.buttons = {}
    for _, v in ipairs({
        { "close", "Ukryj okno (/brec)", ns.Toggle },
        { "next", "Nastepny tryb", function() stepMode(1) end },
        { "prev", "Poprzedni tryb", function() stepMode(-1) end },
        { "reset", "Wyczysc dane", function() ns.ShowAsk() end },
        { "segment", "Wybor walki", function(self) openSegmentMenu(self) end },
        { "options", "Opcje", function() ns.OpenConfig() end },
        { "report", "Raport na czat", function() openReport(false) end },
    }) do
        local b = iconButton(h, v[1], v[2], v[3])
        b.key = v[1]
        win.buttons[#win.buttons + 1] = b
    end

    local s = CreateFrame("Slider", nil, win)
    win.scroll = s
    s:SetOrientation("VERTICAL")
    s:SetPoint("TOPRIGHT", -2, -TITLE_H - 1)
    s:SetPoint("BOTTOMRIGHT", -2, 15)
    s:SetWidth(7)
    s:EnableMouse(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetTexture(0.03, 0.03, 0.035, 0.9)
    s:SetThumbTexture(FLAT)
    local thumb = s:GetThumbTexture()
    if thumb then
        thumb:SetWidth(7); thumb:SetHeight(24)
        thumb:SetVertexColor(0.62, 0.10, 0.08)
    end
    s:SetValueStep(1)
    s:SetMinMaxValues(0, 1)
    s:SetValue(0)
    s:SetScript("OnValueChanged", function(self)
        if self.quiet then return end
        local v = floor(self:GetValue() + 0.5)
        if v ~= offset then offset = v refresh() end
    end)
    s:Hide()

    win.empty = text(win, 12, "CENTER")
    win.empty:SetPoint("CENTER", 0, -8)
    win.empty:SetTextColor(0.5, 0.5, 0.5)
    win.empty:SetText("Brak danych")

    win.totalBar = createBar(win)
    win.totalBar.sb.goal = 1
    win.totalBar:Hide()

    win.grip = CreateFrame("Button", nil, win)
    win.grip:SetFrameLevel(win:GetFrameLevel() + 10)
    win.grip:SetWidth(14); win.grip:SetHeight(14)
    win.grip:SetPoint("BOTTOMRIGHT")
    win.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    win.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    win.grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
    win.grip:SetScript("OnMouseUp", function()
        win:StopMovingOrSizing()
        win:SetUserPlaced(false)
        db.width, db.height = win:GetWidth(), win:GetHeight()
        savePosition()
    end)
    win:SetScript("OnMouseWheel", function(_, delta) offset = max(0, offset - delta); refresh() end)
    ns.ApplyLook()
    win:SetScript("OnSizeChanged", function() layoutBars(); refresh() end)
    buildMinimap()
    ns.UpdateShown()
    for key in pairs(db.realtime) do ns.OpenRealtime(key) end

    -- osobna ramka, zeby okno szczegolow zylo takze przy ukrytym glownym
    local acc = 0
    CreateFrame("Frame"):SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.5 then return end
        acc = 0
        if ns.InFight() then refreshAll() end
    end)
end

---------------------------------------------------------------------------
-- Komendy
---------------------------------------------------------------------------
SLASH_BYSTANDERREC1 = "/brec"
SLASH_BYSTANDERREC2 = "/bystanderrec"
SlashCmdList["BYSTANDERREC"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" then
        ns.Toggle()
    elseif msg == "reset" then
        ns.Reset(); ns.Print("dane wyczyszczone.")
    elseif msg == "opcje" then
        ns.OpenConfig()
    elseif msg == "pauza" then
        db.collect = not db.collect
        ns.UpdateCollecting()
        refresh()
        ns.Print(db.collect and "zbieram dane." or "zbieranie danych wstrzymane.")
    elseif msg == "test" then
        ns.Test()
    elseif msg == "raport" then
        openReport(false)
    elseif msg == "napraw" then
        ns.ClearLog(); ns.Print("combat log wyczyszczony recznie.")
    elseif msg == "status" then
        ns.Print(("naprawa: %s, interwencje: %d, ostatni wpis loga: %s"):format(
            db.fix and "wlaczona" or "wylaczona", ns.fixCount,
            ns.lastLog > 0 and ("%.1f s temu"):format(GetTime() - ns.lastLog) or "brak"))
    elseif msg == "pozycja" then
        resetPosition()
    else
        ns.Print("komendy:")
        for _, l in ipairs({ "/brec - pokaz / ukryj okno", "/brec opcje - ustawienia", "/brec pauza - wstrzymaj albo wznow liczenie", "/brec test - dane testowe", "/brec raport - okno raportu", "/brec reset - wyczysc dane",
            "/brec napraw - recznie odblokuj combat log", "/brec status - stan naprawy loga",
            "/brec pozycja - przywroc uklad okna" }) do
            DEFAULT_CHAT_FRAME:AddMessage("  " .. l)
        end
    end
end
