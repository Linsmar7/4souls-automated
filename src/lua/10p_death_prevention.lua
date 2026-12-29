-- ============================================================================
-- 10p_death_prevention.lua — Cartas que evitam a morte do jogador: Carta Santa, Manto Sagrado, Vida Extra, Colar do Guppy, Ankh Quebrado.
-- 99_bootstrap.lua pergunta aqui antes de matar
-- ============================================================================

FS4 = FS4 or {}

do
    local DeathPrevention = {}
    local CardEngine = FS4.CardEngine
    local Common = FS4.Common
    local D, say, label = Common.data, Common.say, Common.label
    local TableAPI = FS4.TableAPI

    -- Volta com 1 de vida. No turno dele, tudo o que nao se resolveu e cancelado e o turno acaba
    local function survive(color, saver, title, why)
        TableAPI.setLife(color, 1)
        local isTurn = D().activeColor == color
        say("TRIGGER", title .. " evitou a morte de " .. label(color) .. "!", why .. (isTurn and ", pilha cancelada e turno encerrado." or " (1 HP restaurado)."), color)
        if isTurn then
            if FS4.Combat.isActive() then FS4.Combat.endCombat("Cancelado por " .. saver, true) end
            FS4.Stack.clearAll(color)
            Wait.time(function() FS4.TurnEngine.passTurn(color, true) end, 0.45)
        end
        return true
    end

    -- Carta Santa e Manto Sagrado: a protecao foi posta antes. d.holyCardPreventDeath e d.mantleProtect = { [cor] = nome da carta }
    local function byProtection(color)
        local d = D()
        local savers = d.holyCardPreventDeath[color] and d.holyCardPreventDeath or d.mantleProtect
        if not savers[color] then return false end
        local saver = type(savers[color]) == "string" and savers[color] or "Carta Santa"
        savers[color] = nil
        return survive(color, saver, saver, "Morte prevenida por " .. saver)
    end

    -- Vida Extra: no seu turno, destroi a si mesma; vida cheia e +1 ataque, e o turno continua
    local function byExtraLife(color)
        local d = D()
        if d.activeColor ~= color then return false end
        local has, card = CardEngine.hasBoardEffect(color, "oneUpRevive")
        if not has then return false end
        if TableAPI.isValid(card.obj) then TableAPI.discardCard(card.obj, "TREASURE", false) end
        TableAPI.setLife(color, 2 + FS4.MaxLife.getLifeBonus(color))
        if FS4.Combat.isActive() then FS4.Combat.endCombat("Cancelado por Vida Extra", true) end
        d.attacksRemaining = (d.attacksRemaining or 0) + 1
        say("TRIGGER", "Vida Extra salvou " .. label(color) .. " (+1 Ataque)!", "Vida Extra destruida — vida cheia restaurada, ataque cancelado e +1 ataque extra.", color)
        return true
    end

    -- Colar do Guppy: 1-3 no dado
    local function byGuppyCollar(color)
        if not CardEngine.hasBoardEffect(color, "guppyCollar") then return false end
        local roll = FS4.GroupFights.instantRoll(color, function(v) return v <= 3 end)
        return roll <= 3 and survive(color, "Colar do Guppy", "Colar do Guppy (" .. roll .. "):", "Rolou " .. roll .. " (1-3) — morte prevenida")
    end

    -- Ankh Quebrado: 6 no dado
    local function byBrokenAnkh(color)
        if not CardEngine.hasBoardEffect(color, "brokenAnkh") then return false end
        local roll = FS4.GroupFights.instantRoll(color, function(v) return v == 6 end)
        if roll == 6 then return survive(color, "Ankh Quebrado", "Ankh Quebrado (6!):", "Rolou 6 no Ankh Quebrado — morte prevenida") end
        say("TRIGGER", "Ankh Quebrado (" .. roll .. "): nao salvou " .. label(color), "Precisava de 6 para prevenir a morte.", color)
        return false
    end

    -- true = o jogador nao morreu. A primeira carta que salvar vale; as outras nao sao gastas
    function DeathPrevention.save(color)
        return byProtection(color) or byExtraLife(color) or byGuppyCollar(color) or byBrokenAnkh(color)
    end

    FS4.DeathPrevention = DeathPrevention
end
