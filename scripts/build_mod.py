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
import re
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE_MOD_PATH = ROOT / "reference" / "3832076756.json"
SRC_LUA_DIR = ROOT / "src" / "lua"
SRC_XML_PATH = ROOT / "src" / "xml" / "global_ui.xml"
PATCH_MOEDAS_PATH = ROOT / "src" / "patches" / "moedas_instant.lua"
PATCH_ATAQUE_PATH = ROOT / "src" / "patches" / "ataque_bonus.lua"
PATCH_VIDA_PLAYER_PATH = ROOT / "src" / "patches" / "vida_player_combat.lua"
PATCH_VIDA_MONSTRO_PATH = ROOT / "src" / "patches" / "vida_monstro_heal.lua"
CARDS_DB_JSON_PATH = ROOT / "src" / "data" / "cards_db.json"
CARDS_DB_LUA_PATH = ROOT / "src" / "lua" / "00b_cards_db.lua"
PLAYER_COLORS = ("Red", "Blue", "Green", "Yellow", "Teal", "Orange")
DIST_DIR = ROOT / "dist"
OUTPUT_FILENAME = "TS_Save_FourSouls_Automated.json"
OUTPUT_PATH = DIST_DIR / OUTPUT_FILENAME
TESTLAB_LUA_PATH = ROOT / "src" / "testlab" / "14_testlab.lua"
TESTLAB_FILENAME = "TS_Save_FourSouls_TestLab.json"
TESTLAB_OUTPUT_PATH = DIST_DIR / TESTLAB_FILENAME


def build_testlab_xml_panel() -> str:
    return """<!-- Painel Completo do Diretor de Cenarios QA (apenas no save TestLab!) -->
<Panel id="fs4_lab_panel"
       active="true"
       color="#111822F7"
       outline="#4299E1E8"
       outlineSize="2 -2"
       rectAlignment="UpperLeft"
       offsetXY="14 -110"
       width="400"
       height="455"
       allowDragging="true"
       returnToOriginalPositionWhenReleased="false">
    <VerticalLayout padding="10 10 8 8" spacing="6" childForceExpandHeight="false">
        <HorizontalLayout preferredHeight="24" flexibleHeight="0" spacing="6" childForceExpandWidth="false">
            <Text color="#63B3ED" fontSize="13" fontStyle="Bold" flexibleWidth="1" alignment="MiddleLeft">DIRETOR DE CENARIOS QA — 4 BOTS</Text>
            <Button class="fs4BtnDanger" preferredWidth="62" preferredHeight="22" fontSize="11" onClick="FS4_LAB_Stop">Parar</Button>
            <Button class="fs4BtnSubtle" preferredWidth="24" preferredHeight="22" onClick="FS4_LAB_Toggle">X</Button>
        </HorizontalLayout>

        <!-- Caixa de Narracao ao Vivo do Passo Atual -->
        <Panel color="#1B2636F5" outline="#63B3ED90" outlineSize="1 -1" preferredHeight="54">
            <VerticalLayout padding="6 6 4 4" spacing="2" childForceExpandHeight="false">
                <Text id="fs4_lab_status_title" color="#F6E05E" fontSize="12" fontStyle="Bold" preferredHeight="18" alignment="MiddleLeft">Pronto — escolha um cenario abaixo</Text>
                <Text id="fs4_lab_status_detail" color="#E2E8F0" fontSize="11" preferredHeight="26" alignment="UpperLeft">Os 4 bots executarao as acoes passo a passo na mesa.</Text>
            </VerticalLayout>
        </Panel>

        <Text color="#90CDF4" fontSize="12" fontStyle="Bold" preferredHeight="16" alignment="MiddleLeft">CENARIOS REAIS AUTOMATIZADOS (CLIQUE PARA ASSISTIR):</Text>

        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="5" childForceExpandWidth="true">
            <Button class="fs4BtnPrimary" fontSize="11" onClick="FS4_LAB_C1">1. Combate + Passivos</Button>
            <Button class="fs4BtnStack" fontSize="11" onClick="FS4_LAB_C2">2. Guerra na Pilha</Button>
        </HorizontalLayout>
        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="5" childForceExpandWidth="true">
            <Button class="fs4BtnDanger" fontSize="11" onClick="FS4_LAB_C3">3. Mortes &amp; Protecoes</Button>
            <Button class="fs4BtnPrimary" fontSize="11" onClick="FS4_LAB_C4">4. Botoes 3D &amp; Pagos</Button>
        </HorizontalLayout>
        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="5" childForceExpandWidth="true">
            <Button class="fs4Btn" fontSize="11" onClick="FS4_LAB_C5">5. Salas &amp; Triggers</Button>
            <Button class="fs4BtnSuccess" fontSize="11" onClick="FS4_LAB_C6">6. Economia &amp; Poker</Button>
        </HorizontalLayout>
        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="5" childForceExpandWidth="true">
            <Button class="fs4Btn" fontSize="11" onClick="FS4_LAB_C7">7. Eventos &amp; Chefes</Button>
            <Button class="fs4BtnStack" fontSize="11" onClick="FS4_LAB_C8">8. Tarots (Sol/Caos)</Button>
        </HorizontalLayout>

        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="5" childForceExpandWidth="true">
            <Button class="fs4BtnSuccess" fontSize="12" onClick="FS4_LAB_RunAll">RODAR TODOS OS 8 CENARIOS EM SEQUENCIA</Button>
        </HorizontalLayout>

        <!-- Velocidade & Bots -->
        <HorizontalLayout preferredHeight="22" flexibleHeight="0" spacing="4" childForceExpandWidth="false">
            <Text id="fs4_lab_speed_lbl" color="#CBD5E0" fontSize="11" flexibleWidth="1" alignment="MiddleLeft">Velocidade: Normal (1.8s)</Text>
            <Button class="fs4BtnSubtle" preferredWidth="52" fontSize="10" onClick="FS4_LAB_SpdSlow">Lento</Button>
            <Button class="fs4BtnSubtle" preferredWidth="54" fontSize="10" onClick="FS4_LAB_SpdNorm">Normal</Button>
            <Button class="fs4BtnSubtle" preferredWidth="54" fontSize="10" onClick="FS4_LAB_SpdFast">Rapido</Button>
            <Button class="fs4Btn" preferredWidth="58" fontSize="10" onClick="FS4_LAB_Bots">4 Bots</Button>
        </HorizontalLayout>

        <!-- Dado d6 forcado -->
        <HorizontalLayout preferredHeight="24" flexibleHeight="0" spacing="3" childForceExpandWidth="false">
            <Text id="fs4_lab_d6_lbl" color="#F6E05E" fontSize="11" preferredWidth="108" alignment="MiddleLeft">Dado: Normal</Text>
            <Button class="fs4Btn" preferredWidth="32" fontSize="11" onClick="FS4_LAB_D6_1">1</Button>
            <Button class="fs4Btn" preferredWidth="32" fontSize="11" onClick="FS4_LAB_D6_2">2</Button>
            <Button class="fs4Btn" preferredWidth="32" fontSize="11" onClick="FS4_LAB_D6_3">3</Button>
            <Button class="fs4Btn" preferredWidth="32" fontSize="11" onClick="FS4_LAB_D6_4">4</Button>
            <Button class="fs4Btn" preferredWidth="32" fontSize="11" onClick="FS4_LAB_D6_5">5</Button>
            <Button class="fs4Btn" preferredWidth="32" fontSize="11" onClick="FS4_LAB_D6_6">6</Button>
            <Button class="fs4BtnSubtle" preferredWidth="40" fontSize="10" onClick="FS4_LAB_D6_0">Rnd</Button>
        </HorizontalLayout>

        <Text color="#A0AEC0" fontSize="10" preferredHeight="24" alignment="MiddleLeft">Chat livre: !dar &lt;nome/guid&gt; | !monstro &lt;nome&gt; | !sala &lt;nome&gt; | !lab</Text>
    </VerticalLayout>
</Panel>"""


