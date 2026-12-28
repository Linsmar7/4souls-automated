-- ============================================================================
-- 10g_life_effects.lua — Efeitos de cura, vida ate o fim do turno e morte. A vida maxima fica em 10g_max_life.lua
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, warn, valid, others = Common.data, Common.say, Common.label, Common.warn, Common.valid, Common.others
    local amountOf = CardEngine.amountOf
    local TableAPI = FS4.TableAPI

    local function lifeCounter(color)
        local counter = TableAPI.getPlayerCounter(color, "Vida")
        return valid(counter) and counter or nil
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
        warn(color, cardName .. ": sem efeito na vida", label(color) .. " esta morto ate o proximo turno.")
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
        local d = D()
        if d.activeColor ~= color or d.tickUsedThisTurn then return false end
        d.tickUsedThisTurn = true
        local counter = lifeCounter(color)
        if counter then
            -- Curar nao passa da vida maxima (2 + vida ganha neste turno)
            local most = 2 + FS4.MaxLife.getLifeBonus(color) + ((d.tempLifeByColor or {})[color] or 0)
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

    -- Tecnologia X. Alvo monstro: 99 de dano (Combat.hitMonster); alvo jogador: morte
    KINDS.killTarget = function(_, color, cardName) return KINDS.killPlayer({}, color, cardName) end
    -- Almas Ligadas
    KINDS.linkedSouls = function(_, color, cardName)
        local alive = {}
        for _, c in ipairs(others(color)) do if Common.isAlive(c) then table.insert(alive, c) end end
        if not alive[1] then return true end
        return CardEngine.openTargetPicker(color, cardName .. " — Quem morre junto?", { kind = "killPlayer", onlyColors = alive, mustChoose = true }, "chooseOtherPlayer")
    end
    KINDS.holyCardProtect = function(_, color, cardName)
        local d = D()
        d.holyCardPreventDeath = d.holyCardPreventDeath or {}
        d.holyCardPreventDeath[color] = cardName
        say("TRIGGER", cardName .. ": proxima morte de " .. label(color) .. " sera evitada!",
            "Se " .. label(color) .. " morrer neste turno, a morte sera prevenida (e se for o turno dele, encerra o turno).", color)
        return true
    end
    -- Manto Sagrado: o texto nao diz "neste turno", entao a protecao espera a morte
    KINDS.mantleProtect = function(_, color, cardName)
        D().mantleProtect[color] = cardName
        say("TRIGGER", cardName .. ": a proxima morte de " .. label(color) .. " sera evitada", "Se for a vez de " .. label(color) .. ", tambem cancela a Pilha e encerra o turno.", color)
        return true
    end
end
