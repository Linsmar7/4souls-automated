-- ============================================================================
-- 10p_combat_passives.lua — Itens, personagens e maldicoes que mudam a luta so por estarem na mesa
-- "Rolagem de N" e sempre o resultado final do dado, ja com modificadores
-- ============================================================================

FS4 = FS4 or {}

do
    local CombatPassives = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, players, others, isAlive, has, catalogName = Common.data, Common.say, Common.label, Common.players, Common.others, Common.isAlive, Common.has, Common.catalogName
    local TableAPI = FS4.TableAPI

    local EMPTY_VESSEL, BUMBO, CHOCOLATE_MILK, BLOODY_DOG = "f9787b", "c35204", "516e61", "e4009a"
    local ABYSS, LAMENTABLE, ENIGMA = "0c2bf7", "37a273", "b9fe1b"
    local THE_WIZ, SOY_MILK, CURSED_EYE, MIND_ON_FIRE = "8f2d43", "98b824", "f6cf06", "93e5b2"
    local KEEPERS_HEAD, PUNCHING_BAG, EUTHANASIA = "644be7", "120f83", "e0d2d6"

    -- ------------------------------------------------------------------------
    -- BUM-BO!: o nivel vem das moedas
    -- ------------------------------------------------------------------------
    local function bumboLevel(color)
        local on, entry = has(color, BUMBO)
        return on and FS4.CustomCards.getCounters(entry.realGuid) or 0
    end
    -- Bum-Bo!: cada moeda que seria ganha vira 1 nivel. Devolve true se trocou.
    function CombatPassives.coinsToLevels(color, amount)
        if not FS4.Config.isValidPlayerColor(color) then return false end
        local on, entry = has(color, BUMBO)
        if not on then return false end
        local level = FS4.CustomCards.setCounters(entry.realGuid, FS4.CustomCards.getCounters(entry.realGuid) + amount)
        say("TRIGGER", "Bum-Bo!: +" .. tostring(amount) .. " nivel (nivel " .. tostring(level) .. ")", "As moedas ganhas viram nivel (1+: +2 na 1a rolagem de ataque; 10+: +1 ataque; 25+: ataques livres).", color)
        return true
    end
    function CombatPassives.hasUnlimitedAttacks(color)
        return FS4.Config.isValidPlayerColor(color) and (bumboLevel(color) >= 25 or has(color, "103d00")) or false
    end

    -- ------------------------------------------------------------------------
    -- ATAQUE E DADO
    -- ------------------------------------------------------------------------
    -- Ataque que vem do personagem ou dos pontos desta carta da mesa
    local function cardAttack(entry, color)
        if entry.guid == ABYSS then return math.floor(FS4.CustomCards.getCounters(entry.realGuid) / 2), entry.name end
        if entry.slot ~= 1 then return 0 end
        if entry.guid == LAMENTABLE then
            local souls = TableAPI.countPlayerSouls(color)
            return souls >= 3 and 2 or souls > 0 and 1 or 0, entry.name
        end
        if entry.guid == ENIGMA and TableAPI.isFlipped(entry.obj) then return 1, "O Enigma virado" end -- AMGINE O: vida 1, ataque 2
        return 0
    end

    -- "Ganha +1 de ataque" (Enxofre, Polifemo...) so entra no inicio do turno do dono (Pilha).
    -- Ele luta fora da vez (contra um jogador, ou atacando junto)?
    local function fightsOutOfTurn(color)
        local d = D()
        local fight = d.combat
        if d.activeColor == color or not (fight and fight.active) then return false end
        local joined = false
        for _, h in ipairs(fight.helpers or {}) do joined = joined or h == color end
        return fight.targetColor ~= nil or joined
    end

    -- Lista de { valor, nome } somada ao ataque (luta e espadinha)
    function CombatPassives.getAttackBonuses(color)
        local list = {}
        local function add(n, name) if n > 0 then table.insert(list, { n, name }) end end
        if has(color, EMPTY_VESSEL) and TableAPI.getHandCount(color) == 0 then add(1, "Cantil Vazio") end
        if bumboLevel(color) >= 10 then add(1, "Bum-Bo! nivel 10+") end
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do add(cardAttack(c, color)) end
        local milk, m = has(color, CHOCOLATE_MILK)
        if milk and FS4.CustomCards.getCounters(m.realGuid) == 2 then add(1, "Achocolatado") end
        local dog, g = has(color, BLOODY_DOG)
        if dog and FS4.CustomCards.getCounters(g.realGuid) >= 4 then add(1, "Doguinho Sangrento nivel 4+") end
        for _, c in ipairs(fightsOutOfTurn(color) and CardEngine.scanPlayerBoard(color) or {}) do
            for _, ef in ipairs(c.customEffects or {}) do
                if ef.trigger == "onTurnStart" and ef.kind == "tempAttackBonus" then table.insert(list, { tonumber(ef.amount) or 1, c.name }) end
            end
        end
        return list
    end

    -- Alguma carta na mesa muda o ataque sem avisar (mao, pontos, almas, verso)?
    function CombatPassives.changesAttack()
        for _, guid in ipairs({ EMPTY_VESSEL, BUMBO, CHOCOLATE_MILK, BLOODY_DOG, LAMENTABLE, ENIGMA, ABYSS }) do if CardEngine.isAround(guid) then return true end end
        return false
    end
    -- Lista de { valor, nome } somada a rolagem de ataque
    function CombatPassives.getAttackRollBonuses(color)
        local list = {}
        if has(color, EMPTY_VESSEL) and TableAPI.getCoins(color) == 0 then table.insert(list, { 1, "Cantil Vazio" }) end
        if (tonumber(D().attackRollsThisTurn) or 0) == 0 and bumboLevel(color) >= 1 then table.insert(list, { 2, "Bum-Bo! 1a rolagem" }) end
        return list
    end

    -- "Monstros tem +1 de dado no seu turno": O Magico, Leite de Soja, Maldicao dos Cegos, Bebe Assombrado, Polifemo
    local PLUS_MONSTER_ROLL = { THE_WIZ, SOY_MILK, "bf404e", "b6af15", "66c838" }

    -- Vale pelo dono da vez, nao por quem rola
    function CombatPassives.getMonsterRollMod()
        local active, mod = D().activeColor, 0
        if not FS4.Config.isValidPlayerColor(active) then return 0 end
        for _, guid in ipairs(PLUS_MONSTER_ROLL) do if has(active, guid) then mod = mod + 1 end end
        if has(active, "cc4974") then -- Placa de Deficiente: -1 por alma que falta para o lider
            local mine, most = TableAPI.countPlayerSouls(active), 0
            for _, c in ipairs(players()) do most = math.max(most, TableAPI.countPlayerSouls(c)) end
            mod = mod - math.max(0, most - mine)
        end
        return mod
    end

    -- Maldicao da Caca
    function CombatPassives.getMonsterAttackBonus()
        local active = D().activeColor
        return FS4.Config.isValidPlayerColor(active) and has(active, "abc178") and 1 or 0
    end

    -- ------------------------------------------------------------------------
    -- AO DECLARAR O ATAQUE E AO ROLAR
    -- ------------------------------------------------------------------------
    -- Cerebro do Bob
    function CombatPassives.onDeclareAttack(color)
        if has(color, "4afd09") then FS4.Stack.rollThen(color, color, "Cerebro do Bob", { kind = "bobsBrainRoll" }) end
    end
    -- Eutanasia: guarda a rolagem na propria luta, entao um novo ataque recomeca a sequencia
    -- true = a jogada de ataque mata o monstro, sem precisar acertar
    function CombatPassives.killsOnAttackRoll(combat, roll)
        local repeated = combat.lastRoll == roll
        combat.lastRoll = roll
        if not repeated or combat.itemGuid or combat.targetColor or not has(combat.attackerColor, EUTHANASIA) then return false end
        say("TRIGGER", "Eutanasia: " .. tostring(roll) .. " duas vezes seguidas!", label(combat.attackerColor) .. " repetiu o resultado e mata " .. tostring(combat.monsterName) .. ".", combat.attackerColor)
        return true
    end
    -- true = a jogada de ataque encerrou o turno
    function CombatPassives.endTurnOnAttackRoll(color, roll)
        if roll ~= 1 or not has(color, CURSED_EYE) then return false end
        KINDS.theFoolEndTurn({}, color, "Olho Amaldicoado")
        return true
    end
    -- Tenia: o dono TEM de escolher um jogador vivo
    function CombatPassives.tapeworm(color, cardName, amount)
        local alive = {}
        for _, c in ipairs(others(color)) do if isAlive(c) then table.insert(alive, c) end end
        if not alive[1] then return end
        CardEngine.openTargetPicker(color, cardName .. " (Errou Ataque)", { kind = "dealDamage", amount = amount, onlyColors = alive, mustChoose = true }, "chooseOtherPlayer")
    end

    -- ------------------------------------------------------------------------
    -- DANO DE COMBATE
    -- ------------------------------------------------------------------------
    -- Dano de combate causado: soma antes de dobrar
    function CombatPassives.modifyCombatDamageDealt(color, roll, dmg)
        local notes = {}
        if roll == 6 and has(color, CURSED_EYE) then
            dmg = dmg + 3
            table.insert(notes, "Olho Amaldicoado (+3)")
        end
        if roll == 6 and has(color, MIND_ON_FIRE) then
            dmg = dmg * 2
            table.insert(notes, "Mente em Chamas (x2)")
        end
        return dmg, notes
    end

    -- Combate recebido em uma rolagem que a carta anula: Bola de Band-Aids, Placenta, Aureola de Moscas
    local IMMUNE_ON_ROLL = { [3] = { "888900", "Bola de Band-Aids" }, [4] = { "97ed01", "Placenta" }, [6] = { "8f9a76", "Aureola de Moscas" } }

    -- O 2o retorno e o item que zerou o dano
    function CombatPassives.modifyCombatDamageTaken(color, roll, dmg)
        if roll == 1 then
            local immune, card = CardEngine.hasBoardEffect(color, "immuneCombatDamageRoll1")
            if immune then return 0, card.name end
        end
        local item = IMMUNE_ON_ROLL[roll]
        if item and has(color, item[1]) then return 0, item[2] end
        if roll == 1 and has(color, MIND_ON_FIRE) then dmg = dmg * 2 end
        return dmg, nil
    end

    -- slotId = monstro atacado (nil quando o alvo e um item); victim = jogador ferido, quando o alvo e um jogador
    function CombatPassives.onCombatDamageDealt(color, slotId, victim, roll)
        if has(color, THE_WIZ) then
            local allowed = victim and {} or nil
            for _, c in ipairs(victim and D().activePlayers or {}) do if c ~= victim then table.insert(allowed, c) end end
            CardEngine.openTargetPicker(color, "O Magico — 1 Dano", { kind = "dealDamage", amount = 1, excludeSlotId = slotId, onlyColors = allowed, desc = "O Magico" }, "chooseMonsterOrPlayer")
        end
        local book, card = has(color, "43d6b0") -- Livro da Virtude
        if book then
            CardEngine.runEffectDef({ mode = "rollTable", rollTable = {
                { min = 1, max = 4, kind = "nothing" },
                { min = 5, max = 6, kind = "dealDamage", amount = 1, target = "chooseMonsterOrPlayer", desc = card.name }
            } }, color, card.name)
        end
        if not slotId then return end
        if has(color, "c8a151") then -- Enxofre
            CardEngine.openTargetPicker(color, catalogName("c8a151") .. " — 1 de dano a outro jogador", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseOtherPlayer")
        end
        if roll == 6 and has(color, "3ba083") then KINDS.damageAllMonsters({ amount = 1 }, color, catalogName("3ba083")) end -- Faca da Mamae
        if has(color, SOY_MILK) then KINDS.damageAllMonsters({ amount = 1, excludeSlotId = slotId }, color, "Leite de Soja") end
        if has(color, "b613a0") then
            CardEngine.runEffectDef({ mode = "rollTable", rollTable = {
                { min = 4, max = 6, kind = "dealDamage", amount = 1, target = "chooseMonsterOrPlayer", excludeSlotId = slotId, desc = "Abel" }
            } }, color, "Abel")
        end
    end

    -- Cabeca do Keeper: qualquer dano causado
    function CombatPassives.onDamageDealt(color, amount)
        if not color or amount <= 0 or amount >= 99 or not has(color, KEEPERS_HEAD) then return end
        TableAPI.changeCoins(color, 1)
        say("TRIGGER", catalogName(KEEPERS_HEAD) .. ": +1c (" .. label(color) .. ")", "Causou dano.", color)
    end
    function CombatPassives.onPlayerKilled(dead, killer)
        if not killer or killer == dead or not has(killer, KEEPERS_HEAD) then return end
        TableAPI.changeCoins(killer, 2)
        say("TRIGGER", catalogName(KEEPERS_HEAD) .. ": +2c (" .. label(killer) .. ")", "Matou " .. label(dead) .. ".", killer)
    end

    -- ------------------------------------------------------------------------
    -- ITENS QUE PODEM SER ATACADOS
    -- ------------------------------------------------------------------------
    -- Os numeros da luta vem do cards_db.json
    function CombatPassives.isAttackableItem(guid)
        return CardEngine.ruleGuid(guid) == PUNCHING_BAG or FS4.Characters.isReborn(guid)
    end
    function CombatPassives.onItemDestroyed(guid)
        if CardEngine.ruleGuid(guid) == BUMBO then FS4.CustomCards.setCounters(guid, 0) end
        if not CombatPassives.isAttackableItem(guid) then return end
        if D().itemDamage then D().itemDamage[guid] = nil end
        -- Livro de regras: a recompensa vai para o jogador ativo, mesmo destruido fora de um ataque
        local db = FS4.CardsDB[CardEngine.ruleGuid(guid)]
        local coins = db and db.recompensas and tonumber(db.recompensas.moedas) or 0
        local active = D().activeColor
        if coins > 0 and FS4.Config.isValidPlayerColor(active) then
            TableAPI.changeCoins(active, coins)
            say("LOJA", "Recompensa: +" .. tostring(coins) .. "c (" .. label(active) .. ")", tostring(db.nome) .. " foi destruido.", active)
        end
    end

    FS4.CombatPassives = CombatPassives
end