def lua_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\r", "").replace("\n", "\\n")


def lua_value(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, list):
        return "{" + ",".join(lua_value(x) for x in v) + "}"
    if isinstance(v, dict):
        return "{" + ",".join(f"{k}={lua_value(x)}" for k, x in v.items()) + "}"
    return f'"{lua_escape(str(v))}"'


def look_fields(ef: dict) -> list:
    """Campos dos efeitos de olhar cartas (10d_deck_look.lua) e dos eventos (10m_monster_events.lua)."""
    keys = ("deckKey", "decks", "look", "public", "before", "after", "effects", "table", "onClose")
    return [f"{k}={lua_value(ef[k])}" for k in keys if k in ef]


def serialize_effect_lua(ef: dict) -> str:
    eparts = []
    if ef.get("mode"):
        eparts.append(f'mode="{lua_escape(ef["mode"])}"')
    if ef.get("trigger"):
        eparts.append(f'trigger="{lua_escape(ef["trigger"])}"')
    if ef.get("rollNumber") is not None:
        eparts.append(f'rollNumber={int(ef["rollNumber"])}')
    if ef.get("kind"):
        eparts.append(f'kind="{lua_escape(ef["kind"])}"')
    if ef.get("target"):
        eparts.append(f'target="{lua_escape(ef["target"])}"')
    if ef.get("amount") is not None:
        eparts.append(f'amount={int(ef["amount"])}')
    if ef.get("amountExpr"):
        eparts.append(f'amountExpr="{lua_escape(ef["amountExpr"])}"')
    if ef.get("desc"):
        eparts.append(f'desc="{lua_escape(ef["desc"])}"')
    eparts.extend(look_fields(ef))
    if isinstance(ef.get("rollTable"), list) and ef["rollTable"]:
        r_strs = []
        for r in ef["rollTable"]:
            rp = [
                f'min={int(r.get("min", 1))}',
                f'max={int(r.get("max", 6))}',
                f'kind="{lua_escape(r.get("kind", "reminder"))}"',
            ]
            if r.get("target"):
                rp.append(f'target="{lua_escape(r["target"])}"')
            if r.get("amount") is not None:
                rp.append(f'amount={int(r["amount"])}')
            if r.get("desc"):
                rp.append(f'desc="{lua_escape(r["desc"])}"')
            rp.extend(look_fields(r))
            r_strs.append("{" + ",".join(rp) + "}")
        eparts.append("rollTable={" + ",".join(r_strs) + "}")
    if isinstance(ef.get("choices"), list) and ef["choices"]:
        c_strs = []
        for ch in ef["choices"]:
            cp = [
                f'label="{lua_escape(ch.get("label", "Opcao"))}"',
                f'kind="{lua_escape(ch.get("kind", "reminder"))}"',
            ]
            if ch.get("target"):
                cp.append(f'target="{lua_escape(ch["target"])}"')
            if ch.get("amount") is not None:
                cp.append(f'amount={int(ch["amount"])}')
            if ch.get("desc"):
                cp.append(f'desc="{lua_escape(ch["desc"])}"')
            cp.extend(look_fields(ch))
            c_strs.append("{" + ",".join(cp) + "}")
        eparts.append("choices={" + ",".join(c_strs) + "}")
    return "{" + ",".join(eparts) + "}"


