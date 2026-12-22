-- ============================================================================
-- 12_char_draft.lua — Sorteio individual de 3 opcoes aleatorias de Personagem
-- Cada jogador ve apenas o seu proprio modal (visibility="<Color>").
-- ============================================================================

FS4 = FS4 or {}

do
    local CharDraft = {}
    local CHAR_BAG_GUID = "1fc4e0"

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

    -- Abre (ou rerola) o modal individual de 3 personagens aleatorios para o jogador
    function CharDraft.openDraft(playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Cor invalida", "Sente em uma cor de jogador para sortear 3 personagens.")
            return false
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

        if FS4.HUD and FS4.HUD.refreshDraftForColor then
            FS4.HUD.refreshDraftForColor(playerColor)
        end
        return true
    end

    -- Escolhe 1 das 3 opcoes e coloca Personagem + Item Inicial na mesa do jogador
    function CharDraft.pickOption(playerColor, optionIndex)
        local draft = FS4.State.data.pendingDrafts and FS4.State.data.pendingDrafts[playerColor]
        if not draft or not draft.options or not draft.options[optionIndex] then
            return false
        end

        local chosen = draft.options[optionIndex]
        FS4.State.data.pendingDrafts[playerColor] = nil
        if FS4.HUD and FS4.HUD.refreshDraftForColor then
            FS4.HUD.refreshDraftForColor(playerColor)
        end

        local bag = getObjectFromGUID(CHAR_BAG_GUID)
        if not FS4.TableAPI.isValid(bag) or type(PONTOS) ~= "table" or not PONTOS[playerColor] then
            return false
        end

        local p1 = PONTOS[playerColor][1]
        local p2 = PONTOS[playerColor][2]
        local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 0

        -- Retira a carta do Personagem para o Slot 1
        pcall(function()
            bag.takeObject({
                guid = chosen.guid,
                position = { p1[1], p1[2] + 0.6, p1[3] },
                rotation = { 0, rotY, 0 },
                smooth = true
            })
        end)

        -- Retira o Item Inicial correspondente para o Slot 2 (se nao for Eden)
        if chosen.itemGUID then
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

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = FS4.Config.getPlayerLabel(playerColor) .. " escolheu " .. chosen.nome,
            reason = "Motivo: Escolhido entre 3 opcoes aleatorias (Item inicial: " .. tostring(chosen.item) .. ").",
            color = playerColor
        })
        return true
    end

    function CharDraft.closeDraft(playerColor)
        if FS4.State.data.pendingDrafts then
            FS4.State.data.pendingDrafts[playerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshDraftForColor then
            FS4.HUD.refreshDraftForColor(playerColor)
        end
    end

    FS4.CharDraft = CharDraft
end
