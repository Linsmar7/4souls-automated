-- ============================================================================
-- 98_chat_commands.lua — Comandos de chat: !ajuda mostra a lista
-- ============================================================================

FS4 = FS4 or {}

do
    local Chat = {}
    local Common = FS4.Common
    local D, say, label = Common.data, Common.say, Common.label

    local HELP = {
        "!iniciar — Embaralha decks, da 3c/3 Loots, abre Loja/Monstros e inicia turnos",
        "!sortear3 — Sorteia 3 opcoes aleatorias de Personagem so para voce escolher",
        "!ativar   — Ativa seu Personagem (vira 90 graus e aplica +1 Loot ou efeito proprio)",
        "!passar  — Executa fim de turno (cura monstros, checa mao, troca sala) e passa a vez",
        "!loot [N] — Puxa N cartas de Loot para sua mao",
        "!moedas [+/-N] — Adiciona ou remove N moedas (ex: !moedas +4 ou !moedas -2)",
        "!repor   — Repoe slots vazios da Loja",
        "!pilha <texto> | !resolver | !cancelar | !desfazer — Controle rapido da Pilha",
        "!atacar <1-5|topo> | !rolar | !fugir — Controle rapido de Combate",
        "!mesa    — Lista cartas, passivos e triggers detectados na sua mesa",
        "!placar  — Abre/exibe o placar de Vida, ATK, Moedas e Almas dos jogadores",
        "!sala    — Troca a Sala ativa manualmente (ou mostra a sala atual)",
        "!almas N — Define a meta de Almas para vencer (padrao 4)",
        "!resetar — Reseta o estado da automacao (Pilha, Combate, Turnos)",
        "!lembrete inicio <texto> | !lembrete fim <texto> — Cria trigger de inicio/fim de turno"
    }

    -- So quem esta com a vez
    local function canAct(color) return FS4.TurnEngine.canAct(color, D().activeColor) end

    -- ------------------------------------------------------------------------
    -- COMANDOS SEM NADA DEPOIS DO NOME: funcao(cor de quem escreveu)
    -- ------------------------------------------------------------------------
    local COMMANDS = {}

    COMMANDS["!ajuda"] = function()
        printToAll("=== Four Souls Automated PT-BR (" .. FS4.Config.VERSION .. ") ===", { 0.96, 0.77, 0.26 })
        for _, line in ipairs(HELP) do printToAll(line, { 0.9, 0.9, 0.9 }) end
    end
    COMMANDS["!fs4"] = COMMANDS["!ajuda"]

    COMMANDS["!iniciar"] = function(color) FS4.TurnEngine.startGame(color) end
    COMMANDS["!passar"] = function(color) if canAct(color) then FS4.TurnEngine.passTurn(color) end end
    COMMANDS["!sortear3"] = function(color) FS4.CharDraft.openDraft(color) end
    COMMANDS["!draft"] = COMMANDS["!sortear3"]
    COMMANDS["!ativar"] = function(color) FS4_UI_ActivateChar({ color = color }) end
    COMMANDS["!sala"] = function(color) FS4.Rooms.discardAndReplace(color) end
    COMMANDS["!mesa"] = function(color) FS4.CardEngine.printBoardSummary(color) end
    COMMANDS["!repor"] = function(color) FS4.Shop.refillEmptySlots("Motivo: Comando !repor executado por " .. label(color) .. ".", false) end
    COMMANDS["!rolar"] = function(color) FS4.Combat.rollAttackDie(color) end
    COMMANDS["!fugir"] = function(color) FS4.Combat.endCombat("Encerrado via !fugir por " .. label(color)) end
    COMMANDS["!resolver"] = function(color) FS4.Stack.resolveTop(color) end
    COMMANDS["!cancelar"] = function(color) FS4.Stack.cancelTop(color) end
    COMMANDS["!desfazer"] = function(color) FS4.Stack.undoTop(color) end

    COMMANDS["!placar"] = function(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        D().scoreOpenByColor[color] = not D().scoreOpenByColor[color]
        FS4.HUD.refreshScore()
    end

    COMMANDS["!resetar"] = function(color)
        FS4.State.reset()
        Turns.enable = false
        FS4.HUD.refreshAll()
        say("SISTEMA", "Automacao resetada", "Estado de turnos, Pilha e Combate limpos por " .. label(color) .. ".")
    end

    -- ------------------------------------------------------------------------
    -- COMANDOS COM TEXTO DEPOIS DO NOME: funcao(cor de quem escreveu, texto)
    -- ------------------------------------------------------------------------
    local WITH_TEXT = {}

    WITH_TEXT["!loot"] = function(color, text) FS4.TurnEngine.actionDrawLoot(color, tonumber(text:match("^%d+")) or 1, "Motivo: Comando !loot.") end

    WITH_TEXT["!moedas"] = function(color, text)
        local delta = tonumber((text:match("^%+?(-?%d+)")))
        if not delta or not FS4.Config.isValidPlayerColor(color) then return end
        FS4.TableAPI.changeCoins(color, delta, false, true) -- correcao manual nao e ganhar: nenhuma carta reage
        say("SISTEMA", label(color) .. ": " .. (delta >= 0 and "+" or "") .. delta .. "c", "Ajuste via comando !moedas.", color)
    end

    WITH_TEXT["!almas"] = function(color, text)
        local goal = tonumber(text:match("^%d+"))
        if not goal or goal < 1 or goal > 10 then return end
        D().winSouls, D().winnerColor = goal, nil
        say("SISTEMA", "Meta de Vitoria alterada para " .. goal .. " Almas", "Alterado via !almas por " .. label(color) .. ".")
        FS4.HUD.refreshScore()
    end

    WITH_TEXT["!atacar"] = function(color, text)
        if not canAct(color) then return end
        local target = text:match("^%S+")
        if target == "topo" then FS4.Combat.attackTopDeck(color)
        else FS4.Combat.startAttack(tonumber(target) or 1, color) end
    end

    WITH_TEXT["!pilha"] = function(color, text)
        if text == "" then return FS4.HUD.toggleStack(color) end
        FS4.Stack.push({ type = "EFEITO", ownerColor = color, title = text, details = "Motivo: Empilhado via chat por " .. label(color) .. "." })
    end

    WITH_TEXT["!lembrete"] = function(color, text)
        local when, desc = text:match("^(%S+)%s+(.+)$")
        if not when then
            FS4.Notifier.warnPlayer(color, "Uso incorreto", "Exemplo: !lembrete inicio Ganhar +1 moeda pela carta X")
            return
        end
        local atEnd = when:lower() == "fim"
        FS4.State.registerTrigger(atEnd and "onTurnEnd" or "onTurnStart", {
            id = "rem_" .. tostring(math.floor(Time.time * 1000)), ownerColor = color, cardName = "Lembrete", description = desc, effectType = "reminder"
        })
        FS4.Notifier.notify({ category = "TRIGGER", title = "Trigger registrado (" .. (atEnd and "Fim" or "Inicio") .. " do Turno)", reason = label(color) .. ": " .. desc, color = color })
    end

    -- true = era um comando, ja executado
    function Chat.run(message, player)
        local text = tostring(message or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local color = player and player.color or D().activeColor
        local command = COMMANDS[text:lower()]
        if command then
            command(color)
            return true
        end
        local name, rest = text:match("^(!%a+)%s*(.*)$")
        command = name and WITH_TEXT[name:lower()]
        if not command then return false end
        command(color, rest)
        return true
    end

    FS4.Chat = Chat
end
