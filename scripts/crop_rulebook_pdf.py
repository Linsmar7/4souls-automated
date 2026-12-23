"""
Recorta e pagina o PDF completo do Extended Rulebook (foursouls.com)
em um livro limpo multi-paginas para o Custom_PDF do Tabletop Simulator.

Remove:
  - Margens azuis laterais do site
  - Barra de navegacao superior (CARDS / RULES / DECK BUILDER / PREVIOUS / NEXT)
  - Formulario ASK A QUESTION e rodape (HOME / COOKIE POLICY / ACCESSIBILITY / SITEMAP)

Preserva:
  - Texto 100% vetorial nitido (sem rasterizacao)
  - Todas as ilustracoes de cartas, simbolos e quadros de pergaminho
  - Quebras de pagina inteligentes em espacos vazios (sem cortar linhas nem imagens)
"""

from pathlib import Path
import pymupdf

ROOT = Path(__file__).resolve().parent.parent
SRC_PDF = ROOT / "assets" / "Extended Rulebook.pdf"
OUT_PDF = ROOT / "assets" / "FourSouls_Extended_Rulebook.pdf"

# Limites horizontais da coluna central (simetricos em torno de x=1272)
X0 = 848.0
X1 = 1696.0
PAGE_W = X1 - X0  # 848.0 pt

# Limites verticais do conteudo util (acima de EXTENDED RULEBOOK ate fim de CREDITS)
Y_START = 400.0
Y_END = 55390.0

# Altura uniforme de cada pagina (proporcao livro ~1 : 1.32, otima leitura no TTS)
TARGET_SLICE_H = 1080.0
MIN_SLICE_H = 740.0
MAX_SLICE_H = 1120.0
TOP_PAD = 18.0
BOT_FOOTER_H = 32.0
PAGE_H = TOP_PAD + MAX_SLICE_H + BOT_FOOTER_H  # 1170.0 pt (aspect 1 : 1.38)

# Cor de fundo da madeira escura do porao de Isaac
BG_COLOR = (50 / 255.0, 34 / 255.0, 22 / 255.0)
FOOTER_COLOR = (210 / 255.0, 190 / 255.0, 165 / 255.0)


def collect_forbidden_intervals(page: pymupdf.Page):
    """Coleta intervalos verticais [y0, y1] de todas as linhas de texto e imagens de conteudo."""
    intervals = []

    # 1. Linhas de texto dentro da coluna central
    text_dict = page.get_text("dict")
    for block in text_dict.get("blocks", []):
        if block.get("type") != 0:
            continue
        for line in block.get("lines", []):
            x0, y0, x1, y1 = line["bbox"]
            if x1 < X0 or x0 > X1:
                continue
            if y1 < Y_START or y0 > Y_END:
                continue
            # Ignora PREVIOUS / NEXT no topo (serao cobertos na pagina 1)
            if y1 < 485 and (x1 < 1060 or x0 > 1540):
                continue
            intervals.append((max(Y_START, y0 - 2.0), min(Y_END, y1 + 2.0)))

    # 2. Imagens de conteudo (exclui tiles 600x400 do fundo repetido)
    for im in page.get_image_info(xrefs=True):
        if im["width"] == 600 and im["height"] == 400:
            continue
        x0, y0, x1, y1 = im["bbox"]
        if x1 < X0 or x0 > X1:
            continue
        if y1 < Y_START or y0 > Y_END:
            continue
        # Ignora os botoes PREVIOUS / NEXT no topo
        if y1 < 485 and (x1 < 1060 or x0 > 1540):
            continue
        # Evita imagens gigantes decorativas que ocupariam mais que uma pagina inteira
        if (y1 - y0) > MAX_SLICE_H * 0.85:
            continue
        intervals.append((max(Y_START, y0 - 3.0), min(Y_END, y1 + 3.0)))

    # Mescla intervalos sobrepostos
    intervals.sort()
    merged = []
    for a, b in intervals:
        if not merged or a > merged[-1][1]:
            merged.append([a, b])
        else:
            merged[-1][1] = max(merged[-1][1], b)
    return merged


def compute_safe_gaps(merged):
    """Retorna lista de (gap_start, gap_end, gap_size) entre intervalos proibidos."""
    gaps = []
    for i in range(len(merged) - 1):
        g0 = merged[i][1]
        g1 = merged[i + 1][0]
        if g1 > g0:
            gaps.append((g0, g1, g1 - g0))
    return gaps


