-- ============================================================================
-- 10c_treasures_extra.lua — Automacao dos 72 Tesouros restantes (100% Tesouros!)
-- Registra todos os 32 Tesouros Ativos direto em FS4.CustomCards.DEFS e todos os
-- 40 Tesouros Passivos/Gatilho em FS4.TreasuresExtra (com hooks de turno, dado,
-- combate, dano, compra na loja e morte!).
-- ============================================================================

FS4 = FS4 or {}

do
    local TExtra = {}

    local function getPlayers()
        if FS4.State and FS4.State.data and #(FS4.State.data.activePlayers or {}) > 0 then
            return FS4.State.data.activePlayers
        end
        return FS4.TableAPI.getSeatedColors()
    end

    local function getOtherPlayers(color)
        local out = {}
        for _, c in ipairs(getPlayers()) do
            if c ~= color then table.insert(out, c) end
        end
        return out
    end

    -- Helper: verifica se playerColor possui determinado GUID nos slots 1..14
    local function hasGuid(color, guid)
        if not FS4.CardEngine.isAround(guid) then return false end -- fora da mesa (baralho/bolsa): evita varrer tudo
        return FS4.CardEngine.hasBoardGuid(color, guid)
    end

    -- Helper: busca carta por palavra-chave no topo/descarte de Loot (Remedios da Mamae / Bomba Bob)
    local function pullLootMatchingFromDiscard(playerColor, keyword, sourceName)
        local disc = FS4.TableAPI.getDiscardObject("LOOT")
        if not FS4.TableAPI.isValid(disc) then return false end
        local function isKind(guid) return FS4.CardsDB[guid] ~= nil and FS4.CardsDB[guid].subtipo == keyword end
        if disc.tag == "Card" then
            if isKind(disc.getGUID()) then
                pcall(function() disc.deal(1, playerColor) end)
                FS4.Notifier.notify({ category = "LOOT", title = sourceName .. ": recuperou " .. FS4.TableAPI.getCardDisplayName(disc, "Loot"), reason = "Motivo: Recuperado da pilha de descarte de Loots.", color = playerColor })
                return true
            end
        elseif disc.tag == "Deck" then
            for _, info in ipairs(disc.getObjects()) do
                if isKind(info.guid) then
                    disc.takeObject({ guid = info.guid, smooth = false, callback_function = function(c) if FS4.TableAPI.isValid(c) then c.deal(1, playerColor) end end })
                    FS4.Notifier.notify({ category = "LOOT", title = sourceName .. ": recuperou carta '" .. keyword .. "' do descarte!", reason = "Motivo: Efeito de inicio de turno de " .. sourceName .. ".", color = playerColor })
                    return true
                end
            end
        end
        return false
    end

    -- ========================================================================
    -- 1) REGISTRO DOS 32 TESOUROS ATIVOS EM FS4.CustomCards.DEFS
    -- ========================================================================
    local ACTIVE_TREASURES = {
        ["10cdb5"] = { -- O D4
            active = true,
            onActivate = function(ctx)
                local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "TREASURE", false) end
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "O D4 — Escolha jogador para rerolar itens:", { kind = "rerollItem", amount = 1 }, "choosePlayer")
            end
        },
        ["162a3c"] = { -- Papeis do Divorcio
            active = true,
            onActivate = function(ctx)
                local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "TREASURE", false) end
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Papeis do Divorcio — Escolha outro jogador:", { kind = "divorcePapers", amount = 1 }, "chooseOtherPlayer")
            end
        },
        ["1ca1e8"] = { -- Limonada Salgada
            active = true,
            onActivate = function(ctx)
                FS4.State.data.saltyLemonadeActive = true
                FS4.Notifier.notify({ category = "TRIGGER", title = "Limonada Salgada ativa ate o fim do turno!", reason = "Motivo: Cada vez que alguem rolar 1 ou 2 em ataque, todos os monstros sofrem 1 dano.", color = ctx.ownerColor })
            end
        },
        ["345fa0"] = { -- Descarga!
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Descarga! — Escolha:", {
                    { label = "Todos os Monstros ao fundo do deck", kind = "ehwazReplaceMonsters", amount = 1 },
                    { label = "Todos os Itens da Loja ao fundo do deck", kind = "flushShop", amount = 1 }
                })
            end
        },
        ["363693"] = { -- Manual do Monstro
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Manual do Monstro — Forcar ataque em:", { kind = "reminder", desc = "Manual do Monstro: o jogador ativo DEVE atacar o monstro escolhido neste turno!" }, "chooseMonster")
            end
        },
        ["41bc02"] = { -- A Pa
            active = true,
            onActivate = function(ctx)
                local disc = FS4.TableAPI.getDiscardObject("MONSTER")
                local mPos = FS4.Config.DECKS.MONSTER.pos
                if FS4.TableAPI.isValid(disc) then
                    if disc.tag == "Card" then
                        disc.setPositionSmooth({ mPos.x, mPos.y + 1.5, mPos.z }, false, false)
                        disc.setRotationSmooth({ 0, 180, 180 }, false, false)
                    elseif disc.tag == "Deck" then
                        disc.takeObject({ position = { mPos.x, mPos.y + 1.5, mPos.z }, rotation = { 0, 180, 180 }, smooth = true })
                    end
                    FS4.Notifier.notify({ category = "MONSTRO", title = "A Pa: monstro do descarte voltou ao topo!", reason = "Motivo: A Pa ativada por " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. ".", color = ctx.ownerColor })
                else
                    FS4.Notifier.warnPlayer(ctx.ownerColor, "Descarte vazio", "Nao ha monstros no descarte.")
                end
            end
        },
        ["4d6bf1"] = { -- Mosca Inteligente
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "lookDeck", amount = 1, look = "discard" }, ctx.ownerColor, ctx.name)
            end
        },
        ["529d4e"] = { -- Indefinido
            active = true,
            onActivate = function(ctx)
                local choices = {}
                local maxS = math.min(5, math.max(2, FS4.State.data.shopSlotsCount or 2))
                for i = 1, maxS do
                    local sc = FS4.Shop and FS4.Shop.getCardInSlot(i) or nil
                    if FS4.TableAPI.isValid(sc) then
                        local sn = FS4.TableAPI.getCardDisplayName(sc, "Loja #" .. tostring(i))
                        table.insert(choices, { label = "Copiar: " .. sn, kind = "reminder", desc = "Indefinido copiou " .. sn .. " ate seu proximo turno!" })
                    end
                end
                if #choices == 0 then table.insert(choices, { label = "Sem itens na loja", kind = "reminder", desc = "Loja vazia." }) end
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Indefinido — Copiar Item da Loja:", choices)
            end
        },
        ["632960"] = { -- Roupas de Segunda Mao
            active = true,
            onActivate = function(ctx)
                for _, c in ipairs(getOtherPlayers(ctx.ownerColor)) do
                    FS4.CardEngine.openChoiceModal(c, ctx.name .. " (" .. FS4.Config.getColorName(ctx.ownerColor) .. ")", {
                        { label = "Ganhar 1 Loot e dar 1 carta", kind = "secondHandAccept", destColor = ctx.ownerColor },
                        { label = "Recusar", kind = "reminder", desc = "Recusou o Loot de " .. ctx.name }
                    })
                end
            end
        },
        ["6b124c"] = { -- Tabuleiro Ouija
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "ouijaBoard" }, ctx.ownerColor, ctx.name)
            end
        },
        ["733347"] = { -- Feijao Branco
            active = true,
            onActivate = function(ctx)
                FS4.Stack.rollThen(ctx.ownerColor, ctx.ownerColor, ctx.name, { kind = "whiteBeanRoll", cardGuid = ctx.guid })
            end
        },
        ["75976e"] = { -- Sacola da Amizade
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, ctx.name, { kind = "friendBag" }, "chooseOtherPlayer")
            end
        },
        ["768a68"] = { -- Vela Vermelha
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Vela Vermelha — Escolha o numero (1-6):", {
                    { label = "Numero 1", kind = "setRedCandleNum", amount = 1 },
                    { label = "Numero 2", kind = "setRedCandleNum", amount = 2 },
                    { label = "Numero 3", kind = "setRedCandleNum", amount = 3 },
                    { label = "Numero 4", kind = "setRedCandleNum", amount = 4 },
                    { label = "Numero 5", kind = "setRedCandleNum", amount = 5 },
                    { label = "Numero 6", kind = "setRedCandleNum", amount = 6 }
                })
            end
        },
        ["769a3d"] = { -- Isca
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Isca — Trocar Isca por item de:", { kind = "reminder", desc = "Isca: troque esta carta por um item nao-eterno do jogador escolhido." }, "chooseOtherPlayer")
            end
        },
        ["77d4fb"] = { -- Bola da Amizade
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Bola da Amizade — Escolha:", {
                    { label = "Capturar 1 Monstro (guardar embaixo)", kind = "reminder", desc = "Bola da Amizade: coloque 1 monstro nao-atacado embaixo desta carta." },
                    { label = "Soltar Monstro capturado (forcar ataque)", kind = "reminder", desc = "Bola da Amizade: coloque o monstro capturado em um slot — jogador ativo deve ataca-lo!" }
                })
            end
        },
        ["79d4c2"] = { -- Massa de Modelar
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "becomeAnyItem", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["8af59d"] = { -- Moeda Torta
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Moeda Torta — Escolha jogador (1-3 dobra / 4-6 zera):", { kind = "crookedPennyTarget", amount = 1 }, "choosePlayer")
            end
        },
        ["93c585"] = { -- Admirador Distante
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Admirador Distante — Roubar e jogar Loot de:", { kind = "victimGivesLoot", amount = 1 }, "chooseOtherPlayer")
            end
        },
        ["99e4f7"] = { -- Pa da Mamae
            active = true,
            onActivate = function(ctx)
                -- So e destruida se a alma for mesmo roubada
                local shovel = ctx.guid or "99e4f7"
                if not FS4.CardEngine.pickVictimWith("soul", ctx.ownerColor, "Pa da Mamae — Roubar 1 alma de:", { kind = "stealChosenSoul", destroyGuid = shovel }) then
                    FS4.CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = shovel }, ctx.ownerColor, "Pa da Mamae")
                end
            end
        },
        ["a1d84e"] = { -- Heranca
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "becomeEternalItem", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["c2303f"] = { -- Carta em Branco
            active = true,
            onActivate = function(ctx)
                FS4.State.data.blankCardActiveColor = ctx.ownerColor
                FS4.Notifier.notify({ category = "LOOT", title = "Carta em Branco pronta (" .. FS4.Config.getColorName(ctx.ownerColor) .. ")!", reason = "Motivo: O proximo Loot nao-acessorio jogado por voce neste turno sera copiado!", color = ctx.ownerColor })
            end
        },
        ["c55d52"] = { -- Sutia da Mamae
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Sutia da Mamae — Reduzir proximo dano para 1:", { kind = "preventDamage", amount = 1 }, "choosePlayer")
            end
        },
        ["cd60a2"] = { -- Adubo
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "compost", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["d36db6"] = { -- Martelo de Leilao
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "auction", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["d3d6f7"] = { -- Controle Remoto
            active = true,
            onActivate = function(ctx)
                local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "TREASURE", false) end
                if FS4.CharDraft and FS4.CharDraft.openDraft then FS4.CharDraft.openDraft(ctx.ownerColor) end
            end
        },
        ["d656ed"] = { -- Aranha Mutante
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "mutantSpider", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["de35a9"] = { -- Diplopia
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "diplopia", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["de60c0"] = { -- Bola de Cristal
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Bola de Cristal — Adivinhe o proximo dado (+3 Loot):", {
                    { label = "Apostar no 1", kind = "setCrystalBallNum", amount = 1 },
                    { label = "Apostar no 2", kind = "setCrystalBallNum", amount = 2 },
                    { label = "Apostar no 3", kind = "setCrystalBallNum", amount = 3 },
                    { label = "Apostar no 4", kind = "setCrystalBallNum", amount = 4 },
                    { label = "Apostar no 5", kind = "setCrystalBallNum", amount = 5 },
                    { label = "Apostar no 6", kind = "setCrystalBallNum", amount = 6 }
                })
            end
        },
        ["e5549b"] = { -- Dois de Paus
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Dois de Paus — Dobrar saques de Loot ate fim do turno:", { kind = "setDoubleLootColor", amount = 1 }, "choosePlayer")
            end
        },
        ["e88e25"] = { -- Vela Preta
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "blackCandle" }, ctx.ownerColor, ctx.name)
            end
        },
        ["e99280"] = { -- Detonador Remoto
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "detonator", cardGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
        ["f81881"] = { -- Canhao de Vidro
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "glassCannon", cannonGuid = ctx.guid }, ctx.ownerColor, ctx.name)
            end
        },
    }

    -- Injeta todos os 32 ativos direto em FS4.CustomCards.DEFS
    if FS4.CustomCards and FS4.CustomCards.DEFS then
        for g, def in pairs(ACTIVE_TREASURES) do
            if not FS4.CustomCards.DEFS[g] then
                FS4.CustomCards.DEFS[g] = def
            end
        end
    end

    -- ========================================================================
    -- 2) HOOKS DOS 40 TESOUROS PASSIVOS / GATILHO
    -- ========================================================================
    -- Registro explicito dos 40 GUIDs passivos para clareza e auditoria:
    TExtra.PASSIVE_GUIDS = {
        ["0141a7"] = "Pequena Assombracao",   ["0a5c97"] = "Biscoito de Massinha",
        ["120f83"] = "Saco de Pancadas",      ["1b900e"] = "Telepatia para Leigos",
        ["2526ba"] = "Cabeca da Cabra",       ["2da260"] = "Mamae Assombrada",
        ["3003de"] = "Sobra de Olho da Mamae",["30c6bb"] = "Ralador de Queijo",
        ["37fc48"] = "Ampulheta",             ["4680f5"] = "Remedios da Mamae",
        ["4796c8"] = "Bebe Ossudo",           ["4afd09"] = "Cerebro do Bob",
        ["51ccef"] = "Folha Mordida",         ["5a83e1"] = "Facada nas Costas",
        ["60785a"] = "Passaro Morto",         ["6dbceb"] = "Bomba Bob",
        ["7929c3"] = "Dente de Monstro",      ["838851"] = "Sombra",
        ["85ec47"] = "Coracao Sagrado",       ["888900"] = "Bola de Band-Aids",
        ["8b2bea"] = "Papai Assombrado",      ["8f2d43"] = "O Magico",
        ["932532"] = "Caixa do Keeper",       ["93e5b2"] = "Mente em Chamas",
        ["975ef5"] = "Olho do Guppy",         ["98b824"] = "Leite de Soja",
        ["9939fc"] = "Damocles",              ["9dcc0a"] = "Pano de Taro",
        ["9fdf4b"] = "P.h.d.",                ["b613a0"] = "Abel",
        ["b6af15"] = "Bebe Assombrado",       ["b6dae7"] = "Reabastecer",
        ["c16589"] = "Ima",                   ["cc4974"] = "Placa de Deficiente",
        ["d6a951"] = "Moeda Perdida do Pai",  ["d95f7b"] = "Dedo!",
        ["e0d2d6"] = "Eutanasia",             ["f52fb7"] = "Pagina Perdida",
        ["f6cf06"] = "Olho Amaldicoado",      ["f9787b"] = "Cantil Vazio"
    }

    -- ========================================================================
    -- 3) ITENS E MALDICAO DE COMBATE
    -- "Rolagem de N" e sempre o resultado final do dado, ja com modificadores.
    -- ========================================================================
    local BANDAID_BALL, DRY_BABY, THE_WIZ = "888900", "4796c8", "8f2d43"
    local MIND_ON_FIRE, SOY_MILK, ABEL = "93e5b2", "98b824", "b613a0"
    local HANDICAP_SIGN, EUTHANASIA, CURSED_EYE = "cc4974", "e0d2d6", "f6cf06"
    local EMPTY_VESSEL, CURSE_OF_HUNT = "f9787b", "abc178"
    local BUMBO, PUNCHING_BAG = "c35204", "120f83"
    local PLACENTA, HALO_OF_FLIES = "97ed01", "8f9a76"

    local function bumboLevel(color)
        local has, entry = hasGuid(color, BUMBO)
        return has and FS4.CustomCards.getCounters(entry.realGuid) or 0
    end

    -- "Monstros tem +/-X de dado no seu turno": vale pelo dono da vez, nao por quem rola
    function TExtra.getMonsterRollMod()
        local active = FS4.State.data.activeColor
        if not FS4.Config.isValidPlayerColor(active) then return 0 end
        local mod = 0
        if hasGuid(active, THE_WIZ) then mod = mod + 1 end
        if hasGuid(active, SOY_MILK) then mod = mod + 1 end
        if hasGuid(active, HANDICAP_SIGN) then
            local mine, most = FS4.TableAPI.countPlayerSouls(active), 0
            for _, c in ipairs(getPlayers()) do most = math.max(most, FS4.TableAPI.countPlayerSouls(c)) end
            mod = mod - math.max(0, most - mine)
        end
        return mod
    end

    -- Maldicao da Caca
    function TExtra.getMonsterAttackBonus()
        local active = FS4.State.data.activeColor
        return FS4.Config.isValidPlayerColor(active) and hasGuid(active, CURSE_OF_HUNT) and 1 or 0
    end

    -- Lista de { valor, nome } somada ao ataque (luta e espadinha)
    function TExtra.getAttackBonuses(color)
        local list = {}
        if hasGuid(color, EMPTY_VESSEL) and FS4.TableAPI.getHandCount(color) == 0 then table.insert(list, { 1, "Cantil Vazio" }) end
        if bumboLevel(color) >= 10 then table.insert(list, { 1, "Bum-Bo! nivel 10+" }) end
        for _, bonus in ipairs(FS4.StarterItems.getAttackBonuses(color)) do table.insert(list, bonus) end
        -- "Ganha +1 de ataque" (Enxofre, Polifemo...) so entra no inicio do turno do dono (Pilha).
        -- Quando ele luta fora da vez (contra um jogador, ou atacando junto), vale daqui
        local d = FS4.State.data
        local fighting = d.activeColor ~= color and d.combat and d.combat.active
        local joined = false
        for _, h in ipairs(fighting and d.combat.helpers or {}) do joined = joined or h == color end
        if fighting and (d.combat.targetColor or joined) then
            for _, c in ipairs(FS4.CardEngine.scanPlayerBoard(color)) do
                for _, ef in ipairs(c.customEffects or {}) do
                    if ef.trigger == "onTurnStart" and ef.kind == "tempAttackBonus" then table.insert(list, { tonumber(ef.amount) or 1, c.name }) end
                end
            end
        end
        return list
    end

    -- Lista de { valor, nome } somada a rolagem de ataque
    function TExtra.getAttackRollBonuses(color)
        local list = {}
        if hasGuid(color, EMPTY_VESSEL) and FS4.TableAPI.getCoins(color) == 0 then table.insert(list, { 1, "Cantil Vazio" }) end
        if (tonumber(FS4.State.data.attackRollsThisTurn) or 0) == 0 and bumboLevel(color) >= 1 then table.insert(list, { 2, "Bum-Bo! 1a rolagem" }) end
        return list
    end

    function TExtra.hasUnlimitedAttacks(color)
        return FS4.Config.isValidPlayerColor(color) and bumboLevel(color) >= 25
    end

    -- Dano de combate causado: soma antes de dobrar
    function TExtra.modifyCombatDamageDealt(color, roll, dmg)
        local notes = {}
        if roll == 6 and hasGuid(color, CURSED_EYE) then
            dmg = dmg + 3
            table.insert(notes, "Olho Amaldicoado (+3)")
        end
        if roll == 6 and hasGuid(color, MIND_ON_FIRE) then
            dmg = dmg * 2
            table.insert(notes, "Mente em Chamas (x2)")
        end
        return dmg, notes
    end

    -- Dano de combate recebido; o 2o retorno e o item que zerou o dano
    function TExtra.modifyCombatDamageTaken(color, roll, dmg)
        if roll == 1 then
            local immune, card = FS4.CardEngine.hasBoardEffect(color, "immuneCombatDamageRoll1")
            if immune then return 0, card.name end
        end
        if roll == 3 and hasGuid(color, BANDAID_BALL) then return 0, "Bola de Band-Aids" end
        if roll == 4 and hasGuid(color, PLACENTA) then return 0, "Placenta" end
        if roll == 6 and hasGuid(color, HALO_OF_FLIES) then return 0, "Aureola de Moscas" end
        if roll == 1 and hasGuid(color, MIND_ON_FIRE) then dmg = dmg * 2 end
        return dmg, nil
    end

    -- Bebe Ossudo (99 = efeito que mata, nao e dano)
    function TExtra.capDamage(color, dmg)
        if dmg > 1 and dmg < 99 and hasGuid(color, DRY_BABY) then
            FS4.Notifier.notify({ category = "TRIGGER", title = "Bebe Ossudo: " .. tostring(dmg) .. " de dano vira 1!", reason = "Motivo: O dano que " .. FS4.Config.getPlayerLabel(color) .. " recebe e reduzido a 1.", color = color })
            return 1
        end
        return dmg
    end

    -- slotId = monstro atacado (nil quando o alvo e um item); victim = jogador ferido, quando o alvo e um jogador
    function TExtra.onCombatDamageDealt(color, slotId, victim)
        if hasGuid(color, THE_WIZ) then
            local others = victim and {} or nil
            for _, c in ipairs(victim and FS4.State.data.activePlayers or {}) do if c ~= victim then table.insert(others, c) end end
            FS4.CardEngine.openTargetPicker(color, "O Magico — 1 Dano", { kind = "dealDamage", amount = 1, excludeSlotId = slotId, onlyColors = others, desc = "O Magico" }, "chooseMonsterOrPlayer")
        end
        FS4.StarterItems.onCombatDamageDealt(color)
        if not slotId then return end
        if hasGuid(color, SOY_MILK) then
            FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 1, excludeSlotId = slotId }, color, "Leite de Soja")
        end
        if hasGuid(color, ABEL) then
            FS4.CardEngine.runEffectDef({
                mode = "rollTable",
                rollTable = { { min = 4, max = 6, kind = "dealDamage", amount = 1, target = "chooseMonsterOrPlayer", excludeSlotId = slotId, desc = "Abel" } }
            }, color, "Abel")
        end
    end

    -- Eutanasia: guarda a rolagem na propria luta, entao um novo ataque recomeca a sequencia
    function TExtra.isEuthanasiaKill(combat, roll)
        local repeated = combat.lastRoll == roll
        combat.lastRoll = roll
        return repeated and combat.itemGuid == nil and combat.targetColor == nil and hasGuid(combat.attackerColor, EUTHANASIA) == true
    end

    function TExtra.endsTurnOnAttackRoll(color, roll)
        return roll == 1 and hasGuid(color, CURSED_EYE) == true
    end

    -- Bum-Bo!: cada moeda que seria ganha vira 1 nivel. Devolve true se trocou.
    function TExtra.coinsToLevels(color, amount)
        if not FS4.Config.isValidPlayerColor(color) then return false end
        local has, entry = hasGuid(color, BUMBO)
        if not has then return false end
        local level = FS4.CustomCards.setCounters(entry.realGuid, FS4.CustomCards.getCounters(entry.realGuid) + amount)
        FS4.Notifier.notify({ category = "TRIGGER", title = "Bum-Bo!: +" .. tostring(amount) .. " nivel (nivel " .. tostring(level) .. ")", reason = "Motivo: As moedas ganhas viram nivel (1+: +2 na 1a rolagem de ataque; 10+: +1 ataque; 25+: ataques livres).", color = color })
        return true
    end

    -- Itens que dao vida maxima enquanto estao na mesa do dono: Saco de Pancadas e os que tem o
    -- efeito maxLife no cards_db.json (Almoco, Jantar, Cafe da Manha, Placenta, Banha)
    local lifeItems = nil
    local function getLifeItems()
        if lifeItems then return lifeItems end
        lifeItems = { [PUNCHING_BAG] = 2 }
        for guid, card in pairs(FS4.CardsDB or {}) do
            for _, ef in ipairs(card.efeitos or {}) do
                if ef.kind == "maxLife" then lifeItems[guid] = (lifeItems[guid] or 0) + (tonumber(ef.amount) or 1) end
            end
        end
        return lifeItems
    end

    local function lifeFromBoard(color)
        local bonus = 0
        for _, c in ipairs(FS4.CardEngine.scanPlayerBoard(color)) do bonus = bonus + (getLifeItems()[c.guid] or 0) + FS4.StarterItems.getCardLife(c) end
        return bonus
    end

    function TExtra.getLifeBonus(color)
        return tonumber((FS4.State.data.lifeBonusByColor or {})[color]) or 0
    end

    local function setLife(color, value)
        local counter = FS4.TableAPI.getPlayerCounter(color, "Vida")
        if FS4.TableAPI.isValid(counter) then pcall(function() counter.call("setValue", value) end) end
        return FS4.TableAPI.getLife(color) == value
    end

    local function givesLife(rule) return getLifeItems()[rule] ~= nil or FS4.StarterItems.changesLife(rule) end

    -- Existe algum item de vida solto na mesa? Algum esta sendo arrastado?
    local function lifeItemState()
        local present, held = false, false
        local d, guids = FS4.State.data, {}
        for guid in pairs(getLifeItems()) do guids[guid] = true end
        for _, guid in ipairs(FS4.StarterItems.LIFE_CARDS) do guids[guid] = true end
        for _, map in ipairs({ d.copiedItems or {}, d.permanentCopies or {}, d.glitchCopies or {} }) do
            for guid, rule in pairs(map) do if givesLife(rule) then guids[guid] = true end end
        end
        for guid in pairs(guids) do
            local obj = getObjectFromGUID(guid)
            if obj ~= nil then
                present = true
                if type(obj.held_by_color) == "string" and obj.held_by_color ~= "" then held = true end
            end
        end
        return present, held
    end

    function TExtra.syncLifeBonus()
        local d = FS4.State.data
        if not d.started or select(2, lifeItemState()) then return end
        d.lifeBonusByColor = d.lifeBonusByColor or {}
        for _, color in ipairs(FS4.Config.COLORS) do
            local old = tonumber(d.lifeBonusByColor[color]) or 0
            local new = lifeFromBoard(color)
            if new ~= old then
                d.lifeBonusByColor[color] = new
                local life = FS4.TableAPI.getLife(color)
                if life > 0 and new > old then
                    setLife(color, life + new - old)
                elseif life > 0 then
                    -- Livro de regras: perder vida maxima tira primeiro os coracoes vazios
                    setLife(color, math.min(life, 2 + new + (tonumber((d.tempLifeByColor or {})[color]) or 0)))
                end
            end
        end
    end

    -- O script base cura todos para 2 no fim do turno; aqui o bonus volta
    local deaths = {} -- quantas vezes cada um ja morreu (so para perceber uma morte durante a espera)
    function TExtra.restoreLifeBonus()
        for _, color in ipairs(FS4.Config.COLORS) do
            local bonus = TExtra.getLifeBonus(color)
            if bonus ~= 0 and not setLife(color, 2 + bonus) then
                -- Coracao ainda girando (o dono estava morto): tenta de novo quando ele parar
                local before = deaths[color]
                Wait.time(function()
                    if deaths[color] ~= before then return end -- morreu de novo: nao reviver
                    local life = FS4.TableAPI.getLife(color)
                    if TExtra.getLifeBonus(color) == bonus and (life == 0 or life == 2) then setLife(color, 2 + bonus) end
                end, 1.2)
            end
        end
    end

    -- Comprar, dar ou mover cartas a mao nao avisa o mod: confere 1x por segundo, so com estas cartas na mesa
    function TExtra.watchBoard()
        if not FS4.State.data.started then return end
        FS4.TableAPI.withScanCache(function()
            local bonusOn = false
            for _, v in pairs(FS4.State.data.lifeBonusByColor or {}) do bonusOn = bonusOn or v ~= 0 end
            if bonusOn or lifeItemState() then TExtra.syncLifeBonus() end
            if FS4.CardEngine.isAround(EMPTY_VESSEL) or FS4.CardEngine.isAround(BUMBO) or FS4.StarterItems.changesAttack() then FS4.Combat.refreshAttackCounters() end
            FS4.StarterItems.watch()
        end)
    end

    -- Itens que podem ser atacados: os numeros da luta vem do cards_db.json
    function TExtra.isAttackableItem(guid)
        return FS4.CardEngine.ruleGuid(guid) == PUNCHING_BAG or FS4.StarterItems.isReborn(guid)
    end

    function TExtra.onItemDestroyed(guid)
        if FS4.CardEngine.ruleGuid(guid) == BUMBO then FS4.CustomCards.setCounters(guid, 0) end
        if not TExtra.isAttackableItem(guid) then return end
        if FS4.State.data.itemDamage then FS4.State.data.itemDamage[guid] = nil end
        -- Livro de regras: a recompensa vai para o jogador ativo, mesmo destruido fora de um ataque
        local db = FS4.CardsDB and FS4.CardsDB[FS4.CardEngine.ruleGuid(guid)]
        local coins = db and db.recompensas and tonumber(db.recompensas.moedas) or 0
        local active = FS4.State.data.activeColor
        if coins > 0 and FS4.Config.isValidPlayerColor(active) then
            FS4.TableAPI.changeCoins(active, coins)
            FS4.Notifier.notify({ category = "LOJA", title = "Recompensa: +" .. tostring(coins) .. "c (" .. FS4.Config.getPlayerLabel(active) .. ")", reason = "Motivo: " .. tostring(db.nome) .. " foi destruido.", color = active })
        end
    end

    function TExtra.onTurnStart(playerColor)
        FS4.State.data.saltyLemonadeActive = false
        FS4.State.data.redCandleNum = nil
        FS4.State.data.crystalBallNum = nil
        FS4.State.data.crystalBallOwner = nil
        FS4.State.data.doubleLootColor = nil
        FS4.State.data.lastAttackRollVal = nil

        -- Biscoito de Massinha (0a5c97): +1c (ou colocar/remover contador)
        if hasGuid(playerColor, "0a5c97") then
            FS4.TableAPI.changeCoins(playerColor, 1)
            FS4.Notifier.notify({ category = "TRIGGER", title = "Biscoito de Massinha: +1c!", reason = "Motivo: Inicio do turno (ou ajuste 1 contador de item).", color = playerColor })
        end
        -- Telepatia para Leigos (1b900e): rola d6 e guarda resultado para trocar proxima rolagem!
        if hasGuid(playerColor, "1b900e") then
            FS4.Stack.rollThen(playerColor, playerColor, "Telepatia para Leigos", { kind = "telepathyRoll" })
        end
        -- Mamae Assombrada (2da260): personagem nao recarrega na etapa de recarga!
        if hasGuid(playerColor, "2da260") and type(PONTOS) == "table" and PONTOS[playerColor] and PONTOS[playerColor][1] then
            local p1 = PONTOS[playerColor][1]
            local charObj = FS4.TableAPI.getTopCardAt({ x = p1[1], y = p1[2], z = p1[3] }, 1.4)
            if FS4.TableAPI.isValid(charObj) then
                local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 180
                charObj.setRotationSmooth({ 0, (rotY + 90) % 360, FS4.TableAPI.sideZ(charObj) }, false, false)
            end
        end
        -- Remedios da Mamae (4680f5): recupera 1 Pilula do descarte
        if hasGuid(playerColor, "4680f5") then
            pullLootMatchingFromDiscard(playerColor, "PILULA", "Remedios da Mamae")
        end
        -- Bomba Bob (6dbceb): recupera 1 Bomba do descarte
        if hasGuid(playerColor, "6dbceb") then
            pullLootMatchingFromDiscard(playerColor, "BOMBA", "Bomba Bob")
        end
        -- Dente de Monstro (7929c3): jogador aleatorio destroi 1 item!
        if hasGuid(playerColor, "7929c3") then
            local pls = getPlayers()
            if #pls > 0 then
                local victim = pls[math.random(1, #pls)]
                FS4.Notifier.notify({ category = "TRIGGER", title = "Dente de Monstro: " .. FS4.Config.getColorName(victim) .. " destroi 1 item!", reason = "Motivo: Jogador escolhido aleatoriamente no inicio do turno.", color = victim })
                FS4.CardEngine.executeEffect({ kind = "destroyItem", target = "self", amount = 1 }, victim, "Dente de Monstro")
            end
        end
        -- Reabastecer (b6dae7): lembrete para descartar itens da loja
        if hasGuid(playerColor, "b6dae7") then
            FS4.Notifier.notify({ category = "LOJA", title = "Reabastecer: pode descartar itens da Loja!", reason = "Motivo: Inicio do turno com Reabastecer.", color = playerColor })
        end
    end

    function TExtra.onTurnEnd(endingColor)
        -- Pequena Assombracao (0141a7): dar 1 loot a outro jogador no fim do turno
        if hasGuid(endingColor, "0141a7") then
            FS4.Notifier.notify({ category = "LOOT", title = "Pequena Assombracao: de 1 Loot a outro jogador!", reason = "Motivo: Fim do turno com Pequena Assombracao.", color = endingColor })
        end
        -- Cabeca da Cabra (2526ba): pode descartar X loots e comprar X
        if hasGuid(endingColor, "2526ba") then
            FS4.Notifier.notify({ category = "LOOT", title = "Cabeca da Cabra: pode trocar X cartas da mao!", reason = "Motivo: Fim do turno com Cabeca da Cabra.", color = endingColor })
        end
    end

    function TExtra.onPlayerDeath(deadColor)
        deaths[deadColor] = (deaths[deadColor] or 0) + 1
        -- Passa cartas Assombradas para outro jogador ao morrer (0141a7, 2da260, 8b2bea, b6af15)
        for _, g in ipairs({ "0141a7", "2da260", "8b2bea", "b6af15" }) do
            local has, entry = hasGuid(deadColor, g)
            if has and FS4.CustomCards and FS4.CustomCards.giveCardToOtherPlayer then
                FS4.CustomCards.giveCardToOtherPlayer(entry.realGuid, deadColor, entry.name)
            end
        end
        -- Damocles (9939fc): ao morrer, antes das penalidades, destrua Damocles!
        local hasDamocles, damocles = hasGuid(deadColor, "9939fc")
        if hasDamocles then
            local obj = damocles.obj
            if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "TREASURE", false) end
            FS4.Notifier.notify({ category = "MORTE", title = "Damocles destruido ao morrer!", reason = "Motivo: Antes de pagar as penalidades, Damocles e destruido.", color = deadColor })
        end
        -- Sombra (838851): se outro jogador morrer, o dono da Sombra recebe o loot/moeda perdida!
        for _, c in ipairs(getOtherPlayers(deadColor)) do
            if hasGuid(c, "838851") then
                FS4.TableAPI.changeCoins(c, 1)
                FS4.Notifier.notify({ category = "TRIGGER", title = "Sombra (" .. FS4.Config.getColorName(c) .. "): ganhou penalidade de " .. FS4.Config.getColorName(deadColor) .. "!", reason = "Motivo: Sombra escolhe o item destruido e recebe o Loot/1c perdido.", color = c })
            end
        end
    end

    function TExtra.onAnyRollResolved(rollerColor, finalVal, isAttackRoll)
        -- Bola de Cristal (de60c0)
        if FS4.State.data.crystalBallNum and tonumber(finalVal) == tonumber(FS4.State.data.crystalBallNum) then
            local owner = FS4.State.data.crystalBallOwner or rollerColor
            FS4.State.data.crystalBallNum = nil
            FS4.TableAPI.drawLootToPlayer(owner, 3)
            FS4.Notifier.notify({ category = "LOOT", title = "Bola de Cristal ACERTOU (" .. tostring(finalVal) .. "): +3 Loots!", reason = "Motivo: " .. FS4.Config.getPlayerLabel(owner) .. " acertou o numero previsto!", color = owner })
        end
        -- Vela Vermelha (768a68)
        if FS4.State.data.redCandleNum and tonumber(finalVal) == tonumber(FS4.State.data.redCandleNum) then
            FS4.Notifier.notify({ category = "TRIGGER", title = "Vela Vermelha (" .. tostring(finalVal) .. "): cause 1 dano!", reason = "Motivo: Numero escolhido na Vela Vermelha foi rolado!", color = rollerColor })
        end
        -- Limonada Salgada (1ca1e8)
        if FS4.State.data.saltyLemonadeActive and isAttackRoll and (finalVal == 1 or finalVal == 2) then
            FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 1 }, rollerColor, "Limonada Salgada")
        end
        -- Coracao Sagrado (85ec47): rolou 1 -> vira 6!
        if finalVal == 1 and hasGuid(rollerColor, "85ec47") then
            FS4.Notifier.notify({ category = "TRIGGER", title = "Coracao Sagrado: 1 pode virar 6!", reason = "Motivo: Coracao Sagrado permite transformar 1 em 6.", color = rollerColor })
        end
        -- Gatilhos globais por numero para todos os jogadores na mesa
        for _, c in ipairs(getPlayers()) do
            if finalVal == 6 and hasGuid(c, "30c6bb") then
                FS4.CardEngine.executeEffect({ kind = "lookDeck", amount = 1, look = "discard", public = true }, c, "Ralador de Queijo")
            end
            if finalVal == 2 and hasGuid(c, "37fc48") then
                FS4.Notifier.notify({ category = "TRIGGER", title = "Ampulheta (" .. FS4.Config.getColorName(c) .. "): pode desativar 1 item!", reason = "Motivo: Alguem rolou 2.", color = c })
            end
            if finalVal == 2 and hasGuid(c, "d95f7b") and c ~= rollerColor then
                FS4.Notifier.notify({ category = "TRIGGER", title = "Dedo! (" .. FS4.Config.getColorName(c) .. "): pode trocar 1 item com " .. FS4.Config.getColorName(rollerColor), reason = "Motivo: Alguem rolou 2.", color = c })
            end
            if finalVal == 3 and hasGuid(c, "60785a") and c ~= rollerColor then
                FS4.CardEngine.executeEffect({ kind = "stealHandLoot", casterColor = c }, rollerColor, "Passaro Morto")
            end
            if finalVal == 4 and hasGuid(c, "9dcc0a") and c ~= rollerColor then
                FS4.CardEngine.executeEffect({ kind = "victimGivesLoot", casterColor = c }, rollerColor, "Pano de Taro")
            end
            if finalVal == 1 and hasGuid(c, "d6a951") then
                FS4.Notifier.notify({ category = "TRIGGER", title = "Moeda Perdida do Pai (" .. FS4.Config.getColorName(c) .. "): pode forcar reroll!", reason = "Motivo: Alguem rolou 1.", color = c })
            end
            if finalVal == 5 and hasGuid(c, "f52fb7") then
                FS4.Notifier.notify({ category = "TRIGGER", title = "Pagina Perdida (" .. FS4.Config.getColorName(c) .. "): pode forcar reroll!", reason = "Motivo: Alguem rolou 5.", color = c })
            end
        end
    end

    function TExtra.onDeclareAttack(attackerColor)
        -- Cerebro do Bob (4afd09): ao declarar ataque, rola d6 (1-2 monstro, 3-4 jogador, 5-6 voce)
        if hasGuid(attackerColor, "4afd09") then
            FS4.Stack.rollThen(attackerColor, attackerColor, "Cerebro do Bob", { kind = "bobsBrainRoll" })
        end
    end

    -- Cartas que rolam um dado e aplicam (Stack.rollThen): effect.roll e o resultado
    FS4.CardEngine.KINDS.bobsBrainRoll = function(effect, color)
        local roll = effect.roll
        if roll <= 2 then
            FS4.CardEngine.openTargetPicker(color, "Cerebro do Bob (" .. tostring(roll) .. ") — 1 Dano em Monstro", { kind = "damageMonster", amount = 1 }, "chooseMonster")
        elseif roll <= 4 then
            FS4.CardEngine.openTargetPicker(color, "Cerebro do Bob (" .. tostring(roll) .. ") — 1 Dano em Jogador", { kind = "dealDamage", amount = 1 }, "choosePlayer")
        else
            FS4.Notifier.notify({ category = "MORTE", title = "Cerebro do Bob rolou " .. tostring(roll) .. ": voce sofre 1 de dano", reason = "Motivo: Ao declarar um ataque, 5-6 no dado do Cerebro do Bob (nao e o dado do ataque).", color = color })
            FS4.CardEngine.dealNonCombatDamageToPlayer(color, 1, "Cerebro do Bob")
        end
        return true
    end

    FS4.CardEngine.KINDS.telepathyRoll = function(effect, color)
        FS4.State.data.telepathyRoll = effect.roll
        FS4.Notifier.notify({ category = "TRIGGER", title = "Telepatia para Leigos: guardou d6 = " .. tostring(effect.roll), reason = "Motivo: Pode alterar sua proxima rolagem neste turno para " .. tostring(effect.roll) .. ".", color = color })
        return true
    end

    FS4.CardEngine.KINDS.whiteBeanRoll = function(effect, color)
        if effect.roll == 6 then
            local obj = effect.cardGuid and getObjectFromGUID(effect.cardGuid) or nil
            if FS4.TableAPI.isValid(obj) then obj.setRotationSmooth({ 0, FS4.Config.COLOR_INFO[color].rotY, 0 }, false, false) end
            FS4.Notifier.notify({ category = "TRIGGER", title = "Feijao Branco (6!): recarregado!", reason = "Motivo: Rolou 6 — Feijao Branco recarregou automaticamente.", color = color })
        else
            FS4.Notifier.notify({ category = "TRIGGER", title = "Feijao Branco (" .. tostring(effect.roll) .. "): nao recarregou", reason = "Motivo: Precisava de 6 para recarregar.", color = color })
        end
        return true
    end

    function TExtra.onShopBuy(buyerColor)
        -- Caixa do Keeper (932532): quando outro jogador compra da loja, dono ganha +2c e +1 Loot!
        for _, c in ipairs(getOtherPlayers(buyerColor)) do
            if hasGuid(c, "932532") then
                FS4.TableAPI.changeCoins(c, 2)
                FS4.TableAPI.drawLootToPlayer(c, 1)
                FS4.Notifier.notify({ category = "LOJA", title = "Caixa do Keeper (" .. FS4.Config.getColorName(c) .. "): +2c e +1 Loot!", reason = "Motivo: " .. FS4.Config.getColorName(buyerColor) .. " comprou um item da Loja.", color = c })
            end
        end
    end

    function TExtra.onOtherGainCoins(gainerColor)
        -- Ima (c16589): quando outro jogador ganhar moedas, ele da 1c pro dono do Ima!
        for _, c in ipairs(getOtherPlayers(gainerColor)) do
            if hasGuid(c, "c16589") then
                if FS4.TableAPI.getCoins(gainerColor) <= 0 then return end
                FS4.TableAPI.changeCoins(gainerColor, -1)
                FS4.TableAPI.changeCoins(c, 1, true, true) -- receber nao e ganhar
                FS4.Notifier.notify({ category = "TRIGGER", title = "Ima: " .. FS4.Config.getColorName(gainerColor) .. " deu 1c a " .. FS4.Config.getColorName(c), reason = "Motivo: Outro jogador ganhou moedas.", color = c })
            end
        end
    end

    FS4.TreasuresExtra = TExtra
end
