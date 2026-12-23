-- ============================================================================
-- 10b_custom_cards.lua — Registro modular de Habilidades Pagas, Contadores
-- e Handlers Customizados por GUID (Tesouros, Itens Iniciais e Salas Pagas).
-- Toda habilidade aqui passa pelo funil unificado: Botao 3D -> Pilha -> Efeito!
-- ============================================================================

FS4 = FS4 or {}

do
    local Custom = {}

    function Custom.getCounters(guid)
        if not guid then return 0 end
        local map = FS4.State and FS4.State.data and FS4.State.data.cardCounters
        return (map and tonumber(map[guid])) or 0
    end

    function Custom.setCounters(guid, val)
        if not guid then return 0 end
        FS4.State.data.cardCounters = FS4.State.data.cardCounters or {}
        val = math.max(0, math.floor(tonumber(val) or 0))
        FS4.State.data.cardCounters[guid] = val
        if FS4.CardButtons and FS4.CardButtons.refreshCardByGuid then
            FS4.CardButtons.refreshCardByGuid(guid)
        end
        return val
    end

    function Custom.addCounters(guid, delta, cardName, ownerColor)
        local novo = Custom.setCounters(guid, Custom.getCounters(guid) + (tonumber(delta) or 1))
        if cardName then
            local s = (delta >= 0) and ("+" .. tostring(delta)) or tostring(delta)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = tostring(cardName) .. ": " .. s .. " pt (total: " .. tostring(novo) .. ")",
                reason = "Motivo: Contador de " .. tostring(cardName) .. " atualizado automaticamente.",
                color = ownerColor
            })
        end
        return novo
    end

    -- Helper: entrega a carta atual para outro jogador (escolhido via Target Picker ou proximo)
    local function giveCardToOtherPlayer(cardGuid, fromColor, cardName)
        local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
        local opts = {}
        for _, c in ipairs(players) do
            if c ~= fromColor and #opts < 4 then
                table.insert(opts, {
                    label = "Dar para " .. FS4.Config.getColorName(c),
                    kind = "transferCardGuidToPlayer",
                    targetGuid = cardGuid,
                    destColor = c
                })
            end
        end
        if #opts == 1 then
            FS4.CardEngine.executeEffect(opts[1], fromColor, cardName)
        elseif #opts > 1 then
            FS4.CardEngine.openChoiceModal(fromColor, cardName .. " — Entregar a Outro Jogador", opts)
        end
    end

    -- Helper: transforma carta em Alma e move para a area de Almas do dono
    local function turnCardIntoSoul(cardGuid, ownerColor, cardName)
        local card = cardGuid and getObjectFromGUID(cardGuid) or nil
        if FS4.TableAPI.isValid(card) and type(PONTOS) == "table" and PONTOS[ownerColor] then
            for idx = 17, 20 do
                local pt = PONTOS[ownerColor][idx]
                if pt then
                    local pos = { x = pt[1], y = pt[2], z = pt[3] }
                    if not FS4.TableAPI.getTopCardAt(pos, 1.35) then
                        local rotY = (FS4.Config.COLOR_INFO[ownerColor] and FS4.Config.COLOR_INFO[ownerColor].rotY) or 0
                        card.setPositionSmooth({ pos.x, pos.y + 0.6, pos.z }, false, false)
                        card.setRotationSmooth({ 0, rotY, 0 }, false, false)
                        card.clearButtons()
                        break
                    end
                end
            end
        end
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = tostring(cardName) .. " virou +1 ALMA para " .. FS4.Config.getPlayerLabel(ownerColor) .. "!",
            reason = "Motivo: Condicao da carta atingida — movida para area de Almas.",
            color = ownerColor
        })
        Wait.time(function()
            FS4.TableAPI.checkVictory(ownerColor)
            if FS4.HUD and FS4.HUD.refreshScore then FS4.HUD.refreshScore() end
        end, 0.7)
    end

    -- ========================================================================
    -- DEFINICOES DE CARTAS COM CONTADORES, BOTOES PAGOS ($) E HANDLERS CUSTOM
    -- ========================================================================
    Custom.DEFS = {
        -- === SALAS PAGAS ===
        ["7d2509"] = { -- Bau Eterno
            paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Bau Eterno (d6)", rollTable = {
                { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Bau Eterno (1-2): nada" },
                { min = 3, max = 3, kind = "gainCoins", amount = 4, desc = "Bau Eterno (3): +4c" },
                { min = 4, max = 5, kind = "gainCoins", amount = 7, desc = "Bau Eterno (4-5): +7c" },
                { min = 6, max = 6, kind = "gainTreasure", amount = 1, desc = "Bau Eterno (6): +1 Tesouro (e +1 Loot)" }
            }}}
        },
        ["e3d4ba"] = { -- Cartomante
            paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Cartomante (d6)", rollTable = {
                { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Cartomante (1-2): nada" },
                { min = 3, max = 3, kind = "drawLoot", amount = 1, desc = "Cartomante (3): +1 Loot" },
                { min = 4, max = 4, kind = "drawLoot", amount = 2, desc = "Cartomante (4): +2 Loot" },
                { min = 5, max = 5, kind = "drawLoot", amount = 3, desc = "Cartomante (5): +3 Loot" },
                { min = 6, max = 6, kind = "drawLoot", amount = 6, desc = "Cartomante (6): +6 Loot (descarte a Sala)" }
            }}}
        },
        ["c33df6"] = { -- Caca-Niqueis
            paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Caca-Niqueis (d6)", rollTable = {
                { min = 1, max = 1, kind = "reminder", amount = 1, desc = "Caca-Niqueis (1): nada" },
                { min = 2, max = 2, kind = "gainCoins", amount = 1, desc = "Caca-Niqueis (2): +1c" },
                { min = 3, max = 3, kind = "gainCoins", amount = 2, desc = "Caca-Niqueis (3): +2c" },
                { min = 4, max = 4, kind = "gainCoins", amount = 5, desc = "Caca-Niqueis (4): +5c" },
                { min = 5, max = 5, kind = "gainCoins", amount = 7, desc = "Caca-Niqueis (5): +7c" },
                { min = 6, max = 6, kind = "gainCoins", amount = 15, desc = "Caca-Niqueis (6): +15c (descarte a Sala)" }
            }}}
        },
        ["67f876"] = { -- Doacao de Sangue
            paid = {{ label = "-1 Vida", costType = "life", cost = 1, desc = "Doacao de Sangue (+3c)", effect = { kind = "gainCoins", amount = 3 } }}
        },
        ["e19fc7"] = { -- Jogo da Concha
            paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Jogo da Concha (d6)", rollTable = {
                { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Jogo da Concha (1-2): nada" },
                { min = 3, max = 3, kind = "gainCoins", amount = 1, desc = "Jogo da Concha (3): +1c" },
                { min = 4, max = 4, kind = "drawLoot", amount = 1, desc = "Jogo da Concha (4): +1 Loot" },
                { min = 5, max = 5, kind = "gainCoins", amount = 5, desc = "Jogo da Concha (5): +5c" },
                { min = 6, max = 6, kind = "gainTreasure", amount = 1, desc = "Jogo da Concha (6): +1 Tesouro (descarte a Sala)" }
            }}}
        },
        ["ab57ca"] = { -- Mendigo
            paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Mendigo (d6)", rollTable = {
                { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Mendigo (1-2): nada" },
                { min = 3, max = 4, kind = "gainCoins", amount = 2, desc = "Mendigo (3-4): +2c" },
                { min = 5, max = 5, kind = "drawLoot", amount = 2, desc = "Mendigo (5): +2 Loot" },
                { min = 6, max = 6, kind = "gainTreasure", amount = 1, desc = "Mendigo (6): +1 Tesouro (descarte a Sala)" }
            }}}
        },
        ["b93ee4"] = { -- Mendigo Sombrio
            paid = {{ label = "-1 Vida", costType = "life", cost = 1, desc = "Mendigo Sombrio (d6)", rollTable = {
                { min = 1, max = 2, kind = "drawLoot", amount = 2, desc = "Mendigo Sombrio (1-2): +2 Loot" },
                { min = 3, max = 5, kind = "drawLoot", amount = 1, desc = "Mendigo Sombrio (3-5): +1 Loot" },
                { min = 6, max = 6, kind = "damageSelf", amount = 1, desc = "Mendigo Sombrio (6): sofre 1 dano" }
            }}}
        },
        ["1ed9b0"] = { -- Maquina de Reciclagem
            paid = {{ label = "$ 2c", costType = "coins", cost = 2, desc = "Descartar Loja ou Monstros", effect = { kind = "ehwazReplaceMonsters", amount = 1 } }}
        },
        ["5449ef"] = { -- Chave Mestre
            paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Chave Mestre (d6)", rollTable = {
                { min = 1, max = 4, kind = "reminder", amount = 1, desc = "Chave Mestre (1-4): nada" },
                { min = 5, max = 6, kind = "gainTreasure", amount = 1, desc = "Chave Mestre (5-6): +1 Tesouro!" }
            }}}
        },
        ["141ed4"] = { -- Vagabundo Explosivo
            paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Vagabundo Explosivo (d6)", rollTable = {
                { min = 1, max = 4, kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1, desc = "Vagabundo Explosivo (1-4): 1 dano" },
                { min = 5, max = 6, kind = "damageSelf", amount = 1, desc = "Vagabundo Explosivo (5-6): sofre 1 dano" }
            }}}
        },

        -- === ITENS INICIAIS PAGOS / CONTADORES ===
        ["0c2bf7"] = { hasCounters = true, active = true }, -- Abismo
        ["110acb"] = { -- Fistula
            hasCounters = true,
            paid = {{ label = "-2 Pts", costType = "counters", cost = 2, desc = "Monstro -1 dado no turno", effect = { kind = "tempMonsterRollMod", amount = -1 } }}
        },
        ["da4c4a"] = { -- Hemoptise
            hasCounters = true, active = true,
            onActivate = function(ctx) Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor) end,
            paid = {
                { label = "-1 Pt", costType = "counters", cost = 1, desc = "ATK do monstro vira 1", effect = { kind = "reminder", desc = "Ataque do monstro escolhido vira 1 neste turno" } },
                { label = "-2 Pts", costType = "counters", cost = 2, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }
            }
        },
        ["682df3"] = { hasCounters = true }, -- Hipercoagulacao
        ["6436b0"] = { -- O Osso
            hasCounters = true, active = true,
            onActivate = function(ctx) Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor) end,
            paid = {
                { label = "-1 Pt (+1)", costType = "counters", cost = 1, desc = "+1 em rolagem", handler = function(ctx)
                    if FS4.Stack and FS4.Stack.modifyTopRoll then FS4.Stack.modifyTopRoll(1, ctx.ownerColor) end
                end },
                { label = "-2 Pts (1d)", costType = "counters", cost = 2, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } },
                { label = "-5 Pts (Alma)", costType = "counters", cost = 5, desc = "Vira Alma!", handler = function(ctx) turnCardIntoSoul(ctx.guid, ctx.ownerColor, ctx.name) end }
            }
        },
        ["86c5d3"] = { -- Saco de Artesanato
            hasCounters = true,
            paid = {
                { label = "Desc (+1Pt)", costType = "discardLoot", cost = 1, desc = "+1 Ponto", handler = function(ctx) Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor) end },
                { label = "-4 Pts (Tes)", costType = "counters", cost = 4, desc = "+1 Tesouro", effect = { kind = "gainTreasure", amount = 1 } }
            }
        },
        ["acd5b0"] = { -- Saco-de-Lixo
            paid = {
                { label = "$ 3c (+Loot)", costType = "coins", cost = 3, desc = "+1 jogada de Loot", effect = { kind = "extraLootPlay", amount = 1 } },
                { label = "$ 4c (Loot)", costType = "coins", cost = 4, desc = "+1 Loot", effect = { kind = "drawLoot", amount = 1 } },
                { label = "$ 6c (1d)", costType = "coins", cost = 6, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }
            }
        },
        ["bbd0de"] = { -- Ibs
            paid = {
                { label = "Desc (+3c)", costType = "discardLoot", cost = 1, desc = "+3c", effect = { kind = "gainCoins", amount = 3 } },
                { label = "Desc (Canc)", costType = "discardLoot", cost = 1, desc = "Cancela ataque", effect = { kind = "cancelCombatAndExtraAttack", amount = 1 } }
            }
        },

        -- === TESOUROS REVISADOS (LOTE 5 — 47 CARTAS) ===
        ["516e61"] = { hasCounters = true }, -- Achocolatado
        ["bff9f4"] = { -- Adaga de Sacrificio
            hasCounters = true,
            paid = {{ label = "-3 Pts (1d)", costType = "counters", cost = 3, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }}
        },
        ["38091b"] = { hasCounters = true }, -- Alma Amaldicoada
        ["07e928"] = { -- Bateria de Carro
            active = true,
            onActivate = function(ctx)
                for _ = 1, 3 do
                    FS4.CardEngine.executeEffect({ kind = "rechargeChosenItem" }, ctx.ownerColor, ctx.name)
                end
            end,
            paid = {{ label = "$ 7c (Rec)", costType = "coins", cost = 7, desc = "Recarregar Bateria de Carro", effect = { kind = "rechargeSelf" } }}
        },
        ["841f52"] = { hasCounters = true }, -- Caixa do Alabastro
        ["21c6f7"] = { -- D6 Eterno
            hasCounters = true, active = true,
            onActivate = function(ctx) Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor) end,
            paid = {{ label = "-2 Pts", costType = "counters", cost = 2, desc = "2 ou 3 vira 1 ate fim do turno", effect = { kind = "reminder", desc = "D6 Eterno ativo: rolagens 2 ou 3 viram 1 ate o fim do turno!" } }}
        },
        ["e4009a"] = { hasCounters = true }, -- Doguinho Sangrento
        ["fa1f3f"] = { hasCounters = true }, -- Fundo do Poco
        ["f1a911"] = { -- Ganhador do Concurso
            paid = {{ label = "Destruir (d6x4c)", costType = "destroySelf", cost = 1, desc = "Ganhe 4x dado em moedas", handler = function(ctx)
                local d6 = math.random(1, 6)
                FS4.TableAPI.changeCoins(ctx.ownerColor, d6 * 4)
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = ctx.name .. " (" .. tostring(d6) .. "): +" .. tostring(d6 * 4) .. "c!",
                    reason = "Motivo: Destruiu Ganhador do Concurso e ganhou 4x" .. tostring(d6) .. " = " .. tostring(d6 * 4) .. "c.",
                    color = ctx.ownerColor
                })
            end }}
        },
        ["3280f2"] = { -- Jarro de Moscas
            hasCounters = true,
            paid = {
                { label = "-1 Pt (Loot)", costType = "counters", cost = 1, desc = "+1 Loot", effect = { kind = "drawLoot", amount = 1 } },
                { label = "-3 Pts (1d)", costType = "counters", cost = 3, desc = "1 dano em monstro", effect = { kind = "dealDamage", target = "chooseMonster", amount = 1 } }
            }
        },
        ["a7165e"] = { -- Mega Mae
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 3 }, ctx.ownerColor, ctx.name)
                FS4.CardEngine.executeEffect({ kind = "damageAllPlayers", amount = 3 }, ctx.ownerColor, ctx.name)
            end
        },
        ["3888a4"] = { -- Moeda do Keeper
            hasCounters = true, active = true,
            onActivate = function(ctx)
                local pts = Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor)
                FS4.TableAPI.changeCoins(ctx.ownerColor, pts)
                giveCardToOtherPlayer(ctx.guid, ctx.ownerColor, ctx.name)
            end
        },
        ["09a6f6"] = { -- Pacote de Baterias
            hasCounters = true,
            paid = {{ label = "-2 Pts (Rec)", costType = "counters", cost = 2, desc = "Recarregar todos itens de um jogador", effect = { kind = "rechargeAll", target = "choosePlayer" } }}
        },
        ["809aa5"] = { -- Pele Magica
            hasCounters = true, active = true,
            onActivate = function(ctx)
                FS4.Shop.gainTopDeck(ctx.ownerColor, "Motivo: Pele Magica concedeu +1 Tesouro.")
                Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor)
                giveCardToOtherPlayer(ctx.guid, ctx.ownerColor, ctx.name)
            end
        },
        ["6a71c9"] = { -- Sacola do Keeper
            paid = {{ label = "$ 4c (Dar)", costType = "coins", cost = 4, desc = "Dar para outro jogador", handler = function(ctx)
                giveCardToOtherPlayer(ctx.guid, ctx.ownerColor, ctx.name)
            end }}
        },
        ["c7a9e6"] = { hasCounters = true }, -- Sombra de Judas
        ["1ee418"] = { -- Tecla R
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
                for _, c in ipairs(players) do
                    -- Destroi todas as almas de cada jogador
                    if type(PONTOS) == "table" and PONTOS[c] then
                        for idx = 17, 20 do
                            local pt = PONTOS[c][idx]
                            if pt then
                                local sObj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                                if FS4.TableAPI.isValid(sObj) and sObj.tag == "Card" then
                                    FS4.TableAPI.discardCard(sObj, "MONSTER", false)
                                end
                            end
                        end
                    end
                    FS4.CardEngine.executeEffect({ kind = "discardHandAndDraw", amount = 3 }, c, ctx.name)
                end
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = "TECLA R: Todas as Almas destruidas e todos compram 3 Loot!",
                    reason = "Motivo: " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. " ativou e destruiu Tecla R.",
                    color = ctx.ownerColor
                })
            end
        },
        ["be894c"] = { -- Terra Sagrada
            hasCounters = true,
            paid = {{ label = "-3 Pts (Topo)", costType = "counters", cost = 3, desc = "Topo do descarte de loot -> mao", handler = function(ctx)
                local disc = FS4.TableAPI.getDiscardObject("LOOT")
                if FS4.TableAPI.isValid(disc) then
                    if disc.tag == "Deck" then
                        disc.deal(1, ctx.ownerColor)
                    else
                        pcall(function() disc.deal(1, ctx.ownerColor) end)
                    end
                    FS4.Notifier.notify({
                        category = "LOOT",
                        title = ctx.name .. ": recuperou topo do descarte de Loot!",
                        reason = "Motivo: Removeu 3 pontos de Terra Sagrada.",
                        color = ctx.ownerColor
                    })
                end
            end }}
        },
        ["38b8e0"] = { -- Tratamento Experimental
            paid = {{ label = "Destruir (d6)", costType = "destroySelf", cost = 1, desc = "Tratamento Experimental (d6)", handler = function(ctx)
                local d6 = math.random(1, 6)
                if d6 == 1 then
                    FS4.CardEngine.executeEffect({ kind = "killPlayer" }, ctx.ownerColor, ctx.name .. " (1)")
                elseif d6 == 2 then
                    FS4.CardEngine.executeEffect({ kind = "drawLoot", amount = 3 }, ctx.ownerColor, ctx.name .. " (2)")
                elseif d6 == 3 then
                    FS4.CardEngine.executeEffect({ kind = "gainCoins", amount = 9 }, ctx.ownerColor, ctx.name .. " (3)")
                elseif d6 == 4 then
                    FS4.CardEngine.executeEffect({ kind = "gainTreasure", amount = 1 }, ctx.ownerColor, ctx.name .. " (4)")
                elseif d6 == 5 then
                    FS4.CardEngine.executeEffect({ kind = "gainTreasure", amount = 2 }, ctx.ownerColor, ctx.name .. " (5)")
                else
                    turnCardIntoSoul(ctx.guid, ctx.ownerColor, ctx.name .. " (6)")
                end
            end }}
        },
        ["4bb6cf"] = { -- Bolinhas de Gude
            active = true,
            onActivate = function(ctx)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = ctx.name .. ": clique em 'Pts' de qualquer carta para +1/-1 ponto",
                    reason = "Motivo: Bolinhas de Gude permite adicionar ou remover 1 contador de uma carta nao-eterna.",
                    color = ctx.ownerColor
                })
            end
        },
    }

    Custom.turnCardIntoSoul = turnCardIntoSoul
    Custom.giveCardToOtherPlayer = giveCardToOtherPlayer
    FS4.CustomCards = Custom
end
