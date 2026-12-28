-- ============================================================================
-- 10g_life_effects.lua — Efeitos de vida de jogador: dano, cura, vida ate o fim do turno, prevencao e morte
-- (o dano em monstros fica em 10k_monster_effects.lua)
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local amountOf = CardEngine.amountOf
    local Common = FS4.Common
    local say, label = Common.say, Common.label
    local TableAPI = FS4.TableAPI

    local function lifeCounter(color)
        local counter = TableAPI.getPlayerCounter(color, "Vida")
        return TableAPI.isValid(counter) and counter or nil
    end

    -- Soma ao contador de vida. Devolve a vida antes e depois, ou nil se nao ha contador
    local function raiseLife(color, amount)
        local counter = lifeCounter(color)
        if not counter then return nil end
        local before = tonumber(counter.getVar("val")) or 2
        pcall(function() counter.call("setValue", before + amount) end)
        return before, before + amount
    end

    -- Livro de regras: quem esta morto nao cura nem ganha vida
    local function warnedDead(color, cardName)
        if TableAPI.getLife(color) > 0 then return false end
        FS4.Notifier.warnPlayer(color, cardName .. ": sem efeito na vida", label(color) .. " esta morto ate o proximo turno.")
        return true
    end

    -- ------------------------------------------------------------------------
    -- DANO
    -- ------------------------------------------------------------------------
    KINDS.dealDamage = function(effect, color, cardName)
        local amount = amountOf(effect)
        local hasCallus = CardEngine.hasBoardEffect(color, "preventNonCombatDamage") -- o Calo ja avisa que preveniu
        CardEngine.dealNonCombatDamageToPlayer(color, amount, cardName)
        if not hasCallus then
            say("MORTE", cardName .. ": " .. label(color) .. " sofreu " .. amount .. " dano", "Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").", color)
        end
        return true
    end
    KINDS.damageSelf = KINDS.dealDamage

    KINDS.damageAllPlayers = function(effect, color, cardName)
        local amount = amountOf(effect)
        for _, c in ipairs(Common.players()) do
            FS4.PlayerFights.withKiller(FS4.PlayerFights.getCredit(color, cardName), function() CardEngine.dealNonCombatDamageToPlayer(c, amount, cardName) end)
        end
        say("MORTE", cardName .. ": TODOS sofreram " .. amount .. " dano!", "Efeito em area de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").")
        return true
    end

    KINDS.preventDamage = function(effect, color, cardName)
        local amount = amountOf(effect)
        local total = Common.addTo("damagePreventByColor", color, amount)
        say("LOOT", cardName .. ": previne proximo " .. amount .. " dano (" .. label(color) .. ")",
            "Escudo real de prevencao de dano ativo em " .. label(color) .. " ate o fim do turno (total: " .. total .. ").", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- CURA E VIDA ATE O FIM DO TURNO
    -- ------------------------------------------------------------------------
    KINDS.healPlayer = function(effect, color, cardName)
        if warnedDead(color, cardName) then return true end
        local amount = amountOf(effect)
        local before, after = raiseLife(color, amount)
        if not before then return false end
        say("LOOT", cardName .. ": " .. label(color) .. " curou +" .. amount .. " Vida", cardName .. " (Vida: " .. before .. " -> " .. after .. ").", color)
        return true
    end

    KINDS.addTempLife = function(effect, color, cardName)
        if warnedDead(color, cardName) then return true end
        local amount = amountOf(effect)
        local before, after = raiseLife(color, amount)
        if not before then return false end
        Common.addTo("tempLifeByColor", color, amount)
        say("LOOT", cardName .. ": +" .. amount .. " Vida temp (" .. label(color) .. ")", cardName .. " aumentou a Vida de " .. before .. " para " .. after .. ".", color)
        return true
    end

    -- VII. A Carruagem
    KINDS.chariotBuff = function(_, color, cardName)
        if warnedDead(color, cardName) then return true end
        Common.addTo("tempAttackBonusByColor", color, 1)
        if raiseLife(color, 1) then Common.addTo("tempLifeByColor", color, 1) end
        say("TRIGGER", cardName .. ": +1 ATK e +1 Vida para " .. label(color) .. "!", "VII. A Carruagem concedeu +1 ATK e +1 Vida ate o fim do turno.", color)
        return true
    end

    -- Carrapato: na 1a morte de monstro do turno do dono
    KINDS.theTickFirstKill = function(_, color, cardName)
        local d = FS4.State.data
        if d.activeColor ~= color or d.tickUsedThisTurn then return false end
        d.tickUsedThisTurn = true
        local counter = lifeCounter(color)
        if counter then
            -- Curar nao passa da vida maxima (2 + vida ganha neste turno)
            local most = 2 + FS4.TreasuresExtra.getLifeBonus(color) + ((d.tempLifeByColor or {})[color] or 0)
            if (tonumber(counter.getVar("val")) or 2) < most then raiseLife(color, 1) end
        end
        FS4.Combat.addAttacks(1)
        say("TRIGGER", cardName .. ": cura 1 e +1 Ataque extra (" .. label(color) .. ")!", "Carrapato disparou na 1a morte de monstro do turno.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- MORTE
    -- ------------------------------------------------------------------------
    KINDS.killPlayer = function(_, color, cardName)
        local counter = lifeCounter(color)
        if counter then
            if TableAPI.getLife(color) <= 0 then return true end -- ja esta morto
            -- Zerar o contador ja processa a morte (e a Carta Santa pode evitar): chamar de novo cobrava a pena duas vezes
            pcall(function() counter.call("setValue", 0) end)
        elseif type(processarMorteIsaac) == "function" then
            processarMorteIsaac({ cor = color })
        end
        if TableAPI.getLife(color) > 0 then return true end -- morte evitada
        say("MORTE", cardName .. " MATOU " .. label(color) .. "!", cardName .. " eliminou " .. label(color) .. " diretamente.", color)
        return true
    end

    KINDS.holyCardProtect = function(_, color, cardName)
        local d = FS4.State.data
        d.holyCardPreventDeath = d.holyCardPreventDeath or {}
        d.holyCardPreventDeath[color] = cardName
        say("TRIGGER", cardName .. ": proxima morte de " .. label(color) .. " sera evitada!",
            "Se " .. label(color) .. " morrer neste turno, a morte sera prevenida (e se for o turno dele, encerra o turno).", color)
        return true
    end
end
