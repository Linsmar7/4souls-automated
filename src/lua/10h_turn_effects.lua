-- ============================================================================
-- 10h_turn_effects.lua — Efeitos que mudam o que se pode fazer neste turno: mais jogadas de loot, compras e ataques,
-- bonus de ataque e de dado, recompensas em dobro, itens protegidos e outros jogadores calados
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local amountOf = CardEngine.amountOf
    local Common = FS4.Common
    local say, label, signed = Common.say, Common.label, Common.signed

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

    KINDS.extraShopBuy = function(effect, color, cardName)
        local d, amount = FS4.State.data, amountOf(effect)
        d.shopBuysMax = (d.shopBuysMax or 1) + amount
        d.shopBuysRemaining = (d.shopBuysRemaining or 0) + amount
        return sayExtra(cardName, amount, "compra na Loja", color)
    end

    KINDS.extraAttack = function(effect, color, cardName)
        FS4.Combat.addAttacks(amountOf(effect))
        return sayExtra(cardName, amountOf(effect), "ataque extra", color)
    end

    KINDS.extraMandatoryAttack = function(effect, color, cardName)
        local d, amount, reason = FS4.State.data, amountOf(effect), tostring(effect.desc or cardName)
        FS4.Combat.addAttacks(amount)
        d.mandatoryAttacksRemaining = (d.mandatoryAttacksRemaining or 0) + amount
        d.mandatoryAttackReason = reason
        say("MONSTRO", cardName .. ": +" .. amount .. " ataque OBRIGATORIO!", reason .. " — voce deve atacar antes de encerrar o turno.", color)
        FS4.HUD.refreshTopBar()
        return true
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
        local d = FS4.State.data
        d.rewardMultiplierThisTurn = (tonumber(d.rewardMultiplierThisTurn) or 1) * 2
        say("TRIGGER", cardName .. ": Recompensas DOBRADAS este turno!", "Multiplicador de recompensas agora e x" .. d.rewardMultiplierThisTurn .. " ate o fim do turno.", color)
        return true
    end

    KINDS.silenceOthersThisTurn = function(_, color, cardName)
        FS4.State.data.silencedExceptColor = color
        say("TRIGGER", cardName .. ": outros jogadores silenciados!", "Outros jogadores nao podem jogar Loots ou ativar itens ate o fim do turno (" .. label(color) .. ").", color)
        return true
    end

    KINDS.makeItemsEternalThisTurn = function(_, color, cardName)
        local d = FS4.State.data
        d.eternalItemsThisTurn = d.eternalItemsThisTurn or {}
        d.eternalItemsThisTurn[color] = true
        say("TRIGGER", cardName .. ": itens de " .. label(color) .. " sao ETERNOS este turno!", "Nenhum item de " .. label(color) .. " pode ser destruido ate o fim do turno.", color)
        return true
    end
end
