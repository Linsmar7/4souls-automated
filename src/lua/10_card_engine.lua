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

        -- Dano em Combate
        ["bomb!"]             = { kind = "damageCombatMonster", amount = 1, desc = "Causa 1 dano a um monstro ou jogador" },
        ["gold bomb!"]        = { kind = "damageCombatMonster", amount = 3, desc = "Causa 3 de dano a um monstro ou jogador" },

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
                        -- Se o usuario cadastrou um efeito customizado no Revisor HTML (cards_db.json), ele tem prioridade!
                        if dbEntry and type(dbEntry.efeito) == "table" and dbEntry.efeito.trigger and dbEntry.efeito.kind then
                            local eff = dbEntry.efeito
                            local customRule = {}
                            if eff.trigger == "passive" then
                                customRule[eff.kind] = tonumber(eff.amount) or 1
                                customRule.desc = eff.desc or name
                            else
                                customRule[eff.trigger] = { kind = eff.kind, amount = tonumber(eff.amount) or 1, desc = eff.desc or "" }
                            end
                            rule = customRule
                        end
                        table.insert(found, {
                            guid = guid,
                            slot = idx,
                            name = name,
                            obj = obj,
                            rule = rule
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
    -- GANCHOS AUTOMATIZADOS DE TURNO, LOJA, COMBATE, MORTE E LOOTS
    -- ------------------------------------------------------------------------

    -- Dispara triggers de inicio/fim de turno encontrados nas cartas da mesa do jogador!
    function CardEngine.triggerBoardHook(hookName, playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local fired = 0
        local hookLabel = (hookName == "onTurnStart") and "Inicio do Turno" or "Fim do Turno"

        for _, c in ipairs(cards) do
            if c.rule and c.rule[hookName] then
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

    -- Retorna desconto total da Loja baseado nas cartas na mesa do jogador (ex: Steam Sale = -5c)
    function CardEngine.getShopDiscount(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalDiscount = 0
        local sources = {}
        for _, c in ipairs(cards) do
            if c.rule and c.rule.shopDiscount then
                totalDiscount = totalDiscount + c.rule.shopDiscount
                table.insert(sources, c.name .. " (-" .. tostring(c.rule.shopDiscount) .. "c)")
            end
        end
        return totalDiscount, sources
    end

    -- Retorna bonus passivo de rolagem de ataque baseado nas cartas na mesa do jogador
    function CardEngine.getCombatRollBonus(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalBonus = 0
        local sources = {}
        for _, c in ipairs(cards) do
            if c.rule and c.rule.combatRollBonus then
                totalBonus = totalBonus + c.rule.combatRollBonus
                table.insert(sources, c.name .. " (+" .. tostring(c.rule.combatRollBonus) .. ")")
            end
        end
        return totalBonus, sources
    end

    -- Retorna bonus de dano (ATK) na primeira rolagem de ataque do turno (ex: Chifre Curvo / Curved Horn)
    function CardEngine.getFirstAttackDamageBonus(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        local totalBonus = 0
        local sources = {}
        for _, c in ipairs(cards) do
            if c.rule and c.rule.firstAttackDamageBonus then
                totalBonus = totalBonus + c.rule.firstAttackDamageBonus
                table.insert(sources, c.name .. " (+" .. tostring(c.rule.firstAttackDamageBonus) .. ")")
            end
        end
        return totalBonus, sources
    end

    -- Dispara efeito de monstro ao sofrer dano de combate (ex: Mordizita / Parabite -> -1 na proxima rolagem!)
    function CardEngine.onMonsterCombatDamaged(monsterGuid, monsterName, attackerColor)
        local dbEntry = monsterGuid and FS4.CardsDB and FS4.CardsDB[monsterGuid] or nil
        local eff = nil
        if dbEntry and type(dbEntry.efeito) == "table" and dbEntry.efeito.trigger == "onCombatDamageTaken" then
            eff = dbEntry.efeito
        else
            local rule = BOARD_RULES[normName(monsterName)]
            if rule and rule.onCombatDamageTaken then
                eff = rule.onCombatDamageTaken
            end
        end
        if not eff then return end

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

    -- Dispara passivos na mesa quando o jogador derrota um monstro
    function CardEngine.onMonsterKilled(playerColor, monsterName)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.rule and c.rule.onMonsterKilled then
                local eff = c.rule.onMonsterKilled
                CardEngine.executeEffect(eff, playerColor, c.name)
            end
        end
    end

    -- Dispara passivos na mesa quando um jogador morre (ex: Trapos de Lazaro -> +1 Tesouro)
    function CardEngine.onPlayerDeath(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.rule and c.rule.onPlayerDeath then
                local eff = c.rule.onPlayerDeath
                CardEngine.executeEffect(eff, playerColor, c.name)
            end
        end
    end

    -- Resolve automaticamente uma carta de Loot quando sai do topo da Pilha
    function CardEngine.resolveLootOnStack(stackItem)
        if not stackItem or stackItem.type ~= "LOOT" then return false end
        local name = stackItem.title or ""
        local dbEntry = (stackItem.cardGuid and FS4.CardsDB) and FS4.CardsDB[stackItem.cardGuid] or nil
        if dbEntry then
            name = dbEntry.nome or name
            if type(dbEntry.efeito) == "table" and dbEntry.efeito.trigger == "onResolve" and dbEntry.efeito.kind then
                return CardEngine.executeEffect(dbEntry.efeito, stackItem.ownerColor, name)
            end
        end
        local rule = LOOT_RULES[normName(name)]
        if not rule then return false end
        return CardEngine.executeEffect(rule, stackItem.ownerColor, name)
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
