-- ============================================================================
-- 10_card_engine.lua — Motor Orientado a Dados de Efeitos e Triggers de Cartas
-- Escaneia a mesa real dos jogadores, dispara triggers de Inicio/Fim de Turno,
-- aplica passivos de Loja/Combate, triggers de Morte e resolve Loots na Pilha.
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = {}

    local Common = FS4.Common
    local say, label = Common.say, Common.label

    -- ------------------------------------------------------------------------
    -- ESCANEAMENTO DA MESA DO JOGADOR (SLOTS 1..14 DE PONTOS[cor])
    -- ------------------------------------------------------------------------
    -- Copia do efeito com a carta de origem (contadores e recarga precisam saber qual carta disparou)
    local function withGuid(ef, guid)
        local copy = Common.copyOf(ef)
        copy.cardGuid = guid
        return copy
    end

    CardEngine.withGuid = withGuid

    -- [kind] = function(effect, ownerColor, cardName): efeitos registrados por outros modulos
    local KINDS = {}
    CardEngine.KINDS = KINDS
    CardEngine.ON_MONSTER = {} -- [kind] = funcao(monstro { guid }, quem escolheu, carta, efeito): o que o efeito faz quando o alvo escolhido e um monstro

    -- Regra que a carta segue agora: a dela, ou a do item que ela copiou. Pontos e recarga continuam
    -- na carta de verdade (Diplopia: ate o fim do turno; Massa de Modelar e Heranca: enquanto em jogo)
    function CardEngine.ruleGuid(guid)
        if not guid then return nil end
        local d = FS4.State.data
        local rule = (d.glitchCopies or {})[guid] or (d.copiedItems or {})[guid] or (d.permanentCopies or {})[guid]
        return rule and FS4.CardsDB[rule] and rule or guid
    end

    -- "Enxofre (Massa de Modelar)", ou nil se a carta nao e copia
    function CardEngine.getCopyName(guid)
        local rule = CardEngine.ruleGuid(guid)
        if rule == guid then return nil end
        return FS4.CardsDB[rule].nome .. " (" .. (FS4.CardsDB[guid] and FS4.CardsDB[guid].nome or "copia") .. ")"
    end

    -- A carta existe fora de um monte, ou ha uma copia dela? (evita varrer a mesa a toa)
    function CardEngine.isAround(guid)
        if getObjectFromGUID(guid) then return true end
        local d = FS4.State.data
        for _, map in ipairs({ d.glitchCopies or {}, d.copiedItems or {}, d.permanentCopies or {} }) do
            for _, rule in pairs(map) do if rule == guid then return true end end
        end
        return false
    end

    local function scanBoardRaw(playerColor)
        local found = {}
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then
            return found
        end

        local seenGuids = {}
        local pontos = PONTOS[playerColor]
        -- Escaneia slots 1..14 (mesa) + 15..16 (maldicoes/pilulas) para disparar triggers de Maldicoes!
        for idx = 1, 16 do
            local pt = pontos[idx]
            if pt then
                local pos = { x = pt[1], y = pt[2], z = pt[3] }
                local obj = FS4.TableAPI.getTopCardAt(pos, 1.35)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local guid = obj.getGUID()
                    if not seenGuids[guid] then
                        seenGuids[guid] = true
                        local name = FS4.TableAPI.getCardDisplayName(obj, "")
                        -- Copia: guid e a regra que vale; realGuid e a carta que esta na mesa
                        local realGuid = guid
                        guid = CardEngine.ruleGuid(realGuid)
                        if guid ~= realGuid then name = FS4.CardsDB[guid].nome end
                        local dbEntry = FS4.CardsDB and FS4.CardsDB[guid] or nil
                        local customEffects = (dbEntry and type(dbEntry.efeitos) == "table") and CardEngine.markedEffects(realGuid, dbEntry.efeitos) or nil
                        table.insert(found, {
                            guid = guid,
                            realGuid = realGuid,
                            slot = idx,
                            name = name,
                            obj = obj,
                            customEffects = customEffects
                        })
                    end
                end
            end
        end

        return found
    end

    function CardEngine.scanPlayerBoard(playerColor)
        return FS4.TableAPI.withScanCache(function() return scanBoardRaw(playerColor) end)
    end

    -- Verifica se um jogador possui uma carta especifica pelo GUID na mesa (slots 1..14)
    function CardEngine.hasBoardGuid(playerColor, targetGuid)
        if not targetGuid then return false, nil end
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.guid == targetGuid then
                return true, c
            end
        end
        return false, nil
    end

    -- Verifica se um jogador tem determinado efeito passivo/custom na mesa (slots 1..14)
    function CardEngine.hasBoardEffect(playerColor, kindName)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.kind == kindName then
                        return true, c
                    end
                end
            end
        end
        return false, nil
    end

    local BITTEN_LEAF = "51ccef"

    -- Consome escudo de prevencao de dano (ex: V. O Hierofante, Coracao da Alma)
    function CardEngine.consumeDamagePrevention(targetColor, dmg, sourceName)
        dmg = tonumber(dmg) or 0
        if dmg <= 0 then return 0 end
        dmg = FS4.Treasures.changeDamage(targetColor, dmg, sourceName)
        if FS4.TreasuresExtra and FS4.TreasuresExtra.capDamage then dmg = FS4.TreasuresExtra.capDamage(targetColor, dmg) end

        -- Folha Mordida: fora do proprio turno, previne todo dano (99 = efeito que mata, nao e dano)
        if dmg < 99 and FS4.State.data.activeColor ~= targetColor and CardEngine.hasBoardGuid(targetColor, BITTEN_LEAF) then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "Folha Mordida preveniu " .. tostring(dmg) .. " dano!",
                reason = "Motivo: " .. FS4.Config.getPlayerLabel(targetColor) .. " nao sofre dano fora do proprio turno (fonte: " .. tostring(sourceName or "efeito") .. ").",
                color = targetColor
            })
            return 0
        end

        -- Trinkets que rolam ao receber dano (Bola de pelo do Guppy: 6 previne 1)
        for _, c in ipairs(CardEngine.scanPlayerBoard(targetColor)) do
            for _, ef in ipairs(c.customEffects or {}) do
                if ef.kind == "rollPreventDamage" and dmg > 0 then
                    local need = tonumber(ef.rollNumber) or 6
                    local d6 = FS4.GroupFights.instantRoll(targetColor, function(v) return v == need end)
                    local ok = d6 == need
                    if ok then dmg = math.max(0, dmg - (tonumber(ef.amount) or 1)) end
                    FS4.Notifier.notify({
                        category = "TRIGGER",
                        title = c.name .. " (" .. tostring(d6) .. "): " .. (ok and "preveniu 1 de dano!" or "nao preveniu"),
                        reason = "Motivo: Rolagem automatica ao receber dano de " .. tostring(sourceName or "efeito") ..
                                 " (precisa de " .. tostring(ef.rollNumber or 6) .. ").",
                        color = targetColor
                    })
                end
            end
        end
        if dmg <= 0 then return 0 end

        -- Coracao Mordido: o proximo dano inteiro (99 = efeito que mata)
        if dmg < 99 and FS4.StarterItems.preventsNext("preventNextByColor", targetColor, FS4.Config.getPlayerLabel(targetColor), dmg, sourceName) then return 0 end

        dmg = FS4.Treasures.hatPrevents(targetColor, dmg, sourceName)
        if dmg <= 0 then return 0 end

        local pool = FS4.State and FS4.State.data and FS4.State.data.damagePreventByColor
        local shield = (pool and tonumber(pool[targetColor])) or 0
        if shield <= 0 then return dmg end
        local blocked = math.min(shield, dmg)
        pool[targetColor] = shield - blocked
        local rem = dmg - blocked
        FS4.Notifier.notify({
            category = "TRIGGER",
            title = "Escudo preveniu " .. tostring(blocked) .. " dano em " .. FS4.Config.getPlayerLabel(targetColor) .. "!",
            reason = "Motivo: Prevencao de dano absorveu " .. tostring(blocked) .. " de " .. tostring(dmg) ..
                     " (restam " .. tostring(pool[targetColor]) .. " de escudo; fonte: " .. tostring(sourceName or "efeito") .. ").",
            color = targetColor
        })
        return rem
    end

    -- Dispara efeitos quando uma carta/item e destruido (ex: Osso da Sorte -> +1 Tesouro)
    function CardEngine.onCardDestroyed(cardGuid, ownerColor, cardName)
        if not cardGuid or not FS4.Config.isValidPlayerColor(ownerColor) then return end
        local ruleGuid = CardEngine.ruleGuid(cardGuid)
        if FS4.TreasuresExtra and FS4.TreasuresExtra.onItemDestroyed then FS4.TreasuresExtra.onItemDestroyed(cardGuid) end
        FS4.Combat.dropDeathItem(ownerColor, cardGuid)
        -- Sombra de Judas: ao ser destruida, X moedas e X loots (X = pontos nela)
        if ruleGuid == "c7a9e6" and FS4.CustomCards then
            local pts = FS4.CustomCards.getCounters(cardGuid)
            if pts > 0 then
                FS4.CustomCards.setCounters(cardGuid, 0)
                FS4.TableAPI.changeCoins(ownerColor, pts)
                FS4.TableAPI.drawLootToPlayer(ownerColor, pts)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Sombra de Judas: +" .. tostring(pts) .. "c e +" .. tostring(pts) .. " Loot!",
                    reason = "Motivo: Foi destruida com " .. tostring(pts) .. " ponto(s).",
                    color = ownerColor
                })
            end
        end
        local db = FS4.CardsDB and FS4.CardsDB[ruleGuid] or nil
        if db and type(db.efeitos) == "table" then
            for _, ef in ipairs(db.efeitos) do
                if ef.trigger == "onDestroyed" then
                    CardEngine.runEffectDef(withGuid(ef, cardGuid), ownerColor, cardName or db.nome or "Item")
                end
            end
        end
    end

    -- Causa dano NAO-COMBATE a um jogador, respeitando Calo e Escudo de Prevencao de Dano!
    function CardEngine.dealNonCombatDamageToPlayer(targetColor, amount, cardName)
        local killer = FS4.PlayerFights.takeKiller()
        amount = tonumber(amount) or 1
        if amount <= 0 then return false end
        local hasCallus, callusCard = CardEngine.hasBoardEffect(targetColor, "preventNonCombatDamage")
        if hasCallus then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = (callusCard and callusCard.name or "Calo") .. " preveniu " .. tostring(amount) .. " dano!",
                reason = "Motivo: Calo previne todo dano que nao seja de origem de combate em " ..
                         FS4.Config.getPlayerLabel(targetColor) .. " (fonte: " .. tostring(cardName or "efeito") .. ").",
                color = targetColor
            })
            return true
        end
        amount = CardEngine.consumeDamagePrevention(targetColor, amount, cardName)
        if amount <= 0 then return true end
        local vc = FS4.TableAPI.getPlayerCounter(targetColor, "Vida")
        if FS4.TableAPI.isValid(vc) then
            pcall(FS4.PlayerFights.withKiller, killer, function() vc.call("FS4_causarDanoJogador", { dano = amount }) end)
        end
        FS4.Treasures.onDamageDealt(killer, amount)
        CardEngine.onPlayerTookDamage(targetColor, amount)
        return true
    end

    -- Cartas que so valem na PRIMEIRA vez que o dono sofre dano em cada turno
    local FIRST_DAMAGE_ONLY = { ["a19804"] = true } -- O Habito

    -- Trigger ao jogador sofrer dano (ex: Moeda Cuspida: +1c; ou qualquer carta com trigger onTakeDamage)
    function CardEngine.onPlayerTookDamage(playerColor, amount)
        if not FS4.Config.isValidPlayerColor(playerColor) or (tonumber(amount) or 0) <= 0 then return end
        local d = FS4.State.data
        d.damageTakenThisTurn = d.damageTakenThisTurn or {}
        local hits = (tonumber(d.damageTakenThisTurn[playerColor]) or 0) + 1
        d.damageTakenThisTurn[playerColor] = hits
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onTakeDamage" and (hits == 1 or not FIRST_DAMAGE_ONLY[c.guid]) then
                        CardEngine.runEffectDef(withGuid(ef, c.realGuid), playerColor, c.name)
                    end
                end
            end
        end
    end

    -- Resolucao da rolagem de II. A Alta Sacerdotisa (dano igual ao numero rolado no alvo escolhido)
    function CardEngine.resolveHighPriestessRoll(ownerColor, finalVal, hpTarget, cardName)
        local dmg = math.max(1, tonumber(finalVal) or 1)
        local cName = tostring(cardName or "II. A Alta Sacerdotisa")
        if hpTarget.kind == "m" and hpTarget.slotId then
            FS4.Combat.hitMonster({ slotId = hpTarget.slotId, amount = dmg, color = ownerColor, source = cName .. " (" .. tostring(dmg) .. ")", name = hpTarget.name })
        elseif hpTarget.kind == "p" and hpTarget.color then
            FS4.PlayerFights.withKiller(FS4.PlayerFights.getCredit(ownerColor, cName), function() CardEngine.dealNonCombatDamageToPlayer(hpTarget.color, dmg, cName) end)
            FS4.Notifier.notify({
                category = "MORTE",
                title = cName .. " (" .. tostring(dmg) .. "): " .. FS4.Config.getPlayerLabel(hpTarget.color) .. " -" .. tostring(dmg) .. " Vida",
                reason = "Motivo: Dano igual ao numero rolado (" .. tostring(dmg) .. ") aplicado em " .. FS4.Config.getPlayerLabel(hpTarget.color) .. ".",
                color = hpTarget.color
            })
        end
    end

    -- Ficha de Poker: intercepta 1o ganho de moedas positivo do turno
    function CardEngine.interceptFirstCoinGain(playerColor, amount)
        if not FS4.Config.isValidPlayerColor(playerColor) or amount <= 0 then return false end
        FS4.State.data.coinGainCountThisTurn = FS4.State.data.coinGainCountThisTurn or {}
        if (tonumber(FS4.State.data.coinGainCountThisTurn[playerColor]) or 0) > 0 then
            return false
        end
        local hasChip, chipCard = CardEngine.hasBoardEffect(playerColor, "pokerChip")
        if not hasChip then
            FS4.State.data.coinGainCountThisTurn[playerColor] = 1
            return false
        end
        FS4.State.data.coinGainCountThisTurn[playerColor] = 1
        local d6 = math.random(1, 6)
        local cName = chipCard and chipCard.name or "Ficha de Poker"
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
        FS4.TableAPI.changeCoins(playerColor, gain, true, false, true)
        FS4.Notifier.notify({
            category = "TRIGGER",
            title = "Ficha de Poker (" .. tostring(finalVal) .. "): +" .. tostring(gain) .. "c",
            reason = "Motivo: Rolagem " .. tostring(finalVal) .. " transformou +" .. tostring(origAmount) .. "c em +" .. tostring(gain) .. "c para " .. FS4.Config.getPlayerLabel(playerColor) .. ".",
            color = playerColor
        })
    end

    -- Sacola do Almoco: intercepta a 1a destruicao e coloca 1 contador (+1 Vida) em vez de destruir
    function CardEngine.tryInterceptDestroy(cardGuid, ownerColor, cardName)
        if not cardGuid then return false end
        local db = FS4.CardsDB and FS4.CardsDB[CardEngine.ruleGuid(cardGuid)] or nil
        local hasShield = false
        if db and type(db.efeitos) == "table" then
            for _, ef in ipairs(db.efeitos) do
                if ef.kind == "lunchBagShield" then hasShield = true break end
            end
        end
        if not hasShield then return false end

        FS4.State.data.cardCounters = FS4.State.data.cardCounters or {}
        local cnt = tonumber(FS4.State.data.cardCounters[cardGuid]) or 0
        if cnt == 0 then
            FS4.CustomCards.setCounters(cardGuid, 1) -- a vida a mais vem do ponto (StarterItems.getCardLife)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = tostring(cardName or "Sacola do Almoco") .. ": +1 contador (+1 Vida)!",
                reason = "Motivo: Em vez de ser destruida, recebeu 1 contador e concede +1 de Vida para " .. FS4.Config.getPlayerLabel(ownerColor) .. ".",
                color = ownerColor
            })
            return true
        end
        return false
    end

    -- Resolve quantidade dinamica (amountExpr: X = mao, moedas, monstros, itens, almas)
    local function resolveAmount(effect, ownerColor)
        local expr = effect.amountExpr
        if not expr or expr == "" or expr == "fixed" then
            return tonumber(effect.amount) or 1
        end
        if expr == "damage" then
            return tonumber(effect.damage) or 0 -- o dano que disparou o efeito (10k_monster_effects.lua)
        elseif expr == "handCount" then
            return FS4.TableAPI.getHandCount(ownerColor)
        elseif expr == "monsterSlots" then
            return tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS
        elseif expr == "monsterSlotsPlusHand" then
            return (tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS) + FS4.TableAPI.getHandCount(ownerColor)
        elseif expr == "coins" then
            return FS4.TableAPI.getCoins(ownerColor)
        elseif expr == "itemCount" then
            local b = CardEngine.scanPlayerBoard(ownerColor)
            local cnt = 0
            for _, c in ipairs(b) do
                if c.slot >= 2 then cnt = cnt + 1 end
            end
            return cnt
        elseif expr == "soulCount" then
            return FS4.TableAPI.countPlayerSouls(ownerColor)
        end
        return tonumber(effect.amount) or 1
    end

    -- ------------------------------------------------------------------------
    -- EXECUTOR DE EFEITOS AUTOMATICOS (USADO POR TRIGGERS E LOOTS)
    -- ------------------------------------------------------------------------
    -- So itens que ativam (↷): personagem nao e item e passivo nao tem o que recarregar
    local function isRechargeableItem(guid)
        guid = CardEngine.ruleGuid(guid)
        if guid == "07e928" then return false end -- Bateria de Carro: so ela mesma se recarrega
        local db = FS4.CardsDB and FS4.CardsDB[guid] or nil
        if (type(PERSONAGENS) == "table" and PERSONAGENS[guid]) or (db and (db.tipo == "PERSONAGEM" or db.tipo == "MALDICAO")) then return false end
        return db == nil or FS4.CardButtons.isActivatable(guid)
    end
    CardEngine.isRechargeableItem = isRechargeableItem

    -- Quantidade do efeito (1 quando a carta nao diz)
    function CardEngine.amountOf(effect) return tonumber(effect.amount) or 1 end

    -- Aplica o efeito em ownerColor. Cada efeito e uma funcao em KINDS, no arquivo do assunto dele
    function CardEngine.executeEffect(effect, ownerColor, cardName)
        local run = type(effect) == "table" and KINDS[effect.kind]
        if not run then return false end
        if effect.amountExpr then
            local amount = resolveAmount(effect, ownerColor)
            effect = Common.copyOf(effect)
            effect.amount, effect.amountExpr = amount, nil
        end
        return run(effect, ownerColor, tostring(cardName or "Carta"))
    end

    KINDS.reminder = function(effect, color, cardName)
        say("TRIGGER", cardName .. " (efeito resolvido)", tostring(effect.desc or "Resolva o texto da carta na mesa.") .. " (" .. label(color) .. ")", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- MOTOR DINAMICO: MULTIPLOS EFEITOS, TABELA DE DADO (d6) E MULTIPLA ESCOLHA
    -- ------------------------------------------------------------------------
    local function getTargetColors(targetMode, ownerColor)
        if targetMode == "allPlayers" then
            local p = FS4.State.data.activePlayers or {}
            return (#p > 0) and p or { ownerColor }
        elseif targetMode == "otherPlayers" then
            local out = {}
            for _, c in ipairs(FS4.State.data.activePlayers or {}) do
                if c ~= ownerColor then table.insert(out, c) end
            end
            return out
        elseif targetMode == "leftPlayer" then
            return { FS4.Combat.playersAfter(ownerColor)[1] }
        elseif targetMode == "rightPlayer" then
            local others = FS4.Combat.playersAfter(ownerColor)
            return { others[#others] }
        elseif targetMode == "activePlayer" then
            return { FS4.State.data.activeColor or ownerColor }
        end
        return { ownerColor }
    end

    -- Um painel por vez: o proximo espera na fila em vez de apagar o que esta aberto
    local function enqueue(queueName, color, entry)
        local queues = FS4.State.data[queueName]
        queues[color] = queues[color] or {}
        table.insert(queues[color], entry)
    end

    local function dequeue(queueName, color)
        local queue = FS4.State.data[queueName][color]
        -- No Lua do TTS, table.remove(lista vazia, 1) da erro
        return queue and queue[1] and table.remove(queue, 1) or nil
    end

    local function openNextChoice(color)
        if FS4.State.data.pendingChoices[color] then return end
        local entry = dequeue("pendingChoiceQueue", color)
        if entry then CardEngine.openChoiceModal(color, entry.cardName, entry.choices) end
    end

    local function openNextTarget(color)
        if FS4.State.data.pendingTargets[color] then return end
        local entry = dequeue("pendingTargetQueue", color)
        if entry then CardEngine.openTargetPicker(color, entry.cardName, entry.effect, entry.targetMode) end
    end

    -- A janela tem 4 botoes: com mais opcoes, o ultimo leva a proxima pagina
    local function pageOf(cardName, choices, offset)
        if #choices <= 4 then return choices end
        offset = (offset or 0) < #choices and (offset or 0) or 0
        local page = {}
        for i = offset + 1, math.min(offset + 3, #choices) do table.insert(page, choices[i]) end
        table.insert(page, { label = "Ver mais (" .. tostring(#choices) .. " opcoes)...", kind = "choicePage", all = choices, offset = offset + 3 })
        return page
    end

    KINDS.choicePage = function(effect, color, cardName)
        return CardEngine.openChoiceModal(color, cardName, effect.all, effect.offset)
    end

    function CardEngine.openChoiceModal(playerColor, cardName, choices, offset)
        if not FS4.Config.isValidPlayerColor(playerColor) or type(choices) ~= "table" or #choices == 0 then
            return false
        end
        if FS4.State.data.pendingChoices[playerColor] then
            enqueue("pendingChoiceQueue", playerColor, { cardName = cardName, choices = choices })
            return true
        end
        FS4.State.data.pendingChoices[playerColor] = {
            cardName = cardName or "Carta",
            choices = pageOf(cardName, choices, offset)
        }
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
        return true
    end

    function CardEngine.pickChoice(playerColor, idx)
        local pc = FS4.State.data.pendingChoices and FS4.State.data.pendingChoices[playerColor]
        if not pc or not pc.choices or not pc.choices[idx] then return false end
        local chosen = pc.choices[idx]
        local cardName = pc.cardName or "Carta"
        FS4.State.data.pendingChoices[playerColor] = nil
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
        CardEngine.runEffectDef(chosen, playerColor, cardName)
        openNextChoice(playerColor)
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    function CardEngine.closeChoice(playerColor)
        local pc = FS4.State.data.pendingChoices[playerColor]
        for i, ch in ipairs(pc and pc.choices or {}) do
            -- Fechar no X equivale a esta opcao (ex: devolver ao topo a carta olhada)
            if ch.onClose then return CardEngine.pickChoice(playerColor, i) end
            if ch.mustChoose then
                FS4.Notifier.warnPlayer(playerColor, "Escolha obrigatoria", tostring(pc.cardName) .. ". Escolha uma opcao para continuar.")
                return
            end
        end
        FS4.State.data.pendingChoices[playerColor] = nil
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
        openNextChoice(playerColor)
    end

    -- Fecha as janelas deste jogador (abertas ou na fila) que deixaram de valer
    function CardEngine.dropWindows(color, isStale)
        local d = FS4.State.data
        for _, name in ipairs({ "pendingChoiceQueue", "pendingTargetQueue" }) do
            local queue = d[name][color] or {}
            for i = #queue, 1, -1 do if isStale(queue[i]) then table.remove(queue, i) end end
        end
        if d.pendingChoices[color] and isStale(d.pendingChoices[color]) then
            d.pendingChoices[color] = nil
            if FS4.HUD and FS4.HUD.refreshChoiceForColor then FS4.HUD.refreshChoiceForColor(color) end
            openNextChoice(color)
        end
        if d.pendingTargets[color] and isStale(d.pendingTargets[color]) then
            d.pendingTargets[color] = nil
            if FS4.HUD and FS4.HUD.refreshTargetForColor then FS4.HUD.refreshTargetForColor(color) end
            openNextTarget(color)
        end
    end

    function CardEngine.resolveRollTable(rollTable, finalVal, ownerColor, cardName)
        if type(rollTable) ~= "table" then return false end
        for _, row in ipairs(rollTable) do
            local mn = tonumber(row.min) or 1
            local mx = tonumber(row.max) or 6
            if finalVal >= mn and finalVal <= mx then
                return CardEngine.runEffectDef(row, ownerColor, tostring(cardName or "Dado") .. " (" .. tostring(finalVal) .. ")")
            end
        end
        return false
    end

    function CardEngine.openTargetPicker(playerColor, cardName, effect, targetMode)
        if not FS4.Config.isValidPlayerColor(playerColor) then return false end
        if FS4.State.data.pendingTargets[playerColor] then
            enqueue("pendingTargetQueue", playerColor, { cardName = cardName, effect = effect, targetMode = targetMode })
            return true
        end
        local allowMonsters = (targetMode == "chooseMonsterOrPlayer" or targetMode == "chooseMonster")
        local allowPlayers = (targetMode == "chooseMonsterOrPlayer" or targetMode == "choosePlayer" or targetMode == "chooseOtherPlayer")
        local excludeSelf = (targetMode == "chooseOtherPlayer")

        local monsters = {}
        if allowMonsters and FS4.Combat and FS4.Combat.classifyMonsterSlot then
            for i = 1, 5 do
                local k, info, mName = FS4.Combat.classifyMonsterSlot(i)
                if k == "MONSTRO" and info and not (effect and effect.excludeSlotId == i) then
                    table.insert(monsters, {
                        slotId = i,
                        name = tostring(mName or ("Monstro " .. tostring(i))) .. " (" .. tostring(info.vida or "?") .. " HP)",
                        rawName = tostring(mName or ("Monstro " .. tostring(i)))
                    })
                end
            end
        end

        local players = {}
        if allowPlayers then
            local pList = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.Config.COLORS
            for _, c in ipairs(pList) do
                local allowed = true
                if effect and effect.onlyColors then
                    allowed = false
                    for _, oc in ipairs(effect.onlyColors) do if oc == c then allowed = true end end
                end
                if allowed and FS4.Config.isValidPlayerColor(c) and (not excludeSelf or c ~= playerColor) then
                    local selfTag = (c == playerColor) and " (Voce)" or ""
                    table.insert(players, {
                        color = c,
                        name = FS4.Config.getPlayerLabel(c) .. selfTag .. " (" .. tostring(FS4.TableAPI.getLife(c)) .. " HP)"
                    })
                end
            end
        end

        FS4.State.data.pendingTargets = FS4.State.data.pendingTargets or {}
        FS4.State.data.pendingTargets[playerColor] = {
            cardName = cardName or "Carta",
            effect = effect,
            monsters = monsters,
            players = players
        }
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(playerColor)
        end
        return true
    end

    -- Folha Mordida: no 1o loot de outro jogador que mirar o dono em cada turno, ele pode cancelar
    local function offerBittenLeaf(casterColor, targetColor, eff, cardName)
        if casterColor == targetColor or not CardEngine.hasBoardGuid(targetColor, BITTEN_LEAF) then return false end
        local isLoot = false
        for _, e in pairs(FS4.CardsDB or {}) do
            if e.tipo == "LOOT" and e.subtipo ~= "TRINKET" and e.nome == cardName then isLoot = true break end
        end
        if not isLoot then return false end
        local d = FS4.State.data
        d.bittenLeafUsed = d.bittenLeafUsed or {}
        if d.bittenLeafUsed[targetColor] then return false end
        d.bittenLeafUsed[targetColor] = true
        return CardEngine.openChoiceModal(targetColor, "Folha Mordida — " .. cardName .. " mirou voce", {
            { label = "Cancelar " .. cardName, kind = "bittenLeafCancel", lootName = cardName },
            { label = "Deixar acontecer", kind = "bittenLeafAllow", lootName = cardName, casterColor = casterColor, leafEffect = eff, onClose = true }
        })
    end

    KINDS.bittenLeafCancel = function(effect, color)
        say("TRIGGER", "Folha Mordida: " .. label(color) .. " cancelou " .. tostring(effect.lootName) .. "!", "1a vez no turno em que o loot de outro jogador escolheu " .. label(color) .. " como alvo.", color)
        return true
    end
    KINDS.bittenLeafAllow = function(effect, color) return CardEngine.applyEffectToPlayer(effect.casterColor, color, effect.leafEffect or {}, effect.lootName) end

    function CardEngine.applyEffectToPlayer(ownerColor, targetColor, eff, cardName)
        if eff.kind == "highPriestessRoll" then
            local d6 = math.random(1, 6)
            FS4.Stack.push({
                type = "ROLAGEM",
                ownerColor = ownerColor,
                title = cardName .. " -> " .. FS4.Config.getColorName(targetColor),
                details = "Motivo: Rolagem de " .. cardName .. " para causar dano igual ao dado em " .. FS4.Config.getPlayerLabel(targetColor) .. ".",
                rollBase = d6,
                rollMod = 0,
                rollSource = "HIGH_PRIESTESS",
                hpTarget = { kind = "p", color = targetColor, name = FS4.Config.getPlayerLabel(targetColor) },
                cardName = cardName
            })
            return true
        end
        local effCopy = {}
        for k, v in pairs(eff) do effCopy[k] = v end
        effCopy.target = "self"
        effCopy.casterColor = ownerColor
        return FS4.PlayerFights.withKiller(FS4.PlayerFights.getCredit(ownerColor, cardName, eff.kind), function()
            return CardEngine.executeEffect(effCopy, targetColor, cardName)
        end)
    end


    local function applyTarget(ownerColor, targetType, idx)
        local pt = FS4.State.data.pendingTargets and FS4.State.data.pendingTargets[ownerColor]
        if not pt then return false end
        local cardName = pt.cardName or "Carta"
        local eff = pt.effect or {}
        local amount = tonumber(eff.amount) or 1

        FS4.State.data.pendingTargets[ownerColor] = nil
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(ownerColor)
        end

        if targetType == "m" then
            local m = pt.monsters and pt.monsters[idx]
            if not m then return false end
            if eff.kind == "highPriestessRoll" then
                local d6 = math.random(1, 6)
                FS4.Stack.push({
                    type = "ROLAGEM",
                    ownerColor = ownerColor,
                    title = cardName .. " -> " .. m.rawName,
                    details = "Motivo: Rolagem de " .. cardName .. " para causar dano igual ao dado em " .. m.rawName .. ".",
                    rollBase = d6,
                    rollMod = 0,
                    rollSource = "HIGH_PRIESTESS",
                    hpTarget = { kind = "m", slotId = m.slotId, name = m.rawName },
                    cardName = cardName
                })
                return true
            end
            if eff.kind == "tempMonsterRollMod" then
                local _, info = FS4.Combat.classifyMonsterSlot(m.slotId)
                if not info or not info.guid then return false end
                return CardEngine.executeEffect({ kind = eff.kind, amount = eff.amount, monsterGuid = info.guid, monsterName = m.rawName }, ownerColor, cardName)
            end
            if CardEngine.ON_MONSTER[eff.kind] then
                local _, info = FS4.Combat.classifyMonsterSlot(m.slotId)
                return info ~= nil and info.guid ~= nil and CardEngine.ON_MONSTER[eff.kind]({ guid = info.guid }, ownerColor, cardName, eff)
            end
            local handled = FS4.StarterItems.applyToMonster(eff, m, ownerColor, cardName)
            if handled ~= nil then return handled end
            local dmg = (eff.kind == "killMonster") and 99 or resolveAmount(eff, ownerColor)
            return FS4.Combat.hitMonster({ slotId = m.slotId, amount = dmg, color = ownerColor, source = cardName, name = m.rawName }) ~= nil
        elseif targetType == "p" then
            local p = pt.players and pt.players[idx]
            if not p then return false end
            if offerBittenLeaf(ownerColor, p.color, eff, cardName) then return true end
            return CardEngine.applyEffectToPlayer(ownerColor, p.color, eff, cardName)
        end
        return false
    end

    function CardEngine.applyPickedTarget(ownerColor, targetType, idx)
        local pt = FS4.State.data.pendingTargets[ownerColor]
        local result = applyTarget(ownerColor, targetType, idx)
        if pt then FS4.StarterItems.askSecondTarget(pt, targetType, idx, ownerColor) end
        openNextTarget(ownerColor)
        -- O efeito roda fora da Pilha: atualiza a tela (espadinha, contadores) aqui
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return result
    end

    function CardEngine.closeTargetPicker(ownerColor)
        local open = FS4.State.data.pendingTargets and FS4.State.data.pendingTargets[ownerColor]
        if open and open.effect and open.effect.mustChoose then
            FS4.Notifier.warnPlayer(ownerColor, "Escolha obrigatoria", tostring(open.cardName) .. " Escolha um jogador para continuar.")
            return
        end
        if FS4.State.data.pendingTargets then
            FS4.State.data.pendingTargets[ownerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(ownerColor)
        end
        openNextTarget(ownerColor)
    end

    function CardEngine.runEffectDef(ef, ownerColor, cardName)
        if type(ef) ~= "table" then return false end
        local mode = ef.mode or (ef.rollTable and "rollTable") or (ef.choices and "choice") or "simple"

        if mode == "rollTable" and type(ef.rollTable) == "table" then
            local d6 = math.random(1, 6)
            local rtCopy = ef.rollTable
            if ef.sourceCardGuid or ef.cardGuid then
                rtCopy = {}
                for i, r in ipairs(ef.rollTable) do
                    local rc = {}
                    for k, v in pairs(r) do rc[k] = v end
                    rc.sourceCardGuid, rc.cardGuid = ef.sourceCardGuid, rc.cardGuid or ef.cardGuid
                    rtCopy[i] = rc
                end
            end
            FS4.Stack.push({
                type = "ROLAGEM",
                ownerColor = ownerColor,
                title = tostring(cardName) .. " (d6)",
                details = "Motivo: Tabela de dado automatica de " .. tostring(cardName) .. " (d6 = " .. tostring(d6) .. ").",
                rollBase = d6,
                rollMod = 0,
                rollSource = "CARD_ROLL",
                rollTable = rtCopy,
                cardName = cardName
            })
            return true
        elseif mode == "choice" and type(ef.choices) == "table" then
            local choices = {}
            for i, ch in ipairs(ef.choices) do
                choices[i] = withGuid(ch, ch.cardGuid or ef.cardGuid)
            end
            return CardEngine.openChoiceModal(ownerColor, cardName, choices)
        else
            if ef.target == "chooseMonsterOrPlayer" or ef.target == "chooseMonster" or ef.target == "choosePlayer" or ef.target == "chooseOtherPlayer" then
                return CardEngine.openTargetPicker(ownerColor, cardName, ef, ef.target)
            end
            local targets = getTargetColors(ef.target, ownerColor)
            local any = false
            for _, tColor in ipairs(targets) do
                local credit = tColor ~= ownerColor and FS4.PlayerFights.getCredit(ownerColor, cardName, ef.kind) or nil
                if FS4.PlayerFights.withKiller(credit, function() return CardEngine.executeEffect(ef, tColor, cardName) end) then
                    any = true
                end
            end
            return any
        end
    end

    -- ------------------------------------------------------------------------
    -- ATIVACAO AUTOMATICA DO PERSONAGEM (ao virar 90 graus ou clicar Ativar Pers.)
    -- ------------------------------------------------------------------------
    local recentActivations = {}

    function CardEngine.activateCharacter(playerColor, charObj)
        if not FS4.Config.isValidPlayerColor(playerColor) then return false end
        local now = Time.time or 0
        if recentActivations[playerColor] and (now - recentActivations[playerColor]) < 1.2 then
            return false
        end
        recentActivations[playerColor] = now

        -- Localiza a carta do Personagem do jogador se nao foi passada
        if not FS4.TableAPI.isValid(charObj) and type(PONTOS) == "table" and PONTOS[playerColor] then
            local p1 = PONTOS[playerColor][1]
            if p1 then
                charObj = FS4.TableAPI.getTopCardAt({ x = p1[1], y = p1[2], z = p1[3] }, 1.4)
            end
        end

        local charGuid = FS4.TableAPI.isValid(charObj) and charObj.getGUID() or nil
        local charName = FS4.TableAPI.isValid(charObj) and FS4.TableAPI.getCardDisplayName(charObj, "Personagem") or "Personagem"
        local dbEntry = charGuid and FS4.CardsDB and FS4.CardsDB[charGuid] or nil

        -- Se o personagem tem efeitos 'onActivate' cadastrados no Revisor HTML, executa TODOS!
        local ranCustom = false
        if dbEntry and type(dbEntry.efeitos) == "table" then
            for _, ef in ipairs(dbEntry.efeitos) do
                if ef.trigger == "onActivate" then
                    CardEngine.runEffectDef(ef, playerColor, charName)
                    ranCustom = true
                end
            end
        end

        -- Padrao oficial da maioria dos personagens de Four Souls: +1 jogada de Loot no turno!
        if not ranCustom then
            FS4.Stack.grantLootPlay(playerColor, 1)
            FS4.Notifier.notify({
                category = "LOOT",
                title = FS4.Config.getPlayerLabel(playerColor) .. " ativou " .. charName .. " (+1 Loot)",
                reason = "Motivo: Habilidade de ativacao do personagem concedeu +1 jogada de Loot adicional neste turno.",
                color = playerColor
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end

        return true
    end

    -- Verifica cartas com trigger onRollNumber quando qualquer dado resolve na Pilha
    function CardEngine.onAnyRollResolved(rollerColor, finalVal)
        local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
        for _, pColor in ipairs(players) do
            local cards = CardEngine.scanPlayerBoard(pColor)
            for _, c in ipairs(cards) do
                if c.customEffects then
                    for _, ef in ipairs(c.customEffects) do
                        if ef.trigger == "onRollNumber" and tonumber(ef.rollNumber) == tonumber(finalVal) then
                            local own = withGuid(ef, c.realGuid)
                            own.rollerColor = rollerColor
                            CardEngine.runEffectDef(own, pColor, c.name)
                        end
                    end
                end
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- GANCHOS AUTOMATIZADOS DE TURNO, LOJA, COMBATE, MORTE E LOOTS
    -- ------------------------------------------------------------------------

    function CardEngine.triggerBoardHook(hookName, playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local fired = 0
        local hookLabel = (hookName == "onTurnStart") and "Inicio do Turno" or "Fim do Turno"

        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == hookName then
                        fired = fired + 1
                        if ef.kind == "rechargeSelf" or ef.kind == "lookDeck" or ef.kind == "keeperSack" or FS4.StarterItems.isImmediate(ef.kind) then
                            -- Recarga e olhar cartas nao precisam de resposta: aplica direto, sem Pilha.
                            -- O dano da Sacola do Keeper tem de vir antes da cura do fim do turno
                            CardEngine.executeEffect(withGuid(ef, c.realGuid), playerColor, c.name)
                        elseif ef.mode == "rollTable" or ef.mode == "choice" then
                            CardEngine.runEffectDef(withGuid(ef, c.realGuid), playerColor, c.name)
                        else
                            FS4.Stack.push({
                                type = "TRIGGER",
                                ownerColor = playerColor,
                                title = c.name .. " (" .. hookLabel .. ")",
                                details = "Motivo: " .. tostring(ef.desc or ("Trigger de " .. hookLabel)),
                                cardGuid = c.realGuid,
                                effect = { kind = ef.kind, amount = ef.amount or 1, amountExpr = ef.amountExpr, desc = ef.desc, targetColor = playerColor, cardGuid = c.realGuid,
                                           pick = tostring(ef.target):find("^choose") and ef.target or nil }
                            })
                        end
                    end
                end
            end
        end
        return fired
    end

    -- Soma os passivos de um tipo na mesa do jogador. Devolve o total e de onde veio, para o aviso
    local function sumPassives(color, kind, unit)
        local total, sources = 0, {}
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do
            for _, ef in ipairs(c.customEffects or {}) do
                local n = ef.trigger == "passive" and ef.kind == kind and tonumber(ef.amount) or 0
                if n ~= 0 then
                    total = total + n
                    table.insert(sources, c.name .. " (" .. unit:format(n) .. ")")
                end
            end
        end
        return total, sources
    end

    function CardEngine.getShopDiscount(color) return sumPassives(color, "shopDiscount", "-%dc") end
    function CardEngine.getCombatRollBonus(color) return sumPassives(color, "combatRollBonus", "+%d") end
    function CardEngine.getFirstRollOfTurnBonus(color) return sumPassives(color, "firstRollOfTurnBonus", "+%d") end
    function CardEngine.getFirstAttackDamageBonus(color) return sumPassives(color, "firstAttackDamageBonus", "+%d") end

    function CardEngine.onMonsterKilled(playerColor, monsterName)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onMonsterKilled" then
                        CardEngine.runEffectDef(withGuid(ef, c.realGuid), playerColor, c.name)
                    end
                end
            end
        end
    end

    -- Triggers ao errar rolagem de ataque (Olho Rosa em 1, Tenia em qualquer erro)
    function CardEngine.onMissedAttackRoll(attackerColor, finalVal, combatData, tookCombatDamage)
        local cards = CardEngine.scanPlayerBoard(attackerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.kind == "pinkEye" and finalVal == 1 and tookCombatDamage and combatData then
                        if combatData.slotId then
                            FS4.Combat.hitMonster({ slotId = combatData.slotId, amount = 1, color = attackerColor, source = c.name, name = combatData.monsterName, inFight = true })
                        elseif combatData.targetColor then
                            CardEngine.applyEffectToPlayer(attackerColor, combatData.targetColor, { kind = "dealDamage", amount = 1 }, c.name)
                        end
                    elseif ef.kind == "tapeworm" then
                        FS4.Loots.tapeworm(attackerColor, c.name, tonumber(ef.amount) or 1)
                    elseif ef.trigger == "onMissedAttackRoll" then
                        CardEngine.runEffectDef(withGuid(ef, c.realGuid), attackerColor, c.name)
                    elseif ef.trigger == "onMissedAttackRoll1" and finalVal == 1 and tookCombatDamage then
                        CardEngine.runEffectDef(withGuid(ef, c.realGuid), attackerColor, c.name)
                    end
                end
            end
        end
    end

    -- Trigger ao ativar um item na mesa (ex: Controle Quebrado ou qualquer carta com trigger onItemActivated)
    function CardEngine.onItemActivated(playerColor, itemObj)
        local board = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(board) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onItemActivated" then
                        CardEngine.runEffectDef(withGuid(ef, c.realGuid), playerColor, c.name)
                    end
                end
            end
        end
        local hasRemote, remoteCard = CardEngine.hasBoardEffect(playerColor, "brokenRemote")
        if hasRemote then KINDS.discardMonsterOrRoom({ optional = true }, playerColor, remoteCard.name) end
    end

    function CardEngine.onPlayerDeath(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onPlayerDeath" then
                        CardEngine.runEffectDef(withGuid(ef, c.realGuid), playerColor, c.name)
                    end
                end
            end
        end

        -- Triggers de OUTROS jogadores quando alguem morre (ex: Mao Esquerda: recarregar 1 item!)
        local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
        for _, otherColor in ipairs(players) do
            if otherColor ~= playerColor then
                local otherCards = CardEngine.scanPlayerBoard(otherColor)
                for _, c in ipairs(otherCards) do
                    if c.customEffects then
                        for _, ef in ipairs(c.customEffects) do
                            if ef.trigger == "onOtherPlayerDeath" then
                                CardEngine.runEffectDef(withGuid(ef, c.realGuid), otherColor, c.name)
                            end
                        end
                    end
                end
            end
        end
    end

    function CardEngine.resolveLootOnStack(stackItem)
        if not stackItem or stackItem.type ~= "LOOT" then return false end
        local name = stackItem.title or ""
        local ruleCard = stackItem.cardGuid or stackItem.copyOf
        local dbEntry = ruleCard and FS4.CardsDB[ruleCard] or nil
        if dbEntry then
            name = dbEntry.nome or name
            if type(dbEntry.efeitos) == "table" then
                local ran = false
                for _, ef in ipairs(CardEngine.markedEffects(ruleCard, dbEntry.efeitos)) do
                    if ef.trigger == "onResolve" then
                        local efCopy = {}
                        for k, v in pairs(ef) do efCopy[k] = v end
                        efCopy.sourceCardGuid = stackItem.cardGuid
                        if ef.kind == "theSunExtraTurn" or ef.kind == "lostSoul" then
                            stackItem.keepCardAfterResolve = true
                        end
                        if CardEngine.runEffectDef(efCopy, stackItem.ownerColor, name) then
                            ran = true
                        end
                    end
                end
                if ran then return true end
            end
        end
        return false
    end

    -- Relatorio via chat (!mesa) mostrando todas as cartas e passivos detectados na mesa do jogador
    function CardEngine.printBoardSummary(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local label = FS4.Config.getPlayerLabel(playerColor)
        printToAll("=== Cartas na mesa de " .. label .. " (" .. tostring(#cards) .. ") ===", { 0.96, 0.77, 0.26 })
        if #cards == 0 then
            printToAll("  Nenhuma carta detectada nos slots 1..14.", { 0.8, 0.8, 0.8 })
            return
        end
        for _, c in ipairs(cards) do
            printToAll("  Slot " .. tostring(c.slot) .. ": " .. c.name, { 0.92, 0.90, 0.86 })
        end
    end

    FS4.CardEngine = CardEngine
end
