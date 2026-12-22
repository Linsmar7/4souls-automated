# The Binding of Isaac: Four Souls — PT-BR Automated v1.0 (Tabletop Simulator)

Automação completa construída em cima do mod PT-BR de 6 jogadores (`reference/3832076756.json`), inspirada no fluxo do *Four Souls XL* (`reference/2908808487.json`) e elevada com **botões 3D na mesa**, **Pilha (Stack LIFO) visual com auto-resolução pausável**, **Combate completo**, **742 cartas catalogadas**, **Motor de Efeitos/Triggers**, **Placar de Almas** e **Histórico de Motivos**.

## Pré-requisitos para compilar localmente

Coloque o JSON do mod base PT-BR (`3832076756.json`) em `reference/` (e `2908808487.json` caso queira rodar `generate_cards_db.py` novamente). A pasta `reference/` fica no `.gitignore` para manter o repositório leve e não redistribuir arquivos brutos de terceiros.

## Como compilar, validar e copiar para o TTS

```powershell
# (Opcional) Regenera o catalogo das 742 cartas em src/data/cards_db.json e src/lua/00b_cards_db.lua
python scripts/generate_cards_db.py

# Compila dist/TS_Save_FourSouls_Automated.json e copia direto para a pasta Saves do TTS
python scripts/build_mod.py --copy-to-tts

# Valida XML UI, callbacks Lua, ancoras 3D e balanceamento de blocos Lua
python scripts/validate_mod.py
```

Depois abra o **Tabletop Simulator → Games → Save & Load → The Binding of Isaac: Four Souls | PT-BR Automated v1.0**.
Para subir na Steam Workshop, siga o passo a passo em [WORKSHOP_GUIDE.md](file:///d:/Projetos/4souls-automated/WORKSHOP_GUIDE.md).

## Estrutura do Projeto

- `src/data/cards_db.json` — Catálogo editável das 742 cartas (nomes, tipos, tags e recompensas dos monstros).
- `src/lua/00_config.lua` — Coordenadas da mesa PT-BR, GUIDs dos decks/contadores, âncoras 3D e constantes.
- `src/lua/00b_cards_db.lua` — Tabela `FS4.CardsDB` gerada a partir de `cards_db.json`.
- `src/lua/01_notifier.lua` — Banner rápido (1,5s só com título) + chat colorido + Log completo com motivos.
- `src/lua/02_table_api.lua` — Manipulação segura de baralhos (reembaralhar descarte, última carta, saída limpa de mão), contadores, contagem de Almas e checagem de Vitória (4 Almas).
- `src/lua/03_state.lua` — Estado serializável (persistente em `onSave`/`onLoad` e Rewind).
- `src/lua/04_shop.lua` — Loja automatizada (comprar com desconto passivo, ganhar grátis, compra do topo, trocar, preço e slots 1–5).
- `src/lua/05_turn_engine.lua` — Setup inicial (3¢, 3 Loots, 2 Tesouros, 2 Monstros, 3 Almas Bônus), ciclo de turno, auto-loot, cura de jogadores/monstros e limite de mão.
- `src/lua/06_hud_controller.lua` — Controlador da HUD escura enxuta (Faixa de Turno, Combate, Toast, Pilha, Placar, Recompensa, Morte e Log).
- `src/lua/07_board_buttons.lua` — 18 âncoras 3D na mesa (Loja, Loots, Salas, Monstros, Atacar, Atacar Topo e Turno).
- `src/lua/08_stack.lua` — Pilha LIFO com modificadores de rolagem (`-1/+1/+2/Rerolar`), auto-resolução pausável, `Cancelar` (*Feijão Manteiga!*) e `Desfazer` (devolve Loot para a mão).
- `src/lua/09_combat.lua` — Declaração de ataque, resolução de combate via Pilha, dano automático, derrota com Almas/Recompensas/Reposição e assistente de Penalidade de Morte.
- `src/lua/10_card_engine.lua` — Motor orientado a dados de triggers (`onTurnStart`, `onTurnEnd`, `onMonsterKilled`, `onPlayerDeath`), descontos de loja, passivos de combate e resolução automática de Loots.
- `src/lua/99_bootstrap.lua` — Integração não-destrutiva com o script base PT-BR, multiplayer (`onPlayerChangeColor`) e comandos de chat (`!ajuda`).
- `src/patches/` — Extensões cirúrgicas para `Moedas` (instantâneo + `±10`), `Vida` (dano automático) e `Vida do Monstro` (cura, dano e derrota).
- `src/xml/global_ui.xml` — Interface XML global escura de alto contraste.

## Roadmap Concluído

- [x] **Etapa 1:** Arquitetura modular, build/validação, botões 3D na mesa, Moedas instantâneas (`±10`), Fluxo de Turno, Loja e Avisos/Log com motivos.
- [x] **Etapa 2:** Pilha (Stack LIFO) visual auto-retrátil, captura de Loots/Dados/Triggers, modificadores de dado, `Cancelar` e `Desfazer`.
- [x] **Etapa 3:** Combate completo (declaração de ataque + auto-resolução pausável na Pilha), dano automático, derrota/reposição e Penalidade de Morte guiada.
- [x] **Etapa 4:** Catálogo das 742 cartas (`Nickname` + `Tags` + 151 recompensas automáticas) e Motor de Efeitos/Triggers.
- [x] **Etapa 5:** Contagem automática de Almas + Vitória (4 Almas), Placar multiplayer (2–6 jogadores), 3 Almas Bônus no setup, hardening de troca de cor/reset e Guia de Publicação na Steam Workshop.