def paginate(gaps):
    """Divide [Y_START, Y_END] em fatias [y_top, y_bot] quebrando sempre em espacos vazios."""
    slices = []
    y_cur = Y_START

    while y_cur < Y_END - 20.0:
        if Y_END - y_cur <= MAX_SLICE_H:
            slices.append((y_cur, Y_END))
            break

        lo = y_cur + MIN_SLICE_H
        hi = y_cur + MAX_SLICE_H
        target = y_cur + TARGET_SLICE_H

        # Busca gaps seguros dentro de [lo, hi]
        candidates = []
        for g0, g1, gsize in gaps:
            mid = (g0 + g1) * 0.5
            if lo <= mid <= hi:
                # Pontua: prefere gaps maiores (quebras de secao/paragrafo) perto do target
                dist = abs(mid - target)
                score = dist - min(gsize, 80.0) * 3.5
                candidates.append((score, mid))

        if candidates:
            candidates.sort()
            y_next = candidates[0][1]
        else:
            # Fallback: busca o gap mais proximo abaixo de hi
            fallback = [(abs(((g0 + g1) * 0.5) - target), (g0 + g1) * 0.5)
                        for g0, g1, _ in gaps if y_cur + 400.0 <= (g0 + g1) * 0.5 <= hi]
            if fallback:
                fallback.sort()
                y_next = fallback[0][1]
            else:
                y_next = target

        slices.append((y_cur, y_next))
        y_cur = y_next

    return slices


def main():
    if not SRC_PDF.exists():
        raise FileNotFoundError(f"PDF fonte nao encontrado: {SRC_PDF}")

    src = pymupdf.open(str(SRC_PDF))
    src_page = src[0]

    merged = collect_forbidden_intervals(src_page)
    gaps = compute_safe_gaps(merged)
    slices = paginate(gaps)

    out = pymupdf.open()
    total = len(slices)

    for idx, (y_top, y_bot) in enumerate(slices, start=1):
        slice_h = y_bot - y_top
        dst_page = out.new_page(width=PAGE_W, height=PAGE_H)

        # Fundo uniforme de madeira escura do porao
        dst_page.draw_rect(
            pymupdf.Rect(0, 0, PAGE_W, PAGE_H),
            color=None,
            fill=BG_COLOR,
        )

        # Cola o recorte vetorial da pagina fonte
        clip = pymupdf.Rect(X0, y_top, X1, y_bot)
        target_rect = pymupdf.Rect(0, TOP_PAD, PAGE_W, TOP_PAD + slice_h)
        dst_page.show_pdf_page(target_rect, src, 0, clip=clip)

        # Na pagina 1, tampa os botoes PREVIOUS (Quickstart Guide) e NEXT (FAQs) com a textura do proprio fundo
        if idx == 1:
            # Usa uma faixa limpa da textura do proprio fundo (y=485..565, x=880..1060) para cobrir PREVIOUS
            patch_clip_l = pymupdf.Rect(880, 485, 1060, 565)
            patch_dst_l = pymupdf.Rect(880 - X0, TOP_PAD + (400 - y_top), 1060 - X0, TOP_PAD + (484 - y_top))
            dst_page.show_pdf_page(patch_dst_l, src, 0, clip=patch_clip_l)

            patch_clip_r = pymupdf.Rect(1545, 485, 1665, 565)
            patch_dst_r = pymupdf.Rect(1545 - X0, TOP_PAD + (400 - y_top), 1665 - X0, TOP_PAD + (484 - y_top))
            dst_page.show_pdf_page(patch_dst_r, src, 0, clip=patch_clip_r)

        # Rodape discreto com numero da pagina
        footer_text = f"The Binding of Isaac: Four Souls — Extended Rulebook   |   Page {idx} / {total}"
        dst_page.insert_text(
            pymupdf.Point(24, PAGE_H - 11),
            footer_text,
            fontsize=10,
            fontname="helv",
            color=FOOTER_COLOR,
        )

    out.save(str(OUT_PDF), garbage=4, deflate=True)
    out.close()
    src.close()

    size_kb = OUT_PDF.stat().st_size / 1024.0
    print(f"PDF gerado com sucesso: {OUT_PDF}")
    print(f"  Paginas: {total}")
    print(f"  Dimensao de cada pagina: {PAGE_W:.0f} x {PAGE_H:.0f} pt (ratio 1:{PAGE_H/PAGE_W:.2f})")
    print(f"  Tamanho: {size_kb:.1f} KB ({size_kb/1024:.2f} MB)")


if __name__ == "__main__":
    main()