def sync_cards_db_lua_from_json() -> dict:
    """Regenera src/lua/00b_cards_db.lua diretamente do src/data/cards_db.json (incluindo revisoes manuais!)."""
    if not CARDS_DB_JSON_PATH.exists():
        return {}
    db = json.loads(CARDS_DB_JSON_PATH.read_text(encoding="utf-8"))
    lines = [
        "-- ============================================================================",
        "-- 00b_cards_db.lua — Compilado automaticamente de src/data/cards_db.json",
        "-- Edite pelo Revisor HTML (python scripts/card_reviewer.py) ou cards_db.json",
        "-- ============================================================================",
        "",
        "FS4 = FS4 or {}",
        "FS4.CardsDB = {",
    ]
    for guid in sorted(db.keys()):
        e = db[guid]
        parts = [f'nome="{lua_escape(e.get("nome", ""))}"', f'tipo="{lua_escape(e.get("tipo", "OUTRO"))}"']
        if e.get("subtipo"):
            parts.append(f'subtipo="{lua_escape(e["subtipo"])}"')
        if e.get("maldicaoAoMorrer"):
            parts.append(f'maldicaoAoMorrer="{lua_escape(e["maldicaoAoMorrer"])}"')
        if e.get("descricao"):
            parts.append(f'descricao="{lua_escape(e["descricao"])}"')
        if e.get("tipo") == "MONSTRO" and e.get("ataque") is not None:
            parts.append(f'ataque={int(e["ataque"])}')
        # Itens e Salas que podem ser atacados (Saco de Pancadas, Gus) levam os numeros da luta
        if e.get("tipo") in ("TESOURO", "SALA") and all(e.get(k) for k in ("vida", "rolagem", "ataque")):
            parts.extend(f"{k}={int(e[k])}" for k in ("vida", "rolagem", "ataque"))
        if isinstance(e.get("recompensas"), dict):
            r = e["recompensas"]
            rparts = [f"{k}={int(r[k])}" for k in ("moedas", "loots", "tesouros", "almas") if r.get(k)]
            if rparts:
                parts.append("recompensas={" + ",".join(rparts) + "}")
        eff_list = []
        if isinstance(e.get("efeitos"), list) and e["efeitos"]:
            eff_list = e["efeitos"]
        elif isinstance(e.get("efeito"), dict) and e["efeito"].get("trigger"):
            eff_list = [e["efeito"]]
        if eff_list:
            parts.append("efeitos={" + ",".join(serialize_effect_lua(ef) for ef in eff_list) + "}")
        lines.append(f'    ["{guid}"] = {{{", ".join(parts)}}},')
    lines.append("}")
    lines.append("")
    CARDS_DB_LUA_PATH.write_text("\n".join(lines), encoding="utf-8")
    return db


def missing_monsters_lua(base_lua: str, cards_db: dict) -> str:
    """Monstros do cards_db.json que a tabela MONSTROS do script base nao tem: sem ela, o jogo os trata como evento."""
    start = base_lua.index("MONSTROS = {")
    known = set(re.findall(r'\["(\w{6})"\]', base_lua[start:base_lua.index("\n}", start)]))
    lines = ["-- Monstros que faltam no cadastro do script base"]
    for guid, card in sorted(cards_db.items()):
        if card.get("tipo") == "MONSTRO" and guid not in known:
            lines.append(f'MONSTROS["{guid}"] = {{vida={card["vida"]}, rolagem={card["rolagem"]}, ataque={card["ataque"]}, almas={card.get("almas") or 0}}}')
    return "\n".join(lines) + "\n"


