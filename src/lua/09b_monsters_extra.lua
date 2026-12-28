-- ============================================================================
-- 09b_monsters_extra.lua — Monstros com regra propria, que o cadastro nao descreve:
-- rolagens de qualquer jogador, declaracao de ataque, regras de luta, fim de turno e morte.
-- Efeitos comuns (ao sofrer ou causar dano, ao morrer) ficam no cadastro: ver 10k_monster_effects.lua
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

    -- [guid] = regra. faceDown = a regra quando a carta esta com a outra face para cima (Os Cavaleiros)
    MExtra.DEFS = {
        -- Quando um jogador rola este numero, com o monstro em jogo. O efeito e de quem rolou (onlyActive: so do jogador ativo)
        ["0689fc"] = { rollNum = 2, effect = { kind = "mayRechargeItem" }, desc = "Olho da Mae Sagrado: ao rolar 2, pode recarregar 1 item" },
        ["2b6f3f"] = { rollNum = 3, effect = { kind = "allMonstersRollMod", amount = -1 }, desc = "Cerebro Sagrado: ao rolar 3, monstros tem -1 dado ate fim do turno" },
        ["4c505d"] = { rollNum = 4, effect = { kind = "gainCoins", amount = 2 }, desc = "Cabeca Sagrada do Keeper: ao rolar 4, ganha 2c" },
        ["599c7d"] = { rollNum = 3, effect = { kind = "healAllMonsters", amount = 2 }, desc = "Globin Amaldicoado: ao rolar 3, cada monstro cura 2" },
        ["b9664e"] = { rollNum = 6, effect = { kind = "healPlayer", amount = 1 }, desc = "Cocozao Sagrado: ao rolar 6, cura 1" },
        ["d457a2"] = { rollNum = 1, effect = { kind = "loseCoins", amount = 2 }, desc = "Keeper Amaldicoado: ao rolar 1, perde 2c" },
        ["384f02"] = { rollNum = 2, effect = { kind = "damageSelf", amount = 2 }, desc = "Gorfador Amaldicoado: ao rolar 2, sofre 2 de dano" },
        ["027f04"] = { rollNum = 4, effect = { kind = "damageAllPlayers", amount = 1 }, desc = "Tumor Amaldicoado: ao rolar 4, cada jogador sofre 1 de dano" },
        ["56b488"] = { rollNum = 5, effect = { kind = "drawLoot", amount = 1 }, desc = "Diarreia Sagrada: ao rolar 5, ganha +1 Loot" },
        ["6ef387"] = { rollNum = 6, effect = { kind = "theFoolEndTurn" }, onlyActive = true, desc = "Mao Amaldicoada da Mae: ao rolar 6, cancela a Pilha e encerra o turno" },
        ["76f94c"] = { rollNum = 1, effect = { kind = "gainCoins", amount = 1 }, desc = "Cocozinho Sagrado: ao rolar 1, ganha +1c" },
        ["80914b"] = { rollNum = 6, effect = { kind = "lookDeck", amount = 3, look = "order" }, desc = "Ossudo Sagrado: ao rolar 6, pode olhar 3 do topo de 1 deck" },
        ["9bf212"] = { rollNum = 4, effect = { kind = "activeMonstersAtkMod", amount = 1 }, desc = "Gaper Amaldicoado: ao rolar 4, monstros ativos ganham +1 ATK" },
        ["b09eae"] = { rollNum = 5, effect = { kind = "forceDiscardLoot", amount = 1 }, desc = "Gordo Amaldicoado: ao rolar 5, descarta 1 Loot" },
        ["c89dbb"] = { rollNum = 1, effect = { kind = "drawLoot", amount = 1 }, onDeath = "spawnCurse", desc = "O Mestre da Chuva: ao rolar 1, ganha 1 loot; ao morrer, revela Maldicao" },
        ["bebd38"] = { twoDiceRolls = true, desc = "Assombracao Amaldicoada: rola 2 dados, esquerda escolhe" },

        -- Gatilhos ao declarar ataque
        ["0203de"] = { onDeclare = "beastLowestDies", desc = "A Fera!: todos rolam, menor resultado morre",
            faceDown = { name = "Os Cavaleiros", mustBeAttacked = true, indomitable = true, pointsToFlip = 4 } },
        ["1bbbee"] = { picksHelper = true, desc = "Irmas Vis: jogador ativo escolhe aliado para atacar junto" },
        ["5d70ad"] = { whipsAttackers = true, desc = "Chicoteador: ao declarar ataque, rola 1-2 -> 1 dano" },
        ["7d7490"] = { onDeclare = "dogmaDiscardOthers", desc = "Dogma: descarta outros monstros; ao morrer, invoca Os Cavaleiros" },
        ["2196fc"] = { mustBeAttacked = true, desc = "Krampus: deve atacar 1x no turno se possivel" },
        ["75f5ab"] = { indomitable = true, attackPlayersRoll = 4, onTurnEnd = "lastAliveWins", desc = "Mega Satan: jogadores podem ser atacados com 4 ou mais; unico vivo no fim do turno vence" },
        ["7b3f82"] = { attackPlayersRoll = 4, desc = "A Sereia: o jogador ativo pode atacar outros, com 4 ou mais" },

        -- Gatilhos em combate (dano, rolagem de ataque, ativacao de item)
        ["08b04f"] = { cannotBeAttacked = true, monstersAtkMod = 1, dieWhenOtherMonsterDies = true, desc = "Cabeca da Morte: monstros +1 de ataque; morre quando outro monstro morrer" },
        ["689c91"] = { cannotBeAttacked = true, monstersRollMod = 1, dieWhenOtherMonsterDies = true, desc = "Pedro: monstros +1 dado; morre quando outro monstro morrer" },
        ["a82bb7"] = { otherMonstersRollMod = 1, onDeath = "sixthFromTop", desc = "Delirio: outros monstros +1 dado; volta ao deck ao morrer" },
        ["12a90b"] = { votesOnDamage = true, desc = "O Acoite: votacao chicote vs recuar" },
        ["45c819"] = { dodgesEvenAttackRolls = true, desc = "Nulo: sofre dano em rolagem sim e rolagem nao" },
        ["ae9fce"] = { immuneOn = { 6 }, desc = "Pin: sem dano em jogadas de ataque de 6" },
        ["2f5aff"] = { immuneOn = { 6 }, desc = "Saltador: sem dano em jogadas de ataque de 6" },
        ["fcce35"] = { immuneOn = { 6 }, desc = "Saltador Flamejante: sem dano em jogadas de ataque de 6" },
        ["c5df93"] = { immuneOn = { 4, 5 }, desc = "Rainha da Carnica: sem dano em jogadas de ataque de 4 ou 5" },
        ["41445c"] = { alsoHitOn = 1, desc = "Cavaleiro: com 1, o jogador atacante tambem causa dano" },
        ["de2275"] = { lowLife = { hp = 2, roll = 1 }, desc = "Larry Jr.: +1 dado com 2 de vida ou menos" },
        ["123428"] = { lowLife = { hp = 1, roll = 2 }, desc = "+2 dado com 1 de vida" },
        ["01306f"] = { lowLife = { hp = 2, roll = -1 }, desc = "-1 dado com 2 de vida ou menos" },
        ["8b5bcc"] = { lowLife = { hp = 1, atk = 1 }, desc = "Begotten: +1 ataque com 1 de vida" },
        ["cca464"] = { lowLife = { hp = 1, atk = 1 }, desc = "Gemeos: +1 ataque com 1 de vida" },
        ["a546cc"] = { doublesDamageOn = 1, desc = "Mamae!: dano dobrado em jogadas de ataque de 1" },
        ["e6f216"] = { doublesDamageOn = 1, desc = "dano dobrado em jogadas de ataque de 1" },
        ["bf2184"] = { extraDamageOn = 2, desc = "Gorfador: +1 de dano em jogadas de ataque de 2" },
        ["7d6d63"] = { redirectsCombatDamage = true, desc = "Hornfel: previne e causa 1 dano a jogador aleatorio" },
        ["9c8b15"] = { killerGetsRewards = true, allPlayersAttack = true, desc = "Ultra Greed: todos os outros jogadores atacam apos cada rolagem" },
        ["b080e7"] = { attackerItemDamage = 1, desc = "Gurdy Jr.: ativar item causa 1 dano ao atacante" },
        ["b14f19"] = { anyItemDamage = 1, desc = "Gorfador Psi Amaldicoado: ativar item causa 1 dano" },
        ["be90fb"] = { evadesFirstDeath = { life = 2, roll = 1, atk = -1 }, desc = "Cavaleiro Sem-Cabeca: na 1a vez que morreria, cura 2 e fica com +1 dado e -1 ataque ate o fim do turno" },
        ["411ed6"] = { immuneOn = { 1, 3, 4, 5, 6 }, cancelsSecondAttackRoll = true, desc = "Cocozinhos: so sofre dano com 2; a 2a jogada de ataque do turno cancela o ataque" },
        ["d41fb9"] = { rollPreventsDamage = true, desc = "O Duque das Moscas: ao sofrer dano, rola 1 previne" },
        ["d6a9a9"] = { rollsAt1HP = "globin", desc = "Globin: ao atingir 1 HP, 1-4 sofre 1 dano / 5-6 cura 2" },

        -- Gatilhos de morte de monstro / fim de turno. onAnyMonsterDeath: "cada vez que um monstro morrer", ele mesmo tambem
        ["2269e1"] = { onDeath = "spawnBloat", desc = "Espreitador: ao morrer, coloca O Inchado no slot" },
        ["31d3d6"] = { onDeath = "stealSoul", desc = "O Cordeiro: ao morrer, rouba 1 alma de outro jogador" },
        ["38cf60"] = { onDeath = "stealNonEternal", desc = "Mao Morta da Mamae: ao morrer, rouba 1 item nao-eterno" },
        ["3d2b30"] = { onDeath = "giveSoulToOther", desc = "Monstro Encantado: ao ganhar essa alma, da para outro jogador" },
        ["4b8ca1"] = { onAnyMonsterDeath = { kind = "extraAttack", amount = 1 }, desc = "Portal Sagrado: cada vez que um monstro morrer, +1 ataque" },
        ["6cbb45"] = { onAnyMonsterDeath = { kind = "expandMonsterSlots", amount = 1 }, desc = "Mulligan Amaldicoada: cada vez que um monstro morrer, +1 slot de monstro" },
        ["9aa582"] = { onAnyMonsterDeath = { kind = "damageRandomPlayer", amount = 3 }, desc = "Mulliboom Amaldicoado: cada vez que um monstro morrer, 3 dano aleatorio" },
        ["a28f54"] = { onDeath = "roll16TopDeck", desc = "Aranha Mumificada: ao morrer, 1 ou 6 volta ao topo do deck" },
        ["d1db09"] = { onDeath = "roll16TopDeck", desc = "Mumia: ao morrer, 1 ou 6 volta ao topo do deck" },
        ["a41518"] = { onDeath = "momsHeartWin", desc = "Coracao da Mamae: quem tiver mais almas vence" },
        ["a88cfa"] = { onAnyMonsterDeath = { kind = "mayGainCoins", amount = 3 }, desc = "Ganancioso Sagrado: cada monstro que morrer, o jogador ativo pode ganhar 3c" },
        ["588b10"] = { doublesRewardIfKilledOn = 6, desc = "Cocozao: morto em jogada de ataque 6, recompensa em dobro" },
        ["d40082"] = { onTurnEnd = "activeLoot1", desc = "Gorfado Psi Sagrado: fim do turno, jogador ativo loot 1" },
        ["f4f3cd"] = { onDeath = "peekHandNotice", desc = "Olho da Mamae: ao morrer, olhe a mao de um jogador" },
        ["fa258e"] = { deckAttackIfKilledOn = 6, desc = "Gaper: morto em jogada de ataque 6, ataque obrigatorio no baralho de monstros" },
    }

    local NO_RULE = {}
    local function defOf(guid)
        local def = guid and MExtra.DEFS[guid] or NO_RULE
        if def.faceDown then
            local card = getObjectFromGUID(guid)
            if FS4.TableAPI.isValid(card) and card.is_face_down then return def.faceDown end
        end
        return def
    end
    MExtra.getDef = defOf

    function MExtra.canBeAttacked(guid) return not defOf(guid).cannotBeAttacked end

    local function reactsToRoll(def, color, roll)
        return def.rollNum == roll and (not def.onlyActive or color == FS4.State.data.activeColor)
    end

    -- Chamado sempre que qualquer rolagem resolve na Pilha
    function MExtra.onAnyRollResolved(rollerColor, finalVal)
        for _, m in ipairs(getActiveMonsters()) do
            local def = defOf(m.guid)
            if reactsToRoll(def, rollerColor, finalVal) then
                FS4.CardEngine.executeEffect(FS4.CardEngine.withGuid(def.effect, m.guid), rollerColor, FS4.CardsDB[m.guid].nome)
            end
        end
    end

    -- Mao Amaldicoada da Mae: a jogada de ataque que encerra o turno nao chega a dar dano (quem encerra e onAnyRollResolved)
    function MExtra.endsTurnOnRoll(color, roll)
        for _, m in ipairs(getActiveMonsters()) do
            local def = defOf(m.guid)
            if def.effect and def.effect.kind == "theFoolEndTurn" and reactsToRoll(def, color, roll) then return true end
        end
        return false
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
    -- gotSoul = a carta virou alma do jogador ativo
    function MExtra.onMonsterKilled(deadGuid, killerColor, gotSoul)
        local def = deadGuid and MExtra.DEFS[deadGuid] or nil
        -- As escolhas ao morrer sao do jogador ativo, nao de quem matou
        local active = FS4.State.data.activeColor or killerColor
        if def and def.onDeath then
            if def.onDeath == "sixthFromTop" then
                FS4.DeckLook.insertAt("MONSTER", deadGuid, 6, function() MExtra.releaseDeck(deadGuid) end)
                FS4.Notifier.notify({ category = "MONSTRO", title = FS4.CardsDB[deadGuid].nome .. " voltou ao baralho (6a carta do topo)", reason = "Motivo: habilidade ao morrer." })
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
            elseif def.onDeath == "momsHeartWin" and gotSoul then
                Wait.time(function() FS4.CardEngine.executeEffect({ kind = "mostSoulsWins" }, active, FS4.CardsDB[deadGuid].nome) end, 0.6) -- a alma termina de pousar
            end
        end

        -- Quem acabou de morrer ainda pode aparecer no espaco: conta uma vez so
        local guids = { deadGuid }
        for _, m in ipairs(getActiveMonsters()) do if m.guid ~= deadGuid then table.insert(guids, m.guid) end end
        for _, guid in ipairs(guids) do
            local effect = defOf(guid).onAnyMonsterDeath
            if effect then FS4.CardEngine.executeEffect(effect, active, FS4.CardsDB[guid].nome) end
        end
        for _, m in ipairs(getActiveMonsters()) do
            if m.guid ~= deadGuid and m.vida > 0 and defOf(m.guid).dieWhenOtherMonsterDies then
                -- Morte de verdade: paga a recompensa, conta para outras cartas e repoe o slot
                local name = FS4.CardsDB[m.guid].nome
                FS4.Notifier.notify({ category = "MONSTRO", title = name .. " morreu junto!", reason = defOf(m.guid).desc })
                FS4.Combat.hitMonster({ slotId = m.slotId, amount = 99, color = active, source = name, name = name, silent = true })
            end
        end
    end

    -- Mumia e Aranha Mumificada: com 1 ou 6, volta ao topo do baralho
    -- O baralho ficou reservado na morte (HOLDS_DECK): a reposicao do espaco so compra depois
    function MExtra.onReturnRoll(guid, roll)
        if roll ~= 1 and roll ~= 6 then return MExtra.releaseDeck(guid) end
        FS4.Notifier.notify({ category = "MONSTRO", title = "Rolou " .. tostring(roll) .. ": monstro volta ao topo do deck!", reason = MExtra.DEFS[guid].desc })
        -- Espera a carta terminar de cair no descarte
        Wait.time(function()
            FS4.TableAPI.withCard(guid, "MONSTER", function(card) FS4.TableAPI.putInDeck(card, "MONSTER", false) end)
            Wait.time(function() MExtra.releaseDeck(guid) end, 0.5)
        end, 0.5)
    end

    -- ------------------------------------------------------------------------
    -- OS CAVALEIROS / A FERA! (as duas faces da mesma carta)
    -- ------------------------------------------------------------------------
    local BEAST = "0203de"

    -- Cada jogador rola; quem tirar o menor numero morre
    local function rollBeast()
        local pls = getPlayers()
        FS4.State.data.beastRolls = {}
        for _, c in ipairs(pls) do FS4.Stack.rollThen(c, c, "A Fera!", { kind = "beastRoll", players = #pls }, "declare") end
    end

    function MExtra.onBeastRolls(rolls)
        local lowest = 7
        for _, roll in pairs(rolls) do lowest = math.min(lowest, roll) end
        FS4.Notifier.notify({ category = "MORTE", title = "A Fera!: quem rolou " .. lowest .. " morre!", reason = MExtra.DEFS[BEAST].desc })
        for _, c in ipairs(getPlayers()) do
            if rolls[c] == lowest then FS4.CardEngine.executeEffect({ kind = "killPlayer" }, c, "A Fera!") end
        end
    end

    -- Os Cavaleiros: em vez de morrer, ganham 1 ponto e curam tudo; com 4, viram A Fera!
    local function gainPointInstead(def, guid, slotId, stats)
        local active = FS4.State.data.activeColor
        if FS4.MonsterSlots.isAttacked(slotId) then
            FS4.Combat.endCombat(def.name .. " cancelaram o ataque")
            FS4.Stack.fizzleCombatRolls(def.name .. " cancelaram o ataque")
        end
        FS4.Shop.gainTopDeck(active, "Motivo: " .. def.name .. " iam morrer.")
        FS4.CustomCards.addCounters(guid, 1, def.name, active)
        if FS4.CustomCards.getCounters(guid) < def.pointsToFlip then
            getObjectFromGUID(FS4.Config.MONSTER_SLOTS[slotId].counterGuid).call("setValue", tonumber(stats.vida))
        else
            FS4.CustomCards.setCounters(guid, 0)
            getObjectFromGUID(guid).setRotation({ 0, 180, 0 }) -- o contador do espaco passa sozinho para a vida da outra face
            FS4.Notifier.notify({ category = "MONSTRO", title = def.name .. " viraram A FERA!", reason = "Motivo: " .. def.pointsToFlip .. " pontos.", color = active, duration = 5.0 })
            rollBeast()
        end
        FS4.HUD.refreshAll()
        return true
    end

    -- Cavaleiro Sem-Cabeca: so na 1a vez. headlessRevived e headlessBuff ficam salvos na partida
    local function surviveOnce(def, guid, slotId, color)
        local d, survive = FS4.State.data, def.evadesFirstDeath
        local counter = getObjectFromGUID(FS4.Config.MONSTER_SLOTS[slotId].counterGuid)
        if d.headlessRevived or not FS4.TableAPI.isValid(counter) then
            d.headlessRevived, d.headlessBuff = false, false
            return false
        end
        d.headlessRevived, d.headlessBuff = true, true
        counter.call("setValue", survive.life)
        FS4.Combat.syncMonsterHP()
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = "Cavaleiro Sem-Cabeca evitou a morte!",
            reason = "Motivo: Na 1a vez que morreria, cura 2 de vida e fica com +1 dado e -1 ataque ate o fim do turno.",
            color = color
        })
        FS4.HUD.refreshAll()
        return true
    end

    -- true = a morte foi trocada por outra coisa
    function MExtra.replacesDeath(guid, slotId, stats, attackerColor)
        local def = defOf(guid)
        if def.pointsToFlip then return gainPointInstead(def, guid, slotId, stats) end
        return def.evadesFirstDeath ~= nil and surviveOnce(def, guid, slotId, attackerColor)
    end

    -- Dogma morreu: Os Cavaleiros saem da reserva, embaixo da mesa. Devolve o lugar deles, ou nil se ja estao em jogo
    function MExtra.getHorsemenSpot(slotPos)
        local card = getObjectFromGUID(BEAST)
        if not FS4.TableAPI.isValid(card) or card.getPosition().y > 0 then return nil end
        for _, slot in ipairs(FS4.Config.MONSTER_SLOTS) do
            if math.abs(slot.pos.x - slotPos.x) < 1 and math.abs(slot.pos.z - slotPos.z) < 1 then
                return FS4.Config.MONSTER_SLOTS[FS4.MonsterSlots.reserve(BEAST, slot.id)].pos
            end
        end
    end

    function MExtra.onWhipperRoll(color, roll)
        if roll > 2 then return end
        FS4.CardEngine.dealNonCombatDamageToPlayer(color, 1, "Chicoteador")
        FS4.Notifier.notify({ category = "MORTE", title = "Chicoteador (" .. tostring(roll) .. "): 1 dano em " .. FS4.Config.getColorName(color), reason = MExtra.DEFS["5d70ad"].desc, color = color })
    end

    -- Qualquer jogador declarou um ataque, contra qualquer alvo
    function MExtra.onAnyAttackDeclared(attackerColor)
        for _, m in ipairs(getActiveMonsters()) do
            if defOf(m.guid).whipsAttackers then
                FS4.Stack.rollThen(FS4.State.data.activeColor or attackerColor, attackerColor, FS4.CardsDB[m.guid].nome, { kind = "whipperRoll" }, "declare")
            end
        end
    end

    -- Chamado quando um ataque e declarado contra um monstro especifico
    function MExtra.onDeclareAttack(monsterGuid, attackerColor)
        local def = defOf(monsterGuid)
        if def.onDeclare == "beastLowestDies" then
            rollBeast()
        elseif def.onDeclare == "dogmaDiscardOthers" then
            for i = 1, 5 do
                local kind, info = FS4.Combat.classifyMonsterSlot(i)
                if kind == "MONSTRO" and info.guid ~= monsterGuid then FS4.MonsterSlots.discard(i, info.guid, 1.2) end
            end
            FS4.Notifier.notify({ category = "MONSTRO", title = "Dogma: outros monstros descartados!", reason = def.desc, color = attackerColor })
        end
    end

    -- ------------------------------------------------------------------------
    -- REGRAS DE LUTA (chamadas por 09_combat e 13_card_buttons)
    -- "Jogador atacante" e quem ataca ESTE monstro: parado em outro slot, ele nao reage
    -- ------------------------------------------------------------------------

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

    -- Mudanca de dado ("roll") ou de ataque ("atk") que a regra do proprio monstro faz nele:
    -- com pouca vida, ou depois de evitar a morte (ate o fim do turno)
    function MExtra.getOwnMod(guid, hp, stat)
        local def, mod = defOf(guid), 0
        if def.lowLife and hp <= def.lowLife.hp then mod = def.lowLife[stat] or 0 end
        if def.evadesFirstDeath and FS4.State.data.headlessBuff == true then mod = mod + def.evadesFirstDeath[stat] end
        return mod
    end

    -- Dano que o monstro causa no erro com este resultado. roll = nil: valor sem os efeitos que dependem do dado
    function MExtra.changeDamageByRoll(guid, roll, damage)
        local def = defOf(guid)
        if not roll then return damage end
        if def.extraDamageOn == roll then damage = damage + 1 end
        return def.doublesDamageOn == roll and damage * 2 or damage
    end

    -- Cavaleiro: com este resultado o jogador atacante fere o monstro, mesmo errando
    function MExtra.isAlsoHitOn(guid, roll) return defOf(guid).alsoHitOn == roll end

    -- Nulo: a 1a jogada de ataque contra ele fere, a 2a nao, a 3a fere... enquanto estiver em jogo
    local function dodgesByTurn()
        local d = FS4.State.data
        d.nullAttackRolls = (tonumber(d.nullAttackRolls) or 0) + 1
        return d.nullAttackRolls % 2 == 0
    end

    -- O monstro nao sofre dano desta jogada de ataque, mesmo que ela acerte. Chamar uma vez por jogada (o Nulo conta)
    function MExtra.avoidsAttackRoll(c, roll)
        local def = c.itemGuid and NO_RULE or defOf(c.monsterGuid)
        for _, n in ipairs(def.immuneOn or {}) do if n == roll then return true end end
        return def.dodgesEvenAttackRolls == true and dodgesByTurn()
    end

    -- Saiu de jogo (morreu, foi descartado ou coberto): se voltar, conta do comeco
    function MExtra.forgetAbsent()
        -- Durante a luta nao confere: alguem pode so ter levantado a carta para ler
        local d = FS4.State.data
        if FS4.CustomCards.getCounters(BEAST) > 0 and not FS4.MonsterEffects.slotOf(BEAST) then FS4.CustomCards.setCounters(BEAST, 0) end
        if not (d.nullAttackRolls or d.headlessRevived) or FS4.Combat.isActive() then return end
        local nullIn, headlessIn = false, false
        for _, g in ipairs(visibleGuids()) do
            nullIn = nullIn or defOf(g).dodgesEvenAttackRolls == true
            headlessIn = headlessIn or defOf(g).evadesFirstDeath ~= nil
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

    -- Hornfel so previne o dano no jogador ativo
    function MExtra.redirectsDamage(c)
        return not c.itemGuid and defOf(c.monsterGuid).redirectsCombatDamage == true and c.attackerColor == FS4.State.data.activeColor
    end

    -- Sorteia entre os vivos, menos except
    function MExtra.damageRandomPlayer(name, amount, reason, except)
        local alive = {}
        for _, p in ipairs(getPlayers()) do if p ~= except and FS4.TableAPI.getLife(p) > 0 then table.insert(alive, p) end end
        if #alive == 0 then return end
        local victim = alive[math.random(1, #alive)]
        FS4.Notifier.notify({ category = "MORTE", title = name .. ": " .. amount .. " de dano em " .. FS4.Config.getPlayerLabel(victim) .. " (sorteado)", reason = "Motivo: " .. reason, color = victim })
        FS4.CardEngine.dealNonCombatDamageToPlayer(victim, amount, name)
    end

    -- ------------------------------------------------------------------------
    -- O JOGADOR ATIVO ROLA POR UMA HABILIDADE DO MONSTRO
    -- monsterRoll = { kind, slotId, guid, hit } fica na Pilha (e no save) e volta em onAbilityRoll
    -- ------------------------------------------------------------------------
    local function askRoll(name, reason, monsterRoll)
        local roller = FS4.State.data.activeColor
        if not FS4.Config.isValidPlayerColor(roller) then return false end
        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = roller,
            title = name .. " (d6)",
            details = "Motivo: " .. reason,
            rollBase = math.random(1, 6),
            rollMod = 0,
            rollSource = "MONSTER_ABILITY",
            monsterRoll = monsterRoll
        })
        return true
    end

    -- O Duque das Moscas: o dano (hit) espera o dado. true = esta esperando
    function MExtra.askToPreventDamage(hit, info)
        return defOf(info.guid).rollPreventsDamage == true and askRoll(FS4.Combat.monsterNameOf(info),
            "Ia sofrer " .. tostring(hit.amount) .. " de dano: com 1, o dano e prevenido.", { kind = "preventOn1", slotId = hit.slotId, guid = info.guid, hit = hit })
    end

    -- Depois de qualquer dano. Globin: ao chegar a 1 de vida
    function MExtra.onDamaged(slotId, res)
        local kind = defOf(res.guid).rollsAt1HP
        if kind and res.vidaAntes > 1 and res.vidaDepois == 1 then
            askRoll(FS4.CardsDB[res.guid].nome, "Chegou a 1 de vida. 1-4: sofre 1 de dano; 5-6: cura 2.", { kind = kind, slotId = slotId, guid = res.guid })
        end
    end

    local ON_ABILITY_ROLL = {}

    function ON_ABILITY_ROLL.preventOn1(mr, roll, name)
        if roll ~= 1 then return FS4.Combat.applyDelayedHit(mr.hit, mr.guid) end
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = name .. " (1): preveniu " .. tostring(mr.hit.amount) .. " de dano!",
            reason = "Motivo: O jogador ativo rolou 1.",
            color = FS4.State.data.activeColor
        })
    end

    function ON_ABILITY_ROLL.globin(mr, roll, name)
        local source = name .. " (" .. tostring(roll) .. ")"
        if roll > 4 then return FS4.Combat.healMonster(mr.slotId, 2, source) end
        FS4.Combat.applyDelayedHit({ slotId = mr.slotId, amount = 1, color = FS4.State.data.activeColor, source = source, name = name }, mr.guid)
    end

    function MExtra.onAbilityRoll(mr, roll)
        local info = FS4.Combat.stillThere(mr.slotId, mr.guid, mr.hit)
        if info then ON_ABILITY_ROLL[mr.kind](mr, roll, FS4.Combat.monsterNameOf(info)) end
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
    local HOLDS_DECK = { sixthFromTop = true, roll16TopDeck = true, spawnBloat = true, spawnCurse = true }
    local releases = {} -- [guid do morto] = solta o baralho
    local function releaseDeck(guid) if releases[guid] then releases[guid]() end end
    MExtra.releaseDeck = releaseDeck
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

    -- ------------------------------------------------------------------------
    -- PROCURAR NO BARALHO AO MORRER (Espreitador, O Mestre da Chuva)
    -- State.data.monsterSearches e uma fila salva com a partida. Enquanto houver procura, nenhum slot
    -- e reposto (MonsterSlots.refill), para o jogador poder usar o slot do monstro que morreu.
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
        for i = 1, 5 do FS4.MonsterSlots.refill(i) end
        if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then FS4.BoardButtons.refreshMonsterAttackButtons() end
        FS4.HUD.refreshAll()
    end

    local function shuffleMonsters()
        local deck = FS4.TableAPI.getDeckObject("MONSTER")
        if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then deck.shuffle() end
    end

    local function placeFound(guid, slotId, name)
        FS4.DeckLook.hold("MONSTER", 1)
        FS4.DeckLook.takeFromDeck("MONSTER", guid, function(card)
            FS4.Notifier.notify({ category = "MONSTRO", title = FS4.CardsDB[guid].nome .. " entrou no Slot " .. FS4.MonsterSlots.put(card, slotId) .. "!", reason = "Motivo: " .. name .. " morreu; o baralho de monstros foi embaralhado." })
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
        local opts = FS4.MonsterSlots.options({ kind = "searchedToSlot", targetGuid = guid, onClose = true })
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
