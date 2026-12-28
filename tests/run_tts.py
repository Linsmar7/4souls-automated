#!/usr/bin/env python3
"""Roda os cenarios da parte 1 DENTRO do Tabletop Simulator e devolve passou/falhou.

Antes: scripts/build_mod.py, e o jogo ja aberto no menu principal (este comando nao abre nem fecha o jogo).
Usa a linha de comando oficial do TTS 2.0 (tts.exe), que precisa de Settings > Other > AI Assistant Access ligado.

  python tests/run_tts.py                  roda os cenarios
  python tests/run_tts.py --mutacao nv     quebra uma regra na copia e espera que o teste falhe (vida, menu, nv, mao)
  python tests/run_tts.py --trocar-mesa    permite trocar a mesa que estiver aberta (o que nao foi salvo se perde)
  python tests/run_tts.py --manter         deixa o save de teste na pasta Saves no fim

O save de teste tem nome proprio. O save do usuario nunca e lido nem alterado.
Saida: 0 passou, 1 falhou, 2 nao deu para rodar.
"""
import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "scripts"))
from build_mod import OUTPUT_PATH, detect_tts_saves_dir  # noqa: E402

NOME = "TS_Save_FourSouls_TESTE_AUTO.json"
FOTOS = HERE.parent / "dist" / "fotos_tts"
SACO, BUMBO = "120f83", "c35204"
MUTACOES = {
    "vida": ('FS4.Notifier.guard("Bonus de vida", FS4.TreasuresExtra.restoreLifeBonus)', ""),
    "menu": ("then CardButtons.attachAttackContextMenu(obj) end", "then end"),
    "nv": ("{ 0, 0.28, -1.73 }", "{ 0, 0.28, -1.18 }"),
    "mao": ("if getObjectFromGUID(EMPTY_VESSEL) or getObjectFromGUID(BUMBO) then FS4.Combat.refreshAttackCounters() end", ""),
}


class NaoRodou(Exception):
    pass


def tts(*args: str, entrada: str | None = None, espera: int = 30) -> dict:
    exe = Path(os.environ.get("TTS_CLI", Path.home() / ".tts" / "tts.exe"))
    if not exe.exists():
        raise NaoRodou(f"linha de comando do TTS nao encontrada em {exe}. Abra o TTS 2.0 uma vez ou indique TTS_CLI.")
    r = subprocess.run([str(exe), "--json", "--timeout", str(espera), *args], input=entrada, capture_output=True,
                       text=True, encoding="utf-8", timeout=espera + 30)
    try:
        saida = json.loads(r.stdout or r.stderr)
    except json.JSONDecodeError:
        saida = {"texto": (r.stdout + r.stderr).strip()}
    if r.returncode != 0:
        raise NaoRodou(f"tts {' '.join(args[:2])}: {json.dumps(saida, ensure_ascii=False)[:600]}")
    return saida


def achar(dado, chave):
    """Primeiro valor com esta chave, em qualquer nivel da resposta."""
    if isinstance(dado, dict):
        if chave in dado:
            return dado[chave]
        dado = list(dado.values())
    if isinstance(dado, list):
        for v in dado:
            x = achar(v, chave)
            if x is not None:
                return x
    return None


def lua(codigo: str) -> str:
    return json.dumps(tts("lua", "run", "--stdin", entrada=codigo), ensure_ascii=False)


def esperar_mesa(antes: str | None) -> None:
    for _ in range(12):
        s = tts("status")
        if achar(s, "phase") == "ready" and achar(s, "tableId") != antes:
            return
        time.sleep(5)
    raise NaoRodou("a mesa nao ficou pronta em 60 s")


