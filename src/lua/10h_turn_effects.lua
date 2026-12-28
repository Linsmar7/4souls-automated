-- ============================================================================
-- 10h_turn_effects.lua — Efeitos que mudam o que se pode fazer neste turno: mais jogadas de loot, compras e ataques,
-- bonus de ataque e de dado, recompensas em dobro, itens protegidos, outros jogadores calados, turno extra ou encerrado
-- ============================================================================

FS4 = FS4 or {}

do
    local TurnEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, warn, signed, valid, everyone, isAlive = Common.data, Common.say, Common.label, Common.plain, Common.warn, Common.signed, Common.valid, Common.everyone, Common.isAlive
    local modal = Common.modal
    local amountOf = CardEngine.amountOf
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI
    local monsters = FS4.MonsterSlots.monsters

    -- ------------------------------------------------------------------------
    -- MAIS UMA VEZ NO TURNO
    -- ------------------------------------------------------------------------
    local function sayExtra(cardName, amount, what, color)
        say("TRIGGER", cardName .. ": +" .. amount .. " " .. what, "Efeito automatico de " .. cardName .. " para " .. label(color) .. ".", color)
        return true
    end
    KINDS.extraLootPlay = function(effect, color, cardName)
        FS4.Stack.grantLootPlay(color, amountOf(effect))
        return sayExtra(cardName, amountOf(effect), "jogada de Loot", color)
    end

    -- Caixa!: qualquer numero de loots, para quem usou (tambem fora da vez)
    KINDS.unlimitedLootPlays = function(_, color, cardName)
        FS4.Stack.grantLootPlay(color, 99)
        say("LOOT", cardName .. ": " .. label(color) .. " joga loot sem limite neste turno!", cardName .. " destruida.", color)
        FS4.HUD.refreshAll()
        return true
    end
    KINDS.extraShopBuy = function(effect, color, cardName)
        local d, amount = D(), amountOf(effect)
        d.shopBuysMax = (d.shopBuysMax or 1) + amount
        d.shopBuysRemaining = (d.shopBuysRemaining or 0) + amount
        return sayExtra(cardName, amount, "compra na Loja", color)
    end
    KINDS.extraAttack = function(effect, color, cardName)
        FS4.Combat.addAttacks(amountOf(effect))
        return sayExtra(cardName, amountOf(effect), "ataque extra", color)
    end
    KINDS.extraMandatoryAttack = function(effect, color, cardName)
        local d, amount, reason = D(), amountOf(effect), tostring(effect.desc or cardName)
        FS4.Combat.addAttacks(amount)
        d.mandatoryAttacksRemaining = (d.mandatoryAttacksRemaining or 0) + amount
        d.mandatoryAttackReason = reason
        say("MONSTRO", cardName .. ": +" .. amount .. " ataque OBRIGATORIO!", reason .. " — voce deve atacar antes de encerrar o turno.", color)
        FS4.HUD.refreshTopBar()
        return true
    end
    -- Chave de ouro: ataques ao BARALHO sem limite; os outros alvos continuam gastando ataque
    KINDS.goldenKey = function(_, color, cardName)
        D().freeDeckAttacks = true
        say("TRIGGER", cardName .. ": ataques ao baralho de monstros sem limite", "O jogador da vez, ate o fim do turno.", color)
        FS4.HUD.refreshAll()
        return true
    end

    -- Manual do Monstro: o jogador ativo deve atacar aquele monstro neste turno, se puder
    KINDS.manualAsk = function(effect, color, cardName)
        local opts = {}
        for _, m in ipairs(monsters()) do
            if FS4.MonstersExtra.canBeAttacked(m.guid) then table.insert(opts, { label = m.name .. " (espaco " .. m.slotId .. ")", kind = "manualPick", targetGuid = m.guid, itemName = m.name, cardGuid = effect.cardGuid, mustChoose = true }) end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha monstro que possa ser atacado.") end
        return modal(color, plain(cardName) .. " — Qual monstro deve ser atacado?", opts)
    end
    KINDS.manualPick = function(effect, color, cardName)
        for _, m in ipairs(monsters()) do
            if m.guid == effect.targetGuid then
                D().treasureTurn.book = m.guid
                say("MONSTRO", plain(cardName) .. ": " .. label(D().activeColor) .. " deve atacar " .. m.name .. "!", "Neste turno, se ainda puder atacar.", D().activeColor)
                FS4.HUD.refreshAll()
                return true
            end
        end
        return KINDS.manualAsk(effect, color, cardName)
    end
    -- Monstro que o Manual mandou atacar e que ainda esta em jogo: guid, nome
    function TurnEffects.getBookTarget()
        local guid = D().treasureTurn.book
        for _, m in ipairs(guid and monsters() or {}) do
            if m.guid == guid and FS4.MonstersExtra.canBeAttacked(guid) then return guid, m.name end
        end
        return nil
    end
    function TurnEffects.onAttackDeclared(guid)
        if guid and guid == D().treasureTurn.book then D().treasureTurn.book = nil end
    end

    -- ------------------------------------------------------------------------
    -- ATAQUE E DADO ATE O FIM DO TURNO
    -- ------------------------------------------------------------------------
    KINDS.tempAttackBonus = function(effect, color, cardName)
        local amount = amountOf(effect)
        Common.addTo("tempAttackBonusByColor", color, amount)
        say("TRIGGER", cardName .. ": +" .. amount .. " ATK ate o fim do turno (" .. label(color) .. ")", "Bonus temporario de ataque aplicado automaticamente nos combates deste turno.", color)
        return true
    end
    -- XI. Forca: o ataque a mais e do escolhido. Fora da vez dele, nao ha como usar
    KINDS.strengthBuff = function(_, color, cardName)
        local d = D()
        KINDS.tempAttackBonus({ amount = 1 }, color, cardName)
        if color ~= d.activeColor then
            warn(color, cardName, "O ataque a mais so serviria na sua vez: voce ganhou apenas +1 de ataque.")
        else
            d.attacksMax, d.attacksRemaining = (d.attacksMax or 1) + 1, (d.attacksRemaining or 0) + 1
            say("TRIGGER", cardName .. ": +1 ataque neste turno (" .. label(color) .. ")", "Pode atacar mais uma vez.", color)
        end
        FS4.HUD.refreshAll()
        return true
    end
    KINDS.tempRollBonus = function(effect, color, cardName)
        local amount = amountOf(effect)
        Common.addTo("tempRollBonusByColor", color, amount)
        say("TRIGGER", cardName .. ": " .. signed(amount) .. " em rolagens de ataque no turno (" .. label(color) .. ")", "Bonus temporario de rolagem aplicado automaticamente neste turno.", color)
        return true
    end
    -- III. A Imperatriz
    KINDS.empressBuff = function(_, color, cardName)
        Common.addTo("tempAttackBonusByColor", color, 1)
        Common.addTo("tempAllRollsBonusByColor", color, 1)
        say("TRIGGER", cardName .. ": +1 ATK e +1 em todos os dados para " .. label(color) .. "!", "III. A Imperatriz ativa ate o fim do turno.", color)
        return true
    end
    -- Com monsterGuid, muda so aquele monstro (Fistula, Assombracao, Brownie, Mamae!, Magnetita);
    -- sem ele, os monstros que o jogador atacar
    KINDS.tempMonsterRollMod = function(effect, color, cardName)
        local amount = amountOf(effect)
        if effect.monsterGuid then
            local total = Common.addTo("monsterRollModByGuid", effect.monsterGuid, amount)
            say("TRIGGER", cardName .. ": " .. tostring(effect.monsterName or "monstro") .. " tem " .. signed(amount) .. " de dado", "So este monstro, ate o fim do turno (total " .. total .. ").", color)
            return true
        end
        Common.addTo("monsterRollModByColor", color, amount)
        say("TRIGGER", cardName .. ": monstros atacados tem " .. signed(amount) .. " de dado",
            "Ate o fim do turno, a rolagem necessaria dos monstros atacados por " .. label(color) .. " mudou em " .. signed(amount) .. ".", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- REGRAS QUE VALEM ATE O FIM DO TURNO
    -- ------------------------------------------------------------------------
    KINDS.doubleRewardsThisTurn = function(_, color, cardName)
        local d = D()
        d.rewardMultiplierThisTurn = (tonumber(d.rewardMultiplierThisTurn) or 1) * 2
        say("TRIGGER", cardName .. ": Recompensas DOBRADAS este turno!", "Multiplicador de recompensas agora e x" .. d.rewardMultiplierThisTurn .. " ate o fim do turno.", color)
        return true
    end
    KINDS.silenceOthersThisTurn = function(_, color, cardName)
        D().silencedExceptColor = color
        say("TRIGGER", cardName .. ": outros jogadores silenciados!", "Outros jogadores nao podem jogar Loots ou ativar itens ate o fim do turno (" .. label(color) .. ").", color)
        return true
    end
    KINDS.makeItemsEternalThisTurn = function(_, color, cardName)
        local d = D()
        d.eternalItemsThisTurn = d.eternalItemsThisTurn or {}
        d.eternalItemsThisTurn[color] = true
        say("TRIGGER", cardName .. ": itens de " .. label(color) .. " sao ETERNOS este turno!", "Nenhum item de " .. label(color) .. " pode ser destruido ate o fim do turno.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- TURNO EXTRA E FIM DO TURNO
    -- ------------------------------------------------------------------------
    -- XIX. O Sol: turno extra de quem usou, depois deste. A carta vai para o fundo do baralho
    KINDS.theSunExtraTurn = function(effect, color, cardName)
        local d = D()
        if d.extraTurnForColor then table.insert(d.extraTurnQueue, color) else d.extraTurnForColor = color end
        TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card)
            local guid = card.getGUID()
            FS4.DeckLook.whenFree("LOOT", function()
                local still = getObjectFromGUID(guid)
                if valid(still) then TableAPI.putInDeck(still, "LOOT", true) end
            end)
        end)
        say("TURNO", cardName .. ": " .. label(color) .. " ganhou um turno extra", "Logo depois deste turno. A carta foi para o fundo do baralho.", color)
        return true
    end
    -- "Cancele tudo que nao foi resolvido e termine o turno" (0. O Tolo, Armadilha!, Steven...).
    -- Um ataque obrigatorio nao impede: nao e o jogador que passa a vez
    KINDS.theFoolEndTurn = function(_, color, cardName)
        if FS4.Combat.isActive() then FS4.Combat.endCombat("Cancelado por " .. cardName, true) end
        FS4.Stack.clearAll(color)
        say("TURNO", cardName .. ": Pilha cancelada e turno encerrado!", cardName .. " cancelou tudo que nao se resolveu e finalizou o turno.", color)
        Wait.time(function() FS4.TurnEngine.passTurn(color, true) end, 0.45)
        return true
    end

    -- Plano C: a morte de todos espera o fim deste turno
    KINDS.planC = function(_, color, cardName)
        KINDS.killAnyMonster({}, color, cardName)
        D().planC = color
        say("MORTE", "PLANO C: no fim do turno TODOS os jogadores morrem!", "Plano C destruido por " .. label(color) .. ".", color)
        return true
    end

    function TurnEffects.onTurnEnd()
        local d = D()
        local caster = d.planC
        if not caster then return end
        d.planC = nil
        for _, c in ipairs(everyone(d.activeColor)) do
            if isAlive(c) then FS4.PlayerFights.withKiller(caster, function() KINDS.killPlayer({}, c, "Plano C") end) end
        end
    end

    FS4.TurnEffects = TurnEffects
end
