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
end
