-- ============================================================================
-- 12_char_draft.lua — Sorteio VISUAL de 3 opcoes aleatorias de Personagem
-- Coloca as 3 cartas de Personagem + seus 3 Itens Iniciais virados para cima
-- na propria mesa do jogador (slots 1/8, 3/10, 5/12) com botao 3D "Escolher"
-- em cada carta, alem do modal individual (Sortear Outros 3 / Cancelar).
-- ============================================================================

FS4 = FS4 or {}

do
    local CharDraft = {}
    local CHAR_BAG_GUID = "1fc4e0"
    -- O script base cadastra O Perdido com o GUID trocado (bfb08b); a carta real e fbf08b.
    -- Sem isso ele nunca e sorteado nem aceito de volta na bolsa.
    if type(PERSONAGENS) == "table" and PERSONAGENS["bfb08b"] and not PERSONAGENS["fbf08b"] then
        PERSONAGENS["fbf08b"], PERSONAGENS["bfb08b"] = PERSONAGENS["bfb08b"], nil
    end
    local edenDraftByColor = {}
    local EDEN_SLOTS = { 2, 4, 6 }
    -- Controle do Draft Simultaneo de Inicio de Partida (timer de 3 minutos = 180s)
    local gameDraft = {
        active = false,
        token = 0,
        remainingSec = 0,
        players = {},
        ready = {},
        onComplete = nil
    }
    -- Slots da mesa do jogador usados para exibir as 3 opcoes lado a lado:
    -- { slotPersonagem, slotItemInicialLogoAcima }
    local PREVIEW_SLOTS = {
        { 1, 8 },
        { 3, 10 },
        { 5, 12 }
    }

    local SLOT_ORDER = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 }
    local deliverySeq = {}   -- [color] = n: um novo sorteio cancela as entregas do anterior

    local function rotYOf(color)
        return (FS4.Config.COLOR_INFO[color] and FS4.Config.COLOR_INFO[color].rotY) or 0
    end

    local function isStarter(guid)
        return (type(PERSONAGENS) == "table" and PERSONAGENS[guid] ~= nil)
            or (type(ITENS) == "table" and ITENS[guid] ~= nil)
    end

    -- Slot livre? Duas cartas no mesmo lugar viram um baralho no TTS e deixam de ser encontradas pelo GUID.
    -- ignore[guid] = true para cartas que ja estao saindo do slot.
    local function isSlotFree(color, idx, ignore)
        local pt = PONTOS[color][idx]
        if not pt then return false end
        for _, obj in ipairs(getObjects()) do
            if FS4.TableAPI.isValid(obj) and (obj.tag == "Card" or obj.tag == "Deck")
               and not (ignore and ignore[obj.getGUID()]) then
                local pos = obj.getPosition()
                if pos.y > 0.5 and FS4.TableAPI.distXZ(pos, { x = pt[1], z = pt[3] }) <= 1.6 then return false end
            end
        end
        return true
    end

    local function firstFreeSlot(color, preferred, ignore)
        if isSlotFree(color, preferred, ignore) then return preferred end
        for _, idx in ipairs(SLOT_ORDER) do
            if idx ~= preferred and isSlotFree(color, idx, ignore) then return idx end
        end
        return preferred
    end

    -- Leva a carta ao slot esteja ela na mesa, na bolsa de Personagens ou dentro de qualquer baralho/bolsa
    local function fetchCard(guid, color, slotIdx, onArrive)
        local pt = PONTOS[color][slotIdx]
        local pos = { pt[1], pt[2] + 0.6, pt[3] }
        local rot = { 0, rotYOf(color), 0 }
        local obj = getObjectFromGUID(guid)
        if FS4.TableAPI.isValid(obj) then
            pcall(function() obj.clearButtons() end)
            obj.setPositionSmooth(pos, false, false)
            obj.setRotationSmooth(rot, false, false)
            if onArrive then Wait.frames(function() onArrive(obj) end, 4) end
            return true
        end

        local containers = { getObjectFromGUID(CHAR_BAG_GUID) }
        for _, o in ipairs(getObjects()) do
            if FS4.TableAPI.isValid(o) and (o.tag == "Deck" or o.tag == "Bag") then table.insert(containers, o) end
        end
        for _, box in ipairs(containers) do
            for _, info in ipairs(box.getObjects() or {}) do
                if info.guid == guid then
                    return pcall(function()
                        box.takeObject({
                            guid = guid, position = pos, rotation = rot, smooth = true,
                            callback_function = function(spawned)
                                if onArrive then Wait.frames(function() onArrive(spawned) end, 4) end
                            end
                        })
                    end)
                end
            end
        end
        return false
    end

    -- Entrega com conferencia: se a carta nao chegou a mesa do jogador, tenta de novo e, por fim, avisa
    local function deliverCard(guid, color, preferredSlot, label, ignore, attempt)
        attempt = attempt or 1
        local seq = deliverySeq[color]
        ignore = ignore or {}
        ignore[guid] = true
        fetchCard(guid, color, firstFreeSlot(color, preferredSlot, ignore))
        Wait.time(function()
            if deliverySeq[color] ~= seq then return end
            local obj = getObjectFromGUID(guid)
            if FS4.TableAPI.isValid(obj) then
                if obj.held_by_color and obj.held_by_color ~= "" then return end
                for idx = 1, 14 do
                    local pt = PONTOS[color][idx]
                    if FS4.TableAPI.distXZ(obj.getPosition(), { x = pt[1], z = pt[3] }) <= 1.6 then return end
                end
            end
            if attempt < 3 then
                deliverCard(guid, color, preferredSlot, label, { [guid] = true }, attempt + 1)
            else
                FS4.Notifier.notify({
                    category = "AVISO",
                    title = tostring(label) .. " nao encontrado(a) para " .. FS4.Config.getPlayerLabel(color),
                    reason = "Motivo: A carta nao esta na mesa, na bolsa de Personagens nem em um baralho. Coloque-a manualmente.",
                    color = color
                })
            end
        end, 1.5)
    end

    -- Devolve a bolsa os Personagens/Itens Iniciais que ficaram na area do jogador (partida anterior,
    -- sorteio reiniciado), inclusive os que se empilharam em um baralho. Devolve quantos encontrou.
    local function returnStartersToBag(color, keep)
        local bag = getObjectFromGUID(CHAR_BAG_GUID)
        if not FS4.TableAPI.isValid(bag) or type(PONTOS) ~= "table" or not PONTOS[color] then return 0 end
        local count = 0
        local function shouldReturn(guid)
            return isStarter(guid) and not (keep and keep[guid]) and not CharDraft.isDraftCard(guid)
        end
        local found = {}
        for _, obj in ipairs(getObjects()) do
            if FS4.TableAPI.isValid(obj) and (obj.tag == "Card" or obj.tag == "Deck") then
                for idx = 1, 14 do
                    local pt = PONTOS[color][idx]
                    if pt and FS4.TableAPI.distXZ(obj.getPosition(), { x = pt[1], z = pt[3] }) <= 1.6 then
                        table.insert(found, obj)
                        break
                    end
                end
            end
        end
        for _, obj in ipairs(found) do
            if obj.tag == "Card" then
                if shouldReturn(obj.getGUID()) then
                    count = count + 1
                    pcall(function() obj.clearButtons() end)
                    pcall(function() bag.putObject(obj) end)
                end
            else
                local inside = {}
                for _, info in ipairs(obj.getObjects() or {}) do
                    if shouldReturn(info.guid) then table.insert(inside, info.guid) end
                end
                local p = obj.getPosition()
                for n, guid in ipairs(inside) do
                    count = count + 1
                    pcall(function()
                        obj.takeObject({
                            guid = guid, position = { p.x, p.y + 1.5 + n, p.z }, smooth = false,
                            callback_function = function(card) pcall(function() bag.putObject(card) end) end
                        })
                    end)
                end
            end
        end
        return count
    end

    function CharDraft.isDraftCard(guid)
        if not guid then return false end
        if FS4.State and FS4.State.data then
            for _, draft in pairs(FS4.State.data.pendingDrafts or {}) do
                if type(draft) == "table" and type(draft.options) == "table" then
                    for _, opt in ipairs(draft.options) do
                        if opt.guid == guid or opt.itemGUID == guid then
                            return true
                        end
                    end
                end
            end
        end
        for _, ed in pairs(edenDraftByColor) do
            if type(ed) == "table" then
                for _, g in ipairs(ed) do
                    if g == guid then return true end
                end
            end
        end
        return false
    end

    -- Eden: revela 3 Tesouros do topo para o jogador escolher 1 como Item Inicial Eterno!
    function CharDraft.startEdenTreasurePick(playerColor)
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then return end
        local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 180
        edenDraftByColor[playerColor] = {}
        local slots = {}
        for _, s in ipairs(EDEN_SLOTS) do if isSlotFree(playerColor, s) then table.insert(slots, s) end end
        for _, s in ipairs(SLOT_ORDER) do
            if #slots >= 3 then break end
            if s % 2 == 1 or s > 6 then
                if isSlotFree(playerColor, s) then table.insert(slots, s) end
            end
        end

        local function drawNext(idx)
            if idx > 3 then
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = "Eden: escolha 1 dos 3 Tesouros (Item Eterno)!",
                    reason = "Motivo: Veja os 3 Tesouros na sua mesa com ALT e clique em 'Eterno #1/#2/#3'. Os outros 2 voltam ao fundo do baralho.",
                    color = playerColor
                })
                return
            end
            local pt = slots[idx] and PONTOS[playerColor][slots[idx]]
            if not pt then drawNext(idx + 1) return end
            FS4.TableAPI.drawTopToPosition("TREASURE", { x = pt[1], y = pt[2] + 0.6, z = pt[3] }, { 0, rotY, 0 }, function(card)
                if FS4.TableAPI.isValid(card) then
                    local g = card.getGUID()
                    edenDraftByColor[playerColor][idx] = g
                    Wait.frames(function()
                        if FS4.TableAPI.isValid(card) then
                            pcall(function() card.clearButtons() end)
                            pcall(function()
                                card.createButton({
                                    click_function = "FS4_EDEN_Pick_" .. tostring(playerColor) .. "_" .. tostring(idx),
                                    function_owner = Global,
                                    label = "Eterno #" .. tostring(idx),
                                    tooltip = "Escolher este Tesouro como Item Inicial Eterno do Eden",
                                    position = { 0, 0.30, 1.38 },
                                    rotation = { 0, 0, 0 },
                                    width = 920,
                                    height = 270,
                                    font_size = 150,
                                    color = { 0.85, 0.62, 0.14, 0.98 },
                                    font_color = { 0.08, 0.06, 0.04 }
                                })
                            end)
                        end
                    end, 4)
                end
                Wait.time(function() drawNext(idx + 1) end, 0.20)
            end)
        end

        drawNext(1)
    end

    function CharDraft.pickEdenTreasure(playerColor, pickIdx)
        local list = edenDraftByColor[playerColor]
        if not list or not list[pickIdx] then return false end
        local chosenGuid = list[pickIdx]
        edenDraftByColor[playerColor] = nil

        local leaving = {}
        for _, g in pairs(list) do leaving[g] = true end
        local p2 = type(PONTOS) == "table" and PONTOS[playerColor] and PONTOS[playerColor][firstFreeSlot(playerColor, 2, leaving)] or nil
        local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 180
        local tDeckPos = FS4.Config.DECKS and FS4.Config.DECKS.TREASURE and FS4.Config.DECKS.TREASURE.pos or { x = -34.49, y = 1.60, z = 0.00 }

        local chosenName = "Tesouro"
        for idx, g in ipairs(list) do
            local obj = g and getObjectFromGUID(g) or nil
            if FS4.TableAPI.isValid(obj) then
                pcall(function() obj.clearButtons() end)
                if idx == pickIdx then
                    chosenName = FS4.TableAPI.getCardDisplayName(obj, "Tesouro")
                    pcall(function() obj.addTag("Eternal") end)
                    pcall(function() obj.addTag("Item") end)
                    if p2 then
                        obj.setPositionSmooth({ p2[1], p2[2] + 0.5, p2[3] }, false, false)
                        obj.setRotationSmooth({ 0, rotY, 0 }, false, false)
                    end
                else
                    -- Devolve os 2 Tesouros nao escolhidos ao baralho de Tesouros (face para baixo)
                    obj.setPositionSmooth({ tDeckPos.x, tDeckPos.y + 0.15, tDeckPos.z }, false, false)
                    obj.setRotationSmooth({ 0, 180, 180 }, false, false)
                end
            end
        end

        Wait.time(function()
            local tdeck = FS4.TableAPI.getDeckObject("TREASURE")
            if FS4.TableAPI.isValid(tdeck) and tdeck.tag == "Deck" then
                tdeck.shuffle()
            end
            if FS4.CardButtons and FS4.CardButtons.refreshAll then
                FS4.CardButtons.refreshAll()
            end
        end, 0.85)

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = FS4.Config.getPlayerLabel(playerColor) .. " (Eden) escolheu " .. chosenName .. " (Eterno)!",
            reason = "Motivo: Item Inicial Eterno do Eden posicionado no Slot 2; os outros 2 Tesouros voltaram ao baralho.",
            color = playerColor
        })
        CharDraft.markPlayerReadyInGameDraft(playerColor)
        return true
    end

    -- ========================================================================
    -- DRAFT SIMULTANEO DE INICIO DE PARTIDA (3 MINUTOS PARA TODOS ESCOLHEREM!)
    -- ========================================================================
    function CharDraft.isGameDraftActive()
        return gameDraft.active == true
    end

    function CharDraft.getGameDraftStatusText()
        if not gameDraft.active then return "" end
        local done = 0
        for _, c in ipairs(gameDraft.players) do
            if gameDraft.ready[c] then done = done + 1 end
        end
        local secs = math.max(0, math.floor(gameDraft.remainingSec or 0))
        local mm = math.floor(secs / 60)
        local ss = secs % 60
        return string.format("Tempo: %d:%02d  •  Prontos: %d/%d  (Veja as 3 cartas na mesa com ALT)", mm, ss, done, #gameDraft.players)
    end

    local function checkAllReadyAndFinish()
        if not gameDraft.active then return end
        for _, c in ipairs(gameDraft.players) do
            if not gameDraft.ready[c] then return end
        end
        local cb = gameDraft.onComplete
        gameDraft.active = false
        gameDraft.token = gameDraft.token + 1
        gameDraft.onComplete = nil
        if FS4.HUD and FS4.HUD.refreshTopBar then FS4.HUD.refreshTopBar() end
        if type(cb) == "function" then
            Wait.time(cb, 0.8)
        end
    end

    function CharDraft.markPlayerReadyInGameDraft(playerColor)
        if not gameDraft.active then return end
        gameDraft.ready[playerColor] = true
        if FS4.HUD and FS4.HUD.refreshTopBar then FS4.HUD.refreshTopBar() end
        checkAllReadyAndFinish()
    end

    local function autoPickRemainingOnTimeout()
        if not gameDraft.active then return end
        FS4.Notifier.notify({
            category = "AVISO",
            title = "Tempo esgotado (3:00)! Escolhendo aleatoriamente...",
            reason = "Motivo: Os jogadores que nao escolheram receberam Personagem (e Tesouro do Eden) aleatorios."
        })
        local anyEdenPending = false
        for _, c in ipairs(gameDraft.players) do
            if not gameDraft.ready[c] then
                local ed = edenDraftByColor[c]
                if type(ed) == "table" and #ed > 0 then
                    CharDraft.pickEdenTreasure(c, math.random(1, #ed))
                else
                    local dr = FS4.State.data.pendingDrafts and FS4.State.data.pendingDrafts[c]
                    if dr and dr.options and #dr.options > 0 then
                        local rIdx = math.random(1, #dr.options)
                        local pickedOpt = dr.options[rIdx]
                        CharDraft.pickOption(c, rIdx)
                        if pickedOpt and pickedOpt.isEden then
                            anyEdenPending = true
                        end
                    else
                        gameDraft.ready[c] = true
                    end
                end
            end
        end
        if anyEdenPending then
            -- Aguarda as 3 cartas do Eden aparecerem na mesa e escolhe 1 aleatoriamente
            Wait.time(function()
                for _, c in ipairs(gameDraft.players) do
                    local ed = edenDraftByColor[c]
                    if type(ed) == "table" and #ed > 0 then
                        CharDraft.pickEdenTreasure(c, math.random(1, #ed))
                    else
                        gameDraft.ready[c] = true
                    end
                end
                checkAllReadyAndFinish()
            end, 1.8)
        else
            checkAllReadyAndFinish()
        end
    end

    function CharDraft.startGameDraft(playersList, onCompleteCallback)
        if type(playersList) ~= "table" or #playersList == 0 then
            if type(onCompleteCallback) == "function" then onCompleteCallback() end
            return
        end
        gameDraft.token = gameDraft.token + 1
        local myToken = gameDraft.token
        gameDraft.active = true
        gameDraft.remainingSec = 180
        gameDraft.players = playersList
        gameDraft.ready = {}
        gameDraft.onComplete = onCompleteCallback

        -- Limpa a mesa de uma partida anterior: Personagens e Itens Iniciais voltam para a bolsa
        local returned = 0
        for _, c in ipairs(FS4.Config.COLORS) do
            deliverySeq[c] = (deliverySeq[c] or 0) + 1
            returned = returned + returnStartersToBag(c)
            for _, g in pairs(edenDraftByColor[c] or {}) do
                local old, tdeck = getObjectFromGUID(g), FS4.TableAPI.getDeckObject("TREASURE")
                if FS4.TableAPI.isValid(old) and FS4.TableAPI.isValid(tdeck) then
                    pcall(function() old.clearButtons() tdeck.putObject(old) end)
                end
            end
            edenDraftByColor[c] = nil
        end
        local openDelay = (returned > 0) and 0.8 or 0

        -- Abre o draft visual de 3 personagens para TODOS os jogadores (com pequeno atraso entre cores)
        for i, c in ipairs(playersList) do
            Wait.time(function()
                if gameDraft.token ~= myToken or not gameDraft.active then return end
                CharDraft.openDraft(c)
            end, openDelay + (i - 1) * 0.40)
        end

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "ESCOLHA DE PERSONAGENS (3:00) — " .. tostring(#playersList) .. " jogador(es)!",
            reason = "Motivo: Cada jogador recebeu 3 Personagens visuais na mesa. A partida inicia assim que todos escolherem (ou ao fim dos 3 minutos)."
        })
        if FS4.HUD and FS4.HUD.refreshTopBar then FS4.HUD.refreshTopBar() end

        -- Loop de contagem regressiva de 1 em 1 segundo
        local function tick()
            if gameDraft.token ~= myToken or not gameDraft.active then return end
            gameDraft.remainingSec = (gameDraft.remainingSec or 0) - 1
            if FS4.HUD and FS4.HUD.refreshTopBar then FS4.HUD.refreshTopBar() end
            if gameDraft.remainingSec <= 0 then
                autoPickRemainingOnTimeout()
            else
                Wait.time(tick, 1.0)
            end
        end
        Wait.time(tick, 1.0)
    end

    -- Devolve cartas de um draft anterior do jogador para a bolsa de Personagens (exceto o escolhido)
    local function returnDraftCardsToBag(playerColor, keepOptionIndex)
        local draft = FS4.State.data.pendingDrafts and FS4.State.data.pendingDrafts[playerColor]
        if not draft or type(draft.options) ~= "table" then return end
        local bag = getObjectFromGUID(CHAR_BAG_GUID)
        if not FS4.TableAPI.isValid(bag) then return end

        for idx, opt in ipairs(draft.options) do
            if idx ~= keepOptionIndex then
                local charObj = opt.guid and getObjectFromGUID(opt.guid) or nil
                if FS4.TableAPI.isValid(charObj) then
                    pcall(function() charObj.clearButtons() end)
                    pcall(function() bag.putObject(charObj) end)
                end
                local itemObj = opt.itemGUID and getObjectFromGUID(opt.itemGUID) or nil
                if FS4.TableAPI.isValid(itemObj) then
                    pcall(function() itemObj.clearButtons() end)
                    pcall(function() bag.putObject(itemObj) end)
                end
            end
        end
    end

    local function attachPickButton(cardObj, playerColor, optIdx)
        if not FS4.TableAPI.isValid(cardObj) then return end
        pcall(function() cardObj.clearButtons() end)
        local fnName = "FS4_DRAFT_Pick_" .. tostring(playerColor) .. "_" .. tostring(optIdx)
        pcall(function()
            cardObj.createButton({
                click_function = fnName,
                function_owner = Global,
                label = "Escolher #" .. tostring(optIdx),
                tooltip = "Clique para escolher este Personagem (os outros 2 voltam para a bolsa)",
                position = { 0, 0.30, 1.38 },
                rotation = { 0, 0, 0 },
                width = 920,
                height = 270,
                font_size = 155,
                color = { 0.16, 0.68, 0.34, 0.98 },
                font_color = { 1, 1, 1 }
            })
        end)
    end

    local function getAvailableCharacters(excludeColor)
        local bag = getObjectFromGUID(CHAR_BAG_GUID)
        if not FS4.TableAPI.isValid(bag) or type(PERSONAGENS) ~= "table" then
            return {}
        end

        -- GUIDs atualmente reservados em drafts abertos de OUTROS jogadores
        local reserved = {}
        for c, draft in pairs(FS4.State.data.pendingDrafts or {}) do
            if c ~= excludeColor and type(draft) == "table" and type(draft.options) == "table" then
                for _, opt in ipairs(draft.options) do
                    if opt.guid then reserved[opt.guid] = true end
                end
            end
        end

        local inBag = {}
        for _, obj in ipairs(bag.getObjects()) do
            inBag[obj.guid] = true
        end

        local pool = {}
        local edenAdded = false
        for guid, dados in pairs(PERSONAGENS) do
            if inBag[guid] and not reserved[guid] then
                if dados.arte then
                    if not edenAdded then
                        edenAdded = true
                        table.insert(pool, {
                            guid = guid,
                            nome = "Eden",
                            item = "Item Aleatorio (3 Tesouros)",
                            itemGUID = nil,
                            isEden = true
                        })
                    end
                else
                    table.insert(pool, {
                        guid = guid,
                        nome = dados.nome or "Personagem",
                        item = dados.item or "Item Inicial",
                        itemGUID = dados.itemGUID,
                        isEden = false
                    })
                end
            end
        end

        return pool
    end

    -- Abre (ou rerola) o sorteio VISUAL de 3 personagens na mesa do jogador
    function CharDraft.openDraft(playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Cor invalida", "Sente em uma cor de jogador para sortear 3 personagens.")
            return false
        end

        -- Se ja havia um draft aberto para esta cor, devolve as cartas antigas para a bolsa antes de sortear novas
        if FS4.State.data.pendingDrafts and FS4.State.data.pendingDrafts[playerColor] then
            returnDraftCardsToBag(playerColor, nil)
            FS4.State.data.pendingDrafts[playerColor] = nil
            Wait.time(function()
                CharDraft.openDraft(playerColor)
            end, 0.35)
            return true
        end

        local pool = getAvailableCharacters(playerColor)
        if #pool == 0 then
            FS4.Notifier.warnPlayer(playerColor, "Sem personagens disponiveis", "A bolsa de Personagens nao tem mais opcoes disponiveis.")
            return false
        end

        -- Embaralha Fisher-Yates e pega ate 3 opcoes unicas
        for i = #pool, 2, -1 do
            local j = math.random(1, i)
            pool[i], pool[j] = pool[j], pool[i]
        end

        local picks = {}
        for i = 1, math.min(3, #pool) do
            table.insert(picks, pool[i])
        end

        local draft = { playerColor = playerColor, options = picks }
        FS4.State.data.pendingDrafts[playerColor] = draft
        deliverySeq[playerColor] = (deliverySeq[playerColor] or 0) + 1

        -- Coloca as 3 opcoes (Personagem + Item Inicial) em slots LIVRES da mesa do jogador.
        -- Sem espaco, a opcao aparece so no painel e a carta vem da bolsa ao ser escolhida.
        if type(PONTOS) == "table" and PONTOS[playerColor] then
            local free = {}
            for idx = 1, 14 do free[idx] = isSlotFree(playerColor, idx) end
            local pairsToTry = { PREVIEW_SLOTS[1], PREVIEW_SLOTS[2], PREVIEW_SLOTS[3], { 2, 9 }, { 4, 11 }, { 6, 13 }, { 7, 14 } }
            for idx, opt in ipairs(picks) do
                for _, pair in ipairs(pairsToTry) do
                    if free[pair[1]] and free[pair[2]] then
                        free[pair[1]], free[pair[2]] = false, false
                        fetchCard(opt.guid, playerColor, pair[1], function(spawned)
                            if FS4.State.data.pendingDrafts[playerColor] == draft then
                                attachPickButton(spawned, playerColor, idx)
                            end
                        end)
                        if opt.itemGUID then
                            Wait.time(function()
                                -- Se o jogador ja escolheu, o item desta opcao nao deve mais sair da bolsa
                                if FS4.State.data.pendingDrafts[playerColor] == draft then
                                    fetchCard(opt.itemGUID, playerColor, pair[2])
                                end
                            end, 0.12 * idx)
                        end
                        break
                    end
                end
            end
        end

        if FS4.HUD and FS4.HUD.refreshDraftForColor then
            FS4.HUD.refreshDraftForColor(playerColor)
        end

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "3 Personagens revelados na mesa (" .. FS4.Config.getColorName(playerColor) .. ")",
            reason = "Motivo: Veja as 3 cartas (e seus Itens Iniciais acima) com ALT e clique em 'Escolher' na carta desejada.",
            color = playerColor
        })
        return true
    end

    -- Escolhe 1 das 3 opcoes: move o escolhido para Slots 1 e 2 e devolve os outros 2 para a bolsa!
    function CharDraft.pickOption(playerColor, optionIndex)
        local draft = FS4.State.data.pendingDrafts and FS4.State.data.pendingDrafts[playerColor]
        if not draft or not draft.options or not draft.options[optionIndex] then
            return false
        end

        local chosen = draft.options[optionIndex]
        -- Devolve as 2 opcoes nao escolhidas para a bolsa
        returnDraftCardsToBag(playerColor, optionIndex)

        FS4.State.data.pendingDrafts[playerColor] = nil
        if FS4.HUD and FS4.HUD.refreshDraftForColor then
            FS4.HUD.refreshDraftForColor(playerColor)
        end

        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then
            return false
        end

        -- Personagem anterior (sorteio refeito no meio da partida) volta para a bolsa com seu item
        local moving = { [chosen.guid] = true }
        if chosen.itemGUID then moving[chosen.itemGUID] = true end
        returnStartersToBag(playerColor, moving)
        for _, opt in ipairs(draft.options) do
            moving[opt.guid] = true
            if opt.itemGUID then moving[opt.itemGUID] = true end
        end
        deliverySeq[playerColor] = (deliverySeq[playerColor] or 0) + 1

        -- Personagem no Slot 1 e Item Inicial no Slot 2 (ou escolha de 3 Tesouros se for Eden!)
        local charObj = getObjectFromGUID(chosen.guid)
        if FS4.TableAPI.isValid(charObj) then pcall(function() charObj.clearButtons() end) end
        deliverCard(chosen.guid, playerColor, 1, chosen.nome, moving)
        if chosen.isEden then
            Wait.time(function()
                CharDraft.startEdenTreasurePick(playerColor)
            end, 0.45)
        elseif chosen.itemGUID then
            deliverCard(chosen.itemGUID, playerColor, 2, chosen.item, moving)
        end

        -- Atualiza botoes 3D normais (Pagos / Pts) e o menu de clique direito nas cartas escolhidas
        Wait.time(function()
            if FS4.CardButtons and FS4.CardButtons.refreshAll then
                FS4.CardButtons.refreshAll()
            end
        end, 0.75)

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = FS4.Config.getPlayerLabel(playerColor) .. " escolheu " .. chosen.nome,
            reason = "Motivo: Escolhido entre 3 opcoes visuais (Item inicial: " .. tostring(chosen.item) .. "). Os outros 2 voltaram para a bolsa.",
            color = playerColor
        })
        -- Se NAO for Eden, ja marca como pronto no draft de inicio de partida (Eden so fica pronto apos escolher o Tesouro!)
        if not chosen.isEden then
            CharDraft.markPlayerReadyInGameDraft(playerColor)
        end
        return true
    end

    function CharDraft.closeDraft(playerColor)
        returnDraftCardsToBag(playerColor, nil)
        if FS4.State.data.pendingDrafts then
            FS4.State.data.pendingDrafts[playerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshDraftForColor then
            FS4.HUD.refreshDraftForColor(playerColor)
        end
    end

    FS4.CharDraft = CharDraft
end

-- Callbacks globais dos botoes 3D "Escolher #1/#2/#3" e "Eterno #1/#2/#3" (Eden) diretamente nas cartas
for _, _c in ipairs({ "Red", "Blue", "Green", "Yellow", "Teal", "Orange" }) do
    for _i = 1, 3 do
        local col, idx = _c, _i
        _G["FS4_DRAFT_Pick_" .. col .. "_" .. tostring(idx)] = function(obj, clickerColor)
            if FS4 and FS4.CharDraft then
                FS4.CharDraft.pickOption(col, idx)
            end
        end
        _G["FS4_EDEN_Pick_" .. col .. "_" .. tostring(idx)] = function(obj, clickerColor)
            if FS4 and FS4.CharDraft then
                FS4.CharDraft.pickEdenTreasure(col, idx)
            end
        end
    end
end
