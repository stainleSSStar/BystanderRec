-- BystanderRec - okno opcji
local ADDON, ns = ...

local floor, max, min = math.floor, math.max, math.min
local tinsert = table.insert
local MEDIA = "Interface\\AddOns\\BystanderRec\\media\\"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local WIDTH, HEIGHT, LEFT = 640, 404, 132
local COL = 248                  -- druga kolumna
local ui = ns.ui
local db, win, page

---------------------------------------------------------------------------
-- Tekstury i czcionki: wlasne, z gry i z SharedMedia, jesli jest
---------------------------------------------------------------------------
local BARS = {
    { "Bystander", MEDIA .. "bar" }, { "Stal", MEDIA .. "bar_stal" }, { "Szklo", MEDIA .. "bar_szklo" }, { "Gladki", MEDIA .. "bar_gladki" },
    { "Plaski", MEDIA .. "bar_plaski" }, { "Walec", MEDIA .. "bar_walec" }, { "Pasy", MEDIA .. "bar_pasy" }, { "Segmenty", MEDIA .. "bar_segmenty" },
    { "Luski", MEDIA .. "bar_luski" }, { "Zar", MEDIA .. "bar_zar" }, { "Krawedz", MEDIA .. "bar_krawedz" },
    { "Blizzard", "Interface\\TargetingFrame\\UI-StatusBar" },
}
local FONTS = {
    { "Arial Narrow", "Fonts\\ARIALN.TTF" }, { "Friz Quadrata", "Fonts\\FRIZQT__.TTF" },
    { "Morpheus", "Fonts\\MORPHEUS.TTF" }, { "Skurri", "Fonts\\SKURRI.TTF" },
}

