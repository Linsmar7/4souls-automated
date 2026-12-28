#!/usr/bin/env python3
"""Roda testes na mesa simulada que carrega o save compilado e os scripts REAIS dos contadores.

Uso (depois de scripts/build_mod.py):
  python tests/run_real.py                                  roda test_real.lua
  python tests/run_real.py bots.lua 1 20                    partidas de bots, sementes 1 a 20
  python tests/run_real.py cenarios_tts.lua 1.2             ensaio dos cenarios do TTS; cada carta leva 1,2 s para chegar (e parte do nome, para rodar um so)
  python tests/run_real.py --moonsharp                      o mesmo teste no Lua do proprio TTS
  python tests/run_real.py --moonsharp --mock test_parte1.lua   um teste antigo no Lua do TTS

--moonsharp usa o MoonSharp.Interpreter.dll da pasta do jogo (o jogo nao precisa estar aberto) e o
PowerShell 7. Se o jogo estiver em outra pasta, indique em TTS_DIR.
Para testar outro save compilado (ex.: o do TestLab), indique o arquivo em SAVE.
"""
import ctypes
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SAVE = Path(os.environ.get("SAVE", HERE.parent / "dist" / "TS_Save_FourSouls_Automated.json"))
DLL = os.environ.get("LUA_DLL", r"C:\Program Files\obs-studio\bin\64bit\lua51.dll")
CAMPOS = ("GUID", "Name", "Nickname", "Description", "GMNotes", "Tags", "Transform", "Locked", "LuaScript",
          "LuaScriptState", "ContainedObjects", "FogColor")


# O Lua do TTS da erro onde o LuaJIT aceita calado: faz o LuaJIT reclamar tambem
ESTRITO = """
local remove = table.remove
table.remove = function(t, p)
    if p == nil then return remove(t) end
    if (p < 1 or p > #t) and not (p == 0 and #t == 0) then error("bad argument #1 to 'remove' (position out of bounds)", 2) end
    return remove(t, p)
end
"""

ENSAIO = """
local M = MESA.nova({ suave = tonumber(ARGS[1]) })
local f
if setfenv then f = setfenv(assert(loadstring(CENARIOS, "=cenarios_tts.lua")), M.G) else f = assert(load(CENARIOS, "=cenarios_tts.lua", "t", M.G)) end
M.passar(3) M.G.TESTE_SO = ARGS[2] f()
for _ = 1, 2500 do if M.G.TESTE_AUTO.fim then break end M.passar(1) end
for _, l in ipairs(M.G.TESTE_AUTO.linhas) do print(l) end
for _, e in ipairs(M.erros) do print("ERRO DE SCRIPT " .. e) end
if not M.G.TESTE_AUTO.fim or M.G.TESTE_AUTO.falhas > 0 or #M.erros > 0 then error("cenarios do TTS falharam no ensaio", 0) end
"""


def tts_dir() -> Path:
    if os.environ.get("TTS_DIR"):
        return Path(os.environ["TTS_DIR"])
    vdf = Path(r"C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf")
    roots = [r"C:\Program Files (x86)\Steam"]
    if vdf.exists():
        roots += [p.replace("\\\\", "\\") for p in re.findall(r'"path"\s+"([^"]+)"', vdf.read_text(encoding="utf-8"))]
    for root in roots:
        d = Path(root) / "steamapps" / "common" / "Tabletop Simulator"
        if d.exists():
            return d
    raise SystemExit("Tabletop Simulator nao encontrado. Indique a pasta em TTS_DIR.")


def lua(v) -> str:
    """Valor JSON -> literal Lua."""
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "nil"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        v = v.replace("\\", "\\\\").replace('"', '\\"').replace("\r", "\\r").replace("\n", "\\n")
        return '"' + v.replace("\0", "\\0") + '"'
    if isinstance(v, list):
        return "{" + ",".join(lua(x) for x in v) + "}"
    return "{" + ",".join(f"[{lua(k)}]={lua(x)}" for k, x in v.items()) + "}"


def enxugar(obj: dict) -> dict:
    out = {k: obj[k] for k in CAMPOS if k in obj}
    if "ContainedObjects" in out:
        out["ContainedObjects"] = [enxugar(c) for c in out["ContainedObjects"]]
    return out


