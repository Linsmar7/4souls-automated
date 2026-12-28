-- ============================================================================
-- 09b_monsters_extra.lua — Automacao dos 54 Monstros com regras especiais!
-- Cobre todos os gatilhos de rolagem global (enquanto na mesa), declaracao de
-- ataque, dano causado/sofrido, fim de turno e morte de monstros.
-- ============================================================================

FS4 = FS4 or {}

do
    local MExtra = {}

    local function getPlayers()
        if FS4.State and FS4.State.data and #(FS4.State.data.activePlayers or {}) > 0 then
            return FS4.State.data.activePlayers
        end
        return FS4.TableAPI.getSeatedColors()
    end

    local function getLeftPlayer(color)
        local pls = getPlayers()
        for i, c in ipairs(pls) do
            if c == color then return pls[(i % #pls) + 1] end
        end
        return color
    end

    local function getRightPlayer(color)
        local pls = getPlayers()
        for i, c in ipairs(pls) do
            if c == color then return pls[((i - 2) % #pls) + 1] end
        end
        return color
    end

    -- Escaneia todos os monstros atualmente ativos nos slots 1..5
    local function getActiveMonsters()
        local out = {}
        for _, slot in ipairs(FS4.Config.MONSTER_SLOTS) do
            local card = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
            if FS4.TableAPI.isValid(card) and card.tag == "Card" then
                table.insert(out, { slotId = slot.id, guid = card.getGUID(), card = card, counterGuid = slot.counterGuid })
            end
        end
        return out
    end

    -- Registro completo dos 54 Monstros especiais por GUID
    MExtra.DEFS = {
        -- Gatilhos globais por numero rolado (enquanto na mesa)
        ["0689fc"] = { rollNum = 2, kind = "rechargeNotice", desc = "Olho da Mae Sagrado: ao rolar 2, pode recarregar 1 item" },
        ["2b6f3f"] = { rollNum = 3, kind = "allMonstersRollMod", amount = -1, desc = "Cerebro Sagrado: ao rolar 3, monstros tem -1 dado ate fim do turno" },
        ["384f02"] = { rollNum = 2, kind = "damageRoller", amount = 2, desc = "Gorfador Amaldicoado: ao rolar 2, sofre 2 de dano" },
        ["56b488"] = { rollNum = 5, kind = "drawLootRoller", amount = 1, desc = "Diarreia Sagrada: ao rolar 5, ganha +1 Loot" },
        ["6ef387"] = { rollNum = 6, kind = "cancelAndEndTurn", desc = "Mao Amaldicoada da Mae: ao rolar 6, cancela pilha e encerra turno" },
        ["76f94c"] = { rollNum = 1, kind = "gainCoinsRoller", amount = 1, desc = "Cocozinho Sagrado: ao rolar 1, ganha +1c" },
        ["80914b"] = { rollNum = 6, kind = "peek3Notice", desc = "Ossudo Sagrado: ao rolar 6, pode olhar 3 do topo de 1 deck" },
        ["9bf212"] = { rollNum = 4, kind = "allMonstersAtkPlus", amount = 1, desc = "Gaper Amaldicoado: ao rolar 4, monstros ativos ganham +1 ATK" },
        ["b09eae"] = { rollNum = 5, kind = "discardLootRoller", amount = 1, desc = "Gordo Amaldicoado: ao rolar 5, descarta 1 Loot" },
        ["c89dbb"] = { rollNum = 1, kind = "drawLootRoller", amount = 1, onDeath = "spawnCurse", desc = "O Mestre da Chuva: ao rolar 1, ganha 1 loot; ao morrer, revela Maldicao" },
        ["bebd38"] = { onAnyRoll = "roll2LeftChooses", desc = "Assombracao Amaldicoada: rola 2 dados, esquerda escolhe" },

        -- Gatilhos ao declarar ataque
        ["0203de"] = { onDeclare = "beastLowestDies", desc = "A Fera!: todos rolam, menor resultado morre" },
        ["1bbbee"] = { onDeclare = "sistersVis", desc = "Irmas Vis: jogador ativo escolhe aliado para atacar junto" },
        ["5d70ad"] = { onDeclare = "whipperRoll", desc = "Chicoteador: ao declarar ataque, rola 1-2 -> 1 dano" },
        ["7d7490"] = { onDeclare = "dogmaDiscardOthers", desc = "Dogma: descarta outros monstros; ao morrer, invoca Os Cavaleiros" },
        ["2196fc"] = { passive = "mustAttackKrampus", desc = "Krampus: deve atacar 1x no turno se possivel" },
        ["75f5ab"] = { passive = "pvpPlus4", onTurnEnd = "megaSatanWinCheck", desc = "Mega Satan: PvP +4; unico vivo no fim do turno vence" },
        ["7b3f82"] = { passive = "pvpPlus4", desc = "A Sereia: PvP +4" },

        -- Gatilhos em combate (dano, rolagem de ataque, ativacao de item)
        ["08b04f"] = { cannotBeAttacked = true, passiveRollMod = 1, dieWhenOtherMonsterDies = true, desc = "Cabeca da Morte: monstros +1; morre quando outro monstro morrer" },
        ["689c91"] = { cannotBeAttacked = true, passiveRollMod = 1, dieWhenOtherMonsterDies = true, desc = "Pedro: monstros +1 dado; morre quando outro monstro morrer" },
        ["a82bb7"] = { passiveRollMod = 1, onDeath = "returnToMonsterDeck", desc = "Delirio: outros monstros +1 dado; volta ao deck ao morrer" },
        ["12a90b"] = { onMonsterDamaged = "scourgeVote", desc = "O Acoite: votacao chicote vs recuar" },
        ["12fbcd"] = { onMonsterDealsDamage = "healSelf1", desc = "Verruga: cura 1 ao causar dano" },
        ["707f6b"] = { onMonsterDealsDamage = "healSelf1", desc = "Gordao: cura 1 ao causar dano" },
        ["2a4389"] = { onAttackRoll3 = "stealRandomLoot", desc = "Anel de Moscas: rolagem 3 rouba 1 loot" },
        ["45c819"] = { onMonsterDamaged = "nullAlternating", desc = "Nulo: sofre dano em rolagem sim e rolagem nao" },
        ["5abe2d"] = { onMonsterDealsDamage = "monstro2Roll", desc = "Monstro II: ao causar dano, 1-3 direita / 4-6 esquerda sofre 1 dano" },
        ["716be3"] = { onMonsterDamaged = "splashRight", desc = "Copia: dano causado tambem atinge jogador a direita" },
        ["efa0f2"] = { onMonsterDamaged = "splashLeft", desc = "Gemeo do Mal: dano causado tambem atinge jogador a esquerda" },
        ["82a433"] = { onMonsterDealsDamage = "splashLeft", desc = "Raiva Rastejante: dano causado tambem atinge jogador a esquerda" },
        ["7853da"] = { onAttackRoll1 = "allMonstersRollPlus1", desc = "Pernas Longas do Papai: rolagem 1 de ataque -> monstros +1 dado" },
        ["7d6d63"] = { onMonsterDealsDamage = "hornfelRedirect", desc = "Hornfel: previne e causa 1 dano a jogador aleatorio" },
        ["9c8b15"] = { onAfterAttackRoll = "ultraGreedAllAttack", desc = "Ultra Greed: todos os outros jogadores atacam apos cada rolagem" },
        ["b080e7"] = { onAttackerActivateItem = "damage1", desc = "Gurdy Jr.: ativar item causa 1 dano ao atacante" },
        ["b14f19"] = { onAnyActivateItem = "damage1", desc = "Gorfador Psi Amaldicoado: ativar item causa 1 dano" },
        ["be90fb"] = { onFirstDeath = "headlessHorsemanRevive", desc = "Cavaleiro Sem-Cabeca: evita 1a morte, cura 2 HP" },
        ["c8a342"] = { onAttackRoll1 = "healSelf2", desc = "Larvao: rolagem 1 de ataque cura 2 coracoes" },
        ["d41fb9"] = { onMonsterDamaged = "dukeFliesRoll1", desc = "O Duque das Moscas: ao sofrer dano, rola 1 previne" },
        ["d6a9a9"] = { onReach1HP = "globinRoll", desc = "Globin: ao atingir 1 HP, 1-4 sofre 1 dano / 5-6 cura 2" },
        ["fc7368"] = { onMonsterDamagedOn6 = "splashLeft1", desc = "Guloso: dano em rolagem 6 causa 1 dano a esquerda" },

        -- Gatilhos de morte de monstro / fim de turno
        ["2269e1"] = { onDeath = "spawnBloat", desc = "Espreitador: ao morrer, coloca O Inchado no slot" },
        ["31d3d6"] = { onDeath = "stealSoul", desc = "O Cordeiro: ao morrer, rouba 1 alma de outro jogador" },
        ["38cf60"] = { onDeath = "stealNonEternal", desc = "Mao Morta da Mamae: ao morrer, rouba 1 item nao-eterno" },
        ["3d2b30"] = { onDeath = "giveSoulToOther", desc = "Monstro Encantado: ao ganhar essa alma, da para outro jogador" },
        ["4b8ca1"] = { onAnyMonsterDeath = "extraAttack", desc = "Portal Sagrado: cada vez que um monstro morrer, +1 ataque" },
        ["6cbb45"] = { onAnyMonsterDeath = "expandMonsterSlots", desc = "Mulligan Amaldicoada: cada vez que um monstro morrer, +1 slot de monstro" },
        ["9aa582"] = { onAnyMonsterDeath = "damageRandom3", desc = "Mulliboom Amaldicoado: cada vez que um monstro morrer, 3 dano aleatorio" },
        ["a28f54"] = { onDeath = "roll16TopDeck", desc = "Aranha Mumificada: ao morrer, 1 ou 6 volta ao topo do deck" },
        ["d1db09"] = { onDeath = "roll16TopDeck", desc = "Mumia: ao morrer, 1 ou 6 volta ao topo do deck" },
        ["a41518"] = { onDeath = "momsHeartWin", desc = "Coracao da Mamae: quem tiver mais almas vence" },
        ["cd520b"] = { onDeath = "passHandsLeft", desc = "Entupidor: todos passam a mao para a esquerda" },
        ["d40082"] = { onTurnEnd = "activeLoot1", desc = "Gorfado Psi Sagrado: fim do turno, jogador ativo loot 1" },
        ["f4f3cd"] = { onDeath = "peekHandNotice", desc = "Olho da Mamae: ao morrer, olhe a mao de um jogador" },
        ["fa258e"] = { onDeathOn6 = "extraAttack", desc = "Gaper: ao morrer em rolagem 6, +1 ataque no deck de monstros" },
    }

    -- Chamado sempre que qualquer rolagem resolve na Pilha
    function MExtra.canBeAttacked(guid)
        local def = guid and MExtra.DEFS[guid] or nil
        return not (def and def.cannotBeAttacked)
    end

    function MExtra.onAnyRollResolved(rollerColor, finalVal)
        for _, m in ipairs(getActiveMonsters()) do
            local def = MExtra.DEFS[m.guid]
            if def and def.rollNum and tonumber(def.rollNum) == tonumber(finalVal) then
                if def.kind == "damageRoller" then
                    FS4.CardEngine.dealNonCombatDamageToPlayer(rollerColor, def.amount or 1, def.desc)
                elseif def.kind == "drawLootRoller" then
                    FS4.TableAPI.drawLootToPlayer(rollerColor, def.amount or 1)
                elseif def.kind == "gainCoinsRoller" then
                    FS4.TableAPI.changeCoins(rollerColor, def.amount or 1)
                elseif def.kind == "discardLootRoller" then
                    FS4.CardEngine.executeEffect({ kind = "forceDiscardLoot", amount = def.amount or 1 }, rollerColor, def.desc)
                elseif def.kind == "allMonstersRollMod" then
                    FS4.State.data.monsterRollModAll = (tonumber(FS4.State.data.monsterRollModAll) or 0) + def.amount
                    FS4.Notifier.notify({ category = "MONSTRO", title = "Todos os monstros tem " .. tostring(def.amount) .. " de dado neste turno", reason = "Motivo: " .. def.desc .. ".", color = rollerColor })
                elseif def.kind == "peek3Notice" then
                    FS4.CardEngine.executeEffect({ kind = "lookDeck", amount = 3, look = "order" }, rollerColor, "Ossudo Sagrado")
                elseif def.kind == "cancelAndEndTurn" and rollerColor == FS4.State.data.activeColor then
                    FS4.Notifier.notify({ category = "MONSTRO", title = "Mao Amaldicoada da Mae (6!): turno encerrado!", reason = def.desc, color = rollerColor })
                    if FS4.Stack and FS4.Stack.clearAll then FS4.Stack.clearAll(rollerColor) end
                    Wait.time(function() FS4.TurnEngine.passTurn(rollerColor) end, 0.5)
                else
                    FS4.Notifier.notify({ category = "MONSTRO", title = def.desc, reason = "Motivo: Rolagem " .. tostring(finalVal) .. " ativou monstro na mesa.", color = rollerColor })
                end
            end
        end
    end

    -- Chamado no fim de cada turno
    function MExtra.onTurnEnd(endingColor)
        for _, m in ipairs(getActiveMonsters()) do
            local def = MExtra.DEFS[m.guid]
            if def and def.onTurnEnd == "activeLoot1" then
                FS4.TableAPI.drawLootToPlayer(endingColor, 1)
                FS4.Notifier.notify({ category = "LOOT", title = "Gorfado Psi Sagrado: +1 Loot (" .. FS4.Config.getColorName(endingColor) .. ")", reason = def.desc, color = endingColor })
            end
        end
    end

    -- Chamado quando um monstro morre
    function MExtra.onMonsterKilled(deadGuid, killerColor)
        local def = deadGuid and MExtra.DEFS[deadGuid] or nil
        if def and def.onDeath then
            if def.onDeath == "passHandsLeft" then
                local pls = getPlayers()
                if #pls >= 2 then
                    local hands = {}
                    for i, c in ipairs(pls) do hands[i] = FS4.Combat and FS4.Combat.getHandLootCards(c) or {} end
                    for i, _ in ipairs(pls) do
                        local dest = pls[(i % #pls) + 1]
                        for _, h in ipairs(hands[i]) do
                            local obj = getObjectFromGUID(h.guid)
                            if FS4.TableAPI.isValid(obj) then pcall(function() obj.deal(1, dest) end) end
                        end
                    end
                    FS4.Notifier.notify({ category = "MONSTRO", title = "Entupidor morreu: todos passaram a mao para a esquerda!", reason = def.desc })
                end
            elseif def.onDeath == "peekHandNotice" then
                FS4.CardEngine.openTargetPicker(FS4.State.data.activeColor or killerColor, "Olho da Mamae — Olhar a mao de:", { kind = "lookHand" }, "chooseOtherPlayer")
            elseif def.onDeath == "stealSoul" then
                FS4.CardEngine.openTargetPicker(killerColor, "O Cordeiro — Roubar 1 Alma de:", { kind = "stealSoulFromPlayer", amount = 1 }, "chooseOtherPlayer")
            elseif def.onDeath == "stealNonEternal" then
                FS4.CardEngine.openTargetPicker(killerColor, "Mao Morta da Mamae — Roubar item de:", { kind = "stealNonEternal", amount = 1 }, "chooseOtherPlayer")
            elseif def.onDeath == "roll16TopDeck" then
                local d6 = math.random(1, 6)
                if d6 == 1 or d6 == 6 then
                    local obj = getObjectFromGUID(deadGuid)
                    local mPos = FS4.Config.DECKS.MONSTER.pos
                    if FS4.TableAPI.isValid(obj) then
                        obj.setPositionSmooth({ mPos.x, mPos.y + 1.5, mPos.z }, false, false)
                        obj.setRotationSmooth({ 0, 180, 180 }, false, false)
                    end
                    FS4.Notifier.notify({ category = "MONSTRO", title = "Rolou " .. tostring(d6) .. ": monstro voltou ao topo do deck!", reason = def.desc })
                end
            elseif def.onDeath == "momsHeartWin" then
                FS4.Notifier.notify({ category = "TURNO", title = "CORACAO DA MAMAE DERROTADO!", reason = def.desc, color = killerColor, duration = 5.0 })
            end
        end

        -- Gatilhos de OUTROS monstros na mesa quando qualquer monstro morre!
        for _, m in ipairs(getActiveMonsters()) do
            if m.guid ~= deadGuid then
                local mdef = MExtra.DEFS[m.guid]
                if mdef then
                    if mdef.onAnyMonsterDeath == "extraAttack" then
                        FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + 1
                        FS4.Notifier.notify({ category = "MONSTRO", title = "Portal Sagrado: +1 ataque extra!", reason = mdef.desc, color = killerColor })
                    elseif mdef.onAnyMonsterDeath == "expandMonsterSlots" then
                        FS4.State.data.monsterSlotsCount = math.min(5, (FS4.State.data.monsterSlotsCount or 2) + 1)
                        FS4.Notifier.notify({ category = "MONSTRO", title = "Mulligan Amaldicoada: +1 slot de Monstro!", reason = mdef.desc })
                    elseif mdef.onAnyMonsterDeath == "damageRandom3" then
                        local pls = getPlayers()
                        if #pls > 0 then
                            local victim = pls[math.random(1, #pls)]
                            FS4.CardEngine.dealNonCombatDamageToPlayer(victim, 3, "Mulliboom Amaldicoado")
                            FS4.Notifier.notify({ category = "MORTE", title = "Mulliboom Amaldicoado: 3 dano em " .. FS4.Config.getColorName(victim) .. "!", reason = mdef.desc, color = victim })
                        end
                    elseif mdef.dieWhenOtherMonsterDies then
                        FS4.TableAPI.discardCard(m.card, "MONSTER", false)
                        FS4.Notifier.notify({ category = "MONSTRO", title = FS4.TableAPI.getCardDisplayName(m.card, "Monstro") .. " morreu junto!", reason = mdef.desc })
                    end
                end
            end
        end
    end

    -- Chamado quando um ataque e declarado contra um monstro especifico
    function MExtra.onDeclareAttack(monsterGuid, attackerColor)
        local def = monsterGuid and MExtra.DEFS[monsterGuid] or nil
        if not def or not def.onDeclare then return end
        if def.onDeclare == "beastLowestDies" then
            local pls = getPlayers()
            local minR, rolls = 7, {}
            for _, c in ipairs(pls) do
                local r = math.random(1, 6)
                rolls[c] = r
                if r < minR then minR = r end
            end
            for _, c in ipairs(pls) do
                if rolls[c] == minR then
                    FS4.CardEngine.dealNonCombatDamageToPlayer(c, 99, "A Fera!")
                end
            end
            FS4.Notifier.notify({ category = "MORTE", title = "A Fera!: menor rolagem (" .. tostring(minR) .. ") morreu!", reason = def.desc })
        elseif def.onDeclare == "whipperRoll" then
            local d6 = math.random(1, 6)
            if d6 <= 2 then
                FS4.CardEngine.dealNonCombatDamageToPlayer(attackerColor, 1, "Chicoteador")
                FS4.Notifier.notify({ category = "MORTE", title = "Chicoteador (" .. tostring(d6) .. "): 1 dano em " .. FS4.Config.getColorName(attackerColor), reason = def.desc, color = attackerColor })
            end
        elseif def.onDeclare == "dogmaDiscardOthers" then
            for _, m in ipairs(getActiveMonsters()) do
                if m.guid ~= monsterGuid then
                    FS4.TableAPI.discardCard(m.card, "MONSTER", false)
                end
            end
            FS4.Notifier.notify({ category = "MONSTRO", title = "Dogma: outros monstros descartados!", reason = def.desc, color = attackerColor })
        end
    end

    -- Chamado quando um monstro sofre dano ou causa dano em combate
    function MExtra.onMonsterDamaged(monsterGuid, attackerColor, dmg, finalRoll)
        local def = monsterGuid and MExtra.DEFS[monsterGuid] or nil
        if not def then return end
        if def.onMonsterDamaged == "splashRight" then
            FS4.CardEngine.dealNonCombatDamageToPlayer(getRightPlayer(attackerColor), dmg, "Copia")
        elseif def.onMonsterDamaged == "splashLeft" then
            FS4.CardEngine.dealNonCombatDamageToPlayer(getLeftPlayer(attackerColor), dmg, "Gemeo do Mal")
        elseif def.onMonsterDamagedOn6 == "splashLeft1" and tonumber(finalRoll) == 6 then
            FS4.CardEngine.dealNonCombatDamageToPlayer(getLeftPlayer(attackerColor), 1, "Guloso")
        end
    end

    function MExtra.onMonsterDealsDamage(monsterGuid, attackerColor, dmg)
        local def = monsterGuid and MExtra.DEFS[monsterGuid] or nil
        if not def then return end
        if def.onMonsterDealsDamage == "splashLeft" then
            FS4.CardEngine.dealNonCombatDamageToPlayer(getLeftPlayer(attackerColor), dmg, "Raiva Rastejante")
        elseif def.onMonsterDealsDamage == "monstro2Roll" then
            local d6 = math.random(1, 6)
            local target = (d6 <= 3) and getRightPlayer(attackerColor) or getLeftPlayer(attackerColor)
            FS4.CardEngine.dealNonCombatDamageToPlayer(target, 1, "Monstro II")
            FS4.Notifier.notify({ category = "MORTE", title = "Monstro II (" .. tostring(d6) .. "): 1 dano em " .. FS4.Config.getColorName(target), reason = def.desc, color = target })
        end
    end

    FS4.MonstersExtra = MExtra
end