local function gather(own, kind)
    local list, have = {}, {}
    for _, v in ipairs(own) do list[#list + 1] = v have[v[1]] = true end
    local stub = rawget(_G, "LibStub")
    local media = stub and stub("LibSharedMedia-3.0", true)
    if media then
        for _, name in ipairs(media:List(kind)) do
            if not have[name] then list[#list + 1] = { name, media:Fetch(kind, name) } end
        end
    end
    return list
end

local function find(own, kind, name)
    for _, v in ipairs(gather(own, kind)) do if v[1] == name then return v[2] end end
    return own[1][2]
end
function ns.BarPath(name) return find(BARS, "statusbar", name) end
function ns.FontPath(name) return find(FONTS, "font", name) end

---------------------------------------------------------------------------
-- Klocki. Kazdy ma Refresh, wolane po kazdej zmianie, wiec zaleznosci same sie odswiezaja.
---------------------------------------------------------------------------
local function tip(self, title, line)
    if not line then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, 1, 0.69, 0.18)
    GameTooltip:AddLine(line, 1, 1, 1, true)
    GameTooltip:Show()
end
local function noTip() GameTooltip:Hide() end

local function refreshPage()
    for _, w in ipairs(page.widgets) do if w.Refresh then w:Refresh() end end
end

local function add(p, w, x, y)
    w:SetPoint("TOPLEFT", x, -y)
    tinsert(p.widgets, w)
    return w
end

local function head(p, x, y, label)
    local t = ui.text(p, 14)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetTextColor(1, 0.69, 0.18)
    t:SetText(label)
end

local function note(p, x, y, label)
    local t = ui.text(p, 12)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetWidth(WIDTH - LEFT - x - 14)
    t:SetTextColor(0.62, 0.60, 0.61)
    t:SetText(label)
    return t
end

local function button(parent, width, label, func)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(width)
    b:SetHeight(21)
    ns.Metal.Face(b)
    b.label = ui.text(b, 12, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(ns.Metal.HOVER[1], ns.Metal.HOVER[2], ns.Metal.HOVER[3], 1) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(ns.Metal.LINE[1], ns.Metal.LINE[2], ns.Metal.LINE[3], 1) end)
    b:SetScript("OnClick", func)
    return b
end
ui.button = button

-- get zwraca wartosc, set(v) zapisuje; when() == false wyszarza
local function check(p, x, y, label, get, set, help, when, icon)
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(18)
    b:SetWidth(230)
    b.box = b:CreateTexture(nil, "ARTWORK")
    b.box:SetPoint("LEFT", 0, 0)
    b.label = ui.text(b, 12)
    b.label:SetPoint("LEFT", icon and 34 or 18, 0)
    b.label:SetText(label)
    if icon then
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetWidth(12) t:SetHeight(12)
        t:SetPoint("LEFT", 18, 0)
        t:SetTexture(MEDIA .. icon)
        t:SetVertexColor(0.75, 0.75, 0.75)
    end
    function b:Refresh()
        ns.Metal.Box(self.box, get())
        self.off = when and not when()
        local v = self.off and 0.42 or 0.92
        self.label:SetTextColor(v, v, v)
        self.box:SetAlpha(self.off and 0.4 or 1)
    end
    b:SetScript("OnClick", function(self)
        if self.off then return end
        set(not get())
        refreshPage()
    end)
    b:SetScript("OnEnter", function(self)
        if not self.off then self.label:SetTextColor(1, 0.45, 0.35) end
        tip(self, label, help)
    end)
    b:SetScript("OnLeave", function(self) self:Refresh() noTip() end)
    return add(p, b, x, y)
end

-- zwykly przelacznik ustawienia db[key] albo t[key]
local function flag(p, x, y, label, key, after, help, when, t, icon)
    return check(p, x, y, label, function() return (t or db)[key] end, function(v)
        (t or db)[key] = v
        if after then after(v) end
    end, help, when, icon)
end

local function slider(p, x, y, label, low, high, step, get, set, show)
    local f = CreateFrame("Frame", nil, p)
    f:SetWidth(222)
    f:SetHeight(34)
    f.label = ui.text(f, 12)
    f.label:SetPoint("TOPLEFT", 0, 0)
    local s = CreateFrame("Slider", nil, f)
    f.slider = s
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("TOPLEFT", 0, -16)
    s:SetPoint("TOPRIGHT", 0, -16)
    s:SetHeight(14)
    s:EnableMouse(true)
    ns.Metal.Face(s, ns.Metal.WELL)
    s:SetThumbTexture(MEDIA .. "metal_face")
    local thumb = s:GetThumbTexture()
    if thumb then
        thumb:SetWidth(10) thumb:SetHeight(14)
        thumb:SetVertexColor(0.95, 0.14, 0.10)
    end
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetScript("OnValueChanged", function(self)
        local v = floor(self:GetValue() / step + 0.5) * step
        f.label:SetText(label .. ": |cffffb02e" .. (show and show(v) or v) .. "|r")
        if not f.quiet and math.abs(v - get()) > step / 10 then set(v) end
    end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(max(low, min(high, get() + d * step))) end)
    function f:Refresh()
        self.quiet = true
        s:SetValue(get())
        self.quiet = nil
        self.label:SetText(label .. ": |cffffb02e" .. (show and show(get()) or get()) .. "|r")
    end
    return add(p, f, x, y)
end

-- jedna z kilku mozliwosci
local function choice(p, x, y, list, get, set, width)
    for i, v in ipairs(list) do
        local b = button(p, width, v[2], function()
            set(v[1])
            refreshPage()
        end)
        function b:Refresh() ns.Metal.Lit(self, get() == v[1]) end
        add(p, b, x + (i - 1) * (width + 3), y)
    end
end

local function color(p, x, y, label, key, original, after)
    local b = CreateFrame("Button", nil, p)
    b:SetWidth(222)
    b:SetHeight(18)
    b.box = b:CreateTexture(nil, "ARTWORK")
    b.box:SetPoint("LEFT", 0, 0)
    b.box:SetWidth(30) b.box:SetHeight(13)
    b.label = ui.text(b, 12)
    b.label:SetPoint("LEFT", 38, 0)
    b.label:SetText(label)
    local function now()
        local c = db.colors[key]
        if c then return c[1], c[2], c[3], c[4] or 1 end
        return original()
    end
    function b:Refresh()
        local r, g, bl = now()
        self.box:SetTexture(r, g, bl, 1)
    end
    b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 0.45, 0.35) end)
    b:SetScript("OnLeave", function(self) self.label:SetTextColor(1, 1, 1) end)
    b:SetScript("OnClick", function(self)
        local r, g, bl, a = now()
        local kept = db.colors[key] and { r, g, bl, a }
        local alpha = key:find("^back") ~= nil or key:find("^title2?$") ~= nil
        local function put(v)
            db.colors[key] = v
            self:Refresh()
            after()
        end
        local function changed()
            local nr, ng, nb = ColorPickerFrame:GetColorRGB()
            put({ nr, ng, nb, alpha and 1 - OpacitySliderFrame:GetValue() or a })
        end
        ColorPickerFrame:Hide()
        ColorPickerFrame.func, ColorPickerFrame.opacityFunc = nil, nil      -- ustawienie koloru nie moze zapisac do poprzedniego pola
        ColorPickerFrame.hasOpacity, ColorPickerFrame.opacity = alpha, 1 - a
        ColorPickerFrame:SetColorRGB(r, g, bl)
        ColorPickerFrame.cancelFunc = function() put(kept) end
        ColorPickerFrame:Show()
        ColorPickerFrame.func, ColorPickerFrame.opacityFunc = changed, changed
    end)
    return add(p, b, x, y)
