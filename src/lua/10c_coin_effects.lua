-- ============================================================================
-- 10c_coin_effects.lua — Efeitos que mexem nas moedas
-- ============================================================================

FS4 = FS4 or {}

do
    local CoinEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, players, has = Common.data, Common.say, Common.label, Common.colorName, Common.players, Common.has
    local amountOf = CardEngine.amountOf
    local TableAPI = FS4.TableAPI

    -- ------------------------------------------------------------------------
    -- GANHAR, PERDER E ROUBAR
    -- ------------------------------------------------------------------------
    -- "Efeito automatico de X (texto do efeito)."
    local function automatic(effect, cardName) return "Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ")." end

    KINDS.gainCoins = function(effect, color, cardName)
        local amount = amountOf(effect)
        TableAPI.changeCoins(color, amount)
        say("TRIGGER", cardName .. ": +" .. amount .. "c (" .. label(color) .. ")", automatic(effect, cardName), color)
        return true
    end
    KINDS.loseCoins = function(effect, color, cardName)
        if FS4.LootDiscard.isShielded(color, cardName, "perder dinheiro") then return true end
        local amount = amountOf(effect)
        TableAPI.changeCoins(color, -amount)
        say("TRIGGER", cardName .. ": -" .. amount .. "c (" .. label(color) .. ")", automatic(effect, cardName), color)
        return true
    end
    KINDS.doubleCoins = function(_, color, cardName)
        local coins = TableAPI.getCoins(color)
        if coins > 0 then TableAPI.changeCoins(color, coins) end
        say("LOOT", cardName .. ": moedas dobradas (" .. coins .. "c -> " .. coins * 2 .. "c)", "Efeito automatico de " .. cardName .. " para " .. label(color) .. ".", color)
        return true
    end
    -- A vitima e color; o ladrao e quem usou a carta
    KINDS.stealCoins = function(effect, victim, cardName)
        local thief = effect.casterColor or D().activeColor or victim
        local stolen = math.min(TableAPI.getCoins(victim), math.max(0, amountOf(effect)))
        if stolen > 0 then
            TableAPI.changeCoins(victim, -stolen)
            TableAPI.changeCoins(thief, stolen, false, true) -- roubar nao e ganhar
        end
        say("LOOT", label(thief) .. " roubou " .. stolen .. "c de " .. label(victim), "Efeito automatico de " .. cardName .. ".", thief)
        return true
    end
    KINDS.aceOfDiamonds = function(_, color, cardName)
        local slots = tonumber(D().monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS
        local hand = TableAPI.getHandCount(color)
        local total = slots + hand
        if total > 0 then TableAPI.changeCoins(color, total) end
        say("LOOT", cardName .. ": +" .. total .. "c (" .. label(color) .. ")", slots .. " espaco(s) de monstro + " .. hand .. " loot(s) na mao = +" .. total .. "c.", color)
        return true
    end
    -- XIV. Equilibrio: 1 de dano por 4c, ou 2 por 8c
    KINDS.temperanceChoice = function(effect, color, cardName)
        local damage = amountOf(effect) == 2 and 2 or 1
        local coins = damage * 4
        CardEngine.dealNonCombatDamageToPlayer(color, damage, cardName)
        TableAPI.changeCoins(color, coins)
        say("LOOT", cardName .. ": -" .. damage .. " Vida e +" .. coins .. "c (" .. label(color) .. ")", "XIV. Equilibrio aplicado em " .. label(color) .. ".", color)
        return true
    end
    -- VIII. Justica: quem usou iguala as moedas e os loots aos do escolhido
    KINDS.justiceMatch = function(effect, target, cardName)
        local caster = effect.casterColor or D().activeColor or target
        local coins = math.max(0, TableAPI.getCoins(target) - TableAPI.getCoins(caster))
        local loots = math.max(0, TableAPI.getHandCount(target) - TableAPI.getHandCount(caster))
        if coins > 0 then TableAPI.changeCoins(caster, coins) end
        if loots > 0 then TableAPI.drawLootToPlayer(caster, loots) end
        say("LOOT", cardName .. ": +" .. coins .. "c e +" .. loots .. " Loot (" .. label(caster) .. ")",
            "VIII. Justica igualou moedas e loots de " .. label(caster) .. " aos de " .. label(target) .. ".", caster)
        return true
    end

    KINDS.edenBlessingEnd = function(_, color, cardName)
        if TableAPI.getCoins(color) == 0 then
            TableAPI.changeCoins(color, 6)
            say("LOJA", cardName .. ": +6c (0 moedas)!", "Bencao do Eden disparou no fim do turno.", color)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- MOEDAS PELO DADO
    -- ------------------------------------------------------------------------
    -- effect.roll = o resultado; sem ele, o dado ainda vai ser lancado (Stack.rollThen)
    -- Moeda Torta: quem ativou rola; o escolhido dobra ou perde tudo
    KINDS.crookedPennyTarget = function(effect, color, cardName)
        local roll = effect.roll
        if not roll then return FS4.Stack.rollThen(effect.casterColor or color, color, cardName, effect) end
        local coins, name = TableAPI.getCoins(color), colorName(color)
        if roll <= 3 then
            TableAPI.changeCoins(color, coins)
            say("LOJA", "Moeda Torta (" .. roll .. "): dobrou moedas de " .. name .. "!", "1-3 dobra moedas.", color)
        elseif not FS4.LootDiscard.isShielded(color, cardName, "perder dinheiro") then
            TableAPI.changeCoins(color, -coins)
            say("LOJA", "Moeda Torta (" .. roll .. "): " .. name .. " perdeu todas as moedas!", "4-6 perde todas as moedas.", color)
        end
        return true
    end
    -- Moeda de Madeira: quem ativou rola; o escolhido ganha
    KINDS.woodenNickelRoll = function(effect, color, cardName)
        local roll = effect.roll
        if not roll then return FS4.Stack.rollThen(effect.casterColor or color, color, cardName, effect) end
        TableAPI.changeCoins(color, roll)
        say("TRIGGER", cardName .. " (" .. roll .. "): +" .. roll .. "c (" .. label(color) .. ")", "Moeda de Madeira rolou " .. roll .. " e concedeu +" .. roll .. "c.", color)
        return true
    end

    -- Ganhador do Concurso
    KINDS.contestWinnerRoll = function(effect, color, cardName)
        local coins = effect.roll * 4
        TableAPI.changeCoins(color, coins)
        say("LOJA", cardName .. " (" .. effect.roll .. "): +" .. coins .. "c!", "Destruiu Ganhador do Concurso e ganhou 4x" .. effect.roll .. " = " .. coins .. "c.", color)
        return true
    end

    -- Ficha de Poker: o 1o ganho de moedas do turno vira uma rolagem
    function CardEngine.interceptFirstCoinGain(playerColor, amount)
        if not FS4.Config.isValidPlayerColor(playerColor) or amount <= 0 then return false end
        local d = D()
        d.coinGainCountThisTurn = d.coinGainCountThisTurn or {}
        if (tonumber(d.coinGainCountThisTurn[playerColor]) or 0) > 0 then return false end
        d.coinGainCountThisTurn[playerColor] = 1
        local hasChip, chipCard = CardEngine.hasBoardEffect(playerColor, "pokerChip")
        if not hasChip then return false end
        local d6, cName = math.random(1, 6), chipCard.name
        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = playerColor,
            title = cName .. " (+" .. tostring(amount) .. "c)",
            details = "Motivo: 1o ganho de moedas no turno com " .. cName .. " (1-3: ganha 1c; 4-6: ganha " .. tostring(amount * 2) .. "c).",
            rollBase = d6,
            rollMod = 0,
            rollSource = "POKER_CHIP",
            pokerChipAmount = amount,
            cardName = cName
        })
        return true
    end
    function CardEngine.resolvePokerChipRoll(playerColor, finalVal, origAmount)
        local gain = (finalVal <= 3) and 1 or (origAmount * 2)
        TableAPI.changeCoins(playerColor, gain, true, false, true)
        say("TRIGGER", "Ficha de Poker (" .. tostring(finalVal) .. "): +" .. tostring(gain) .. "c", "Rolagem " .. tostring(finalVal) .. " transformou +" .. tostring(origAmount) .. "c em +" .. tostring(gain) .. "c para " .. label(playerColor) .. ".", playerColor)
    end

    -- ------------------------------------------------------------------------
    -- QUANDO OUTRO JOGADOR GANHA MOEDAS
    -- ------------------------------------------------------------------------
    -- Ima: quem ganhou da 1c ao dono
    function CoinEffects.onOtherGainCoins(gainer)
        for _, c in ipairs(players()) do
            if c ~= gainer and has(c, "c16589") then
                if TableAPI.getCoins(gainer) <= 0 then return end
                TableAPI.changeCoins(gainer, -1)
                TableAPI.changeCoins(c, 1, true, true) -- receber nao e ganhar
                say("TRIGGER", "Ima: " .. colorName(gainer) .. " deu 1c a " .. colorName(c), "Outro jogador ganhou moedas.", c)
            end
        end
    end

    FS4.CoinEffects = CoinEffects
end
