-- ============================================================================
-- 10a_card_points.lua — Cartas que juntam pontos (contadores nelas mesmas) e cartas que viram alma
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local TableAPI = FS4.TableAPI
    local say = FS4.Common.say

    -- Poe n pontos na carta que disparou o efeito. Devolve o total, ou 0 se a carta nao esta em jogo
    local function addPoints(effect, color, cardName, n)
        return effect.cardGuid and FS4.CustomCards.addCounters(effect.cardGuid, n, cardName, color) or 0
    end

    KINDS.addCounterSelf = function(effect, color, cardName)
        addPoints(effect, color, cardName, CardEngine.amountOf(effect))
        return true
    end

    -- Caixa do Alabastro: premio no 2o, 4o e 6o ponto
    KINDS.alabasterBoxTick = function(effect, color, cardName)
        local points = addPoints(effect, color, cardName, 1)
        if points == 2 then
            TableAPI.changeCoins(color, 10)
            say("LOJA", cardName .. " (2 pts): +10c!", "2o ponto na Caixa do Alabastro.", color)
        elseif points == 4 then
            TableAPI.drawLootToPlayer(color, 4)
            say("LOOT", cardName .. " (4 pts): +4 Loot!", "4o ponto na Caixa do Alabastro.", color)
        elseif points == 6 then
            FS4.Shop.gainTopDeck(color, "Motivo: 6o ponto na Caixa do Alabastro (+2 Tesouros).", 2)
            Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: 2o tesouro da Caixa do Alabastro.", 0) end, 0.5)
        end
        return true
    end

    -- Achocolatado: 3 pontos viram 1 de dano
    KINDS.chocolateMilkTick = function(effect, color, cardName)
        if addPoints(effect, color, cardName, 1) >= 3 then
            FS4.CustomCards.setCounters(effect.cardGuid, 0)
            CardEngine.openTargetPicker(color, cardName .. " (3 pts -> 1 dano)", { kind = "dealDamage", amount = 1, desc = "Achocolatado: 3 pts removidos -> 1 dano" }, "chooseMonsterOrPlayer")
        end
        return true
    end

    -- Gravidez Demoniaca
    KINDS.cambionTick = function(effect, color, cardName)
        if addPoints(effect, color, cardName, 1) >= 6 then
            FS4.CustomCards.setCounters(effect.cardGuid, 0)
            FS4.Shop.gainTopDeck(color, "Motivo: 6o ponto em Gravidez Demoniaca (+1 Tesouro).")
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- VIRAR ALMA
    -- ------------------------------------------------------------------------
    KINDS.becomeSoul = function(effect, color, cardName)
        TableAPI.withCard(effect.sourceCardGuid, "TREASURE", function() FS4.CustomCards.turnCardIntoSoul(effect.sourceCardGuid, color, cardName) end)
        return true
    end

    -- Alma Amaldicoada: 1 de dano e 1 ponto; com 6, vira alma
    KINDS.cursedSoulTick = function(effect, color, cardName)
        if not effect.cardGuid then return true end
        CardEngine.dealNonCombatDamageToPlayer(color, 1, cardName)
        if addPoints(effect, color, cardName, 1) >= 6 then FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, color, cardName) end
        return true
    end

    -- Ultra Garoto de Carne
    KINDS.ultraMeatBoyCheck = function(effect, color, cardName)
        if effect.cardGuid and FS4.CustomCards.getCounters(effect.cardGuid) >= 12 then FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, color, cardName) end
        return true
    end
end
