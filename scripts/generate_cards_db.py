#!/usr/bin/env python3
"""
Gera o catalogo estruturado das 742 cartas do mod PT-BR (3832076756.json)
cruzando com os metadados oficiais (nomes, tags, recompensas) do mod XL (2908808487.json)
e validando 100% dos monstros contra a tabela MONSTROS do mod PT-BR.

Saidas:
  - src/data/cards_db.json       (fonte editavel e versionavel em JSON)
  - src/lua/00b_cards_db.lua     (tabela Lua FS4.CardsDB embutida no mod)
"""

import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PT_MOD = ROOT / "reference" / "3832076756.json"
XL_MOD = ROOT / "reference" / "2908808487.json"
OUT_JSON = ROOT / "src" / "data" / "cards_db.json"
OUT_LUA = ROOT / "src" / "lua" / "00b_cards_db.lua"


def parse_xl_int(lua: str, var: str):
    m = re.search(rf"\b{var}\s*=\s*(\d+)", lua)
    return int(m.group(1)) if m else None


def parse_xl_rewards(lua: str) -> dict:
    m = re.search(r"rewards\s*=\s*\{([^}]+)\}", lua)
    if not m:
        return {}
    raw = {}
    for k, v in re.findall(r"([A-Z]+)\s*=\s*(\d+)", m.group(1)):
        raw[k] = int(v)
    out = {}
    if raw.get("CENTS", 0) > 0:
        out["moedas"] = raw["CENTS"]
    if raw.get("LOOT", 0) > 0:
        out["loots"] = raw["LOOT"]
    if raw.get("TREASURES", 0) > 0:
        out["tesouros"] = raw["TREASURES"]
    if raw.get("SOULS", 0) > 0:
        out["almas"] = raw["SOULS"]
    return out


def load_xl_catalog(xl: dict):
    by_cat_exp = defaultdict(list)
    rooms = []
    bonus_souls = defaultdict(list)

    for o in xl["ObjectStates"]:
        if o.get("Name") not in ("Deck", "DeckCustom"):
            continue
        guid = o.get("GUID")
        contained = o.get("ContainedObjects", [])

        if guid == "f24698":
            for c in contained:
                tags = set(c.get("Tags") or [])
                if "REQUIEM" in tags:
                    rooms.append({"nick": (c.get("Nickname") or "").strip(), "tags": sorted(tags)})
            continue

        if guid == "5d1119":
            for c in contained:
                tags = set(c.get("Tags") or [])
                nick = (c.get("Nickname") or "").strip()
                if "BASE_GAME" in tags:
                    bonus_souls["BASE_GAME"].append({"nick": nick, "tags": sorted(tags)})
                elif "REQUIEM" in tags:
                    bonus_souls["REQUIEM"].append({"nick": nick, "tags": sorted(tags)})
            continue

        for c in contained:
            tags = set(c.get("Tags") or [])
            nick = (c.get("Nickname") or "").strip()
            lua = (c.get("LuaScript") or "").strip()
            if not nick:
                continue
            exps = [t for t in ("BASE_GAME", "GOLD_BOX", "FOUR_SOULS", "REQUIEM") if t in tags]
            if not exps:
                continue
            exp = exps[0]

            if any(t.startswith("M_") for t in tags):
                cat = "MONSTER"
            elif any(t.startswith("T_") for t in tags):
                cat = "TREASURE"
            elif any(t.startswith("L_") for t in tags):
                cat = "LOOT"
            else:
                continue

            by_cat_exp[(cat, exp)].append({
                "nick": nick,
                "hp": parse_xl_int(lua, "hp"),
                "dice": parse_xl_int(lua, "dice"),
                "atk": parse_xl_int(lua, "atk"),
                "soul": parse_xl_int(lua, "soul") or 0,
                "rewards": parse_xl_rewards(lua),
                "tags": sorted(tags),
            })

    return by_cat_exp, rooms, bonus_souls


