-- BystanderRec - wykresy: na zywo (rajd, siec, pojedynczy gracz) i przebieg zakonczonej walki
local ADDON, ns = ...

local GetTime = GetTime
local floor, max, min = math.floor, math.max, math.min
local tremove = table.remove
local FLAT = "Interface\\Buttons\\WHITE8X8"
local EVERY = 0.5            -- co ile sekund nowa kolumna
local POINTS = 80            -- kolumn na wykresie na zywo
local SMOOTH = 6             -- srednia z tylu kolumn, bo pojedyncze ciosy skacza
local COLORS = { damage = { 0.90, 0.16, 0.12 }, heal = { 0.25, 0.78, 0.35 }, taken = { 0.95, 0.52, 0.14 }, healed = { 0.35, 0.72, 0.85 } }

---------------------------------------------------------------------------
-- Pole wykresu: slupki od dolu, siatka i opis skali
---------------------------------------------------------------------------
local function createPlot(parent)
    local plot = CreateFrame("Frame", nil, parent)
    ns.Metal.Face(plot, ns.Metal.WELL)
    plot.cols, plot.lines = {}, {}
    for i = 1, 3 do
        local t = plot:CreateTexture(nil, "BORDER")
        t:SetTexture(1, 1, 1, 0.07)
        t:SetHeight(1)
        plot.lines[i] = t
    end
    plot.top = ns.ui.text(plot, 10)
    plot.top:SetPoint("TOPLEFT", 4, -3)
    plot.top:SetTextColor(0.65, 0.65, 0.65)
    return plot
end

-- Okragla gora skali: 1, 2 albo 5 razy potega dziesiatki
local function ceiling(v)
    if v <= 0 then return 1 end
    local p = 10 ^ floor(math.log10(v))
    for _, k in ipairs({ 1, 2, 5 }) do if v <= k * p then return k * p end end
    return 10 * p
end