end

-- Lista do wyboru, przewijana kolkiem
local function picker(p, x, y, rows, list, get, set, paint)
    local f = CreateFrame("Frame", nil, p)
    f:SetWidth(232)
    f:SetHeight(rows * 21 + 4)
    ns.Metal.Face(f, ns.Metal.WELL)
    f.rows, f.offset = {}, 0
    for i = 1, rows do
        local b = CreateFrame("Button", nil, f)
        b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 21)
        b:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 21)
        b:SetHeight(20)
        b.tex = b:CreateTexture(nil, "BACKGROUND")
        b.tex:SetAllPoints()
        b.label = ui.text(b, 12)
        b.label:SetPoint("LEFT", 22, 0)
        b.box = b:CreateTexture(nil, "ARTWORK")
        b.box:SetPoint("LEFT", 4, 0)
        b:SetScript("OnClick", function(self)
            set(self.item[1])
            refreshPage()
        end)
        f.rows[i] = b
    end
    function f:Refresh()
        local all = list()
        self.offset = max(0, min(self.offset, #all - rows))
        for i, b in ipairs(self.rows) do
            local v = all[i + self.offset]
            b.item = v
            if v then
                b.label:SetText(v[1])
                ns.Metal.Box(b.box, get() == v[1])
                paint(b, v)
                b:Show()
            else
                b:Hide()
            end
        end
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, d)
        self.offset = self.offset - d
        self:Refresh()
    end)
    return add(p, f, x, y)
end

---------------------------------------------------------------------------
-- Strony
---------------------------------------------------------------------------
local function look() ns.ApplyLook() end
local function data() ns.RefreshData() end
local function place() ns.UpdateCollecting() ui.refresh() end

local KIND_LABELS = {
    self = "Ja", group = "Grupa i rajd", other = "Gracze spoza grupy", hostile = "Wrodzy gracze", pet = "Pety i totemy",
    trivial = "Zwykle moby", elite = "Elity", boss = "Bossowie", unknown = "Nierozpoznane",
}
local COLUMNS = {
    { "show", "Pokazuj", "Czy pojawia sie w glownym oknie." },
    { "data", "Zapisuj", "Czy jego dane sa w ogole zbierane." },
    { "time", "Wykres", "Zapisuje przebieg walki sekunda po sekundzie (Shift + klik na pasku). Dla calego rajdu zajmuje sporo pamieci." },
    { "deaths", "Smierci", "Zapisuje smierci razem z ostatnimi ciosami." },
}

