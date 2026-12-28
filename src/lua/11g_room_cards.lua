-- ============================================================================
-- 11g_room_cards.lua — Salas que fazem algo com as cartas da mesa: Salas de Dados, Eu Sou Um Erro, Bencao do Eden,
-- O Espelho, Gemeos Siameses, as Salas pagas ($) e Objetivos Sociais!; e as que contam ou limitam o que cada
-- jogador faz no turno: Sombra da Fome, Choque Estatico, Grandeza para os Fracos, Pena dos Pobres, Cego de Raiva.
-- ============================================================================

FS4 = FS4 or {}

do
    local Rooms = FS4.Rooms
    local KINDS = FS4.CardEngine.KINDS

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end
    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function D() return FS4.State.data end
    local function players() return FS4.GroupFights.turnOrderFrom(D().activeColor) end

    -- ------------------------------------------------------------------------
    -- ITENS E MONSTROS
    -- ------------------------------------------------------------------------
    -- Um item do proprio jogador. optional = "pode"
    KINDS.rerollOneOwn = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.Combat.withoutCurses(FS4.Combat.getDestroyableItems(color))) do
            table.insert(opts, { label = "Rerolar: " .. it.name, kind = "rerollItemsOf", picked = { it.guid }, mustChoose = not effect.optional, turnAsk = effect.turnAsk })
        end
        if not opts[1] then
            say("LOJA", plain(cardName) .. ": nada para rerolar", label(color) .. " nao tem item nao eterno.", color)
            return true
        end
        if effect.optional then table.insert(opts, { label = "Nao rerolar", kind = "nothing", onClose = true }) end
        return FS4.CardEngine.openChoiceModal(color, plain(cardName) .. " — Rerolar 1 item seu", opts)
    end

    -- "Coloque cada monstro no descarte": so o de cima de cada espaco esta em jogo. all = tambem o que esta sendo atacado
    KINDS.discardAllMonsters = function(effect, color, cardName)
        cardName = plain(cardName)
        local Slots, n = FS4.MonsterSlots, 0
        if effect.all and FS4.Combat.isActive() and Slots.isAttacked(FS4.Combat.getCurrent().slotId) then
            FS4.Combat.endCombat("O monstro atacado foi descartado (" .. cardName .. ")", true)
            FS4.Stack.fizzleCombatRolls("O monstro atacado foi descartado")
        end
        for i = 1, 5 do
            if FS4.Combat.classifyMonsterSlot(i) == "MONSTRO" and not Slots.isAttacked(i)
               and Slots.withCard(i, nil, function(card) FS4.TableAPI.discardCard(card, "MONSTER", false) end) then
                n = n + 1
                Wait.time(function() Slots.refill(i) end, 0.7 + n * 0.25)
            end
        end
        say("MONSTRO", cardName .. ": " .. n .. " monstro(s) no descarte", effect.all and "Todos os monstros em jogo." or "Todos os que nao estao sendo atacados.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- SALAS DE DADOS: o que acontece quando entram em jogo. "Cada jogador" segue a ordem de turno
    -- ------------------------------------------------------------------------
    local function forEachPlayer(kind, amount)
        return function(_, name)
            for _, c in ipairs(players()) do FS4.CardEngine.executeEffect({ kind = kind, amount = amount }, c, name) end
        end
    end
    local rerollEveryone, newHands = forEachPlayer("rerollAllOf"), forEachPlayer("discardHandAndDraw", 3)
    local function flushShop(active, name) FS4.CardEngine.executeEffect({ kind = "flushShop" }, active, name) end
    local function flushMonsters(active, name) KINDS.discardAllMonsters({ all = true }, active, name) end

    local DICE_ROOMS = {
        function(active, name) KINDS.rerollAllOf({}, active, name) end,
        newHands,
        flushShop,
        rerollEveryone,
        flushMonsters,
        -- "Cada item em jogo" inclui os da Loja: ali, rerolar e destruir e repor
        function(active, name)
            rerollEveryone(active, name)
            flushShop(active, name)
            newHands(active, name)
            flushMonsters(active, name)
        end
    }
    function Rooms.enterDiceRoom(number, active, name) DICE_ROOMS[number](active, name) end

    -- ------------------------------------------------------------------------
    -- O ESPELHO: pagar vida e perder vida, nao e dano. Com 1 de vida nao ha o que pagar
    -- ------------------------------------------------------------------------
    KINDS.mirrorOffer = function(effect, color, cardName)
        if FS4.TableAPI.getLife(color) <= 1 then return true end
        return FS4.CardEngine.openChoiceModal(color, plain(cardName) .. " — Pagar vida ate ficar com 1?", {
            { label = "Pagar vida (+1 tesouro por monstro morto)", kind = "mirrorPayTo1", turnAsk = effect.turnAsk },
            { label = "Nao pagar", kind = "nothing", onClose = true }
        })
    end
    KINDS.mirrorPayTo1 = function(_, color, cardName)
        local life = FS4.TableAPI.getLife(color)
        if life <= 1 or not FS4.Treasures.payLife(color, life - 1) then return false end
        D().mirrorBonusActive = true
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " pagou " .. (life - 1) .. " de vida", "Cada monstro que morrer neste turno da +1 tesouro.", color)
        return true
    end

    -- Janela "no inicio do turno": quem passa a vez sem responder nao a leva para o turno dos outros
    function Rooms.dropTurnAsks(color)
        FS4.CardEngine.dropWindows(color, function(entry)
            local first = entry.choices and entry.choices[1]
            return first ~= nil and first.turnAsk == true
        end)
    end

    KINDS.mayGainTreasure = function(effect, color, cardName)
        return FS4.CardEngine.openChoiceModal(color, plain(cardName) .. " — Ganhar +1 tesouro?", {
            { label = "Ganhar +1 tesouro", kind = "gainTreasure", amount = 1, turnAsk = effect.turnAsk },
            { label = "Nao ganhar", kind = "nothing", onClose = true }
        })
    end

    -- ------------------------------------------------------------------------
    -- GEMEOS SIAMESES: quem matou o monstro mata outro jogador
    -- ------------------------------------------------------------------------
    KINDS.killAnotherPlayer = function(_, killer, cardName)
        local alive = {}
        for _, c in ipairs(players()) do if c ~= killer and FS4.TableAPI.getLife(c) > 0 then table.insert(alive, c) end end
        if not alive[1] then return true end
        return FS4.CardEngine.openTargetPicker(killer, cardName, { kind = "killPlayer", mustChoose = true, onlyColors = alive }, "chooseOtherPlayer")
    end

    -- ------------------------------------------------------------------------
    -- SALAS PAGAS
    -- ------------------------------------------------------------------------
    -- "Coloque isso no descarte": o premio e a Sala que o deu
    KINDS.prizeAndLeave = function(effect, color, cardName)
        FS4.CardEngine.runEffectDef(effect.prize, color, cardName)
        if Rooms.getActiveRoomGuid() == effect.sourceCardGuid then
            Rooms.discardAndReplace(color, "Motivo: " .. plain(cardName) .. " vai para o descarte com este resultado.")
        end
        return true
    end

    KINDS.recycle = function(_, color, cardName)
        return FS4.CardEngine.openChoiceModal(color, plain(cardName) .. " — Colocar no descarte", {
            { label = "Cada item da Loja", kind = "flushShop", mustChoose = true },
            { label = "Cada monstro que nao esta sendo atacado", kind = "discardAllMonsters", mustChoose = true }
        })
    end

    -- ------------------------------------------------------------------------
    -- O QUE CADA JOGADOR JA FEZ NO TURNO
    -- ------------------------------------------------------------------------
    -- Sombra da Fome: uma habilidade por turno, com ↷ ou $
    function Rooms.mayActivate(color, clickerColor)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.max1ActAnd1Loot or (D().activationsByColorThisTurn[color] or 0) < 1 then return true end
        FS4.Notifier.warnPlayer(clickerColor, name, "Jogadores nao podem ativar mais de 1 habilidade por turno!")
        return false
    end

    -- Choque Estatico so fere quem ativa um item: personagem e Sala nao sao itens
    function Rooms.onAbilityActivated(color, isItem)
        local counts, rule, name = D().activationsByColorThisTurn, Rooms.getActiveRule()
        counts[color] = (counts[color] or 0) + 1
        if isItem and rule and rule.onItemActivatedDamage then
            FS4.CardEngine.dealNonCombatDamageToPlayer(color, rule.onItemActivatedDamage, "Sala: " .. name)
        end
    end

    -- Pena dos Pobres: enquanto tiver menos almas, um item da Loja por 0c no turno dele. used = acabou de comprar assim
    function Rooms.hasFreeShopBuy(color)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.lowestSoulsFreeShop or color ~= D().activeColor or D().roomFreeBuyUsed then return false end
        return Rooms.isLowestSouls(color), name
    end

    -- Grandeza para os Fracos: um ataque a mais enquanto o jogador ativo tiver menos almas
    function Rooms.syncExtraAttack()
        local d, rule, name = D(), Rooms.getActiveRule()
        if d.phase == "FIM" or not FS4.Config.isValidPlayerColor(d.activeColor) then return end
        local old = tonumber(d.roomExtraAttack) or 0
        local new = rule and rule.lowestSoulsBuff and Rooms.isLowestSouls(d.activeColor) and 1 or 0
        if new == old then return end
        d.roomExtraAttack = new
        d.attacksMax = d.attacksMax + new - old
        d.attacksRemaining = math.max(0, d.attacksRemaining + new - old)
        if new > old then say("TRIGGER", name .. ": +1 ataque neste turno (" .. label(d.activeColor) .. ")", "Tem o menor numero de almas (ou empatou).", d.activeColor) end
        FS4.HUD.refreshAll()
    end

    -- Cego de Raiva: 1 se o jogador ativo ainda deve atacar o baralho e tem como
    function Rooms.owedDeckAttacks()
        local d, rule = D(), Rooms.getActiveRule()
        return rule and rule.mustAttackDeck and not d.deckAttackedThisTurn and FS4.Combat.hasAttackLeft(d.activeColor) and 1 or 0
    end

    -- ------------------------------------------------------------------------
    -- OBJETIVOS SOCIAIS!: as metas valem para a mesa toda e somem quando a carta sai (livro: anotacoes)
    -- ------------------------------------------------------------------------
    local NEEDED, GIFT = 4, 6
    local GOALS = {
        loots = { 5, "jogar 5 cartas de loot" },
        kills = { 3, "matar 3 monstros" },
        gifts = { 1, "dar pelo menos " .. GIFT .. "c a outro jogador de uma so vez" },
        buys = { 3, "comprar 3 itens" },
        sixes = { 3, "rolar um 6 tres vezes" }
    }

    local function goalsDone()
        local progress, n = D().socialGoals or {}, 0
        for key, goal in pairs(GOALS) do if (tonumber(progress[key]) or 0) >= goal[1] then n = n + 1 end end
        return n
    end

    -- true, quantas = a Sala ainda nao pode ser descartada
    function Rooms.isRoomLocked()
        local rule, done = Rooms.getActiveRule(), goalsDone()
        return rule ~= nil and rule.socialGoals == true and done < NEEDED, done
    end

    function Rooms.recordSocialGoal(key)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.socialGoals then return end
        local d = D()
        d.socialGoals = d.socialGoals or {}
        local progress = d.socialGoals
        progress[key] = (tonumber(progress[key]) or 0) + 1
        if progress[key] ~= GOALS[key][1] then return end
        local done = goalsDone()
        say("TURNO", name .. ": meta concluida (" .. done .. " de " .. NEEDED .. ")", GOALS[key][2] .. ".")
        if done ~= NEEDED then return end
        for _, c in ipairs(players()) do FS4.CardEngine.executeEffect({ kind = "gainTreasure", amount = 2 }, c, name) end
        say("TURNO", name .. ": cada jogador ganha 2 tesouros!", "4 metas concluidas. Agora a Sala pode ser descartada.")
    end

    function Rooms.onCoinsGiven(amount) if amount >= GIFT then Rooms.recordSocialGoal("gifts") end end

    -- Troca livre entre jogadores (livro: Bartering), pelo clique direito na carta
    function Rooms.offerGift(giver)
        if not FS4.Config.isValidPlayerColor(giver) then return end
        if FS4.TableAPI.getCoins(giver) < GIFT then return FS4.Notifier.warnPlayer(giver, "Moedas insuficientes", "Voce precisa de " .. GIFT .. "c para dar.") end
        FS4.CardEngine.openTargetPicker(giver, "Dar " .. GIFT .. "c a outro jogador", { kind = "giveCoins", amount = GIFT }, "chooseOtherPlayer")
    end
    KINDS.giveCoins = function(effect, dest, cardName)
        local giver, n = effect.casterColor, effect.amount
        if FS4.TableAPI.getCoins(giver) < n then return false end
        FS4.TableAPI.changeCoins(giver, -n)
        FS4.TableAPI.changeCoins(dest, n, false, true) -- receber nao e ganhar
        say("LOOT", label(giver) .. " deu " .. n .. "c a " .. label(dest), cardName .. ".", giver)
        Rooms.onCoinsGiven(n)
        return true
    end

    -- Uma carta de Sala chegou ao lugar: as anotacoes da anterior nao valem mais
    function Rooms.noteRoom(guid)
        local d = D()
        if not guid or guid == d.roomInPlay then return end
        d.roomInPlay, d.socialGoals = guid, nil
    end
end
