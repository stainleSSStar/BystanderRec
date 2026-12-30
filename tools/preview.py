"""Rysuje okna bez gry: uruchamia dodatek na atrapie z tests/ i zapisuje docs/*.png.

    pip install lupa pillow numpy
    python tools/preview.py
"""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "tests"), str(ROOT / "tools")]
from draw import RECT, join, strip  # noqa: E402
from run import start  # noqa: E402

lua = start()
lua.execute("setmetatable(_G, nil)")
lua.execute("""
-- Atrapa nie liczy rozmiaru z kotwic ani nie rusza suwakiem, a wykres i obrazek tego potrzebuja.
local rect = (function() %s end)()
local M = getmetatable(UIParent).__index
function M:GetWidth() if self.w > 0 then return self.w end local l, _, r = rect(self) return r - l end
function M:GetHeight() if self.h > 0 then return self.h end local _, b, _, t = rect(self) return t - b end
rawset(_G, "PLACE", function()
    for _, s in ipairs(FRAMES) do
        local t = s.kind == "Slider" and s:GetThumbTexture()
        if t and s.low then
            local tall = s.w == 7
            local part = ((s.val or s.low) - s.low) / math.max(1e-9, s.top - s.low)
            t.shown = true
            t:ClearAllPoints()
            if tall then t:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -part * (s:GetHeight() - t.h)) else t:SetPoint("LEFT", s, "LEFT", part * (s:GetWidth() - t.w), 0) end
        end
    end
end)
""" % RECT)
lua.execute('UNITS.player={"P1","Lodowa","DEATHKNIGHT"} fire("ADDON_LOADED","BystanderRec") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD") step(1) SlashCmdList.BYSTANDERREC("test") step(1)')


def shot(code, frame):
    lua.execute(code + " step(0.3) PLACE()")
    return strip(lua, [frame])


if __name__ == "__main__":
    pages = [shot(f"NS.OpenConfig({i})", "NS.config") for i in range(1, 10)]
    join(pages, 3).save(ROOT / "docs" / "opcje.png", optimize=True)
    lua.execute("NS.config:Hide() NS.ShowAsk('Nowa druzyna: Utgarde Keep') for _, c in ipairs(UIParent.kids) do if c == NS.win then c.shown = true end end")
    lua.execute("NS.ApplyLook() NS.OpenGraph(NS.char.history[1], next(NS.char.history[1].players), 'damage')")
    join([shot("", f) for f in ("NS.win", "NS.graphWin", "NS.askWin")], 3).save(ROOT / "docs" / "podglad.png", optimize=True)