def build_per_color_xml_panels() -> str:
    """Gera paineis individuais (visibility='<Color>') de Morte e Draft de 3 Personagens para as 6 cores."""
    blocks = []
    for c in PLAYER_COLORS:
        def death_rows(kind: str, btn_class: str, handler: str, label: str) -> str:
            """Linhas 2 e 3 (botoes 6..15), escondidas ate o jogador ter tantas cartas."""
            rows = []
            for row in (2, 3):
                btns = "\n".join(
                    f'            <Button id="fs4_death_{kind}_{c}_{i}" active="false" class="{btn_class}" onClick="{handler}">'
                    f'<Text id="fs4_death_{kind}_txt_{c}_{i}" fontSize="11" color="#FFFFFF" raycastTarget="false">{label} {i}</Text></Button>'
                    for i in range(row * 5 - 4, row * 5 + 1)
                )
                rows.append(
                    f'        <HorizontalLayout id="fs4_death_{kind}row_{c}_{row}" active="false" preferredHeight="28" '
                    f'flexibleHeight="0" spacing="4" childForceExpandWidth="true">\n{btns}\n        </HorizontalLayout>'
                )
            return "\n".join(rows)

        item_rows = death_rows("item", "fs4BtnDanger", "FS4_UI_DeathDestroyItem", "Item")
        loot_rows = death_rows("loot", "fs4Btn", "FS4_UI_DeathDiscardLoot", "Loot")
        item_btns = "\n".join(
            f'            <Button id="fs4_death_item_{c}_{i}" active="false" class="fs4BtnDanger" onClick="FS4_UI_DeathDestroyItem">'
            f'<Text id="fs4_death_item_txt_{c}_{i}" fontSize="11" color="#FFFFFF" raycastTarget="false">Item {i}</Text></Button>'
            for i in range(1, 6)
        )
        loot_btns = "\n".join(
            f'            <Button id="fs4_death_loot_{c}_{i}" active="false" class="fs4Btn" onClick="FS4_UI_DeathDiscardLoot">'
            f'<Text id="fs4_death_loot_txt_{c}_{i}" fontSize="11" color="#FFFFFF" raycastTarget="false">Loot {i}</Text></Button>'
            for i in range(1, 6)
        )
        blocks.append(f"""<!-- Painel Individual de Penalidade de Morte ({c}) -->
<Panel id="fs4_death_panel_{c}"
       active="false"
       visibility="{c}"
       color="#241010F6"
       outline="#D63031E0"
       outlineSize="2 -2"
       rectAlignment="LowerCenter"
       offsetXY="0 135"
       width="600"
       height="216"
       allowDragging="true"
       returnToOriginalPositionWhenReleased="false">
    <VerticalLayout padding="10 10 8 8" spacing="5" childForceExpandHeight="false">
        <HorizontalLayout preferredHeight="24" flexibleHeight="0" spacing="6" childForceExpandWidth="false">
            <Text id="fs4_death_title_{c}" color="#FF7675" fontSize="13" fontStyle="Bold" flexibleWidth="1" alignment="MiddleLeft">PENALIDADE DE MORTE ({c})</Text>
            <Button id="fs4_death_ref_{c}" class="fs4BtnSubtle" preferredWidth="68" preferredHeight="22" onClick="FS4_UI_DeathRefresh">Atualizar</Button>
            <Button id="fs4_death_x_{c}" class="fs4BtnSubtle" preferredWidth="26" preferredHeight="22" onClick="FS4_UI_DeathClose">X</Button>
        </HorizontalLayout>
        <Text id="fs4_death_status_{c}" color="#F0E4E0" fontSize="12" preferredHeight="18" alignment="MiddleLeft">OK: Virado e -1c</Text>
        <Text color="#F4C542" fontSize="12" fontStyle="Bold" preferredHeight="16" alignment="MiddleLeft">1) Escolha 1 Item equipado para destruir:</Text>
        <HorizontalLayout preferredHeight="28" flexibleHeight="0" spacing="4" childForceExpandWidth="true">
            <Text id="fs4_death_noitems_{c}" active="false" color="#B8ADA3" fontSize="12" alignment="MiddleLeft">Nenhum item nao-eterno na mesa.</Text>
{item_btns}
        </HorizontalLayout>
{item_rows}
        <Text color="#56CCF2" fontSize="12" fontStyle="Bold" preferredHeight="16" alignment="MiddleLeft">2) Escolha 1 carta de Loot da sua mao para descartar:</Text>
        <HorizontalLayout preferredHeight="28" flexibleHeight="0" spacing="4" childForceExpandWidth="true">
            <Text id="fs4_death_noloots_{c}" active="false" color="#B8ADA3" fontSize="12" alignment="MiddleLeft">Nenhuma carta de Loot na mao.</Text>
{loot_btns}
        </HorizontalLayout>
{loot_rows}
        <HorizontalLayout preferredHeight="28" flexibleHeight="0" spacing="8" childForceExpandWidth="true">
            <Button id="fs4_death_end_{c}" class="fs4BtnPrimary" fontSize="12" onClick="FS4_UI_DeathEndTurn">Encerrar Turno (Morte)</Button>
            <Button id="fs4_death_done_{c}" class="fs4BtnSuccess" fontSize="12" onClick="FS4_UI_DeathClose">Concluir / Fechar</Button>
        </HorizontalLayout>
    </VerticalLayout>
</Panel>

<!-- Modal Individual de Escolha entre 3 Personagens Aleatorios ({c}) -->
<Panel id="fs4_draft_panel_{c}"
       active="false"
       visibility="{c}"
       color="#181322F6"
       outline="#C084FCE0"
       outlineSize="2 -2"
       rectAlignment="UpperCenter"
       offsetXY="0 -98"
       width="360"
       height="186"
       allowDragging="true"
       returnToOriginalPositionWhenReleased="false">
    <VerticalLayout padding="12 12 10 10" spacing="7" childForceExpandHeight="false">
        <HorizontalLayout preferredHeight="24" flexibleHeight="0" spacing="6" childForceExpandWidth="false">
            <Text color="#E0A8FF" fontSize="12" fontStyle="Bold" flexibleWidth="1" alignment="MiddleLeft">ESCOLHA 1 DOS 3 NA MESA (USE ALT)</Text>
            <Button id="fs4_draft_x_{c}" class="fs4BtnSubtle" preferredWidth="26" preferredHeight="24" onClick="FS4_UI_DraftClose">X</Button>
        </HorizontalLayout>
        <Button id="fs4_draft_opt_{c}_1" class="fs4BtnStack" preferredHeight="36" onClick="FS4_UI_DraftPick">
            <Text id="fs4_draft_txt_{c}_1" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 1</Text>
        </Button>
        <Button id="fs4_draft_opt_{c}_2" class="fs4BtnStack" preferredHeight="36" onClick="FS4_UI_DraftPick">
            <Text id="fs4_draft_txt_{c}_2" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 2</Text>
        </Button>
        <Button id="fs4_draft_opt_{c}_3" class="fs4BtnStack" preferredHeight="36" onClick="FS4_UI_DraftPick">
            <Text id="fs4_draft_txt_{c}_3" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 3</Text>
        </Button>
        <HorizontalLayout preferredHeight="28" flexibleHeight="0" spacing="8" childForceExpandWidth="true">
            <Button id="fs4_draft_reroll_{c}" class="fs4Btn" fontSize="12" onClick="FS4_UI_DraftReroll">Sortear Outros 3</Button>
            <Button id="fs4_draft_cancel_{c}" class="fs4BtnSubtle" fontSize="12" onClick="FS4_UI_DraftClose">Cancelar</Button>
        </HorizontalLayout>
    </VerticalLayout>
</Panel>

<!-- Modal Individual de Multipla Escolha de Carta ({c}) -->
<Panel id="fs4_choice_panel_{c}"
       active="false"
       visibility="{c}"
       color="#171C26F6"
       outline="#56CCF2E0"
       outlineSize="2 -2"
       rectAlignment="MiddleCenter"
       offsetXY="0 20"
       width="460"
       height="244"
       allowDragging="true"
       returnToOriginalPositionWhenReleased="false">
    <VerticalLayout padding="12 12 10 10" spacing="6" childForceExpandHeight="false">
        <HorizontalLayout preferredHeight="24" flexibleHeight="0" spacing="6" childForceExpandWidth="false">
            <Text id="fs4_choice_title_{c}" color="#56CCF2" fontSize="13" fontStyle="Bold" flexibleWidth="1" alignment="MiddleLeft">ESCOLHA UM EFEITO</Text>
            <Button id="fs4_choice_x_{c}" class="fs4BtnSubtle" preferredWidth="26" preferredHeight="24" onClick="FS4_UI_ChoiceClose">X</Button>
        </HorizontalLayout>
        <Button id="fs4_choice_btn_{c}_1" active="false" class="fs4BtnPrimary" preferredHeight="34" onClick="FS4_UI_ChoicePick">
            <Text id="fs4_choice_txt_{c}_1" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 1</Text>
        </Button>
        <Button id="fs4_choice_btn_{c}_2" active="false" class="fs4BtnPrimary" preferredHeight="34" onClick="FS4_UI_ChoicePick">
            <Text id="fs4_choice_txt_{c}_2" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 2</Text>
        </Button>
        <Button id="fs4_choice_btn_{c}_3" active="false" class="fs4BtnPrimary" preferredHeight="34" onClick="FS4_UI_ChoicePick">
            <Text id="fs4_choice_txt_{c}_3" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 3</Text>
        </Button>
        <Button id="fs4_choice_btn_{c}_4" active="false" class="fs4BtnPrimary" preferredHeight="34" onClick="FS4_UI_ChoicePick">
            <Text id="fs4_choice_txt_{c}_4" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Opcao 4</Text>
        </Button>
    </VerticalLayout>
</Panel>

<!-- Modal Individual de Escolha de Alvo: Monstro ou Jogador ({c}) -->
<Panel id="fs4_target_panel_{c}"
       active="false"
       visibility="{c}"
       color="#211614F6"
       outline="#F2994AE0"
       outlineSize="2 -2"
       rectAlignment="MiddleCenter"
       offsetXY="0 0"
       width="520"
       height="230"
       allowDragging="true"
       returnToOriginalPositionWhenReleased="false">
    <VerticalLayout padding="12 12 10 10" spacing="6" childForceExpandHeight="false">
        <HorizontalLayout preferredHeight="24" flexibleHeight="0" spacing="6" childForceExpandWidth="false">
            <Text id="fs4_target_title_{c}" color="#F4C542" fontSize="13" fontStyle="Bold" flexibleWidth="1" alignment="MiddleLeft">ESCOLHA O ALVO</Text>
            <Button id="fs4_target_x_{c}" class="fs4BtnSubtle" preferredWidth="26" preferredHeight="24" onClick="FS4_UI_TargetClose">X</Button>
        </HorizontalLayout>
        <Text color="#FF8A80" fontSize="12" fontStyle="Bold" preferredHeight="16" alignment="MiddleLeft">Monstros na mesa:</Text>
        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="4" childForceExpandWidth="true">
            <Text id="fs4_target_nomon_{c}" active="false" color="#B8ADA3" fontSize="12" alignment="MiddleLeft">Nenhum monstro disponivel.</Text>
            <Button id="fs4_target_m_{c}_1" active="false" class="fs4BtnDanger" onClick="FS4_UI_TargetPick"><Text id="fs4_target_m_txt_{c}_1" fontSize="11" color="#FFFFFF" raycastTarget="false">M1</Text></Button>
            <Button id="fs4_target_m_{c}_2" active="false" class="fs4BtnDanger" onClick="FS4_UI_TargetPick"><Text id="fs4_target_m_txt_{c}_2" fontSize="11" color="#FFFFFF" raycastTarget="false">M2</Text></Button>
            <Button id="fs4_target_m_{c}_3" active="false" class="fs4BtnDanger" onClick="FS4_UI_TargetPick"><Text id="fs4_target_m_txt_{c}_3" fontSize="11" color="#FFFFFF" raycastTarget="false">M3</Text></Button>
            <Button id="fs4_target_m_{c}_4" active="false" class="fs4BtnDanger" onClick="FS4_UI_TargetPick"><Text id="fs4_target_m_txt_{c}_4" fontSize="11" color="#FFFFFF" raycastTarget="false">M4</Text></Button>
            <Button id="fs4_target_m_{c}_5" active="false" class="fs4BtnDanger" onClick="FS4_UI_TargetPick"><Text id="fs4_target_m_txt_{c}_5" fontSize="11" color="#FFFFFF" raycastTarget="false">M5</Text></Button>
        </HorizontalLayout>
        <Text color="#56CCF2" fontSize="12" fontStyle="Bold" preferredHeight="16" alignment="MiddleLeft">Jogadores:</Text>
        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="4" childForceExpandWidth="true">
            <Button id="fs4_target_p_{c}_1" active="false" class="fs4Btn" onClick="FS4_UI_TargetPick"><Text id="fs4_target_p_txt_{c}_1" fontSize="11" color="#FFFFFF" raycastTarget="false">P1</Text></Button>
            <Button id="fs4_target_p_{c}_2" active="false" class="fs4Btn" onClick="FS4_UI_TargetPick"><Text id="fs4_target_p_txt_{c}_2" fontSize="11" color="#FFFFFF" raycastTarget="false">P2</Text></Button>
            <Button id="fs4_target_p_{c}_3" active="false" class="fs4Btn" onClick="FS4_UI_TargetPick"><Text id="fs4_target_p_txt_{c}_3" fontSize="11" color="#FFFFFF" raycastTarget="false">P3</Text></Button>
        </HorizontalLayout>
        <HorizontalLayout preferredHeight="30" flexibleHeight="0" spacing="4" childForceExpandWidth="true">
            <Button id="fs4_target_p_{c}_4" active="false" class="fs4Btn" onClick="FS4_UI_TargetPick"><Text id="fs4_target_p_txt_{c}_4" fontSize="11" color="#FFFFFF" raycastTarget="false">P4</Text></Button>
            <Button id="fs4_target_p_{c}_5" active="false" class="fs4Btn" onClick="FS4_UI_TargetPick"><Text id="fs4_target_p_txt_{c}_5" fontSize="11" color="#FFFFFF" raycastTarget="false">P5</Text></Button>
            <Button id="fs4_target_p_{c}_6" active="false" class="fs4Btn" onClick="FS4_UI_TargetPick"><Text id="fs4_target_p_txt_{c}_6" fontSize="11" color="#FFFFFF" raycastTarget="false">P6</Text></Button>
        </HorizontalLayout>
    </VerticalLayout>
</Panel>""")
    for c in PLAYER_COLORS:
        rows = "\n".join(f"""        <HorizontalLayout id="fs4_look_row_{c}_{i}" active="false" preferredHeight="28" flexibleHeight="0" spacing="4" childForceExpandWidth="false">
            <Button id="fs4_look_up_{c}_{i}" active="false" class="fs4Btn" preferredWidth="30" onClick="FS4_UI_LookMove">▲</Button>
            <Button id="fs4_look_down_{c}_{i}" active="false" class="fs4Btn" preferredWidth="30" onClick="FS4_UI_LookMove">▼</Button>
            <Text id="fs4_look_name_{c}_{i}" color="#FFFFFF" fontSize="13" flexibleWidth="1" alignment="MiddleLeft">Carta</Text>
            <Button id="fs4_look_dest_{c}_{i}" active="false" class="fs4BtnPrimary" preferredWidth="110" onClick="FS4_UI_LookDest"><Text id="fs4_look_dtxt_{c}_{i}" fontSize="12" fontStyle="Bold" color="#FFFFFF" raycastTarget="false">Topo</Text></Button>
        </HorizontalLayout>""" for i in range(1, 16))
        blocks.append(f"""<!-- Janela Individual de Olhar Cartas ({c}) -->
<Panel id="fs4_look_panel_{c}"
       active="false"
       visibility="{c}"
       color="#171C26F6"
       outline="#56CCF2E0"
       outlineSize="2 -2"
       rectAlignment="MiddleLeft"
       offsetXY="16 0"
       width="420"
       height="278"
       allowDragging="true"
       returnToOriginalPositionWhenReleased="false">
    <VerticalLayout padding="12 12 10 10" spacing="4" childForceExpandHeight="false">
        <Text id="fs4_look_title_{c}" color="#56CCF2" fontSize="13" fontStyle="Bold" preferredHeight="22" alignment="MiddleLeft">OLHAR CARTAS</Text>
        <Text id="fs4_look_hint_{c}" color="#B8ADA3" fontSize="12" preferredHeight="18" alignment="MiddleLeft">Olhe as cartas na mesa (ALT aumenta).</Text>
{rows}
        <Button id="fs4_look_ok_{c}" class="fs4BtnSuccess" preferredHeight="32" onClick="FS4_UI_LookConfirm">Pronto</Button>
    </VerticalLayout>
</Panel>""")
    return "\n\n".join(blocks)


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


