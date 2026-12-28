-- ============================================================================
-- 10h_treasure_effects.lua — Tesouros conferidos carta por carta (etapa 8c)
-- As cartas daqui substituem o registro antigo de 10b/10c. Nomes de janelas de escolha viram
-- KINDS; o que espera resposta fica em State.data (as janelas) e a carta e conferida de novo ao responder.
-- ============================================================================

FS4 = FS4 or {}

do
    local Treasures = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local DEFS = FS4.CustomCards.DEFS

    local function D() return FS4.State.data end
    local function label(c) return FS4.Config.getPlayerLabel(c) end
    local function valid(o) return FS4.TableAPI.isValid(o) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function nameOf(card, def) return FS4.TableAPI.getCardDisplayName(card, def or "Carta") end
    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end
    local function warn(color, title, text) FS4.Notifier.warnPlayer(color, plain(title), text) end
    local function modal(color, title, opts) return CardEngine.openChoiceModal(color, title, opts) end

    -- Todos, a partir de quem esta na vez
    local function everyone(from) return FS4.GroupFights.turnOrderFrom(from or D().activeColor) end
    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end

    -- Nada a fazer: avisa e recarrega a carta, em vez de gastar a ativacao
    local function nothingToDo(guid, color, cardName, text)
        warn(color, cardName, text)
        if guid then CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = guid }, color, plain(cardName)) end
        return true
    end

    -- "Destrua isto". false = nao havia o que destruir (copia feita pela Carta "?")
    local function destroySelf(guid)
        local card = guid and getObjectFromGUID(guid) or nil
        if not valid(card) then return false end
        FS4.TableAPI.discardCard(card, "TREASURE", false)
        return true
    end

    -- Registra o que a carta faz ao ser ativada, preservando contadores e botoes pagos ja cadastrados
    local function onActivate(guid, fn)
        DEFS[guid] = DEFS[guid] or {}
        DEFS[guid].active, DEFS[guid].onActivate = true, fn
    end

    local function monsterSlots()
        local list = {}
        for i = 1, 5 do
            local kind, info, name = FS4.Combat.classifyMonsterSlot(i)
            if kind == "MONSTRO" and info then table.insert(list, { slotId = i, guid = info.guid, name = tostring(name) }) end
        end
        return list
    end
    Treasures.monsterSlots, Treasures.nothingToDo, Treasures.destroySelf, Treasures.onActivate = monsterSlots, nothingToDo, destroySelf, onActivate

    -- ------------------------------------------------------------------------
    -- DADOS NA PILHA: 20/20, Pe da Sorte, Dobrador de Colher, Mini Cogumelo, Divindade, Libra
    -- what = "attack" | "other" | nil (qualquer rolagem)
    -- ------------------------------------------------------------------------
    local function isAttackRoll(it)
        local c = D().combat or {}
        return it.rollSource == "COMBATE" or it.combatSlotId ~= nil or it.fightRoll == "helper"
            or (it.rollSource == "JOGADOR" and c.active and it.ownerColor == c.attackerColor) or false
    end
    Treasures.isAttackRoll = isAttackRoll

    local function rollsOnStack(what)
        local list, items = {}, FS4.Stack.getItems()
        for i = #items, 1, -1 do
            local it = items[i]
            if it.type == "ROLAGEM" and (not what or isAttackRoll(it) == (what == "attack")) then table.insert(list, it) end
        end
        return list
    end

    KINDS.treasureDice = function(effect, color, cardName)
        cardName = plain(cardName)
        local list, picked = rollsOnStack(effect.what), nil
        for _, it in ipairs(list) do if it.id == effect.stackId then picked = it end end
        if not list[1] then
            return nothingToDo(effect.cardGuid, color, cardName, effect.what == "attack" and "Nao ha jogada de ataque esperando na Pilha."
                or effect.what == "other" and "Nao ha rolagem de fora do ataque esperando na Pilha." or "Nao ha rolagem esperando na Pilha.")
        end
        local function with(text, more)
            local o = { label = text, kind = "treasureDice", what = effect.what, cardGuid = effect.cardGuid, adds = effect.adds, sets = effect.sets, stackId = effect.stackId, value = effect.value }
            for k, v in pairs(more) do o[k] = v end
            return o
        end
        if not picked and #list == 1 then picked = list[1] end
        if not picked then
            local opts = {}
            for _, it in ipairs(list) do table.insert(opts, with(FS4.Stack.formatItemLabel(it), { stackId = it.id })) end
            return modal(color, cardName .. " — Qual rolagem?", opts)
        end
        local values = effect.adds or effect.sets
        local value = effect.value or (#values == 1 and values[1]) or nil
        if not value then
            local opts = {}
            for _, v in ipairs(values) do
                table.insert(opts, with(effect.adds and ((v > 0 and "+" or "") .. v .. " na rolagem") or ("Mudar o resultado para " .. v), { stackId = picked.id, value = v }))
            end
            return modal(color, cardName .. " — Rolagem de " .. label(picked.ownerColor), opts)
        end
        if effect.adds then FS4.Stack.modifyTopRoll(value, color, picked)
        else
            FS4.Stack.setRollResult(picked, value)
            say("PILHA", cardName .. ": rolagem mudada para " .. value, "Escolha de " .. label(color) .. ".", color)
        end
        FS4.HUD.refreshStack()
        return true
    end

    for guid, e in pairs({
        ["849bae"] = { what = "attack", adds = { 2, 1 } }, -- 20/20
        ["42e9ed"] = { what = "other", adds = { 2, 1 } },  -- Pe da Sorte
        ["46407e"] = { adds = { 1 } },                     -- Dobrador de Colher
        ["00bc3d"] = { adds = { -2, -1 } },                -- Mini Cogumelo
        ["e213e5"] = { sets = { 6, 1 } },                  -- Divindade
        ["bb7df3"] = { sets = { 3 } }                      -- Libra
    }) do
        onActivate(guid, function(ctx)
            KINDS.treasureDice({ what = e.what, adds = e.adds, sets = e.sets, cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
        end)
    end

    -- ------------------------------------------------------------------------
    -- RECARREGAR ITENS
    -- own = so os do dono; except = guid que nao entra; optional = "pode"; amount = quantos ("ate")
    -- ------------------------------------------------------------------------
    local function tappedItems(color, own, except)
        local list = {}
        for _, c in ipairs(own and { color } or everyone(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do
                if e.realGuid ~= except and valid(e.obj) and CardEngine.isRechargeableItem(e.realGuid) and FS4.CardButtons.isCardTapped(e.obj, c) then
                    table.insert(list, { guid = e.realGuid, name = e.name, owner = c })
                end
            end
        end
        return list
    end

    KINDS.rechargeItems = function(effect, color, cardName)
        cardName = plain(cardName)
        local list, opts = tappedItems(color, effect.own, effect.except), {}
        for _, it in ipairs(list) do
            table.insert(opts, { label = "Recarregar: " .. it.name .. (it.owner == color and "" or " (" .. FS4.Config.getColorName(it.owner) .. ")"), kind = "rechargeItemPick",
                targetGuid = it.guid, itemOwnerColor = it.owner, own = effect.own, except = effect.except, optional = effect.optional, amount = effect.amount })
        end
        if not opts[1] then
            if effect.rechargeIfNone then return nothingToDo(effect.except, color, cardName, "Nenhum item desativado para recarregar.") end
            return true
        end
        -- Obrigatorio, um item so, e seu: nada a escolher. "Pode" sempre pergunta
        if not effect.optional and #opts == 1 and list[1].owner == color then return KINDS.rechargeItemPick(opts[1], color, cardName) end
        if effect.optional then table.insert(opts, { label = "Nao recarregar nada", kind = "nothing", onClose = true })
        else for _, o in ipairs(opts) do o.mustChoose = true end end
        local n = tonumber(effect.amount) or 1
        return modal(color, cardName .. " — Recarregar" .. (n > 1 and " ate " .. n .. " itens" or " um item"), opts)
    end

    KINDS.rechargeItemPick = function(effect, color, cardName)
        local still = false
        for _, it in ipairs(tappedItems(color, effect.own, effect.except)) do still = still or it.guid == effect.targetGuid end
        if not still then return KINDS.rechargeItems(effect, color, cardName) end
        CardEngine.executeEffect({ kind = "rechargeCardGuid", targetGuid = effect.targetGuid, itemOwnerColor = effect.itemOwnerColor }, color, plain(cardName))
        local left = (tonumber(effect.amount) or 1) - 1
        if left > 0 then
            -- A carta leva um instante para voltar a ficar em pe
            Wait.time(function() KINDS.rechargeItems({ own = effect.own, except = effect.except, optional = effect.optional, amount = left }, color, cardName) end, 0.6)
        end
        return true
    end

    -- Nomes usados no cadastro (os gatilhos da Pilha so levam kind, amount e cardGuid)
    KINDS.rechargeOtherItem = function(e, color, name) return KINDS.rechargeItems({ except = e.cardGuid, amount = 1, rechargeIfNone = true }, color, name) end -- Bateria
    KINDS.rechargeOwnItem = function(_, color, name) return KINDS.rechargeItems({ amount = 1, own = true }, color, name) end                                            -- Cocozinho Encantado
    KINDS.rechargeOtherOwnItem = function(e, color, name) return KINDS.rechargeItems({ except = e.cardGuid, amount = 1, own = true }, color, name) end          -- Bauzinho
    KINDS.mayRechargeItem = function(e, color, name) return KINDS.rechargeItems({ amount = 1, optional = true }, color, name) end                             -- Bateria Bebe, O Habito
    KINDS.mayRechargeOwnItems = function(e, color, name) return KINDS.rechargeItems({ amount = e.amount or 2, optional = true, own = true }, color, name) end  -- 9 Volts

    -- ------------------------------------------------------------------------
    -- MATAR
    -- ------------------------------------------------------------------------
    DEFS["9a9e5e"].paid[1].effect = { kind = "killTarget", target = "chooseMonsterOrPlayer", amount = 99 } -- Tecnologia X
    -- Alvo monstro: 99 de dano (Combat.hitMonster); alvo jogador: morte
    KINDS.killTarget = function(_, color, cardName) return CardEngine.executeEffect({ kind = "killPlayer" }, color, cardName) end

    KINDS.killMonsterAt = function(effect, color, cardName)
        for _, m in ipairs(monsterSlots()) do
            if m.slotId == effect.slotId and m.guid == effect.targetGuid then
                return FS4.Combat.hitMonster({ slotId = m.slotId, amount = 99, color = color, source = plain(cardName), name = m.name }) ~= nil
            end
        end
        warn(color, cardName, "O monstro escolhido ja saiu do espaco.")
        return true
    end

    -- Escolha obrigatoria entre os monstros em jogo; sem nenhum, so avisa
    local function pickMonsterToKill(color, cardName, only)
        local opts = {}
        for _, m in ipairs(monsterSlots()) do
            if not only or only[m.name] then table.insert(opts, { label = "Matar: " .. m.name .. " (espaco " .. m.slotId .. ")", kind = "killMonsterAt", slotId = m.slotId, targetGuid = m.guid, mustChoose = true }) end
        end
        if not opts[1] then warn(color, cardName, "Nao ha monstro em jogo para matar.") return true end
        return modal(color, plain(cardName) .. " — Matar um monstro", opts)
    end

    -- A Biblia: so as opcoes que da para cumprir agora
    local BIBLE = { ["Mamãe!"] = true, ["Coração da Mamãe"] = true, ["Coração da Mamãe!"] = true, ["Ele vive!"] = true, ["Ele Vive!"] = true }
    local function hasCurse()
        for _, c in ipairs(everyone()) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do if FS4.Combat.isCurse(e.realGuid, e.name, e.obj) then return true end end
        end
        return false
    end
    KINDS.bibleKill = function(_, color, cardName) return pickMonsterToKill(color, cardName, BIBLE) end
    onActivate("8cbf66", function(ctx)
        local opts, color = {}, ctx.ownerColor
        if hasCurse() then table.insert(opts, { label = "Destruir uma maldicao", kind = "destroyCurse", mustChoose = true }) end
        if not FS4.StarterItems.refuseCancelAttack(ctx) then table.insert(opts, { label = "Cancelar seu ataque", kind = "cancelOwnAttack", mustChoose = true }) end
        for _, m in ipairs(monsterSlots()) do
            if BIBLE[m.name] then table.insert(opts, { label = "Matar: " .. m.name, kind = "killMonsterAt", slotId = m.slotId, targetGuid = m.guid, mustChoose = true }) end
        end
        if not opts[1] then return nothingToDo(ctx.guid, color, ctx.name, "Nao ha maldicao, ataque seu, nem Mamae!, Coracao da Mamae! ou Ele vive! em jogo.") end
        modal(color, ctx.name .. " — Escolha um", opts)
    end)

    -- Caixa de Pandora
    onActivate("4733e7", function(ctx)
        destroySelf(ctx.guid)
        FS4.Stack.rollThen(ctx.ownerColor, ctx.ownerColor, ctx.name, { kind = "pandoraRoll", cardGuid = ctx.guid })
    end)
    KINDS.pandoraRoll = function(effect, color, cardName)
        local roll = effect.roll
        say("LOJA", cardName .. " rolou " .. roll .. "!", "Caixa de Pandora destruida e resolvida.", color)
        if roll == 3 then return pickMonsterToKill(color, cardName) end
        if roll == 6 then
            return CardEngine.executeEffect({ kind = "becomeSoul", sourceCardGuid = effect.cardGuid }, color, cardName)
        end
        local coins = ({ [1] = 1, [2] = 6, [5] = 9 })[roll]
        if coins then FS4.TableAPI.changeCoins(color, coins) else FS4.TableAPI.drawLootToPlayer(color, 3) end
        return true
    end

    -- Plano C: a morte de todos espera o fim deste turno
    onActivate("7d7afa", function(ctx)
        if not destroySelf(ctx.guid) then return end
        pickMonsterToKill(ctx.ownerColor, ctx.name)
        D().planC = ctx.ownerColor
        say("MORTE", "PLANO C: no fim do turno TODOS os jogadores morrem!", "Plano C destruido por " .. label(ctx.ownerColor) .. ".", ctx.ownerColor)
    end)

    -- Carta do Caos
    onActivate("04f370", function(ctx)
        destroySelf(ctx.guid)
        local color, opts, souls = ctx.ownerColor, {}, false
        if monsterSlots()[1] then table.insert(opts, { label = "Matar um monstro", kind = "chaosMonster", mustChoose = true }) end
        table.insert(opts, { label = "Matar um jogador", kind = "killPlayer", target = "choosePlayer", mustChoose = true })
        if FS4.ItemAsks.itemsInPlay(color)[1] then table.insert(opts, { label = "Destruir um item", kind = "chaosItem", mustChoose = true }) end
        for _, c in ipairs(everyone(color)) do souls = souls or CardEngine.soulsOf(c)[1] ~= nil end
        if souls then table.insert(opts, { label = "Destruir uma alma", kind = "chaosSoul", mustChoose = true }) end
        modal(color, ctx.name .. " — Escolha um", opts)
    end)
    KINDS.chaosMonster = function(_, color, cardName) return pickMonsterToKill(color, cardName) end
    KINDS.chaosItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do table.insert(opts, { label = "Destruir: " .. it.label, kind = "destroyInPlay", targetGuid = it.guid, mustChoose = true }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Destruir um item", opts)
    end
    KINDS.destroyInPlay = function(effect, color, cardName)
        local it
        for _, x in ipairs(FS4.ItemAsks.itemsInPlay(color)) do if x.guid == effect.targetGuid then it = x end end
        if not it then return KINDS.chaosItem({}, color, cardName) end
        if it.ownerColor then return CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = it.guid, itemOwnerColor = it.ownerColor }, color, plain(cardName)) end
        return FS4.Shop.discardAndReplace(it.slotId, color)
    end
    KINDS.chaosSoul = function(_, color, cardName)
        local opts = {}
        for _, c in ipairs(everyone(color)) do
            for _, s in ipairs(CardEngine.soulsOf(c)) do
                table.insert(opts, { label = "Destruir: " .. tostring(s.name) .. " (" .. FS4.Config.getColorName(c) .. ")", kind = "chaosSoulPick", targetGuid = s.guid, soulOwner = c, mustChoose = true })
            end
        end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Destruir uma alma", opts)
    end
    KINDS.chaosSoulPick = function(effect, color, cardName)
        for _, s in ipairs(CardEngine.soulsOf(effect.soulOwner)) do
            if s.guid == effect.targetGuid then return KINDS.destroySoulGuid({ targetGuid = s.guid }, effect.soulOwner, cardName) end
        end
        return KINDS.chaosSoul({}, color, cardName)
    end

    -- Tecla R
    local function wipeSouls(color, cardName, tries)
        local soul = CardEngine.soulsOf(color)[1]
        if not soul or tries <= 0 then return end
        KINDS.destroySoulGuid({ targetGuid = soul.guid }, color, cardName)
        Wait.time(function() wipeSouls(color, cardName, tries - 1) end, 0.7)
    end
    onActivate("1ee418", function(ctx)
        destroySelf(ctx.guid)
        say("SISTEMA", ctx.name .. ": todas as almas destruidas!", label(ctx.ownerColor) .. " ativou. Cada jogador descarta a mao e ganha 3 loot.", ctx.ownerColor)
        for _, c in ipairs(everyone(ctx.ownerColor)) do
            wipeSouls(c, ctx.name, 12)
            CardEngine.executeEffect({ kind = "discardHandAndDraw", amount = 3 }, c, ctx.name)
        end
    end)

    -- ------------------------------------------------------------------------
    -- BARALHOS, ESPACOS E LOJA
    -- ------------------------------------------------------------------------
    -- A Pa: monstro que nao seja evento, do descarte para o topo
    onActivate("41bc02", function(ctx) KINDS.shovelMonster({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)
    -- many = quantos quiser, um de cada vez (Vamos Ir Mais Fundo!)
    KINDS.shovelMonster = function(effect, color, cardName)
        local opts = {}
        for _, m in ipairs(FS4.Loots.deadMonsters()) do
            table.insert(opts, { label = "Por no topo: " .. m.name, kind = "shovelPick", targetGuid = m.guid, cardGuid = effect.cardGuid, many = effect.many, mustChoose = not effect.many })
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha monstro no descarte (evento nao conta).") end
        if effect.many then table.insert(opts, 1, { label = "Pronto, mais nenhum", kind = "nothing", onClose = true }) end
        return modal(color, plain(cardName) .. " — Monstro do descarte", opts)
    end
    KINDS.shovelPick = function(effect, color, cardName)
        local there = false
        for _, m in ipairs(FS4.Loots.deadMonsters()) do there = there or m.guid == effect.targetGuid end
        if not there then return KINDS.shovelMonster(effect, color, cardName) end
        FS4.TableAPI.withCard(effect.targetGuid, "MONSTER", function()
            FS4.DeckLook.whenFree("MONSTER", function()
                local card = getObjectFromGUID(effect.targetGuid)
                if not valid(card) then return end
                say("MONSTRO", plain(cardName) .. ": " .. nameOf(card, "Monstro") .. " foi para o topo", "Escolha de " .. label(color) .. ".", color)
                FS4.TableAPI.putInDeck(card, "MONSTER", false)
                if effect.many then Wait.time(function() if FS4.Loots.deadMonsters()[1] then KINDS.shovelMonster(effect, color, cardName) end end, 0.6) end
            end)
        end)
        return true
    end

    -- Chave Vermelha: "Isto nao pode ser ativado durante um ataque"
    onActivate("cade6e", function(ctx)
        if FS4.Combat.isActive() then return nothingToDo(ctx.guid, ctx.ownerColor, ctx.name, "Nao pode ser ativada durante um ataque.") end
        for _, ef in ipairs(CardEngine.markedEffects(ctx.guid, FS4.CardsDB["cade6e"].efeitos)) do
            if ef.trigger == "onActivate" then CardEngine.runEffectDef(ef, ctx.ownerColor, ctx.name) end
        end
    end)

    -- Descarga!: monstros sem ataque, ou os itens da Loja, para o fundo do baralho
    onActivate("345fa0", function(ctx)
        modal(ctx.ownerColor, ctx.name .. " — Escolha um", {
            { label = "Monstros que nao estao sendo atacados: fundo do baralho", kind = "flushMonsters", mustChoose = true },
            { label = "Itens da Loja: fundo do baralho", kind = "flushTreasures", mustChoose = true }
        })
    end)
    -- Um monstro que cobre outro forma um monte com ele: so o de cima sai, e o aviso conta o que saiu mesmo
    KINDS.flushMonsters = function(_, color, cardName)
        FS4.DeckLook.whenFree("MONSTER", function()
            local slots = {}
            for _, m in ipairs(monsterSlots()) do
                if not FS4.MonsterSlots.isAttacked(m.slotId) and FS4.MonsterSlots.withCard(m.slotId, m.guid, function(card) FS4.TableAPI.putInDeck(card, "MONSTER", true) end) then
                    table.insert(slots, m.slotId)
                end
            end
            say("MONSTRO", plain(cardName) .. ": " .. #slots .. " monstro(s) no fundo do baralho", "Escolha de " .. label(color) .. ".", color)
            Wait.time(function() for _, i in ipairs(slots) do FS4.MonsterSlots.refill(i) end end, 1)
        end)
        return true
    end
    KINDS.flushTreasures = function(_, color, cardName)
        FS4.DeckLook.whenFree("TREASURE", function()
            local n = 0
            for i = 1, 5 do
                local card = FS4.Shop.getCardInSlot(i)
                if valid(card) and card.tag == "Card" and FS4.TableAPI.putInDeck(card, "TREASURE", true) then n = n + 1 end
            end
            say("LOJA", plain(cardName) .. ": " .. n .. " item(ns) da Loja no fundo do baralho", "Escolha de " .. label(color) .. ".", color)
            Wait.time(function() FS4.Shop.refillEmptySlots("Motivo: " .. plain(cardName) .. ".", true) end, 1)
        end)
        return true
    end

    -- Descascador de Batata
    onActivate("ea787b", function(ctx)
        for _, key in ipairs({ "LOOT", "TREASURE", "MONSTER", "ROOM" }) do
            if key ~= "ROOM" or D().roomsEnabled then KINDS.millDeckPick({ deckKey = key }, ctx.ownerColor, ctx.name) end
        end
    end)

    -- Cartao de Fidelidade: depois de olhar, por um item da Loja no descarte e obrigatorio
    KINDS.mustDiscardShopItem = function(_, color, cardName)
        local opts = {}
        for i = 1, 5 do
            local card = FS4.Shop.getCardInSlot(i)
            if valid(card) then table.insert(opts, { label = "Descartar: " .. nameOf(card, "Tesouro"), kind = "discardShopCard", slotId = i, targetGuid = card.getGUID(), mustChoose = true }) end
        end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Descartar item da Loja", opts)
    end
    KINDS.discardShopCard = function(effect, color, cardName)
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if not valid(card) or card.getGUID() ~= effect.targetGuid then return KINDS.mustDiscardShopItem({}, color, cardName) end
        return FS4.Shop.discardAndReplace(effect.slotId, color)
    end

    -- ------------------------------------------------------------------------
    -- LOOT
    -- ------------------------------------------------------------------------
    -- Caixa!: qualquer numero de loots, para quem usou (tambem fora da vez)
    onActivate("b1b42e", function(ctx)
        destroySelf(ctx.guid)
        FS4.Stack.grantLootPlay(ctx.ownerColor, 99)
        say("LOOT", ctx.name .. ": " .. label(ctx.ownerColor) .. " joga loot sem limite neste turno!", ctx.name .. " destruida.", ctx.ownerColor)
        FS4.HUD.refreshAll()
    end)

    -- Bauzinho, 3-4: loot 2 e uma carta da mao volta ao topo
    KINDS.lootTwoTopOne = function(_, color, cardName)
        FS4.TableAPI.drawLootToPlayer(color, 2, function()
            Wait.time(function() CardEngine.executeEffect({ kind = "promptPutHandTopLoot", amount = 1 }, color, cardName) end, 0.8)
        end)
        return true
    end

    -- O Bau: a carta ja esta a caminho do descarte
    KINDS.theChestSoul = function(effect, color, cardName)
        return CardEngine.executeEffect({ kind = "becomeSoul", sourceCardGuid = effect.cardGuid }, color, cardName)
    end

    -- Admirador Distante: a carta dada e jogada por quem ativou, sem gastar a jogada
    onActivate("93c585", function(ctx)
        CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — Quem da uma carta de loot?", { kind = "admirerAsk" }, "chooseOtherPlayer")
    end)
    KINDS.admirerAsk = function(effect, giver, cardName)
        cardName = plain(cardName)
        local caster, opts = effect.casterColor, {}
        for _, h in ipairs(FS4.Combat.getHandLootCards(giver)) do
            table.insert(opts, { label = "Dar: " .. h.name, kind = "admirerGive", targetGuid = h.guid, casterColor = caster, mustChoose = true })
        end
        if not opts[1] then warn(caster, cardName, label(giver) .. " nao tem carta de loot.") return true end
        return modal(giver, cardName .. " — Dar uma carta a " .. label(caster), opts)
    end
    KINDS.admirerGive = function(effect, giver, cardName)
        local caster, inHand = effect.casterColor, nil
        for _, h in ipairs(FS4.Combat.getHandLootCards(giver)) do if h.guid == effect.targetGuid then inHand = h end end
        if not inHand then return KINDS.admirerAsk({ casterColor = caster }, giver, cardName) end
        local card, silenced = getObjectFromGUID(effect.targetGuid), D().silencedExceptColor
        say("LOOT", plain(cardName) .. ": " .. label(giver) .. " deu " .. inHand.name, "Carta revelada; " .. label(caster) .. " deve joga-la se puder.", caster)
        if (silenced and silenced ~= caster) or not FS4.Stack.registerLootPlay(caster) then card.deal(1, caster) return true end
        local p = FS4.Config.LOOT_PLAY_POS
        card.setPositionSmooth({ p.x, p.y or 2.6, p.z }, false, false)
        card.setRotationSmooth({ 0, 180, 0 }, false, false)
        FS4.Stack.push({ type = "LOOT", ownerColor = caster, title = inHand.name, cardGuid = effect.targetGuid, deductedLootPlay = false,
            details = "Motivo: " .. plain(cardName) .. " — nao gasta a jogada de loot." })
        return true
    end

    -- ------------------------------------------------------------------------
    -- DANO E VIDA
    -- ------------------------------------------------------------------------
    -- Pagar vida nao e sofrer dano: nenhuma prevencao vale e nada que reage a dano dispara
    function Treasures.payLife(color, n)
        if FS4.TableAPI.getLife(color) < n then return false end
        local counter = FS4.TableAPI.getPlayerCounter(color, "Vida")
        return pcall(function() counter.call("FS4_causarDanoJogador", { dano = n }) end)
    end

    -- Pata do Guppy
    onActivate("e2eef2", function(ctx)
        if not Treasures.payLife(ctx.ownerColor, 1) then return nothingToDo(ctx.guid, ctx.ownerColor, ctx.name, "Voce nao tem 1 de vida para pagar.") end
        CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — Prevenir ate 2 de dano", { kind = "preventDamage", amount = 2, mustChoose = true }, "choosePlayer")
    end)

    -- Sutia da Mamae: o proximo dano vira 1
    onActivate("c55d52", function(ctx)
        CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — O proximo dano vira 1", { kind = "reduceNextDamage" }, "choosePlayer")
    end)
    KINDS.reduceNextDamage = function(_, color, cardName)
        local d = D()
        d.reduceNextDamage[color] = (d.reduceNextDamage[color] or 0) + 1
        say("TRIGGER", plain(cardName) .. ": o proximo dano em " .. label(color) .. " vira 1", "So neste turno.", color)
        return true
    end

    -- Chapeu de Anfitriao
    KINDS.hatShield = function(_, color, cardName)
        local d = D()
        d.hatShield[color] = (d.hatShield[color] or 0) + 1
        say("TRIGGER", plain(cardName) .. ": previne o proximo 1 de dano (" .. label(color) .. ")", "Ao prevenir, causa 1 de dano a um jogador.", color)
        return true
    end

    -- Chamado por CardEngine.consumeDamagePrevention; 99 = efeito que mata, nao e dano
    function Treasures.changeDamage(color, dmg, source)
        local d = D()
        if dmg <= 0 or dmg >= 99 then return dmg end
        if CardEngine.isAround("8b2bea") and CardEngine.hasBoardGuid(color, "8b2bea") then
            say("TRIGGER", "Papai Assombrado: " .. dmg .. " de dano vira " .. (dmg + 1), label(color) .. " sofre 1 a mais.", color)
            dmg = dmg + 1
        end
        if (d.reduceNextDamage[color] or 0) > 0 then
            d.reduceNextDamage[color] = nil
            if dmg > 1 then say("TRIGGER", "Sutia da Mamae: " .. dmg .. " de dano vira 1 (" .. label(color) .. ")", "Fonte: " .. tostring(source or "efeito") .. ".", color) end
            dmg = 1
        end
        return dmg
    end
    function Treasures.hatPrevents(color, dmg, source)
        local d = D()
        if dmg <= 0 or (d.hatShield[color] or 0) <= 0 then return dmg end
        d.hatShield[color] = d.hatShield[color] - 1
        say("TRIGGER", "Chapeu de Anfitriao preveniu 1 de dano (" .. label(color) .. ")", "Fonte: " .. tostring(source or "efeito") .. ".", color)
        CardEngine.openTargetPicker(color, "Chapeu de Anfitriao — 1 de dano a um jogador", { kind = "dealDamage", amount = 1, mustChoose = true }, "choosePlayer")
        return dmg - 1
    end

    -- ------------------------------------------------------------------------
    -- JARRO DE MOSCAS, O D4, PLACEBO, NAO!
    -- ------------------------------------------------------------------------
    onActivate("3280f2", function(ctx)
        local n = FS4.CustomCards.getCounters(ctx.guid)
        if n < 1 then return nothingToDo(ctx.guid, ctx.ownerColor, ctx.name, "Nao ha ponto nela para remover.") end
        local opts = { { label = "Remover 1 ponto: Loot 1", kind = "jarSpend", amount = 1, cardGuid = ctx.guid, mustChoose = true } }
        if n >= 3 and monsterSlots()[1] then table.insert(opts, { label = "Remover 3 pontos: 1 de dano a um monstro", kind = "jarSpend", amount = 3, cardGuid = ctx.guid, mustChoose = true }) end
        if #opts == 1 then return KINDS.jarSpend(opts[1], ctx.ownerColor, ctx.name) end
        modal(ctx.ownerColor, ctx.name .. " — Remover pontos (tem " .. n .. ")", opts)
    end)
    DEFS["3280f2"].paid = nil
    KINDS.jarSpend = function(effect, color, cardName)
        if FS4.CustomCards.getCounters(effect.cardGuid) < effect.amount then return true end
        FS4.CustomCards.addCounters(effect.cardGuid, -effect.amount, plain(cardName), color)
        if effect.amount < 3 then FS4.TableAPI.drawLootToPlayer(color, 1) return true end
        return CardEngine.openTargetPicker(color, plain(cardName) .. " — 1 de dano a um monstro", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseMonster")
    end

    -- O D4: destroi todos os itens do escolhido; ele ganha um tesouro por item destruido
    onActivate("10cdb5", function(ctx)
        if not destroySelf(ctx.guid) then return end
        CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — Rerolar todos os itens de", { kind = "rerollAllOf", mustChoose = true }, "choosePlayer")
    end)
    KINDS.rerollAllOf = function(_, color, cardName)
        local picked = {}
        for i, it in ipairs(FS4.Combat.withoutCurses(FS4.Combat.getDestroyableItems(color))) do picked[i] = it.guid end
        return KINDS.rerollItemsOf({ picked = picked }, color, cardName)
    end

    -- Destroi juntos estes itens do jogador (picked = guids) e so depois da um tesouro por item destruido
    KINDS.rerollItemsOf = function(effect, color, cardName)
        local isPicked, n = {}, 0
        for _, guid in ipairs(effect.picked) do isPicked[guid] = true end
        for _, it in ipairs(FS4.Combat.getDestroyableItems(color)) do
            if isPicked[it.guid] and not CardEngine.tryInterceptDestroy(it.guid, color, it.name) then
                FS4.TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
                CardEngine.onCardDestroyed(it.guid, color, it.name)
                n = n + 1
            end
        end
        say("LOJA", plain(cardName) .. ": " .. n .. " item(ns) de " .. label(color) .. " rerolados", "Cada item destruido vira um tesouro novo.", color)
        if n > 0 then Wait.time(function() CardEngine.executeEffect({ kind = "gainTreasure", amount = n }, color, plain(cardName)) end, 0.8) end
        return true
    end

    onActivate("c44ff2", function(ctx) KINDS.copyTapAbility({ notEternal = true, cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end) -- Placebo
    onActivate("f742d4", function(ctx) KINDS.cancelOnStack({ what = "item", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)    -- NAO!
    onActivate("a46067", function(ctx) KINDS.cancelOnStack({ what = "mine", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)    -- Eu nao posso acreditar...

    -- ------------------------------------------------------------------------
    -- GANCHOS DE TURNO E MORTE
    -- ------------------------------------------------------------------------
    -- Um monstro morreu, nao importa quem o matou (Toque de Midas, Ultra Garoto de Carne, Jarro de Moscas)
    function Treasures.onAnyMonsterDeath()
        for _, c in ipairs(everyone()) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do
                for _, ef in ipairs(e.customEffects or {}) do
                    if ef.trigger == "onAnyMonsterDeath" then CardEngine.runEffectDef(CardEngine.withGuid(ef, e.realGuid), c, e.name) end
                end
            end
        end
    end

    function Treasures.onTurnEnd()
        local d = D()
        if d.planC then
            local caster = d.planC
            d.planC = nil
            for _, c in ipairs(everyone(d.activeColor)) do
                if isAlive(c) then FS4.PlayerFights.withKiller(caster, function() CardEngine.executeEffect({ kind = "killPlayer" }, c, "Plano C") end) end
            end
        end
    end

    FS4.Treasures = Treasures
end
