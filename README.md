# The Binding of Isaac: Four Souls — PT-BR Automated v1.0 (Tabletop Simulator)

Automação completa construída em cima do mod PT-BR de 6 jogadores (`reference/3832076756.json`), inspirada no fluxo do *Four Souls XL* (`reference/2908808487.json`) e elevada com **botões 3D na mesa**, **Pilha (Stack LIFO) visual com auto-resolução pausável**, **Combate completo**, **742 cartas catalogadas**, **Motor de Efeitos/Triggers**, **Placar de Almas** e **Histórico de Motivos**.

## Pré-requisitos para compilar localmente

Coloque o JSON do mod base PT-BR (`3832076756.json`) em `reference/` (e `2908808487.json` caso queira rodar `generate_cards_db.py` novamente). A pasta `reference/` fica no `.gitignore` para manter o repositório leve e não redistribuir arquivos brutos de terceiros.

## Como compilar, validar e copiar para o TTS

```powershell
# (Cuidado) Recria o catalogo do zero em src/data/cards_db.json: apaga os efeitos e as revisoes das cartas
python scripts/generate_cards_db.py

# Compila dist/TS_Save_FourSouls_Automated.json e copia direto para a pasta Saves do TTS
python scripts/build_mod.py --copy-to-tts

# Valida XML UI, callbacks Lua, ancoras 3D e balanceamento de blocos Lua
python scripts/validate_mod.py
```

Depois abra o **Tabletop Simulator → Games → Save & Load → The Binding of Isaac: Four Souls | PT-BR Automated v1.0**.
Para subir na Steam Workshop, siga o passo a passo em [WORKSHOP_GUIDE.md](file:///d:/Projetos/4souls-automated/WORKSHOP_GUIDE.md).

## Estrutura do Projeto

O build junta os arquivos de `src/lua` em ordem alfabética: o número no nome é a ordem de carga. Todo arquivo começa dizendo o que guarda.

**Onde procurar ou pôr cada coisa**

| O que | Onde |
|---|---|
| Nome, tipo, texto e efeitos simples de uma carta | `src/data/cards_db.json` (o build cria o `00b_cards_db.lua` a partir dele) |
| O que um efeito faz (`kind`) | uma função `KINDS.nome` no arquivo do assunto; `CardEngine.executeEffect` só procura e chama |
| Carta que se gira ou se paga (`$`), ou que junta pontos | `10r_card_table.lua` (`CustomCards.DEFS`) |
| Monstro com regra própria | `09b_monsters_extra.lua` (`DEFS`) |
| Sala | `11_rooms.lua` (tabela `ROOM_RULES`); o efeito, em `11c` ou `11g` |
| Avisar, dar nome, listar jogadores, abrir janela | `01b_common.lua` |
| Achar, mover, deitar ou descartar uma carta | `02_table_api.lua`; mão e itens de um jogador, `02b_player_cards.lua` |
| Algo que precisa ir no save | `03_state.lua` |

**Base e mesa**
- `00_config.lua`: posições, GUIDs e constantes. `01_notifier.lua`: avisos e histórico.
- `04_shop.lua`: Loja. `05_turn_engine.lua`: preparação e turno. `12_char_draft.lua`: sorteio de personagens.
- `06_hud_controller.lua` e `src/xml/global_ui.xml`: painéis. `07_board_buttons.lua`: botões na mesa. `13_card_buttons.lua`: ativar e pagar cartas.
- `08_stack.lua`: Pilha e dados. `98_chat_commands.lua`: comandos de chat. `99_bootstrap.lua`: ligação com o script do mod base.

**Luta e monstros**
- `09_combat.lua`: a luta. `09a`: ataques a mais. `09c`: espaços de monstro. `09d`: pena de morte.
- `11d`: vários jogadores na mesma luta. `11e`: jogador ataca jogador.
- `10k_monster_effects`: efeitos por gatilho. `10k_monster_slot_effects`: matar, trocar e trazer monstros. `10l`: morte e recompensa. `10m`: eventos.

**Cartas**
- `10_card_engine.lua`: lê a mesa, abre as escolhas e roda os efeitos. `10b`: habilidades giradas e pagas.
- `10a`: pontos nas cartas. `10c_*`: moedas, loot e descarte. `10d_*`: baralhos e olhar cartas.
- `10e_*`: destruir, recarregar e trocar itens de dono. `10f`: cópias.
- `10g_*`: dano, vida e vida máxima. `10h`: efeitos do turno. `10i_*`: dados, cancelar e Marcador Mágico.
- `10j_*`: Loja, tesouros e itens ganhos. `10n`: Maldições. `10o`: almas. `11b`: Almas Bônus.
- `10p_*`: cartas que agem só por estarem na mesa (luta, turno, morte e evitar a morte).
- `10q_*`: personagens com regra própria e cartas de vários efeitos. `10r_board_watch.lua`: percebe o que foi mexido à mão.
- `11f`: itens que esperam a resposta de alguém.

**Fora de `src/lua`**
- `src/patches/`: mudanças nos contadores do mod base (moedas, vida, ataque e vida do monstro).
- `src/testlab/`: save de teste (`build_mod.py --testlab`).
- `scripts/`: montar e validar o save (`generate_cards_db.py` recria o catálogo do zero e apaga as revisões). `tools/card_reviewer.html`: revisar cartas.
- `tests/`: `run_real.py` roda um teste no save montado (`--moonsharp` usa o Lua do jogo); `bots.lua` joga partidas inteiras; `cenarios_tts.lua` tem os cenários do jogo; `auditar_*.js` procuram carta sem efeito.

## Roadmap Concluído

- [x] **Etapa 1:** Arquitetura modular, build/validação, botões 3D na mesa, Moedas instantâneas (`±10`), Fluxo de Turno, Loja e Avisos/Log com motivos.
- [x] **Etapa 2:** Pilha (Stack LIFO) visual auto-retrátil, captura de Loots/Dados/Triggers, modificadores de dado, `Cancelar` e `Desfazer`.
- [x] **Etapa 3:** Combate completo (declaração de ataque + auto-resolução pausável na Pilha), dano automático, derrota/reposição e Penalidade de Morte guiada.
- [x] **Etapa 4:** Catálogo das 742 cartas (`Nickname` + `Tags` + 151 recompensas automáticas) e Motor de Efeitos/Triggers.
- [x] **Etapa 5:** Contagem automática de Almas + Vitória (4 Almas), Placar multiplayer (2–6 jogadores), 3 Almas Bônus no setup, hardening de troca de cor/reset e Guia de Publicação na Steam Workshop.