local function pageData(p)
    head(p, 12, 10, "Kogo liczyc i pokazywac")
    for c, col in ipairs(COLUMNS) do
        local h = CreateFrame("Frame", nil, p)
        h:SetWidth(66)
        h:SetHeight(16)
        h:EnableMouse(true)
        h:SetPoint("TOPLEFT", 170 + (c - 1) * 78, -34)
        local t = ui.text(h, 12, "CENTER")
        t:SetPoint("CENTER")
        t:SetText(col[2])
        t:SetTextColor(1, 0.30, 0.25)
        h:SetScript("OnEnter", function(self) tip(self, col[2], col[3]) end)
        h:SetScript("OnLeave", noTip)
    end
    for i, kind in ipairs(ns.KINDS) do
        local y = 52 + (i - 1) * 23
        local stripe = p:CreateTexture(nil, "BORDER")
        stripe:SetPoint("TOPLEFT", 10, -y)
        stripe:SetPoint("TOPRIGHT", -12, -y)
        stripe:SetHeight(22)
        stripe:SetTexture(1, 1, 1, i % 2 == 1 and 0.05 or 0.02)
        local t = ui.text(p, 12)
        t:SetPoint("TOPLEFT", 18, -y - 5)
        t:SetText(KIND_LABELS[kind])
        for c, col in ipairs(COLUMNS) do
            -- pety sa liczone przy wlascicielu, wiec nie maja wlasnego przebiegu ani smierci
            if kind ~= "pet" or c <= 2 then
                local b = check(p, 197 + (c - 1) * 78, y + 2, "", function() return db[col[1]][kind] end, function(v)
                    db[col[1]][kind] = v
                    data()
                end, nil, c > 1 and c ~= 2 and function() return db.data[kind] end or nil)
                b:SetWidth(16)
                b.kind, b.column = kind, col[1]
            end
        end
    end
    flag(p, 12, 270, "Dolicz pety i totemy do wlasciciela", "mergePets", function(v) db.show.pet = not v data() end,
        "Wylacz, aby pety mialy osobne paski.")
    flag(p, 12, 291, "Dolicz tarcze do leczenia", "mergeAbsorbs", data, "Wylacz, aby tarcze byly tylko w osobnym trybie Tarcze.")
    note(p, 12, 320, "Moby rozpoznaje sie po celach grupy. Mob, ktorego nikt nie wzial w cel, zostaje jako nierozpoznany. Moby o tej samej nazwie maja jeden pasek.")
end

local ZONES = { { "none", "Poza instancjami" }, { "party", "Lochy" }, { "raid", "Rajdy" }, { "pvp", "Pola bitew i Wintergrasp" }, { "arena", "Areny" } }
local GROUPS = { { "solo", "Solo" }, { "party", "W druzynie" }, { "raid", "W rajdzie" } }

local function pageWhere(p)
    local function on() return db.collect end
    head(p, 12, 10, "Zbieranie danych")
    flag(p, 12, 32, "Zbieraj dane", "collect", place, "Wylaczone wstrzymuje liczenie. To samo robi /brec pauza.")
    flag(p, 12, 53, "Chowaj okno, gdy nie licze", "hideIdle", place)
    head(p, 12, 86, "Miejsca")
    for i, v in ipairs(ZONES) do flag(p, 12, 108 + (i - 1) * 21, v[2], v[1], place, nil, on, db.zones) end
    head(p, COL, 86, "Sklad")
    for i, v in ipairs(GROUPS) do flag(p, COL, 108 + (i - 1) * 21, v[2], v[1], place, nil, on, db.groups) end
end

local function pageDelete(p)
    head(p, 12, 10, "Nowa instancja")
    flag(p, 12, 32, "Czysc dane po wejsciu", "delInstance")
    flag(p, 30, 53, "Tylko gdy to inna instancja", "delInstanceNew", nil,
        "Inna nazwa, inna druzyna, nowa kolejka albo zresetowany loch. Wylacz, aby kazde wejscie liczylo sie jako nowe.", function() return db.delInstance end)
    flag(p, 30, 74, "Najpierw zapytaj", "delInstanceAsk", nil, nil, function() return db.delInstance end)
    head(p, 12, 106, "Nowa druzyna")
    flag(p, 12, 128, "Czysc dane w nowej druzynie", "delGroup", nil, "Nowa druzyna to taka, w ktorej nie znasz co najmniej polowy ludzi z poprzedniej.")
    flag(p, 30, 149, "Najpierw zapytaj", "delGroupAsk", nil, nil, function() return db.delGroup end)
    head(p, 12, 181, "Nowy rajd")
    flag(p, 12, 203, "Czysc dane w nowym rajdzie", "delRaid")
    flag(p, 30, 224, "Najpierw zapytaj", "delRaidAsk", nil, nil, function() return db.delRaid end)
    head(p, COL, 10, "Zapisane walki")
    slider(p, COL, 34, "Ile ostatnich walk", 1, 25, 1, function() return db.maxFights end, function(v) db.maxFights = v ns.TrimHistory() end)
    flag(p, COL, 76, "Zapisuj tylko walki z bossami", "bossOnly", nil, "Pozostale walki trafiaja do Calosci, ale nie na liste.")
    flag(p, COL, 97, "Kasuj wykresy starszych walk", "delTime", function() ns.TrimHistory() end, "Zostaja wykresy trzech ostatnich walk.")
    add(p, button(p, 222, "Wyczysc wszystkie dane", function() ns.ShowAsk() end), COL, 128)
    note(p, 12, 262, "Gdy pytanie czeka na odpowiedz, nowe walki licza sie juz osobno. Wyczysc usuwa tylko to, co bylo przed pytaniem, wiec mozesz odpowiedziec po walce.")
