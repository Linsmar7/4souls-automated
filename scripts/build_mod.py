#!/usr/bin/env python3
"""
Compila os modulos Lua + patches + XmlUI em cima do mod base PT-BR (3832076756.json),
gerando um save pronto para carregar e testar no Tabletop Simulator.

Uso:
  python scripts/build_mod.py
  python scripts/build_mod.py --copy-to-tts
  python scripts/build_mod.py --tts-saves "C:\\Users\\...\\Tabletop Simulator\\Saves"
"""

import argparse
import glob
import json
import os
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE_MOD_PATH = ROOT / "reference" / "3832076756.json"
SRC_LUA_DIR = ROOT / "src" / "lua"
SRC_XML_PATH = ROOT / "src" / "xml" / "global_ui.xml"
PATCH_MOEDAS_PATH = ROOT / "src" / "patches" / "moedas_instant.lua"
PATCH_VIDA_PLAYER_PATH = ROOT / "src" / "patches" / "vida_player_combat.lua"
PATCH_VIDA_MONSTRO_PATH = ROOT / "src" / "patches" / "vida_monstro_heal.lua"
CARDS_DB_JSON_PATH = ROOT / "src" / "data" / "cards_db.json"
DIST_DIR = ROOT / "dist"
OUTPUT_FILENAME = "TS_Save_FourSouls_Automated.json"
OUTPUT_PATH = DIST_DIR / OUTPUT_FILENAME


def validate_xml(xml_text: str) -> None:
    wrapped = f"<Root>\n{xml_text}\n</Root>"
    try:
        ET.fromstring(wrapped)
    except ET.ParseError as exc:
        raise RuntimeError(f"XML UI invalido em {SRC_XML_PATH}: {exc}") from exc


def patch_moedas_script(lua_src: str, template_code: str) -> str:
    """Substitui o contador de Moedas pela versao instantanea preservando o PLAYER_COLOR."""
    import re
    m = re.search(r'PLAYER_COLOR\s*=\s*"([^"]+)"', lua_src)
    if not m:
        raise RuntimeError("Nao foi possivel extrair PLAYER_COLOR do contador de Moedas.")
    player_color = m.group(1)
    return template_code.replace("__PLAYER_COLOR__", player_color).strip() + "\n"


def patch_rolagem_monstro_script(lua_src: str) -> str:
    """Faz a Rolagem do Monstro exibir o nome do jogador e enviar a rolagem para a Pilha."""
    normalized = lua_src.replace("\r\n", "\n")
    old_block = (
        "    --Player name\n"
        "    if setting.print.player == true then\n"
        "        s = Player[color].steam_name\n"
        "        if setting.print.individual==true or setting.print.total==true then\n"
        '            s = s .. "    " .. string.char(9679) .. "    "\n'
        "        end\n"
        "    end"
    )
    new_block = (
        "    --Player name (FS4: mantem o rotulo e inclui quem rolou)\n"
        "    local quemRolou = (Player[color] and Player[color].steam_name ~= '' and Player[color].steam_name) or tostring(color)\n"
        '    s = "Rolagem do Monstro (" .. quemRolou .. ")"\n'
        "    if setting.print.individual==true or setting.print.total==true then\n"
        '        s = s .. "    " .. string.char(9679) .. "    "\n'
        "    end"
    )
    if old_block not in normalized:
        raise RuntimeError("Nao foi possivel localizar bloco de nome do jogador em Rolagem do Monstro.")
    normalized = normalized.replace(old_block, new_block, 1)

    old_bcast = "    broadcastToAll(s, resultColor)"
    new_bcast = (
        "    broadcastToAll(s, resultColor)\n"
        '    pcall(function() Global.call("FS4_onDiceRolled", { color = color, values = valueTable, source = "MONSTRO", rollerGuid = self.getGUID() }) end)'
    )
    if old_bcast not in normalized:
        raise RuntimeError("Nao foi possivel localizar broadcastToAll em Rolagem do Monstro.")
    return normalized.replace(old_bcast, new_bcast, 1)


