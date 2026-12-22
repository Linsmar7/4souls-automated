# Guia de Publicação na Steam Workshop — Four Souls PT-BR Automated (WIP)

## 1. Preparação já automatizada
Os scripts abaixo já foram executados e validados:
```powershell
python scripts/generate_cards_db.py
python scripts/build_mod.py --copy-to-tts
python scripts/validate_mod.py
```
O save limpo já está pronto na pasta de saves do Tabletop Simulator:
`C:\Users\Linsmar\Documents\My Games\Tabletop Simulator\Saves\TS_Save_FourSouls_Automated.json`

---

## 2. O que fazer manualmente para enviar para a Steam Workshop
1. **Abra o Tabletop Simulator.**
2. Vá em **Games → Save & Load** e carregue **`The Binding of Isaac: Four Souls | PT-BR Automated (WIP)`**.
   - **Atenção:** **NÃO** clique em `Iniciar Partida` antes de fazer o upload, para que quem baixar o mod comece sempre com a mesa limpa e pronta para escolher personagens!
3. *(Opcional, mas recomendado)* Tire uma screenshot bonita da mesa completa (ou use uma imagem 16:9 do Four Souls PT-BR) para usar como **Thumbnail** do mod.
4. No menu superior do TTS, clique em **Modding → Steam Workshop**.
5. Na aba **Upload**:
   - **Title:** `The Binding of Isaac: Four Souls | PT-BR Automated [WIP / 6 Jogadores]`
   - **Description:** cole o texto pronto abaixo (já com o aviso de trabalho em progresso + créditos).
   - **Thumbnail URL / Local Image:** selecione a imagem da mesa.
   - **Tags:** `Board Games`, `Card Games`, `Scripted`, `Portuguese`.
6. Clique em **Upload** e aguarde a confirmação da Steam.
7. Na página do item que abrir na Steam:
   - Se quiser testar antes com amigos, deixe a visibilidade em **Apenas Amigos** ou **Não listado**; quando quiser liberar para a comunidade, mude para **Público**.

---

## 3. Como enviar atualizações depois
Sempre que corrigir algum bug ou automatizar mais cartas:
1. Rode `python scripts/build_mod.py --copy-to-tts` e `python scripts/validate_mod.py`.
2. Recarregue o save limpo no TTS.
3. Vá em **Modding → Steam Workshop → aba Update**, coloque o **Workshop ID** do seu item e clique em **Update**.

---

## 4. Texto pronto para a descrição da Steam Workshop (com aviso de WIP)

```text
⚠️ TRABALHO EM PROGRESSO (WIP / BETA) ⚠️
Este mod está em desenvolvimento ativo! Como automatiza diversas mecânicas do Four Souls e mais de 740 cartas, ainda podem existir bugs não testados em combinações específicas. Encontrou algum problema ou quer sugerir a automação de alguma carta? Deixe nos comentários!

Versão automatizada de The Binding of Isaac: Four Souls em Português (PT-BR) para 2 a 6 jogadores, baseada no Extended Rulebook oficial (foursouls.com), com Pilha (Stack LIFO) visual, Combate guiado, Baralho de Salas (Requiem), Loja 3D na mesa e Motor de Efeitos/Triggers.

=== PRINCIPAIS RECURSOS ===
• Botões 3D integrados na mesa: Comprar/Ganhar/Trocar na Loja, Preço dinâmico, Puxar Loot, Trocar Sala (liga/desliga com clique direito), + Monstro, Atacar, Atacar Topo e Iniciar/Passar Turno.
• Fluxo de Turno (Extended Rulebook): setup automático (3¢, 3 Loots, 2 Tesouros, 2 Monstros, 3 Almas Bônus e 1 Sala ativa), Start Phase na ordem oficial (Recarregar -> Triggers -> Loot 1), cura de jogadores/monstros, alerta de limite de mão (10 cartas) e moedas instantâneas com botão ±10.
• Sistema de Cartas de Sala (Requiem — ligado por padrão): rastreia se algum monstro morreu no turno e oferece no fim do turno a escolha oficial de Trocar ou Manter a Sala, além de aplicar efeitos automáticos de diversas Salas (Blessing of Steam, Blessing of Greed/Gluttony/Sack/Inner Eye, Samson's Blessing, Blind Rage, Blood Money, Spoils of War, Dice Rooms 1–6 e mais).
• Pilha (Stack LIFO) visual e ágil: abre automaticamente ao arrastar Loots ao descarte, rolar dados ou disparar triggers — com modificadores (-1, +1, +2, Rerolar 1–6), Cancelar (Feijão Manteiga!), Desfazer (devolve a carta para a mão!), Fizzling automático de rolagens de combate ao morrer e auto-resolução pausável (2,5s / 4s / Manual).
• Combate completo: declaração de ataque fiel às regras, rolagem na Pilha, dano automático, entrega automática de Almas e Recompensas (151+ monstros cadastrados), reposição automática de slot e Assistente de Penalidade de Morte.
• 742 cartas catalogadas + Motor de Efeitos: nomes e tags em todas as cartas, triggers automáticos de início/fim de turno, descontos de loja (Steam Sale), passivos de combate (+1), passivos de morte (Trapos de Lázaro) e resolução automática de moedas, bombas, Butter Bean, Soul Heart e Dice Shard na Pilha.
• Placar ao vivo (2–6 jogadores) com contagem automática de Almas e anúncio de Vitória (4 Almas) + Histórico completo de motivos (Log).

=== COMANDOS DE CHAT ===
!ajuda | !iniciar | !passar | !loot [N] | !moedas [+/-N] | !repor | !sala | !pilha <texto> | !resolver | !cancelar | !desfazer | !atacar <1-5|topo> | !rolar | !fugir | !mesa | !placar | !almas <N> | !lembrete inicio/fim <texto> | !resetar

=== CRÉDITOS ===
• Mod base PT-BR (6 jogadores, tradução, sorteio de personagens e mesa): https://steamcommunity.com/sharedfiles/filedetails/?id=3832076756
• Inspiração e metadados de referência (Isaac: Four Souls - XL por Ediforce44): https://steamcommunity.com/sharedfiles/filedetails/?id=2908808487
• The Binding of Isaac: Four Souls por Edmund McMillen / Maestro Media.
```
