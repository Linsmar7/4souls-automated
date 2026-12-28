-- ============================================================================
-- 08_stack.lua — Motor da Pilha (Stack LIFO) do Four Souls
-- Suporta: Loots jogados, Rolagens de dado (+1/-1/Rerolar), Itens/Efeitos,
-- Triggers de turno, Cancelamento (Feijao Manteiga!) e Desfazer (volta pra mao).
-- ============================================================================

FS4 = FS4 or {}

do
    local Stack = {}
    local recentDrops = {}
    local resolvingAll = false
    local autoResolveToken = 0
    local autoResolveActive = false
    local autoResolveRemaining = 0

    function Stack.isAutoResolving()
        return autoResolveActive == true
    end

    function Stack.getAutoResolveRemaining()
        return autoResolveRemaining
    end

    function Stack.cancelAutoResolve(silent, clickedByColor)
        if not autoResolveActive then return end
        autoResolveToken = autoResolveToken + 1
        autoResolveActive = false
        autoResolveRemaining = 0
        if not silent then
            local who = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"
            FS4.Notifier.notify({
                category = "PILHA",
                title = "Pilha pausada para respostas (" .. who .. ")",
                reason = "Motivo: Auto-resolucao da rolagem pausada para permitir cartas/modificadores.",
                color = clickedByColor
            })
        end
        if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
    end

    local function scheduleCombatAutoResolve(expectedItemId, ownerColor)
        local delay = tonumber(FS4.State.data.combatRollAutoSec) or 0
        if delay <= 0 then return end

        autoResolveToken = autoResolveToken + 1
        local myToken = autoResolveToken
        autoResolveActive = true
        autoResolveRemaining = math.ceil(delay)

        if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end

        -- Atualiza contagem regressiva de 1 em 1 segundo
        local ticks = math.floor(delay)
        for sec = 1, ticks do
            local left = math.max(1, math.ceil(delay - sec))
            Wait.time(function()
                if autoResolveToken ~= myToken or not autoResolveActive then return end
                autoResolveRemaining = left
                if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
            end, sec)
        end

        Wait.time(function()
            if autoResolveToken ~= myToken or not autoResolveActive then return end
            autoResolveActive = false
            autoResolveRemaining = 0
            local top = Stack.peek()
            if top and top.id == expectedItemId and Stack.count() == 1 then
                Stack.resolveTop(ownerColor)
            else
                if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
            end
        end, delay)
    end

    local function clampRoll(v)
        v = math.floor(tonumber(v) or 1)
        return math.min(6, math.max(1, v))
    end

    function Stack.getItems()
        return FS4.State.data.stack or {}
    end

    function Stack.count()
        return #(Stack.getItems())
    end

    function Stack.peek()
        local items = Stack.getItems()
        if #items == 0 then return nil end
        return items[#items]
    end

    function Stack.formatRollValue(item)
        local base = tonumber(item.rollBase) or 1
        local mod = tonumber(item.rollMod) or 0
        if item.dice then -- Assombracao Amaldicoada, Aranha Mutante: falta escolher qual vale
            return table.concat(item.dice, " ou ") .. (mod ~= 0 and (" (" .. (mod > 0 and "+" or "") .. tostring(mod) .. ")") or "")
        end
        local finalVal = clampRoll(base + mod)
        if mod == 0 then
            return tostring(finalVal)
        end
        local sinal = mod > 0 and ("+" .. tostring(mod)) or tostring(mod)
        local extra = (base + mod ~= finalVal) and ", lim 1-6" or ""
        return tostring(finalVal) .. " (" .. tostring(base) .. " " .. sinal .. extra .. ")"
    end

    function Stack.formatItemLabel(item)
        if not item then return "" end
        local who = FS4.Config.getPlayerLabel(item.ownerColor)
        if item.type == "ROLAGEM" then
            if item.rollSource == "COMBATE" then
                return who .. ": " .. tostring(item.title or "Ataque") .. " = " .. Stack.formatRollValue(item)
            end
            local origem = (item.rollSource == "MONSTRO") and "Dado Monstro" or "Dado"
            return who .. ": " .. origem .. " = " .. Stack.formatRollValue(item)
        end
        return who .. ": " .. tostring(item.title or "Acao")
    end

    local function autoCloseIfEmpty()
        if Stack.count() == 0 then
            Wait.time(function()
                if Stack.count() == 0 and next(FS4.State.data.stackOpenByColor) then
                    FS4.State.data.stackOpenByColor = {}
                    if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
                end
            end, 0.35)
        end
    end

    -- Conta uma rolagem deste jogador e devolve o bonus dela: Cancer (so a 1a do turno) e Imperatriz
    function Stack.takeRollBonus(roller)
        local d, bonus, notes = FS4.State.data, 0, ""
        local before = tonumber(d.rollsByColorThisTurn[roller]) or 0
        d.rollsByColorThisTurn[roller] = before + 1
        if before == 0 then
            local first, sources = FS4.CardEngine.getFirstRollOfTurnBonus(roller)
            if first ~= 0 then bonus, notes = first, " [1a rolagem do turno: " .. table.concat(sources, ", ") .. "]" end
        end
        local all = tonumber(d.tempAllRollsBonusByColor[roller]) or 0
        if all ~= 0 then bonus, notes = bonus + all, notes .. " [Imperatriz/Bonus dados: +" .. tostring(all) .. "]" end
        return bonus, notes
    end

    -- ------------------------------------------------------------------------
    -- EMPILHAR NOVO ITEM NO TOPO (LIFO)
    -- ------------------------------------------------------------------------
    function Stack.push(entry)
        if type(entry) ~= "table" then return nil end

        -- Qualquer novo item entrando na Pilha pausa automaticamente qualquer auto-resolucao em andamento!
        if autoResolveActive then
            Stack.cancelAutoResolve(true)
        end

        local d = FS4.State.data
        d.stackSeq = (tonumber(d.stackSeq) or 0) + 1
        local rollModInit = tonumber(entry.rollMod) or 0
        local extraDetails = entry.details or ""

        if entry.type == "ROLAGEM" then
            local bonus, notes = Stack.takeRollBonus(entry.ownerColor or d.activeColor or "Blue")
            rollModInit, extraDetails = rollModInit + bonus, extraDetails .. notes
        end

        local item = {
            id = d.stackSeq,
            type = entry.type or "EFEITO",
            ownerColor = entry.ownerColor or d.activeColor or "Blue",
            title = entry.title or "Efeito",
            details = extraDetails,
            cardGuid = entry.cardGuid,
            copyOf = entry.copyOf, -- copia de um loot: nao ha carta para descartar (Carta em Branco)
            rollBase = entry.rollBase,
            rollMod = rollModInit,
            rollSource = entry.rollSource,
            rollerGuid = entry.rollerGuid,
            combatSlotId = entry.combatSlotId,
            eventKind = entry.eventKind,
            eventSlotId = entry.eventSlotId,
            rollTable = entry.rollTable,
            pokerChipAmount = entry.pokerChipAmount,
            hpTarget = entry.hpTarget,
            cardName = entry.cardName,
            effect = entry.effect,
            monsterRoll = entry.monsterRoll,
            fightRoll = entry.fightRoll, -- "join" = rola para entrar na luta; "helper" = ataque de quem entrou; "declare" = efeito da declaracao
            rollEffect = entry.rollEffect, -- efeito que recebe o resultado em .roll (Stack.rollThen)
            deductedLootPlay = entry.deductedLootPlay == true
        }
        FS4.GroupFights.splitDice(item)

        table.insert(d.stack, item)
        d.stackOpenByColor[item.ownerColor] = true -- abre so para quem agiu; os demais usam o botao Pilha

        local pos = #d.stack
        local summary = Stack.formatItemLabel(item)
        FS4.Notifier.notify({
            category = "PILHA",
            title = "Pilha #" .. tostring(pos) .. " • " .. summary,
            reason = (item.details ~= "" and item.details) or
                     ("Motivo: Adicionado ao topo da Pilha (LIFO — resolve primeiro)."),
            color = item.ownerColor
        })

        Stack.startAutoResolve(item)

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        if item.type == "LOOT" and item.cardGuid then FS4.Treasures.onLootPlayed(item) end
        return item
    end

    -- Se for uma rolagem de combate sozinha na Pilha e Auto-Combate estiver ligado, inicia countdown pausavel
    function Stack.startAutoResolve(item)
        if item.dice or item.classicKey or item.adjustKey or item.react or Stack.count() ~= 1 or Stack.peek() ~= item or (tonumber(FS4.State.data.combatRollAutoSec) or 0) <= 0 then return end
        local isCombatRoll = item.type == "ROLAGEM" and (
            item.rollSource == "COMBATE"
            or item.combatSlotId ~= nil
            or (FS4.Combat and FS4.Combat.isActive() and item.rollSource == "JOGADOR" and item.ownerColor == FS4.Combat.getCurrent().attackerColor)
        )
        if isCombatRoll then scheduleCombatAutoResolve(item.id, item.ownerColor) end
    end

    -- Tudo que reage a um resultado de dado, seja a rolagem da Pilha ou feita na hora por uma carta
    function Stack.fireRollHooks(roller, value, name, isAttack)
        local guard = FS4.Notifier.guard
        guard(name, FS4.Rooms.onRollResolved, roller, value)
        guard(name, FS4.CardEngine.onAnyRollResolved, roller, value)
        guard(name, FS4.TreasuresExtra.onAnyRollResolved, roller, value, isAttack)
        guard(name, FS4.MonstersExtra.onAnyRollResolved, roller, value)
        guard(name, FS4.Treasures.onRollResolved, roller, tonumber(value))
        if tonumber(value) == 6 then guard(name, FS4.Rooms.recordSocialGoal, "sixes", 1) end
    end

    -- Carta que rola um dado e aplica na hora: executa effect com o resultado em effect.roll.
    -- Se alguem tem o que decidir (Assombracao, Aranha Mutante, P.h.d.), a rolagem espera na Pilha.
    -- roller = quem rola; color = quem recebe o efeito
    function Stack.rollThen(roller, color, cardName, effect, fightRoll)
        local own = {}
        for k, v in pairs(effect) do own[k] = v end
        if not FS4.GroupFights.needsRollChoice(roller) then
            own.roll = FS4.Treasures.instantValue(clampRoll(math.random(1, 6) + (Stack.takeRollBonus(roller))))
            local res = FS4.CardEngine.executeEffect(own, color, cardName)
            Stack.fireRollHooks(roller, own.roll, tostring(cardName))
            return res
        end
        own.forColor = color
        Stack.push({
            type = "ROLAGEM",
            ownerColor = roller,
            title = tostring(cardName) .. " (d6)",
            details = "Motivo: Rolagem de " .. tostring(cardName) .. ".",
            rollBase = math.random(1, 6),
            rollMod = 0,
            rollSource = "CARD_ROLL",
            rollEffect = own,
            cardName = cardName,
            fightRoll = fightRoll
        })
        return true
    end

    local function isTrinketCard(guid, cardObj)
        local db = guid and FS4.CardsDB and FS4.CardsDB[guid] or nil
        if db then return db.subtipo == "TRINKET" end
        return FS4.TableAPI.isValid(cardObj) and cardObj.hasTag("L_TRINKET")
    end

    -- Loot resolvido: Trinket vai para a mesa do dono; os demais vao para o descarte
    -- Loot que saiu da Pilha vai para o descarte, mesmo se tiver virado monte com outro
    local function discardPlayed(guid)
        local pile = FS4.TableAPI.getDiscardObject("LOOT")
        for _, info in ipairs(FS4.TableAPI.isValid(pile) and pile.tag == "Deck" and pile.getObjects() or {}) do
            if info.guid == guid then return end -- foi solta direto no descarte
        end
        FS4.TableAPI.withCard(guid, "LOOT", function(card) FS4.TableAPI.discardCard(card, "LOOT", false) end)
    end

    local function settleResolvedLoot(item)
        local guid = item.cardGuid
        local cardObj = getObjectFromGUID(guid)
        if isTrinketCard(guid, cardObj) then
            FS4.TableAPI.withCard(guid, "LOOT", function(card)
                local slotDest = FS4.TableAPI.findFreeItemSlot(item.ownerColor)
                if slotDest then
                    FS4.State.data.trinketsInPlay[guid] = true
                    card.setPositionSmooth({ slotDest.pos.x, slotDest.pos.y + 0.6, slotDest.pos.z }, false, false)
                    card.setRotationSmooth(slotDest.rot, false, false)
                    -- Trinket que da ataque (Chifre curvo): a espadinha muda assim que a carta chega
                    for _, sec in ipairs({ 0.3, 1 }) do Wait.time(FS4.Combat.refreshAttackCounters, sec) end
                end
            end)
        else
            discardPlayed(guid)
        end
    end

    -- Jogadas de loot: as do jogador da vez ficam em lootPlaysRemaining; as que uma carta deu a outro
    -- jogador (personagem ativado fora da vez) ficam em extraLootPlays, ate o fim do turno
    function Stack.grantLootPlay(color, amount)
        local d = FS4.State.data
        if color == d.activeColor or not d.activeColor then
            d.lootPlaysMax = (d.lootPlaysMax or 1) + amount
            d.lootPlaysRemaining = (d.lootPlaysRemaining or 0) + amount
        else
            d.extraLootPlays[color] = (d.extraLootPlays[color] or 0) + amount
        end
    end

    -- true = gastou uma jogada
    function Stack.spendLootPlay(color)
        local d = FS4.State.data
        if color == d.activeColor then
            if (d.lootPlaysRemaining or 0) <= 0 then return false end
            d.lootPlaysRemaining = d.lootPlaysRemaining - 1
            return true
        end
        if (d.extraLootPlays[color] or 0) <= 0 then return false end
        d.extraLootPlays[color] = d.extraLootPlays[color] - 1
        return true
    end

    -- Sem jogada sobrando nao se joga loot. Antes de a partida comecar, a mesa e livre
    function Stack.canPlayLoot(color)
        local d = FS4.State.data
        if not d.started then return true end
        return ((color == d.activeColor and d.lootPlaysRemaining or d.extraLootPlays[color]) or 0) > 0
    end

    -- A carta que nao pode ser jogada volta para a mao. O TTS pode nao entregar na primeira tentativa, ou
    -- a carta pode ter caido no monte de descarte: confere e tenta de novo
    function Stack.returnToHand(card, color)
        if not FS4.TableAPI.isValid(card) then return end
        local guid = card.getGUID()
        local function inHand()
            for _, c in ipairs(Player[color].getHandObjects()) do if c.getGUID() == guid then return true end end
            return false
        end
        if inHand() then return end
        recentDrops[guid] = nil
        card.deal(1, color)
        Wait.time(function()
            if not inHand() then FS4.TableAPI.withCard(guid, "LOOT", function(c) c.deal(1, color) end) end
        end, 1)
    end

    function Stack.refuseLoot(color, card)
        FS4.Notifier.warnPlayer(color, "Sem jogada de Loot",
            (card and "A carta fica na sua mao. " or "") .. "Ative seu personagem ou um item que de mais uma jogada.")
        Stack.returnToHand(card, color)
    end

    -- Regras que valem para qualquer forma de jogar Loot (soltar na mesa ou clique direito)
    function Stack.registerLootPlay(playerColor)
        -- Sala Sombra da Fome (57a51f): maximo 1 loot por turno por jogador!
        local rule = FS4.Rooms and FS4.Rooms.getActiveRule and FS4.Rooms.getActiveRule() or nil
        if rule and rule.max1ActAnd1Loot then
            local d = FS4.State.data
            d.lootsPlayedByColorThisTurn = d.lootsPlayedByColorThisTurn or {}
            local played = d.lootsPlayedByColorThisTurn[playerColor] or 0
            if played >= 1 then
                FS4.Notifier.warnPlayer(playerColor, "Sombra da Fome", "Jogadores nao podem jogar mais de 1 carta de Loot por turno!")
                return false
            end
            d.lootsPlayedByColorThisTurn[playerColor] = played + 1
        end
        if FS4.Rooms and FS4.Rooms.recordSocialGoal then FS4.Rooms.recordSocialGoal("loots", 1) end
        return true
    end

    local function isNearBoard(playerColor, pos)
        for idx = 1, 14 do
            local pt = type(PONTOS) == "table" and PONTOS[playerColor] and PONTOS[playerColor][idx] or nil
            if pt and FS4.TableAPI.distXZ(pos, { x = pt[1], z = pt[3] }) <= 1.35 then return true end
        end
        return false
    end

    -- Trinket que ja esta em jogo: mexer nele na mesa nao e jogar loot
    function Stack.markTrinket(guid, card)
        if isTrinketCard(guid, card) then FS4.State.data.trinketsInPlay[guid] = true end
    end

    -- Esquece trinkets que sairam da mesa: se forem comprados de novo, voltam a gastar 1 Loot.
    -- E lembra dos que ja estao nela sem terem sido jogados (postos por um efeito ou com o mod desligado)
    function Stack.pruneTrinketsInPlay()
        for _, c in ipairs(FS4.State.data.activePlayers or {}) do
            for _, e in ipairs(FS4.CardEngine.scanPlayerBoard(c)) do
                local guid = e.realGuid or e.guid
                Stack.markTrinket(guid, getObjectFromGUID(guid))
            end
        end
        for guid in pairs(FS4.State.data.trinketsInPlay) do
            local card = getObjectFromGUID(guid)
            local onBoard = false
            if FS4.TableAPI.isValid(card) then
                for _, c in ipairs(FS4.Config.COLORS) do
                    if isNearBoard(c, card.getPosition()) then onBoard = true break end
                end
            end
            if not onBoard then FS4.State.data.trinketsInPlay[guid] = nil end
        end
    end

    -- ------------------------------------------------------------------------
    -- RESOLVER TOPO DA PILHA (LIFO)
    -- ------------------------------------------------------------------------
    function Stack.resolveTop(clickedByColor)
        Stack.cancelAutoResolve(true)
        local items = Stack.getItems()
        if #items == 0 then
            FS4.Notifier.warnPlayer(clickedByColor, "Pilha vazia", "Nao ha itens pendentes na Pilha.")
            return nil
        end

        if not FS4.GroupFights.isRollReady(items[#items], clickedByColor) then return nil end
        local item = table.remove(items)
        local whoOwner = FS4.Config.getPlayerLabel(item.ownerColor)
        local whoClicked = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or whoOwner

        if item.type == "ROLAGEM" then
            local finalVal = clampRoll((tonumber(item.rollBase) or 1) + (tonumber(item.rollMod) or 0))
            FS4.Treasures.onRollUsed(item.ownerColor)
            local textVal = Stack.formatRollValue(item)
            FS4.Notifier.notify({
                category = "PILHA",
                title = "Rolagem resolvida: " .. textVal .. " (" .. whoOwner .. ")",
                reason = "Motivo: Rolagem no topo da Pilha resolvida por " .. whoClicked ..
                         " (resultado final = " .. tostring(finalVal) .. ").",
                color = item.ownerColor
            })
            -- Gancho de II. A Alta Sacerdotisa (dano igual ao numero rolado no alvo escolhido)
            if item.rollSource == "HIGH_PRIESTESS" and item.hpTarget and FS4.CardEngine and FS4.CardEngine.resolveHighPriestessRoll then
                FS4.Notifier.guard(item.cardName or item.title or "Rolagem", function() FS4.CardEngine.resolveHighPriestessRoll(item.ownerColor, finalVal, item.hpTarget, item.cardName) end)
            end
            -- Gancho de Ficha de Poker (1a vez que ganha moedas no turno: 1-3 -> 1c, 4-6 -> dobro)
            if item.rollSource == "POKER_CHIP" and item.pokerChipAmount and FS4.CardEngine and FS4.CardEngine.resolvePokerChipRoll then
                FS4.Notifier.guard(item.cardName or item.title or "Rolagem", function() FS4.CardEngine.resolvePokerChipRoll(item.ownerColor, finalVal, item.pokerChipAmount) end)
            end
            -- Gancho de Tabela de Dado d6 dinamica (configurada no Revisor HTML!)
            if item.rollSource == "CARD_ROLL" and type(item.rollTable) == "table" and FS4.CardEngine and FS4.CardEngine.resolveRollTable then
                FS4.Notifier.guard(item.cardName or item.title or "Rolagem", function() FS4.CardEngine.resolveRollTable(item.rollTable, finalVal, item.ownerColor, item.cardName or item.title) end)
            end
            if item.rollEffect then
                item.rollEffect.roll = finalVal
                FS4.Notifier.guard(item.title, function() FS4.CardEngine.executeEffect(item.rollEffect, item.rollEffect.forColor, item.cardName) end)
            end
            -- Gancho de Eventos com Rolagem (ex: Bau Sombrio / Bau)
            if item.rollSource == "EVENTO" and item.eventKind and FS4.Combat and FS4.Combat.onEventRollResolved then
                FS4.Notifier.guard(item.cardName or item.title or "Rolagem", function() FS4.Combat.onEventRollResolved(item, finalVal) end)
            end
            -- Habilidade de monstro que faz o jogador ativo rolar (O Duque das Moscas, Globin)
            if item.monsterRoll and FS4.Combat and FS4.Combat.onMonsterAbilityRoll then
                FS4.Notifier.guard(item.title or "Rolagem", function() FS4.Combat.onMonsterAbilityRoll(item.monsterRoll, finalVal) end)
            end
            -- Gancho de Combate + Sala ativa + cartas com trigger onRollNumber!
            if FS4.Combat and FS4.Combat.onRollResolved then
                FS4.Notifier.guard(item.cardName or item.title or "Rolagem", function() FS4.Combat.onRollResolved(item, finalVal) end)
            end
            Stack.fireRollHooks(item.ownerColor, finalVal, item.cardName or item.title or "Rolagem", item.rollSource == "COMBATE")
        elseif type(item.effect) == "table" then
            local eff = item.effect
            local target = eff.targetColor or item.ownerColor
            local handled = false
            if eff.pick then -- o alvo e escolhido quando o gatilho resolve
                handled = FS4.CardEngine.openTargetPicker(target, tostring(item.title or "Trigger"), { kind = eff.kind, amount = eff.amount, cardGuid = eff.cardGuid, mustChoose = true }, eff.pick)
            elseif FS4.CardEngine and FS4.CardEngine.executeEffect then
                handled = FS4.CardEngine.executeEffect(eff, target, tostring(item.title or "Trigger"))
            end
            if not handled then
                FS4.Notifier.notify({
                    category = "PILHA",
                    title = "Resolvido: " .. tostring(item.title),
                    reason = "Motivo: Resolvido da Pilha por " .. whoClicked ..
                             (item.details ~= "" and (" (" .. item.details .. ")") or "") .. ".",
                    color = item.ownerColor
                })
            end
        elseif item.type == "LOOT" and FS4.CardEngine and FS4.CardEngine.resolveLootOnStack and FS4.CardEngine.resolveLootOnStack(item) then
            -- Se for Trinket (Acessorio), move para a mesa do dono; se a carta ja se moveu (ex: O Sol / Moeda grudada), nao descarta!
            if item.cardGuid and not item.keepCardAfterResolve then
                settleResolvedLoot(item)
            end
        else
            if item.type == "LOOT" and item.cardGuid then
                settleResolvedLoot(item)
            end
            FS4.Notifier.notify({
                category = "PILHA",
                title = "Resolvido: " .. Stack.formatItemLabel(item),
                reason = "Motivo: Topo da Pilha resolvido por " .. whoClicked ..
                         (item.details ~= "" and (" — " .. item.details) or "") .. ".",
                color = item.ownerColor
            })
        end

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        autoCloseIfEmpty()
        return item
    end

    -- ------------------------------------------------------------------------
    -- FIZZLING (Extended Rulebook): cancela rolagens de combate ao morrer
    -- Mantem Loots/habilidades independentes intactos na Pilha!
    -- ------------------------------------------------------------------------
    function Stack.fizzleCombatRolls(reason)
        local items = Stack.getItems()
        local fizzled = 0
        for i = #items, 1, -1 do
            local it = items[i]
            if it and it.type == "ROLAGEM" and (it.rollSource == "COMBATE" or it.combatSlotId ~= nil) then
                table.remove(items, i)
                fizzled = fizzled + 1
            end
        end
        if fizzled > 0 then
            Stack.cancelAutoResolve(true)
            FS4.Notifier.notify({
                category = "PILHA",
                title = "Fizzle: " .. tostring(fizzled) .. " rolagem(ns) de combate cancelada(s)",
                reason = "Motivo (Extended Rulebook): " .. tostring(reason or "Combate encerrado por morte") ..
                         " — rolagens de ataque pendentes sofrem fizzle; demais cartas na Pilha permanecem."
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            autoCloseIfEmpty()
        end
        return fizzled
    end

    -- Fim da luta: some o dano de combate que ainda esperava uma rolagem (O Duque das Moscas)
    -- e as rolagens de quem atacava junto (Gus)
    function Stack.dropPendingCombatDamage()
        local items, dropped = Stack.getItems(), 0
        for i = #items, 1, -1 do
            local mr = items[i].monsterRoll
            if items[i].fightRoll or (mr and mr.hit and mr.hit.combat) then
                table.remove(items, i)
                dropped = dropped + 1
            end
        end
        if dropped > 0 then
            Stack.cancelAutoResolve(true)
            if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
            autoCloseIfEmpty()
        end
        return dropped
    end

    -- Um efeito com erro sai da Pilha, avisa no log e nao trava os proximos
    local resolveTopRaw = Stack.resolveTop
    function Stack.resolveTop(clickedByColor)
        local top = Stack.peek()
        local ok, res = FS4.Notifier.guard(top and top.title or "Pilha", resolveTopRaw, clickedByColor)
        if not ok and FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return res
    end

    -- Resolve toda a pilha em cascata (do topo ate a base)
    function Stack.resolveAll(clickedByColor)
        if resolvingAll then return end
        if Stack.count() == 0 then
            FS4.Notifier.warnPlayer(clickedByColor, "Pilha vazia", "Nao ha itens pendentes na Pilha.")
            return
        end

        resolvingAll = true
        local function step()
            if Stack.count() == 0 then
                resolvingAll = false
                return
            end
            if not FS4.GroupFights.isRollReady(Stack.peek(), clickedByColor) then
                resolvingAll = false
                return
            end
            Stack.resolveTop(clickedByColor)
            if Stack.count() > 0 then
                Wait.time(step, 0.30)
            else
                resolvingAll = false
            end
        end
        step()
    end

    -- ------------------------------------------------------------------------
    -- CANCELAR TOPO DA PILHA (ex: Feijao Manteiga! / Butter Bean!)
    -- ------------------------------------------------------------------------
    -- chosen = um item da Pilha que nao e o topo (Ibs, Peso Morto)
    function Stack.cancelTop(clickedByColor, chosen)
        Stack.cancelAutoResolve(true)
        local items = Stack.getItems()
        if #items == 0 then
            FS4.Notifier.warnPlayer(clickedByColor, "Pilha vazia", "Nada para cancelar na Pilha.")
            return nil
        end

        local at = #items
        for i, it in ipairs(items) do if it == chosen then at = i end end
        local item = table.remove(items, at)
        if item.type == "LOOT" and item.cardGuid then
            discardPlayed(item.cardGuid)
        end
        local whoClicked = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"

        FS4.Notifier.notify({
            category = "MONSTRO",
            title = "CANCELADO: " .. Stack.formatItemLabel(item),
            reason = "Motivo: Efeito anulado na Pilha por " .. whoClicked .. " (ex: Feijao Manteiga / cancelamento).",
            color = clickedByColor or item.ownerColor
        })

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        autoCloseIfEmpty()
        return item
    end

    -- ------------------------------------------------------------------------
    -- DESFAZER TOPO (remove da pilha e devolve carta de Loot para a mao!)
    -- ------------------------------------------------------------------------
    local function returnCardToHand(cardGuid, ownerColor)
        if not cardGuid or not FS4.Config.isValidPlayerColor(ownerColor) then return false end

        return FS4.TableAPI.withCard(cardGuid, "LOOT", function(card) card.deal(1, ownerColor) end)
    end

    function Stack.undoTop(clickedByColor)
        Stack.cancelAutoResolve(true)
        local items = Stack.getItems()
        if #items == 0 then
            FS4.Notifier.warnPlayer(clickedByColor, "Pilha vazia", "Nada para desfazer.")
            return nil
        end

        local item = table.remove(items)
        local returned = false
        if item.cardGuid and item.type == "LOOT" then
            returned = returnCardToHand(item.cardGuid, item.ownerColor)
        end

        if item.deductedLootPlay and item.ownerColor ~= FS4.State.data.activeColor then
            Stack.grantLootPlay(item.ownerColor, 1)
        elseif item.deductedLootPlay then
            FS4.State.data.lootPlaysRemaining = math.min(
                FS4.State.data.lootPlaysMax or 1,
                (FS4.State.data.lootPlaysRemaining or 0) + 1
            )
        end

        local whoClicked = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"
        local extra = returned and " (carta devolvida para a mao)" or ""
        FS4.Notifier.notify({
            category = "AVISO",
            title = "Desfeito: " .. Stack.formatItemLabel(item),
            reason = "Motivo: Removido da Pilha por " .. whoClicked .. extra .. ".",
            color = item.ownerColor
        })

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        autoCloseIfEmpty()
        return item
    end

    -- Remove um item especifico da Pilha pelo slot visual (1 = topo .. 8) SEM desfazer nem devolver cartas
    function Stack.removeByVisualSlot(visualSlot, clickedByColor)
        local items = Stack.getItems()
        local count = #items
        local itemIdx = count - (visualSlot - 1)
        if itemIdx < 1 or itemIdx > count then return nil end

        Stack.cancelAutoResolve(true)
        local item = table.remove(items, itemIdx)

        local who = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"
        FS4.Notifier.notify({
            category = "AVISO",
            title = "Removido da Pilha: " .. Stack.formatItemLabel(item),
            reason = "Motivo: Removido manualmente da Pilha por " .. who .. " (nenhuma carta foi devolvida ou desfeita)."
        })

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        autoCloseIfEmpty()
        return item
    end

    -- Move um item na Pilha para cima ("up" -> mais perto do TOPO) ou para baixo ("down" -> mais perto da BASE)
    function Stack.moveByVisualSlot(visualSlot, direction, clickedByColor)
        local items = Stack.getItems()
        local count = #items
        local itemIdx = count - (visualSlot - 1)
        if itemIdx < 1 or itemIdx > count then return false end

        local targetIdx = (direction == "up") and (itemIdx + 1) or (itemIdx - 1)
        if targetIdx < 1 or targetIdx > count then return false end

        Stack.cancelAutoResolve(true)
        local moved = items[itemIdx]
        items[itemIdx], items[targetIdx] = items[targetIdx], items[itemIdx]

        local who = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"
        local dirLabel = (direction == "up") and "subiu para #" or "desceu para #"
        FS4.Notifier.notify({
            category = "PILHA",
            title = "Pilha reordenada: " .. tostring(moved.title or "Acao") .. " " .. dirLabel .. tostring(targetIdx),
            reason = "Motivo: Ordem da Pilha ajustada manualmente por " .. who .. ".",
            color = clickedByColor or moved.ownerColor
        })

        if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
        return true
    end

    -- Limpa toda a Pilha sem resolver (para corrigir acidentes)
    function Stack.clearAll(clickedByColor)
        Stack.cancelAutoResolve(true)
        -- Loot cancelado vai para o descarte, como em cancelTop
        local n = 0
        for _, it in ipairs(Stack.getItems()) do
            if it.type == "LOOT" and it.cardGuid then
                Wait.time(function() discardPlayed(it.cardGuid) end, n * 0.3) -- uma por vez: tirar duas do mesmo monte junto falha
                n = n + 1
            end
        end
        FS4.State.data.stack = {}
        FS4.Notifier.notify({
            category = "AVISO",
            title = "Pilha limpa",
            reason = "Motivo: Pilha esvaziada manualmente por " .. FS4.Config.getPlayerLabel(clickedByColor) .. "."
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        autoCloseIfEmpty()
    end

    -- ------------------------------------------------------------------------
    -- MODIFICADORES DE ROLAGEM NO TOPO DA PILHA (-1, +1, +2, REROLAR)
    -- ------------------------------------------------------------------------
    -- Rolagem mais perto do topo. Uma carta que fala de "uma rolagem" nao exige que ela seja o topo
    function Stack.findRoll()
        local items = Stack.getItems()
        for i = #items, 1, -1 do if items[i].type == "ROLAGEM" then return items[i] end end
        return nil
    end

    function Stack.modifyTopRoll(delta, clickedByColor, roll)
        Stack.cancelAutoResolve(true)
        local top = roll or Stack.peek()
        if not top or top.type ~= "ROLAGEM" then
            FS4.Notifier.warnPlayer(clickedByColor, "Sem rolagem no topo", "O item no topo da Pilha nao e uma rolagem de dado.")
            return false
        end

        delta = math.floor(tonumber(delta) or 0)
        if delta == 0 then return false end

        top.rollMod = (tonumber(top.rollMod) or 0) + delta
        local sinal = delta > 0 and ("+" .. tostring(delta)) or tostring(delta)
        local who = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"

        FS4.Notifier.notify({
            category = "PILHA",
            title = "Rolagem " .. sinal .. " -> " .. Stack.formatRollValue(top),
            reason = "Motivo: " .. who .. " modificou a rolagem no topo da Pilha em " .. sinal .. ".",
            color = clickedByColor or top.ownerColor
        })

        if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
        return true
    end

    function Stack.rerollTop(clickedByColor, roll)
        Stack.cancelAutoResolve(true)
        local top = roll or Stack.peek()
        if not top or top.type ~= "ROLAGEM" then
            FS4.Notifier.warnPlayer(clickedByColor, "Sem rolagem no topo", "O item no topo da Pilha nao e uma rolagem de dado.")
            return false
        end

        local oldBase = tonumber(top.rollBase) or 1
        local newBase = math.random(1, 6)
        top.rollBase = newBase
        FS4.GroupFights.splitDice(top)
        local who = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Jogador"

        FS4.Notifier.notify({
            category = "PILHA",
            title = "Reroll: " .. tostring(oldBase) .. " -> " .. Stack.formatRollValue(top),
            reason = "Motivo: " .. who .. " rerolou o dado no topo da Pilha (novo d6 = " .. Stack.formatRollValue(top) .. ").",
            color = clickedByColor or top.ownerColor
        })

        FS4.GroupFights.sync()
        if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
        return true
    end

    -- Uma carta escolheu o resultado: nao ha mais dado nem bonus a decidir
    function Stack.setRollResult(item, value)
        item.rollBase = math.min(6, math.max(1, tonumber(value) or 1))
        item.rollMod, item.phdMod = 0, nil
        if item.dice or item.classicKey then
            item.dice, item.chooser, item.diceKey, item.spider, item.classic, item.classicKey = nil, nil, nil, nil, nil, nil
            FS4.GroupFights.offerAdjust(item)
        end
        FS4.GroupFights.sync()
    end

    -- ------------------------------------------------------------------------
    -- ENTRADAS AUTOMATICAS: DADOS ROLADOS + LOOT SOLTO NO DESCARTE
    -- ------------------------------------------------------------------------
    function Stack.onDiceRolled(params)
        if not FS4.State.data.autoStackDice then return end
        if type(params) ~= "table" then return end

        local color = params.color
        if not FS4.Config.isValidPlayerColor(color) then
            color = FS4.State.data.activeColor or "Blue"
        end

        local values = params.values
        local rawVal = 1
        if type(values) == "table" and #values > 0 then
            rawVal = tonumber(values[1]) or 1
        elseif type(params.value) == "number" then
            rawVal = params.value
        end

        local source = params.source or "JOGADOR"
        local origemLabel = (source == "MONSTRO") and "Rolagem do Monstro" or "Rolagem de Dado"

        Stack.push({
            type = "ROLAGEM",
            ownerColor = color,
            title = origemLabel,
            details = "Motivo: " .. origemLabel .. " feita por " .. FS4.Config.getPlayerLabel(color) ..
                      " (d6 = " .. tostring(rawVal) .. "). Use +1/-1/Rerolar antes de resolver.",
            rollBase = rawVal,
            rollMod = 0,
            rollSource = source,
            rollerGuid = params.rollerGuid
        })
    end

    -- Detecta quando um jogador solta uma carta de Loot no campo de Descarte de Loots (1.71, 0.00)
    -- ou na zona logo abaixo (1.71, -2.95) e empilha automaticamente na Pilha!
    function Stack.onCardDropped(playerColor, obj)
        if not FS4.State.data.autoStackDrops then return end
        if not FS4.TableAPI.isValid(obj) or obj.tag ~= "Card" then return end
        if not FS4.Config.isValidPlayerColor(playerColor) then return end

        local guid = obj.getGUID()
        if (type(PERSONAGENS) == "table" and PERSONAGENS[guid])
            or (type(ITENS) == "table" and ITENS[guid])
            or (type(MONSTROS) == "table" and MONSTROS[guid]) then
            return
        end
        local db = FS4.CardsDB and FS4.CardsDB[guid] or nil
        if db and db.tipo and db.tipo ~= "LOOT" then
            return
        end

        local now = Time.time or 0
        if recentDrops[guid] and (now - recentDrops[guid]) < 1.2 then
            return
        end

        -- Aceita soltar diretamente no Descarte de Loots (1.71, 0.00) ou na zona de Jogar (1.71, -2.95)
        local dropPos = obj.getPosition()
        local discardPos = (FS4.Config.DECKS and FS4.Config.DECKS.LOOT and FS4.Config.DECKS.LOOT.discardPos) or { x = 1.71, z = 0.00 }
        local playZonePos = FS4.Config.LOOT_PLAY_POS
        local inDiscard = FS4.TableAPI.distXZ(dropPos, discardPos) <= 2.15
        local inPlayZone = FS4.TableAPI.distXZ(dropPos, playZonePos) <= 1.85
        -- Trinket equipado direto da mao para a propria mesa tambem e uma jogada de Loot
        local equipping = not inDiscard and not inPlayZone
            and isTrinketCard(guid, obj) and isNearBoard(playerColor, dropPos)
        if equipping then
            if FS4.State.data.trinketsInPlay[guid] then return end
            for _, it in ipairs(Stack.getItems()) do
                if it.cardGuid == guid then return end -- ja foi paga ao entrar na Pilha
            end
        elseif not inDiscard and not inPlayZone then
            return
        end

        recentDrops[guid] = now
        local silenced = FS4.State.data.silencedExceptColor
        if silenced and silenced ~= playerColor then
            FS4.Notifier.warnPlayer(
                playerColor,
                "Silenciado ate o fim do turno!",
                "Cartao de Saida da Cadeia impede outros jogadores de jogar cartas de loot neste turno."
            )
            return Stack.returnToHand(obj, playerColor)
        end
        if not Stack.canPlayLoot(playerColor) then return Stack.refuseLoot(playerColor, obj) end
        if not Stack.registerLootPlay(playerColor) then return Stack.returnToHand(obj, playerColor) end
        local cardName = FS4.TableAPI.getCardDisplayName(obj, "Carta de Loot")
        local deducted = Stack.spendLootPlay(playerColor)

        if equipping then
            FS4.State.data.trinketsInPlay[guid] = true
            FS4.Notifier.notify({
                category = "LOOT",
                title = FS4.Config.getPlayerLabel(playerColor) .. " equipou " .. cardName,
                reason = "Motivo: Trinket colocado na mesa" .. (deducted and " (gastou 1 jogada de Loot)." or "."),
                color = playerColor
            })
            if FS4.CardEngine and FS4.CardEngine.resolveLootOnStack then
                FS4.CardEngine.resolveLootOnStack({ type = "LOOT", ownerColor = playerColor, title = cardName, cardGuid = guid })
            end
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            return
        end

        FS4.State.data.trinketsInPlay[guid] = nil
        Stack.push({
            type = "LOOT",
            ownerColor = playerColor,
            title = cardName,
            details = "Motivo: " .. FS4.Config.getPlayerLabel(playerColor) ..
                      " jogou " .. cardName .. " no campo de Loot.",
            cardGuid = guid,
            deductedLootPlay = deducted
        })
    end

    FS4.Stack = Stack
end

-- ============================================================================
-- HOOK GLOBAL CHAMADO PELOS LANCADORES DE DADOS (JOGADORES E MONSTROS)
-- ============================================================================

function FS4_onDiceRolled(params)
    if FS4 and FS4.Stack and FS4.Stack.onDiceRolled then
        FS4.Stack.onDiceRolled(params)
    end
end
