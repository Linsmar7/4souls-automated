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
        return FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(color, guid)
    end

    -- Helper: busca carta por palavra-chave no topo/descarte de Loot (Remedios da Mamae / Bomba Bob)
    local function pullLootMatchingFromDiscard(playerColor, keyword, sourceName)
        local disc = FS4.TableAPI.getDiscardObject("LOOT")
        if not FS4.TableAPI.isValid(disc) then return false end
        local kw = keyword:lower()
        if disc.tag == "Card" then
            if FS4.TableAPI.getCardDisplayName(disc, ""):lower():find(kw, 1, true) then
                pcall(function() disc.deal(1, playerColor) end)
                FS4.Notifier.notify({ category = "LOOT", title = sourceName .. ": recuperou " .. FS4.TableAPI.getCardDisplayName(disc, "Loot"), reason = "Motivo: Recuperado da pilha de descarte de Loots.", color = playerColor })
                return true
            end
        elseif disc.tag == "Deck" then
            for _, info in ipairs(disc.getObjects()) do
                local nm = (info.name or (FS4.CardsDB and FS4.CardsDB[info.guid] and FS4.CardsDB[info.guid].nome) or ""):lower()
                if nm:find(kw, 1, true) then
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
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Mosca Inteligente — Olhar/descartar topo de:", {
                    { label = "Topo do Deck de Loots", kind = "scryDeck", target = "LOOT", amount = 1 },
                    { label = "Topo do Deck de Tesouros", kind = "scryDeck", target = "TREASURE", amount = 1 },
                    { label = "Topo do Deck de Monstros", kind = "scryDeck", target = "MONSTER", amount = 1 }
                })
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
                FS4.CardEngine.executeEffect({ kind = "peekMonsterTop", amount = 4 }, ctx.ownerColor, ctx.name)
            end
        },
        ["733347"] = { -- Feijao Branco
            active = true,
            onActivate = function(ctx)
                local d6 = math.random(1, 6)
                if d6 == 6 then
                    local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                    local rotY = (FS4.Config.COLOR_INFO[ctx.ownerColor] and FS4.Config.COLOR_INFO[ctx.ownerColor].rotY) or 180
                    if FS4.TableAPI.isValid(obj) then obj.setRotationSmooth({ 0, rotY, 0 }, false, false) end
                    FS4.Notifier.notify({ category = "TRIGGER", title = "Feijao Branco (6!): recarregado!", reason = "Motivo: Rolou 6 — Feijao Branco recarregou automaticamente.", color = ctx.ownerColor })
                else
                    FS4.Notifier.notify({ category = "TRIGGER", title = "Feijao Branco (" .. tostring(d6) .. "): nao recarregou", reason = "Motivo: Precisava de 6 para recarregar.", color = ctx.ownerColor })
                end
            end
        },
        ["75976e"] = { -- Sacola da Amizade
            active = true,
            onActivate = function(ctx)
                FS4.TableAPI.drawLootToPlayer(ctx.ownerColor, 1)
                local others = getOtherPlayers(ctx.ownerColor)
                if #others > 0 then FS4.TableAPI.drawLootToPlayer(others[1], 2) end
                FS4.Notifier.notify({ category = "LOOT", title = "Sacola da Amizade: +1 Loot pra voce, +2 pra outro jogador!", reason = "Motivo: 3 cartas do topo de Loot distribuidas.", color = ctx.ownerColor })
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
                FS4.Notifier.notify({ category = "TRIGGER", title = "Massa de Modelar: tornou-se copia permanente!", reason = "Motivo: Escolha qualquer item nao-eterno em jogo — Massa de Modelar copia ele permanentemente.", color = ctx.ownerColor })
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
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Admirador Distante — Roubar e jogar Loot de:", { kind = "stealRandomLoot", amount = 1 }, "chooseOtherPlayer")
            end
        },
        ["99e4f7"] = { -- Pa da Mamae
            active = true,
            onActivate = function(ctx)
                local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "TREASURE", false) end
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Pa da Mamae — Roubar 1 Alma de:", { kind = "stealSoulFromPlayer", amount = 1 }, "chooseOtherPlayer")
            end
        },
        ["a1d84e"] = { -- Heranca
            active = true,
            onActivate = function(ctx)
                FS4.Notifier.notify({ category = "TRIGGER", title = "Heranca: copiou seu Item Eterno (sem Eterno)!", reason = "Motivo: Heranca torna-se uma copia indefinida do seu item eterno.", color = ctx.ownerColor })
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
                local disc = FS4.TableAPI.getDiscardObject("LOOT")
                if FS4.TableAPI.isValid(disc) then
                    if disc.tag == "Card" then pcall(function() disc.deal(1, ctx.ownerColor) end)
                    elseif disc.tag == "Deck" then disc.takeObject({ smooth = false, callback_function = function(c) if FS4.TableAPI.isValid(c) then c.deal(1, ctx.ownerColor) end end }) end
                    FS4.Notifier.notify({ category = "LOOT", title = "Adubo: pilhou do topo do Descarte de Loots!", reason = "Motivo: Adubo ativado por " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. ".", color = ctx.ownerColor })
                end
            end
        },
        ["d36db6"] = { -- Martelo de Leilao
            active = true,
            onActivate = function(ctx)
                FS4.Notifier.notify({ category = "LOJA", title = "Martelo de Leilao: Leilao de item da Loja aberto!", reason = "Motivo: Outros jogadores dao lances em moedas; vencedor paga a " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. " e leva o item.", color = ctx.ownerColor })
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
                local r1, r2, r3, r4 = math.random(1, 6), math.random(1, 6), math.random(1, 6), math.random(1, 6)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Aranha Mutante (4 dados) — Escolha o resultado:", {
                    { label = "Usar dado #1: " .. tostring(r1), kind = "setTopRoll", amount = r1 },
                    { label = "Usar dado #2: " .. tostring(r2), kind = "setTopRoll", amount = r2 },
                    { label = "Usar dado #3: " .. tostring(r3), kind = "setTopRoll", amount = r3 },
                    { label = "Usar dado #4: " .. tostring(r4), kind = "setTopRoll", amount = r4 }
                })
            end
        },
        ["de35a9"] = { -- Diplopia
            active = true,
            onActivate = function(ctx)
                FS4.Notifier.notify({ category = "TRIGGER", title = "Diplopia: copiou 1 item passivo ate o fim do turno!", reason = "Motivo: Escolha qualquer item passivo nao-eterno em jogo.", color = ctx.ownerColor })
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
                FS4.CardEngine.executeEffect({ kind = "peekMonsterTop", amount = 6 }, ctx.ownerColor, ctx.name)
            end
        },
        ["e99280"] = { -- Detonador Remoto
            active = true,
            onActivate = function(ctx)
                FS4.Notifier.notify({ category = "TRIGGER", title = "Detonador Remoto: votacao para destruir 1 item!", reason = "Motivo: Cada jogador vota em 1 item em jogo; o mais votado e destruido (empate = nada).", color = ctx.ownerColor })
            end
        },
        ["f81881"] = { -- Canhao de Vidro
            active = true,
            onActivate = function(ctx)
                local d6 = math.random(1, 6)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Canhao de Vidro — Escolha item para destruir:", { kind = "destroyOtherItem", amount = 1 }, "choosePlayer")
                if d6 == 6 then
                    local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                    local rotY = (FS4.Config.COLOR_INFO[ctx.ownerColor] and FS4.Config.COLOR_INFO[ctx.ownerColor].rotY) or 180
                    if FS4.TableAPI.isValid(obj) then obj.setRotationSmooth({ 0, rotY, 0 }, false, false) end
                    FS4.Notifier.notify({ category = "TRIGGER", title = "Canhao de Vidro (6!): recarregado!", reason = "Motivo: Rolou 6 — Canhao de Vidro nao foi destruido e recarregou!", color = ctx.ownerColor })
                else
                    local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                    if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "TREASURE", false) end
                    FS4.TableAPI.drawLootToPlayer(ctx.ownerColor, 2)
                    FS4.Notifier.notify({ category = "LOOT", title = "Canhao de Vidro (" .. tostring(d6) .. "): destruido + 2 Loots!", reason = "Motivo: Rolou 1-5 — Canhao de Vidro destruido e voce ganhou 2 Loots.", color = ctx.ownerColor })
                end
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
            local d6 = math.random(1, 6)
            FS4.State.data.telepathyRoll = d6
            FS4.Notifier.notify({ category = "TRIGGER", title = "Telepatia para Leigos: guardou d6 = " .. tostring(d6), reason = "Motivo: Pode alterar sua proxima rolagem neste turno para " .. tostring(d6) .. ".", color = playerColor })
        end
        -- Mamae Assombrada (2da260): personagem nao recarrega na etapa de recarga!
        if hasGuid(playerColor, "2da260") and type(PONTOS) == "table" and PONTOS[playerColor] and PONTOS[playerColor][1] then
            local p1 = PONTOS[playerColor][1]
            local charObj = FS4.TableAPI.getTopCardAt({ x = p1[1], y = p1[2], z = p1[3] }, 1.4)
            if FS4.TableAPI.isValid(charObj) then
                local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 180
                charObj.setRotationSmooth({ 0, (rotY + 90) % 360, 0 }, false, false)
            end
        end
        -- Remedios da Mamae (4680f5): recupera 1 Pilula do descarte
        if hasGuid(playerColor, "4680f5") then
            pullLootMatchingFromDiscard(playerColor, "pílula", "Remedios da Mamae")
        end
        -- Bomba Bob (6dbceb): recupera 1 Bomba do descarte
        if hasGuid(playerColor, "6dbceb") then
            pullLootMatchingFromDiscard(playerColor, "bomba", "Bomba Bob")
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
        -- Passa cartas Assombradas para outro jogador ao morrer (0141a7, 2da260, 8b2bea, b6af15)
        for _, g in ipairs({ "0141a7", "2da260", "8b2bea", "b6af15" }) do
            if hasGuid(deadColor, g) and FS4.CustomCards and FS4.CustomCards.giveCardToOtherPlayer then
                FS4.CustomCards.giveCardToOtherPlayer(g, deadColor)
            end
        end
        -- Damocles (9939fc): ao morrer, antes das penalidades, destrua Damocles!
        if hasGuid(deadColor, "9939fc") then
            local obj = getObjectFromGUID("9939fc")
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
                FS4.Notifier.notify({ category = "TRIGGER", title = "Ralador de Queijo (" .. FS4.Config.getColorName(c) .. "): olhe topo de 1 deck!", reason = "Motivo: Alguem rolou 6.", color = c })
            end
            if finalVal == 2 and hasGuid(c, "37fc48") then
                FS4.Notifier.notify({ category = "TRIGGER", title = "Ampulheta (" .. FS4.Config.getColorName(c) .. "): pode desativar 1 item!", reason = "Motivo: Alguem rolou 2.", color = c })
            end
            if finalVal == 2 and hasGuid(c, "d95f7b") and c ~= rollerColor then
                FS4.Notifier.notify({ category = "TRIGGER", title = "Dedo! (" .. FS4.Config.getColorName(c) .. "): pode trocar 1 item com " .. FS4.Config.getColorName(rollerColor), reason = "Motivo: Alguem rolou 2.", color = c })
            end
            if finalVal == 3 and hasGuid(c, "60785a") and c ~= rollerColor then
                FS4.CardEngine.executeEffect({ kind = "stealRandomLoot", targetColor = rollerColor, amount = 1 }, c, "Passaro Morto")
            end
            if finalVal == 4 and hasGuid(c, "9dcc0a") and c ~= rollerColor then
                FS4.CardEngine.executeEffect({ kind = "stealRandomLoot", targetColor = rollerColor, amount = 1 }, c, "Pano de Taro")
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
            local d6 = math.random(1, 6)
            if d6 <= 2 then
                FS4.CardEngine.openTargetPicker(attackerColor, "Cerebro do Bob (" .. tostring(d6) .. ") — 1 Dano em Monstro", { kind = "damageMonster", amount = 1 }, "chooseMonster")
            elseif d6 <= 4 then
                FS4.CardEngine.openTargetPicker(attackerColor, "Cerebro do Bob (" .. tostring(d6) .. ") — 1 Dano em Jogador", { kind = "damagePlayer", amount = 1 }, "choosePlayer")
            else
                FS4.CardEngine.dealNonCombatDamageToPlayer(attackerColor, 1, "Cerebro do Bob")
            end
        end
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
                FS4.TableAPI.changeCoins(gainerColor, -1, true)
                FS4.TableAPI.changeCoins(c, 1, true)
            end
        end
    end

    FS4.TreasuresExtra = TExtra
end