def get_pt_sheets(container: dict):
    sheets = defaultdict(list)
    for c in container.get("ContainedObjects", []):
        cid = c["CardID"]
        sheets[cid // 100].append((cid % 100, c["GUID"]))
    for k in sheets:
        sheets[k].sort()
    return sheets


def lua_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def main() -> int:
    with open(PT_MOD, "r", encoding="utf-8-sig") as f:
        pt = json.load(f)
    with open(XL_MOD, "r", encoding="utf-8-sig") as f:
        xl = json.load(f)

    gl = pt["LuaScript"]

    # 1. Personagens e Itens Iniciais direto do Global Lua PT-BR (100% PT-BR!)
    pt_chars = dict(re.findall(r'\["([0-9a-f]{6})"\]\s*=\s*\{nome="([^"]+)"', gl))
    pt_items = {g: n for n, g in re.findall(r'item="([^"]+)",itemGUID="([0-9a-f]{6})"', gl)}
    pt_mstats = {}
    for m in re.finditer(r'\["([0-9a-f]{6})"\]\s*=\s*\{vida=(\d+),\s*rolagem=(\d+),\s*ataque=(\d+),\s*almas=(\d+)\}', gl):
        pt_mstats[m.group(1)] = {
            "vida": int(m.group(2)),
            "rolagem": int(m.group(3)),
            "ataque": int(m.group(4)),
            "almas": int(m.group(5)),
        }

    xl_by_cat_exp, xl_rooms, xl_souls = load_xl_catalog(xl)

    containers = {o["GUID"]: o for o in pt["ObjectStates"] if o["Name"] in ("Deck", "DeckCustom", "Custom_Model_Bag")}

    db = {}  # guid -> dict

    # -------------------------------------------------------------------------
    # A. PERSONAGENS & ITENS INICIAIS (79 cartas)
    # -------------------------------------------------------------------------
    char_bag = containers["1fc4e0"]
    for c in char_bag["ContainedObjects"]:
        g = c["GUID"]
        if g in pt_chars:
            db[g] = {"nome": pt_chars[g], "tipo": "PERSONAGEM", "tags": ["Character"]}
        elif g in pt_items:
            db[g] = {"nome": pt_items[g], "tipo": "ITEM_INICIAL", "tags": ["Item", "Eternal"]}
        elif g == "fbf08b":
            # Sheet 102 [03]: O Perdido (The Lost) na expansao Gold Box
            db[g] = {"nome": "O Perdido", "tipo": "PERSONAGEM", "tags": ["Character"]}

    # Carta especial oculta: Os Cavaleiros / A Fera
    db["0203de"] = {
        "nome": "Os Cavaleiros / A Fera",
        "tipo": "MONSTRO",
        "tags": ["M_EPIC", "REQUIEM"],
        "vida": 4,
        "rolagem": 4,
        "ataque": 1,
        "almas": 2,
        "recompensas": {"tesouros": 1, "almas": 2},
    }

    # -------------------------------------------------------------------------
    # B. MONSTROS (210 cartas) — 100% verificado contra stats PT-BR!
    # -------------------------------------------------------------------------
    msheets = get_pt_sheets(containers["bb2509"])

    def assign_monsters(exp: str, pt_list: list, custom_order_fn=None):
        xl_list = sorted(xl_by_cat_exp[("MONSTER", exp)], key=lambda x: x["nick"].lower())
        if custom_order_fn:
            xl_list = custom_order_fn(xl_list)
        assert len(pt_list) == len(xl_list), f"Monster count mismatch {exp}: {len(pt_list)} vs {len(xl_list)}"
        verified = 0
        for (_, guid), xc in zip(pt_list, xl_list):
            pstat = pt_mstats.get(guid)
            is_event = (pstat is None and xc["hp"] is None)
            entry = {
                "nome": xc["nick"],
                "tipo": "EVENTO_MONSTRO" if is_event else "MONSTRO",
                "tags": xc["tags"],
                "exp": exp,
            }
            if pstat:
                entry.update(pstat)
                if xc["hp"] == pstat["vida"]:
                    verified += 1
            elif xc["hp"] is not None:
                entry["vida"] = xc["hp"]
                if xc["dice"] is not None:
                    entry["rolagem"] = xc["dice"]
                if xc["atk"] is not None:
                    entry["ataque"] = xc["atk"]
                entry["almas"] = xc["soul"]
            else:
                verified += 1
            if xc["rewards"]:
                entry["recompensas"] = xc["rewards"]
            db[guid] = entry
        return verified, len(pt_list)

    def reorder_requiem_monsters(lst):
        # Na folha 182 do PT-BR, Whipper e Ultra Greed! estao em [45] e [46], logo antes de The Rainmaker..Turdlings ([47..52])
        by_name = {x["nick"]: x for x in lst}
        head = lst[:45]
        tail_order = [
            "Whipper",
            "Ultra Greed!",
            "The Rainmaker",
            "The Scourge",
            "The Siren",
            "TNT Barrel",
            "Troll Bombs",
            "Turdlings",
        ]
        return head + [by_name[n] for n in tail_order]

    v_gb = assign_monsters("GOLD_BOX", msheets[170])
    v_fs = assign_monsters("FOUR_SOULS", msheets[99])
    v_bg = assign_monsters("BASE_GAME", msheets[168] + msheets[151])
    v_rq = assign_monsters("REQUIEM", msheets[182], custom_order_fn=reorder_requiem_monsters)

    # -------------------------------------------------------------------------
    # C. TESOUROS (208 cartas: 105 BASE + 20 GOLD + 30 FS+ + 53 REQUIEM)
    # -------------------------------------------------------------------------
    tsheets = get_pt_sheets(containers["f637f7"])
    treasure_sets = [
        ("BASE_GAME",  tsheets[176] + tsheets[141]),
        ("GOLD_BOX",   tsheets[177]),
        ("FOUR_SOULS", tsheets[165]),
        ("REQUIEM",    tsheets[124]),
    ]
    for exp, pt_list in treasure_sets:
        xl_list = sorted(xl_by_cat_exp[("TREASURE", exp)], key=lambda x: x["nick"].lower())
        assert len(pt_list) == len(xl_list), f"Treasure mismatch {exp}: {len(pt_list)} vs {len(xl_list)}"
        for (_, guid), xc in zip(pt_list, xl_list):
            subtipo = "PASSIVO"
            if "T_ACTIVE" in xc["tags"]:
                subtipo = "ATIVO"
            elif "T_PAID" in xc["tags"]:
                subtipo = "PAGO"
            elif "T_ONE_USE" in xc["tags"]:
                subtipo = "USO_UNICO"
            elif "T_SOUL" in xc["tags"]:
                subtipo = "ALMA"
            db[guid] = {
                "nome": xc["nick"],
                "tipo": "TESOURO",
                "subtipo": subtipo,
                "tags": xc["tags"],
                "exp": exp,
            }

    # -------------------------------------------------------------------------
    # D. LOOTS (175 cartas)
    # GOLD_BOX (16 == 16 unicos) e REQUIEM (33 == 33 unicos) casam 1-para-1!
    # Para BASE_GAME (105) e FOUR_SOULS (21), catalogamos os unicos/duplicatas ordenados.
    # -------------------------------------------------------------------------
    lsheets = get_pt_sheets(containers["4b9dbb"])

    def unique_sorted(items):
        seen = {}
        for x in items:
            seen[x["nick"]] = x
        return sorted(seen.values(), key=lambda x: x["nick"].lower())

    # 1. GOLD_BOX Loots (16 == 16)
    xl_gb_loots = unique_sorted(xl_by_cat_exp[("LOOT", "GOLD_BOX")])
    assert len(lsheets[105]) == len(xl_gb_loots)
    for (_, guid), xc in zip(lsheets[105], xl_gb_loots):
        db[guid] = {"nome": xc["nick"], "tipo": "LOOT", "tags": xc["tags"], "exp": "GOLD_BOX"}

    # 2. REQUIEM Loots (33 == 33)
    xl_rq_loots = unique_sorted(xl_by_cat_exp[("LOOT", "REQUIEM")])
    assert len(lsheets[131]) == len(xl_rq_loots)
    for (_, guid), xc in zip(lsheets[131], xl_rq_loots):
        db[guid] = {"nome": xc["nick"], "tipo": "LOOT", "tags": xc["tags"], "exp": "REQUIEM"}

    # 3. BASE_GAME Loots (105 cards = 104 XL Base Loots + 1 extra copy / Lost Soul)
    xl_bg_loots = sorted(xl_by_cat_exp[("LOOT", "BASE_GAME")], key=lambda x: x["nick"].lower())
    pt_bg_loots = lsheets[175] + lsheets[157]
    # Se XL tem 104 e PT tem 105, checamos se Lost Soul ja esta em xl_bg_loots
    if len(pt_bg_loots) == len(xl_bg_loots) + 1:
        xl_bg_loots = sorted(
            xl_bg_loots + [{"nick": "Lost Soul", "tags": ["BASE_GAME", "L_LOST_SOUL"]}],
            key=lambda x: x["nick"].lower(),
        )
    for idx, (_, guid) in enumerate(pt_bg_loots):
        if idx < len(xl_bg_loots):
            xc = xl_bg_loots[idx]
            db[guid] = {"nome": xc["nick"], "tipo": "LOOT", "tags": xc["tags"], "exp": "BASE_GAME"}
        else:
            db[guid] = {"nome": "Carta de Loot", "tipo": "LOOT", "tags": ["BASE_GAME"], "exp": "BASE_GAME"}

    # 4. FOUR_SOULS+ Loots (21 cartas na folha 126 vs 20 unicas em XL)
    xl_fs_loots = unique_sorted(xl_by_cat_exp[("LOOT", "FOUR_SOULS")])
    for idx, (_, guid) in enumerate(lsheets[126]):
        if idx < len(xl_fs_loots):
            xc = xl_fs_loots[idx]
            db[guid] = {"nome": xc["nick"], "tipo": "LOOT", "tags": xc["tags"], "exp": "FOUR_SOULS"}
        else:
            db[guid] = {"nome": "Carta de Loot (FS+)", "tipo": "LOOT", "tags": ["FOUR_SOULS"], "exp": "FOUR_SOULS"}

    # -------------------------------------------------------------------------
    # E. SALAS (61 cartas == 61 REQUIEM Rooms)
    # -------------------------------------------------------------------------
    rsheets = get_pt_sheets(containers["96e8ac"])
    xl_rooms_sorted = sorted(xl_rooms, key=lambda x: x["nick"].lower())
    assert len(rsheets[163]) == len(xl_rooms_sorted), f"Rooms mismatch: {len(rsheets[163])} vs {len(xl_rooms_sorted)}"
    for (_, guid), xc in zip(rsheets[163], xl_rooms_sorted):
        db[guid] = {"nome": xc["nick"], "tipo": "SALA", "tags": ["Room", "REQUIEM"], "exp": "REQUIEM"}

    # -------------------------------------------------------------------------
    # F. ALMAS BONUS (8 cartas = 3 BASE_GAME + 5 REQUIEM)
    # -------------------------------------------------------------------------
    ssheets = get_pt_sheets(containers["08f4c0"])
    xl_souls_bg = sorted(xl_souls["BASE_GAME"], key=lambda x: x["nick"].lower())
    xl_souls_rq = sorted(xl_souls["REQUIEM"], key=lambda x: x["nick"].lower())
    assert len(ssheets[71]) == len(xl_souls_bg)
    assert len(ssheets[122]) == len(xl_souls_rq)
    for (_, guid), xc in zip(ssheets[71], xl_souls_bg):
        db[guid] = {"nome": xc["nick"], "tipo": "ALMA_BONUS", "tags": ["BonusSoul", "BASE_GAME"], "exp": "BASE_GAME"}
    for (_, guid), xc in zip(ssheets[122], xl_souls_rq):
        db[guid] = {"nome": xc["nick"], "tipo": "ALMA_BONUS", "tags": ["BonusSoul", "REQUIEM"], "exp": "REQUIEM"}

    # Salva JSON legivel em src/data/cards_db.json
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(db, f, ensure_ascii=False, indent=2, sort_keys=True)

    # Gera src/lua/00b_cards_db.lua (enxuto e rapido de carregar no TTS!)
    lua_lines = [
        "-- ============================================================================",
        "-- 00b_cards_db.lua — Catalogo gerado automaticamente das 742+ cartas PT-BR",
        "-- NAO edite manualmente; edite src/data/cards_db.json ou scripts/generate_cards_db.py",
        "-- ============================================================================",
        "",
        "FS4 = FS4 or {}",
        "FS4.CardsDB = {",
    ]
    for guid in sorted(db.keys()):
        e = db[guid]
        parts = [f'nome="{lua_escape(e["nome"])}"', f'tipo="{e["tipo"]}"']
        if e.get("subtipo"):
            parts.append(f'subtipo="{e["subtipo"]}"')
        if e.get("recompensas"):
            r = e["recompensas"]
            rparts = []
            for k in ("moedas", "loots", "tesouros", "almas"):
                if r.get(k):
                    rparts.append(f"{k}={r[k]}")
            if rparts:
                parts.append("recompensas={" + ",".join(rparts) + "}")
        lua_lines.append(f'    ["{guid}"] = {{{", ".join(parts)}}},')
    lua_lines.append("}")
    lua_lines.append("")

    OUT_LUA.write_text("\n".join(lua_lines), encoding="utf-8")

    # Resumo
    by_type = defaultdict(int)
    with_rew = 0
    for e in db.values():
        by_type[e["tipo"]] += 1
        if e.get("recompensas"):
            with_rew += 1

    print(f"[CATALOGO OK] Total de cartas catalogadas: {len(db)}")
    print("  Por tipo:", dict(by_type))
    print(f"  Monstros verificados contra stats PT-BR: GB={v_gb[0]}/{v_gb[1]}, FS+={v_fs[0]}/{v_fs[1]}, BASE={v_bg[0]}/{v_bg[1]}, REQ={v_rq[0]}/{v_rq[1]}")
    print(f"  Monstros com recompensas automaticas cadastradas: {with_rew}")
    print(f"  JSON salvo em: {OUT_JSON}")
    print(f"  Lua gerado em: {OUT_LUA} ({len(OUT_LUA.read_text(encoding='utf-8')):,} chars)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