end

local BUTTONS = { { "report", "Raport" }, { "options", "Opcje" }, { "segment", "Wybor walki" }, { "reset", "Czyszczenie" },
    { "prev", "Poprzedni tryb" }, { "next", "Nastepny tryb" }, { "close", "Zamknij" } }

local function pageWindow(p)
    head(p, 12, 10, "Przyciski na belce")
    for i, v in ipairs(BUTTONS) do flag(p, 12, 32 + (i - 1) * 21, v[2], v[1], look, nil, nil, db.buttons, v[1]) end
    head(p, 12, 192, "Glowne okno")
    flag(p, 12, 214, "Pasek z suma", "totalBar", look)
    flag(p, 12, 235, "Suwak przewijania", "scrollbar", look)
    flag(p, 12, 256, "Chowaj okno w walce", "autoHide", function() ns.UpdateShown() end)
    flag(p, 12, 277, "Ikona przy minimapie", "minimap", function() ns.UpdateMinimap() end)
    head(p, COL, 10, "Wszystkie okna")
    slider(p, COL, 34, "Skala glownego okna", 0.5, 1.5, 0.05, function() return db.scale end, function(v) db.scale = v look() end,
        function(v) return floor(v * 100 + 0.5) .. "%" end)
    flag(p, COL, 76, "Zablokuj okna", "locked", look, "Nie da sie ich przesunac ani zmienic rozmiaru.")
    flag(p, COL, 97, "Nie wypuszczaj poza ekran", "clamp", look)
    head(p, COL, 130, "Warstwa")
    choice(p, COL, 152, { { "LOW", "Nisko" }, { "MEDIUM", "Srednio" }, { "HIGH", "Wysoko" } }, function() return db.strata end,
        function(v) db.strata = v look() end, 72)
    add(p, button(p, 222, "Przywroc polozenie i rozmiar", function() ns.ResetPosition() refreshPage() end), COL, 192)
    add(p, button(p, 222, "Pokaz dane testowe", function() ns.Test() end), COL, 217)
    local theme
    theme = button(p, 222, "Motyw: " .. ns.Metal.ThemeName(), function()
        ns.Metal.NextTheme(db)
        theme.label:SetText("Motyw: " .. ns.Metal.ThemeName())
    end)
    add(p, theme, COL, 242)
end

