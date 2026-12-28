#!/usr/bin/env python3
"""
Servidor web local para revisar e editar todas as 742 cartas do Four Souls PT-BR
vendo a imagem real recortada do sprite sheet do TTS, salvando direto em src/data/cards_db.json.
Inclui integracao opcional com Ollama Vision (ex: qwen2.5-vl) para revisao em lote por IA!

Uso:
  python scripts/card_reviewer.py
  (abre http://127.0.0.1:8765 no navegador)
"""

import base64
import hashlib
import io
import json
import re
import subprocess
import sys
import threading
import urllib.error
import urllib.request
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

try:
    from PIL import Image
except ImportError:
    Image = None

ROOT = Path(__file__).resolve().parent.parent
PT_MOD = ROOT / "reference" / "3832076756.json"
CARDS_DB_PATH = ROOT / "src" / "data" / "cards_db.json"
HTML_PATH = ROOT / "tools" / "card_reviewer.html"
SPRITE_CACHE_DIR = ROOT / ".cache" / "sprites"
PORT = 8765
OLLAMA_URL = "http://127.0.0.1:11434"
DEFAULT_OLLAMA_MODEL = "huihui_ai/qwen2.5-vl-abliterated:7b"

DB_LOCK = threading.Lock()
BATCH_LOCK = threading.Lock()
BATCH_STATE = {
    "running": False,
    "stopRequested": False,
    "total": 0,
    "done": 0,
    "currentGuid": None,
    "currentName": "",
    "model": DEFAULT_OLLAMA_MODEL,
    "errors": [],
    "lastDoneGuid": None,
}

VALID_TIPOS = {
    "LOOT", "MONSTRO", "EVENTO_MONSTRO", "MALDICAO",
    "TESOURO", "SALA", "PERSONAGEM", "ITEM_INICIAL", "ALMA_BONUS",
}
VALID_SUBTIPOS = {
    "", "PASSIVO", "ATIVO", "PAGO", "USO_UNICO", "ALMA", "MOEDA",
    "BOMBA", "TRINKET", "TAROT", "RUNA", "PILULA", "CORACAO",
    "CANCELAR", "DADO", "BATERIA",
}
VALID_TAGS = {"Eternal", "Guppy", "M_CURSE", "M_BOSS", "L_TRINKET", "Bomb", "Pill"}
DECK_DEFAULT_TIPO = {
    "Loots": "LOOT",
    "Monstros": "MONSTRO",
    "Tesouros": "TESOURO",
    "Salas": "SALA",
    "Personagens": "PERSONAGEM",
    "Souls": "ALMA_BONUS",
}


