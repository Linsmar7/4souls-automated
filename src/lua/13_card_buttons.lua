-- ============================================================================
-- 13_card_buttons.lua — Sistema Unificado de Ativacao Intencional nas Cartas!
-- • Cartas Ativas (Personagens / Itens ↷) NAO tem botao em cima (cobria o texto):
--   girar a carta 90° com Q/E ativa e empilha o efeito na Pilha. O clique
--   direito ("Ativar efeito") faz o mesmo.
-- • Cartas Pagas ($) e Salas Pagas ganham botoes 3D com o custo real ($3c,
--   -1 Vida, Desc. Loot, -2 Pts, Destruir), cobram o custo e empilham!
-- • Cartas com Contadores mostram badge "Pts: N" clicavel direto na carta!
-- • Cartas de Loot na mao ganham menu de clique direito: "▶ Jogar na Pilha"!
-- ============================================================================

FS4 = FS4 or {}

do
    local CardButtons = {}
    local contextAttached = {}
    local activateAttached = {}
    local lastActivation = {} -- [guid] = Time.time: evita ativar duas vezes no mesmo giro

    local function isCardTapped(obj, ownerColor)
        local baseRot = (FS4.Config.COLOR_INFO[ownerColor] and FS4.Config.COLOR_INFO[ownerColor].rotY) or 0
        local curY = obj.getRotation().y or 0
        local diff = math.abs((curY - baseRot) % 360)
        if diff > 180 then diff = 360 - diff end
        return diff >= 55
    end

    CardButtons.isCardTapped = isCardTapped

    -- Encontra o dono de uma carta nos slots 1..14 da mesa (ou nil se for Sala)
    function CardButtons.findCardOwner(obj)
        if not FS4.TableAPI.isValid(obj) then return nil, nil end
        local pos = obj.getPosition()
        if type(PONTOS) == "table" then
            for _, pColor in ipairs(FS4.Config.COLORS) do
                local pts = PONTOS[pColor]
                if pts then
                    for idx = 1, 14 do
                        local pt = pts[idx]
                        if pt and FS4.TableAPI.distXZ(pos, { x = pt[1], z = pt[3] }) <= 1.45 then
                            return pColor, idx
                        end
                    end
                end
            end
        end
        local roomCfg = FS4.Config.DECKS and FS4.Config.DECKS.ROOM
        if roomCfg and roomCfg.slotPos and FS4.TableAPI.distXZ(pos, roomCfg.slotPos) <= 2.2 then
            return "ROOM", 0
        end
        return nil, nil
    end

    local function hasOnActivateEffect(db)
        if not db or type(db.efeitos) ~= "table" then return false end
        for _, ef in ipairs(db.efeitos) do
            if ef.trigger == "onActivate" then return true end
        end
        return false
    end

    -- Carta com habilidade ↷ (Personagem, item ativo ou efeito onActivate)?
    local function isActivatable(guid)
        if FS4.StarterItems.isReborn(guid) then return false end -- verso da Anima Sola: nao tem ↷
        guid = FS4.CardEngine.ruleGuid(guid)
        local db = FS4.CardsDB and FS4.CardsDB[guid] or nil
        local cdef = FS4.CustomCards and FS4.CustomCards.DEFS and FS4.CustomCards.DEFS[guid] or nil
        return (type(PERSONAGENS) == "table" and PERSONAGENS[guid] ~= nil)
            or (db ~= nil and (db.tipo == "PERSONAGEM" or db.subtipo == "ATIVO"))
            or (cdef ~= nil and cdef.active == true)
            or hasOnActivateEffect(db)
    end

    CardButtons.isActivatable = isActivatable

    local function isItem(guid)
        if type(PERSONAGENS) == "table" and PERSONAGENS[guid] then return false end
        guid = FS4.CardEngine.ruleGuid(guid)
        local db = FS4.CardsDB and FS4.CardsDB[guid] or nil
        return db == nil or (db.tipo ~= "PERSONAGEM" and db.tipo ~= "SALA" and db.tipo ~= "MALDICAO")
    end

    local function angleFromUpright(spin, ownerColor)
        local base = (FS4.Config.COLOR_INFO[ownerColor] and FS4.Config.COLOR_INFO[ownerColor].rotY) or 0
        local diff = math.abs((spin - base) % 360)
        return diff > 180 and 360 - diff or diff
    end

    -- Um jogador girou a carta: ao passar de em pe para deitada (90°, para qualquer lado), ativa.
    -- Recarregar (voltar a ficar em pe) e giros feitos pelo proprio mod nao ativam nada.
    function CardButtons.onPlayerRotated(obj, spin, oldSpin, playerColor)
        if not FS4.State.data.started or not playerColor or playerColor == "" then return end
        if not tonumber(spin) or not tonumber(oldSpin) then return end
        if obj.held_by_color and obj.held_by_color ~= "" then return end
        local guid = obj.getGUID()
        if not isActivatable(guid) then return end
        local owner = CardButtons.findCardOwner(obj)
        if not FS4.Config.isValidPlayerColor(owner) then return end
        local now = angleFromUpright(spin, owner)
        if angleFromUpright(oldSpin, owner) >= 70 or now < 70 or now > 110 then return end
        CardButtons.handleActivateClick(obj, playerColor, true)
    end

    -- Menu de clique direito da carta. mode = o que ele faz (uma copia pode trocar de habilidade).
    -- Compara o objeto, nao so o GUID: ao sair de um baralho/bolsa a carta e recriada sem o menu
    local function setMenu(card, mode, label, action)
        local guid = card.getGUID()
        local now = activateAttached[guid]
        if now and now.card == card and now.mode == mode then return end
        activateAttached[guid] = { card = card, mode = mode }
        pcall(function()
            card.clearContextMenu()
            card.addContextMenuItem(label, action)
        end)
    end

    -- A copia virou item passivo (ou a carta deixou de ser copia): "Ativar efeito" sai do menu
    local function dropActivateMenu(card)
        local now = activateAttached[card.getGUID()]
        if not now or now.card ~= card or now.mode ~= "activate" then return end
        activateAttached[card.getGUID()] = nil
        pcall(function() card.clearContextMenu() end)
    end

    -- Atualiza os botoes 3D de UMA carta especifica na mesa ou na Sala ativa
    function CardButtons.refreshCard(obj, ownerColor)
        if not FS4.TableAPI.isValid(obj) or obj.tag ~= "Card" then return end
        local guid = obj.getGUID()
        if FS4.CharDraft and FS4.CharDraft.isDraftCard and FS4.CharDraft.isDraftCard(guid) then
            return
        end
        local rule = FS4.CardEngine.ruleGuid(guid) -- a de outro item, se esta carta e uma copia
        local db = FS4.CardsDB and FS4.CardsDB[rule] or nil
        local cdef = FS4.CustomCards and FS4.CustomCards.DEFS and FS4.CustomCards.DEFS[rule] or nil

        if not ownerColor then
            ownerColor = CardButtons.findCardOwner(obj)
        end
        if not ownerColor then return end

        local isRoom = (ownerColor == "ROOM")
        local isActive = (not isRoom) and isActivatable(guid)
        local paidList = (cdef and type(cdef.paid) == "table") and cdef.paid or nil
        local hasCounters = (cdef and cdef.hasCounters == true)

        if FS4.TreasuresExtra and FS4.TreasuresExtra.isAttackableItem(guid) then CardButtons.attachAttackContextMenu(obj, "▶ Atacar este item") end
        if isRoom and FS4.Rooms.isAttackable(guid) then CardButtons.attachAttackContextMenu(obj, "▶ Atacar " .. db.nome) end

        -- Se a carta e puramente passiva sem contadores nem botoes pagos, limpa eventuais botoes
        if rule == "1d3fb3" and not isRoom then CardButtons.attachPeekTreasureMenu(obj) end
        if not isRoom then FS4.CardEngine.refreshCopyNote(obj) end
        if not isActive then dropActivateMenu(obj) end
        if not isActive and not paidList and not hasCounters then
            pcall(function() obj.clearButtons() end)
            return
        end

        pcall(function() obj.clearButtons() end)

        -- 1) Badge de Pontos/Contadores no canto superior direito da carta
        if hasCounters then
            local pts = FS4.CustomCards.getCounters(guid)
            local level = cdef.hasLevels -- marcador de nivel: no vao acima da carta, sem cobrir o texto
            pcall(function()
                obj.createButton({
                    click_function = "FS4_CB_CounterClick",
                    function_owner = Global,
                    label = (level and "Nv" or "Pts") .. ": " .. tostring(pts),
                    tooltip = "Clique esquerdo: +1 Ponto | Clique direito: -1 Ponto",
                    position = level and { 0, 0.28, -1.73 } or { 0.58, 0.28, -1.18 },
                    rotation = { 0, 0, 0 },
                    width = 560,
                    height = level and 170 or 220,
                    font_size = 130,
                    color = { 0.42, 0.24, 0.65, 0.96 },
                    font_color = { 1, 1, 1 }
                })
            end)
        end

        if isActive then CardButtons.attachActivateContextMenu(obj) end

        -- 2) Botoes na borda inferior da carta (so habilidades Pagas $)
        local btns = {}
        if paidList then
            for i = 1, math.min(3, #paidList) do
                local p = paidList[i]
                table.insert(btns, {
                    fn = "FS4_CB_Pay" .. tostring(i),
                    label = p.label or ("Pagar #" .. tostring(i)),
                    tip = "Habilidade Paga ($): " .. tostring(p.desc or p.label),
                    color = { 0.18, 0.52, 0.78, 0.96 },
                    fcolor = { 1, 1, 1 }
                })
            end
        end

        local count = #btns
        if count == 0 then return end
        local zPos = isRoom and 0.92 or 1.32
        local totalW = (count == 1) and 920 or ((count == 2) and 560 or 410)
        local fSize = (count == 1) and 155 or ((count == 2) and 115 or 95)
        local spacing = (count == 2) and 0.58 or ((count == 3) and 0.84 or 0)

        for i, b in ipairs(btns) do
            local xPos = 0
            if count == 2 then
                xPos = (i == 1) and -spacing or spacing
            elseif count == 3 then
                xPos = (i - 2) * spacing
            end
            pcall(function()
                obj.createButton({
                    click_function = b.fn,
                    function_owner = Global,
                    label = b.label,
                    tooltip = b.tip,
                    position = { xPos, 0.28, zPos },
                    rotation = { 0, 0, 0 },
                    width = totalW,
                    height = 250,
                    font_size = fSize,
                    color = b.color,
                    font_color = b.fcolor
                })
            end)
        end
    end

    function CardButtons.refreshCardByGuid(guid)
        local obj = guid and getObjectFromGUID(guid) or nil
        if FS4.TableAPI.isValid(obj) then
            CardButtons.refreshCard(obj, nil)
        end
    end

    -- Efeito automatico de Personagens/Itens ativos pelo clique direito, sem cobrir a carta
    function CardButtons.attachActivateContextMenu(card)
        setMenu(card, "activate", "▶ Ativar efeito", function(playerColor)
            CardButtons.handleActivateClick(card, playerColor)
        end)
    end

    -- Itens e Salas que podem ser atacados (Saco de Pancadas, Gus): ataque pelo clique direito
    function CardButtons.attachAttackContextMenu(card, label)
        local guid = card.getGUID()
        setMenu(card, "attack", label, function(playerColor)
            if FS4.TurnEngine.canAct(playerColor, FS4.State.data.activeColor) then
                FS4.Combat.startItemAttack(guid, FS4.State.data.activeColor)
            end
        end)
    end

    -- Ha Opcoes: no seu turno, o dono pode olhar o topo dos Tesouros quando quiser
    function CardButtons.attachPeekTreasureMenu(card)
        setMenu(card, "peek", "▶ Olhar topo de Tesouros", function(playerColor)
            local owner = CardButtons.findCardOwner(card)
            if owner ~= playerColor or FS4.State.data.activeColor ~= owner then
                FS4.Notifier.warnPlayer(playerColor, "Ainda nao", "So o dono da carta, durante o proprio turno.")
                return
            end
            FS4.CardEngine.executeEffect({ kind = "lookDeck", deckKey = "TREASURE", amount = 1, look = "view" }, owner, "Ha Opcoes")
        end)
    end

    -- Adiciona opcao "▶ Jogar na Pilha" no menu de clique direito de cartas de Loot na mao
    function CardButtons.attachLootContextMenu(card)
        if not FS4.TableAPI.isValid(card) or card.tag ~= "Card" then return end
        local guid = card.getGUID()
        if contextAttached[guid] then return end
        local db = FS4.CardsDB and FS4.CardsDB[guid] or nil
        if db and db.tipo ~= "LOOT" then return end
        contextAttached[guid] = true
        pcall(function()
            card.addContextMenuItem("▶ Jogar na Pilha", function(playerColor)
                CardButtons.playLootFromHand(card, playerColor)
            end)
        end)
    end

    function CardButtons.playLootFromHand(card, playerColor)
        if not FS4.TableAPI.isValid(card) then return end
        if not FS4.Config.isValidPlayerColor(playerColor) then return end
        local silenced = FS4.State.data.silencedExceptColor
        if silenced and silenced ~= playerColor then
            FS4.Notifier.warnPlayer(playerColor, "Silenciado!", "Cartao de Saida da Cadeia impede jogar loots neste turno.")
            return
        end
        if not FS4.Stack.canPlayLoot(playerColor) then return FS4.Stack.refuseLoot(playerColor, card) end
        if not FS4.Stack.registerLootPlay(playerColor) then return end
        local guid = card.getGUID()
        local cardName = FS4.TableAPI.getCardDisplayName(card, "Carta de Loot")
        -- Move a carta da mao direto para a Zona da Pilha e empilha!
        card.setVelocity({ 0, 0, 0 })
        card.setAngularVelocity({ 0, 0, 0 })
        local zone = FS4.Config.LOOT_PLAY_POS
        card.setPosition({ zone.x, 2.6, zone.z })
        card.setRotation({ 0, 180, 0 })

        local deducted = FS4.Stack.spendLootPlay(playerColor)
        FS4.Stack.push({
            type = "LOOT",
            ownerColor = playerColor,
            title = cardName,
            details = "Motivo: " .. FS4.Config.getPlayerLabel(playerColor) .. " jogou " .. cardName .. " na Pilha.",
            cardGuid = guid,
            deductedLootPlay = deducted
        })
    end

    local function refreshEverything()
        -- Atualiza cartas nas mesas dos 6 jogadores
        for _, pColor in ipairs(FS4.Config.COLORS) do
            if type(PONTOS) == "table" and PONTOS[pColor] then
                for idx = 1, 14 do
                    local pt = PONTOS[pColor][idx]
                    if pt then
                        local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                        if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                            CardButtons.refreshCard(obj, pColor)
                        end
                    end
                end
            end
            -- Loots agora sao jogados soltando diretamente no campo de Descarte de Loots na mesa!
        end
        -- Atualiza Sala ativa (para Salas Pagas!)
        if FS4.Rooms and FS4.Rooms.getActiveRoomCard then
            local rCard = FS4.Rooms.getActiveRoomCard()
            if FS4.TableAPI.isValid(rCard) and rCard.tag == "Card" then
                CardButtons.refreshCard(rCard, "ROOM")
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- EXECUCAO INTENCIONAL: ATIVAR (↷) E PAGAR ($) -> EMPILHA NA PILHA!
    -- ------------------------------------------------------------------------
    function CardButtons.refreshAll()
        if FS4.TreasuresExtra and FS4.TreasuresExtra.syncLifeBonus then FS4.TreasuresExtra.syncLifeBonus() end
        FS4.TableAPI.withScanCache(refreshEverything)
    end

    -- alreadyRotated: o proprio jogador ja girou a carta (nao gira de novo nem recusa por estar virada)
    function CardButtons.handleActivateClick(obj, clickerColor, alreadyRotated)
        if not FS4.TableAPI.isValid(obj) or not isActivatable(obj.getGUID()) then return end
        local last = lastActivation[obj.getGUID()]
        if last and (Time.time or 0) - last < 1 then return end
        local ownerColor = CardButtons.findCardOwner(obj)
        if not FS4.Config.isValidPlayerColor(ownerColor) then
            ownerColor = FS4.Config.isValidPlayerColor(clickerColor) and clickerColor or FS4.State.data.activeColor
        end
        if not FS4.Config.isValidPlayerColor(ownerColor) then return end

        local silenced = FS4.State.data.silencedExceptColor
        if silenced and silenced ~= ownerColor and isItem(obj.getGUID()) then -- personagem nao e item
            FS4.Notifier.warnPlayer(clickerColor, "Silenciado!", "Cartao de Saida da Cadeia impede ativar itens neste turno.")
            return
        end

        if not alreadyRotated and isCardTapped(obj, ownerColor) then
            FS4.Notifier.warnPlayer(clickerColor, "Carta ja virada", "Esta carta ja foi ativada (recarrega no inicio do turno).")
            return
        end

        -- Sala Sombra da Fome (57a51f): maximo 1 habilidade ativada por turno!
        if FS4.Rooms and FS4.Rooms.getActiveRule then
            local rRule = FS4.Rooms.getActiveRule()
            if rRule and rRule.max1ActAnd1Loot then
                FS4.State.data.activationsByColorThisTurn = FS4.State.data.activationsByColorThisTurn or {}
                if (FS4.State.data.activationsByColorThisTurn[ownerColor] or 0) >= 1 then
                    FS4.Notifier.warnPlayer(clickerColor, "Sombra da Fome", "Jogadores nao podem ativar mais de 1 habilidade por turno!")
                    return
                end
                FS4.State.data.activationsByColorThisTurn[ownerColor] = (FS4.State.data.activationsByColorThisTurn[ownerColor] or 0) + 1
            end
        end

        -- Vira a carta 90 graus automaticamente
        local baseRot = (FS4.Config.COLOR_INFO[ownerColor] and FS4.Config.COLOR_INFO[ownerColor].rotY) or 0
        lastActivation[obj.getGUID()] = Time.time or 0
        if not alreadyRotated then obj.setRotationSmooth({ 0, baseRot + 90, FS4.TableAPI.sideZ(obj) }, false, false) end
        Wait.time(function() CardButtons.refreshCard(obj, ownerColor) end, 0.35)

        local guid = obj.getGUID()
        if FS4.CharDraft and FS4.CharDraft.isDraftCard and FS4.CharDraft.isDraftCard(guid) then
            return
        end
        local cardName = FS4.TableAPI.getCardDisplayName(obj, "Item")

        -- Sala Choque Estatico (59d77c): ao ativar item, sofre 1 dano
        if FS4.Rooms and FS4.Rooms.getActiveRule then
            local rRule, rName = FS4.Rooms.getActiveRule()
            if rRule and rRule.onItemActivatedDamage then
                FS4.CardEngine.dealNonCombatDamageToPlayer(ownerColor, rRule.onItemActivatedDamage, "Sala: " .. tostring(rName))
            end
        end
        if isItem(guid) then FS4.MonstersExtra.onItemActivated(ownerColor) end
        -- Trigger Controle Quebrado (se nao for o personagem)
        if not (type(PERSONAGENS) == "table" and PERSONAGENS[guid]) and FS4.CardEngine and FS4.CardEngine.onItemActivated then
            FS4.CardEngine.onItemActivated(ownerColor, obj)
        end

        -- Empilha a ativacao na Pilha LIFO! So executa ao resolver!
        FS4.Stack.push({
            type = "HABILIDADE",
            ownerColor = ownerColor,
            title = "Ativar: " .. cardName,
            details = "Motivo: " .. FS4.Config.getPlayerLabel(ownerColor) .. " ativou " .. cardName .. ".",
            cardGuid = guid,
            effect = {
                kind = "resolveCardActivation",
                cardGuid = guid,
                ruleGuid = FS4.CardEngine.ruleGuid(guid),
                targetColor = ownerColor
            }
        })
    end

    -- A habilidade ja paga desta carta ainda esta na Pilha ou com a janela aberta?
    local function isPaidPending(guid)
        local d = FS4.State.data
        for _, item in ipairs(d.stack) do
            if item.effect and item.effect.kind == "resolvePaidAbility" and item.effect.cardGuid == guid then return true end
        end
        for _, color in ipairs(FS4.Config.COLORS) do
            local windows = { d.pendingChoices[color] }
            for _, w in ipairs(d.pendingChoiceQueue[color] or {}) do table.insert(windows, w) end
            for _, w in ipairs(windows) do
                if w.choices[1] and w.choices[1].kind == "transferCardGuidToPlayer" and w.choices[1].targetGuid == guid then return true end
            end
        end
        return false
    end

    function CardButtons.handlePayClick(obj, clickerColor, payIndex)
        if not FS4.TableAPI.isValid(obj) then return end
        local guid = obj.getGUID()
        if FS4.CharDraft and FS4.CharDraft.isDraftCard and FS4.CharDraft.isDraftCard(guid) then
            return
        end
        local cdef = FS4.CustomCards and FS4.CustomCards.DEFS and FS4.CustomCards.DEFS[FS4.CardEngine.ruleGuid(guid)] or nil
        if not cdef or not cdef.paid or not cdef.paid[payIndex] then return end

        local pDef = cdef.paid[payIndex]
        local ownerColor = CardButtons.findCardOwner(obj)
        if ownerColor == "ROOM" or not FS4.Config.isValidPlayerColor(ownerColor) then
            ownerColor = FS4.Config.isValidPlayerColor(clickerColor) and clickerColor or FS4.State.data.activeColor
        end
        if not FS4.Config.isValidPlayerColor(ownerColor) then return end

        local cardName = FS4.TableAPI.getCardDisplayName(obj, "Carta")
        if pDef.oneAtATime and isPaidPending(guid) then
            FS4.Notifier.warnPlayer(clickerColor, "Ja foi pago", "Resolva primeiro o que voce ja pagou em " .. cardName .. ".")
            return
        end
        local silenced = FS4.State.data.silencedExceptColor
        if silenced and silenced ~= ownerColor and isItem(guid) then
            FS4.Notifier.warnPlayer(clickerColor, "Silenciado!", "Cartao de Saida da Cadeia impede ativar itens neste turno.")
            return
        end
        local costType = pDef.costType
        local cost = tonumber(pDef.cost) or 1
        -- A habilidade teria efeito agora? Senao, avisa antes de cobrar
        local refusal = pDef.refuse and pDef.refuse({ guid = guid, ownerColor = ownerColor, name = cardName })
        if not refusal and costType == "destroySelf" and FS4.Combat.isEternal(obj) then refusal = "Um item eterno nao pode ser destruido." end
        if refusal then
            FS4.Notifier.warnPlayer(FS4.Config.isValidPlayerColor(clickerColor) and clickerColor or ownerColor, cardName .. ": nada foi pago", refusal)
            return
        end

        -- 1) Valida e cobra o custo
        if costType == "coins" then
            cost = FS4.Treasures.activationCost(ownerColor, cost, isItem(guid))
            local cur = FS4.TableAPI.getCoins(ownerColor)
            if cur < cost then
                FS4.Notifier.warnPlayer(ownerColor, "Moedas insuficientes", "Precisa de " .. tostring(cost) .. "c (voce tem " .. tostring(cur) .. "c).")
                return
            end
            FS4.TableAPI.changeCoins(ownerColor, -cost)
        elseif costType == "life" then
            if FS4.TableAPI.getLife(ownerColor) <= 0 then
                FS4.Notifier.warnPlayer(ownerColor, "Sem vida", "Voce nao tem vida para pagar este custo.")
                return
            end
            FS4.CardEngine.dealNonCombatDamageToPlayer(ownerColor, cost, cardName)
        elseif costType == "counters" then
            local cur = FS4.CustomCards.getCounters(guid)
            if cur < cost then
                FS4.Notifier.warnPlayer(ownerColor, "Pontos insuficientes", cardName .. " tem " .. tostring(cur) .. " pt(s) e precisa de " .. tostring(cost) .. ".")
                return
            end
            FS4.CustomCards.addCounters(guid, -cost, cardName, ownerColor)
        elseif costType == "discardLoot" then
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(ownerColor) or {}
            if #hand < cost then
                FS4.Notifier.warnPlayer(ownerColor, "Sem Loot na mao", "Voce precisa ter ao menos " .. tostring(cost) .. " carta de Loot na mao.")
                return
            end
            -- So empilha a habilidade depois que o jogador escolher o que descartar
            FS4.CardEngine.executeEffect({ kind = "forceDiscardLoot", amount = cost, isCost = true, after = { kind = "paidAbilityReady", cardGuid = guid, ruleGuid = FS4.CardEngine.ruleGuid(guid), payIndex = payIndex } }, ownerColor, cardName)
            return
        elseif costType == "destroySelf" then
            if FS4.TableAPI.isValid(obj) then
                FS4.TableAPI.discardCard(obj, "TREASURE", false)
            end
        end

        CardButtons.pushPaidAbility(guid, FS4.CardEngine.ruleGuid(guid), payIndex, ownerColor, cardName)
    end

    -- 2) Custo pago: empilha a habilidade na Pilha
    function CardButtons.pushPaidAbility(guid, ruleGuid, payIndex, ownerColor, cardName)
        local pDef = FS4.CustomCards.DEFS[ruleGuid].paid[payIndex]
        if isItem(guid) then FS4.MonstersExtra.onItemActivated(ownerColor) end
        FS4.Stack.push({
            type = "HABILIDADE",
            ownerColor = ownerColor,
            title = cardName .. " (" .. tostring(pDef.label) .. ")",
            details = "Motivo: " .. FS4.Config.getPlayerLabel(ownerColor) .. " pagou " .. tostring(pDef.label) .. " em " .. cardName .. ".",
            cardGuid = guid,
            effect = {
                kind = "resolvePaidAbility",
                cardGuid = guid,
                ruleGuid = ruleGuid,
                payIndex = payIndex,
                targetColor = ownerColor
            }
        })
    end

    FS4.CardButtons = CardButtons
end

-- ============================================================================
-- CALLBACKS GLOBAIS DOS BOTOES 3D NAS CARTAS
-- ============================================================================
function FS4_CB_Pay1(obj, player_color, alt_click)
    if FS4 and FS4.CardButtons then FS4.CardButtons.handlePayClick(obj, player_color, 1) end
end
function FS4_CB_Pay2(obj, player_color, alt_click)
    if FS4 and FS4.CardButtons then FS4.CardButtons.handlePayClick(obj, player_color, 2) end
end
function FS4_CB_Pay3(obj, player_color, alt_click)
    if FS4 and FS4.CardButtons then FS4.CardButtons.handlePayClick(obj, player_color, 3) end
end
function FS4_CB_CounterClick(obj, player_color, alt_click)
    if FS4 and FS4.CustomCards and FS4.TableAPI.isValid(obj) then
        local delta = alt_click and -1 or 1
        local name = FS4.TableAPI.getCardDisplayName(obj, "Carta")
        FS4.CustomCards.addCounters(obj.getGUID(), delta, name, player_color)
    end
end