def dados_lua(save: dict) -> str:
    # Cada objeto em sua propria funcao: o Lua limita as constantes por funcao
    partes = [f"DADOS={{ObjectStates={{}},LuaScript={lua(save['LuaScript'])},LuaScriptState={lua(save.get('LuaScriptState', ''))}}}"]
    for o in save["ObjectStates"]:
        partes.append(f"table.insert(DADOS.ObjectStates,(function() return {lua(enxugar(o))} end)())")
    return "\n".join(partes)


def roda_luajit(chunks: list[tuple[str, str]]) -> bool:
    dll = ctypes.CDLL(DLL)
    dll.luaL_newstate.restype = ctypes.c_void_p
    dll.lua_tolstring.restype = ctypes.c_char_p
    state = ctypes.c_void_p(dll.luaL_newstate())
    dll.luaL_openlibs(state)
    for nome, src in chunks:
        raw = src.encode("utf-8")
        err = dll.luaL_loadbuffer(state, raw, len(raw), ("=" + nome).encode()) or dll.lua_pcall(state, 0, 0, 0)
        if err:
            sys.stdout.flush()
            print("ERRO:", (dll.lua_tolstring(state, -1, None) or b"").decode("utf-8", "replace"))
            return False
    return True


def roda_moonsharp(chunks: list[tuple[str, str]]) -> bool:
    dll = tts_dir() / "Tabletop Simulator_Data" / "Managed" / "MoonSharp.Interpreter.dll"
    with tempfile.TemporaryDirectory() as tmp:
        for i, (nome, src) in enumerate(chunks):
            (Path(tmp) / f"{i:03d}_{nome}").write_text(src, encoding="utf-8", newline="\n")
        return subprocess.run(["pwsh", "-NoProfile", "-File", str(HERE / "moonsharp.ps1"), str(dll), tmp]).returncode == 0


def main() -> int:
    args = sys.argv[1:]
    moon, mock = "--moonsharp" in args, "--mock" in args
    args = [a for a in args if not a.startswith("--")]
    nome = args[0] if args else "test_real.lua"
    ler = lambda p: Path(p).read_text(encoding="utf-8")
    save = json.loads(ler(SAVE))

    chunks = []
    if mock:
        # Os testes antigos usam loadfile e funcoes do Lua 5.1: entrega os modulos como texto
        ataque = next(o["LuaScript"] for o in save["ObjectStates"] if o.get("Nickname") == "Ataque")
        modulos = {f"../src/lua/{p.name}": ler(p) for p in sorted((HERE.parent / "src" / "lua").glob("*.lua"))}
        chunks.append(("fontes.lua", f"ATAQUE_SRC={lua(ataque)}\nFONTES={lua(modulos)}"))
        chunks.append(("compat.lua", 'loadfile=function(p) return load(FONTES[p],"="..p) end\n'
                       'if not setfenv then loadstring=function(s) return {src=s} end\n'
                       'setfenv=function(t,env) return assert(load(t.src,"=espadinha","t",env)) end end'))
        chunks.append(("mock_tts.lua", ler(HERE / "mock_tts.lua").replace("SRC=...", 'SRC="../src/lua"', 1)))
    else:
        chunks.append(("dados.lua", dados_lua(save)))
        chunks.append(("mesa_real.lua", ler(HERE / "mesa_real.lua")))
    chunks.append(("args.lua", f"ARGS={lua(args[1:])}"))
    if nome == "cenarios_tts.lua":
        # Ensaio do teste que roda dentro do TTS: o mesmo arquivo, no Global da mesa simulada
        chunks.append((nome, f"CENARIOS={lua(ler(HERE / nome))}\n" + ENSAIO))
        nome = None
    if nome and nome.startswith(("test_monstros8d", "test_salas8e")):
        chunks.append(("apoio_monstros.lua", ler(HERE / "apoio_monstros.lua")))
    if nome:
        chunks.append((nome, ler(HERE / nome)))
    if not moon:
        chunks.insert(0, ("estrito.lua", ESTRITO))
    return 0 if (roda_moonsharp if moon else roda_luajit)(chunks) else 1


if __name__ == "__main__":
    sys.exit(main())
