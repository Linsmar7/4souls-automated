#!/usr/bin/env python3
"""Roda os cenarios DENTRO do Tabletop Simulator e devolve passou/falhou.

Antes: scripts/build_mod.py, e o jogo ja aberto no menu principal (este comando nao abre nem fecha o jogo).
Usa a linha de comando oficial do TTS 2.0 (tts.exe), que precisa de Settings > Other > AI Assistant Access ligado.

  python tests/run_tts.py                  roda os cenarios
  python tests/run_tts.py --mutacao nv     quebra uma regra na copia e espera que o teste falhe (vida, menu, nv, mao)
  python tests/run_tts.py --trocar-mesa    permite trocar a mesa que estiver aberta (o que nao foi salvo se perde)
  python tests/run_tts.py --manter         deixa o save de teste na pasta Saves no fim

O save de teste tem nome proprio. O save do usuario nunca e lido nem alterado.
O proprio TTS grava os TS_AutoSave* enquanto a mesa de teste esta aberta: a primeira rodada, a partir do menu
principal, copia os que existiam para dist/autosaves_antes. Para devolve-los, feche o jogo e copie de volta.
Para testar outro save compilado (ex.: uma versao antiga), indique o arquivo em SAVE.
Saida: 0 passou, 1 falhou, 2 nao deu para rodar (tudo, ou so o menu ou a foto do fim; os cenarios saem mesmo assim).
"""
import argparse
import json
import os
import shutil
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
# regra quebrada: (trecho do script, trecho novo, cenarios que devem falhar)
MUTACOES = {
    "vida": ('FS4.Notifier.guard("Bonus de vida", FS4.TreasuresExtra.restoreLifeBonus)', "", "no fim do turno"),
    "menu": ("then CardButtons.attachAttackContextMenu(obj) end", "then end", "Saco de Pancadas na mesa do Vermelho"),
    "nv": ("{ 0, 0.28, -1.73 }", "{ 0, 0.28, -1.18 }", "Bum-Bo!"),
    "mao": ("if getObjectFromGUID(EMPTY_VESSEL) or getObjectFromGUID(BUMBO) then FS4.Combat.refreshAttackCounters() end", "", "Cantil Vazio"),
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


def lua(codigo: str):
    """Roda no jogo. O TTS as vezes recusa com not_ready, sem rodar nada, com a mesa funcionando: tenta de novo."""
    for tentativa in range(10):
        try:
            return achar(tts("lua", "run", "--stdin", entrada=codigo), "value")
        except NaoRodou as e:
            if "not_ready" not in str(e) or tentativa == 9:
                raise
        time.sleep(1)


def esperar_mesa(antes: str | None) -> None:
    for _ in range(60):
        s = tts("status")
        if achar(s, "phase") == "ready" and achar(s, "tableId") != antes:
            return
        time.sleep(1)
    raise NaoRodou("a mesa nao ficou pronta em 60 s")


def carregar(mutacao: str | None, trocar: bool) -> Path:
    save = json.loads(Path(os.environ.get("SAVE", OUTPUT_PATH)).read_text(encoding="utf-8"))
    if mutacao:
        velho, novo, _ = MUTACOES[mutacao]
        if velho not in save["LuaScript"]:
            raise NaoRodou(f"o trecho da mutacao '{mutacao}' nao existe mais no codigo")
        save["LuaScript"] = save["LuaScript"].replace(velho, novo, 1)
    save["SaveName"] = "FOUR SOULS - TESTE AUTOMATICO (pode apagar)"

    pasta = detect_tts_saves_dir()
    if not pasta:
        raise NaoRodou("pasta Saves do TTS nao encontrada")

    s = tts("status")
    if achar(s, "phase") == "main_menu":
        copia = HERE.parent / "dist" / "autosaves_antes" / time.strftime("%Y%m%d-%H%M%S")
        copia.mkdir(parents=True)
        for f in pasta.glob("TS_AutoSave*"):
            shutil.copy2(f, copia)
        tts("session", "start", "--mode", "singleplayer")
        esperar_mesa(None)
        s = tts("status")
    elif not trocar:
        raise NaoRodou("ja existe uma mesa aberta. Volte ao menu principal, ou use --trocar-mesa se puder perde-la.")

    destino = pasta / NOME
    destino.write_text(json.dumps(save, ensure_ascii=False), encoding="utf-8")
    tts("saves", "load", NOME, espera=60)
    esperar_mesa(achar(s, "tableId"))
    time.sleep(10)  # scripts dos objetos e HUD
    return destino


def abrir_menu(guid: str) -> tuple[dict, dict | None]:
    """Clique direito na carta. Devolve a leitura do menu e o botao de atacar, se existir."""
    for tentativa in range(3):
        try:
            tts("menu", "object", "--guid", guid)
            break
        except NaoRodou as e:
            if "ui_blocked" not in str(e) or tentativa == 2:
                raise
        # O TTS recusa o menu com uma janela na frente: a Games, ou o chat com o mouse parado em cima
        if tentativa == 1:
            leitura = tts("menu", "inspect", "--actionable-only", "--query", "Chat")
            chat = next((c for c in achar(leitura, "controls") or [] if c["label"] == "Chat"), None)
            if chat:
                clicar(leitura, chat)
                time.sleep(1)
        tts("menu", "dismiss")
        time.sleep(1)
    time.sleep(1)
    # "Lock" existe no menu de toda carta: prova que o menu abriu, mesmo sem a opcao do mod
    if not botao(tts("menu", "inspect", "--query", "Lock"), "Lock"):
        raise NaoRodou("o menu do clique direito nao abriu")
    leitura = tts("menu", "inspect", "--query", "Atacar este item")
    return leitura, botao(leitura, "Atacar este item")


def clicar(leitura: dict, controle: dict) -> None:
    tts("menu", "act", controle["id"], "activate", "--snapshot", achar(leitura, "snapshot"), "--revision", controle["revision"])


def botao(leitura: dict, texto: str) -> dict | None:
    return next((c for c in achar(leitura, "controls") or []
                 if c["kind"] == "Button" and texto in c["label"] and c["onScreen"]), None)


def foto(nome: str, *visao: str) -> None:
    if visao:
        tts("camera", "view", *visao)
        time.sleep(1.5)
    FOTOS.mkdir(parents=True, exist_ok=True)
    tts("camera", "capture", str(FOTOS / nome), "--format", "png", "--overwrite")
    print(f"      foto: {FOTOS / nome}")


def menu_saco(linhas: list[str]) -> None:
    """O menu do clique direito de verdade, aberto e clicado pelo proprio jogo."""
    tts("camera", "view", "--guid", SACO, "--distance", "14", "--pitch", "75")
    leitura, opcao = abrir_menu(SACO)
    linhas.append(("ok    " if opcao else "FALHA ") + 'Saco de Pancadas: "Atacar este item" aparece no clique direito')
    try:
        foto("menu_saco.png")
    except (NaoRodou, OSError, subprocess.SubprocessError) as e:
        print("      sem foto do menu:", e)
    if not opcao:
        tts("menu", "dismiss")
        return
    clicar(leitura, opcao)
    time.sleep(1)
    luta = lua("return tostring(FS4.Combat.isActive() and FS4.Combat.getCurrent().itemGuid)")
    linhas.append(("ok    " if luta == SACO else "FALHA ") + "Saco de Pancadas: clicar na opcao comeca a luta contra ele")
    lua('FS4.Combat.endCombat("teste", true) return 1')


def rodar(filtro: str | None) -> tuple[int, int]:
    """Devolve (falhas, partes que nao rodaram)."""
    lua(f"TESTE_SO = {json.dumps(filtro) if filtro else 'nil'}\n" + (HERE / "cenarios_tts.lua").read_text(encoding="utf-8"))
    # Cada cenario tem 90 s para acabar (cenarios_tts.lua): so desiste se a contagem parar de crescer
    prontos, desde = -1, time.monotonic()
    while True:
        fim, agora = lua('return (TESTE_AUTO.fim and "sim" or "nao") .. " " .. #TESTE_AUTO.linhas').split()
        if fim == "sim":
            break
        if int(agora) != prontos:
            prontos, desde = int(agora), time.monotonic()
        elif time.monotonic() - desde > 240:
            raise NaoRodou(f"os cenarios pararam depois do {prontos}o")
        time.sleep(1)
    # Mostra ja o que os cenarios deram: as partes de baixo (menu e fotos) podem falhar sem levar isto junto
    linhas = json.loads(lua("return JSON.encode(TESTE_AUTO.linhas)"))
    for linha in linhas:
        print(linha, flush=True)
    nao_rodou = []

    def parte(nome: str, funcao) -> None:
        novas = []
        try:
            funcao(novas)
        except (NaoRodou, OSError, subprocess.SubprocessError) as e:
            nao_rodou.append(nome)
            novas.append(f"NAO RODOU {nome}: {e}")
        for linha in novas:
            print(linha, flush=True)
        linhas.extend(x for x in novas if not x.startswith("NAO RODOU"))

    if not filtro or filtro in "Saco de Pancadas na mesa do Vermelho":
        parte("menu do Saco de Pancadas", menu_saco)
    if not filtro or filtro in "Bum-Bo!":
        parte("foto do Bum-Bo!", lambda _: foto("bumbo_nv.png", "--guid", BUMBO, "--distance", "8", "--pitch", "85"))

    falhas = sum(not linha.startswith("ok") for linha in linhas)
    print(f"{len(linhas) - falhas} ok, {falhas} falhas (dentro do TTS)")
    if nao_rodou:
        print("Partes que nao rodaram:", ", ".join(nao_rodou))
    return falhas, len(nao_rodou)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--mutacao", choices=sorted(MUTACOES))
    ap.add_argument("--trocar-mesa", action="store_true")
    ap.add_argument("--manter", action="store_true")
    a = ap.parse_args()
    destino = None
    try:
        destino = carregar(a.mutacao, a.trocar_mesa)
        falhas, faltou = rodar(MUTACOES[a.mutacao][2] if a.mutacao else None)
    except NaoRodou as e:
        print("NAO RODOU:", e)
        return 2
    finally:
        if destino and not a.manter:
            destino.unlink(missing_ok=True)
    if a.mutacao:
        print("mutacao percebida" if falhas else "A MUTACAO ESCAPOU")
        return 0 if falhas else 1
    return 1 if falhas else 2 if faltou else 0


if __name__ == "__main__":
    sys.exit(main())