def make_rulebook_side_table() -> dict:
    """Cria uma mesinha lateral de madeira fora das areas dos 6 jogadores para apoiar o Livro de Regras."""
    return {
        "GUID": "f40020",
        "Name": "BlockSquare",
        "Transform": {
            "posX": 45.0,
            "posY": 0.70,
            "posZ": 34.0,
            "rotX": 0.0,
            "rotY": 0.0,
            "rotZ": 0.0,
            "scaleX": 12.0,
            "scaleY": 1.4,
            "scaleZ": 14.5,
        },
        "Nickname": "Mesa do Livro de Regras",
        "Description": "Mesinha lateral exclusiva para o Extended Rulebook (nao atrapalha nenhum jogador).",
        "GMNotes": "FS4_RULEBOOK_TABLE",
        "AltLookAngle": {"x": 0.0, "y": 0.0, "z": 0.0},
        "ColorDiffuse": {"r": 0.22, "g": 0.14, "b": 0.10},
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
        "Tooltip": True,
        "GridProjection": False,
        "HideWhenFaceDown": False,
        "Hands": False,
        "LuaScript": "",
        "LuaScriptState": "",
        "XmlUI": "",
    }


def make_rulebook_prop() -> dict:
    """Cria o objeto nativo Custom_PDF do Extended Rulebook oficial na mesinha lateral do TTS (com < > e tela cheia)."""
    return {
        "GUID": "f40019",
        "Name": "Custom_PDF",
        "Transform": {
            "posX": 45.0,
            "posY": 1.50,
            "posZ": 34.0,
            "rotX": 0.0,
            "rotY": 180.0,
            "rotZ": 0.0,
            "scaleX": 4.6,
            "scaleY": 1.0,
            "scaleZ": 4.6,
        },
        "Nickname": "Four Souls — Extended Rulebook (Official)",
        "Description": "Extended Rulebook oficial (https://foursouls.com/rules/extended-rulebook/). Use < > nas bordas para virar paginas ou o icone no canto superior esquerdo para abrir em tela cheia.",
        "GMNotes": "",
        "AltLookAngle": {"x": 0.0, "y": 0.0, "z": 0.0},
        "ColorDiffuse": {"r": 1.0, "g": 1.0, "b": 1.0},
        "LayoutGroupSortIndex": 0,
        "Value": 0,
        "Locked": True,
        "Grid": True,
        "Snap": True,
        "IgnoreFoW": False,
        "MeasureMovement": False,
        "DragSelectable": True,
        "Autoraise": True,
        "Sticky": True,
        "Tooltip": True,
        "GridProjection": False,
        "HideWhenFaceDown": False,
        "Hands": False,
        "CustomPDF": {
            "PDFUrl": "https://raw.githubusercontent.com/Linsmar7/4souls-automated/main/assets/FourSouls_Extended_Rulebook.pdf",
            "PDFPassword": "",
            "PDFPage": 0,
            "PDFPageOffset": 0,
        },
        "LuaScript": "",
        "LuaScriptState": "",
        "XmlUI": "",
    }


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