local function drawPlot(plot, values, count, slots, color)
    local w, h, peak = plot:GetWidth() - 4, plot:GetHeight() - 4, 0
    for i = 1, count do peak = max(peak, values[i]) end
    local roof = ceiling(peak)
    local wide = w / slots
    for i = 1, max(slots, #plot.cols) do
        local t, v = plot.cols[i], i <= slots and values[i - (slots - count)] or 0
        if v > 0 then
            if not t then
                t = plot:CreateTexture(nil, "ARTWORK")
                t:SetTexture(FLAT)
                plot.cols[i] = t
            end
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", 2 + (i - 1) * wide, 2)
            t:SetWidth(max(1, wide))
            t:SetHeight(max(1, h * v / roof))
            t:SetGradientAlpha("VERTICAL", color[1] * 0.35, color[2] * 0.35, color[3] * 0.35, 0.95, color[1], color[2], color[3], 1)
            t:Show()
        elseif t then
            t:Hide()
        end
    end
    for i, t in ipairs(plot.lines) do
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", 2, 2 + h * i / 4)
        t:SetPoint("BOTTOMRIGHT", -2, 2 + h * i / 4)
    end
    plot.top:SetText(ns.ui.short(roof))
end

---------------------------------------------------------------------------
-- Na zywo
---------------------------------------------------------------------------
local function fromFlow(field)
    return function(w)
        local from = ns.flow
        if w.guid then from = ns.watched[w.guid] or {} end      -- wykres gracza nigdy nie pokazuje calego rajdu
        local sum = from[field] or 0
        local v = max(0, sum - (w.before or sum))
        w.before = sum
        return v / EVERY
    end
end
local function net(i) return function() return (select(i, GetNetStats())) or 0 end end
local function whole(unit) return function(v) return ("%d%s"):format(v, unit) end end
local function traffic(v) return ("%.2f KB/s"):format(v) end

ns.REALTIME = {
    { key = "dps", name = "DPS rajdu", read = fromFlow("damage"), color = COLORS.damage, smooth = true },
    { key = "dtps", name = "Obrywanie rajdu", read = fromFlow("taken"), color = COLORS.taken, smooth = true },
    { key = "hps", name = "HPS rajdu", read = fromFlow("heal"), color = COLORS.heal, smooth = true },
    { key = "htps", name = "Leczenie otrzymane", read = fromFlow("healed"), color = COLORS.healed, smooth = true },
    { key = "fps", name = "Klatki (FPS)", read = function() return GetFramerate() end, color = { 0.8, 0.8, 0.8 }, show = whole("") },
    { key = "lag", name = "Opoznienie", read = net(3), color = { 0.95, 0.75, 0.2 }, show = whole(" ms") },
    { key = "down", name = "Pobieranie", read = net(1), color = { 0.4, 0.6, 0.95 }, show = traffic },
    { key = "up", name = "Wysylanie", read = net(2), color = { 0.7, 0.45, 0.95 }, show = traffic },
}

local live = {}              -- klucz -> okno
ns.live = live

local function kindOf(key)
    for _, v in ipairs(ns.REALTIME) do if v.key == key then return v end end
    return ns.REALTIME[1]
end

local function sample(w)
    local v, n = w.kind.read(w), #w.raw
    if n >= POINTS then tremove(w.raw, 1) tremove(w.values, 1) n = n - 1 end
    w.raw[n + 1] = v
    if w.kind.smooth then
        local sum, from = 0, max(1, n + 2 - SMOOTH)
        for i = from, n + 1 do sum = sum + w.raw[i] end
        v = sum / (n + 2 - from)
    end
    w.values[n + 1] = v
    drawPlot(w.plot, w.values, n + 1, POINTS, w.kind.color)
    w.now:SetText(w.kind.show and w.kind.show(v) or ns.ui.short(v))
end

function ns.CloseRealtime(key)
    local w = live[key]
    if w then w:Hide() end
end

-- key: jeden z REALTIME albo "p:guid" dla pojedynczego gracza (tylko do konca sesji)
function ns.OpenRealtime(key, name)
    local w = live[key]
    local guid = key:match("^p:(.+)")
    if not w then
        local slot, saved = 0, ns.db.realtime[key]
        for _ in pairs(live) do slot = slot + 1 end
        local function remember()
            if guid then return end
            local p, _, rp, x, y = w:GetPoint()
            ns.db.realtime[key] = { p, rp, x, y }
        end
        w = ns.ui.window(nil, remember)
        w:SetWidth(230)
        w:SetHeight(110)
        if type(saved) == "table" and saved[1] then
            w:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
        else
            w:SetPoint("CENTER", UIParent, "CENTER", -260 + slot % 3 * 260, 140 - floor(slot / 3) % 3 * 130)
        end
        w.kind, w.guid = kindOf(key), guid
        w.title:SetText(name or w.kind.name)
        local b = ns.ui.icon(w.header, "close", "Zamknij", function() w:Hide() end)
        w.now = ns.ui.text(w.header, 12, "RIGHT")
        w.now:SetPoint("RIGHT", b, "LEFT", -4, 0)
        w.now:SetTextColor(1, 0.69, 0.18)
        w.title:SetPoint("RIGHT", w.now, "LEFT", -4, 0)
        w.plot = createPlot(w)
        w.plot:SetPoint("TOPLEFT", 4, -23)
        w.plot:SetPoint("BOTTOMRIGHT", -4, 4)
        w:SetScript("OnUpdate", function(self, elapsed)
            self.wait = (self.wait or 0) - elapsed
            if self.wait > 0 then return end
            self.wait = EVERY
            sample(self)
        end)
        w:SetScript("OnHide", function(self)
            if self:IsShown() then return end       -- Alt+Z albo mapa schowaly caly interfejs, okno zaraz wroci
            ns.db.realtime[key] = nil
            if guid then ns.watched[guid] = nil end
        end)
        w.remember = remember
        live[key] = w
    end
    if guid then ns.watched[guid] = ns.watched[guid] or {} end
    w.raw, w.values, w.before = {}, {}, nil
    w:Show()
    w.remember()
end

---------------------------------------------------------------------------
-- Przebieg walki jednego gracza
---------------------------------------------------------------------------
local FIELDS = { { "damage", "Obrazenia" }, { "heal", "Leczenie" }, { "taken", "Otrzymane" }, { "healed", "Leczenie otrzymane" } }
local gwin
local shown                  -- { seg, guid, field }

local function drawGraph()
    local p = shown.seg.players[shown.guid]
    if not p then gwin:Hide() return end
    gwin.title:SetText(("%s |cff9a9a9a- przebieg walki - %s|r"):format(p.name, ns.ui.segLabel(shown.seg)))
    local data = p.time and p.time[shown.field]
    for _, b in ipairs(gwin.tabs) do ns.Metal.Lit(b, b.field == shown.field) end
    local length = max(1, floor(ns.SegTime(shown.seg)))
    local bin = max(1, math.ceil(length / 140))
    local slots, values, best = math.ceil(length / bin), {}, 0
    for i = 1, slots do
        local sum = 0
        for s = (i - 1) * bin + 1, i * bin do sum = sum + (data and data[s] or 0) end
        values[i] = sum / bin
        best = max(best, values[i])
    end
    drawPlot(gwin.plot, values, slots, slots, COLORS[shown.field])
    gwin.time:SetText(ns.ui.clock(length))
    if best > 0 then
        gwin.note:SetText("Najwiecej na sekunde: " .. ns.ui.short(best))
    elseif p.time then
        gwin.note:SetText("W tej walce nic takiego sie nie zapisalo.")
    else
        gwin.note:SetText("Brak wykresu. Wlacz kolumne Wykres w Opcje, Co liczyc.")
    end
end

function ns.OpenGraph(seg, guid, field)
    -- calosc nie ma przebiegu w czasie: pokazujemy ostatnia walke
    if seg == ns.char.total then seg = ns.GetCurrent() end
    if not seg or not seg.players[guid] then return ns.Print("tego gracza nie bylo w ostatniej walce, wybierz inna z listy walk.") end
    if not gwin then
        gwin = ns.ui.window("BystanderRecGraph")
        ns.graphWin = gwin
        table.insert(UISpecialFrames, "BystanderRecGraph")
        gwin:SetFrameStrata("MEDIUM")
        gwin:SetWidth(470)
        gwin:SetHeight(230)
        gwin:SetPoint("CENTER", 0, -190)
        local b = ns.ui.icon(gwin.header, "close", "Zamknij", function() gwin:Hide() end)
        gwin.title:SetPoint("RIGHT", b, "LEFT", -4, 0)
        gwin.plot = createPlot(gwin)
        gwin.plot:SetPoint("TOPLEFT", 6, -50)
        gwin.plot:SetPoint("BOTTOMRIGHT", -6, 22)
        gwin.note = ns.ui.text(gwin, 12)
        gwin.note:SetPoint("BOTTOMLEFT", 8, 5)
        gwin.time = ns.ui.text(gwin, 12, "RIGHT")
        gwin.time:SetPoint("BOTTOMRIGHT", -8, 5)
        gwin.tabs = {}
        for i, v in ipairs(FIELDS) do
            local t = ns.ui.button(gwin, 113, v[2], function()
                shown.field = v[1]
                drawGraph()
            end)
            t.field = v[1]
            t:SetPoint("TOPLEFT", 6 + (i - 1) * 115, -25)
            gwin.tabs[i] = t
        end
    end
    local known = false
    for _, v in ipairs(FIELDS) do known = known or v[1] == field end
    shown = { seg = seg, guid = guid, field = known and field or "damage" }
    gwin:Show()
    drawGraph()
end
