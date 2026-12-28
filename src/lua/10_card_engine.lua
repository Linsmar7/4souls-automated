-- ============================================================================
-- 10_card_engine.lua — Motor das cartas: ve o que ha na mesa de cada jogador, abre as janelas de escolha e de alvo e
-- roda os efeitos do cadastro (cards_db.json). Cada efeito e uma funcao em CardEngine.KINDS, no arquivo do assunto dele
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
    CardEngine.ON_MONSTER = {} -- [kind] = funcao(monstro { guid, name }, quem escolheu, carta, efeito): o que o efeito faz quando o alvo escolhido e um monstro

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

    -- Consome escudo de prevencao de dano (ex: V. O Hierofante, Coracao da Alma)

    -- Dispara efeitos quando uma carta/item e destruido (ex: Osso da Sorte -> +1 Tesouro)

    -- Causa dano NAO-COMBATE a um jogador, respeitando Calo e Escudo de Prevencao de Dano!

    -- Cartas que so valem na PRIMEIRA vez que o dono sofre dano em cada turno

    -- Trigger ao jogador sofrer dano (ex: Moeda Cuspida: +1c; ou qualquer carta com trigger onTakeDamage)

    -- Resolucao da rolagem de II. A Alta Sacerdotisa (dano igual ao numero rolado no alvo escolhido)

    -- Ficha de Poker: intercepta 1o ganho de moedas positivo do turno

    -- Sacola do Almoco: intercepta a 1a destruicao e coloca 1 contador (+1 Vida) em vez de destruir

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
    KINDS.nothing = function() return true end
    -- Varios efeitos em ordem
    KINDS.sequence = function(effect, color, cardName)
        for _, ef in ipairs(effect.effects or {}) do CardEngine.runEffectDef(ef, color, cardName) end
        return true
    end
    -- Quem usou a carta rola, e a linha da tabela (effect.table) vale para o jogador escolhido
    KINDS.rollAgainstTarget = function(effect, victim, cardName)
        local rows = {}
        for i, row in ipairs(effect.table or {}) do
            rows[i] = { min = row.min, max = row.max, kind = "applyToTarget", victimColor = victim, effect = row }
        end
        return CardEngine.runEffectDef({ mode = "rollTable", rollTable = rows }, effect.casterColor or victim, cardName .. " contra " .. Common.colorName(victim))
    end
    KINDS.applyToTarget = function(effect, color, cardName) return CardEngine.applyEffectToPlayer(color, effect.victimColor, effect.effect, cardName) end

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
            if CardEngine.ON_MONSTER[eff.kind] then
                local _, info = FS4.Combat.classifyMonsterSlot(m.slotId)
                return info ~= nil and info.guid ~= nil and CardEngine.ON_MONSTER[eff.kind]({ guid = info.guid, name = m.rawName }, ownerColor, cardName, eff)
            end
            local dmg = (eff.kind == "killMonster") and 99 or resolveAmount(eff, ownerColor)
            return FS4.Combat.hitMonster({ slotId = m.slotId, amount = dmg, color = ownerColor, source = cardName, name = m.rawName }) ~= nil
        elseif targetType == "p" then
            local p = pt.players and pt.players[idx]
            if not p then return false end
            if FS4.CancelEffects.offerBittenLeaf(ownerColor, p.color, eff, cardName) then return true end
            return CardEngine.applyEffectToPlayer(ownerColor, p.color, eff, cardName)
        end
        return false
    end

    -- "Ate dois alvos" (effect.upTo): depois do primeiro, pergunta o segundo, que tem de ser outro
    local function askSecondTarget(picked, targetType, idx, color)
        local eff = picked.effect
        if not eff or (tonumber(eff.upTo) or 1) < 2 then return end
        local chosen = targetType == "m" and picked.monsters[idx] or picked.players[idx]
        if not chosen then return end
        local more = { kind = eff.kind, amount = eff.amount, desc = eff.desc }
        if targetType == "m" then more.excludeSlotId = chosen.slotId
        else
            more.onlyColors = {}
            for _, c in ipairs(Common.everyone(color)) do if c ~= chosen.color then table.insert(more.onlyColors, c) end end
        end
        CardEngine.openTargetPicker(color, tostring(picked.cardName) .. " (outro alvo, ou X)", more, "chooseMonsterOrPlayer")
    end

    function CardEngine.applyPickedTarget(ownerColor, targetType, idx)
        local pt = FS4.State.data.pendingTargets[ownerColor]
        local result = applyTarget(ownerColor, targetType, idx)
        if pt then askSecondTarget(pt, targetType, idx, ownerColor) end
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

    -- Efeitos que nao precisam de resposta: valem na hora, sem Pilha.
    -- O dano da Sacola do Keeper tem de vir antes da cura do fim do turno
    local IMMEDIATE = { rechargeSelf = true, lookDeck = true, keeperSack = true, rechargeCharacter = true, lootThenDiscard = true, addPoint = true, hyperEnd = true, millDeck = true }

    function CardEngine.triggerBoardHook(hookName, playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local fired = 0
        local hookLabel = (hookName == "onTurnStart") and "Inicio do Turno" or "Fim do Turno"

        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == hookName then
                        fired = fired + 1
                        if IMMEDIATE[ef.kind] then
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

    -- Um monstro morreu, pelas maos de quem for: reage a mesa de todos, na ordem do turno
    function CardEngine.onAnyMonsterDeath()
        for _, c in ipairs(Common.everyone()) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do
                for _, ef in ipairs(e.customEffects or {}) do
                    if ef.trigger == "onAnyMonsterDeath" then CardEngine.runEffectDef(withGuid(ef, e.realGuid), c, e.name) end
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
                        FS4.CombatPassives.tapeworm(attackerColor, c.name, tonumber(ef.amount) or 1)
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
