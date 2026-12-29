#!/usr/bin/env python3
"""Roda os testes do mod numa mesa simulada (sem abrir o Tabletop Simulator).

Uso: python tests/run.py [test_bugs.lua] [test_draft.lua] [test_parte1.lua] [test_amigo.lua] [sweep_cards.lua]
Rode scripts/build_mod.py antes: o script da espadinha (Ataque) vem do save em dist/.
Precisa de uma DLL do Lua 5.1/LuaJIT: usa a do OBS Studio ou a indicada em LUA_DLL.
"""
import ctypes
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DLL = os.environ.get("LUA_DLL", r"C:\Program Files\obs-studio\bin\64bit\lua51.dll")


def main() -> int:
    os.chdir(HERE)
    lua = ctypes.CDLL(DLL)
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.lua_tolstring.restype = ctypes.c_char_p
    state = ctypes.c_void_p(lua.luaL_newstate())
    lua.luaL_openlibs(state)

    # Global ATAQUE_SRC = script compilado do contador de Ataque
    save = json.loads((HERE.parent / "dist" / "TS_Save_FourSouls_Automated.json").read_text(encoding="utf-8"))
    src = next(o["LuaScript"] for o in save["ObjectStates"] if o.get("Nickname") == "Ataque")
    lua.lua_pushstring(state, src.encode())
    lua.lua_setfield(state, -10002, b"ATAQUE_SRC")

    def run(name: str, *args: str) -> bool:
        err = lua.luaL_loadfile(state, name.encode())
        if not err:
            for arg in args:
                lua.lua_pushstring(state, arg.encode())
            err = lua.lua_pcall(state, len(args), 0, 0)
        if err:
            print("ERRO:", (lua.lua_tolstring(state, -1, None) or b"").decode("utf-8", "replace"))
        return not err

    if not run("mock_tts.lua", "../src/lua"):
        return 1
    results = [run(t) for t in (sys.argv[1:] or ["test_bugs.lua", "test_draft.lua", "test_parte1.lua", "test_amigo.lua", "sweep_cards.lua"])]
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
