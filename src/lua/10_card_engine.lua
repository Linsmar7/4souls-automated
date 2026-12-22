-- ============================================================================
-- 10_card_engine.lua — Motor Orientado a Dados de Efeitos e Triggers de Cartas
-- Escaneia a mesa real dos jogadores, dispara triggers de Inicio/Fim de Turno,
-- aplica passivos de Loja/Combate, triggers de Morte e resolve Loots na Pilha.
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = {}

    local function normName(name)
        name = tostring(name or ""):lower()
        name = name:gsub("^%s+", ""):gsub("%s+$", "")
        return name
    end

    -- ------------------------------------------------------------------------
    -- REGRAS DE TESOUROS, ITENS INICIAIS E PERSONAGENS (chave = nome normalizado)
    -- ------------------------------------------------------------------------
    local BOARD_RULES = {
        -- DESCONTOS E LOJA
        ["steam sale"] = {
            shopDiscount = 5,
            desc = "Itens da Loja custam 5c a menos (preco 5c)"
        },
        ["membership card"] = {
            shopDiscount = 3,
            desc = "Desconto na Loja (-3c)"
        },
        ["more options"] = {
            onTurnStart = { kind = "extraShopBuy", amount = 1, desc = "+1 compra adicional na Loja neste turno" }
        },
        ["there's options"] = {
            onTurnStart = { kind = "reminder", desc = "Lembrete: voce pode olhar cartas extras ao comprar/ganhar tesouros" }
        },
        ["restock"] = {
            onTurnStart = { kind = "reminder", desc = "Voce pode trocar itens da loja (use o botao Trocar na mesa)" }
        },

        -- TRIGGERS DE INICIO DE TURNO (MOEDAS, LOOTS, JOGADAS EXTRAS, ROLAGENS)
        ["mom's purse"] = {
            onTurnStart = { kind = "drawLoot", amount = 1, desc = "+1 Loot extra no inicio do seu turno" }
        },
        ["starter deck"] = {
            onTurnStart = { kind = "extraLootPlay", amount = 1, desc = "+1 jogada de Loot extra neste turno" }
        },
        ["polydactyly"] = {
            onTurnStart = { kind = "extraLootPlay", amount = 1, desc = "+1 jogada de Loot extra neste turno" }
        },
        ["the relic"] = {
            onTurnStart = { kind = "drawLoot", amount = 1, desc = "+1 Loot no inicio do turno" }
        },
        ["sack head"] = {
            onTurnStart = { kind = "drawLoot", amount = 1, desc = "+1 Loot extra no inicio do turno" }
        },
        ["mom's coin purse"] = {
            onTurnStart = { kind = "gainCoins", amount = 2, desc = "+2c no inicio do turno" }
        },
        ["eye of greed"] = {
            onTurnStart = { kind = "gainCoins", amount = 1, desc = "+1c no inicio do turno" }
        },
        ["piggy bank"] = {
            onTurnStart = { kind = "gainCoins", amount = 1, desc = "+1c no inicio do turno" }
        },
        ["greed's gullet"] = {
            onTurnStart = { kind = "gainCoins", amount = 2, desc = "+2c no inicio do turno" }
        },
        ["dark bum"] = {
            onTurnStart = { kind = "reminder", desc = "Role 1 dado: 1-2 ganha 3c, 3-4 compra 1 Loot, 5-6 sofre 1 dano" }
        },
        ["mystery sack"] = {
            onTurnStart = { kind = "reminder", desc = "Role 1 dado para ganhar moedas ou Loots" }
        },
        ["lil chest"] = {
            onTurnStart = { kind = "reminder", desc = "Role 1 dado no inicio do turno para premio do bau" }
        },
        ["cambion conception"] = {
            onTurnStart = { kind = "reminder", desc = "Cheque contadores de dano acumulados para ganhar Tesouro" }
        },
        ["contract from below"] = {
            onTurnStart = { kind = "reminder", desc = "Voce pode destruir 2 itens para roubar 1 item de outro jogador" }
        },
        ["empty vessel"] = {
            onTurnStart = { kind = "emptyVessel", desc = "Se tiver 0 moedas ganha +1c; se tiver 0 cartas na mao compra 1 Loot" }
        },
        ["mom's box"] = {
            onTurnEnd = { kind = "drawLoot", amount = 1, desc = "+1 Loot no fim do turno (descarte 1 se aplicavel)" }
        },

        -- PASSIVOS DE ROLAGEM DE COMBATE (+1 NA ROLAGEM DE ATAQUE)
        ["sacred heart"] = {
            combatRollBonus = 1,
            desc = "+1 nas rolagens de ataque (Sacred Heart)"
        },
        ["the halo"] = {
            combatRollBonus = 1,
            desc = "+1 nas rolagens de ataque (The Halo)"
        },
        ["synthoil"] = {
            combatRollBonus = 1,
            desc = "+1 nas rolagens de ataque (Synthoil)"
        },
        ["meat!"] = {
            combatRollBonus = 1,
            desc = "+1 nas rolagens de ataque (Meat!)"
        },
        ["pentagram"] = {
            combatRollBonus = 1,
            desc = "+1 nas rolagens de ataque (Pentagram)"
        },
        ["lucky foot"] = {
            combatRollBonus = 1,
            desc = "+1 em rolagens de ataque (Lucky Foot)"
        },
        ["dad's lost coin"] = {
            combatRollBonus = 1,
            desc = "+1 em rolagens de ataque (Dad's Lost Coin)"
        },
        ["champion belt"] = {
            combatRollBonus = 1,
            desc = "+1 nas rolagens de ataque e ataque extra (Champion Belt)"
        },
        ["curved horn"] = {
            firstAttackDamageBonus = 1,
            desc = "+1 de ATK na primeira rolagem de ataque do turno (Chifre Curvo)"
        },
        ["chifre curvo"] = {
            firstAttackDamageBonus = 1,
            desc = "+1 de ATK na primeira rolagem de ataque do turno (Chifre Curvo)"
        },
        ["cancer"] = {
            firstRollOfTurnBonus = 1,
            desc = "+1 na primeira jogada de dados a cada turno (Cancer)"
        },
        ["câncer"] = {
            firstRollOfTurnBonus = 1,
            desc = "+1 na primeira jogada de dados a cada turno (Cancer)"
        },
        ["mom's knife"] = {
            onTurnStart = { kind = "extraAttack", amount = 1, desc = "+1 ataque extra disponivel no turno" }
        },

        -- TRIGGERS AO DERROTAR MONSTROS
        ["midas' touch"] = {
            onMonsterKilled = { kind = "gainCoins", amount = 3, desc = "+3c ao matar um monstro" }
        },
        ["sack of pennies"] = {
            onMonsterKilled = { kind = "gainCoins", amount = 1, desc = "+1c ao matar um monstro" }
        },
        ["gimpy"] = {
            onMonsterKilled = { kind = "drawLoot", amount = 1, desc = "+1 Loot ao matar um monstro" }
        },
        ["infestação"] = {
            onMonsterKilled = { kind = "drawLoot", amount = 1, desc = "+1 Loot ao matar um monstro (Infestacao)" }
        },
        ["infestation"] = {
            onMonsterKilled = { kind = "drawLoot", amount = 1, desc = "+1 Loot ao matar um monstro" }
        },
        ["guppy's tail"] = {
            onMonsterKilled = { kind = "drawLoot", amount = 1, desc = "+1 Loot ao derrotar monstro" }
        },
        ["sede de sangue"] = {
            onMonsterKilled = { kind = "reminder", desc = "Sede de Sangue: lembre-se do bonus de ataque neste turno" }
        },
        ["saco-de-lixo"] = {
            onMonsterKilled = { kind = "gainCoins", amount = 1, desc = "+1c (Saco-de-Lixo / Bum-bo)" }
        },

        -- TRIGGERS DE MONSTROS AO SOFRER DANO DE COMBATE
        ["parabite"] = {
            onCombatDamageTaken = { kind = "attackerNextRollPenalty", amount = 1, desc = "Cada vez que sofre dano de combate, o atacante recebe -1 na proxima rolagem de ataque neste turno" }
        },
        ["mordizita"] = {
            onCombatDamageTaken = { kind = "attackerNextRollPenalty", amount = 1, desc = "Cada vez que sofre dano de combate, o atacante recebe -1 na proxima rolagem de ataque neste turno" }
        },

        -- TRIGGERS AO MORRER
        ["trapos de lázaro"] = {
            onPlayerDeath = { kind = "gainTreasure", amount = 1, desc = "Trapos de Lazaro: ao morrer, ganha +1 Tesouro gratis!" }
        },
        ["lazarus' rags"] = {
            onPlayerDeath = { kind = "gainTreasure", amount = 1, desc = "Ao morrer, ganha +1 Tesouro gratis!" }
        },
        ["manto sagrado"] = {
            onPlayerDeath = { kind = "reminder", desc = "Manto Sagrado: se estava carregado, voce podia prevenir a morte!" }
        },
        ["holy mantle"] = {
            onPlayerDeath = { kind = "reminder", desc = "Holy Mantle: lembre-se de prevenir dano/morte se disponivel" }
        },
        ["dead cat"] = {
            onPlayerDeath = { kind = "reminder", desc = "Dead Cat: remova 1 marcador para prevenir a morte (ate 9 vidas)" }
        },
        ["1-up"] = {
            onPlayerDeath = { kind = "reminder", desc = "1-Up: destrua 1-Up para prevenir a morte e curar vida cheia!" }
        },
        ["guppy's collar"] = {
            onPlayerDeath = { kind = "reminder", desc = "Guppy's Collar: role 1 dado — em 4-6 previna a morte!" }
        }
    }

    -- ------------------------------------------------------------------------
    -- REGRAS DE CARTAS DE LOOT QUANDO RESOLVEM NA PILHA
    -- ------------------------------------------------------------------------
    local LOOT_RULES = {
        -- Moedas instantaneas
        ["a penny!"]          = { kind = "gainCoins", amount = 1,  desc = "+1c instantaneo" },
        ["2 cents!"]          = { kind = "gainCoins", amount = 2,  desc = "+2c instantaneo" },
        ["3 cents!"]          = { kind = "gainCoins", amount = 3,  desc = "+3c instantaneo" },
        ["4 cents!"]          = { kind = "gainCoins", amount = 4,  desc = "+4c instantaneo" },
        ["a nickel!"]         = { kind = "gainCoins", amount = 5,  desc = "+5c instantaneo" },
        ["a dime!"]           = { kind = "gainCoins", amount = 10, desc = "+10c instantaneo" },
        ["butt penny!"]       = { kind = "gainCoins", amount = 1,  desc = "+1c (+ efeito Butt Penny)" },
        ["bloody penny"]      = { kind = "gainCoins", amount = 1,  desc = "+1c (Bloody Penny)" },
        ["burnt penny"]       = { kind = "gainCoins", amount = 1,  desc = "+1c (Burnt Penny)" },
        ["charged penny"]     = { kind = "gainCoins", amount = 1,  desc = "+1c (Charged Penny)" },
        ["counterfeit penny"] = { kind = "gainCoins", amount = 1,  desc = "+1c (Counterfeit Penny)" },
        ["flat penny"]        = { kind = "gainCoins", amount = 1,  desc = "+1c (Flat Penny)" },
        ["sticky nickel"]     = { kind = "gainCoins", amount = 5,  desc = "+5c (Sticky Nickel)" },
        ["swallowed penny"]   = { kind = "gainCoins", amount = 1,  desc = "+1c (Swallowed Penny)" },

        -- Cancelamento na Pilha
        ["butter bean!"]      = { kind = "cancelNextOnStack", desc = "Anula o proximo item/efeito abaixo na Pilha!" },
        ["wait what?"]        = { kind = "cancelNextOnStack", desc = "Anula o proximo item/efeito abaixo na Pilha!" },

        -- Dano com escolha de alvo (Monstro OU Jogador!)
        ["bomb!"]             = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1, desc = "Causa 1 dano a um monstro ou jogador escolhido" },
        ["bomba!"]            = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1, desc = "Causa 1 dano a um monstro ou jogador escolhido" },
        ["gold bomb!"]        = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 3, desc = "Causa 3 de dano a um monstro ou jogador escolhido" },
        ["bomba dourada!"]    = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 3, desc = "Causa 3 de dano a um monstro ou jogador escolhido" },

        -- Vida temporaria
        ["soul heart"]        = { kind = "addTempLife", amount = 1, desc = "+1 de Vida temporaria ate o fim do turno" },
        ["black heart"]       = { kind = "addTempLife", amount = 1, desc = "+1 de Vida temporaria (causa 1 dano ao sofrer dano)" },
        ["the hierophant"]    = { kind = "addTempLife", amount = 2, desc = "+2 de Vida temporaria ate o fim do turno" },

        -- Rolagem / Dado
        ["dice shard"]        = { kind = "rerollNextOnStack", desc = "Rerola a rolagem de dado abaixo na Pilha!" },

        -- Economia / Turno / Almas
        ["two of diamonds"]   = { kind = "doubleCoins", desc = "Dobra suas moedas atuais instantaneamente!" },
        ["lost soul"]         = { kind = "lostSoul", desc = "Ganhe +1 Alma! Mova Lost Soul para sua area de Almas." },
        ["the fool"]          = { kind = "endTurnNow", desc = "Encerra o turno imediatamente (cancela combate em andamento)." },
        ["lil battery"]       = { kind = "reminder", desc = "Recarregue 1 item virado de qualquer jogador." },
        ["mega battery"]      = { kind = "reminder", desc = "Recarregue todos os itens de um jogador." },
        ["pills!"]            = { kind = "reminder", desc = "Role 1 dado para resolver o efeito da Pilula!" },
        ["wheel of fortune"]  = { kind = "reminder", desc = "Role 1 dado para resolver a Roda da Fortuna!" },
        ["the sun"]           = { kind = "reminder", desc = "Cura vida cheia e recarrega cartas / coloca no topo." }
    }

    -- ------------------------------------------------------------------------
    -- ESCANEAMENTO DA MESA DO JOGADOR (SLOTS 1..14 DE PONTOS[cor])
    -- ------------------------------------------------------------------------
    function CardEngine.scanPlayerBoard(playerColor)
        local found = {}
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then
            return found
        end

        local seenGuids = {}
        local pontos = PONTOS[playerColor]
        for idx = 1, 14 do
            local pt = pontos[idx]
            if pt then
                local pos = { x = pt[1], y = pt[2], z = pt[3] }
                local obj = FS4.TableAPI.getTopCardAt(pos, 1.35)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local guid = obj.getGUID()
                    if not seenGuids[guid] then
                        seenGuids[guid] = true
                        local name = FS4.TableAPI.getCardDisplayName(obj, "")
                        local dbEntry = FS4.CardsDB and FS4.CardsDB[guid] or nil
                        local rule = BOARD_RULES[normName(name)]
                        local customEffects = (dbEntry and type(dbEntry.efeitos) == "table") and dbEntry.efeitos or nil
                        table.insert(found, {
                            guid = guid,
                            slot = idx,
                            name = name,
                            obj = obj,
                            rule = rule,
                            customEffects = customEffects
                        })
                    end
                end
            end
        end

        return found
    end

    -- ------------------------------------------------------------------------
    -- EXECUTOR DE EFEITOS AUTOMATICOS (USADO POR TRIGGERS E LOOTS)
    -- ------------------------------------------------------------------------
    function CardEngine.executeEffect(effect, ownerColor, cardName)
        if type(effect) ~= "table" then return false end
        local kind = effect.kind
        local amount = tonumber(effect.amount) or 1
        local label = FS4.Config.getPlayerLabel(ownerColor)

        if kind == "gainCoins" then
            FS4.TableAPI.changeCoins(ownerColor, amount)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +" .. tostring(amount) .. "c (" .. label .. ")",
                reason = "Motivo: Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "loseCoins" then
            FS4.TableAPI.changeCoins(ownerColor, -amount)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": -" .. tostring(amount) .. "c (" .. label .. ")",
                reason = "Motivo: Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "dealDamage" or kind == "damageSelf" then
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                pcall(function() vc.call("FS4_causarDanoJogador", { dano = amount }) end)
            end
            FS4.Notifier.notify({
                category = "MORTE",
                title = cardName .. ": " .. label .. " sofreu " .. tostring(amount) .. " dano",
                reason = "Motivo: Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "damageAllPlayers" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            for _, pColor in ipairs(players) do
                local vc = FS4.TableAPI.getPlayerCounter(pColor, "Vida")
                if FS4.TableAPI.isValid(vc) then
                    pcall(function() vc.call("FS4_causarDanoJogador", { dano = amount }) end)
                end
            end
            FS4.Notifier.notify({
                category = "MORTE",
                title = cardName .. ": TODOS sofreram " .. tostring(amount) .. " dano!",
                reason = "Motivo: Efeito em area de " .. cardName .. " (" .. tostring(effect.desc or "") .. ")."
            })
            return true

        elseif kind == "doubleCoins" then
            local cur = FS4.TableAPI.getCoins(ownerColor)
            if cur > 0 then
                FS4.TableAPI.changeCoins(ownerColor, cur)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": moedas dobradas (" .. tostring(cur) .. "c -> " .. tostring(cur * 2) .. "c)",
                reason = "Motivo: Efeito automatico de " .. cardName .. " para " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "drawLoot" then
            FS4.TableAPI.drawLootToPlayer(ownerColor, amount)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +" .. tostring(amount) .. " Loot (" .. label .. ")",
                reason = "Motivo: Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "extraLootPlay" then
            FS4.State.data.lootPlaysMax = (FS4.State.data.lootPlaysMax or 1) + amount
            FS4.State.data.lootPlaysRemaining = (FS4.State.data.lootPlaysRemaining or 0) + amount
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +" .. tostring(amount) .. " jogada de Loot",
                reason = "Motivo: Efeito automatico de " .. cardName .. " para " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "extraShopBuy" then
            FS4.State.data.shopBuysMax = (FS4.State.data.shopBuysMax or 1) + amount
            FS4.State.data.shopBuysRemaining = (FS4.State.data.shopBuysRemaining or 0) + amount
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +" .. tostring(amount) .. " compra na Loja",
                reason = "Motivo: Efeito automatico de " .. cardName .. " para " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "extraAttack" then
            FS4.State.data.attacksMax = (FS4.State.data.attacksMax or 1) + amount
            FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + amount
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +" .. tostring(amount) .. " ataque extra",
                reason = "Motivo: Efeito automatico de " .. cardName .. " para " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "gainTreasure" then
            FS4.Shop.gainTopDeck(ownerColor, "Motivo: Efeito automatico de " .. cardName .. ".")
            return true

        elseif kind == "addTempLife" then
            local vidaCounter = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vidaCounter) then
                local cur = tonumber(vidaCounter.getVar("val")) or 2
                pcall(function() vidaCounter.call("setValue", cur + amount) end)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": +" .. tostring(amount) .. " Vida (" .. label .. ")",
                    reason = "Motivo: " .. cardName .. " aumentou a Vida de " .. tostring(cur) .. " para " .. tostring(cur + amount) .. ".",
                    color = ownerColor
                })
                return true
            end

        elseif kind == "damageCombatMonster" then
            if FS4.Combat and FS4.Combat.isActive() then
                local c = FS4.Combat.getCurrent()
                local slot = FS4.Config.MONSTER_SLOTS[c.slotId]
                local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
                if FS4.TableAPI.isValid(counter) then
                    local ok, res = pcall(function()
                        return counter.call("FS4_causarDanoMonstro", { dano = amount, atacante = ownerColor })
                    end)
                    if ok and type(res) == "table" and res.ok then
                        c.monsterHP = res.vidaDepois
                        FS4.Notifier.notify({
                            category = "MONSTRO",
                            title = cardName .. ": -" .. tostring(amount) .. " HP em " .. tostring(c.monsterName),
                            reason = "Motivo: Dano automatico de " .. cardName .. " (HP: " ..
                                     tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                            color = ownerColor
                        })
                        if res.morreu then
                            FS4.Combat.handleMonsterDefeated(c, res.guid, res.stats)
                        end
                        return true
                    end
                end
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. " resolvida (" .. tostring(amount) .. " dano)",
                reason = "Motivo: Sem combate ativo — clique direito no botao 'Atacar' de um monstro ou ajuste a vida do alvo.",
                color = ownerColor
            })
            return true

        elseif kind == "cancelNextOnStack" then
            if FS4.Stack and FS4.Stack.count() > 0 then
                local canceled = FS4.Stack.cancelTop(ownerColor)
                if canceled then
                    FS4.Notifier.notify({
                        category = "PILHA",
                        title = cardName .. " anulou " .. tostring(canceled.title or "efeito") .. "!",
                        reason = "Motivo: Efeito automatico de " .. cardName .. " cancelou o proximo item da Pilha.",
                        color = ownerColor
                    })
                    return true
                end
            end
            FS4.Notifier.notify({
                category = "PILHA",
                title = cardName .. " resolvida (nada abaixo na Pilha)",
                reason = "Motivo: Nao havia outro efeito abaixo de " .. cardName .. " na Pilha.",
                color = ownerColor
            })
            return true

        elseif kind == "rerollNextOnStack" then
            local nextTop = FS4.Stack and FS4.Stack.peek() or nil
            if nextTop and nextTop.type == "ROLAGEM" then
                FS4.Stack.rerollTop(ownerColor)
                return true
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. " resolvido",
                reason = "Motivo: Nenhuma rolagem encontrada logo abaixo na Pilha.",
                color = ownerColor
            })
            return true

        elseif kind == "emptyVessel" then
            local coins = FS4.TableAPI.getCoins(ownerColor)
            local hand = FS4.TableAPI.getHandCount(ownerColor)
            local applied = {}
            if coins == 0 then
                FS4.TableAPI.changeCoins(ownerColor, 1)
                table.insert(applied, "+1c (0 moedas)")
            end
            if hand == 0 then
                FS4.TableAPI.drawLootToPlayer(ownerColor, 1)
                table.insert(applied, "+1 Loot (mao vazia)")
            end
            if #applied > 0 then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Empty Vessel: " .. table.concat(applied, " e "),
                    reason = "Motivo: Condicao de Empty Vessel atendida por " .. label .. ".",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "endTurnNow" then
            if FS4.Combat and FS4.Combat.isActive() then
                FS4.Combat.endCombat("Cancelado por " .. cardName, true)
            end
            FS4.Notifier.notify({
                category = "TURNO",
                title = cardName .. ": turno encerrado!",
                reason = "Motivo: Efeito automatico de " .. cardName .. " encerrou o turno atual.",
                color = ownerColor
            })
            Wait.time(function()
                FS4.TurnEngine.passTurn(ownerColor)
            end, 0.4)
            return true

        elseif kind == "rechargeCardGuid" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            local itemOwner = effect.itemOwnerColor or ownerColor
            if FS4.TableAPI.isValid(card) then
                local rotY = (FS4.Config.COLOR_INFO[itemOwner] and FS4.Config.COLOR_INFO[itemOwner].rotY) or 0
                card.setRotationSmooth({ 0, rotY, 0 }, false, false)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cardName .. ": recarregou " .. FS4.TableAPI.getCardDisplayName(card, "Item"),
                    reason = "Motivo: Item escolhido recarregado automaticamente por " .. cardName .. ".",
                    color = ownerColor
                })
                return true
            end
            return false

        elseif kind == "rechargeChosenItem" then
            -- Busca cartas viradas (deitadas ~90 graus) na mesa do dono primeiro, depois dos demais jogadores
            local function isTapped(obj, pColor)
                local baseRot = (FS4.Config.COLOR_INFO[pColor] and FS4.Config.COLOR_INFO[pColor].rotY) or 0
                local curY = obj.getRotation().y or 0
                local diff = math.abs((curY - baseRot) % 360)
                if diff > 180 then diff = 360 - diff end
                return diff >= 55
            end

            local tappedChoices = {}
            local searchColors = { ownerColor }
            for _, c in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
                if c ~= ownerColor then table.insert(searchColors, c) end
            end

            for _, pColor in ipairs(searchColors) do
                local boardCards = CardEngine.scanPlayerBoard(pColor)
                for _, c in ipairs(boardCards) do
                    if #tappedChoices < 4 and FS4.TableAPI.isValid(c.obj) and isTapped(c.obj, pColor) then
                        local ownerTag = (pColor == ownerColor) and "" or (" (" .. FS4.Config.getColorName(pColor) .. ")")
                        table.insert(tappedChoices, {
                            label = "Recarregar: " .. c.name .. ownerTag,
                            kind = "rechargeCardGuid",
                            targetGuid = c.guid,
                            itemOwnerColor = pColor,
                            desc = "Item recarregado por " .. cardName
                        })
                    end
                end
            end

            if #tappedChoices == 0 then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cardName .. ": nenhum item virado para recarregar",
                    reason = "Motivo: Todos os itens/personagens na mesa ja estao recarregados.",
                    color = ownerColor
                })
                return true
            elseif #tappedChoices == 1 then
                return CardEngine.executeEffect(tappedChoices[1], ownerColor, cardName)
            else
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha Item", tappedChoices)
            end

        elseif kind == "rechargeAll" then
            local recharged = 0
            local boardCards = CardEngine.scanPlayerBoard(ownerColor)
            local rotY = (FS4.Config.COLOR_INFO[ownerColor] and FS4.Config.COLOR_INFO[ownerColor].rotY) or 0
            for _, c in ipairs(boardCards) do
                if FS4.TableAPI.isValid(c.obj) then
                    c.obj.setRotationSmooth({ 0, rotY, 0 }, false, false)
                    recharged = recharged + 1
                end
            end
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": recarregou " .. tostring(recharged) .. " carta(s) de " .. label,
                reason = "Motivo: Efeito automatico de " .. cardName .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "lostSoul" then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": +1 Alma para " .. label .. "!",
                reason = "Motivo: Lost Soul resolvida — coloque esta carta na sua area de Almas.",
                color = ownerColor
            })
            return true

        elseif kind == "reminder" then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. " (efeito resolvido)",
                reason = "Motivo: " .. tostring(effect.desc or "Resolva o texto da carta na mesa.") .. " (" .. label .. ")",
                color = ownerColor
            })
            return true
        end

        return false
    end

    -- ------------------------------------------------------------------------
    -- MOTOR DINAMICO: MULTIPLOS EFEITOS, TABELA DE DADO (d6) E MULTIPLA ESCOLHA
    -- ------------------------------------------------------------------------
    local function getTargetColors(targetMode, ownerColor)
        if targetMode == "allPlayers" then
            local p = FS4.State.data.activePlayers or {}
            return (#p > 0) and p or { ownerColor }
        elseif targetMode == "otherPlayers" then
            local out = {}
            for _, c in ipairs(FS4.State.data.activePlayers or {}) do
                if c ~= ownerColor then table.insert(out, c) end
            end
            return out
        elseif targetMode == "activePlayer" then
            return { FS4.State.data.activeColor or ownerColor }
        end
        return { ownerColor }
    end

    function CardEngine.openChoiceModal(playerColor, cardName, choices)
        if not FS4.Config.isValidPlayerColor(playerColor) or type(choices) ~= "table" or #choices == 0 then
            return false
        end
        FS4.State.data.pendingChoices = FS4.State.data.pendingChoices or {}
        FS4.State.data.pendingChoices[playerColor] = {
            cardName = cardName or "Carta",
            choices = choices
        }
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
        return true
    end

    function CardEngine.pickChoice(playerColor, idx)
        local pc = FS4.State.data.pendingChoices and FS4.State.data.pendingChoices[playerColor]
        if not pc or not pc.choices or not pc.choices[idx] then return false end
        local chosen = pc.choices[idx]
        local cardName = pc.cardName or "Carta"
        FS4.State.data.pendingChoices[playerColor] = nil
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
        CardEngine.executeEffect(chosen, playerColor, cardName)
        return true
    end

    function CardEngine.closeChoice(playerColor)
        if FS4.State.data.pendingChoices then
            FS4.State.data.pendingChoices[playerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
    end

    function CardEngine.resolveRollTable(rollTable, finalVal, ownerColor, cardName)
        if type(rollTable) ~= "table" then return false end
        for _, row in ipairs(rollTable) do
            local mn = tonumber(row.min) or 1
            local mx = tonumber(row.max) or 6
            if finalVal >= mn and finalVal <= mx then
                return CardEngine.executeEffect(row, ownerColor, tostring(cardName or "Dado") .. " (" .. tostring(finalVal) .. ")")
            end
        end
        return false
    end

    function CardEngine.openTargetPicker(playerColor, cardName, effect, targetMode)
        if not FS4.Config.isValidPlayerColor(playerColor) then return false end
        local allowMonsters = (targetMode == "chooseMonsterOrPlayer" or targetMode == "chooseMonster")
        local allowPlayers = (targetMode == "chooseMonsterOrPlayer" or targetMode == "choosePlayer")

        local monsters = {}
        if allowMonsters and FS4.Combat and FS4.Combat.classifyMonsterSlot then
            for i = 1, 5 do
                local k, info, mName = FS4.Combat.classifyMonsterSlot(i)
                if k == "MONSTRO" and info then
                    table.insert(monsters, {
                        slotId = i,
                        name = tostring(mName or ("Monstro " .. tostring(i))) .. " (" .. tostring(info.vida or "?") .. " HP)",
                        rawName = tostring(mName or ("Monstro " .. tostring(i)))
                    })
                end
            end
        end

        local players = {}
        if allowPlayers then
            local pList = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.Config.COLORS
            for _, c in ipairs(pList) do
                if FS4.Config.isValidPlayerColor(c) then
                    local selfTag = (c == playerColor) and " (Voce)" or ""
                    table.insert(players, {
                        color = c,
                        name = FS4.Config.getPlayerLabel(c) .. selfTag .. " (" .. tostring(FS4.TableAPI.getLife(c)) .. " HP)"
                    })
                end
            end
        end

        FS4.State.data.pendingTargets = FS4.State.data.pendingTargets or {}
        FS4.State.data.pendingTargets[playerColor] = {
            cardName = cardName or "Carta",
            effect = effect,
            monsters = monsters,
            players = players
        }
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(playerColor)
        end
        return true
    end

    function CardEngine.applyPickedTarget(ownerColor, targetType, idx)
        local pt = FS4.State.data.pendingTargets and FS4.State.data.pendingTargets[ownerColor]
        if not pt then return false end
        local cardName = pt.cardName or "Carta"
        local eff = pt.effect or {}
        local amount = tonumber(eff.amount) or 1

        FS4.State.data.pendingTargets[ownerColor] = nil
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(ownerColor)
        end

        if targetType == "m" then
            local m = pt.monsters and pt.monsters[idx]
            if not m then return false end
            local slot = FS4.Config.MONSTER_SLOTS[m.slotId]
            local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
            if FS4.TableAPI.isValid(counter) then
                local ok, res = pcall(function()
                    return counter.call("FS4_causarDanoMonstro", { dano = amount, atacante = ownerColor })
                end)
                if ok and type(res) == "table" and res.ok then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = cardName .. ": -" .. tostring(amount) .. " HP em " .. m.rawName,
                        reason = "Motivo: " .. FS4.Config.getPlayerLabel(ownerColor) .. " escolheu " .. m.rawName ..
                                 " como alvo de " .. cardName .. " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                        color = ownerColor
                    })
                    if res.morreu and FS4.Combat and FS4.Combat.handleMonsterDefeated then
                        FS4.Combat.handleMonsterDefeated({
                            slotId = m.slotId,
                            attackerColor = ownerColor,
                            monsterName = m.rawName
                        }, res.guid, res.stats)
                    end
                    return true
                end
            end
            return false
        elseif targetType == "p" then
            local p = pt.players and pt.players[idx]
            if not p then return false end
            local effCopy = {}
            for k, v in pairs(eff) do effCopy[k] = v end
            effCopy.target = "self"
            return CardEngine.executeEffect(effCopy, p.color, cardName)
        end
        return false
    end

    function CardEngine.closeTargetPicker(ownerColor)
        if FS4.State.data.pendingTargets then
            FS4.State.data.pendingTargets[ownerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(ownerColor)
        end
    end

    function CardEngine.runEffectDef(ef, ownerColor, cardName)
        if type(ef) ~= "table" then return false end
        local mode = ef.mode or (ef.rollTable and "rollTable") or (ef.choices and "choice") or "simple"

        if mode == "rollTable" and type(ef.rollTable) == "table" then
            local d6 = math.random(1, 6)
            FS4.Stack.push({
                type = "ROLAGEM",
                ownerColor = ownerColor,
                title = tostring(cardName) .. " (d6)",
                details = "Motivo: Tabela de dado automatica de " .. tostring(cardName) .. " (d6 = " .. tostring(d6) .. ").",
                rollBase = d6,
                rollMod = 0,
                rollSource = "CARD_ROLL",
                rollTable = ef.rollTable,
                cardName = cardName
            })
            return true
        elseif mode == "choice" and type(ef.choices) == "table" then
            return CardEngine.openChoiceModal(ownerColor, cardName, ef.choices)
        else
            if ef.target == "chooseMonsterOrPlayer" or ef.target == "chooseMonster" or ef.target == "choosePlayer" then
                return CardEngine.openTargetPicker(ownerColor, cardName, ef, ef.target)
            end
            local targets = getTargetColors(ef.target, ownerColor)
            local any = false
            for _, tColor in ipairs(targets) do
                if CardEngine.executeEffect(ef, tColor, cardName) then
                    any = true
                end
            end
            return any
        end
    end

    -- ------------------------------------------------------------------------
    -- ATIVACAO AUTOMATICA DO PERSONAGEM (ao virar 90 graus ou clicar Ativar Pers.)
    -- ------------------------------------------------------------------------
    local recentActivations = {}

    function CardEngine.activateCharacter(playerColor, charObj)
        if not FS4.Config.isValidPlayerColor(playerColor) then return false end
        local now = Time.time or 0
        if recentActivations[playerColor] and (now - recentActivations[playerColor]) < 1.2 then
            return false
        end
        recentActivations[playerColor] = now

        -- Localiza a carta do Personagem do jogador se nao foi passada
        if not FS4.TableAPI.isValid(charObj) and type(PONTOS) == "table" and PONTOS[playerColor] then
            local p1 = PONTOS[playerColor][1]
            if p1 then
                charObj = FS4.TableAPI.getTopCardAt({ x = p1[1], y = p1[2], z = p1[3] }, 1.4)
            end
        end

        local charGuid = FS4.TableAPI.isValid(charObj) and charObj.getGUID() or nil
        local charName = FS4.TableAPI.isValid(charObj) and FS4.TableAPI.getCardDisplayName(charObj, "Personagem") or "Personagem"
        local dbEntry = charGuid and FS4.CardsDB and FS4.CardsDB[charGuid] or nil

        -- Se o personagem tem efeitos 'onActivate' cadastrados no Revisor HTML, executa TODOS!
        local ranCustom = false
        if dbEntry and type(dbEntry.efeitos) == "table" then
            for _, ef in ipairs(dbEntry.efeitos) do
                if ef.trigger == "onActivate" then
                    CardEngine.runEffectDef(ef, playerColor, charName)
                    ranCustom = true
                end
            end
        end

        -- Padrao oficial da maioria dos personagens de Four Souls: +1 jogada de Loot no turno!
        if not ranCustom then
            FS4.State.data.lootPlaysMax = (FS4.State.data.lootPlaysMax or 1) + 1
            FS4.State.data.lootPlaysRemaining = (FS4.State.data.lootPlaysRemaining or 0) + 1
            FS4.Notifier.notify({
                category = "LOOT",
                title = FS4.Config.getPlayerLabel(playerColor) .. " ativou " .. charName .. " (+1 Loot)",
                reason = "Motivo: Habilidade de ativacao do personagem concedeu +1 jogada de Loot adicional neste turno.",
                color = playerColor
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end

        return true
    end

    -- Verifica cartas com trigger onRollNumber quando qualquer dado resolve na Pilha
    function CardEngine.onAnyRollResolved(rollerColor, finalVal)
        local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
        for _, pColor in ipairs(players) do
            local cards = CardEngine.scanPlayerBoard(pColor)
            for _, c in ipairs(cards) do
                if c.customEffects then
                    for _, ef in ipairs(c.customEffects) do
                        if ef.trigger == "onRollNumber" and tonumber(ef.rollNumber) == tonumber(finalVal) then
                            CardEngine.runEffectDef(ef, pColor, c.name)
                        end
                    end
                end
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- GANCHOS AUTOMATIZADOS DE TURNO, LOJA, COMBATE, MORTE E LOOTS
    -- ------------------------------------------------------------------------

    function CardEngine.triggerBoardHook(hookName, playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local fired = 0
        local hookLabel = (hookName == "onTurnStart") and "Inicio do Turno" or "Fim do Turno"

        for _, c in ipairs(cards) do
            local matchedCustom = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == hookName then
                        matchedCustom = true
                        fired = fired + 1
                        if ef.mode == "rollTable" or ef.mode == "choice" then
                            CardEngine.runEffectDef(ef, playerColor, c.name)
                        else
                            FS4.Stack.push({
                                type = "TRIGGER",
                                ownerColor = playerColor,
                                title = c.name .. " (" .. hookLabel .. ")",
                                details = "Motivo: " .. tostring(ef.desc or ("Trigger de " .. hookLabel)),
                                cardGuid = c.guid,
                                effect = { kind = ef.kind, amount = ef.amount or 1, desc = ef.desc, targetColor = playerColor }
                            })
                        end
                    end
                end
            end
            if not matchedCustom and c.rule and c.rule[hookName] then
                local eff = c.rule[hookName]
                fired = fired + 1
                FS4.Stack.push({
                    type = "TRIGGER",
                    ownerColor = playerColor,
                    title = c.name .. " (" .. hookLabel .. ")",
                    details = "Motivo: Carta na mesa de " .. FS4.Config.getPlayerLabel(playerColor) ..
                              " disparou no " .. hookLabel .. " — " .. tostring(eff.desc or "") .. ".",
                    cardGuid = c.guid,
                    effect = {
                        kind = eff.kind,
                        amount = eff.amount or 1,
                        desc = eff.desc,
                        targetColor = playerColor
                    }
                })
            end
        end
        return fired
    end

    function CardEngine.getShopDiscount(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalDiscount = 0
        local sources = {}
        for _, c in ipairs(cards) do
            local added = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "passive" and ef.kind == "shopDiscount" then
                        local v = tonumber(ef.amount) or 0
                        if v > 0 then
                            totalDiscount = totalDiscount + v
                            table.insert(sources, c.name .. " (-" .. tostring(v) .. "c)")
                            added = true
                        end
                    end
                end
            end
            if not added and c.rule and c.rule.shopDiscount then
                totalDiscount = totalDiscount + c.rule.shopDiscount
                table.insert(sources, c.name .. " (-" .. tostring(c.rule.shopDiscount) .. "c)")
            end
        end
        return totalDiscount, sources
    end

    function CardEngine.getCombatRollBonus(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalBonus = 0
        local sources = {}
        for _, c in ipairs(cards) do
            local added = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "passive" and ef.kind == "combatRollBonus" then
                        local v = tonumber(ef.amount) or 0
                        if v ~= 0 then
                            totalBonus = totalBonus + v
                            table.insert(sources, c.name .. " (+" .. tostring(v) .. ")")
                            added = true
                        end
                    end
                end
            end
            if not added and c.rule and c.rule.combatRollBonus then
                totalBonus = totalBonus + c.rule.combatRollBonus
                table.insert(sources, c.name .. " (+" .. tostring(c.rule.combatRollBonus) .. ")")
            end
        end
        return totalBonus, sources
    end

    function CardEngine.getFirstRollOfTurnBonus(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalBonus = 0
        local sources = {}
        for _, c in ipairs(cards) do
            local added = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "passive" and ef.kind == "firstRollOfTurnBonus" then
                        local v = tonumber(ef.amount) or 0
                        if v ~= 0 then
                            totalBonus = totalBonus + v
                            table.insert(sources, c.name .. " (+" .. tostring(v) .. ")")
                            added = true
                        end
                    end
                end
            end
            if not added and c.rule and c.rule.firstRollOfTurnBonus then
                totalBonus = totalBonus + c.rule.firstRollOfTurnBonus
                table.insert(sources, c.name .. " (+" .. tostring(c.rule.firstRollOfTurnBonus) .. ")")
            end
        end
        return totalBonus, sources
    end

    function CardEngine.getFirstAttackDamageBonus(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalBonus = 0
        local sources = {}
        for _, c in ipairs(cards) do
            local added = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "passive" and ef.kind == "firstAttackDamageBonus" then
                        local v = tonumber(ef.amount) or 0
                        if v > 0 then
                            totalBonus = totalBonus + v
                            table.insert(sources, c.name .. " (+" .. tostring(v) .. ")")
                            added = true
                        end
                    end
                end
            end
            if not added and c.rule and c.rule.firstAttackDamageBonus then
                totalBonus = totalBonus + c.rule.firstAttackDamageBonus
                table.insert(sources, c.name .. " (+" .. tostring(c.rule.firstAttackDamageBonus) .. ")")
            end
        end
        return totalBonus, sources
    end

    function CardEngine.onMonsterCombatDamaged(monsterGuid, monsterName, attackerColor)
        local dbEntry = monsterGuid and FS4.CardsDB and FS4.CardsDB[monsterGuid] or nil
        local matched = false
        if dbEntry and type(dbEntry.efeitos) == "table" then
            for _, ef in ipairs(dbEntry.efeitos) do
                if ef.trigger == "onCombatDamageTaken" then
                    matched = true
                    if ef.kind == "attackerNextRollPenalty" then
                        local pen = tonumber(ef.amount) or 1
                        FS4.State.data.nextAttackRollPenalty = (tonumber(FS4.State.data.nextAttackRollPenalty) or 0) + pen
                        FS4.Notifier.notify({
                            category = "TRIGGER",
                            title = tostring(monsterName) .. ": -" .. tostring(pen) .. " na proxima rolagem!",
                            reason = "Motivo: " .. tostring(ef.desc or "Efeito ao sofrer dano de combate."),
                            color = attackerColor
                        })
                    else
                        CardEngine.runEffectDef(ef, attackerColor, tostring(monsterName))
                    end
                end
            end
        end
        if not matched then
            local rule = BOARD_RULES[normName(monsterName)]
            if rule and rule.onCombatDamageTaken then
                local eff = rule.onCombatDamageTaken
                if eff.kind == "attackerNextRollPenalty" then
                    local pen = tonumber(eff.amount) or 1
                    FS4.State.data.nextAttackRollPenalty = (tonumber(FS4.State.data.nextAttackRollPenalty) or 0) + pen
                    FS4.Notifier.notify({
                        category = "TRIGGER",
                        title = tostring(monsterName) .. ": -" .. tostring(pen) .. " na proxima rolagem de ataque!",
                        reason = "Motivo: " .. tostring(eff.desc or "Efeito do monstro ao sofrer dano de combate."),
                        color = attackerColor
                    })
                else
                    CardEngine.executeEffect(eff, attackerColor, tostring(monsterName))
                end
            end
        end
    end

    function CardEngine.onMonsterKilled(playerColor, monsterName)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            local matched = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onMonsterKilled" then
                        CardEngine.runEffectDef(ef, playerColor, c.name)
                        matched = true
                    end
                end
            end
            if not matched and c.rule and c.rule.onMonsterKilled then
                CardEngine.executeEffect(c.rule.onMonsterKilled, playerColor, c.name)
            end
        end
    end

    function CardEngine.onPlayerDeath(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            local matched = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onPlayerDeath" then
                        CardEngine.runEffectDef(ef, playerColor, c.name)
                        matched = true
                    end
                end
            end
            if not matched and c.rule and c.rule.onPlayerDeath then
                CardEngine.executeEffect(c.rule.onPlayerDeath, playerColor, c.name)
            end
        end
    end

    function CardEngine.resolveLootOnStack(stackItem)
        if not stackItem or stackItem.type ~= "LOOT" then return false end
        local name = stackItem.title or ""
        local dbEntry = (stackItem.cardGuid and FS4.CardsDB) and FS4.CardsDB[stackItem.cardGuid] or nil
        if dbEntry then
            name = dbEntry.nome or name
            if type(dbEntry.efeitos) == "table" then
                local ran = false
                for _, ef in ipairs(dbEntry.efeitos) do
                    if ef.trigger == "onResolve" then
                        if CardEngine.runEffectDef(ef, stackItem.ownerColor, name) then
                            ran = true
                        end
                    end
                end
                if ran then return true end
            end
        end
        local rule = LOOT_RULES[normName(name)]
        if not rule then return false end
        return CardEngine.runEffectDef(rule, stackItem.ownerColor, name)
    end

    -- Relatorio via chat (!mesa) mostrando todas as cartas e passivos detectados na mesa do jogador
    function CardEngine.printBoardSummary(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local label = FS4.Config.getPlayerLabel(playerColor)
        printToAll("=== Cartas na mesa de " .. label .. " (" .. tostring(#cards) .. ") ===", { 0.96, 0.77, 0.26 })
        if #cards == 0 then
            printToAll("  Nenhuma carta detectada nos slots 1..14.", { 0.8, 0.8, 0.8 })
            return
        end
        for _, c in ipairs(cards) do
            local extra = ""
            if c.rule then
                local notes = {}
                if c.rule.shopDiscount then table.insert(notes, "Loja -" .. tostring(c.rule.shopDiscount) .. "c") end
                if c.rule.combatRollBonus then table.insert(notes, "Ataque +" .. tostring(c.rule.combatRollBonus)) end
                if c.rule.onTurnStart then table.insert(notes, "Inicio Turno: " .. tostring(c.rule.onTurnStart.desc or "")) end
                if c.rule.onTurnEnd then table.insert(notes, "Fim Turno: " .. tostring(c.rule.onTurnEnd.desc or "")) end
                if c.rule.onMonsterKilled then table.insert(notes, "Matar Monstro: " .. tostring(c.rule.onMonsterKilled.desc or "")) end
                if c.rule.onPlayerDeath then table.insert(notes, "Ao Morrer: " .. tostring(c.rule.onPlayerDeath.desc or "")) end
                extra = "  [AUTO: " .. table.concat(notes, " | ") .. "]"
            end
            printToAll("  Slot " .. tostring(c.slot) .. ": " .. c.name .. extra, { 0.92, 0.90, 0.86 })
        end
    end

    FS4.CardEngine = CardEngine
end