def extract_sprite_metadata() -> dict:
    """Le reference/3832076756.json e extrai FaceURL, NumWidth, NumHeight, idx e deck para cada GUID."""
    with open(PT_MOD, "r", encoding="utf-8-sig") as f:
        pt = json.load(f)

    meta = {}

    def walk(obj, deck_name="Mesa", parent_cd=None):
        cd = {}
        if parent_cd:
            cd.update(parent_cd)
        if isinstance(obj.get("CustomDeck"), dict):
            cd.update(obj["CustomDeck"])

        name = obj.get("Name", "")
        nick = obj.get("Nickname", "")
        if name in ("Deck", "DeckCustom", "Custom_Model_Bag") and nick:
            deck_name = nick

        if name in ("Card", "CardCustom"):
            guid = obj.get("GUID")
            cid = obj.get("CardID", 0)
            sheet_id = str(cid // 100)
            idx = cid % 100
            sheet = cd.get(sheet_id, {})
            meta[guid] = {
                "guid": guid,
                "deck": deck_name,
                "cardId": cid,
                "sheetId": sheet_id,
                "idx": idx,
                "faceUrl": sheet.get("FaceURL", ""),
                "backUrl": sheet.get("BackURL", ""),
                "numWidth": sheet.get("NumWidth", 1),
                "numHeight": sheet.get("NumHeight", 1),
            }

        for child in obj.get("ContainedObjects", []):
            walk(child, deck_name, cd)

    for o in pt.get("ObjectStates", []):
        walk(o)

    return meta


SPRITE_META = extract_sprite_metadata()


def load_db() -> dict:
    with DB_LOCK:
        if CARDS_DB_PATH.exists():
            return json.loads(CARDS_DB_PATH.read_text(encoding="utf-8"))
        return {}


def save_db(db: dict) -> None:
    with DB_LOCK:
        CARDS_DB_PATH.parent.mkdir(parents=True, exist_ok=True)
        CARDS_DB_PATH.write_text(
            json.dumps(db, ensure_ascii=False, indent=2, sort_keys=True),
            encoding="utf-8",
        )


def check_ollama_status() -> dict:
    try:
        req = urllib.request.Request(f"{OLLAMA_URL}/api/tags", method="GET")
        with urllib.request.urlopen(req, timeout=2.5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            models = [m.get("name", "") for m in data.get("models", []) if m.get("name")]
            chosen = DEFAULT_OLLAMA_MODEL if DEFAULT_OLLAMA_MODEL in models else (models[0] if models else DEFAULT_OLLAMA_MODEL)
            return {"ok": True, "online": True, "models": models, "defaultModel": chosen, "hasPillow": Image is not None}
    except Exception as exc:
        return {
            "ok": True,
            "online": False,
            "models": [],
            "defaultModel": DEFAULT_OLLAMA_MODEL,
            "hasPillow": Image is not None,
            "error": str(exc),
        }


def crop_card_to_base64(guid: str) -> str:
    if Image is None:
        raise RuntimeError("Biblioteca Pillow (PIL) nao instalada.")
    sp = SPRITE_META.get(guid)
    if not sp or not sp.get("faceUrl"):
        raise RuntimeError(f"Sprite nao encontrado para GUID {guid}")

    SPRITE_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    url = sp["faceUrl"]
    cache_key = hashlib.sha1(url.encode("utf-8")).hexdigest()
    cache_path = SPRITE_CACHE_DIR / f"{cache_key}.img"

    if not cache_path.exists():
        req = urllib.request.Request(url, headers={"User-Agent": "FourSoulsReviewer/1.0"})
        with urllib.request.urlopen(req, timeout=30) as resp:
            cache_path.write_bytes(resp.read())

    with Image.open(cache_path) as sheet:
        cols = max(1, int(sp.get("numWidth") or 1))
        rows = max(1, int(sp.get("numHeight") or 1))
        idx = int(sp.get("idx") or 0)
        col = idx % cols
        row = idx // cols
        w, h = sheet.size
        cell_w = w / cols
        cell_h = h / rows
        box = (
            int(round(col * cell_w)),
            int(round(row * cell_h)),
            int(round((col + 1) * cell_w)),
            int(round((row + 1) * cell_h)),
        )
        card_img = sheet.crop(box).convert("RGB")
        max_dim = 768
        if max(card_img.size) > max_dim:
            card_img.thumbnail((max_dim, max_dim))
        buf = io.BytesIO()
        card_img.save(buf, format="JPEG", quality=88)
        return base64.b64encode(buf.getvalue()).decode("ascii")


def build_ai_prompt(deck_name: str) -> str:
    default_tipo = DECK_DEFAULT_TIPO.get(deck_name, "TESOURO")
    return f"""Você está analisando uma carta em PORTUGUÊS (PT-BR) do jogo de tabuleiro "The Binding of Isaac: Four Souls".
Baralho de origem desta carta: "{deck_name}" (tipo provável: "{default_tipo}").

Leia com MUITA atenção o título, o texto completo em português, os ícones/atributos e as recompensas na imagem da carta.
Responda APENAS com um objeto JSON válido (sem markdown, sem explicação fora do JSON) usando exatamente esta estrutura:
{{
  "nome": "Nome exato em PT-BR como aparece no topo da carta",
  "tipo": "LOOT | MONSTRO | EVENTO_MONSTRO | MALDICAO | TESOURO | SALA | PERSONAGEM | ITEM_INICIAL | ALMA_BONUS",
  "subtipo": "PASSIVO | ATIVO | PAGO | USO_UNICO | TRINKET | PILULA | BOMBA | MOEDA | '' (vazio se nao se aplicar)",
  "descricao": "Texto completo de efeito/regras exatamente como esta escrito em PT-BR na carta (nao invente texto)",
  "vida": null ou numero inteiro (apenas para MONSTRO ou PERSONAGEM),
  "rolagem": null ou numero inteiro 1-6 (valor do dado+ para acertar o MONSTRO),
  "ataque": null ou numero inteiro (dano/ATK de MONSTRO ou PERSONAGEM),
  "almas": null ou numero inteiro (quantas almas a carta vale, ex 1 ou 2 em chefes/almas bonus),
  "recompensas": {{
    "moedas": 0,
    "loots": 0,
    "tesouros": 0,
    "almas": 0
  }},
  "tags": ["Eternal", "Guppy", "M_CURSE", "M_BOSS", "L_TRINKET"],
  "efeitos": [
    {{
      "mode": "simple",
      "trigger": "onResolve | onActivate | onTurnStart | onTurnEnd | onMonsterKilled | onAnyMonsterDeath | onCombatDamageTaken | onMissedAttackRoll | onItemActivated | onPlayerDeath | onOtherPlayerDeath | onTakeDamage | onDestroyed | passive",
      "kind": "gainCoins | loseCoins | stealCoins | doubleCoins | drawLoot | gainTreasure | dealDamage | damageSelf | damageCombatMonster | damageAllMonsters | damageAllPlayers | preventDamage | healPlayer | addTempLife | rechargeChosenItem | rechargeAll | destroyChosenItem | rerollItem | extraLootPlay | extraShopBuy | extraAttack | shopDiscount | combatRollBonus | firstRollOfTurnBonus | firstAttackDamageBonus | attackerNextRollPenalty | cancelNextOnStack | rerollNextOnStack | reminder",
      "target": "self | chooseMonsterOrPlayer | chooseMonster | choosePlayer | chooseOtherPlayer | activePlayer | allPlayers | otherPlayers | combatMonster",
      "amount": 1,
      "desc": "Resumo curto do efeito"
    }}
  ],
  "notas": "Se a carta tiver alguma regra especifica/complexa que nao caiba perfeitamente nos efeitos acima, escreva a regra aqui para automacao manual depois; caso contrario deixe string vazia ''"
}}

Regras importantes:
- FORMATACAO DE TEXTO: Mesmo que a fonte da carta esteja toda em MAIUSCULAS, escreva "nome" em Capitalizacao Normal PT-BR (ex: "Alma de Inveja", "Rei dos Mendingos", "III. A Imperatriz") e "descricao" em frase normal (maiuscula so no inicio de frases, ex: "Ganhe 1c. Cada vez que voce morrer..."). NUNCA devolva texto inteiro em CAPS LOCK!
- Para MONSTROS: se a carta NAO tiver Vida/Rolagem/Ataque (ex: bau, armadilha, evento), use tipo="EVENTO_MONSTRO". Se for uma Maldicao ("Maldicao!" / "Curse"), use tipo="MALDICAO" e inclua "M_CURSE" em tags.
- Para TESOUROS: borda dourada = subtipo "ATIVO" (tem seta de virar), borda prata = subtipo "PASSIVO", simbolo de moedas ($) = subtipo "PAGO".
- Para PERSONAGENS/ITENS INICIAIS com simbolo de infinito (Eterno): inclua "Eternal" em tags.
- Se um efeito for simples e direto (ex: "+1c no inicio do turno", "+1 ataque", "ganhe 2 loots"), coloque em "efeitos" E deixe "notas" vazio "".
- Se a carta tiver regra especifica/complexa que precise de automacao manual, preencha "notas" com EXATAMENTE o mesmo texto da "descricao" (copie a descricao identica para "notas").
- NUNCA invente numeros que nao estao na carta. Se nao tiver certeza de um numero, deixe null."""


def call_ollama_review(guid: str, model: str) -> dict:
    sp = SPRITE_META.get(guid, {})
    deck_name = sp.get("deck", "Mesa")
    img_b64 = crop_card_to_base64(guid)
    prompt = build_ai_prompt(deck_name)

    payload = {
        "model": model,
        "stream": False,
        "format": "json",
        "options": {"temperature": 0.15},
        "messages": [
            {
                "role": "user",
                "content": prompt,
                "images": [img_b64],
            }
        ],
    }

    req = urllib.request.Request(
        f"{OLLAMA_URL}/api/chat",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=180) as resp:
        raw = json.loads(resp.read().decode("utf-8"))

    content = (raw.get("message") or {}).get("content", "").strip()
    if not content:
        raise RuntimeError("Resposta vazia do Ollama")

    # Remove eventuais blocos ```json caso o modelo ignore format=json
    if content.startswith("```"):
        content = content.split("\n", 1)[-1]
        if content.endswith("```"):
            content = content[:-3].strip()

    parsed = json.loads(content)
    return sanitize_ai_card(guid, parsed, deck_name)


PT_LOWER_WORDS = {
    "a", "as", "o", "os", "e", "ou", "de", "da", "do", "das", "dos",
    "em", "no", "na", "nos", "nas", "por", "para", "pra", "com", "sem",
    "ao", "aos", "à", "às", "um", "uma", "uns", "umas", "que", "se", "sob", "sobre",
}
KEEP_UPPER_TOKENS = {
    "HP", "ATK", "AAA", "D4", "D6", "D8", "D10", "D12", "D20", "D100",
    "PHD", "SMB", "TNT", "RNG", "XP",
    "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
    "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX", "XXI",
}


def _is_mostly_upper(text: str) -> bool:
    letters = [ch for ch in text if ch.isalpha()]
    if len(letters) < 3:
        return False
    upper = sum(1 for ch in letters if ch.isupper())
    return (upper / len(letters)) >= 0.70


def normalize_pt_title(text: str) -> str:
    text = text.strip()
    if not text or not _is_mostly_upper(text):
        return text
    words = text.split()
    out = []
    for i, w in enumerate(words):
        core = re.sub(r"^[^A-Za-zÀ-ÿ0-9]+|[^A-Za-zÀ-ÿ0-9]+$", "", w)
        if core.upper() in KEEP_UPPER_TOKENS:
            out.append(w.upper())
        elif i > 0 and not words[i - 1].endswith(".") and core.lower() in PT_LOWER_WORDS:
            out.append(w.lower())
        else:
            # Capitaliza primeira letra alfabetica preservando pontuacao inicial
            chars = list(w.lower())
            for idx, ch in enumerate(chars):
                if ch.isalpha():
                    chars[idx] = ch.upper()
                    break
            out.append("".join(chars))
    return " ".join(out)


def normalize_pt_sentence(text: str) -> str:
    text = text.strip()
    if not text or not _is_mostly_upper(text):
        return text
    low = text.lower()
    # Capitaliza inicio de texto, inicio de linha e apos . ! ?
    res = []
    cap_next = True
    for ch in low:
        if cap_next and ch.isalpha():
            res.append(ch.upper())
            cap_next = False
        else:
            res.append(ch)
            if ch in ".!?\n":
                cap_next = True
            elif not ch.isspace() and ch not in "-•:(\"'" and ch.isdigit():
                # Ex: "1-2: ganhe" -> mantem cap_next apos ':' abaixo
                pass
            elif ch == ":":
                cap_next = True
    out = "".join(res)
    # Restaura siglas comuns (HP, ATK, D6, etc.)
    for tok in ("HP", "ATK", "D4", "D6", "D8", "D10", "D12", "D20", "D100", "TNT"):
        out = re.sub(rf"\b{tok.lower()}\b", tok, out)
    return out


def _to_int_or_none(v):
    if v is None or v == "" or isinstance(v, bool):
        return None
    try:
        return int(v)
    except Exception:
        return None


def sanitize_ai_card(guid: str, parsed: dict, deck_name: str) -> dict:
    db = load_db()
    existing = dict(db.get(guid, {}))

    nome = normalize_pt_title(str(parsed.get("nome") or existing.get("nome") or ""))
    tipo = str(parsed.get("tipo") or existing.get("tipo") or DECK_DEFAULT_TIPO.get(deck_name, "TESOURO")).upper().strip()
    if tipo not in VALID_TIPOS:
        tipo = DECK_DEFAULT_TIPO.get(deck_name, "TESOURO")

    subtipo = str(parsed.get("subtipo") or "").upper().strip()
    if subtipo not in VALID_SUBTIPOS:
        subtipo = ""

    existing["nome"] = nome
    existing["tipo"] = tipo
    if subtipo:
        existing["subtipo"] = subtipo
    else:
        existing.pop("subtipo", None)

    desc = normalize_pt_sentence(str(parsed.get("descricao") or ""))
    if desc:
        existing["descricao"] = desc

    notas = str(parsed.get("notas") or "").strip()
    if notas:
        # Regra: se tiver notas de automacao, usa exatamente o texto da descricao!
        existing["notas"] = desc if desc else normalize_pt_sentence(notas)
    else:
        existing.pop("notas", None)

    for k in ("vida", "rolagem", "ataque", "almas"):
        val = _to_int_or_none(parsed.get(k))
        # Personagens nao usam rolagem; cartas que nao sao Monstro/Personagem nao usam vida/ataque/rolagem
        if k == "rolagem" and tipo != "MONSTRO":
            existing.pop(k, None)
        elif k in ("vida", "ataque") and tipo not in ("MONSTRO", "PERSONAGEM"):
            existing.pop(k, None)
        elif k == "almas" and tipo not in ("MONSTRO", "ALMA_BONUS", "LOOT"):
            existing.pop(k, None)
        elif val is not None and val >= 0:
            existing[k] = val
        else:
            existing.pop(k, None)

    rew_in = parsed.get("recompensas")
    if tipo == "MONSTRO" and isinstance(rew_in, dict):
        rew = {}
        for rk in ("moedas", "loots", "tesouros", "almas"):
            rv = _to_int_or_none(rew_in.get(rk))
            if rv is not None and rv > 0:
                rew[rk] = rv
        if rew:
            existing["recompensas"] = rew
        else:
            existing.pop("recompensas", None)
    else:
        existing.pop("recompensas", None)

    # Preserva tags estruturais existentes e adiciona tags validas sugeridas pela IA
    tags = set(existing.get("tags") or [])
    if isinstance(parsed.get("tags"), list):
        for t in parsed["tags"]:
            ts = str(t).strip()
            if ts in VALID_TAGS:
                tags.add(ts)
    existing["tags"] = sorted(tags)

    # Efeitos validos sugeridos pela IA
    efeitos_out = []
    if isinstance(parsed.get("efeitos"), list):
        for ef in parsed["efeitos"]:
            if not isinstance(ef, dict):
                continue
            trig = str(ef.get("trigger") or "").strip()
            kind = str(ef.get("kind") or "").strip()
            mode = str(ef.get("mode") or "simple").strip()
            if not trig:
                continue
            if mode == "simple" and kind:
                efeitos_out.append({
                    "mode": "simple",
                    "trigger": trig,
                    "kind": kind,
                    "target": str(ef.get("target") or "self").strip(),
                    "amount": _to_int_or_none(ef.get("amount")) or 1,
                    "desc": str(ef.get("desc") or "").strip(),
                })
    if efeitos_out:
        existing["efeitos"] = efeitos_out
    else:
        existing.pop("efeitos", None)

    # Marca como revisado por IA (bolinha laranja), aguardando confirmacao humana!
    existing["revisadoIA"] = True
    existing["revisada"] = False
    existing.pop("enviadaTTS", None)

    db[guid] = existing
    save_db(db)
    return existing


def run_batch_worker(guids: list, model: str):
    try:
        for guid in guids:
            with BATCH_LOCK:
                if BATCH_STATE["stopRequested"]:
                    break
                BATCH_STATE["currentGuid"] = guid
                BATCH_STATE["currentName"] = SPRITE_META.get(guid, {}).get("deck", "") + f" #{guid}"

            try:
                entry = call_ollama_review(guid, model)
                with BATCH_LOCK:
                    BATCH_STATE["done"] += 1
                    BATCH_STATE["lastDoneGuid"] = guid
                    BATCH_STATE["currentName"] = entry.get("nome") or f"#{guid}"
            except Exception as exc:
                with BATCH_LOCK:
                    BATCH_STATE["done"] += 1
                    BATCH_STATE["errors"].append(f"#{guid}: {exc}")
    finally:
        with BATCH_LOCK:
            BATCH_STATE["running"] = False
            BATCH_STATE["stopRequested"] = False
            BATCH_STATE["currentGuid"] = None


class ReviewerHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def _send_json(self, payload, status=200):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path in ("/", "/index.html"):
            html = HTML_PATH.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(html)))
            self.end_headers()
            self.wfile.write(html)
            return

        if parsed.path == "/api/cards":
            db = load_db()
            items = []
            all_guids = sorted(set(SPRITE_META.keys()) | set(db.keys()))
            for guid in all_guids:
                m = SPRITE_META.get(guid, {"guid": guid, "deck": "Outro", "cardId": 0, "idx": 0, "faceUrl": "", "numWidth": 1, "numHeight": 1})
                entry = db.get(guid, {"nome": "", "tipo": "OUTRO", "tags": []})
                items.append({"guid": guid, "sprite": m, "data": entry})
            items.sort(key=lambda x: (x["sprite"].get("deck", ""), x["sprite"].get("sheetId", ""), x["sprite"].get("idx", 0)))
            self._send_json({"ok": True, "count": len(items), "cards": items})
            return

        if parsed.path == "/api/ollama/status":
            self._send_json(check_ollama_status())
            return

        if parsed.path == "/api/ai/batch/status":
            with BATCH_LOCK:
                self._send_json({"ok": True, **BATCH_STATE})
            return

        self.send_error(404)

    def do_POST(self):
        parsed = urlparse(self.path)
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length) if length > 0 else b"{}"

        if parsed.path == "/api/card":
            try:
                body = json.loads(raw.decode("utf-8"))
                guid = body.get("guid")
                card_data = body.get("data")
                if not guid or not isinstance(card_data, dict):
                    self._send_json({"ok": False, "error": "Payload invalido"}, 400)
                    return
                db = load_db()
                db[guid] = card_data
                save_db(db)
                self._send_json({"ok": True, "guid": guid})
            except Exception as exc:
                self._send_json({"ok": False, "error": str(exc)}, 500)
            return

        if parsed.path == "/api/cards/bulk":
            try:
                body = json.loads(raw.decode("utf-8"))
                guids = body.get("guids") or []
                patch = body.get("patch") or {}
                if not isinstance(guids, list) or not guids or not isinstance(patch, dict):
                    self._send_json({"ok": False, "error": "Payload invalido"}, 400)
                    return
                db = load_db()
                updated = 0
                for g in guids:
                    entry = dict(db.get(g, {"nome": "", "tipo": "OUTRO", "tags": []}))
                    if patch.get("tipo"):
                        entry["tipo"] = patch["tipo"]
                    if patch.get("subtipo") is not None and patch.get("subtipo") != "__KEEP__":
                        if patch["subtipo"]:
                            entry["subtipo"] = patch["subtipo"]
                        else:
                            entry.pop("subtipo", None)
                    if patch.get("maldicaoAoMorrer") is not None and patch.get("maldicaoAoMorrer") != "__KEEP__":
                        if patch["maldicaoAoMorrer"]:
                            entry["maldicaoAoMorrer"] = patch["maldicaoAoMorrer"]
                        else:
                            entry.pop("maldicaoAoMorrer", None)
                    if isinstance(patch.get("addTags"), list) and patch["addTags"]:
                        entry["tags"] = sorted(set(entry.get("tags") or []) | set(patch["addTags"]))
                    if isinstance(patch.get("removeTags"), list) and patch["removeTags"]:
                        entry["tags"] = sorted(set(entry.get("tags") or []) - set(patch["removeTags"]))
                    if patch.get("descricao"):
                        entry["descricao"] = patch["descricao"]
                    if patch.get("clearNotas"):
                        entry.pop("notas", None)
                    elif patch.get("copyDescToNotas"):
                        if entry.get("descricao"):
                            entry["notas"] = entry["descricao"]
                    elif patch.get("notas"):
                        entry["notas"] = patch["notas"]
                    if patch.get("clearMonsterFields"):
                        entry.pop("recompensas", None)
                        entry.pop("rolagem", None)
                    if patch.get("addEffect") and isinstance(patch["addEffect"], dict):
                        effs = list(entry.get("efeitos") or [])
                        effs.append(patch["addEffect"])
                        entry["efeitos"] = effs
                    if patch.get("markReviewed"):
                        entry["revisada"] = True
                        entry.pop("revisadoIA", None)
                    entry.pop("enviadaTTS", None)
                    db[g] = entry
                    updated += 1
                save_db(db)
                self._send_json({"ok": True, "updated": updated})
            except Exception as exc:
                self._send_json({"ok": False, "error": str(exc)}, 500)
            return

        if parsed.path == "/api/ai/review-one":
            try:
                body = json.loads(raw.decode("utf-8"))
                guid = body.get("guid")
                model = body.get("model") or DEFAULT_OLLAMA_MODEL
                if not guid:
                    self._send_json({"ok": False, "error": "GUID obrigatorio"}, 400)
                    return
                entry = call_ollama_review(guid, model)
                self._send_json({"ok": True, "guid": guid, "data": entry})
            except Exception as exc:
                self._send_json({"ok": False, "error": str(exc)}, 500)
            return

        if parsed.path == "/api/ai/batch/start":
            try:
                body = json.loads(raw.decode("utf-8"))
                guids = body.get("guids") or []
                model = body.get("model") or DEFAULT_OLLAMA_MODEL
                if not isinstance(guids, list) or len(guids) == 0:
                    self._send_json({"ok": False, "error": "Nenhuma carta selecionada para o lote."}, 400)
                    return
                with BATCH_LOCK:
                    if BATCH_STATE["running"]:
                        self._send_json({"ok": False, "error": "Ja existe um lote IA em andamento."}, 409)
                        return
                    BATCH_STATE.update({
                        "running": True,
                        "stopRequested": False,
                        "total": len(guids),
                        "done": 0,
                        "currentGuid": guids[0],
                        "currentName": "",
                        "model": model,
                        "errors": [],
                        "lastDoneGuid": None,
                    })
                t = threading.Thread(target=run_batch_worker, args=(list(guids), model), daemon=True)
                t.start()
                self._send_json({"ok": True, "total": len(guids), "model": model})
            except Exception as exc:
                self._send_json({"ok": False, "error": str(exc)}, 500)
            return

        if parsed.path == "/api/ai/batch/stop":
            with BATCH_LOCK:
                BATCH_STATE["stopRequested"] = True
            self._send_json({"ok": True})
            return

        if parsed.path == "/api/build":
            try:
                p1 = subprocess.run(
                    [sys.executable, str(ROOT / "scripts" / "build_mod.py"), "--copy-to-tts"],
                    capture_output=True, text=True, cwd=str(ROOT)
                )
                p2 = subprocess.run(
                    [sys.executable, str(ROOT / "scripts" / "validate_mod.py")],
                    capture_output=True, text=True, cwd=str(ROOT)
                )
                ok = (p1.returncode == 0 and p2.returncode == 0)
                out = (p1.stdout + "\n" + p1.stderr + "\n" + p2.stdout + "\n" + p2.stderr).strip()
                self._send_json({"ok": ok, "output": out}, 200 if ok else 500)
            except Exception as exc:
                self._send_json({"ok": False, "error": str(exc)}, 500)
            return

        self.send_error(404)


def main():
    url = f"http://127.0.0.1:{PORT}/"
    print(f"[Card Reviewer] Servidor rodando em {url}")
    print(f"  - Cartas carregadas da mesa PT-BR: {len(SPRITE_META)}")
    print(f"  - Arquivo salvo automaticamente: {CARDS_DB_PATH}")
    st = check_ollama_status()
    if st.get("online"):
        print(f"  - Ollama ONLINE: modelos = {st.get('models')} (padrao: {st.get('defaultModel')})")
    else:
        print(f"  - Ollama offline no momento (inicie com 'ollama serve' para usar Revisao por IA)")
    print("  - Pressione Ctrl+C para encerrar.")
    try:
        webbrowser.open(url)
    except Exception:
        pass
    server = ThreadingHTTPServer(("127.0.0.1", PORT), ReviewerHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[Card Reviewer] Encerrado.")


if __name__ == "__main__":
    main()
