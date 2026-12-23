-- ============================================================================
-- 14_tutorial_rules.lua — Tutorial Interativo Solo (com 2 Bots) +
-- Livro de Regras Oficial (Extended Rulebook PT-BR) na mesa!
-- ============================================================================

FS4 = FS4 or {}

do
    local Tutorial = {}
    local Rulebook = {}

    -- ========================================================================
    -- LIVRO DE REGRAS OFICIAL (EXTENDED RULEBOOK — PT-BR)
    -- Fonte oficial: https://foursouls.com/rules/extended-rulebook/
    -- ========================================================================
    local CHAPTERS = {
        {
            short = "1. Setup",
            title = "CAP. 1 — OBJETIVO & PREPARACAO (EXTENDED RULEBOOK)",
            body = table.concat({
                "OBJETIVO DO JOGO:",
                "• O primeiro jogador a controlar 4 ALMAS vence a partida imediatamente!",
                "• Almas vem de: derrotar Chefes (Bosses), cumprir Almas Bonus (3 reveladas na mesa), ou cartas especiais (ex: Lost Soul, Caixa de Pandora, O Osso, O Bau).",
                "",
                "PREPARACAO INICIAL (AUTOMATIZADA AO CLICAR EM 'INICIAR PARTIDA'):",
                "1. Cada jogador escolhe seu Personagem (entre 3 opcoes aleatorias) e recebe seu Item Inicial (Eterno).",
                "2. Cada jogador comeca com 3 moedas (3c) e 3 cartas de Loot na mao.",
                "3. A Loja revela 2 Tesouros (custam 10c cada, ou 10c pelo topo fechado).",
                "4. A area de Monstros revela 2 Monstros reais (Eventos e Maldicoes sao pulados no setup inicial!).",
                "5. 3 Almas Bonus sao reveladas no topo da mesa e 1 carta de Sala (Requiem) entra ativa.",
                "",
                "Referencia oficial completa: https://foursouls.com/rules/extended-rulebook/"
            }, "\n")
        },
        {
            short = "2. Turno",
            title = "CAP. 2 — ESTRUTURA DO TURNO (START / ACTION / END)",
            body = table.concat({
                "FASE INICIAL (START PHASE — ORDEM OFICIAL):",
                "1. Etapa de Recarga (Recharge Step): todas as suas cartas viradas (90°) voltam a ficar em pe (recarregadas).",
                "2. Triggers de Inicio de Turno: efeitos de inicio de turno de seus itens, maldicoes e da Sala ativa entram na Pilha.",
                "3. Etapa de Saque (Loot Step): voce compra automaticamente 1 carta de Loot.",
                "",
                "FASE DE ACAO (ACTION PHASE — FACA NA ORDEM QUE QUISER):",
                "• Jogar 1 carta de Loot gratuita (+1 ao ativar seu Personagem ↷).",
                "• Comprar 1 item da Loja (10c) ou do topo do baralho de Tesouros (10c).",
                "• Declarar 1 Ataque contra um Monstro revelado OU contra o topo do baralho de Monstros.",
                "• Ativar itens carregados (↷) ou pagar habilidades pagas ($).",
                "",
                "FASE FINAL (END PHASE):",
                "1. Triggers de Fim de Turno disparam.",
                "2. Todos os jogadores e monstros curam sua Vida completa (2 HP padrao nos jogadores).",
                "3. Limite de mao: descarte ate ter no maximo 10 cartas de Loot na mao.",
                "4. Regra de Salas: se algum monstro morreu neste turno, voce escolhe Trocar ou Manter a Sala ativa!"
            }, "\n")
        },
        {
            short = "3. Pilha",
            title = "CAP. 3 — A PILHA (STACK LIFO) & RESPOSTAS",
            body = table.concat({
                "COMO FUNCIONA A PILHA (LAST IN, FIRST OUT):",
                "• Quase tudo no Four Souls passa pela Pilha antes de acontecer: cartas de Loot, habilidades Ativas (↷), habilidades Pagas ($), Triggers e Rolagens de Dado!",
                "• A Pilha resolve SEMPRE do TOPO para baixo (o ultimo efeito jogado resolve primeiro).",
                "",
                "EXEMPLO DE RESPOSTA NA PILHA:",
                "1. Azul joga 'Bomba!' (entra na Pilha #1).",
                "2. Antes de resolver, Vermelho joga 'Feijao Branco!' (entra na Pilha #2 — TOPO).",
                "3. Ao resolver o topo (#2), Feijao Branco! cancela a Bomba! (#1) antes dela causar dano!",
                "",
                "MODIFICADORES DE DADO NA PILHA:",
                "• Quando um dado entra na Pilha, qualquer jogador pode responder com -1, +1, +2 ou Rerolar (ex: Fragmento de Dados, O D6, Biblia Satanica) ANTES de resolver o topo!",
                "• O resultado final de qualquer rolagem e sempre limitado entre 1 e 6 (nunca menor que 1 nem maior que 6)."
            }, "\n")
        },
        {
            short = "4. Combate",
            title = "CAP. 4 — COMBATE, ROLAGENS & FIZZLING",
            body = table.concat({
                "DECLARAR ATAQUE VS ROLAR DADO:",
                "1. Clique em 'Atacar' abaixo de um Monstro (ou 'Atacar Topo') para declarar sua INTENCAO de ataque (outros jogadores podem responder antes do primeiro dado!).",
                "2. Clique em 'Rolar Ataque' (ou use seu Lancador de Dados) para empilhar a rolagem.",
                "3. Se o resultado final >= numero de Rolagem do monstro: ACERTO! Voce causa seu ATK no monstro.",
                "4. Se o resultado final < numero de Rolagem: ERRO! O monstro causa o ATK dele em voce.",
                "5. O combate continua ate o monstro morrer, voce morrer, ou um efeito cancelar o combate.",
                "",
                "FIZZLING (CANCELAMENTO AUTOMATICO EM COMBATE):",
                "• Se o atacante ou o monstro morrer durante o combate, quaisquer rolagens de combate ainda pendentes na Pilha sao canceladas ('fizzle'), mas cartas de Loot independentes continuam resolvendo!",
                "",
                "RECOMPENSAS & REPOSICAO:",
                "• Ao chegar em 0 HP, o monstro vai para sua area de Almas (se tiver Alma) ou Descarte, suas recompensas (Moedas, Loots, Tesouros) sao pagas automaticamente e o slot e reposto!"
            }, "\n")
        },
        {
            short = "5. Morte",
            title = "CAP. 5 — PENALIDADE DE MORTE & MALDICOES",
            body = table.concat({
                "O QUE ACONTECE QUANDO UM JOGADOR CHEGA A 0 HP:",
                "• Cada jogador so pode morrer 1 vez por turno.",
                "• Ao morrer (Extended Rulebook oficial):",
                "  1. Todas as suas cartas na mesa sao viradas (desativadas).",
                "  2. Voce perde 1 moeda (1c).",
                "  3. Voce ESCOLHE 1 item nao-eterno que controla para destruir (vai pro Descarte de Tesouros).",
                "  4. Voce ESCOLHE 1 carta de Loot da sua mao para descartar.",
                "  5. Maldicoes vinculadas a voce sao descartadas automaticamente (exceto maldicoes especiais marcadas para manter/passar).",
                "  6. Se era o seu turno, o combate encerra e o turno vai para a End Phase (curando todos no final).",
                "",
                "PAINEL INDIVIDUAL DE MORTE:",
                "• O mod abre o Assistente de Morte apenas na SUA tela (ate 6 jogadores podem morrer ao mesmo tempo sem um sobrescrever o painel do outro!)."
            }, "\n")
        },
        {
            short = "6. Itens",
            title = "CAP. 6 — ITENS (ATIVO/PAGO/PASSIVO/ETERNO) & SALAS",
            body = table.concat({
                "TIPOS DE ITENS NA MESA:",
                "• ATIVO (borda dourada / simbolo ↷): ganha automaticamente um botao 3D 'Ativar' na borda inferior da carta. Clicou -> vira 90° e entra na Pilha! Recarrega no inicio do seu turno.",
                "• PAGO (simbolo $): ganha botoes 3D com o custo exato ('$ 3c', '-1 Vida', 'Desc. Loot', '-2 Pts'). Pode ser usado quantas vezes puder pagar!",
                "• PASSIVO (borda prata): funciona continuamente ou dispara automaticamente no gatilho certo (inicio/fim de turno, ao rolar um numero, ao sofrer dano, ao matar monstro).",
                "• ETERNO (simbolo infinito): NUNCA pode ser destruido, roubado ou rerolado (ex: seu Item Inicial).",
                "• CONTADORES (Pts): cartas com marcadores mostram o botao 'Pts: N' no canto superior direito (clique esquerdo +1, direito -1).",
                "",
                "CARTAS DE SALA (REQUIEM):",
                "• Ficam ativas no centro da mesa afetando todos os jogadores. Salas Pagas tem botoes 3D direto na carta!",
                "• No fim do turno, se algum monstro morreu, o jogador ativo decide se troca ou mantem a Sala."
            }, "\n")
        },
        {
            short = "7. Mod",
            title = "CAP. 7 — GUIA RAPIDO DO MOD AUTOMATED PT-BR",
            body = table.concat({
                "CONTROLES PRINCIPAIS (ZERO CLIQUES ACIDENTAIS!):",
                "• JOGAR LOOT DA MAO: clique com o BOTAO DIREITO em qualquer carta de Loot na sua mao -> '▶ Jogar na Pilha'! (Ou arraste para a Zona de Jogar abaixo do descarte; o Descarte de Loots e descarte puro!)",
                "• ATIVAR PERSONAGEM OU ITEM: clique no botao 3D 'Ativar' direto na carta (girar com Q/E nao ativa por acidente!).",
                "• LOJA / MONSTROS / SALAS: use os botoes 3D direto na mesa para Comprar, Trocar, Atacar, Resolver Eventos ou Aplicar Maldicoes.",
                "• CONTADOR DE MOEDAS: clique esquerdo +1c, direito -1c, e botao '+/-10' para mover 10 moedas instantaneamente!",
                "",
                "COMANDOS DE CHAT UTEIS:",
                "• !regras   -> Abre/fecha este Livro de Regras (Extended Rulebook)",
                "• !tutorial -> Inicia o Modo Tutorial Solo com 2 Bots",
                "• !mesa     -> Lista todas as cartas e passivos detectados na sua mesa",
                "• !pilha    -> Abre/fecha a Pilha | !log -> Abre/fecha o Historico",
                "• !passar   -> Passa o turno",
                "",
                "Extended Rulebook oficial: https://foursouls.com/rules/extended-rulebook/"
            }, "\n")
        }
    }

    local ruleOpenByColor = {}
    local ruleChapterByColor = {}

    function Rulebook.refreshUI()
        local vis = {}
        local activeChap = 1
        for _, c in ipairs(FS4.Config.COLORS) do
            if ruleOpenByColor[c] then
                table.insert(vis, c)
                activeChap = ruleChapterByColor[c] or 1
            end
        end
        if #vis == 0 then
            pcall(function() UI.setAttribute("fs4_rules_panel", "active", "false") end)
            return
        end
        local ch = CHAPTERS[activeChap] or CHAPTERS[1]
        pcall(function()
            UI.setAttribute("fs4_rules_panel", "visibility", table.concat(vis, "|"))
            UI.setAttribute("fs4_rules_panel", "active", "true")
            UI.setValue("fs4_rules_title", ch.title)
            UI.setValue("fs4_rules_body", ch.body)
        end)
    end

    function Rulebook.openFor(playerColor, chapIdx)
        local c = FS4.Config.isValidPlayerColor(playerColor) and playerColor or (FS4.State.data.activeColor or "Blue")
        ruleOpenByColor[c] = true
        if chapIdx then ruleChapterByColor[c] = math.min(#CHAPTERS, math.max(1, tonumber(chapIdx) or 1)) end
        Rulebook.refreshUI()
    end

    function Rulebook.toggleFor(playerColor)
        local c = FS4.Config.isValidPlayerColor(playerColor) and playerColor or (FS4.State.data.activeColor or "Blue")
        ruleOpenByColor[c] = not ruleOpenByColor[c]
        ruleChapterByColor[c] = ruleChapterByColor[c] or 1
        Rulebook.refreshUI()
    end

    function Rulebook.closeFor(playerColor)
        local c = FS4.Config.isValidPlayerColor(playerColor) and playerColor or (FS4.State.data.activeColor or "Blue")
        ruleOpenByColor[c] = false
        Rulebook.refreshUI()
    end

    function Rulebook.setChapter(playerColor, chapIdx)
        local c = FS4.Config.isValidPlayerColor(playerColor) and playerColor or (FS4.State.data.activeColor or "Blue")
        ruleOpenByColor[c] = true
        ruleChapterByColor[c] = math.min(#CHAPTERS, math.max(1, tonumber(chapIdx) or 1))
        Rulebook.refreshUI()
    end

    -- Configura o botao 3D no objeto fisico Livro de Regras na mesa (GUID f40019)
    function Rulebook.setupBookProp()
        local book = getObjectFromGUID("f40019")
        if not FS4.TableAPI.isValid(book) then return end
        pcall(function()
            book.clearButtons()
            book.createButton({
                click_function = "FS4_UI_OpenRulebookFromProp",
                function_owner = Global,
                label = "LIVRO DE\nREGRAS",
                tooltip = "Clique para abrir o Extended Rulebook PT-BR (foursouls.com/rules/extended-rulebook)",
                position = { 0, 0.55, 0 },
                rotation = { 0, 180, 0 },
                width = 950,
                height = 520,
                font_size = 155,
                color = { 0.45, 0.14, 0.12, 0.96 },
                font_color = { 0.98, 0.86, 0.52 }
            })
        end)
    end

    -- ========================================================================
    -- MODO TUTORIAL SOLO INTERATIVO (VOCE = AZUL + 2 BOTS: VERMELHO & VERDE)
    -- ========================================================================
    local tutActive = false
    local tutStep = 1

    local TUT_STEPS = {
        {
            title = "PASSO 1/8 — BEM-VINDO AO FOUR SOULS (4 ALMAS PARA VENCER!)",
            body = table.concat({
                "Voce esta jogando o Tutorial Solo como AZUL contra 2 Bots (Vermelho e Verde)!",
                "",
                "• Objetivo: ser o primeiro a juntar 4 ALMAS (Chefes derrotados, Almas Bonus ou cartas especiais).",
                "• Clique em 'Demonstrar Passo' abaixo para iniciar a mesa do Tutorial com 3c, 3 Loots, 2 Tesouros na Loja, 2 Monstros e 1 Sala ativa!"
            }, "\n"),
            demo = function()
                FS4.State.reset()
                FS4.State.data.started = true
                FS4.State.data.activePlayers = { "Blue", "Red", "Green" }
                FS4.State.data.activeColor = "Blue"
                FS4.State.data.turnNumber = 1
                FS4.State.data.phase = "ACAO"
                FS4.State.resetTurnCounters()
                for i, c in ipairs({ "Blue", "Red", "Green" }) do
                    Wait.time(function()
                        local cur = FS4.TableAPI.getCoins(c)
                        if cur < 3 then FS4.TableAPI.changeCoins(c, 3 - cur, true) end
                        FS4.TableAPI.drawLootToPlayer(c, 3, nil, true)
                    end, (i - 1) * 0.3)
                end
                FS4.Shop.refillEmptySlots("Setup Tutorial", true)
                FS4.TurnEngine.fillInitialMonsters(2)
                FS4.TurnEngine.fillBonusSouls()
                if FS4.Rooms and FS4.Rooms.revealInitialRoom then FS4.Rooms.revealInitialRoom(true) end
                Wait.time(function()
                    if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
                    if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
                end, 1.4)
            end
        },
        {
            title = "PASSO 2/8 — FASE INICIAL DO TURNO (RECARGA -> TRIGGERS -> LOOT)",
            body = table.concat({
                "No inicio de cada turno, o mod segue a ordem oficial do Extended Rulebook:",
                "1. Recarrega todas as suas cartas viradas (90° -> em pe).",
                "2. Dispara efeitos de 'Inicio do Turno' dos seus itens e da Sala ativa.",
                "3. Compra 1 carta de Loot automaticamente para sua mao.",
                "",
                "Olhe na barra superior: voce tem 1 jogada de Loot, 1 compra na Loja e 1 Ataque por turno!",
                "Clique em 'Demonstrar Passo' para simular seu saque de inicio de turno (+1 Loot)."
            }, "\n"),
            demo = function()
                FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true)
                FS4.Notifier.notify({ category = "TURNO", title = "[TUTORIAL] +1 Loot da Etapa de Saque!", reason = "Voce recebeu 1 carta de Loot automaticamente no inicio do turno.", color = "Blue" })
            end
        },
        {
            title = "PASSO 3/8 — JOGAR LOOT & A PILHA (LIFO)",
            body = table.concat({
                "Para jogar qualquer carta de Loot sem risco de descarte acidental:",
                "• Clique com o BOTAO DIREITO em uma carta na sua mao -> '▶ Jogar na Pilha'!",
                "• Tudo entra na Pilha (canto esquerdo) e resolve do TOPO para baixo (LIFO).",
                "",
                "Clique em 'Demonstrar Passo' para ver voce jogar uma carta na Pilha e o Bot Vermelho responder em cima com Feijao Branco! (cancelando a acao!)."
            }, "\n"),
            demo = function()
                FS4.Stack.push({ type = "LOOT", ownerColor = "Blue", title = "3 Centavos! (Tutorial)", details = "Azul jogou 3 Centavos! na Pilha (#1).", effect = { kind = "gainCoins", amount = 3, targetColor = "Blue" } })
                Wait.time(function()
                    FS4.Stack.push({ type = "LOOT", ownerColor = "Red", title = "Feijao Branco! (Bot Vermelho)", details = "Bot Vermelho respondeu em cima (#2 — LIFO) para cancelar!", effect = { kind = "cancelNextOnStack", targetColor = "Red" } })
                end, 1.2)
                Wait.time(function() FS4.Stack.resolveTop("Red") end, 2.6)
            end
        },
        {
            title = "PASSO 4/8 — ATIVAR PERSONAGEM & ITENS 3D (ATIVAR / PAGAR)",
            body = table.concat({
                "Na sua mesa, cada Personagem e Item Ativo ganha um botao 3D 'Ativar' na borda inferior:",
                "• Clicar em 'Ativar' vira a carta 90° sozinho e manda o efeito pra Pilha (girar com Q/E nao ativa por acidente!).",
                "• Ativar seu Personagem concede +1 jogada de Loot extra no turno!",
                "• Itens Pagos ($) mostram botoes com o custo real (ex: '$ 3c', '-1 Vida', '-2 Pts').",
                "",
                "Clique em 'Demonstrar Passo' para ganhar +1 jogada de Loot como se tivesse ativado seu Personagem!"
            }, "\n"),
            demo = function()
                FS4.State.data.lootPlaysMax = (FS4.State.data.lootPlaysMax or 1) + 1
                FS4.State.data.lootPlaysRemaining = (FS4.State.data.lootPlaysRemaining or 0) + 1
                FS4.Notifier.notify({ category = "LOOT", title = "[TUTORIAL] Personagem ativado (+1 jogada de Loot)!", reason = "Agora voce pode jogar 2 cartas de Loot neste turno.", color = "Blue" })
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            end
        },
        {
            title = "PASSO 5/8 — COMPRANDO NA LOJA DE TESOUROS (10c)",
            body = table.concat({
                "A Loja fica a esquerda da mesa, com 2 itens revelados (custam 10c cada, ou 10c pelo topo fechado):",
                "• Basta clicar no botao 3D 'Comprar' abaixo de qualquer slot!",
                "• O mod cobra as moedas, move o Tesouro para um slot livre da sua mesa, cria os botoes 3D dele e repoe a Loja!",
                "",
                "Clique em 'Demonstrar Passo' para receber +10c de teste e comprar automaticamente o Slot 1 da Loja!"
            }, "\n"),
            demo = function()
                FS4.TableAPI.changeCoins("Blue", 10, true)
                Wait.time(function() FS4.Shop.buySlot(1, "Blue") end, 0.7)
            end
        },
        {
            title = "PASSO 6/8 — COMBATE, ROLAGENS & SALAS",
            body = table.concat({
                "Para atacar um Monstro a direita da mesa:",
                "1. Clique em 'Atacar' abaixo do Monstro (declara intencao de ataque).",
                "2. Clique em 'Rolar Ataque' — o dado entra na Pilha onde todos podem usar -1/+1/Rerolar ou Pausar!",
                "3. Se acertar (>= numero do dado do monstro), causa seu ATK. Se errar, toma o ATK dele.",
                "4. Ao derrotar o monstro, voce ganha as recompensas automaticamente e no fim do turno pode Trocar a Sala!",
                "",
                "Clique em 'Demonstrar Passo' para declarar ataque no Slot 1 e rolar um dado de ataque!"
            }, "\n"),
            demo = function()
                FS4.Combat.startAttack(1, "Blue")
                Wait.time(function() FS4.Combat.rollAttackDie("Blue") end, 0.9)
            end
        },
        {
            title = "PASSO 7/8 — PENALIDADE DE MORTE (EXTENDED RULEBOOK)",
            body = table.concat({
                "Se sua Vida chegar a 0 HP:",
                "• O mod vira suas cartas, remove 1c, descarta Maldicoes vinculadas e abre o Assistente de Morte SO NA SUA TELA!",
                "• Nele voce escolhe 1 item nao-eterno para destruir e 1 carta de Loot da sua mao para descartar.",
                "• Itens Eternos (como seu Item Inicial) NUNCA podem ser destruidos!",
                "",
                "Clique em 'Demonstrar Passo' para ver o Bot Vermelho sofrer dano e o fluxo de morte em acao."
            }, "\n"),
            demo = function()
                local vc = FS4.TableAPI.getPlayerCounter("Red", "Vida")
                if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 0) end) end
                if type(processarMorteIsaac) == "function" then processarMorteIsaac({ cor = "Red" }) end
                Wait.time(function()
                    if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 2) end) end
                end, 1.5)
            end
        },
        {
            title = "PASSO 8/8 — TURNO DOS BOTS & PRONTO PARA JOGAR!",
            body = table.concat({
                "Voce dominou o essencial do Four Souls Automated PT-BR!",
                "• Clique em 'Demonstrar Passo' para ver o Bot Vermelho e o Bot Verde jogarem 1 turno rapido (puxando Loot, comprando na Loja e passando o turno de volta pra voce!).",
                "• Sempre que tiver duvida durante uma partida real, clique no LIVRO DE REGRAS fisico na mesa (topo centro) ou digite !regras no chat!"
            }, "\n"),
            demo = function()
                FS4.Notifier.notify({ category = "TURNO", title = "[TUTORIAL] Turno do Bot Vermelho...", reason = "Bot Vermelho puxou 1 Loot, ganhou +3c e passou o turno.", color = "Red" })
                FS4.TableAPI.drawLootToPlayer("Red", 1, nil, true)
                FS4.TableAPI.changeCoins("Red", 3, true)
                Wait.time(function()
                    FS4.Notifier.notify({ category = "TURNO", title = "[TUTORIAL] Turno do Bot Verde...", reason = "Bot Verde puxou 1 Loot, comprou 1 Tesouro e passou o turno de volta para Azul!", color = "Green" })
                    FS4.TableAPI.drawLootToPlayer("Green", 1, nil, true)
                    FS4.TableAPI.changeCoins("Green", 10, true)
                    Wait.time(function() FS4.Shop.buySlot(1, "Green") end, 0.5)
                end, 1.6)
                Wait.time(function()
                    FS4.Notifier.notify({ category = "TURNO", title = "[TUTORIAL] Sua vez (Azul)! Tutorial concluido!", reason = "Voce ja pode continuar jogando ou clicar em 'Iniciar Partida' com seus amigos!", color = "Blue" })
                end, 3.3)
            end
        }
    }

    function Tutorial.refreshUI()
        local st = TUT_STEPS[tutStep] or TUT_STEPS[1]
        pcall(function()
            UI.setAttribute("fs4_tut_panel", "active", tutActive and "true" or "false")
            UI.setValue("fs4_tut_title", st.title)
            UI.setValue("fs4_tut_body", st.body)
        end)
    end

    function Tutorial.start()
        tutActive = true
        tutStep = 1
        Tutorial.refreshUI()
    end

    function Tutorial.close()
        tutActive = false
        Tutorial.refreshUI()
    end

    function Tutorial.step(delta)
        tutStep = math.min(#TUT_STEPS, math.max(1, tutStep + (tonumber(delta) or 1)))
        Tutorial.refreshUI()
    end

    function Tutorial.runCurrentDemo()
        local st = TUT_STEPS[tutStep]
        if st and type(st.demo) == "function" then
            pcall(st.demo)
        end
    end

    -- Comandos !regras e !tutorial no chat
    local _orig_onChat_tr = onChat
    function onChat(message, player)
        local color = player and player.color or "Blue"
        local lower = tostring(message or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if lower == "!regras" or lower == "!rulebook" then
            Rulebook.toggleFor(color)
            return false
        elseif lower == "!tutorial" then
            Tutorial.start()
            return false
        end
        if type(_orig_onChat_tr) == "function" then
            return _orig_onChat_tr(message, player)
        end
    end

    Wait.time(function() Rulebook.setupBookProp() end, 1.2)

    FS4.Tutorial = Tutorial
    FS4.Rulebook = Rulebook
end

-- ============================================================================
-- CALLBACKS XML — TUTORIAL SOLO & LIVRO DE REGRAS (EXTENDED RULEBOOK)
-- ============================================================================
function FS4_UI_OpenRulebookFromProp(obj, player_color)
    if FS4 and FS4.Rulebook then FS4.Rulebook.toggleFor(player_color) end
end
function FS4_UI_ToggleRules(player)
    if FS4 and FS4.Rulebook then FS4.Rulebook.toggleFor(player and player.color) end
end
function FS4_UI_CloseRules(player)
    if FS4 and FS4.Rulebook then FS4.Rulebook.closeFor(player and player.color) end
end
function FS4_UI_RuleChap1(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 1) end end
function FS4_UI_RuleChap2(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 2) end end
function FS4_UI_RuleChap3(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 3) end end
function FS4_UI_RuleChap4(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 4) end end
function FS4_UI_RuleChap5(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 5) end end
function FS4_UI_RuleChap6(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 6) end end
function FS4_UI_RuleChap7(player) if FS4 and FS4.Rulebook then FS4.Rulebook.setChapter(player and player.color, 7) end end

function FS4_UI_StartTutorial() if FS4 and FS4.Tutorial then FS4.Tutorial.start() end end
function FS4_UI_CloseTutorial() if FS4 and FS4.Tutorial then FS4.Tutorial.close() end end
function FS4_UI_TutPrev() if FS4 and FS4.Tutorial then FS4.Tutorial.step(-1) end end
function FS4_UI_TutNext() if FS4 and FS4.Tutorial then FS4.Tutorial.step(1) end end
function FS4_UI_TutDemo() if FS4 and FS4.Tutorial then FS4.Tutorial.runCurrentDemo() end end
