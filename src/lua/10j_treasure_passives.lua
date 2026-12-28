-- ============================================================================
-- 10j_treasure_passives.lua — Tesouros pagos e passivos conferidos carta por carta (etapa 8c)
-- Chamado pelos ganchos de 04 (Loja), 05 (turno), 09 (luta e morte), 10 e 10c. Cada janela confere a mesa
-- de novo ao ser respondida.
-- ============================================================================

FS4 = FS4 or {}

do
    local Treasures = FS4.Treasures
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local DEFS = FS4.CustomCards.DEFS

    local function D() return FS4.State.data end
    local function label(c) return FS4.Config.getPlayerLabel(c) end
    local function colorName(c) return FS4.Config.getColorName(c) end
    local function valid(o) return FS4.TableAPI.isValid(o) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function has(color, guid)
        if not CardEngine.isAround(guid) then return false end
        return CardEngine.hasBoardGuid(color, guid)
    end
    local function modal(color, title, opts) return CardEngine.openChoiceModal(color, title, opts) end
    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end
    local function others(color) return FS4.Combat.playersAfter(color) end
    local function everyone(color) return FS4.GroupFights.turnOrderFrom(color) end
    local itemsOf = Treasures.itemsOf
    local function findItem(color, guid)
        for _, it in ipairs(itemsOf(color)) do if it.guid == guid then return it end end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- ITENS PAGOS
    -- ------------------------------------------------------------------------
    DEFS["31526c"].paid[1].effect = { kind = "forceDiscardLoot", target = "choosePlayer", amount = 2, mustChoose = true } -- Athame: um jogador

    -- Bateria de Carro: ate 3 outros itens em jogo
    Treasures.onActivate("07e928", function(ctx)
        KINDS.rechargeItems({ except = ctx.guid, optional = true, amount = 3 }, ctx.ownerColor, ctx.name)
    end)

    -- "Roube um item nao eterno de um jogador" (Contrato de Baixo, Pague para Jogar). Roubar nao e ganhar
    local function stealable(color)
        local list = {}
        for _, c in ipairs(others(color)) do
            for _, it in ipairs(itemsOf(c)) do table.insert(list, { guid = it.guid, name = it.name, owner = c }) end
        end
        return list
    end
    KINDS.stealPlayerItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(stealable(color)) do
            table.insert(opts, { label = "Roubar: " .. it.name .. " (" .. colorName(it.owner) .. ")", kind = "stealPlayerItemPick", targetGuid = it.guid, victimColor = it.owner, mustChoose = true })
        end
        if not opts[1] then
            say("TRIGGER", plain(cardName) .. ": nao ha item para roubar", "Nenhum outro jogador tem item nao eterno.", color)
            return true
        end
        return modal(color, plain(cardName) .. " — Roubar qual item?", opts)
    end
    KINDS.stealPlayerItemPick = function(effect, color, cardName)
        local it = findItem(effect.victimColor, effect.targetGuid)
        if not it then return KINDS.stealPlayerItem({}, color, cardName) end
        CardEngine.receivedNotGained(effect.targetGuid, color)
        return CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = effect.targetGuid, destColor = color }, color, it.name)
    end
    local function refuseSteal(ctx) return not stealable(ctx.ownerColor)[1] and "Nenhum outro jogador tem item nao eterno para roubar." or nil end

    DEFS["990df1"].paid[1].handler = function(ctx) KINDS.stealPlayerItem({}, ctx.ownerColor, ctx.name) end -- Pague para Jogar
    DEFS["990df1"].paid[1].refuse = refuseSteal

    -- Contrato de Baixo: o custo sao DOIS itens seus
    DEFS["c90829"].paid[1].effect = nil
    DEFS["c90829"].paid[1].oneAtATime = true
    DEFS["c90829"].paid[1].refuse = function(ctx)
        if #itemsOf(ctx.ownerColor) < 2 then return "Voce precisa ter 2 itens que possam ser destruidos." end
        return refuseSteal(ctx)
    end
    DEFS["c90829"].paid[1].handler = function(ctx) KINDS.contractPick({ left = 2 }, ctx.ownerColor, ctx.name) end
    KINDS.contractPick = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(itemsOf(color)) do
            if it.guid ~= effect.first then
                -- Antes de destruir o primeiro ainda da para desistir
                table.insert(opts, { label = "Destruir: " .. it.name, kind = "contractDestroy", targetGuid = it.guid, left = effect.left, first = effect.first, mustChoose = effect.left < 2 })
            end
        end
        if #opts < effect.left then
            FS4.Notifier.warnPlayer(color, plain(cardName), "Faltam itens para destruir: nada foi roubado.")
            return true
        end
        return modal(color, plain(cardName) .. " — Destruir 2 itens seus (falta" .. (effect.left > 1 and "m " or " ") .. effect.left .. ")", opts)
    end
    KINDS.contractDestroy = function(effect, color, cardName)
        local it = findItem(color, effect.targetGuid)
        if not it then return KINDS.contractPick(effect, color, cardName) end
        if CardEngine.tryInterceptDestroy(it.guid, color, it.name) then -- nao foi destruido: nao conta como pago
            return KINDS.contractPick({ left = effect.left, first = effect.first }, color, cardName)
        end
        FS4.TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
        CardEngine.onCardDestroyed(it.guid, color, it.name)
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " destruiu " .. it.name, "Custo de " .. plain(cardName) .. ".", color)
        if effect.left > 1 then return KINDS.contractPick({ left = effect.left - 1, first = it.guid }, color, cardName) end
        return KINDS.stealPlayerItem({}, color, cardName)
    end

    -- Maquina de Doacao: entregar outro item nao eterno seu e o custo dos 8c
    local function donations(color, machine)
        local list = {}
        for _, it in ipairs(itemsOf(color)) do if it.guid ~= machine then table.insert(list, it) end end
        return list
    end
    DEFS["b740cd"].paid[1].effect = nil
    DEFS["b740cd"].paid[1].refuse = function(ctx) return not donations(ctx.ownerColor, ctx.guid)[1] and "Voce nao tem outro item nao eterno para dar." or nil end
    DEFS["b740cd"].paid[1].handler = function(ctx) KINDS.donatePick({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end
    KINDS.donatePick = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(donations(color, effect.cardGuid)) do table.insert(opts, { label = "Dar: " .. it.name, kind = "donateTo", targetGuid = it.guid, cardGuid = effect.cardGuid }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Dar qual item?", opts)
    end
    KINDS.donateTo = function(effect, color, cardName)
        local opts = {}
        for _, c in ipairs(others(color)) do table.insert(opts, { label = "Dar para " .. colorName(c), kind = "donateDone", targetGuid = effect.targetGuid, cardGuid = effect.cardGuid, destColor = c }) end
        if #opts == 1 then return KINDS.donateDone(opts[1], color, cardName) end
        return modal(color, plain(cardName) .. " — Dar a quem?", opts)
    end
    KINDS.donateDone = function(effect, color, cardName)
        local it = findItem(color, effect.targetGuid)
        if not it then return KINDS.donatePick(effect, color, cardName) end
        CardEngine.receivedNotGained(it.guid, effect.destColor)
        CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = it.guid, destColor = effect.destColor }, color, it.name)
        return CardEngine.executeEffect({ kind = "gainCoins", amount = 8 }, color, plain(cardName))
    end

    -- O Pote: um jogador ou um monstro
    DEFS["fbc3d2"].paid[1].effect = { kind = "preventDamage", target = "chooseMonsterOrPlayer", amount = 1, mustChoose = true }
    function Treasures.shieldMonster(guid, amount, name, color, cardName)
        local shield = D().treasureTurn.monsterShield
        shield[guid] = (shield[guid] or 0) + amount
        say("TRIGGER", plain(cardName) .. ": previne " .. amount .. " de dano em " .. name, "O proximo dano que ele sofreria neste turno.", color)
    end
    -- Combat: quanto do dano em um monstro sobra depois do escudo
    function Treasures.monsterDamage(guid, amount, name)
        local shield = D().treasureTurn.monsterShield
        local blocked = math.min(shield[guid or ""] or 0, amount)
        if blocked <= 0 then return amount end
        shield[guid] = shield[guid] - blocked
        say("TRIGGER", "O Pote preveniu " .. blocked .. " de dano em " .. tostring(name), "Era o proximo dano neste turno.", D().activeColor)
        return amount - blocked
    end

    -- Terra Sagrada: a carta de cima do descarte (o monte do descarte fica com a face para cima)
    DEFS["be894c"].paid[1].refuse = function() return not valid(FS4.TableAPI.getDiscardObject("LOOT")) and "O descarte de loot esta vazio." or nil end
    DEFS["be894c"].paid[1].handler = function(ctx)
        FS4.ItemAsks.takeTopDiscard(ctx.ownerColor)
        say("LOOT", ctx.name .. ": " .. label(ctx.ownerColor) .. " pegou o topo do descarte de loot", "Removeu 3 pontos.", ctx.ownerColor)
    end

    -- Moeda Trapaceira: itens "$" custam 1c a menos para ativar. Salas nao sao itens
    function Treasures.activationCost(color, cost, isItemCard)
        return math.max(0, cost - (isItemCard and has(color, "fbd4db") and 1 or 0))
    end

    -- ------------------------------------------------------------------------
    -- REACOES A UM NUMERO NO DADO. effect.rollerColor = quem rolou. "Pode" sempre deixa recusar
    -- ------------------------------------------------------------------------
    local function decline(text) return { label = text or "Nao fazer nada", kind = "nothing", onClose = true } end

    -- Saco de Moedas, Mosca Inteligente: "voce pode recarregar isso"
    KINDS.mayRechargeSelf = function(effect, color, cardName)
        local card = getObjectFromGUID(effect.cardGuid or "")
        if not valid(card) or not FS4.CardButtons.isCardTapped(card, color) then return true end
        return modal(color, plain(cardName) .. " — Recarregar?", { { label = "Recarregar " .. plain(cardName), kind = "rechargeSelf", cardGuid = effect.cardGuid }, decline("Nao recarregar") })
    end

    -- Aranha Robo: so monstro sem ataque; a carta do topo entra no lugar
    KINDS.roboSpider = function(_, color, cardName) return KINDS.discardMonsterOrRoom({ noRoom = true, onlyMonster = true, optional = true }, color, cardName) end

    -- Barbeador da Mamae
    KINDS.hurtRoller = function(effect, color, cardName)
        local roller = effect.rollerColor
        if not roller or FS4.TableAPI.getLife(roller) <= 0 then return true end
        return modal(color, plain(cardName) .. " — " .. label(roller) .. " rolou 6", { { label = "Causar 1 de dano a " .. colorName(roller), kind = "hurtRollerNow", rollerColor = roller }, decline("Nao causar dano") })
    end
    KINDS.hurtRollerNow = function(effect, color, cardName)
        return CardEngine.applyEffectToPlayer(color, effect.rollerColor, { kind = "dealDamage", amount = 1 }, plain(cardName))
    end

    -- Bug do Milenio!: um item de quem rolou
    KINDS.rerollRollerItem = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(effect.rollerColor and itemsOf(effect.rollerColor) or {}) do table.insert(opts, { label = "Rerolar: " .. it.name, kind = "rerollRollerPick", targetGuid = it.guid, rollerColor = effect.rollerColor }) end
        if not opts[1] then return true end
        table.insert(opts, decline("Nao rerolar nada"))
        return modal(color, plain(cardName) .. " — Item de " .. label(effect.rollerColor), opts)
    end
    KINDS.rerollRollerPick = function(effect, color, cardName)
        if not findItem(effect.rollerColor, effect.targetGuid) then return KINDS.rerollRollerItem(effect, color, cardName) end
        return KINDS.rerollItemGuid({ targetGuid = effect.targetGuid }, color, cardName)
    end

    -- Caixa da Mamae
    KINDS.mayLootThenDiscard = function(_, color, cardName)
        return modal(color, plain(cardName) .. " — Pegar 1 loot e descartar 1?", { { label = "Loot 1, depois descartar 1", kind = "lootThenDiscard", amount = 1 }, decline() })
    end

    -- O D10
    KINDS.mayPlaceTopMonster = function(_, color, cardName)
        if not FS4.Loots.freeSlots()[1] then return true end
        return modal(color, plain(cardName) .. " — Por o topo dos monstros em jogo?", { { label = "Escolher o espaco", kind = "placeTopMonsterNonCombat" }, decline() })
    end

    -- Ampulheta: desativa um item de qualquer jogador
    KINDS.hourglass = function(_, color, cardName)
        local opts = {}
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do
                if CardEngine.isRechargeableItem(e.realGuid) and valid(e.obj) and not FS4.CardButtons.isCardTapped(e.obj, c) then
                    table.insert(opts, { label = "Desativar: " .. e.name .. " (" .. colorName(c) .. ")", kind = "hourglassPick", targetGuid = e.realGuid, itemOwnerColor = c })
                end
            end
        end
        if not opts[1] then return true end
        table.insert(opts, decline("Nao desativar nada"))
        return modal(color, plain(cardName) .. " — Desativar um item?", opts)
    end
    KINDS.hourglassPick = function(effect, color, cardName)
        local card, owner = getObjectFromGUID(effect.targetGuid), effect.itemOwnerColor
        if not valid(card) or FS4.CardButtons.findCardOwner(card) ~= owner or FS4.CardButtons.isCardTapped(card, owner) then return KINDS.hourglass({}, color, cardName) end
        card.setRotationSmooth({ 0, (FS4.Config.COLOR_INFO[owner].rotY + 90) % 360, FS4.TableAPI.sideZ(card) }, false, false)
        say("TRIGGER", plain(cardName) .. ": desativou " .. FS4.TableAPI.getCardDisplayName(card, "Item"), "Escolha de " .. label(color) .. "; o item e de " .. label(owner) .. ".", color)
        return true
    end

    -- Dedo!: um item seu por um de quem rolou
    KINDS.fingerSwap = function(effect, color, cardName)
        local roller, opts = effect.rollerColor, {}
        if not itemsOf(color)[1] then return true end
        for _, it in ipairs(itemsOf(roller)) do table.insert(opts, { label = "Pegar: " .. it.name, kind = "fingerMine", rollerColor = roller, targetGuid = it.guid }) end
        if not opts[1] then return true end
        table.insert(opts, decline("Nao trocar"))
        return modal(color, plain(cardName) .. " — Trocar com " .. label(roller) .. "?", opts)
    end
    KINDS.fingerMine = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(itemsOf(color)) do table.insert(opts, { label = "Dar: " .. it.name, kind = "fingerDone", rollerColor = effect.rollerColor, targetGuid = effect.targetGuid, mine = it.guid }) end
        table.insert(opts, decline("Nao trocar"))
        return modal(color, plain(cardName) .. " — Dar qual item em troca?", opts)
    end
    KINDS.fingerDone = function(effect, color, cardName)
        if not findItem(color, effect.mine) or not findItem(effect.rollerColor, effect.targetGuid) then return KINDS.fingerSwap(effect, color, cardName) end
        return Treasures.swapCards(effect.mine, color, effect.targetGuid, effect.rollerColor, cardName)
    end

    -- Chamado por TExtra.onAnyRollResolved
    function Treasures.onNumberRolled(roller, value, isAttack)
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(D().activeColor)) do
            if value == 2 and has(c, "37fc48") then KINDS.hourglass({}, c, FS4.CardsDB["37fc48"].nome) end
            if value == 2 and c ~= roller and has(c, "d95f7b") then KINDS.fingerSwap({ rollerColor = roller }, c, FS4.CardsDB["d95f7b"].nome) end
        end
        -- Ipecac: "cada vez que voce rolar uma jogada de ataque de 6"
        if isAttack and value == 6 and has(roller, "8a36dc") then
            CardEngine.runEffectDef({ kind = "dealDamage", amount = 1, target = "otherPlayers" }, roller, FS4.CardsDB["8a36dc"].nome)
        end
    end

    -- ------------------------------------------------------------------------
    -- DANO CAUSADO: Cabeca do Keeper (qualquer dano), Enxofre e Faca da Mamae (combate em monstro)
    -- ------------------------------------------------------------------------
    local KEEPERS_HEAD = "644be7"
    function Treasures.onDamageDealt(color, amount)
        if not color or amount <= 0 or amount >= 99 or not has(color, KEEPERS_HEAD) then return end
        FS4.TableAPI.changeCoins(color, 1)
        say("TRIGGER", FS4.CardsDB[KEEPERS_HEAD].nome .. ": +1c (" .. label(color) .. ")", "Causou dano.", color)
    end
    function Treasures.onPlayerKilled(dead, killer)
        if not killer or killer == dead or not has(killer, KEEPERS_HEAD) then return end
        FS4.TableAPI.changeCoins(killer, 2)
        say("TRIGGER", FS4.CardsDB[KEEPERS_HEAD].nome .. ": +2c (" .. label(killer) .. ")", "Matou " .. label(dead) .. ".", killer)
    end
    function Treasures.onCombatDamageToMonster(color, roll)
        if has(color, "c8a151") then
            CardEngine.openTargetPicker(color, FS4.CardsDB["c8a151"].nome .. " — 1 de dano a outro jogador", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseOtherPlayer")
        end
        if roll == 6 and has(color, "3ba083") then
            CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 1 }, color, FS4.CardsDB["3ba083"].nome)
        end
    end

    -- ------------------------------------------------------------------------
    -- PONTOS E NIVEIS QUE MUDAM O ATAQUE: Achocolatado (2 pontos), Doguinho Sangrento (nivel 4+)
    -- ------------------------------------------------------------------------
    DEFS["e4009a"].hasLevels = true
    function Treasures.getAttackBonuses(color)
        local list = {}
        local milk, m = has(color, "516e61")
        if milk and FS4.CustomCards.getCounters(m.realGuid) == 2 then table.insert(list, { 1, "Achocolatado" }) end
        local dog, g = has(color, "e4009a")
        if dog and FS4.CustomCards.getCounters(g.realGuid) >= 4 then table.insert(list, { 1, "Doguinho Sangrento nivel 4+" }) end
        return list
    end
    -- "Monstros tem +1 dado no seu turno": Bebe Assombrado, Polifemo
    function Treasures.getMonsterRollMod(active) return (has(active, "b6af15") and 1 or 0) + (has(active, "66c838") and 1 or 0) end

    -- ------------------------------------------------------------------------
    -- INICIO E FIM DO TURNO DO DONO
    -- ------------------------------------------------------------------------
    local function nameOf(guid) return FS4.CardsDB[guid].nome end
    local function hand(color) return FS4.Combat.getHandLootCards(color) end
    -- Destroi um item do proprio jogador. false = algo salvou o item
    local function destroyOwn(it, color, reason)
        if CardEngine.tryInterceptDestroy(it.guid, color, it.name) then return false end
        FS4.TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
        CardEngine.onCardDestroyed(it.guid, color, it.name)
        say("TRIGGER", label(color) .. " destruiu " .. it.name, reason, color)
        return true
    end

    -- "+1 loot durante sua etapa de saque": Bolsa da Mamae, Porta Moedas da Mae, Cauda do Guppy
    function Treasures.extraLootStep(color)
        local n = 0
        for _, g in ipairs({ "b65d5f", "d7afa3", "c4d942" }) do if has(color, g) then n = n + 1 end end
        return n
    end

    -- "+1 ataque / compra / loot / ataque no seu turno" vale tambem se o tesouro chegar no meio do turno.
    -- granted lembra quem ja deu o bonus neste turno
    local function startBonuses(color)
        local list = {}
        for _, e in ipairs(CardEngine.scanPlayerBoard(color)) do
            local rule = CardEngine.ruleGuid(e.realGuid)
            local db = FS4.CardsDB[rule]
            for _, ef in ipairs(db and db.tipo == "TESOURO" and e.customEffects or {}) do
                if ef.trigger == "onTurnStart" and CardEngine.START_BONUSES[ef.kind] then table.insert(list, { key = e.realGuid .. rule, name = e.name, effect = ef }) end
            end
        end
        return list
    end
    function Treasures.grantLate()
        local d = D()
        if not d.started or d.phase ~= "ACAO" or not FS4.Config.isValidPlayerColor(d.activeColor) then return end
        for _, b in ipairs(startBonuses(d.activeColor)) do
            if not d.treasureTurn.granted[b.key] then
                d.treasureTurn.granted[b.key] = true
                CardEngine.runEffectDef(b.effect, d.activeColor, b.name)
                FS4.HUD.refreshAll()
            end
        end
    end

    function Treasures.onTurnStart(color)
        for _, b in ipairs(startBonuses(color)) do D().treasureTurn.granted[b.key] = true end
        if has(color, "0a5c97") then KINDS.cookieStart({}, color, nameOf("0a5c97")) end
        if has(color, "7929c3") then
            local all = everyone(color)
            KINDS.toothPick({}, all[math.random(1, #all)], nameOf("7929c3"))
        end
        if has(color, "b6dae7") then KINDS.restock({}, color, nameOf("b6dae7")) end
        local dog, entry = has(color, "e4009a")
        local level = dog and FS4.CustomCards.getCounters(entry.realGuid) or 0
        if level >= 8 then CardEngine.openTargetPicker(color, nameOf("e4009a") .. " — nivel 8+: 1 de dano", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseMonsterOrPlayer") end
        if level >= 10 then CardEngine.runEffectDef({ mode = "rollTable", rollTable = { { min = 1, max = 3, kind = "killPlayer" } } }, color, nameOf("e4009a")) end
    end

    -- Biscoito de Massinha: mexe em um ponto de um item nao eterno; se nao, 1c
    KINDS.cookieStart = function(_, color, cardName)
        return modal(color, plain(cardName) .. " — Inicio do turno", {
            { label = "Por ou tirar 1 ponto de um item", kind = "cookieItem" }, { label = "Ganhar 1c", kind = "gainCoins", amount = 1, onClose = true }
        })
    end
    KINDS.cookieItem = function(_, color, cardName)
        local first, rest = {}, {}
        for _, c in ipairs(everyone(color)) do
            for _, it in ipairs(itemsOf(c)) do
                local n, def = FS4.CustomCards.getCounters(it.guid), DEFS[CardEngine.ruleGuid(it.guid)]
                local uses = n > 0 or (def and def.hasCounters)
                -- Os itens que usam pontos aparecem primeiro
                table.insert(uses and first or rest, { label = it.name .. (uses and ": " .. n .. " pt" or "") .. " (" .. colorName(c) .. ")", kind = n > 0 and "marblesPick" or "cookieAdd", targetGuid = it.guid, itemName = it.name })
            end
        end
        for _, o in ipairs(rest) do table.insert(first, o) end
        table.insert(first, { label = "Nenhum: ganhar 1c", kind = "gainCoins", amount = 1, onClose = true })
        return modal(color, plain(cardName) .. " — Qual item?", first)
    end
    -- Item ainda sem ponto: so da para por
    KINDS.cookieAdd = function(effect, color, cardName)
        local card = getObjectFromGUID(effect.targetGuid)
        local owner = valid(card) and FS4.CardButtons.findCardOwner(card)
        if not owner then return KINDS.cookieItem({}, color, cardName) end
        local db = FS4.CardsDB[CardEngine.ruleGuid(effect.targetGuid)]
        for _, ef in ipairs(db and db.efeitos or {}) do
            if FS4.ItemAsks.COUNTER_TICKS[ef.kind] then return CardEngine.executeEffect({ kind = ef.kind, cardGuid = effect.targetGuid }, owner, effect.itemName) end
        end
        FS4.CustomCards.addCounters(effect.targetGuid, 1, effect.itemName, owner)
        return true
    end

    -- Dente de Monstro: o sorteado escolhe qual item seu destruir
    KINDS.toothPick = function(_, victim, cardName)
        local opts = {}
        for _, it in ipairs(itemsOf(victim)) do table.insert(opts, { label = "Destruir: " .. it.name, kind = "toothDestroy", targetGuid = it.guid, mustChoose = true }) end
        say("TRIGGER", plain(cardName) .. ": sorteou " .. label(victim), opts[1] and "Destroi um item que possui." or "Nao tem item que possa ser destruido.", victim)
        if not opts[1] then return true end
        return modal(victim, plain(cardName) .. " — Destrua um item seu", opts)
    end
    KINDS.toothDestroy = function(effect, victim, cardName)
        local it = findItem(victim, effect.targetGuid)
        if not it then return KINDS.toothPick({}, victim, cardName) end
        destroyOwn(it, victim, "Escolha para " .. plain(cardName) .. ".")
        return true
    end

    -- Reabastecer: qualquer numero de itens da Loja; o que entra no lugar nao pode ser descartado de novo
    KINDS.restock = function(effect, color, cardName)
        local skip, opts = {}, {}
        for _, s in ipairs(effect.skip or {}) do skip[s] = true end
        for _, it in ipairs(Treasures.shopCards()) do
            if not skip[it.slotId] then table.insert(opts, { label = "Descartar: " .. it.name, kind = "restockPick", slotId = it.slotId, targetGuid = it.guid, skip = effect.skip }) end
        end
        if not opts[1] then return true end
        table.insert(opts, decline(effect.skip and "Parar" or "Nao descartar nada"))
        return modal(color, plain(cardName) .. " — Descartar itens da Loja?", opts)
    end
    KINDS.restockPick = function(effect, color, cardName)
        local skip = { effect.slotId }
        for _, s in ipairs(effect.skip or {}) do table.insert(skip, s) end
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if valid(card) and card.getGUID() == effect.targetGuid then FS4.Shop.discardAndReplace(effect.slotId, color) end
        return KINDS.restock({ skip = skip }, color, cardName)
    end

    function Treasures.onOwnerTurnEnd(color)
        -- Fundo do Poco: menos loots na mao do que pontos nele
        local pit, p = has(color, "fa1f3f")
        if pit and FS4.TableAPI.getHandCount(color) < FS4.CustomCards.getCounters(p.realGuid) then
            FS4.TableAPI.drawLootToPlayer(color, 2)
            say("LOOT", nameOf("fa1f3f") .. ": +2 Loot (" .. label(color) .. ")", "Menos loots na mao do que pontos no item.", color)
        end
        if has(color, "0141a7") and hand(color)[1] then -- Pequena Assombracao: obrigatorio
            local opts = {}
            for _, c in ipairs(others(color)) do table.insert(opts, { label = "Dar 1 loot para " .. colorName(c), kind = "secondHandPick", destColor = c, page = 0, mustChoose = true }) end
            if #opts == 1 then CardEngine.executeEffect(opts[1], color, nameOf("0141a7"))
            elseif opts[1] then modal(color, nameOf("0141a7") .. " — Dar 1 loot a quem?", opts) end
        end
        if has(color, "2526ba") and hand(color)[1] then KINDS.goatHead({}, color, nameOf("2526ba")) end
        local soul, s = has(color, "38091b") -- Alma Amaldicoada: so enquanto ainda e item
        if soul then FS4.CustomCards.giveCardToOtherPlayer(s.realGuid, color, s.name, true) end
    end

    -- Cabeca da Cabra: descarta quantos quiser e ganha o mesmo numero
    KINDS.goatHead = function(effect, color, cardName)
        local done, gone, opts = effect.done or {}, {}, {}
        for _, g in ipairs(done) do gone[g] = true end
        for _, h in ipairs(hand(color)) do
            if not gone[h.guid] then table.insert(opts, { label = "Descartar: " .. h.name, kind = "goatDiscard", targetGuid = h.guid, done = done }) end
        end
        if not opts[1] then return KINDS.goatDone({ done = done }, color, cardName) end
        table.insert(opts, { label = #done == 0 and "Nao descartar" or ("Parar e ganhar " .. #done .. " loot"), kind = "goatDone", done = done, onClose = true })
        return modal(color, plain(cardName) .. " — Descartar loots (" .. #done .. " ate agora)", opts)
    end
    KINDS.goatDiscard = function(effect, color, cardName)
        local done, held = {}, false
        for _, g in ipairs(effect.done or {}) do table.insert(done, g) end
        for _, h in ipairs(hand(color)) do if h.guid == effect.targetGuid then held = true end end
        if held then
            CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = effect.targetGuid }, color, plain(cardName))
            table.insert(done, effect.targetGuid)
        end
        return KINDS.goatHead({ done = done }, color, cardName)
    end
    KINDS.goatDone = function(effect, color, cardName)
        if #(effect.done or {}) > 0 then CardEngine.executeEffect({ kind = "drawLoot", amount = #effect.done }, color, plain(cardName)) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- LOJA E TESOUROS GANHOS
    -- ------------------------------------------------------------------------
    -- Moeda Trapaceira: comprar da Loja ou do topo da 1c
    function Treasures.onPurchase(color)
        if not has(color, "fbd4db") then return end
        FS4.TableAPI.changeCoins(color, 1)
        say("LOJA", nameOf("fbd4db") .. ": +1c (" .. label(color) .. ")", "Comprou um tesouro.", color)
    end
    -- Damocles: +1 por ganho, nao importa quantos. Comprar, roubar e receber nao sao ganhar tesouro (livro de regras, p. 22)
    function Treasures.onTreasuresGained(color, howMany)
        if not has(color, "9939fc") then return end
        Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: Damocles da +1 tesouro a cada ganho.", 0) end, 0.95 * howMany)
    end

    -- ------------------------------------------------------------------------
    -- MORTE
    -- ------------------------------------------------------------------------
    local GIVEN_BEFORE = { "0141a7", "8b2bea", "b6af15" }
    local LEAVES = { ["9939fc"] = true, ["0141a7"] = true, ["8b2bea"] = true, ["b6af15"] = true }
    -- Combat.getDeathItems: estes ja sairam quando a pena e paga
    function Treasures.withoutLeaving(items)
        local list = {}
        for _, it in ipairs(items) do if not LEAVES[CardEngine.ruleGuid(it.guid)] then table.insert(list, it) end end
        return list
    end

    local function deathOf(color) return (D().pendingDeaths or {})[color] end
    local function isShadowWindow(victim)
        return function(entry)
            local o = entry.choices and entry.choices[1]
            return o ~= nil and o.kind == "shadowDestroy" and o.victimColor == victim
        end
    end
    function Treasures.isShadowChoosing(victim)
        local pd = deathOf(victim)
        if not pd or not pd.shadow or pd.itemPaid or not Player[pd.shadow].seated then return false end
        local test, d = isShadowWindow(victim), D()
        if d.pendingChoices[pd.shadow] and test(d.pendingChoices[pd.shadow]) then return true end
        for _, e in ipairs(d.pendingChoiceQueue[pd.shadow] or {}) do if test(e) then return true end end
        return false
    end

    -- true (com aviso) = o morto nao pode escolher o item nem fechar o painel antes do dono de Sombra
    function Treasures.waitsForShadow(victim)
        if not Treasures.isShadowChoosing(victim) then return false end
        FS4.Notifier.warnPlayer(victim, "Sombra escolhe o item", label(deathOf(victim).shadow) .. " decide qual item voce destroi.")
        return true
    end

    -- Antes da pena (o painel do morto acabou de abrir)
    function Treasures.onDeath(dead)
        local pd = deathOf(dead)
        -- Saco da Ganancia: os 8c vem antes da pena, entao quem tinha 0c perde 1 deles
        if pd and has(dead, "2a6bac") and pd.lost == 0 and not pd.shield and FS4.TableAPI.getCoins(dead) > 0 then
            FS4.TableAPI.changeCoins(dead, -1)
            pd.lost = 1
        end
        -- Rei Suicida: os 3 loots tambem podem pagar a pena
        if has(dead, "a283a6") then Wait.time(function() FS4.Combat.refreshDeathLoots(dead) end, 1.5) end
        local sword, e = has(dead, "9939fc")
        if sword then destroyOwn({ guid = e.realGuid, name = e.name }, dead, "Damocles e destruido antes da pena de morte.") end
        for _, g in ipairs(GIVEN_BEFORE) do
            local haunt, h = has(dead, g)
            if haunt then FS4.CustomCards.giveCardToOtherPlayer(h.realGuid, dead, h.name, true) end
        end
        if not pd then return end
        for _, c in ipairs(others(dead)) do
            if has(c, "838851") then
                pd.shadow = c
                if pd.lost > 0 then
                    FS4.TableAPI.changeCoins(c, pd.lost)
                    say("TRIGGER", nameOf("838851") .. ": +" .. pd.lost .. "c (" .. label(c) .. ")", "Moedas que " .. label(dead) .. " perdeu ao morrer.", c)
                end
                KINDS.shadowPick({ victimColor = dead }, c, nameOf("838851"))
                break
            end
        end
        FS4.HUD.refreshDeathForColor(dead)
    end

    -- Sombra: o dono escolhe o item que o morto destroi
    KINDS.shadowPick = function(effect, color, cardName)
        local pd, opts = deathOf(effect.victimColor), {}
        if not pd or pd.itemPaid or pd.destroyedItem then return true end
        for _, it in ipairs(pd.items) do table.insert(opts, { label = "Destruir: " .. it.name, kind = "shadowDestroy", victimColor = effect.victimColor, targetGuid = it.guid, mustChoose = true }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Item de " .. label(effect.victimColor), opts)
    end
    KINDS.shadowDestroy = function(effect, color, cardName)
        local pd = deathOf(effect.victimColor)
        if not pd or pd.itemPaid then return true end
        for i, it in ipairs(pd.items) do
            if it.guid == effect.targetGuid and findItem(effect.victimColor, it.guid) then return FS4.Combat.destroyItemForDeath(effect.victimColor, i, true) end
        end
        pd.items = FS4.Combat.withoutCurses(FS4.Combat.getDeathItems(effect.victimColor))
        pd.destroyedItem = #pd.items == 0
        return KINDS.shadowPick(effect, color, cardName)
    end

    -- Painel do morto fechado: a pena foi paga. So agora Mamae Assombrada muda de dono
    function Treasures.onDeathClosed(dead)
        local pd = deathOf(dead)
        if not pd then return end
        if pd.shadow then CardEngine.dropWindows(pd.shadow, isShadowWindow(dead)) end
        local mom, e = has(dead, "2da260")
        if mom then FS4.CustomCards.giveCardToOtherPlayer(e.realGuid, dead, e.name, true) end
    end
end
