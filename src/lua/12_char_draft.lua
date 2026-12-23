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
            local pt = PONTOS[playerColor][EDEN_SLOTS[idx]]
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

        local p2 = type(PONTOS) == "table" and PONTOS[playerColor] and PONTOS[playerColor][2] or nil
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

        -- Abre o draft visual de 3 personagens para TODOS os jogadores (com pequeno atraso entre cores)
        for i, c in ipairs(playersList) do
            Wait.time(function()
                if gameDraft.token ~= myToken or not gameDraft.active then return end
                CharDraft.openDraft(c)
            end, (i - 1) * 0.40)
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

        FS4.State.data.pendingDrafts[playerColor] = {
            playerColor = playerColor,
            options = picks
        }

        -- Retira fisicamente as 3 cartas de Personagem + seus Itens Iniciais na mesa do jogador!
        local bag = getObjectFromGUID(CHAR_BAG_GUID)
        local pts = type(PONTOS) == "table" and PONTOS[playerColor] or nil
        local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 0

        if FS4.TableAPI.isValid(bag) and pts then
            for idx, opt in ipairs(picks) do
                local pair = PREVIEW_SLOTS[idx]
                local charPt = pair and pts[pair[1]]
                local itemPt = pair and pts[pair[2]]

                if charPt and opt.guid then
                    pcall(function()
                        bag.takeObject({
                            guid = opt.guid,
                            position = { charPt[1], charPt[2] + 0.65, charPt[3] },
                            rotation = { 0, rotY, 0 },
                            smooth = true,
                            callback_function = function(spawned)
                                Wait.frames(function()
                                    attachPickButton(spawned, playerColor, idx)
                                end, 4)
                            end
                        })
                    end)
                end

                if itemPt and opt.itemGUID then
                    Wait.time(function()
                        if FS4.TableAPI.isValid(bag) then
                            pcall(function()
                                bag.takeObject({
                                    guid = opt.itemGUID,
                                    position = { itemPt[1], itemPt[2] + 0.65, itemPt[3] },
                                    rotation = { 0, rotY, 0 },
                                    smooth = true
                                })
                            end)
                        end
                    end, 0.12 * idx)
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

        local bag = getObjectFromGUID(CHAR_BAG_GUID)
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then
            return false
        end

        local p1 = PONTOS[playerColor][1]
        local p2 = PONTOS[playerColor][2]
        local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 0

        -- Move a carta do Personagem escolhido (ja na mesa) para o Slot 1 e limpa botao de draft
        local charObj = chosen.guid and getObjectFromGUID(chosen.guid) or nil
        if FS4.TableAPI.isValid(charObj) then
            pcall(function() charObj.clearButtons() end)
            charObj.setPositionSmooth({ p1[1], p1[2] + 0.5, p1[3] }, false, false)
            charObj.setRotationSmooth({ 0, rotY, 0 }, false, false)
        elseif FS4.TableAPI.isValid(bag) and chosen.guid then
            pcall(function()
                bag.takeObject({
                    guid = chosen.guid,
                    position = { p1[1], p1[2] + 0.6, p1[3] },
                    rotation = { 0, rotY, 0 },
                    smooth = true
                })
            end)
        end

        -- Move o Item Inicial correspondente para o Slot 2 (ou abre escolha de 3 Tesouros se for Eden!)
        if chosen.isEden then
            Wait.time(function()
                CharDraft.startEdenTreasurePick(playerColor)
            end, 0.45)
        elseif chosen.itemGUID then
            local itemObj = getObjectFromGUID(chosen.itemGUID)
            if FS4.TableAPI.isValid(itemObj) then
                pcall(function() itemObj.clearButtons() end)
                itemObj.setPositionSmooth({ p2[1], p2[2] + 0.5, p2[3] }, false, false)
                itemObj.setRotationSmooth({ 0, rotY, 0 }, false, false)
            elseif FS4.TableAPI.isValid(bag) then
                Wait.time(function()
                    if FS4.TableAPI.isValid(bag) then
                        pcall(function()
                            bag.takeObject({
                                guid = chosen.itemGUID,
                                position = { p2[1], p2[2] + 0.6, p2[3] },
                                rotation = { 0, rotY, 0 },
                                smooth = true
                            })
                        end)
                    end
                end, 0.25)
            end
        end

        -- Atualiza botoes 3D normais ('Ativar' / Pagos) nas cartas escolhidas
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