local function pageBars(p)
    head(p, 12, 10, "Podglad")
    local f = CreateFrame("Frame", nil, p)
    f:SetWidth(470)
    f:SetHeight(24)
    f.sb = CreateFrame("StatusBar", nil, f)
    f.sb:SetPoint("LEFT")
    f.sb:SetPoint("RIGHT")
    f.sb:SetMinMaxValues(0, 1)
    f.left, f.right = ui.text(f.sb, 12), ui.text(f.sb, 12, "RIGHT")
    f.left:SetPoint("LEFT", 4, 0)
    f.right:SetPoint("RIGHT", -4, 0)
    function f:Refresh()
        local _, class = UnitClass("player")
        self.sb:SetHeight(db.barHeight)
        self.sb:SetStatusBarTexture(ns.BarPath(db.texture))
        self.sb:SetValue(1)
        ns.PaintBar(self, ns.ClassColor(class))
        local size, face = max(7, min(20, floor(db.barHeight * 0.75))), ns.FontPath(db.font)
        self.left:SetFont(face, size)
        self.right:SetFont(face, size)
        self.left:SetText((db.rank and "1. " or "") .. (UnitName("player") or ""))
        local extra = (db.perSec and ui.short(9321) or "") .. (db.perSec and db.percent and ", " or "") .. (db.percent and "100.0%" or "")
        self.right:SetText(ui.short(1378150) .. (extra ~= "" and " (" .. extra .. ")" or ""))
    end
    add(p, f, 12, 32)
    head(p, 12, 74, "Rozmiar")
    slider(p, 12, 98, "Wysokosc paska", 8, 35, 1, function() return db.barHeight end, function(v) db.barHeight = v look() f:Refresh() end)
    slider(p, 12, 138, "Odstep", 0, 4, 1, function() return db.spacing end, function(v) db.spacing = v look() end)
    head(p, COL, 74, "Napisy")
    flag(p, COL, 96, "Miejsce na liscie", "rank", look)
    flag(p, COL, 117, "Na sekunde", "perSec", look)
    flag(p, COL, 138, "Procent", "percent", look)
    flag(p, COL, 159, "Zamien kolor paska z kolorem tekstu", "swap", look)
    head(p, 12, 192, "Liczby")
    choice(p, 12, 214, { { "full", "1378150" }, { "spaces", "1 378 150" }, { "short", "1.38M" } }, function() return db.numbers end,
        function(v) db.numbers = v look() end, 90)
end

local function pageFace(p)
    head(p, 12, 10, "Tekstura paska")
    picker(p, 12, 32, 14, function() return gather(BARS, "statusbar") end, function() return db.texture end, function(v) db.texture = v look() end,
        function(b, v)
            b.tex:SetTexture(nil)
            b.tex:SetTexture(v[2])
            b.tex:SetVertexColor(0.55, 0.09, 0.07)
        end)
    head(p, 262, 10, "Czcionka")
    picker(p, 262, 32, 14, function() return gather(FONTS, "font") end, function() return db.font end, function(v) db.font = v look() end,
        function(b, v)
            b.tex:SetTexture(1, 1, 1, 0.04)
            b.label:SetFont(v[2], 13)
        end)
    note(p, 12, 340, "Jesli masz dodatek z SharedMedia, jego tekstury i czcionki tez sa na listach. Przewijaj kolkiem.")
end

local CLASSES = { { "DEATHKNIGHT", "Rycerz smierci" }, { "DRUID", "Druid" }, { "HUNTER", "Lowca" }, { "MAGE", "Mag" }, { "PALADIN", "Paladyn" },
    { "PRIEST", "Kaplan" }, { "ROGUE", "Lotrzyk" }, { "SHAMAN", "Szaman" }, { "WARLOCK", "Czarnoksieznik" }, { "WARRIOR", "Wojownik" } }

local function pageColors(p)
    local function base(key) return function() return unpack(ns.defaults.colors[key]) end end
    head(p, 12, 10, "Glowne okno")
    for i, v in ipairs({ { "title", "Belka" }, { "back", "Tlo" }, { "titleText", "Tytul" } }) do color(p, 12, 32 + (i - 1) * 20, v[2], v[1], base(v[1]), look) end
    head(p, 12, 102, "Pozostale okna")
    for i, v in ipairs({ { "title2", "Belka" }, { "back2", "Tlo" }, { "titleText2", "Tytul" } }) do color(p, 12, 124 + (i - 1) * 20, v[2], v[1], base(v[1]), look) end
    head(p, 12, 194, "Paski")
    for i, v in ipairs({ { "barText", "Tekst" }, { "total", "Suma" }, { "target", "Cele" }, { "mob", "Moby i wrogowie" } }) do
        color(p, 12, 216 + (i - 1) * 20, v[2], v[1], base(v[1]), look)
    end
    add(p, button(p, 222, "Przywroc kolory okien i paskow", function()
        for k, v in pairs(ns.defaults.colors) do db.colors[k] = { unpack(v) } end
        look()
        refreshPage()
    end), 12, 306)
    head(p, COL, 10, "Klasy")
    for i, v in ipairs(CLASSES) do
        color(p, COL, 32 + (i - 1) * 20, v[2], "class" .. v[1], function()
            local c = RAID_CLASS_COLORS[v[1]]
            return c.r, c.g, c.b, 1
        end, look)
    end
    color(p, COL, 232, "Pety (domyslnie ciemniejszy kolor wlasciciela)", "pet", function() return 0.5, 0.5, 0.5, 1 end, look)
    add(p, button(p, 222, "Przywroc kolory klas i petow", function()
        for _, v in ipairs(CLASSES) do db.colors["class" .. v[1]] = nil end
        db.colors.pet = nil
        look()
        refreshPage()
    end), COL, 306)