def carregar(mutacao: str | None, trocar: bool) -> Path:
    save = json.loads(OUTPUT_PATH.read_text(encoding="utf-8"))
    if mutacao:
        velho, novo = MUTACOES[mutacao]
        if velho not in save["LuaScript"]:
            raise NaoRodou(f"o trecho da mutacao '{mutacao}' nao existe mais no codigo")
        save["LuaScript"] = save["LuaScript"].replace(velho, novo, 1)
    save["SaveName"] = "FOUR SOULS - TESTE AUTOMATICO (pode apagar)"

    s = tts("status")
    if achar(s, "phase") == "main_menu":
        tts("session", "start", "--mode", "singleplayer")
        esperar_mesa(None)
        s = tts("status")
    elif not trocar:
        raise NaoRodou("ja existe uma mesa aberta. Volte ao menu principal, ou use --trocar-mesa se puder perde-la.")

    pasta = detect_tts_saves_dir()
    if not pasta:
        raise NaoRodou("pasta Saves do TTS nao encontrada")
    destino = pasta / NOME
    destino.write_text(json.dumps(save, ensure_ascii=False), encoding="utf-8")
    tts("saves", "load", NOME, espera=60)
    esperar_mesa(achar(s, "tableId"))
    time.sleep(10)  # scripts dos objetos e HUD
    return destino


def controles(resposta) -> list[dict]:
    achados = []
    if isinstance(resposta, dict):
        if "Atacar este item" in " ".join(str(v) for v in resposta.values() if isinstance(v, str)):
            achados.append(resposta)
        resposta = list(resposta.values())
    if isinstance(resposta, list):
        for v in resposta:
            achados += controles(v)
    return achados


def foto(nome: str, *visao: str) -> None:
    if visao:
        tts("camera", "view", *visao)
        time.sleep(1.5)
    FOTOS.mkdir(parents=True, exist_ok=True)
    tts("camera", "capture", str(FOTOS / nome), "--format", "png", "--overwrite")
    print(f"      foto: {FOTOS / nome}")


def rodar() -> int:
    lua((HERE / "cenarios_tts.lua").read_text(encoding="utf-8"))
    for _ in range(200):
        if "FIM=sim" in lua('return "FIM=" .. (TESTE_AUTO.fim and "sim" or "nao")'):
            break
        time.sleep(3)
    else:
        raise NaoRodou("os cenarios nao terminaram em 10 min")
    texto = achar(tts("lua", "run", "--stdin", entrada="return JSON.encode(TESTE_AUTO.linhas)"), "result")
    while isinstance(texto, dict):
        texto = next((v for v in texto.values() if isinstance(v, (str, dict))), "")
    linhas = json.loads(texto)

    # O menu do clique direito de verdade, aberto pelo proprio jogo
    foto("bumbo_nv.png", "--guid", BUMBO, "--distance", "8", "--pitch", "85")
    tts("camera", "view", "--guid", SACO, "--distance", "14", "--pitch", "75")
    tts("menu", "object", "--guid", SACO)
    time.sleep(1)
    achados = controles(tts("menu", "inspect", "--query", "Atacar este item"))
    foto("menu_saco.png")
    linhas.append(("ok    " if achados else "FALHA ") + 'Saco de Pancadas: "Atacar este item" aparece no clique direito')
    tts("menu", "dismiss")

    for linha in linhas:
        print(linha)
    falhas = sum(not linha.startswith("ok") for linha in linhas)
    print(f"{len(linhas) - falhas} ok, {falhas} falhas (dentro do TTS)")
    return falhas


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--mutacao", choices=sorted(MUTACOES))
    ap.add_argument("--trocar-mesa", action="store_true")
    ap.add_argument("--manter", action="store_true")
    a = ap.parse_args()
    destino = None
    try:
        destino = carregar(a.mutacao, a.trocar_mesa)
        falhas = rodar()
    except NaoRodou as e:
        print("NAO RODOU:", e)
        return 2
    finally:
        if destino and not a.manter:
            destino.unlink(missing_ok=True)
    if a.mutacao:
        print("mutacao percebida" if falhas else "A MUTACAO ESCAPOU")
        return 0 if falhas else 1
    return 1 if falhas else 0


if __name__ == "__main__":
    sys.exit(main())