def patch_lancador_jogador_script(lua_src: str) -> str:
    """Conecta os 6 Lancadores de Dados dos jogadores a Pilha (Stack)."""
    normalized = lua_src.replace("\r\n", "\n")
    old_bcast = "    broadcastToAll(s, stringColor)"
    new_bcast = (
        "    broadcastToAll(s, stringColor)\n"
        '    pcall(function() Global.call("FS4_onDiceRolled", { color = color, values = valueTable, source = "JOGADOR", rollerGuid = self.getGUID() }) end)'
    )
    if old_bcast not in normalized:
        raise RuntimeError("Nao foi possivel localizar broadcastToAll no Lancador de Dados.")
    return normalized.replace(old_bcast, new_bcast, 1)


def patch_vida_monstro_script(lua_src: str, patch_code: str) -> str:
    normalized = lua_src.replace("\r\n", "\n")
    return normalized.rstrip() + "\n\n" + patch_code.strip() + "\n"


def make_board_button_anchor(guid: str, nickname: str, x: float, y: float, z: float) -> dict:
    """Cria uma ancora ScriptingTrigger invisivel e travada para botoes 3D na mesa."""
    return {
        "GUID": guid,
        "Name": "ScriptingTrigger",
        "Transform": {
            "posX": x,
            "posY": y,
            "posZ": z,
            "rotX": 0.0,
            "rotY": 180.0,
            "rotZ": 0.0,
            "scaleX": 1.0,
            "scaleY": 0.5,
            "scaleZ": 1.0,
        },
        "Nickname": nickname,
        "Description": "",
        "GMNotes": "FS4_BOARD_ANCHOR",
        "AltLookAngle": {"x": 0.0, "y": 0.0, "z": 0.0},
        "ColorDiffuse": {"r": 1.0, "g": 1.0, "b": 1.0, "a": 0.0},
        "LayoutGroupSortIndex": 0,
        "Value": 0,
        "Locked": True,
        "Grid": False,
        "Snap": False,
        "IgnoreFoW": False,
        "MeasureMovement": False,
        "DragSelectable": False,
        "Autoraise": False,
        "Sticky": False,
        "Tooltip": False,
        "GridProjection": False,
        "HideWhenFaceDown": False,
        "Hands": False,
        "LuaScript": "",
        "LuaScriptState": "",
        "XmlUI": "",
    }


BOARD_ANCHOR_SPECS = [
    ("f40001", "FS4 Botao Topo Tesouros", -34.49, 1.56,  3.10),
    ("f40002", "FS4 Botao Loja Slot 1",   -27.71, 1.56,  3.10),
    ("f40003", "FS4 Botao Loja Slot 2",   -24.32, 1.56,  3.10),
    ("f40004", "FS4 Botao Loja Slot 3",   -20.92, 1.56,  3.10),
    ("f40005", "FS4 Botao Loja Slot 4",   -17.54, 1.56,  3.10),
    ("f40006", "FS4 Botao Loja Slot 5",   -14.15, 1.56,  3.10),
    ("f40007", "FS4 Botao Preco Loja",    -10.77, 1.56,  3.10),
    ("f40008", "FS4 Botao Puxar Loot",     -1.67, 1.52, -2.95),
    ("f40009", "FS4 Botao Jogar Loot",      1.71, 1.52, -2.95),
    ("f40010", "FS4 Botao Nova Sala",       6.00, 1.52, -2.95),
    ("f40011", "FS4 Botao Novo Monstro",   31.30, 1.48,  3.15),
    ("f40012", "FS4 Botao Controle Turno",  1.71, 1.52,  3.10),
    ("f40013", "FS4 Botao Atacar Monstro 1", 27.91, 1.48, -2.95),
    ("f40014", "FS4 Botao Atacar Monstro 2", 24.53, 1.48, -2.95),
    ("f40015", "FS4 Botao Atacar Monstro 3", 21.14, 1.48, -2.95),
    ("f40016", "FS4 Botao Atacar Monstro 4", 17.75, 1.48, -2.95),
    ("f40017", "FS4 Botao Atacar Monstro 5", 14.36, 1.48, -2.95),
    ("f40018", "FS4 Botao Atacar Topo",      31.30, 1.48, -2.95),
]