end

local function pageLive(p)
    head(p, 12, 10, "Wykresy na zywo")
    for i, v in ipairs(ns.REALTIME) do
        local b = button(p, 222, v.name, function()
            local w = ns.live[v.key]
            if w and w:IsShown() then w:Hide() else ns.OpenRealtime(v.key) end
            refreshPage()
        end)
        function b:Refresh()
            local w = ns.live[v.key]
            ns.Metal.Lit(self, w and w:IsShown())
        end
        local col, row = (i - 1) % 2, floor((i - 1) / 2)
        add(p, b, col == 0 and 12 or COL, 34 + row * 26 + (i > 4 and 14 or 0))
    end
    note(p, 12, 170, "Okna mozna przesuwac, a otwarte wracaja po zalogowaniu. Ctrl + klik na pasku gracza otwiera wykres tylko dla niego.")
end

local function pageLog(p)
    head(p, 12, 10, "Naprawa combat loga")
    local function on() return db.fix end
    flag(p, 12, 32, "Odblokuj log, gdy sie zatnie", "fix")
    flag(p, 30, 53, "Czysc tez co 10 s w walce", "fixAggressive", nil, nil, on)
    flag(p, 30, 74, "Napisz o tym na czacie", "fixVerbose", nil, nil, on)
    local t = note(p, 12, 106, "")
    tinsert(p.widgets, { Refresh = function() t:SetText("Interwencje w tej sesji: " .. ns.fixCount) end })
    add(p, button(p, 222, "Odblokuj teraz", function() ns.ClearLog() ns.Print("combat log wyczyszczony recznie.") end), 12, 130)
end

local PAGES = {
    { "Co liczyc", pageData }, { "Gdzie liczyc", pageWhere }, { "Kasowanie", pageDelete }, { "Okno", pageWindow }, { "Paski", pageBars },
    { "Czcionka i tekstura", pageFace }, { "Kolory", pageColors }, { "Wykresy na zywo", pageLive }, { "Combat log", pageLog },
}

local function openPage(i)
    local v = PAGES[i]
    if not v.frame then
        local p = CreateFrame("Frame", nil, win)
        p:SetPoint("TOPLEFT", LEFT, -22)
        p:SetPoint("BOTTOMRIGHT", -2, 2)
        p.widgets = {}
        v.frame = p
        v[2](p)
    end
    if page then page:Hide() end
    page = v.frame
    page:Show()
    for n, b in ipairs(win.tabs) do ns.Metal.Lit(b, n == i) end
    refreshPage()
end

function ns.OpenConfig(i)
    db = ns.db
    if not win then
        win = ui.window("BystanderRecConfig")
        ns.config = win
        tinsert(UISpecialFrames, "BystanderRecConfig")
        win:SetFrameStrata("HIGH")
        win:SetWidth(WIDTH)
        win:SetHeight(HEIGHT)
        win:SetPoint("CENTER", 0, 30)
        local function titleTheme()
            win.title:SetText("|cff" .. ns.Metal.Hex() .. "Bystander|r|cff" .. ns.Metal.Hex(true) .. "Rec|r")
        end
        titleTheme()
        ns.Metal.OnTheme(titleTheme)
        ui.icon(win.header, "close", "Zamknij", function() win:Hide() end)
        win.tabs = {}
        for n, v in ipairs(PAGES) do
            local b = button(win, LEFT - 16, v[1], function() openPage(n) end)
            b:SetPoint("TOPLEFT", 8, -30 - (n - 1) * 25)
            win.tabs[n] = b
        end
    elseif win:IsShown() and not i then
        win:Hide()
        return
    end
    win:Show()
    openPage(i or win.last or 1)
end
