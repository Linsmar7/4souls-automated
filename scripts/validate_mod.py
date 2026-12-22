#!/usr/bin/env python3
"""Valida consistencia de XML UI, callbacks Lua e integridade dos scripts no save gerado."""

import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST_JSON = ROOT / "dist" / "TS_Save_FourSouls_Automated.json"


def check_lua_balance(label: str, code: str) -> list[str]:
    """Verifica balanceamento basico de blocos e delimitadores Lua (ignorando strings e comentarios)."""
    errors = []
    # Remove comentarios longos --[[ ... ]] e comentarios de linha -- ...
    s = re.sub(r"--\[\[.*?\]\]", "", code, flags=re.S)
    # Remove strings simples e duplas (cuidando escapes) e comentarios de linha linha a linha
    cleaned_lines = []
    for line in s.splitlines():
        out = []
        i = 0
        n = len(line)
        while i < n:
            c = line[i]
            if c == "-" and i + 1 < n and line[i + 1] == "-":
                break
            if c in ('"', "'"):
                q = c
                i += 1
                while i < n:
                    if line[i] == "\\":
                        i += 2
                    elif line[i] == q:
                        i += 1
                        break
                    else:
                        i += 1
                out.append(" ")
            else:
                out.append(c)
                i += 1
        cleaned_lines.append("".join(out))
    cleaned = "\n".join(cleaned_lines)

    for opener, closer in [("(", ")"), ("{", "}"), ("[", "]")]:
        c_open = cleaned.count(opener)
        c_close = cleaned.count(closer)
        if c_open != c_close:
            errors.append(f"[{label}] Desbalanceamento de '{opener}' ({c_open}) vs '{closer}' ({c_close})")

    tokens = re.findall(r"\b(?:function|if|for|while|do|repeat|until|end)\b", cleaned)
    # Nota: 'for ... do' e 'while ... do' contam 1 bloco (for/while + do -> 1 end)
    depth = 0
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        if tok in ("for", "while"):
            depth += 1
            # Consome o proximo 'do' associado a este for/while
            if i + 1 < len(tokens) and tokens[i + 1] == "do":
                i += 1
        elif tok in ("function", "if", "do", "repeat"):
            depth += 1
        elif tok in ("end", "until"):
            depth -= 1
            if depth < 0:
                errors.append(f"[{label}] '{tok}' extra sem abertura correspondente")
                depth = 0
        i += 1
    if depth != 0:
        errors.append(f"[{label}] Blocos Lua nao fechados (saldo final = {depth})")
    return errors


def main() -> int:
    data = json.load(open(DIST_JSON, "r", encoding="utf-8"))
    lua = data["LuaScript"]
    xml = data["XmlUI"]

    root = ET.fromstring("<Root>\n" + xml + "\n</Root>")
    xml_ids = {el.attrib["id"] for el in root.iter() if "id" in el.attrib}
    xml_clicks = {el.attrib["onClick"] for el in root.iter() if "onClick" in el.attrib}

    lua_funcs = set(re.findall(r"^\s*function\s+([A-Za-z0-9_]+)\s*\(", lua, re.M))
    missing_funcs = xml_clicks - lua_funcs

    lua_ui_ids = set(re.findall(r'set(?:Attr|Val)\(\s*"(fs4_[A-Za-z0-9_]+)"\s*,', lua))
    missing_ids = lua_ui_ids - xml_ids

    errors = []
    if missing_funcs:
        errors.append(f"Callbacks XML ausentes no Global Lua: {sorted(missing_funcs)}")
    if missing_ids:
        errors.append(f"IDs referenciados no Lua ausentes no XML: {sorted(missing_ids)}")

    # Verifica slots 1..8 da Pilha (Stack) e linhas 1..6 do Placar
    for prefix in ("fs4_stack_slot_", "fs4_stack_bar_", "fs4_stack_tag_", "fs4_stack_txt_"):
        for idx in range(1, 9):
            if f"{prefix}{idx}" not in xml_ids:
                errors.append(f"ID da Pilha ausente no XML: {prefix}{idx}")

    for prefix in ("fs4_score_row_", "fs4_score_bar_", "fs4_score_name_", "fs4_score_stats_"):
        for idx in range(1, 7):
            if f"{prefix}{idx}" not in xml_ids:
                errors.append(f"ID do Placar ausente no XML: {prefix}{idx}")

    # Verifica paineis individuais de Morte, Draft, Escolha e Alvo (6 cores) e Maldicao
    for c in ("Red", "Blue", "Green", "Yellow", "Teal", "Orange"):
        for req_id in (f"fs4_death_panel_{c}", f"fs4_draft_panel_{c}", f"fs4_choice_panel_{c}", f"fs4_target_panel_{c}", f"fs4_death_status_{c}"):
            if req_id not in xml_ids:
                errors.append(f"ID individual por cor ausente no XML: {req_id}")
    for idx in range(1, 7):
        if f"fs4_curse_btn_{idx}" not in xml_ids:
            errors.append(f"ID de Maldicao ausente no XML: fs4_curse_btn_{idx}")

    # Verifica que todas as ancoras 3D de botoes na mesa foram injetadas
    obj_guids = {o.get("GUID") for o in data.get("ObjectStates", [])}
    for idx in range(1, 19):
        aguid = f"f4{idx:04d}"
        if aguid not in obj_guids:
            errors.append(f"Ancora 3D ausente nos ObjectStates: {aguid}")

    # Verifica que nao ha uso invalido de rgba(22, ...) com inteiros > 1 no XML
    bad_rgba = re.findall(r"rgba\(\s*(\d+)", xml)
    for num in bad_rgba:
        if int(num) > 1:
            errors.append(f"XML usa rgba() com valor > 1 ({num}), o TTS espera 0..1 ou #RRGGBBAA!")

    # Verifica balanceamento Lua de cada modulo em src/lua e dos objetos patcheados
    for lf in sorted((ROOT / "src" / "lua").glob("*.lua")):
        errors.extend(check_lua_balance(lf.name, lf.read_text(encoding="utf-8")))

    for obj in data.get("ObjectStates", []):
        nick = obj.get("Nickname", "")
        if nick in ("Moedas", "Vida") or nick.startswith("Vida do Monstro "):
            errors.extend(check_lua_balance(f"{nick} ({obj['GUID']})", obj.get("LuaScript", "")))

    if errors:
        print("[VALIDACAO FALHOU]")
        for e in errors:
            print("  -", e)
        return 1

    print("[VALIDACAO OK]")
    print(f"  - Callbacks XML -> Lua verificados: {len(xml_clicks)}")
    print(f"  - IDs Lua -> XML verificados: {len(lua_ui_ids)} (+ 18 ancoras 3D na mesa)")
    print("  - Balanceamento Lua OK em todos os modulos e contadores patcheados")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
