-- ============================================================================
-- 10m_monster_events.lua — Cartas de evento reveladas em um espaco de monstro (sem vida, dado nem ataque).
-- As habilidades disparam quando a carta entra em jogo (gatilho onResolve do cadastro) e sao do jogador ativo,
-- mesmo que outro clique no botao. Depois a carta vai para o descarte e o espaco e reposto.
-- Efeitos usados por mais de uma carta ficam no motor; aqui, os que so eventos tem
-- ============================================================================

FS4 = FS4 or {}

do
    local Events = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS

    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function players() return FS4.GroupFights.turnOrderFrom(FS4.State.data.activeColor) end

    local function say(name, title, reason)
        FS4.Notifier.notify({ category = "MONSTRO", title = plain(name) .. ": " .. title, reason = "Motivo: " .. reason, color = FS4.State.data.activeColor })
    end

    function Events.resolve(slotId, clickedBy)
        local kind, info, name = FS4.Combat.classifyMonsterSlot(slotId)
        if kind ~= "EVENTO" then return false end
        if not FS4.Config.isValidPlayerColor(FS4.State.data.activeColor) then
            FS4.Notifier.warnPlayer(clickedBy, "Partida nao iniciada", "O evento e resolvido pelo jogador da vez.")
            return false
        end
        if not FS4.MonsterEffects.run("onResolve", { guid = info.guid, name = name, slotId = slotId }) then
            say(name, "resolva o texto da carta", "Este evento nao esta no cadastro.")
        end
        FS4.MonsterSlots.discard(slotId, info.guid, 0.7)
        return true
    end

    -- ------------------------------------------------------------------------
    -- A CARTA NAO FICA NO DESCARTE
    -- ------------------------------------------------------------------------
    -- Bomba Troll de Ouro! (4a do topo), Sombra da Mamae! (6a)
    KINDS.returnToMonsterDeck = function(effect, _, cardName)
        FS4.DeckLook.hold("MONSTER", 1) -- a reposicao do espaco so compra depois
        FS4.DeckLook.insertAt("MONSTER", effect.cardGuid, effect.amount, function() FS4.DeckLook.hold("MONSTER", -1) end)
        say(cardName, "voltou ao baralho", effect.amount .. "a carta do topo do baralho de monstros.")
        return true
    end

    -- Bau Sagrado (6): a carta ja esperava no descarte
    KINDS.eventBecomesSoul = function(effect, color, cardName)
        return KINDS.gainDeadSoul({ soulGuid = effect.cardGuid, reason = "o evento virou uma alma." }, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- TODOS OS JOGADORES
    -- ------------------------------------------------------------------------
    -- Transbordar!: um de cada vez, na ordem do turno
    KINDS.overflowRolls = function(_, _, cardName)
        for _, c in ipairs(players()) do FS4.Stack.rollThen(c, c, cardName, { kind = "overflowRoll" }) end
        return true
    end

    -- Quem tem o maior valor, e quanto e
    local function richest(count)
        local list, most = {}, 0
        for _, c in ipairs(players()) do
            local n = count(c)
            if n > most then list, most = {}, n end
            if n == most then table.insert(list, c) end
        end
        return list, most
    end

    -- Sombra da Mamae!: todos os empatados morrem
    KINDS.mostItemsDie = function(_, _, cardName)
        local list, most = richest(function(c) return (FS4.BonusSouls.countPlayerItems(c)) end)
        local names = {}
        for i, c in ipairs(list) do names[i] = label(c) end
        say(cardName, table.concat(names, ", ") .. " morre(m)!", "Tem mais itens (" .. most .. ").")
        for _, c in ipairs(list) do CardEngine.executeEffect({ kind = "killPlayer" }, c, cardName) end
        return true
    end

    -- Ganancia: com empate, o jogador ativo escolhe entre os empatados
    KINDS.greedWipeRichest = function(_, color, cardName)
        local opts = {}
        local list, most = richest(FS4.TableAPI.getCoins)
        for _, c in ipairs(list) do
            table.insert(opts, { label = label(c) .. " (" .. most .. "c -> 0c)", kind = "wipeCoinsOfColor", targetColor = c, mustChoose = true })
        end
        if #opts == 1 then return KINDS.wipeCoinsOfColor(opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, cardName .. " — Quem perde todas as moedas?", opts)
    end

    KINDS.wipeCoinsOfColor = function(effect, _, cardName)
        local victim = effect.targetColor
        if FS4.Loots.isShielded(victim, plain(cardName), "perder dinheiro") then return true end
        local coins = FS4.TableAPI.getCoins(victim)
        if coins > 0 then FS4.TableAPI.changeCoins(victim, -coins) end
        say(cardName, label(victim) .. " perdeu " .. coins .. "c", "Era o jogador com mais moedas.")
        return true
    end

    -- ------------------------------------------------------------------------
    -- DANO, ATAQUES E ITENS
    -- ------------------------------------------------------------------------
    -- Barril TNT: primeiro o alvo, depois o dado
    local function lightBarrel(target, color, cardName)
        return CardEngine.runEffectDef({ mode = "rollTable", rollTable = {
            { min = 1, max = 4, kind = "barrelBlast", amount = 2, victim = target, hurtsRoller = true },
            { min = 5, max = 6, kind = "barrelBlast", amount = 4, victim = target }
        } }, color, cardName)
    end
    KINDS.lightBarrel = function(effect, victim, cardName) return lightBarrel({ color = victim }, effect.casterColor or victim, cardName) end
    CardEngine.ON_MONSTER.lightBarrel = lightBarrel

    KINDS.barrelBlast = function(effect, color, cardName)
        if effect.hurtsRoller and effect.victim.color ~= color then FS4.MonsterEffects.hurt({ color = color }, effect.amount, color, cardName) end
        FS4.MonsterEffects.hurt(effect.victim, effect.amount, color, cardName)
        return true
    end

    KINDS.bloodlustEvent = function(_, color) FS4.PlayerFights.startBloodlust(color) return true end

    -- Vamos Ir Mais Fundo!: qualquer numero de monstros do descarte; o ultimo posto fica no topo
    KINDS.digMonsters = function(_, color, cardName) return KINDS.shovelMonster({ many = true }, color, cardName) end

    -- Penteadeira: marca quantos itens quiser, e so entao todos saem juntos
    KINDS.rerollOwnItems = function(effect, color, cardName)
        local picked, isPicked, opts = effect.picked or {}, {}, {}
        for _, guid in ipairs(picked) do isPicked[guid] = true end
        for _, it in ipairs(FS4.Combat.withoutCurses(FS4.Combat.getDestroyableItems(color))) do
            if not isPicked[it.guid] then
                local more = { it.guid }
                for _, guid in ipairs(picked) do table.insert(more, guid) end
                table.insert(opts, { label = "Rerolar: " .. it.name, kind = "rerollOwnItems", picked = more })
            end
        end
        if not opts[1] then
            if not picked[1] then say(cardName, "nenhum item para rerolar", label(color) .. " nao tem item nao eterno.") end
            return KINDS.rerollItemsOf({ picked = picked }, color, cardName)
        end
        table.insert(opts, 1, { label = "Pronto (" .. #picked .. " marcados)", kind = "rerollItemsOf", picked = picked, onClose = true })
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Rerolar quais itens?", opts)
    end

    FS4.MonsterEvents = Events
end
