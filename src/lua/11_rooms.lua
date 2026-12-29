-- ============================================================================
-- 11_rooms.lua — Sistema completo de Cartas de Sala (61 Salas PT-BR / Requiem)
-- Segue o Extended Rulebook oficial:
--   • 1 Sala revelada no setup (ligado por padrao).
--   • Na End Phase, se algum monstro morreu no turno, o jogador ativo pode
--     escolher descartar e trocar a Sala ativa ou manter a Sala atual.
--   • Aplica automaticamente efeitos das 61 Salas PT-BR (por GUID).
-- ============================================================================

FS4 = FS4 or {}

do
    local Rooms = {}
    local say, label = FS4.Common.say, FS4.Common.label

    -- Verifica se playerColor tem o menor numero de almas (ou empatado em menor)
    local function isLowestSouls(playerColor)
        local mine = FS4.TableAPI.countPlayerSouls(playerColor)
        for _, c in ipairs(FS4.Common.players()) do
            if FS4.TableAPI.countPlayerSouls(c) < mine then return false end
        end
        return true
    end

    Rooms.isLowestSouls = isLowestSouls

    -- Regras das 61 Salas PT-BR indexadas por GUID exato do mod PT-BR
    local ROOM_RULES = {
        -- Bencaos & Economia
        ["57d425"] = { onTurnStart = { kind = "gainCoins", amount = 3, desc = "Bencao da Ganancia: +3c no inicio do turno" } },
        ["d9aecf"] = { extraLootStep = 1, desc = "Bencao da Gula: +1 loot na etapa de loot do jogador ativo" },
        ["fc7b93"] = { passiveLifeBonus = 1, desc = "Bencao da Maggy: todos os jogadores tem +1 de vida (passivo)" },
        ["1ec28f"] = { playerAttackBonus = 1, desc = "Bencao de Sansao: jogadores tem +1 de ataque" },
        ["d2c802"] = { shopDiscount = 5, desc = "Bencao do Desconto: itens da loja custam 5c a menos" },
        ["1daf45"] = { rewardMultiplier = 2, desc = "Bencao do Saque: recompensas dobradas" },
        ["374660"] = { rerolls1And6 = true, desc = "Bencao do Isaac: ao rolar 1 ou 6, pode rolar novamente" },
        ["6b1bc9"] = { onAttackPeek3 = true, desc = "Bencao do Olho Interior: ao declarar ataque, olhe 3 do topo de monstros" },
        ["86a9ff"] = { onTurnStartAsk = { kind = "mirrorOffer" }, desc = "O Espelho: pode pagar vida ate ter 1; se pagar, cada monstro que morrer da +1 tesouro" },
        ["17b048"] = { socialGoals = true, desc = "Objetivos Sociais!: nao pode ser descartada ate completar 4 metas; ao completar, todos ganham +2 Tesouros" },
        ["37ced0"] = { taxForGreat = true, desc = "Taxa para os Grandiosos: quem tiver mais almas paga 2c aos outros para atacar" },
        ["57a51f"] = { max1ActAnd1Loot = true, desc = "Sombra da Fome: maximo 1 habilidade ativada e 1 loot por turno" },
        ["8064c8"] = { heavyweightRecharge1 = true, desc = "Peso Pesado: jogadores com mais itens recarregam apenas 1 item" },
        ["b38e58"] = { skipTurnOnSoul = true, desc = "Assombracao: cada vez que um jogador ganhar uma alma, pula o proximo turno" },
        ["ca240a"] = { divineIntervention = true, desc = "Intervencao Divina: ao atacar o topo do deck de monstros, pode cancelar o ataque" },
        ["6f4e00"] = { attackable = true, helpersRoll = 4, desc = "Gus: pode ser atacada; nao-ativos rolam 4-6 para atacar junto; recompensa +1 tesouro a todos e Gus vira Alma" },
        ["acbda9"] = { battleRoyaleRoll = 3, desc = "Battle Royale!!!: pode atacar outros jogadores, acertando com 3 ou mais" },
        ["f22bf0"] = { battleRoyaleRoll = 4, desc = "Battle Royale!!!!: pode atacar outros jogadores, acertando com 4 ou mais" },
        ["752abe"] = { battleRoyaleRoll = 5, desc = "Battle Royale!!!!!: pode atacar outros jogadores, acertando com 5 ou mais" },
        ["8e720b"] = { onTurnStartAsk = { kind = "rerollOneOwn", optional = true }, desc = "Bencao do Eden: no inicio do turno, pode rerolar um item seu" },
        ["127898"] = { onTurnStartAsk = { kind = "mayGainTreasure" }, desc = "Planetario: no inicio do turno, pode ganhar +1 tesouro" },
        ["040f76"] = { onTurnStartRoll = {
            { min = 1, max = 2, kind = "discardMonsterOrRoom", onlyMonster = true, noRoom = true, replace = true, mustChoose = true, desc = "Eu Sou Um Erro (1-2): descarte um monstro e ponha o topo do baralho no lugar" },
            { min = 3, max = 4, kind = "rerollOneOwn", desc = "Eu Sou Um Erro (3-4): rerole um item seu" },
            { min = 5, max = 5, kind = "discardHandAndDraw", amount = 3, desc = "Eu Sou Um Erro (5): descarte a mao e loot 3" },
            { min = 6, max = 6, kind = "sequence", desc = "Eu Sou Um Erro (6): tudo acima", effects = {
                { kind = "discardMonsterOrRoom", onlyMonster = true, noRoom = true, replace = true, mustChoose = true },
                { kind = "rerollOneOwn" },
                { kind = "discardHandAndDraw", amount = 3 }
            } }
        }},

        -- Campeoes & Combate
        ["1c6994"] = { monsterRollMod = 1, desc = "Campeoes Brancos: monstros tem +1 de dado" },
        ["ddfc2f"] = { monsterAttackBonus = 1, desc = "Campeoes Sombrios: monstros tem +1 de ataque" },
        ["45657e"] = { monsterLifeBonus = 1, desc = "Campeoes Vermelhos: monstros tem +1 coracao" },
        ["dfb4b2"] = { lowestSoulsBuff = true, desc = "Grandeza para os Fracos: menor n de almas tem +1 ATK e +1 ataque" },
        ["8071aa"] = { lowestSoulsFreeShop = true, desc = "Pena dos Pobres: menor n de almas compra 1 item da loja por 0c" },
        ["3471e4"] = { mustAttackAndExtra = true, desc = "Luxuria de Sangue: deve atacar e ganha +1 ataque adicional no turno" },
        ["59c316"] = { mustAttackDeck = true, desc = "Cego de Raiva: deve atacar o deck de monstros 1x no turno se puder" },
        ["ce6d9c"] = { onMonsterKilledRoll = {
            { min = 1, max = 3, kind = "reminder", amount = 1, desc = "Sala de Desafios (1-3): sem ataque extra" },
            { min = 4, max = 6, kind = "extraMandatoryAttack", amount = 1, desc = "Sala de Desafios (4-6): DEVE fazer +1 ataque adicional neste turno!" }
        }},
        ["839639"] = { onMonsterKilled = { kind = "killAnotherPlayer", desc = "Gemeos Siameses: quem matou o monstro mata outro jogador!" } },
        ["9a69fd"] = { onMonsterDamagedSplash = true, desc = "Respingo: ao causar dano em monstro, 1 dano no jogador a esquerda" },

        -- Triggers de Dado, Dano, Morte e Fim de Turno
        ["d6967c"] = { onRoll1Damage = 1, desc = "Chao com Espinhos: ao rolar 1, sofre 1 de dano" },
        ["fb5660"] = { onPlayerDeathDestroyItem = true, desc = "Sombra da Guerra: ao morrer, antes de pagar as penalidades, deve destruir 1 item que possui" },
        ["593995"] = { onOtherPlayerDeath = { kind = "gainCoins", amount = 4, desc = "Dinheiro Sujo: +4c quando outro jogador morrer" } },
        ["fc9eaa"] = { onOtherPlayerDeath = { kind = "drawLoot", amount = 1, desc = "Espolios de Guerra: +1 Loot quando outro jogador morrer" } },
        ["59d77c"] = { onItemActivatedDamage = 1, desc = "Choque Estatico: ao ativar um item, sofre 1 dano" },
        ["1d3d23"] = { onGainLootDamage = 1, desc = "Olho a Laser: cada vez que um jogador ganhar loot, sofre 1 dano" },
        ["9231a8"] = { equalityCoins = true, desc = "Igualdade: ao ganhar moedas, todos os jogadores ganham a mesma quantia" },
        ["7597da"] = { onTurnEnd = { kind = "loseCoins", amount = 2, desc = "Bum-Bo: jogador ativo perde 2c no fim do turno" } },
        ["91e2f0"] = { onTurnEnd = { kind = "forceDiscardLoot", amount = 1, desc = "Mao de Alface: jogador ativo descarta 1 loot no fim do turno" } },
        ["a210f0"] = { onTurnEndLowHandDmg = 1, desc = "Torno Vermelho: se tiver <=1 carta na mao no fim do turno, sofre 1 dano" },
        ["ef6f9d"] = { onTurnEndGreedDiscard = true, desc = "Sala do Greed: se nao comprou da loja no turno, descarta a mao" },
        ["bd3f5d"] = { onTurnEndTapChar = true, desc = "Teia de Aranha: jogador ativo desativa seu personagem no fim do turno" },
        ["081a9a"] = { noSoulsAllowed = true, desc = "Vespera de Todas as Bencaos: jogadores nao podem ganhar almas" },

        -- Salas de Dados (efeito ao entrar + auto-descarte no fim do turno)
        ["259a08"] = { diceRoom = 1, discardAtTurnEnd = true, desc = "Sala de Dados! (1): jogador ativo rerola seus itens; descarta no fim do turno" },
        ["96e9b1"] = { diceRoom = 2, discardAtTurnEnd = true, desc = "Sala de Dados!! (2): todos descartam a mao e compram 3 loot; descarta no fim do turno" },
        ["eb37c9"] = { diceRoom = 3, discardAtTurnEnd = true, desc = "Sala de Dados!!! (3): descarta cada item da loja; descarta no fim do turno" },
        ["4024c5"] = { diceRoom = 4, discardAtTurnEnd = true, desc = "Sala de Dados!!!! (4): todos rerolam seus itens; descarta no fim do turno" },
        ["85b08d"] = { diceRoom = 5, discardAtTurnEnd = true, desc = "Sala de Dados!!!!! (5): descarta cada monstro; descarta no fim do turno" },
        ["7e4933"] = { diceRoom = 6, discardAtTurnEnd = true, desc = "Sala de Dados!!!!!! (6): rerola itens, todos descartam mao + loot 3, descarta monstros; descarta no fim do turno" },
    }

    function Rooms.ruleOf(guid) return ROOM_RULES[guid] end

    function Rooms.isEnabled()
        return FS4.State.data.roomsEnabled ~= false
    end

    function Rooms.getActiveRoomCard()
        local cfg = FS4.Config.DECKS.ROOM
        if not cfg or not cfg.slotPos then return nil end
        return FS4.TableAPI.getTopCardAt(cfg.slotPos, FS4.Config.SLOT_RADIUS)
    end

    -- Salas soltas uma sobre a outra viram um monte: so a carta de cima esta em jogo
    local function topOf(card)
        if card.tag ~= "Deck" then return card.getGUID(), FS4.TableAPI.getCardDisplayName(card, "Sala") end
        local cards = card.getObjects() or {}
        local top = cards[#cards]
        if not top then return nil, "Sala" end
        local db = FS4.CardsDB[top.guid]
        return top.guid, db and db.nome or top.name or "Sala"
    end

    function Rooms.getActiveRoomGuid()
        local card = Rooms.getActiveRoomCard()
        if not FS4.TableAPI.isValid(card) then return nil end
        return (topOf(card))
    end

    function Rooms.getActiveRoomName()
        local card = Rooms.getActiveRoomCard()
        if not FS4.TableAPI.isValid(card) then return nil end
        return select(2, topOf(card))
    end

    function Rooms.getActiveRule()
        if not Rooms.isEnabled() then return nil, nil end
        local card = Rooms.getActiveRoomCard()
        if not FS4.TableAPI.isValid(card) then return nil, nil end
        local g, name = topOf(card)
        return ROOM_RULES[g], name
    end

    function Rooms.onRoomRevealed(card, actorColor)
        if not FS4.TableAPI.isValid(card) then return end
        local g, name = topOf(card)
        local rule = ROOM_RULES[g]
        Rooms.onRoomChanged(g, name, rule)
        if rule and rule.diceRoom then Rooms.enterDiceRoom(rule.diceRoom, actorColor or FS4.State.data.activeColor, name) end
    end

    -- A Sala da preparacao nao "entra em jogo" no turno de ninguem: Sala de Dados so vale o descarte no fim do turno
    function Rooms.revealInitialRoom(silent, callback)
        if not Rooms.isEnabled() then
            if callback then callback(nil) end
            return
        end
        local existing = Rooms.getActiveRoomCard()
        if FS4.TableAPI.isValid(existing) then
            if callback then callback(existing) end
            return
        end

        local cfg = FS4.Config.DECKS.ROOM
        FS4.TableAPI.drawTopToPosition("ROOM", cfg.slotPos, { 0, 180, 0 }, function(card)
            if FS4.TableAPI.isValid(card) and not silent then
                say("SISTEMA", "Sala revelada: " .. FS4.TableAPI.getCardDisplayName(card, "Sala"), "Baralho de Salas ativo — nova carta revelada no slot de Sala.")
            end
            if FS4.TableAPI.isValid(card) then
                local g, name = topOf(card)
                Rooms.onRoomChanged(g, name, ROOM_RULES[g])
            end
            if callback then callback(card) end
        end)
    end

    -- Trocas de Sala em andamento: do descarte da antiga ate a nova pousar. No caminho a carta ainda nao esta no lugar,
    -- entao nao da para ler o nome dela nem descarta-la
    local changesUnderway = 0
    local POLL_SECONDS, LANDING_POLLS = 0.4, 8

    -- Encerra a troca quando a carta pousa. Se alguem a pegou no caminho, desiste depois de LANDING_POLLS olhadas
    local function finishChangeOnLanding(guid, polls)
        if polls == 0 or Rooms.getActiveRoomGuid() == guid then
            changesUnderway = changesUnderway - 1
        else
            Wait.time(function() finishChangeOnLanding(guid, polls - 1) end, POLL_SECONDS)
        end
    end

    -- Revela a proxima Sala no slot vazio
    local function revealNext(clickedByColor, reasonFor, callback)
        local cfg = FS4.Config.DECKS.ROOM
        changesUnderway = changesUnderway + 1
        FS4.TableAPI.drawTopToPosition("ROOM", cfg.slotPos, { 0, 180, 0 }, function(newCard)
            finishChangeOnLanding(newCard and newCard.getGUID(), LANDING_POLLS)
            local newName = FS4.TableAPI.getCardDisplayName(newCard, "Sala")
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "Nova Sala: " .. newName,
                reason = reasonFor(newName),
                color = clickedByColor
            })
            Rooms.onRoomRevealed(newCard, clickedByColor)
            if callback then callback(newCard) end
        end)
    end
    Rooms.revealNext = revealNext

    function Rooms.discardAndReplace(clickedByColor, customReason, callback)
        local locked, done = Rooms.isRoomLocked()
        if locked then
            FS4.Notifier.warnPlayer(clickedByColor, "Objetivos Sociais! (" .. done .. "/4)", "Esta sala nao pode ser descartada ate que 4 metas sejam concluidas!")
            if callback then callback(nil) end
            return
        end
        local current = Rooms.getActiveRoomCard()
        local oldName = current and FS4.TableAPI.getCardDisplayName(current, "Sala") or nil
        if FS4.TableAPI.isValid(current) then
            FS4.TableAPI.discardCard(current, "ROOM", false)
        end

        changesUnderway = changesUnderway + 1
        Wait.time(function()
            changesUnderway = changesUnderway - 1 -- daqui em diante quem conta e revealNext
            revealNext(clickedByColor, function(newName)
                local who = clickedByColor and label(clickedByColor) or "Mesa"
                return customReason or (
                    "Motivo: " .. who .. (oldName and (" descartou " .. oldName .. " e") or "") ..
                    " revelou " .. newName .. "."
                )
            end, callback)
        end, FS4.TableAPI.isValid(current) and 0.45 or 0.05)
    end

    local function askRoomChoice(endingColor, turn)
        local d = FS4.State.data
        if d.turnNumber ~= turn or not d.monsterDiedThisTurn or type(d.pendingRoomChoice) == "table" then return end
        if changesUnderway > 0 then return Wait.time(function() askRoomChoice(endingColor, turn) end, POLL_SECONDS) end
        local roomName = Rooms.getActiveRoomName() or "Sala Atual"
        d.pendingRoomChoice = { playerColor = endingColor, roomName = roomName }
        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "Fim do Turno: pode trocar a Sala (" .. roomName .. ")",
            reason = "Motivo (Extended Rulebook): Como um monstro morreu neste turno, " ..
                     label(endingColor) .. " pode descartar a Sala atual ou mante-la.",
            color = endingColor
        })
        FS4.HUD.refreshRoomPrompt()
    end

    -- Livro, End Phase: a troca (passo 3) vem depois dos efeitos de fim de turno e do limite da mao. Se a Sala
    -- esta sendo trocada (Salas de Dados, efeitos), espera a carta nova. true = passar a vez espera a resposta
    function Rooms.checkEndOfTurnRoomChoice(endingColor)
        if not Rooms.isEnabled() then return false end
        if not FS4.State.data.monsterDiedThisTurn or Rooms.isRoomLocked() then return false end
        askRoomChoice(endingColor, FS4.State.data.turnNumber)
        return true
    end

    function Rooms.resolveRoomChoice(shouldSwap, clickedByColor)
        local prc = FS4.State.data.pendingRoomChoice
        if type(prc) ~= "table" then return end -- ja respondida (clique duplo)
        local turnOfChoice = FS4.State.data.turnNumber
        local ownerColor = prc.playerColor or clickedByColor or FS4.State.data.activeColor
        FS4.State.data.pendingRoomChoice = nil
        FS4.State.data.monsterDiedThisTurn = false
        FS4.HUD.refreshRoomPrompt()

        if shouldSwap then
            Rooms.discardAndReplace(
                ownerColor,
                "Motivo (End Phase): Um monstro morreu no turno e " .. label(ownerColor) .. " escolheu trocar a Sala.",
                function()
                    if FS4.State.data.turnNumber == turnOfChoice then
                        FS4.TurnEngine.completePassTurnAfterRoom(ownerColor)
                    end
                end
            )
        else
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "Sala mantida: " .. tostring((prc and prc.roomName) or Rooms.getActiveRoomName() or "Sala"),
                reason = "Motivo (End Phase): " .. label(ownerColor) .. " optou por manter a Sala atual.",
                color = ownerColor
            })
            FS4.TurnEngine.completePassTurnAfterRoom(ownerColor)
        end
    end

    function Rooms.toggleEnabled(clickedByColor)
        FS4.State.data.roomsEnabled = not Rooms.isEnabled()
        local status = Rooms.isEnabled() and "ATIVADO" or "DESATIVADO"
        say("SISTEMA", "Baralho de Salas: " .. status, "Alterado por " .. label(clickedByColor) .. ".")
        if Rooms.isEnabled() then
            Rooms.revealInitialRoom(true)
        end
        FS4.BoardButtons.refreshCenterAndTurn()
    end

    -- ------------------------------------------------------------------------
    -- GANCHOS DE EFEITOS DA SALA ATIVA (LOJA, COMBATE, TURNO, DADOS, MORTE)
    -- ------------------------------------------------------------------------
    function Rooms.getShopDiscount(color)
        local rule, name = Rooms.getActiveRule()
        if rule and rule.shopDiscount and color == FS4.State.data.activeColor then return rule.shopDiscount, name end
        return 0, nil
    end

    function Rooms.getPlayerAttackBonus(color)
        local rule, name = Rooms.getActiveRule()
        if rule and rule.lowestSoulsBuff and isLowestSouls(color) then return 1, name end
        if rule and rule.playerAttackBonus then return rule.playerAttackBonus, name end
        return 0, nil
    end

    function Rooms.getMonsterRollMod()
        local rule, name = Rooms.getActiveRule()
        if rule and rule.monsterRollMod then return rule.monsterRollMod, name end
        return 0, nil
    end

    function Rooms.getMonsterAttackBonus()
        local rule, name = Rooms.getActiveRule()
        if rule and rule.monsterAttackBonus then return rule.monsterAttackBonus, name end
        return 0, nil
    end

    function Rooms.extraLootStep()
        local rule = Rooms.getActiveRule()
        return rule and rule.extraLootStep or 0
    end

    function Rooms.getRewardMultiplier()
        local rule = Rooms.getActiveRule()
        if rule and rule.rewardMultiplier then return rule.rewardMultiplier end
        return 1
    end

    -- Luxuria de Sangue!: na 1a declaracao de ataque do turno, deve atacar mais uma vez
    function Rooms.onAttackDeclared()
        local rule, name = Rooms.getActiveRule()
        local d = FS4.State.data
        if not rule or not rule.mustAttackAndExtra or d.attacksDeclaredThisTurn ~= 1 then return end
        FS4.Combat.addAttacks(1)
        d.mandatoryAttacksRemaining = (d.mandatoryAttacksRemaining or 0) + 1
        d.mandatoryAttackReason = "Sala '" .. tostring(name) .. "': voce DEVE atacar mais uma vez neste turno!"
    end

    function Rooms.onTurnStart(playerColor)
        local rule, name = Rooms.getActiveRule()
        if not rule then return end

        if rule.mustAttackAndExtra then
            -- O ataque adicional vem ao declarar o primeiro (Rooms.onAttackDeclared)
            FS4.State.data.mandatoryAttacksRemaining = math.max(FS4.State.data.mandatoryAttacksRemaining or 0, 1)
            FS4.State.data.mandatoryAttackReason = "Sala '" .. tostring(name) .. "': voce DEVE atacar neste turno!"
        end

        if rule.onTurnStart then
            local eff = rule.onTurnStart
            FS4.Stack.push({
                type = "TRIGGER",
                ownerColor = playerColor,
                title = "Sala: " .. name,
                details = "Motivo: " .. tostring(eff.desc or name),
                effect = { kind = eff.kind, amount = eff.amount or 1, desc = eff.desc, targetColor = playerColor }
            })
        end
        if rule.onTurnStartAsk then
            local ask = { turnAsk = true }
            for k, v in pairs(rule.onTurnStartAsk) do ask[k] = v end
            FS4.CardEngine.executeEffect(ask, playerColor, name)
        end
        if rule.onTurnStartRoll then
            FS4.CardEngine.runEffectDef({ mode = "rollTable", rollTable = rule.onTurnStartRoll }, playerColor, "Sala: " .. name)
        end
    end

    function Rooms.onTurnEnd(endingColor)
        Rooms.dropTurnAsks(endingColor)
        local rule, name = Rooms.getActiveRule()
        if not rule then return end

        if rule.onTurnEnd then
            FS4.CardEngine.executeEffect(rule.onTurnEnd, endingColor, "Sala: " .. name)
        end
        if rule.onTurnEndLowHandDmg and FS4.TableAPI.getHandCount(endingColor) <= 1 then
            FS4.CardEngine.dealNonCombatDamageToPlayer(endingColor, rule.onTurnEndLowHandDmg, "Sala: " .. name)
            say("MORTE", name .. ": " .. label(endingColor) .. " sofreu 1 dano (<=1 carta)", "Torno Vermelho disparou no fim do turno.", endingColor)
        end
        if rule.onTurnEndGreedDiscard and not FS4.State.data.shopItemsBought[endingColor] then
            FS4.CardEngine.executeEffect({ kind = "discardAllHand" }, endingColor, name)
        end
        local character = rule.onTurnEndTapChar and FS4.TableAPI.characterOf(endingColor)
        if character then FS4.TableAPI.tap(character, endingColor) end
        if rule.discardAtTurnEnd then
            Rooms.discardAndReplace(endingColor, "Motivo: " .. name .. " e descartada automaticamente no fim do turno.")
        end
    end

    -- killer = quem matou; o dado da Sala de Desafios e do jogador ativo
    function Rooms.onMonsterKilled(killer)
        local rule, name = Rooms.getActiveRule()
        -- O Espelho (86a9ff): se pagou vida ate 1 HP neste turno, ganha +1 Tesouro por monstro morto!
        if FS4.State.data.mirrorBonusActive and FS4.State.data.activeColor then
            FS4.CardEngine.executeEffect({ kind = "gainTreasure", amount = 1 }, FS4.State.data.activeColor, "Sala: O Espelho")
        end
        Rooms.recordSocialGoal("kills")
        if not rule then return end
        if rule.onMonsterKilled then
            FS4.CardEngine.runEffectDef(rule.onMonsterKilled, killer, name)
        end
        if rule.onMonsterKilledRoll then
            FS4.CardEngine.runEffectDef({ mode = "rollTable", rollTable = rule.onMonsterKilledRoll }, FS4.State.data.activeColor or killer, "Sala: " .. name)
        end
    end

    function Rooms.onSoulGained(playerColor)
        local rule, name = Rooms.getActiveRule()
        if rule and rule.skipTurnOnSoul and FS4.Config.isValidPlayerColor(playerColor) then
            FS4.State.data.skipNextTurn = FS4.State.data.skipNextTurn or {}
            FS4.State.data.skipNextTurn[playerColor] = true
            say("TRIGGER", name .. ": " .. label(playerColor) .. " pula o proximo turno!",
                "Assombracao — cada vez que um jogador ganha uma alma, ele pula o proximo turno.", playerColor)
        end
    end

    function Rooms.onMonsterDamaged(attackerColor)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.onMonsterDamagedSplash then return end
        local leftColor = FS4.Common.others(attackerColor)[1]
        if leftColor and FS4.Common.isAlive(leftColor) then
            FS4.CardEngine.dealNonCombatDamageToPlayer(leftColor, 1, "Sala: " .. name)
            say("MORTE", name .. ": 1 dano em " .. label(leftColor),
                "Respingo causou 1 dano ao jogador a esquerda de " .. label(attackerColor) .. ".", leftColor)
        end
    end

    function Rooms.onPlayerDeath(deadColor)
        local rule, name = Rooms.getActiveRule()
        if not rule then return end
        if rule.onPlayerDeathDestroyItem then
            FS4.CardEngine.executeEffect({ kind = "destroyItem", mustChoose = true }, deadColor, name)
        end
        if rule.onOtherPlayerDeath then
            for _, c in ipairs(FS4.Common.players()) do
                if c ~= deadColor then
                    FS4.CardEngine.executeEffect(rule.onOtherPlayerDeath, c, "Sala: " .. name)
                end
            end
        end
    end

    function Rooms.onRollResolved(playerColor, finalVal)
        local rule, name = Rooms.getActiveRule()
        if not rule then return end
        if rule.onRoll1Damage and tonumber(finalVal) == 1 then
            FS4.CardEngine.dealNonCombatDamageToPlayer(playerColor, rule.onRoll1Damage, "Sala: " .. name)
            say("MORTE", name .. ": " .. label(playerColor) .. " sofreu 1 dano (rolou 1)", "Chao com Espinhos disparou ao rolar 1.", playerColor)
        end
    end

    FS4.Rooms = Rooms
end
