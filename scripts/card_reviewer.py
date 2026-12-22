#!/usr/bin/env python3
"""
Servidor web local para revisar e editar todas as 742 cartas do Four Souls PT-BR
vendo a imagem real recortada do sprite sheet do TTS, salvando direto em src/data/cards_db.json.

Uso:
  python scripts/card_reviewer.py
  (abre http://127.0.0.1:8765 no navegador)
"""

import json
import subprocess
import sys
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent.parent
PT_MOD = ROOT / "reference" / "3832076756.json"
CARDS_DB_PATH = ROOT / "src" / "data" / "cards_db.json"
HTML_PATH = ROOT / "tools" / "card_reviewer.html"
PORT = 8765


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
    if CARDS_DB_PATH.exists():
        return json.loads(CARDS_DB_PATH.read_text(encoding="utf-8"))
    return {}


def save_db(db: dict) -> None:
    CARDS_DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    CARDS_DB_PATH.write_text(
        json.dumps(db, ensure_ascii=False, indent=2, sort_keys=True),
        encoding="utf-8",
    )


class ReviewerHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        # Log compacto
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