def detect_tts_saves_dir() -> Path | None:
    home = Path.home()
    candidates = [
        home / "Documents" / "My Games" / "Tabletop Simulator" / "Saves",
        home / "Documentos" / "My Games" / "Tabletop Simulator" / "Saves",
        home / "OneDrive" / "Documents" / "My Games" / "Tabletop Simulator" / "Saves",
        home / "OneDrive" / "Documentos" / "My Games" / "Tabletop Simulator" / "Saves",
    ]
    for path in candidates:
        try:
            if path.exists() and path.is_dir():
                return path
        except PermissionError:
            continue
    return None


def build() -> Path:
    if not BASE_MOD_PATH.exists():
        raise FileNotFoundError(f"Mod base nao encontrado: {BASE_MOD_PATH}")

    with open(BASE_MOD_PATH, "r", encoding="utf-8-sig") as f:
        mod_data = json.load(f)

    # Carrega e valida XML UI
    xml_text = SRC_XML_PATH.read_text(encoding="utf-8").strip()
    validate_xml(xml_text)

    # Carrega modulos Lua em ordem alfabetica
    lua_files = sorted(glob.glob(str(SRC_LUA_DIR / "*.lua")))
    if not lua_files:
        raise RuntimeError(f"Nenhum modulo Lua encontrado em {SRC_LUA_DIR}")

    chunks = [
        mod_data.get("LuaScript", "").replace("\r\n", "\n").rstrip(),
        "\n\n-- ============================================================================",
        "-- FOUR SOULS PT-BR AUTOMATED — MODULOS INJETADOS PELO BUILD",
        "-- ============================================================================\n",
    ]
    for lf in lua_files:
        p = Path(lf)
        chunks.append(f"-- >>> BEGIN {p.name}")
        chunks.append(p.read_text(encoding="utf-8").replace("\r\n", "\n").strip())
        chunks.append(f"-- <<< END {p.name}\n")

    mod_data["LuaScript"] = "\n".join(chunks)
    mod_data["XmlUI"] = xml_text
    mod_data["SaveName"] = "The Binding of Isaac: Four Souls | PT-BR Automated (WIP)"
    mod_data["GameMode"] = "Four Souls PT-BR | Automated (WIP)"

    # Aplica patches nos objetos contadores
    moedas_patch = PATCH_MOEDAS_PATH.read_text(encoding="utf-8")
    vida_player_patch = PATCH_VIDA_PLAYER_PATH.read_text(encoding="utf-8")
    vida_monstro_patch = PATCH_VIDA_MONSTRO_PATH.read_text(encoding="utf-8")

    moedas_patched = 0
    vidas_patched = 0
    monstros_patched = 0
    rolagem_patched = 0
    lancadores_patched = 0

    for obj in mod_data.get("ObjectStates", []):
        nick = obj.get("Nickname", "")
        lua = obj.get("LuaScript") or ""
        if nick == "Moedas" and lua.strip():
            obj["LuaScript"] = patch_moedas_script(lua, moedas_patch)
            moedas_patched += 1
        elif nick == "Vida" and lua.strip():
            obj["LuaScript"] = patch_vida_monstro_script(lua, vida_player_patch)
            vidas_patched += 1
        elif nick.startswith("Vida do Monstro ") and lua.strip():
            obj["LuaScript"] = patch_vida_monstro_script(lua, vida_monstro_patch)
            monstros_patched += 1
        elif nick == "Rolagem do Monstro" and lua.strip():
            obj["LuaScript"] = patch_rolagem_monstro_script(lua)
            rolagem_patched += 1
        elif nick == "Lançador de Dados" and lua.strip():
            obj["LuaScript"] = patch_lancador_jogador_script(lua)
            lancadores_patched += 1

    if moedas_patched != 6:
        raise RuntimeError(f"Esperado 6 contadores de Moedas, encontrados: {moedas_patched}")
    if vidas_patched != 6:
        raise RuntimeError(f"Esperado 6 contadores de Vida, encontrados: {vidas_patched}")
    if monstros_patched != 5:
        raise RuntimeError(f"Esperado 5 contadores de Vida do Monstro, encontrados: {monstros_patched}")
    if rolagem_patched != 1:
        raise RuntimeError(f"Esperado 1 Rolagem do Monstro, encontrados: {rolagem_patched}")
    if lancadores_patched != 6:
        raise RuntimeError(f"Esperado 6 Lancadores de Dados, encontrados: {lancadores_patched}")

    # Injeta as ancoras 3D dos botoes na mesa (verificando que nao ha colisao de GUID)
    existing_guids = {o.get("GUID") for o in mod_data.get("ObjectStates", [])}
    anchors_added = 0
    for guid, nick, x, y, z in BOARD_ANCHOR_SPECS:
        if guid in existing_guids:
            raise RuntimeError(f"Colisao de GUID na ancora 3D: {guid}")
        mod_data["ObjectStates"].append(make_board_button_anchor(guid, nick, x, y, z))
        existing_guids.add(guid)
        anchors_added += 1

    # Injeta Nickname e Tags reais nas 742 cartas a partir de src/data/cards_db.json
    cards_named = 0
    if CARDS_DB_JSON_PATH.exists():
        cards_db = json.loads(CARDS_DB_JSON_PATH.read_text(encoding="utf-8"))

        def enrich_cards(obj):
            nonlocal cards_named
            if obj.get("Name") in ("Card", "CardCustom"):
                g = obj.get("GUID")
                entry = cards_db.get(g)
                if entry:
                    if not (obj.get("Nickname") or "").strip() and entry.get("nome"):
                        obj["Nickname"] = entry["nome"]
                        cards_named += 1
                    if entry.get("tags"):
                        existing_tags = set(obj.get("Tags") or [])
                        obj["Tags"] = sorted(existing_tags | set(entry["tags"]))
            for child in obj.get("ContainedObjects", []):
                enrich_cards(child)

        for o in mod_data.get("ObjectStates", []):
            enrich_cards(o)

    DIST_DIR.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT_PATH, "w", encoding="utf-8") as f:
        json.dump(mod_data, f, ensure_ascii=False, indent=2)

    print(f"[BUILD OK] Gerado: {OUTPUT_PATH}")
    print(f"  - Modulos Lua agrupados: {len(lua_files)}")
    print(f"  - Global Lua total: {len(mod_data['LuaScript']):,} chars")
    print(f"  - Global XmlUI total: {len(mod_data['XmlUI']):,} chars (XML valido)")
    print(f"  - Cartas enriquecidas com Nickname + Tags: {cards_named}")
    print(f"  - Contadores Moedas atualizados: {moedas_patched}")
    print(f"  - Contadores Vida (Jogadores) atualizados: {vidas_patched}")
    print(f"  - Contadores Vida do Monstro atualizados: {monstros_patched}")
    print(f"  - Lancadores de Dados conectados a Pilha: {lancadores_patched} (+ {rolagem_patched} Rolagem do Monstro)")
    print(f"  - Ancoras de botoes 3D injetadas na mesa: {anchors_added}")
    return OUTPUT_PATH


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Four Souls PT-BR Automated mod for TTS")
    parser.add_argument("--copy-to-tts", action="store_true", help="Copia o save gerado direto para a pasta Saves do TTS")
    parser.add_argument("--copy-only", action="store_true", help="Apenas copia o save ja compilado em dist/ para a pasta Saves do TTS")
    parser.add_argument("--tts-saves", type=str, default=None, help="Caminho explicito da pasta Saves do TTS")
    args = parser.parse_args()

    out_path = OUTPUT_PATH if args.copy_only else build()

    if args.copy_to_tts or args.copy_only or args.tts_saves:
        target_dir = Path(args.tts_saves) if args.tts_saves else detect_tts_saves_dir()
        if not target_dir or not target_dir.exists():
            print("[AVISO] Nao foi possivel localizar automaticamente a pasta Saves do Tabletop Simulator.", file=sys.stderr)
            print("        Informe manualmente com: python scripts/build_mod.py --tts-saves \"CAMINHO\"", file=sys.stderr)
            return 2

        dest = target_dir / OUTPUT_FILENAME
        shutil.copy2(out_path, dest)
        print(f"[COPIA OK] Copiado para o TTS: {dest}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
