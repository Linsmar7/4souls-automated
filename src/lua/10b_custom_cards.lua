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

        -- === TESOUROS LOTE 6 (161 CARTAS — TODOS OS PAGOS, CONTADORES E EXOTICOS) ===
        ["31526c"] = { -- Athame
            paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Outro jogador descarta 2 loots", effect = { kind = "forceDiscardLoot", target = "chooseOtherPlayer", amount = 2 } }}
        },
        ["9ab78a"] = { -- Caca-Niqueis Portatil
            paid = {{ label = "$ 3c (d6)", costType = "coins", cost = 3, desc = "Caca-Niqueis Portatil", rollTable = {
                { min = 1, max = 2, kind = "drawLoot", amount = 1, desc = "+1 Loot" },
                { min = 3, max = 4, kind = "gainCoins", amount = 4, desc = "+4c" },
                { min = 5, max = 6, kind = "reminder", amount = 1, desc = "Nada" }
            }}}
        },
        ["08b397"] = { -- Chave do Papai
            paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Topo de monstros -> espaco livre", effect = { kind = "placeTopMonsterNonCombat", amount = 1 } }}
        },
        ["c90829"] = { -- Contrato de Baixo
            paid = {{ label = "Dest.2 (Roub)", costType = "coins", cost = 0, desc = "Destrua 2 itens seus para roubar 1 item", effect = { kind = "theDevilSwap", amount = 1 } }}
        },
        ["76af4d"] = { -- Fezes
            hasCounters = true,
            paid = {{ label = "-1 Pt (Prev)", costType = "counters", cost = 1, desc = "Previne proximo 1 dano", effect = { kind = "preventDamage", amount = 1 } }}
        },
        ["53083c"] = { -- Fundidora
            paid = {{ label = "Desc (+3c)", costType = "discardLoot", cost = 1, desc = "Ganhe 3c", effect = { kind = "gainCoins", amount = 3 } }}
        },
        ["e7b89d"] = { -- Lamina Dourada
            paid = {{ label = "$ 5c (1d)", costType = "coins", cost = 5, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }}
        },
        ["b740cd"] = { -- Maquina de Doacao
            paid = {{ label = "Dar Item (+8c)", costType = "coins", cost = 0, desc = "De 1 item seu a outro jogador e ganhe 8c", effect = { kind = "gainCoins", amount = 8 } }}
        },
        ["fbc3d2"] = { -- O Pote
            paid = {{ label = "$ 4c (Prev)", costType = "coins", cost = 4, desc = "Previne 1 dano", effect = { kind = "preventDamage", target = "choosePlayer", amount = 1 } }}
        },
        ["990df1"] = { -- Pague para Jogar
            paid = {{ label = "$ 10c (Roub)", costType = "coins", cost = 10, desc = "Roube 1 item nao-eterno de um jogador", handler = function(ctx)
                local stealOpts = {}
                for _, pColor in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
                    if pColor ~= ctx.ownerColor then
                        local items = FS4.Combat and FS4.Combat.getDestroyableItems(pColor) or {}
                        for _, it in ipairs(items) do
                            if #stealOpts < 4 then
                                table.insert(stealOpts, { label = "Roubar: " .. it.name .. " (" .. FS4.Config.getColorName(pColor) .. ")", kind = "devilStealCardGuid", targetGuid = it.guid, victimColor = pColor })
                            end
                        end
                    end
                end
                if #stealOpts > 0 then FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Roubar Item", stealOpts) end
            end }}
        },
        ["79271b"] = { -- Sucubo
            paid = {{ label = "$ 3c (+2Loot)", costType = "coins", cost = 3, desc = "+2 jogadas de Loot no turno", effect = { kind = "extraLootPlay", amount = 2 } }}
        },
        ["7f53f8"] = { -- Vagabundo Eletrico
            paid = {{ label = "$ 4c (Rec)", costType = "coins", cost = 4, desc = "Recarregue 1 item", effect = { kind = "rechargeChosenItem", amount = 1 } }}
        },
        ["9a9e5e"] = { -- Tecnologia X
            hasCounters = true, active = true,
            onActivate = function(ctx) Custom.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor) end,
            paid = {{ label = "-3 Pts (Matar)", costType = "counters", cost = 3, desc = "Mate 1 jogador ou monstro", effect = { kind = "killMonster", target = "chooseMonsterOrPlayer", amount = 99 } }}
        },
        ["79568f"] = { -- Gato Morto
            hasCounters = true,
            paid = {{ label = "-1 Pt (-1d)", costType = "counters", cost = 1, desc = "Previne 1 dano", effect = { kind = "preventDamage", amount = 1 } }}
        },
        ["44c24e"] = { hasCounters = true }, -- Gravidez Demoniaca
        ["63add9"] = { hasCounters = true }, -- Ultra Garoto de Carne
        ["c35204"] = { hasCounters = true }, -- Bum-Bo!
        ["4733e7"] = { -- Caixa de Pandora
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                local d6 = math.random(1, 6)
                if d6 == 1 then FS4.TableAPI.changeCoins(ctx.ownerColor, 1)
                elseif d6 == 2 then FS4.TableAPI.changeCoins(ctx.ownerColor, 6)
                elseif d6 == 3 then FS4.CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " (3: Matar Monstro)", { kind = "killMonster", amount = 99 }, "chooseMonster")
                elseif d6 == 4 then FS4.TableAPI.drawLootToPlayer(ctx.ownerColor, 3)
                elseif d6 == 5 then FS4.TableAPI.changeCoins(ctx.ownerColor, 9)
                else turnCardIntoSoul(ctx.guid, ctx.ownerColor, ctx.name) end
                FS4.Notifier.notify({ category = "LOJA", title = ctx.name .. " rolou " .. tostring(d6) .. "!", reason = "Motivo: Caixa de Pandora destruida e resolvida.", color = ctx.ownerColor })
            end
        },
        ["b1b42e"] = { -- Caixa!
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                FS4.State.data.lootPlaysRemaining = 99
                FS4.Notifier.notify({ category = "LOOT", title = ctx.name .. ": jogadas de Loot ILIMITADAS neste turno!", reason = "Motivo: Caixa! destruida.", color = ctx.ownerColor })
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            end
        },
        ["04f370"] = { -- Carta do Caos
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Escolha:", {
                    { label = "Matar 1 Monstro", kind = "killMonster", target = "chooseMonster", amount = 99 },
                    { label = "Matar 1 Jogador", kind = "killPlayer", target = "choosePlayer", amount = 1 },
                    { label = "Destruir 1 Item", kind = "destroyChosenItem", target = "self", amount = 1 },
                    { label = "Destruir 1 Alma", kind = "judgementDestroySoul", target = "self", amount = 1 }
                })
            end
        },
        ["3de8db"] = { -- Me Esquecam Agora
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
                for _, c in ipairs(players) do
                    FS4.CardEngine.executeEffect({ kind = "destroySoulOfPlayer", targetColor = c }, c, ctx.name)
                end
            end
        },
        ["7d7afa"] = { -- Plano C
            active = true,
            onActivate = function(ctx)
                local card = getObjectFromGUID(ctx.guid)
                if FS4.TableAPI.isValid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — Matar 1 Monstro", { kind = "killMonster", amount = 99 }, "chooseMonster")
                FS4.Notifier.notify({ category = "MORTE", title = "PLANO C ATIVO: no fim do turno TODOS morrem!", reason = "Motivo: Plano C destruido por " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. ".", color = ctx.ownerColor })
            end
        },
        ["e213e5"] = { -- Divindade
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Mudar Dado:", {
                    { label = "Mudar dado para 6", kind = "magicianApplyNum", amount = 6 },
                    { label = "Mudar dado para 1", kind = "magicianApplyNum", amount = 1 }
                })
            end
        },
        ["bb7df3"] = { -- Libra
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.executeEffect({ kind = "magicianApplyNum", amount = 3 }, ctx.ownerColor, ctx.name)
            end
        },
        ["849bae"] = { -- 20/20
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Bonus na Rolagem:", {
                    { label = "+2 na rolagem da Pilha", kind = "magicMarkerApply", amount = 2 },
                    { label = "+1 na rolagem da Pilha", kind = "magicMarkerApply", amount = 1 }
                })
            end
        },
        ["42e9ed"] = { -- Pe da Sorte
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Bonus na Rolagem:", {
                    { label = "+2 na rolagem da Pilha", kind = "magicMarkerApply", amount = 2 },
                    { label = "+1 na rolagem da Pilha", kind = "magicMarkerApply", amount = 1 }
                })
            end
        },
        ["46407e"] = { -- Dobrador de Colher
            active = true,
            onActivate = function(ctx) FS4.CardEngine.executeEffect({ kind = "magicMarkerApply", amount = 1 }, ctx.ownerColor, ctx.name) end
        },
        ["00bc3d"] = { -- Mini Cogumelo
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Subtrair da Rolagem:", {
                    { label = "-2 na rolagem da Pilha", kind = "magicMarkerApply", amount = -2 },
                    { label = "-1 na rolagem da Pilha", kind = "magicMarkerApply", amount = -1 }
                })
            end
        },
        ["8cbf66"] = { -- A Biblia
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Escolha:", {
                    { label = "Destruir 1 Maldicao", kind = "destroyCurse", amount = 1 },
                    { label = "Cancelar seu Ataque", kind = "cancelCombatAndExtraAttack", amount = 1 },
                    { label = "Matar Mamae!/Coracao/Ele Vive", kind = "killMonster", target = "chooseMonster", amount = 99 }
                })
            end
        },
        ["ea787b"] = { -- Descascador de Batata
            active = true,
            onActivate = function(ctx)
                for _, dk in ipairs({ "LOOT", "TREASURE", "MONSTER", "ROOM" }) do
                    local deck = FS4.TableAPI.getDeckObject(dk)
                    if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then
                        local cfg = FS4.Config.DECKS[dk]
                        if cfg and cfg.discardPos then
                            deck.takeObject({ position = { cfg.discardPos.x, cfg.discardPos.y + 1.2, cfg.discardPos.z }, rotation = { 0, 180, 0 }, smooth = true })
                        end
                    end
                end
                FS4.Notifier.notify({ category = "TRIGGER", title = ctx.name .. ": topo de cada deck descartado!", reason = "Motivo: Descascador de Batata.", color = ctx.ownerColor })
            end
        },
        ["e2eef2"] = { -- Pata do Guppy
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.dealNonCombatDamageToPlayer(ctx.ownerColor, 1, ctx.name)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — Prevenir 2 Dano", { kind = "preventDamage", amount = 2 }, "choosePlayer")
            end
        },
        ["41089d"] = { -- Caos
            active = true,
            onActivate = function(ctx)
                local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
                if #players < 2 then return end
                local hands = {}
                for i, c in ipairs(players) do
                    hands[i] = FS4.Combat and FS4.Combat.getHandLootCards(c) or {}
                end
                for i, _ in ipairs(players) do
                    local dest = players[(i % #players) + 1]
                    for _, h in ipairs(hands[i]) do
                        local obj = getObjectFromGUID(h.guid)
                        if FS4.TableAPI.isValid(obj) then pcall(function() obj.deal(1, dest) end) end
                    end
                end
                FS4.Notifier.notify({ category = "LOOT", title = "CAOS: Todos passaram a mao para a esquerda!", reason = "Motivo: Caos ativado por " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. ".", color = ctx.ownerColor })
            end
        },

        -- --------------------------------------------------------------------
        -- 8 ITENS INICIAIS RESTANTES
        -- --------------------------------------------------------------------
        ["398bf0"] = { -- Rivalidade Entre Irmaos
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. " — Escolha outro jogador", { kind = "reminder", desc = "Rivalidade Entre Irmaos: o jogador escolhido ataca junto no proximo ataque e tambem ganha as recompensas se o monstro morrer!" }, "chooseOtherPlayer")
            end
        },
        ["3dcef8"] = { -- Anima Sola
            active = true,
            onActivate = function(ctx)
                local obj = ctx.guid and getObjectFromGUID(ctx.guid) or nil
                if FS4.TableAPI.isValid(obj) then
                    local rot = obj.getRotation()
                    local wasFaceDown = (math.abs((rot.z or 0) - 180) < 45)
                    obj.flip()
                    if wasFaceDown then
                        FS4.TableAPI.drawLootToPlayer(ctx.ownerColor, 1)
                        FS4.Notifier.notify({ category = "LOOT", title = "Anima Sola virada pra cima: +1 Loot!", reason = "Motivo: Quando este lado e virado para cima, compre 1 loot.", color = ctx.ownerColor })
                    else
                        FS4.Notifier.notify({ category = "TRIGGER", title = "Anima Sola virada (outro lado ativo)", reason = "Motivo: Anima Sola ativada por " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. ".", color = ctx.ownerColor })
                    end
                end
            end
        },
        ["40d0f5"] = { -- Glitch
            active = true,
            onActivate = function(ctx)
                local choices = {}
                local maxS = math.min(5, math.max(2, FS4.State.data.shopSlotsCount or 2))
                for i = 1, maxS do
                    local sc = FS4.Shop and FS4.Shop.getCardInSlot(i) or nil
                    if FS4.TableAPI.isValid(sc) then
                        local sn = FS4.TableAPI.getCardDisplayName(sc, "Loja #" .. tostring(i))
                        table.insert(choices, { label = "Copiar: " .. sn, kind = "reminder", desc = "Glitch copiou as habilidades de " .. sn .. "!" })
                    end
                end
                if #choices == 0 then
                    table.insert(choices, { label = "Nenhum item na loja", kind = "reminder", desc = "Sem itens na loja para Glitch copiar." })
                end
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Glitch — Escolha 1 Item da Loja para copiar:", choices)
            end
        },
        ["43d6b0"] = { -- Livro da Virtude
            active = false,
            paid = {
                { label = "Trigger Dano", desc = "Ao causar dano de combate: role d6 (5-6: 1 dano)", costType = "free", fn = function(ctx)
                    local d6 = math.random(1, 6)
                    if d6 >= 5 then
                        FS4.Notifier.notify({ category = "TRIGGER", title = "Livro da Virtude (" .. tostring(d6) .. "): 1 dano!", reason = "Motivo: Rolou 5-6 — escolha monstro ou jogador para causar 1 dano.", color = ctx.ownerColor })
                        FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Livro da Virtude (5-6): 1 Dano", { kind = "damageAny", amount = 1 }, "chooseAny")
                    else
                        FS4.Notifier.notify({ category = "TRIGGER", title = "Livro da Virtude (" .. tostring(d6) .. "): sem dano extra", reason = "Motivo: Precisava de 5-6.", color = ctx.ownerColor })
                    end
                end }
            }
        },
        ["5778db"] = { -- Rolagem Classica
            active = true,
            onActivate = function(ctx)
                local top = FS4.Stack and FS4.Stack.peek() or nil
                if not top or top.type ~= "ROLAGEM" then
                    FS4.Notifier.warnPlayer(ctx.ownerColor, "Sem rolagem na Pilha", "Coloque ou aguarde uma rolagem de dado no topo da Pilha.")
                    return
                end
                local r1, r2 = math.random(1, 6), math.random(1, 6)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Rolagem Classica — Outro jogador escolhe:", {
                    { label = "Usar resultado " .. tostring(r1), kind = "setTopRoll", amount = r1 },
                    { label = "Usar resultado " .. tostring(r2), kind = "setTopRoll", amount = r2 }
                })
            end
        },
        ["d20745"] = { -- Gello
            active = true,
            onActivate = function(ctx)
                local healed = FS4.TableAPI.healAllMonsters()
                if FS4.Combat and FS4.Combat.isActive() and FS4.State.data.activeColor ~= ctx.ownerColor then
                    FS4.Combat.endCombat("Cancelado por Gello", true)
                    FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + 1
                end
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Gello — Dano em outro Monstro", { kind = "damageMonster", amount = math.max(1, healed) }, "chooseMonster")
            end
        },
        ["df4482"] = { -- Incubo
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "Incubo — Escolha um efeito:", {
                    { label = "Roubar/trocar 1 Loot de outro jogador", kind = "stealRandomLoot", target = "chooseOtherPlayer", amount = 1 },
                    { label = "+1 Loot (devolva 1 da mao ao topo)", kind = "drawLoot", amount = 1 }
                })
            end
        },
        ["f8399f"] = { -- A Maldicao
            active = true,
            onActivate = function(ctx)
                FS4.CardEngine.openChoiceModal(ctx.ownerColor, "A Maldicao — Mover topo do Descarte ao topo do Deck:", {
                    { label = "Descarte de Loots -> Topo", kind = "reminder", desc = "Coloque a carta do topo do descarte de Loots no topo do deck." },
                    { label = "Descarte de Tesouros -> Topo", kind = "reminder", desc = "Coloque a carta do topo do descarte de Tesouros no topo do deck." },
                    { label = "Descarte de Monstros -> Topo", kind = "reminder", desc = "Coloque a carta do topo do descarte de Monstros no topo do deck." }
                })
            end
        },

        -- --------------------------------------------------------------------
        -- SALAS INTERATIVAS (GUS + 3 BATTLE ROYALE)
        -- --------------------------------------------------------------------
        ["6f4e00"] = { -- Gus (Sala atacavel!)
            paid = {
                { label = "Atacar Gus", desc = "Cada nao-ativo rola 4-6 para atacar junto", costType = "free", fn = function(ctx)
                    local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
                    local joined = {}
                    for _, c in ipairs(players) do
                        if c ~= ctx.ownerColor then
                            local d6 = math.random(1, 6)
                            if d6 >= 4 then table.insert(joined, FS4.Config.getColorName(c) .. "(" .. tostring(d6) .. ")") end
                        end
                    end
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Ataque em Gus! Aliados (4-6): " .. (#joined > 0 and table.concat(joined, ", ") or "nenhum"),
                        reason = "Motivo: Gus atacado por " .. FS4.Config.getPlayerLabel(ctx.ownerColor) .. ".",
                        color = ctx.ownerColor
                    })
                end },
                { label = "Matou Gus!", desc = "Todos +1 Tesouro e Gus vira Alma", costType = "free", fn = function(ctx)
                    local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
                    for _, c in ipairs(players) do
                        FS4.CardEngine.executeEffect({ kind = "gainTreasure", amount = 1 }, c, "Recompensa: Gus")
                    end
                    local rCard = FS4.Rooms and FS4.Rooms.getActiveRoomCard() or nil
                    if FS4.TableAPI.isValid(rCard) and FS4.BonusSouls and FS4.BonusSouls.awardCard then
                        FS4.BonusSouls.awardCard(rCard, ctx.ownerColor, "Derrotou Gus e ganhou Gus como Alma!")
                    end
                end }
            }
        },
        ["acbda9"] = { -- Battle Royale!!! (+3)
            paid = {{ label = "Atacar Jogador (+3)", desc = "Ataca outro jogador (precisa 3+)", costType = "free", fn = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Battle Royale (+3) — Escolha alvo:", { kind = "damagePlayer", amount = 1 }, "chooseOtherPlayer")
            end }}
        },
        ["f22bf0"] = { -- Battle Royale!!! (+4)
            paid = {{ label = "Atacar Jogador (+4)", desc = "Ataca outro jogador (precisa 4+)", costType = "free", fn = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Battle Royale (+4) — Escolha alvo:", { kind = "damagePlayer", amount = 1 }, "chooseOtherPlayer")
            end }}
        },
        ["752abe"] = { -- Battle Royale!!!!!! (+5)
            paid = {{ label = "Atacar Jogador (+5)", desc = "Ataca outro jogador (precisa 5+)", costType = "free", fn = function(ctx)
                FS4.CardEngine.openTargetPicker(ctx.ownerColor, "Battle Royale (+5) — Escolha alvo:", { kind = "damagePlayer", amount = 1 }, "chooseOtherPlayer")
            end }}
        },

        -- --------------------------------------------------------------------
        -- 6 MALDICOES RESTANTES (registradas para auditoria e hooks de turno/combate)
        -- --------------------------------------------------------------------
        ["00df77"] = { curseRule = "mustAttack" },          -- Maldicao Luxuria de Sangue
        ["1eb7e5"] = { curseRule = "tapAllOnTurnEnd" },     -- Maldicao do Impulso
        ["6fd940"] = { curseRule = "noSouls" },             -- Maldicao dos Sem Almas
        ["811653"] = { curseRule = "rechargeMax1" },        -- Maldicao da Fadiga
        ["abc178"] = { curseRule = "monsterAtkPlus1" },     -- Maldicao da Caca
        ["b00de2"] = { curseRule = "handLimit2" },          -- Maldicao das Maozinhas
    }

    Custom.turnCardIntoSoul = turnCardIntoSoul
    Custom.giveCardToOtherPlayer = giveCardToOtherPlayer
    FS4.CustomCards = Custom
end
