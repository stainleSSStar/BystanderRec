"""Uruchamia testy dodatku w Lua 5.1 na atrapie API WoW 3.3.5a.

    pip install lupa
    python tests/run.py
"""
from pathlib import Path

from lupa.lua51 import LuaRuntime

TESTS = Path(__file__).resolve().parent
ADDON = TESTS.parent / "BystanderRec"
ALLOWED = """BystanderRecDB BystanderRecCharDB SLASH_BYSTANDERREC1 SLASH_BYSTANDERREC2 BystanderRecFrame
BystanderRecMenu BystanderRecDetail BystanderRecReport BystanderRecMinimapButton
BystanderRecAsk BystanderRecConfig BystanderRecGraph optbox NS""".split()


def start():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute((TESTS / "mock.lua").read_text())
    # Kazda niespodziewana zmienna globalna (wyciek albo literowka) konczy test bledem.
    lua.execute("""
    function guard(names)
        local allow = {}
        for n in names:gmatch("%S+") do allow[n] = true end
        setmetatable(_G, {
            __newindex = function(t, k, v) if not allow[k] then error("wyciek globalnej " .. k, 2) end rawset(t, k, v) end,
            __index = function(_, k) if not allow[k] then error("nieznana globalna " .. tostring(k), 2) end end,
        })
    end""")
    load = lua.eval('function(src, name, ns) local f = assert(loadstring(src, "@" .. name)) NS = ns f("BystanderRec", ns) end')
    lua.globals().guard(" ".join(ALLOWED))
    ns = lua.table()
    for line in (ADDON / "BystanderRec.toc").read_text().splitlines():
        if line.endswith(".lua"):
            load((ADDON / line).read_text(), line, ns)
    return lua


if __name__ == "__main__": start().execute((TESTS / "test.lua").read_text())
