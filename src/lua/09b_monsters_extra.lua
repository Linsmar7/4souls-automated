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
            -- Um monstro que cobre outro forma um monte: o contador diz qual e a carta visivel
            local info = FS4.Combat.getMonsterInfo(slot.id)
            if info and info.ocupado and info.guid then
                table.insert(out, { slotId = slot.id, guid = info.guid, vida = tonumber(info.vida) or 0 })
            end
        end
        return out
    end

    -- Registro completo dos 54 Monstros especiais por GUID
    MExtra.DEFS = {
        -- Gatilhos globais por numero rolado (enquanto na mesa)
        ["0689fc"] = { rollNum = 2, kind = "mayRechargeItem", desc = "Olho da Mae Sagrado: ao rolar 2, pode recarregar 1 item" },
        ["2b6f3f"] = { rollNum = 3, kind = "allMonstersRollMod", amount = -1, desc = "Cerebro Sagrado: ao rolar 3, monstros tem -1 dado ate fim do turno" },
        ["384f02"] = { rollNum = 2, kind = "damageRoller", amount = 2, desc = "Gorfador Amaldicoado: ao rolar 2, sofre 2 de dano" },
        ["56b488"] = { rollNum = 5, kind = "drawLootRoller", amount = 1, desc = "Diarreia Sagrada: ao rolar 5, ganha +1 Loot" },
        ["6ef387"] = { rollNum = 6, kind = "cancelAndEndTurn", desc = "Mao Amaldicoada da Mae: ao rolar 6, cancela pilha e encerra turno" },
        ["76f94c"] = { rollNum = 1, kind = "gainCoinsRoller", amount = 1, desc = "Cocozinho Sagrado: ao rolar 1, ganha +1c" },
        ["80914b"] = { rollNum = 6, kind = "peek3Notice", desc = "Ossudo Sagrado: ao rolar 6, pode olhar 3 do topo de 1 deck" },
        ["9bf212"] = { rollNum = 4, kind = "activeMonstersAtkMod", amount = 1, desc = "Gaper Amaldicoado: ao rolar 4, monstros ativos ganham +1 ATK" },
        ["b09eae"] = { rollNum = 5, kind = "discardLootRoller", amount = 1, desc = "Gordo Amaldicoado: ao rolar 5, descarta 1 Loot" },
        ["c89dbb"] = { rollNum = 1, kind = "drawLootRoller", amount = 1, onDeath = "spawnCurse", desc = "O Mestre da Chuva: ao rolar 1, ganha 1 loot; ao morrer, revela Maldicao" },
        ["bebd38"] = { twoDiceRolls = true, desc = "Assombracao Amaldicoada: rola 2 dados, esquerda escolhe" },

        -- Gatilhos ao declarar ataque
        ["0203de"] = { onDeclare = "beastLowestDies", desc = "A Fera!: todos rolam, menor resultado morre" },
        ["1bbbee"] = { picksHelper = true, desc = "Irmas Vis: jogador ativo escolhe aliado para atacar junto" },
        ["5d70ad"] = { onDeclare = "whipperRoll", desc = "Chicoteador: ao declarar ataque, rola 1-2 -> 1 dano" },
        ["7d7490"] = { onDeclare = "dogmaDiscardOthers", desc = "Dogma: descarta outros monstros; ao morrer, invoca Os Cavaleiros" },
        ["2196fc"] = { mustBeAttacked = true, desc = "Krampus: deve atacar 1x no turno se possivel" },
        ["75f5ab"] = { attackPlayersRoll = 4, onTurnEnd = "lastAliveWins", desc = "Mega Satan: jogadores podem ser atacados com 4 ou mais; unico vivo no fim do turno vence" },
        ["7b3f82"] = { attackPlayersRoll = 4, desc = "A Sereia: o jogador ativo pode atacar outros, com 4 ou mais" },

        -- Gatilhos em combate (dano, rolagem de ataque, ativacao de item)
        ["08b04f"] = { cannotBeAttacked = true, monstersAtkMod = 1, dieWhenOtherMonsterDies = true, desc = "Cabeca da Morte: monstros +1 de ataque; morre quando outro monstro morrer" },
        ["689c91"] = { cannotBeAttacked = true, monstersRollMod = 1, dieWhenOtherMonsterDies = true, desc = "Pedro: monstros +1 dado; morre quando outro monstro morrer" },
        ["a82bb7"] = { otherMonstersRollMod = 1, onDeath = "sixthFromTop", desc = "Delirio: outros monstros +1 dado; volta ao deck ao morrer" },
        ["12a90b"] = { votesOnDamage = true, desc = "O Acoite: votacao chicote vs recuar" },
        ["12fbcd"] = { onMonsterDealsDamage = "healSelf1", desc = "Verruga: cura 1 ao causar dano" },
        ["707f6b"] = { onMonsterDealsDamage = "healSelf1", desc = "Gordao: cura 1 ao causar dano" },
        ["2a4389"] = { attackRoll = 3, attackRollEffect = "stealRandomLoot", desc = "Anel de Moscas: rolagem 3 rouba 1 loot" },
        ["45c819"] = { dodgesEvenAttackRolls = true, desc = "Nulo: sofre dano em rolagem sim e rolagem nao" },
        ["5abe2d"] = { onMonsterDealsDamage = "monstro2Roll", desc = "Monstro II: ao causar dano, 1-3 direita / 4-6 esquerda sofre 1 dano" },
        ["716be3"] = { onMonsterDamaged = "splashRight", desc = "Copia: dano causado tambem atinge jogador a direita" },
        ["efa0f2"] = { onMonsterDamaged = "splashLeft", desc = "Gemeo do Mal: dano causado tambem atinge jogador a esquerda" },
        ["82a433"] = { onMonsterDealsDamage = "splashLeft", desc = "Raiva Rastejante: dano causado tambem atinge jogador a esquerda" },
        ["7853da"] = { attackRoll = 1, attackRollEffect = "allMonstersRollPlus1", desc = "Pernas Longas do Papai: rolagem 1 de ataque -> monstros +1 dado" },
        ["7d6d63"] = { redirectsCombatDamage = true, desc = "Hornfel: previne e causa 1 dano a jogador aleatorio" },
        ["9c8b15"] = { killerGetsRewards = true, allPlayersAttack = true, desc = "Ultra Greed: todos os outros jogadores atacam apos cada rolagem" },
        ["b080e7"] = { attackerItemDamage = 1, desc = "Gurdy Jr.: ativar item causa 1 dano ao atacante" },
        ["b14f19"] = { anyItemDamage = 1, desc = "Gorfador Psi Amaldicoado: ativar item causa 1 dano" },
        ["be90fb"] = { evadesFirstDeath = true, desc = "Cavaleiro Sem-Cabeca: evita 1a morte, cura 2 HP" },
        ["c8a342"] = { attackRoll = 1, attackRollEffect = "healSelf2", desc = "Larvao: rolagem 1 de ataque cura 2 coracoes" },
        ["411ed6"] = { cancelsSecondAttackRoll = true, desc = "Cocozinhos: a 2a jogada de ataque do turno cancela o ataque" },
        ["d41fb9"] = { rollPreventsDamage = true, desc = "O Duque das Moscas: ao sofrer dano, rola 1 previne" },
        ["d6a9a9"] = { rollsAt1HP = "globin", desc = "Globin: ao atingir 1 HP, 1-4 sofre 1 dano / 5-6 cura 2" },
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
        ["fa258e"] = { deckAttackIfKilledOn = 6, desc = "Gaper: morto em jogada de ataque 6, ataque obrigatorio no baralho de monstros" },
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
                elseif def.kind == "activeMonstersAtkMod" then
                    -- So os monstros em jogo agora: quem chegar depois nao ganha
                    local mods = FS4.State.data.monsterAtkModByGuid
                    for _, other in ipairs(getActiveMonsters()) do
                        mods[other.guid] = (tonumber(mods[other.guid]) or 0) + def.amount
                    end
                    FS4.Notifier.notify({ category = "MONSTRO", title = "Monstros ativos: +" .. tostring(def.amount) .. " de ataque neste turno", reason = "Motivo: " .. def.desc .. ".", color = rollerColor })
                elseif def.kind == "mayRechargeItem" then
                    FS4.CardEngine.executeEffect({ kind = "rechargeChosenItem" }, rollerColor, FS4.CardsDB[m.guid].nome)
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
            elseif def and def.onTurnEnd == "lastAliveWins" and m.vida > 0 and FS4.PlayerFights.isLastAlive(endingColor) then
                FS4.TableAPI.declareWinner(endingColor, "E O UNICO VIVO", FS4.CardsDB[m.guid].nome .. " em jogo no fim do turno")
            end
        end
    end

    -- Chamado quando um monstro morre
    function MExtra.onMonsterKilled(deadGuid, killerColor)
        local def = deadGuid and MExtra.DEFS[deadGuid] or nil
        -- As escolhas ao morrer sao do jogador ativo, nao de quem matou
        local active = FS4.State.data.activeColor or killerColor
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
            elseif def.onDeath == "sixthFromTop" then
                MExtra.returnSixthFromTop(deadGuid)
            elseif def.onDeath == "peekHandNotice" then
                FS4.CardEngine.openTargetPicker(FS4.State.data.activeColor or killerColor, "Olho da Mamae — Olhar a mao de:", { kind = "lookHand" }, "chooseOtherPlayer")
            elseif def.onDeath == "stealSoul" then
                FS4.CardEngine.pickVictimWith("soul", active, "O Cordeiro — Receber 1 alma de:", { kind = "giveChosenSoul" })
            elseif def.onDeath == "stealNonEternal" then
                FS4.CardEngine.pickVictimWith("item", active, "Mao Morta da Mamae — Roubar item de:", { kind = "stealChosenItem" })
            elseif def.onDeath == "spawnBloat" or def.onDeath == "spawnCurse" then
                MExtra.startSearch(deadGuid, active)
            elseif def.onDeath == "giveSoulToOther" and MExtra.givesSoulAway(deadGuid, active) then
                MExtra.askSoulWinner(deadGuid, active)
            elseif def.onDeath == "roll16TopDeck" then
                FS4.Stack.rollThen(active, active, FS4.CardsDB[deadGuid].nome, { kind = "roll16TopDeck", cardGuid = deadGuid })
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
                    elseif mdef.dieWhenOtherMonsterDies and m.vida > 0 then
                        -- Morte de verdade: paga a recompensa, conta para outras cartas e repoe o slot
                        local name = FS4.CardsDB[m.guid].nome
                        FS4.Notifier.notify({ category = "MONSTRO", title = name .. " morreu junto!", reason = mdef.desc })
                        FS4.Combat.hitMonster({ slotId = m.slotId, amount = 99, color = active, source = name, name = name, silent = true })
                    end
                end
            end
        end
    end

    -- Mumia e Aranha Mumificada: com 1 ou 6, volta ao topo do baralho
    function MExtra.onReturnRoll(guid, roll, waited)
        if roll ~= 1 and roll ~= 6 then return end
        local obj = getObjectFromGUID(guid)
        local mPos = FS4.Config.DECKS.MONSTER.pos
        if waited then
            -- A rolagem esperou na Pilha: a carta ja esta no descarte
            FS4.TableAPI.withCard(guid, "MONSTER", function(card) FS4.TableAPI.putInDeck(card, "MONSTER", false) end)
        elseif FS4.TableAPI.isValid(obj) then
            obj.setPositionSmooth({ mPos.x, mPos.y + 1.5, mPos.z }, false, false)
            obj.setRotationSmooth({ 0, 180, 180 }, false, false)
        end
        FS4.Notifier.notify({ category = "MONSTRO", title = "Rolou " .. tostring(roll) .. ": monstro voltou ao topo do deck!", reason = MExtra.DEFS[guid].desc })
    end

    -- A Fera!: todos ja rolaram
    function MExtra.onBeastRolls(rolls)
        local minR = 7
        for _, r in pairs(rolls) do minR = math.min(minR, r) end
        for _, c in ipairs(getPlayers()) do
            if rolls[c] == minR then FS4.CardEngine.dealNonCombatDamageToPlayer(c, 99, "A Fera!") end
        end
        FS4.Notifier.notify({ category = "MORTE", title = "A Fera!: menor rolagem (" .. tostring(minR) .. ") morreu!", reason = MExtra.DEFS["0203de"].desc })
    end

    function MExtra.onWhipperRoll(color, roll)
        if roll > 2 then return end
        FS4.CardEngine.dealNonCombatDamageToPlayer(color, 1, "Chicoteador")
        FS4.Notifier.notify({ category = "MORTE", title = "Chicoteador (" .. tostring(roll) .. "): 1 dano em " .. FS4.Config.getColorName(color), reason = MExtra.DEFS["5d70ad"].desc, color = color })
    end

    -- Chamado quando um ataque e declarado contra um monstro especifico
    function MExtra.onDeclareAttack(monsterGuid, attackerColor)
        local def = monsterGuid and MExtra.DEFS[monsterGuid] or nil
        if not def or not def.onDeclare then return end
        if def.onDeclare == "beastLowestDies" then
            local pls = getPlayers()
            FS4.Combat.getCurrent().beastRolls = {}
            for i, c in ipairs(pls) do FS4.Stack.rollThen(c, c, "A Fera!", { kind = "beastRoll", players = #pls }, "declare") end
        elseif def.onDeclare == "whipperRoll" then
            FS4.Stack.rollThen(FS4.State.data.activeColor or attackerColor, attackerColor, "Chicoteador", { kind = "whipperRoll" }, "declare")
        elseif def.onDeclare == "dogmaDiscardOthers" then
            for _, m in ipairs(getActiveMonsters()) do
                local card = m.guid ~= monsterGuid and getObjectFromGUID(m.guid) or nil
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "MONSTER", false) end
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

    -- ------------------------------------------------------------------------
    -- REGRAS DE LUTA (chamadas por 09_combat e 13_card_buttons)
    -- "Jogador atacante" e quem ataca ESTE monstro: parado em outro slot, ele nao reage
    -- ------------------------------------------------------------------------
    local function defOf(guid) return guid and MExtra.DEFS[guid] or {} end
    MExtra.getDef = defOf

    -- Monstros em jogo: so a carta visivel de cada slot (a coberta nao esta em jogo)
    local function visibleGuids()
        local list = {}
        for i = 1, 5 do
            local info = FS4.Combat.getMonsterInfo(i)
            if info and info.ocupado and info.guid then table.insert(list, info.guid) end
        end
        return list
    end

    -- Delirio: "outros monstros"; Pedro: todos
    function MExtra.getMonstersRollMod(guid)
        local mod = 0
        for _, g in ipairs(visibleGuids()) do
            mod = mod + (defOf(g).monstersRollMod or 0)
            if g ~= guid then mod = mod + (defOf(g).otherMonstersRollMod or 0) end
        end
        return mod
    end

    -- Cabeca da Morte (enquanto em jogo) e Gaper Amaldicoado (ate o fim do turno)
    function MExtra.getMonstersAtkMod(guid)
        local mod = tonumber(FS4.State.data.monsterAtkModByGuid[guid]) or 0
        for _, g in ipairs(visibleGuids()) do mod = mod + (defOf(g).monstersAtkMod or 0) end
        return mod
    end

    -- Gaper: morto pelo dano de uma jogada de ataque com este resultado final
    function MExtra.onKilledByAttackRoll(guid, roll)
        if defOf(guid).deckAttackIfKilledOn == roll then
            FS4.Combat.requireDeckAttack(FS4.State.data.activeColor, FS4.CardsDB[guid].nome)
        end
    end

    -- Resultado final de uma jogada de ataque, antes do dano dela
    function MExtra.onAttackRoll(c, roll)
        local def = c.itemGuid and {} or defOf(c.monsterGuid)
        if def.attackRoll ~= roll then return end
        local what = def.attackRollEffect
        local color, name = c.attackerColor, tostring(c.monsterName)
        if what == "allMonstersRollPlus1" then
            FS4.State.data.monsterRollModAll = (tonumber(FS4.State.data.monsterRollModAll) or 0) + 1
            FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": todos os monstros +1 de dado neste turno", reason = "Motivo: jogada de ataque " .. roll .. ".", color = color })
        elseif what == "healSelf2" then
            FS4.Combat.healMonster(c.slotId, 2, name)
        elseif what == "stealRandomLoot" then
            local victims = {}
            for _, p in ipairs(getPlayers()) do
                if p ~= color and #FS4.Combat.getHandLootCards(p) > 0 then table.insert(victims, p) end
            end
            local steal = { kind = "stealRandomLoot", amount = 1, onlyColors = victims }
            if #victims == 1 then
                FS4.CardEngine.applyEffectToPlayer(color, victims[1], steal, name)
            elseif #victims > 1 then
                FS4.CardEngine.openTargetPicker(color, name .. " — Roubar 1 loot de:", steal, "chooseOtherPlayer")
            else
                FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": ninguem tem loot para roubar", reason = "Motivo: jogada de ataque " .. roll .. ".", color = color })
            end
        end
    end

    -- Nulo: a 1a jogada de ataque contra ele fere, a 2a nao, a 3a fere... enquanto estiver em jogo
    function MExtra.dodgesAttackRoll(c)
        if c.itemGuid or not defOf(c.monsterGuid).dodgesEvenAttackRolls then return false end
        local d = FS4.State.data
        d.nullAttackRolls = (tonumber(d.nullAttackRolls) or 0) + 1
        return d.nullAttackRolls % 2 == 0
    end

    -- Saiu de jogo (morreu, foi descartado ou coberto): se voltar, conta do comeco
    function MExtra.forgetAbsent()
        -- Durante a luta nao confere: alguem pode so ter levantado a carta para ler
        local d = FS4.State.data
        if not (d.nullAttackRolls or d.headlessRevived) or FS4.Combat.isActive() then return end
        local nullIn, headlessIn = false, false
        for _, g in ipairs(visibleGuids()) do
            nullIn = nullIn or defOf(g).dodgesEvenAttackRolls == true
            headlessIn = headlessIn or defOf(g).evadesFirstDeath == true
        end
        if not nullIn then d.nullAttackRolls = nil end
        -- Cavaleiro Sem-Cabeca: fora de jogo, a proxima vez dele volta a ser a primeira
        if d.headlessRevived and not headlessIn then
            local card = getObjectFromGUID("be90fb")
            local held = FS4.TableAPI.isValid(card) and (card.held_by_color or "") ~= ""
            if not held then d.headlessRevived, d.headlessBuff = false, false end
        end
    end

    function MExtra.cancelsSecondRoll(guid) return defOf(guid).cancelsSecondAttackRoll == true end
    function MExtra.rollsToPreventDamage(guid) return defOf(guid).rollPreventsDamage == true end

    -- Hornfel so previne o dano no jogador ativo
    function MExtra.redirectsDamage(c)
        return not c.itemGuid and defOf(c.monsterGuid).redirectsCombatDamage == true and c.attackerColor == FS4.State.data.activeColor
    end

    function MExtra.damageRandomPlayer(name, amount)
        local alive = {}
        for _, p in ipairs(getPlayers()) do if FS4.TableAPI.getLife(p) > 0 then table.insert(alive, p) end end
        if #alive == 0 then return end
        local victim = alive[math.random(1, #alive)]
        FS4.Notifier.notify({ category = "MORTE", title = name .. ": dano prevenido; " .. amount .. " de dano em " .. FS4.Config.getPlayerLabel(victim) .. " (sorteado)",
            reason = "Motivo: o dano de combate vira dano em um jogador aleatorio.", color = victim })
        FS4.CardEngine.dealNonCombatDamageToPlayer(victim, amount, name)
    end

    -- Depois de qualquer dano. ask(nome, motivo, dados) empilha a rolagem do jogador ativo
    function MExtra.onDamaged(slotId, res, ask)
        local kind = defOf(res.guid).rollsAt1HP
        if kind and res.vidaAntes > 1 and res.vidaDepois == 1 and FS4.Config.isValidPlayerColor(FS4.State.data.activeColor) then
            ask(FS4.CardsDB[res.guid].nome, "Chegou a 1 de vida. 1-4: sofre 1 de dano; 5-6: cura 2.", { kind = kind, slotId = slotId, guid = res.guid })
        end
    end

    -- Alguem ativou um ITEM (girar ou pagar $; personagem e sala nao sao itens)
    function MExtra.onItemActivated(color)
        local fight = FS4.Combat.isActive() and FS4.Combat.getCurrent() or {}
        for _, g in ipairs(visibleGuids()) do
            local def = defOf(g)
            local dmg = def.anyItemDamage or (fight.monsterGuid == g and fight.attackerColor == color and def.attackerItemDamage) or 0
            if dmg > 0 then
                local name = FS4.CardsDB[g].nome
                FS4.Notifier.notify({ category = "MORTE", title = name .. ": " .. FS4.Config.getPlayerLabel(color) .. " ativou um item e sofre " .. dmg, reason = "Motivo: habilidade do monstro em jogo.", color = color })
                FS4.CardEngine.dealNonCombatDamageToPlayer(color, dmg, name)
            end
        end
    end

    -- Delirio: volta como a 6a carta do baralho. O baralho fica reservado desde a morte, para a
    -- reposicao do slot so acontecer depois
    -- (o mesmo vale para quem procura carta no baralho ao morrer)
    local HOLDS_DECK = { sixthFromTop = true, spawnBloat = true, spawnCurse = true }
    local releases = {} -- [guid do morto] = solta o baralho
    local function releaseDeck(guid) if releases[guid] then releases[guid]() end end
    function MExtra.killerGetsRewards(guid) return defOf(guid).killerGetsRewards == true end
    function MExtra.onMonsterDying(guid)
        if not HOLDS_DECK[defOf(guid).onDeath or ""] or releases[guid] then return end
        FS4.DeckLook.hold("MONSTER", 1)
        local function release()
            if releases[guid] == nil then return end
            releases[guid] = nil
            FS4.DeckLook.hold("MONSTER", -1)
        end
        releases[guid] = release
        Wait.time(function() if releases[guid] == release then release() end end, 10) -- a carta nao chegou ao descarte
    end

    function MExtra.returnSixthFromTop(guid)
        local function done() releaseDeck(guid) end
        local above, order = {}, FS4.DeckLook.deckOrder("MONSTER")
        for g, i in pairs(order) do if i <= 5 then above[i] = g end end
        -- Espera a carta terminar de cair no descarte
        Wait.time(function()
            local found = FS4.TableAPI.withCard(guid, "MONSTER", function(card)
                FS4.TableAPI.putInDeck(card, "MONSTER", false)
                -- Ele entra em cima; as 5 que estavam no topo voltam por cima dele, uma por vez
                local i = #above + 1
                local function nextCard()
                    i = i - 1
                    if not above[i] then return done() end
                    FS4.DeckLook.takeFromDeck("MONSTER", above[i], function(c) FS4.TableAPI.putInDeck(c, "MONSTER", false) end, nextCard)
                end
                Wait.time(nextCard, 0.3)
                FS4.Notifier.notify({ category = "MONSTRO", title = FS4.CardsDB[guid].nome .. " voltou ao baralho (6a carta do topo)", reason = "Motivo: habilidade ao morrer." })
            end)
            if not found then done() end
        end, 0.5)
    end

    -- ------------------------------------------------------------------------
    -- PROCURAR NO BARALHO AO MORRER (Espreitador, O Mestre da Chuva)
    -- State.data.monsterSearches e uma fila salva com a partida. Enquanto houver procura, nenhum slot
    -- e reposto (Combat.refillSlot), para o jogador poder usar o slot do monstro que morreu.
    -- ------------------------------------------------------------------------
    local SEARCHES = {
        spawnBloat = { what = "O Inchado", match = function(guid) return guid == "91d04a" end },
        spawnCurse = { what = "uma Maldicao", match = function(guid) return FS4.CardsDB[guid] and FS4.CardsDB[guid].tipo == "MALDICAO" end }
    }

    local function searches() return FS4.State.data.monsterSearches end
    function MExtra.isSearching() return searches()[1] ~= nil end

    local nextSearch
    local function finishSearch()
        if searches()[1] then table.remove(searches(), 1) end
        if searches()[1] then return nextSearch() end
        for i = 1, 5 do FS4.Combat.refillSlot(i) end
        if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then FS4.BoardButtons.refreshMonsterAttackButtons() end
        FS4.HUD.refreshAll()
    end

    local function shuffleMonsters()
        local deck = FS4.TableAPI.getDeckObject("MONSTER")
        if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then deck.shuffle() end
    end

    local function placeFound(guid, slotId, name)
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        local counter = getObjectFromGUID(slot.counterGuid)
        if FS4.TableAPI.isValid(counter) then pcall(function() counter.call("activateZone") end) end
        FS4.DeckLook.hold("MONSTER", 1)
        FS4.DeckLook.takeFromDeck("MONSTER", guid, function(card)
            card.setPositionSmooth({ slot.pos.x, slot.pos.y + 0.6, slot.pos.z }, false, false)
            card.setRotationSmooth({ 0, 180, 0 }, false, false)
            FS4.Notifier.notify({ category = "MONSTRO", title = FS4.CardsDB[guid].nome .. " entrou no Slot " .. slotId .. "!", reason = "Motivo: " .. name .. " morreu; o baralho de monstros foi embaralhado." })
        end, function()
            shuffleMonsters()
            FS4.DeckLook.hold("MONSTER", -1)
            Wait.time(finishSearch, 0.8)
        end)
    end

    -- Slots abertos que nao estejam sendo atacados
    local function askSlot(guid)
        local head = searches()[1]
        local name = FS4.CardsDB[head.guid].nome
        local fighting = FS4.Combat.isActive() and FS4.Combat.getCurrent().slotId or nil
        local opts = {}
        for i = 1, math.min(5, math.max(1, tonumber(FS4.State.data.monsterSlotsCount) or 2)) do
            if i ~= fighting then
                local kind, _, current = FS4.Combat.classifyMonsterSlot(i)
                table.insert(opts, { label = "Slot " .. i .. (kind == "VAZIO" and " (vazio)" or (": cobrir " .. tostring(current))), kind = "searchedToSlot", targetGuid = guid, slotId = i, onClose = true })
            end
        end
        if #opts == 0 then
            shuffleMonsters()
            FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": nenhum slot livre", reason = "Motivo: o unico slot esta sendo atacado; a carta ficou no baralho.", color = head.color })
            return finishSearch()
        end
        if #opts == 1 then return placeFound(guid, opts[1].slotId, name) end
        FS4.CardEngine.openChoiceModal(head.color, name .. " — Onde colocar " .. FS4.CardsDB[guid].nome, opts)
    end

    nextSearch = function()
        local head = searches()[1]
        if not head then return end
        FS4.TableAPI.ensureDeckAvailable("MONSTER", function()
            if searches()[1] ~= head then return end
            local search = SEARCHES[MExtra.DEFS[head.guid].onDeath]
            local name = FS4.CardsDB[head.guid].nome
            local opts = {}
            for guid in pairs((FS4.DeckLook.deckOrder("MONSTER"))) do
                if search.match(guid) then table.insert(opts, { label = "Procurar: " .. FS4.CardsDB[guid].nome, kind = "searchedCard", targetGuid = guid, onClose = true }) end
            end
            if #opts == 0 then
                shuffleMonsters()
                FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": " .. search.what .. " nao esta no baralho", reason = "Motivo: o baralho de monstros foi embaralhado.", color = head.color })
                return finishSearch()
            end
            if #opts == 1 then return askSlot(opts[1].targetGuid) end
            table.sort(opts, function(a, b) return a.label < b.label end)
            FS4.CardEngine.openChoiceModal(head.color, name .. " — Procurar " .. search.what, opts)
        end)
    end

    function MExtra.startSearch(deadGuid, color)
        table.insert(searches(), { guid = deadGuid, color = color })
        releaseDeck(deadGuid)
        if #searches() == 1 then nextSearch() end
    end

    function MExtra.onSearchPicked(guid, slotId)
        local head = searches()[1]
        if not head then return false end
        -- A carta saiu do baralho com a janela aberta: procura de novo
        if not FS4.DeckLook.deckOrder("MONSTER")[guid] then nextSearch() return true end
        if not slotId or (FS4.Combat.isActive() and FS4.Combat.getCurrent().slotId == slotId) then askSlot(guid) return true end
        placeFound(guid, slotId, FS4.CardsDB[head.guid].nome)
        return true
    end

    -- Partida carregada com uma procura no meio: reabre a janela, se ela nao foi salva
    function MExtra.resumeSearch()
        local head = searches()[1]
        if not head then return end
        local d = FS4.State.data
        local open = { d.pendingChoices[head.color] }
        for _, entry in ipairs(d.pendingChoiceQueue[head.color] or {}) do table.insert(open, entry) end
        for _, entry in ipairs(open) do
            for _, ch in ipairs(entry.choices or {}) do
                if ch.kind == "searchedCard" or ch.kind == "searchedToSlot" then return end
            end
        end
        nextSearch()
    end

    -- ------------------------------------------------------------------------
    -- MONSTRO ENCANTADO: a alma que o jogador ativo ganharia vai para outro jogador.
    -- A carta espera no descarte ate a escolha: o slot e reposto e nada se perde ao salvar.
    -- ------------------------------------------------------------------------
    function MExtra.givesSoulAway(guid, color)
        return defOf(guid).onDeath == "giveSoulToOther" and color == FS4.State.data.activeColor and #getPlayers() > 1
    end

    function MExtra.askSoulWinner(guid, active)
        local others = {}
        for _, c in ipairs(getPlayers()) do if c ~= active then table.insert(others, c) end end
        local name, give = FS4.CardsDB[guid].nome, { kind = "gainDeadSoul", soulGuid = guid, mustChoose = true }
        if #others == 1 then
            -- Espera a carta terminar de cair no descarte
            Wait.time(function() FS4.CardEngine.applyEffectToPlayer(active, others[1], give, name) end, 0.6)
        else
            FS4.CardEngine.openTargetPicker(active, name .. " — Quem ganha esta alma?", give, "chooseOtherPlayer")
        end
    end

    FS4.MonstersExtra = MExtra
end