def build(testlab: bool = False) -> Path:
    if not BASE_MOD_PATH.exists():
        raise FileNotFoundError(f"Mod base nao encontrado: {BASE_MOD_PATH}")

    with open(BASE_MOD_PATH, "r", encoding="utf-8-sig") as f:
        mod_data = json.load(f)

    # Sincroniza 00b_cards_db.lua direto do cards_db.json (respeitando todas as revisoes manuais!)
    cards_db = sync_cards_db_lua_from_json()

    # Carrega, expande paineis individuais por cor e valida XML UI
    xml_raw = SRC_XML_PATH.read_text(encoding="utf-8").strip()
    xml_text = xml_raw.replace("<!-- __FS4_PER_COLOR_PANELS__ -->", build_per_color_xml_panels())
    if testlab:
        xml_text = xml_text + "\n\n" + build_testlab_xml_panel()
    validate_xml(xml_text)

    # Carrega modulos Lua em ordem alfabetica
    lua_files = sorted(glob.glob(str(SRC_LUA_DIR / "*.lua")))
    if not lua_files:
        raise RuntimeError(f"Nenhum modulo Lua encontrado em {SRC_LUA_DIR}")
    if testlab and TESTLAB_LUA_PATH.exists():
        lua_files.append(str(TESTLAB_LUA_PATH))

    base_lua = mod_data.get("LuaScript", "").replace("\r\n", "\n").rstrip()
    chunks = [
        base_lua,
        "\n\n-- ============================================================================",
        "-- FOUR SOULS PT-BR AUTOMATED — MODULOS INJETADOS PELO BUILD",
        "-- ============================================================================\n",
        missing_monsters_lua(base_lua, cards_db),
    ]
    for lf in lua_files:
        p = Path(lf)
        chunks.append(f"-- >>> BEGIN {p.name}")
        chunks.append(p.read_text(encoding="utf-8").replace("\r\n", "\n").strip())
        chunks.append(f"-- <<< END {p.name}\n")

    mod_data["LuaScript"] = "\n".join(chunks)
    mod_data["XmlUI"] = xml_text
    if testlab:
        mod_data["SaveName"] = "The Binding of Isaac: Four Souls | PT-BR TESTLAB (Bots & QA)"
        mod_data["GameMode"] = "Four Souls PT-BR | QA TestLab"
    else:
        mod_data["SaveName"] = "The Binding of Isaac: Four Souls | PT-BR Automated (WIP)"
        mod_data["GameMode"] = "Four Souls PT-BR | Automated (WIP)"

    # Aplica patches nos objetos contadores
    moedas_patch = PATCH_MOEDAS_PATH.read_text(encoding="utf-8")
    vida_player_patch = PATCH_VIDA_PLAYER_PATH.read_text(encoding="utf-8")
    vida_monstro_patch = PATCH_VIDA_MONSTRO_PATH.read_text(encoding="utf-8")

    ataque_patch = PATCH_ATAQUE_PATH.read_text(encoding="utf-8")
    ataques_patched = 0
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
        elif nick == "Ataque" and lua.strip():
            obj["LuaScript"] = patch_vida_monstro_script(lua, ataque_patch)
            ataques_patched += 1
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
    if ataques_patched != 6:
        raise RuntimeError(f"Esperado 6 contadores de Ataque, encontrados: {ataques_patched}")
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

    # Injeta a mesinha lateral e o objeto nativo Custom_PDF (Extended Rulebook oficial) fora das areas dos jogadores!
    if "f40020" not in existing_guids:
        mod_data["ObjectStates"].append(make_rulebook_side_table())
        existing_guids.add("f40020")
    if "f40019" not in existing_guids:
        mod_data["ObjectStates"].append(make_rulebook_prop())
        existing_guids.add("f40019")

    # Injeta Nickname, Description e Tags reais nas 742 cartas a partir de src/data/cards_db.json
    cards_named = 0
    if cards_db:
        def enrich_cards(obj):
            nonlocal cards_named
            if obj.get("Name") in ("Card", "CardCustom"):
                g = obj.get("GUID")
                entry = cards_db.get(g)
                if entry:
                    if entry.get("nome"):
                        obj["Nickname"] = entry["nome"]
                        cards_named += 1
                    if entry.get("descricao"):
                        obj["Description"] = entry["descricao"]
                    if entry.get("tags"):
                        existing_tags = set(obj.get("Tags") or [])
                        obj["Tags"] = sorted(existing_tags | set(entry["tags"]))
            for child in obj.get("ContainedObjects", []):
                enrich_cards(child)

        for o in mod_data.get("ObjectStates", []):
            enrich_cards(o)

    target_out = TESTLAB_OUTPUT_PATH if testlab else OUTPUT_PATH
    DIST_DIR.mkdir(parents=True, exist_ok=True)
    with open(target_out, "w", encoding="utf-8") as f:
        json.dump(mod_data, f, ensure_ascii=False, indent=2)

    print(f"[BUILD OK] Gerado: {target_out}")
    print(f"  - Modulos Lua agrupados: {len(lua_files)}")
    print(f"  - Global Lua total: {len(mod_data['LuaScript']):,} chars")
    print(f"  - Global XmlUI total: {len(mod_data['XmlUI']):,} chars (XML valido)")
    print(f"  - Cartas enriquecidas com Nickname + Tags: {cards_named}")
    print(f"  - Contadores Moedas atualizados: {moedas_patched}")
    print(f"  - Contadores Vida (Jogadores) atualizados: {vidas_patched}")
    print(f"  - Contadores Vida do Monstro atualizados: {monstros_patched}")
    print(f"  - Lancadores de Dados conectados a Pilha: {lancadores_patched} (+ {rolagem_patched} Rolagem do Monstro)")
    print(f"  - Ancoras de botoes 3D injetadas na mesa: {anchors_added}")
    return target_out


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Four Souls PT-BR Automated mod for TTS")
    parser.add_argument("--copy-to-tts", action="store_true", help="Copia o save gerado direto para a pasta Saves do TTS")
    parser.add_argument("--copy-only", action="store_true", help="Apenas copia o save ja compilado em dist/ para a pasta Saves do TTS")
    parser.add_argument("--testlab", action="store_true", help="Compila o save de Laboratorio QA (com Bots e Dado Forcado)")
    parser.add_argument("--tts-saves", type=str, default=None, help="Caminho explicito da pasta Saves do TTS")
    args = parser.parse_args()

    out_filename = TESTLAB_FILENAME if args.testlab else OUTPUT_FILENAME
    out_path = (TESTLAB_OUTPUT_PATH if args.testlab else OUTPUT_PATH) if args.copy_only else build(testlab=args.testlab)

    if args.copy_to_tts or args.copy_only or args.tts_saves:
        target_dir = Path(args.tts_saves) if args.tts_saves else detect_tts_saves_dir()
        if not target_dir or not target_dir.exists():
            print("[AVISO] Nao foi possivel localizar automaticamente a pasta Saves do Tabletop Simulator.", file=sys.stderr)
            print("        Informe manualmente com: python scripts/build_mod.py --tts-saves \"CAMINHO\"", file=sys.stderr)
            return 2

        dest = target_dir / out_filename
        shutil.copy2(out_path, dest)
        print(f"[COPIA OK] Copiado para o TTS: {dest}")

        # Marca todas as cartas revisadas (sem notas pendentes) como PRONTO (enviadaTTS = True) no cards_db.json
        if CARDS_DB_JSON_PATH.exists():
            db = json.loads(CARDS_DB_JSON_PATH.read_text(encoding="utf-8"))
            marked = 0
            for entry in db.values():
                if entry.get("revisada") and not (entry.get("notas") or "").strip():
                    if not entry.get("enviadaTTS"):
                        entry["enviadaTTS"] = True
                        marked += 1
            if marked > 0:
                CARDS_DB_JSON_PATH.write_text(
                    json.dumps(db, ensure_ascii=False, indent=2, sort_keys=True),
                    encoding="utf-8",
                )
            total_ready = sum(1 for e in db.values() if e.get("enviadaTTS"))
            print(f"[STATUS PRONTO] {total_ready} carta(s) marcadas como PRONTO (enviadas pro TTS).")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
