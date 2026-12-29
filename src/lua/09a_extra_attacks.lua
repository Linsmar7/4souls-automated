-- ============================================================================
-- 09a_extra_attacks.lua — Ataques a mais no turno e ataques com alvo certo (o topo do baralho, um monstro, um jogador)
-- ============================================================================

FS4 = FS4 or {}

do
    local Combat = FS4.Combat
    local say, label = FS4.Common.say, FS4.Common.label

    -- Mais n ataques neste turno
    function Combat.addAttacks(n)
        local d = FS4.State.data
        d.attacksMax = (tonumber(d.attacksMax) or 1) + n
        d.attacksRemaining = (tonumber(d.attacksRemaining) or 0) + n
    end

    -- Devolve um ataque ja gasto: o maximo do turno nao muda
    function Combat.returnAttack()
        local d = FS4.State.data
        d.attacksRemaining = (tonumber(d.attacksRemaining) or 0) + 1
    end

    -- Ataque adicional que so vale contra um destes monstros (Rushar o Chefe!)
    function Combat.requireAttackOn(guids, color, cardName)
        local d = FS4.State.data
        if #guids == 0 or d.activeColor ~= color then return true end
        Combat.addAttacks(1)
        d.mustAttackGuids = guids
        say("MONSTRO", cardName .. ": +1 ataque OBRIGATORIO!",
            label(color) .. " deve atacar " .. (#guids > 1 and "um dos monstros revelados" or "esse monstro") .. " antes de encerrar o turno.", color)
        FS4.HUD.refreshAll()
        return true
    end

    -- count ataques adicionais do jogador ativo que so valem contra o topo do baralho.
    -- required = "deve": a vez nao passa sem ele; senao, "pode"
    function Combat.grantDeckAttack(source, required, count)
        local d = FS4.State.data
        local color = d.activeColor
        if d.phase == "FIM" or not FS4.Config.isValidPlayerColor(color) then return end
        Combat.addAttacks(count)
        local key = required and "mustAttackDeck" or "mayAttackDeck"
        d[key] = (tonumber(d[key]) or 0) + count
        say("MONSTRO", source .. ": +" .. count .. (required and " ataque(s) OBRIGATORIO(S) no baralho!" or " ataque(s) no baralho"),
            label(color) .. (required and " deve atacar o topo do baralho de monstros antes de encerrar o turno." or " pode atacar o topo do baralho de monstros."), color)
        FS4.HUD.refreshAll()
    end

    -- Ataques que so valem contra o topo do baralho, obrigatorios ou nao. Qualquer um deles cumpre o do Cego de Raiva
    function Combat.countDeckAttacks()
        local d = FS4.State.data
        return math.max((tonumber(d.mustAttackDeck) or 0) + (tonumber(d.mayAttackDeck) or 0), FS4.Rooms.owedDeckAttacks())
    end

    function Combat.spendDeckAttack()
        local d = FS4.State.data
        for _, key in ipairs({ "mustAttackDeck", "mayAttackDeck" }) do
            if (tonumber(d[key]) or 0) > 0 then d[key] = d[key] - 1 return end
        end
    end

    -- So restam ataques com alvo certo (baralho, jogador da Luxuria de Sangue!): nao podem ser gastos em outro
    -- target = "DECK", a cor do jogador atacado, ou nil (monstro, item, Sala)
    function Combat.owesReservedAttack(color, target)
        local d = FS4.State.data
        local deck, players = Combat.countDeckAttacks(), FS4.PlayerFights.getOwed()
        if target == "DECK" and d.freeDeckAttacks then return false end -- Chave de ouro
        if deck + #players == 0 or color ~= d.activeColor or (tonumber(d.attacksRemaining) or 0) > deck + #players
           or FS4.CombatPassives.hasUnlimitedAttacks(color) then return false end
        local isPlayer = target ~= nil and target ~= "DECK"
        if (target == "DECK" and deck > 0) or (isPlayer and FS4.PlayerFights.isOwed(target)) then return false end
        if deck > 0 then
            FS4.Notifier.warnPlayer(color, "Ataque o topo do baralho", "O ataque que resta so vale contra o baralho de monstros.")
        else
            FS4.Notifier.warnPlayer(color, "Ataque " .. label(players[1]), "O ataque adicional da Luxuria de Sangue! so vale contra o jogador escolhido.")
        end
        return true
    end

    -- Nome do alvo que ainda precisa ser atacado (true no 2o valor = baralho, no 3o = jogador); nil se nenhum continua em jogo
    function Combat.getRequiredTarget()
        if (tonumber(FS4.State.data.mustAttackDeck) or 0) + FS4.Rooms.owedDeckAttacks() > 0 then return "o topo do baralho de Monstros", true end
        for _, guid in ipairs(FS4.State.data.mustAttackGuids or {}) do
            for i = 1, 5 do
                local kind, info, name = Combat.classifyMonsterSlot(i)
                if kind == "MONSTRO" and info.guid == guid and FS4.MonstersExtra.canBeAttacked(guid) then return name end
            end
        end
        local player = FS4.PlayerFights.getOwed()[1]
        if player then return label(player), false, true end
        return nil
    end
end
