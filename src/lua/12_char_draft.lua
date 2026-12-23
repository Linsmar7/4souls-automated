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
    -- Slots da mesa do jogador usados para exibir as 3 opcoes lado a lado:
    -- { slotPersonagem, slotItemInicialLogoAcima }
    local PREVIEW_SLOTS = {
        { 1, 8 },
        { 3, 10 },
        { 5, 12 }
    }

    function CharDraft.isDraftCard(guid)
        if not guid or not FS4.State or not FS4.State.data then return false end
        for _, draft in pairs(FS4.State.data.pendingDrafts or {}) do
            if type(draft) == "table" and type(draft.options) == "table" then
                for _, opt in ipairs(draft.options) do
                    if opt.guid == guid or opt.itemGUID == guid then
                        return true
                    end
                end
            end
        end
        return false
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

        -- Move o Item Inicial correspondente para o Slot 2 (se nao for Eden)
        if chosen.itemGUID then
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

-- Callbacks globais dos botoes 3D "Escolher #1/#2/#3" diretamente nas cartas da mesa
for _, _c in ipairs({ "Red", "Blue", "Green", "Yellow", "Teal", "Orange" }) do
    for _i = 1, 3 do
        local col, idx = _c, _i
        _G["FS4_DRAFT_Pick_" .. col .. "_" .. tostring(idx)] = function(obj, clickerColor)
            if FS4 and FS4.CharDraft then
                FS4.CharDraft.pickOption(col, idx)
            end
        end
    end
end
