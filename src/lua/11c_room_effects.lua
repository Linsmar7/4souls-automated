-- ============================================================================
-- 11c_room_effects.lua — Salas que mudam regras da mesa: Olho a Laser!, Taxa para os Grandiosos,
-- Campeoes Vermelhos, Peso Pesado, Igualdade, Intervencao Divina, Bencao do Olho Interior e Gus.
-- Tambem tem as pecas que Maldicoes usam junto: recarregar so 1 item e descartar ate X cartas.
-- ============================================================================

FS4 = FS4 or {}

do
    local Rooms = FS4.Rooms
    local KINDS = FS4.CardEngine.KINDS

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    local function getPlayers()
        local d = FS4.State.data
        return #(d.activePlayers or {}) > 0 and d.activePlayers or FS4.TableAPI.getSeatedColors()
    end

    local function label(color) return FS4.Config.getPlayerLabel(color) end

    -- value(cor) e o maior da mesa (ou empata)?
    local function isHighest(color, value)
        local mine = value(color)
        for _, c in ipairs(getPlayers()) do if value(c) > mine then return false, mine end end
        return true, mine
    end

    -- ------------------------------------------------------------------------
    -- OLHO A LASER!: livro de regras, "loot" e tirar do baralho de Loot. Receber ou roubar nao conta
    -- ------------------------------------------------------------------------
    function Rooms.onLootGained(color)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.onGainLootDamage or FS4.TableAPI.getLife(color) <= 0 or FS4.State.data.pendingDeaths[color] then return end
        say("MORTE", tostring(name) .. ": " .. label(color) .. " sofre " .. tostring(rule.onGainLootDamage), "Ganhou loot.", color)
        FS4.CardEngine.dealNonCombatDamageToPlayer(color, rule.onGainLootDamage, "Sala: " .. tostring(name))
    end

    -- ------------------------------------------------------------------------
    -- IGUALDADE: true = o ganho ja foi repartido
    -- ------------------------------------------------------------------------
    function Rooms.shareCoins(color, amount, skipPokerChip)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.equalityCoins then return false end
        say("LOOT", tostring(name) .. ": +" .. tostring(amount) .. "c para cada jogador", label(color) .. " ia ganhar " .. tostring(amount) .. "c.", color)
        for _, c in ipairs(getPlayers()) do FS4.TableAPI.changeCoins(c, amount, skipPokerChip, false, true) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- TAXA PARA OS GRANDIOSOS: 2c a cada outro jogador para atacar. Livro: quem nao tem tudo nao paga
    -- ------------------------------------------------------------------------
    local TAX = 2

    local function attackTax(color)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.taxForGreat then return 0 end
        local highest, souls = isHighest(color, FS4.TableAPI.countPlayerSouls)
        if not highest or souls < 1 then return 0 end
        return TAX * (#getPlayers() - 1), name
    end

    function Rooms.canPayAttack(color)
        local tax, name = attackTax(color)
        return tax <= FS4.TableAPI.getCoins(color), tax, name
    end

    function Rooms.payAttackTax(color)
        local tax, name = attackTax(color)
        if tax <= 0 then return end
        FS4.TableAPI.changeCoins(color, -tax)
        -- Receber um pagamento nao e ganhar moedas
        for _, c in ipairs(getPlayers()) do if c ~= color then FS4.TableAPI.changeCoins(c, TAX, true, true) end end
        say("LOJA", tostring(name) .. ": " .. label(color) .. " pagou " .. tostring(tax) .. "c para atacar",
            "Tem mais almas (ou empatou): " .. tostring(TAX) .. "c para cada outro jogador.", color)
    end

    -- ------------------------------------------------------------------------
    -- ANTES DE ATACAR. false = ainda nao pode escolher o alvo (o motivo ja foi avisado)
    -- ------------------------------------------------------------------------
    local function awaitingIntervention(color)
        local d = FS4.State.data
        local function has(entry)
            local first = entry and entry.choices and entry.choices[1]
            return first ~= nil and first.kind == "interventionAttack" and first.turn == d.turnNumber
        end
        if has(d.pendingChoices[color]) then return true end
        for _, q in ipairs(d.pendingChoiceQueue[color] or {}) do if has(q) then return true end end
        return false
    end

    function Rooms.allowsAttack(color)
        local d = FS4.State.data
        if awaitingIntervention(color) then
            FS4.Notifier.warnPlayer(color, "Escolha primeiro", "Decida se mantem ou cancela o ataque ao topo do baralho.")
            return false
        end
        local canPay, tax, taxName = Rooms.canPayAttack(color)
        if not canPay then
            FS4.Notifier.warnPlayer(color, tostring(taxName), "Voce tem mais almas (ou empatou) e precisa de " .. tostring(tax) .. "c para pagar os outros jogadores e atacar.")
            return false
        end
        -- Bencao do Olho Interior: olha as 3 cartas ANTES de escolher o alvo. O proximo clique em atacar vale
        if d.peekedAttack == color then
            if not d.looks[color] then return true end
            FS4.Notifier.warnPlayer(color, "Olhando o baralho", "Confirme a ordem das cartas antes de escolher o que atacar.")
            return false
        end
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.onAttackPeek3 then return true end
        d.peekedAttack = color
        say("TRIGGER", tostring(name) .. ": " .. label(color) .. " olha o baralho antes de escolher o alvo", "Declarou um ataque. Depois de confirmar as cartas, clique no que quer atacar.", color)
        FS4.CardEngine.executeEffect({ kind = "lookDeck", deckKey = "MONSTER", amount = 3, look = "order" }, color, name)
        return false
    end

    -- ------------------------------------------------------------------------
    -- INTERVENCAO DIVINA: o monstro do topo ja esta no slot; o jogador ativo pode cancelar o ataque
    -- ------------------------------------------------------------------------
    function Rooms.offerCancelDeckAttack(color, slotId, guid, monsterName, turn)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.divineIntervention or color ~= FS4.State.data.activeColor then return false end
        return FS4.CardEngine.openChoiceModal(color, tostring(name) .. " — " .. tostring(monsterName), {
            { label = "Atacar " .. tostring(monsterName), kind = "interventionAttack", slotId = slotId, monsterGuid = guid, turn = turn, onClose = true },
            { label = "Cancelar o ataque", kind = "interventionCancel", slotId = slotId, monsterGuid = guid, turn = turn }
        })
    end

    -- A resposta so vale no turno do ataque
    local function interventionValid(effect, color)
        local d = FS4.State.data
        return d.turnNumber == effect.turn and d.activeColor == color and d.phase ~= "FIM"
    end

    KINDS.interventionCancel = function(effect, color, cardName)
        if not interventionValid(effect, color) then return false end
        FS4.Combat.cancelDeckAttack(color, effect.monsterGuid)
        say("MONSTRO", label(color) .. " cancelou o ataque", cardName .. ". O monstro fica no slot e o ataque do turno foi usado.", color)
        return true
    end

    KINDS.interventionAttack = function(effect, color, cardName)
        if not interventionValid(effect, color) then return false end
        local kind, info = FS4.Combat.classifyMonsterSlot(effect.slotId)
        -- O monstro saiu do slot enquanto a janela estava aberta: nao ha mais o que atacar
        if kind ~= "MONSTRO" or info.guid ~= effect.monsterGuid then return KINDS.interventionCancel(effect, color, cardName) end
        return FS4.Combat.startAttack(effect.slotId, color, effect.turn, true)
    end

    -- ------------------------------------------------------------------------
    -- VIDA MAXIMA: Bencao da Maggy (jogadores) e Campeoes Vermelhos (monstros)
    -- ------------------------------------------------------------------------
    local function lifeRule()
        local rule = Rooms.getActiveRule()
        if rule or not Rooms.isEnabled() then return rule or {} end
        -- Alguem levantou a carta para ler: a Sala continua em jogo
        local guid = FS4.State.data.roomInPlay
        local lifted = guid and getObjectFromGUID(guid) or nil
        if FS4.TableAPI.isValid(lifted) and lifted.held_by_color and lifted.held_by_color ~= "" then return Rooms.ruleOf(guid) or {} end
        return {}
    end

    -- Somada em TreasuresExtra.syncLifeBonus com a dos itens, que cuida dos coracoes ja feridos
    function Rooms.getPlayerLifeBonus() return lifeRule().passiveLifeBonus or 0 end

    -- d.monsterLifeBonus e o que os monstros em jogo ja tem. O script do contador le a vida maxima com esse
    -- bonus; aqui so se acerta quem ja estava na mesa quando ele muda

    function Rooms.syncMonsterLife()
        local d = FS4.State.data
        local old, new = tonumber(d.monsterLifeBonus) or 0, lifeRule().monsterLifeBonus or 0
        if old == new then return end
        d.monsterLifeBonus = new
        for i = 1, 5 do
            local info = FS4.Combat.getMonsterInfo(i)
            local hp, max = info and tonumber(info.vida) or 0, info and info.stats and tonumber(info.stats.vida) or 0
            if info and info.ocupado and hp > 0 and max > 0 then
                -- Livro de regras: ao perder vida maxima, sai primeiro o coracao vazio
                local now = math.min(max, new > old and hp + new - old or hp)
                if now ~= hp then getObjectFromGUID(FS4.Config.MONSTER_SLOTS[i].counterGuid).call("setValue", now) end
            end
        end
        FS4.Combat.syncMonsterHP()
        if FS4.HUD and FS4.HUD.refreshCombat then FS4.HUD.refreshCombat() end
    end

    -- ------------------------------------------------------------------------
    -- PESO PESADO e MALDICAO DA FADIGA: so 1 item na etapa de recarga, escolhido pelo jogador
    -- ------------------------------------------------------------------------
    function Rooms.limitsRecharge(color)
        local rule = Rooms.getActiveRule()
        return rule ~= nil and rule.heavyweightRecharge1 == true and (isHighest(color, function(c) return (FS4.BonusSouls.countPlayerItems(c)) end))
    end

    -- Itens virados na mesa do jogador (personagem e Maldicao nao sao itens)
    function Rooms.tappedItems(color)
        local list = {}
        for idx = 2, 14 do
            local pt = PONTOS[color][idx]
            local obj = pt and FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.40) or nil
            if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                local guid = obj.getGUID()
                local isCharacter = type(PERSONAGENS) == "table" and PERSONAGENS[guid] ~= nil
                if not isCharacter and not FS4.Combat.isCurse(guid, "", obj) and FS4.CardButtons.isCardTapped(obj, color) then
                    table.insert(list, { guid = guid, name = FS4.TableAPI.getCardDisplayName(obj, "Item") })
                end
            end
        end
        return list
    end

    function Rooms.askRecharge(color, items, sourceName)
        local opts = {}
        for _, it in ipairs(items) do
            table.insert(opts, { label = "Recarregar: " .. it.name, kind = "rechargeStepItem", targetGuid = it.guid, turn = FS4.State.data.turnNumber, onClose = true })
        end
        say("TRIGGER", tostring(sourceName) .. ": " .. label(color) .. " recarrega so 1 item", "Escolha qual na janela.", color)
        return FS4.CardEngine.openChoiceModal(color, tostring(sourceName) .. " — Recarregar 1 item", opts)
    end

    KINDS.rechargeStepItem = function(effect, color, cardName)
        local d = FS4.State.data
        local card = getObjectFromGUID(effect.targetGuid)
        if d.turnNumber ~= effect.turn or d.activeColor ~= color or not FS4.TableAPI.isValid(card)
           or FS4.CardButtons.findCardOwner(card) ~= color then return false end
        card.setRotationSmooth({ 0, FS4.Config.COLOR_INFO[color].rotY, FS4.TableAPI.sideZ(card) }, false, false)
        say("TRIGGER", label(color) .. " recarregou " .. FS4.TableAPI.getCardDisplayName(card, "Item"), cardName:gsub(" — .*$", "") .. ".", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- DESCARTAR ATE TER X CARTAS (Maldicao das Maozinhas): o jogador escolhe uma por vez
    -- ------------------------------------------------------------------------
    KINDS.discardDownTo = function(effect, color, cardName)
        local hand = FS4.Combat.getHandLootCards(color)
        if #hand <= effect.limit then return true end
        if not effect.isRule and FS4.CardEngine.hasBoardEffect(color, "greedProtection") then
            say("TRIGGER", "Costela do Greed impediu descarte de " .. label(color) .. "!", "Habilidades nao podem fazer descartar loot (" .. cardName .. ").", color)
            return true
        end
        local opts = {}
        for _, h in ipairs(hand) do
            table.insert(opts, { label = "Descartar: " .. h.name, kind = "discardDownToCard", targetGuid = h.guid, limit = effect.limit, isRule = effect.isRule, onClose = not effect.isRule or nil, mustChoose = effect.isRule })
        end
        return FS4.CardEngine.openChoiceModal(color, cardName .. " — Descarte ate ter " .. tostring(effect.limit), opts)
    end

    KINDS.discardDownToCard = function(effect, color, cardName)
        cardName = cardName:gsub(" — Descarte ate ter .*$", "")
        local hand = FS4.Combat.getHandLootCards(color)
        if #hand <= effect.limit then return true end
        local inHand = false
        for _, h in ipairs(hand) do inHand = inHand or h.guid == effect.targetGuid end
        if inHand then FS4.CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = effect.targetGuid }, color, cardName) end
        if #hand - (inHand and 1 or 0) > effect.limit then
            -- A carta leva um instante para sair da mao
            Wait.time(function() KINDS.discardDownTo({ limit = effect.limit, isRule = effect.isRule }, color, cardName) end, 0.4)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- GUS: Sala atacada como um item (Combat.startItemAttack)
    -- ------------------------------------------------------------------------
    function Rooms.isAttackable(guid)
        if not guid or guid ~= Rooms.getActiveRoomGuid() then return false end
        local rule = Rooms.getActiveRule()
        return rule ~= nil and rule.attackable == true
    end

    function Rooms.onRoomAttacked(name)
        local rule = Rooms.getActiveRule()
        if rule and rule.helpersRoll then FS4.Combat.askHelpers(name, rule.helpersRoll) end
    end

    KINDS.joinAttack = function(_, color, cardName)
        if not FS4.Combat.addHelper(color, "gus") then return false end
        say("MONSTRO", label(color) .. " ataca junto!", cardName .. ": deve atacar depois de cada jogada de ataque do jogador ativo.", color)
        return true
    end

    -- Cada jogador ganha a recompensa; a carta vira alma do jogador ativo (livro: Monster Death, passo 5), nao importa quem matou
    function Rooms.onRoomKilled(guid, killer)
        local db = FS4.CardsDB[guid]
        say("MONSTRO", db.nome .. " DERROTADO por " .. label(killer) .. "!", "Cada jogador ganha a recompensa, e o jogador ativo ganha a carta como alma.", killer)
        local winner = FS4.Config.isValidPlayerColor(FS4.State.data.activeColor) and FS4.State.data.activeColor or killer
        for i, c in ipairs(getPlayers()) do
            Wait.time(function() FS4.Combat.payRewards(c, db.recompensas, db.nome) end, (i - 1) * 0.9 + 0.1)
        end
        local function settle(card)
            if not FS4.BonusSouls.awardCard(card, winner, db.nome .. " morreu no turno dele.") then FS4.TableAPI.discardCard(card, "ROOM", false) end
        end
        local card = Rooms.getActiveRoomCard()
        if card.tag == "Deck" then
            local p = card.getPosition()
            card.takeObject({ guid = guid, position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = settle })
        else
            settle(card)
        end
        Wait.time(function()
            if FS4.TableAPI.isValid(Rooms.getActiveRoomCard()) then return end
            Rooms.revealNext(FS4.State.data.activeColor, function() return "Motivo: " .. db.nome .. " foi derrotado e saiu do lugar da Sala." end)
        end, 1.5)
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- ------------------------------------------------------------------------
    -- A SALA MUDOU
    -- ------------------------------------------------------------------------
    function Rooms.onRoomChanged(guid, name, rule)
        if FS4.State.data.itemDamage then FS4.State.data.itemDamage[guid] = nil end
        Rooms.noteRoom(guid)
        FS4.Combat.endIfTargetGone()
        Rooms.syncMonsterLife()
        Rooms.syncExtraAttack()
        FS4.TreasuresExtra.syncLifeBonus()
        if FS4.CardButtons and FS4.CardButtons.refreshAll then Wait.time(FS4.CardButtons.refreshAll, 0.6) end
        if rule and rule.attackable then
            say("SISTEMA", tostring(name) .. " pode ser atacado!", "Na sua vez, clique com o botao direito na carta da Sala e escolha Atacar.")
        elseif rule and rule.battleRoyaleRoll then
            say("SISTEMA", tostring(name) .. ": jogadores podem ser atacados!",
                "Na sua vez, clique em Atacar Jogador, embaixo da faixa do turno. O atacado e acertado com " .. tostring(rule.battleRoyaleRoll) .. " ou mais.")
        end
    end

    -- A cada segundo: carta da Sala trocada, coberta ou tirada a mao
    function Rooms.watchRoom()
        if not FS4.State.data.started then return end
        FS4.TableAPI.withScanCache(function()
            Rooms.noteRoom(Rooms.getActiveRoomGuid())
            Rooms.syncMonsterLife()
            Rooms.syncExtraAttack()
            if (Rooms.getActiveRule() or {}).lowestSoulsBuff then FS4.Combat.refreshAttackCounters() end
            -- Sem carta no lugar, alguem pode so ter levantado a Sala para ler
            local c = FS4.Combat.getCurrent()
            if c.itemOwner == "ROOM" and Rooms.getActiveRoomGuid() then FS4.Combat.endIfTargetGone() end
        end)
    end
end
