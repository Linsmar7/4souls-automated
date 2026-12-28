-- ============================================================================
-- 10r_card_table.lua — O que cada carta faz ao ser ativada (girada) ou paga ($), e quais usam pontos.
-- Gatilhos, passivos e as ativacoes simples ficam no cadastro (cards_db.json); os efeitos (KINDS), nos arquivos 10a a 10q.
-- CustomCards.DEFS[guid] = {
--   hasCounters: tem pontos | hasLevels: os pontos sao niveis
--   active, onActivate(ctx): ao girar a carta. ctx = { guid, obj, ownerColor, name }
--   paid = { { label, desc, costType, cost,  -- costType: coins, counters, discardLoot, life ou destroySelf
--              effect ou rollTable ou handler(ctx),
--              refuse(ctx): por que nao pode agora (antes de cobrar) | oneAtATime: uma na Pilha por vez
--              tripleWord: descartar um loot com esta palavra no nome rola 3 vezes } }
-- }
-- ============================================================================

FS4 = FS4 or {}

do
    local DEFS = FS4.CustomCards.DEFS
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local CustomCards = FS4.CustomCards

    -- Ao girar, a carta aplica este efeito em quem a ativou
    local function use(effect)
        return function(ctx) return KINDS[effect.kind](CardEngine.withGuid(effect, ctx.guid), ctx.ownerColor, ctx.name) end
    end
    -- O mesmo, em um jogador a escolha. title = texto da janela depois do nome da carta
    local function useOn(targetMode, title, effect)
        return function(ctx) return CardEngine.openTargetPicker(ctx.ownerColor, ctx.name .. title, FS4.Common.copyOf(effect), targetMode) end
    end
    -- "Role:" o resultado chega em effect.roll
    local function rollFor(kind)
        return function(ctx) return FS4.Stack.rollThen(ctx.ownerColor, ctx.ownerColor, ctx.name, { kind = kind, cardGuid = ctx.guid }) end
    end
    -- "Destrua isto. Se fizer isso, ...": a copia da Carta "?" nao tem o que destruir, e nada acontece
    local function ifDestroyed(run)
        return function(ctx) if CustomCards.destroySelf(ctx.guid) then return run(ctx) end end
    end
    -- "Destrua isto e ...": a copia da Carta "?" faz o resto
    local function destroyAnd(run)
        return function(ctx)
            CustomCards.destroySelf(ctx.guid)
            return run(ctx)
        end
    end
    local function putPoint(ctx) return CustomCards.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor) end
    -- "Ponha 1 ponto nisto, [premio], e de isto a outro jogador"
    local function pointThenGive(reward)
        return function(ctx)
            local onTable = FS4.Common.cardOf(ctx.guid) ~= nil -- a copia da Carta "?" nao recebe ponto nem muda de dono
            if onTable then putPoint(ctx) end
            reward(ctx)
            if onTable then CustomCards.giveCardToOtherPlayer(ctx.guid, ctx.ownerColor, ctx.name, true) end
        end
    end

    -- ------------------------------------------------------------------------
    -- SALAS
    -- ------------------------------------------------------------------------
    DEFS["7d2509"] = { -- Bau Eterno
        paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Bau Eterno (d6)", rollTable = {
            { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Bau Eterno (1-2): nada" },
            { min = 3, max = 3, kind = "gainCoins", amount = 4, desc = "Bau Eterno (3): +4c" },
            { min = 4, max = 5, kind = "gainCoins", amount = 7, desc = "Bau Eterno (4-5): +7c" },
            { min = 6, max = 6, kind = "sequence", effects = { { kind = "gainTreasure", amount = 1 }, { kind = "drawLoot", amount = 1 } }, desc = "Bau Eterno (6): +1 Tesouro e +1 Loot" }
        }}}
    }
    DEFS["e3d4ba"] = { -- Cartomante
        paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Cartomante (d6)", rollTable = {
            { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Cartomante (1-2): nada" },
            { min = 3, max = 3, kind = "drawLoot", amount = 1, desc = "Cartomante (3): +1 Loot" },
            { min = 4, max = 4, kind = "drawLoot", amount = 2, desc = "Cartomante (4): +2 Loot" },
            { min = 5, max = 5, kind = "drawLoot", amount = 3, desc = "Cartomante (5): +3 Loot" },
            { min = 6, max = 6, kind = "prizeAndLeave", prize = { kind = "drawLoot", amount = 6 }, desc = "Cartomante (6): +6 Loot (descarte a Sala)" }
        }}}
    }
    DEFS["c33df6"] = { -- Caca-Niqueis
        paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Caca-Niqueis (d6)", rollTable = {
            { min = 1, max = 1, kind = "reminder", amount = 1, desc = "Caca-Niqueis (1): nada" },
            { min = 2, max = 2, kind = "gainCoins", amount = 1, desc = "Caca-Niqueis (2): +1c" },
            { min = 3, max = 3, kind = "gainCoins", amount = 2, desc = "Caca-Niqueis (3): +2c" },
            { min = 4, max = 4, kind = "gainCoins", amount = 5, desc = "Caca-Niqueis (4): +5c" },
            { min = 5, max = 5, kind = "gainCoins", amount = 7, desc = "Caca-Niqueis (5): +7c" },
            { min = 6, max = 6, kind = "prizeAndLeave", prize = { kind = "gainCoins", amount = 15 }, desc = "Caca-Niqueis (6): +15c (descarte a Sala)" }
        }}}
    }
    DEFS["67f876"] = { -- Doacao de Sangue
        paid = {{ label = "-1 Vida", costType = "life", cost = 1, desc = "Doacao de Sangue (+3c)", effect = { kind = "gainCoins", amount = 3 } }}
    }
    DEFS["e19fc7"] = { -- Jogo da Concha
        paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Jogo da Concha (d6)", rollTable = {
            { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Jogo da Concha (1-2): nada" },
            { min = 3, max = 3, kind = "gainCoins", amount = 1, desc = "Jogo da Concha (3): +1c" },
            { min = 4, max = 4, kind = "drawLoot", amount = 1, desc = "Jogo da Concha (4): +1 Loot" },
            { min = 5, max = 5, kind = "gainCoins", amount = 5, desc = "Jogo da Concha (5): +5c" },
            { min = 6, max = 6, kind = "prizeAndLeave", prize = { kind = "gainTreasure", amount = 1 }, desc = "Jogo da Concha (6): +1 Tesouro (descarte a Sala)" }
        }}}
    }
    DEFS["ab57ca"] = { -- Mendigo
        paid = {{ label = "$ 3c", costType = "coins", cost = 3, desc = "Mendigo (d6)", rollTable = {
            { min = 1, max = 2, kind = "reminder", amount = 1, desc = "Mendigo (1-2): nada" },
            { min = 3, max = 4, kind = "gainCoins", amount = 2, desc = "Mendigo (3-4): +2c" },
            { min = 5, max = 5, kind = "drawLoot", amount = 2, desc = "Mendigo (5): +2 Loot" },
            { min = 6, max = 6, kind = "prizeAndLeave", prize = { kind = "gainTreasure", amount = 1 }, desc = "Mendigo (6): +1 Tesouro (descarte a Sala)" }
        }}}
    }
    DEFS["b93ee4"] = { -- Mendigo Sombrio
        paid = {{ label = "-1 Vida", costType = "life", cost = 1, desc = "Mendigo Sombrio (d6)", rollTable = {
            { min = 1, max = 2, kind = "drawLoot", amount = 2, desc = "Mendigo Sombrio (1-2): +2 Loot" },
            { min = 3, max = 5, kind = "drawLoot", amount = 1, desc = "Mendigo Sombrio (3-5): +1 Loot" },
            { min = 6, max = 6, kind = "damageSelf", amount = 1, desc = "Mendigo Sombrio (6): sofre 1 dano" }
        }}}
    }
    DEFS["1ed9b0"] = { -- Maquina de Reciclagem
        paid = {{ label = "$ 2c", costType = "coins", cost = 2, desc = "Descartar Loja ou Monstros", effect = { kind = "recycle" } }}
    }
    DEFS["5449ef"] = { -- Chave Mestre
        paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Chave Mestre (d6)", tripleWord = "chave", rollTable = {
            { min = 1, max = 4, kind = "reminder", amount = 1, desc = "Chave Mestre (1-4): nada" },
            { min = 5, max = 6, kind = "gainTreasure", amount = 1, desc = "Chave Mestre (5-6): +1 Tesouro!" }
        }}}
    }
    DEFS["141ed4"] = { -- Vagabundo Explosivo
        paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Vagabundo Explosivo (d6)", tripleWord = "bomba", rollTable = {
            { min = 1, max = 4, kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1, desc = "Vagabundo Explosivo (1-4): 1 dano" },
            { min = 5, max = 6, kind = "damageSelf", amount = 1, desc = "Vagabundo Explosivo (5-6): sofre 1 dano" }
        }}}
    }

    -- ------------------------------------------------------------------------
    -- PERSONAGENS E ITENS INICIAIS
    -- ------------------------------------------------------------------------
    DEFS["0c2bf7"] = { hasCounters = true, active = true, onActivate = use({ kind = "abyss" }) } -- Abismo
    DEFS["110acb"] = { -- Fistula
        hasCounters = true,
        paid = {{ label = "-2 Pts", costType = "counters", cost = 2, desc = "Monstro -1 dado no turno", effect = { kind = "tempMonsterRollMod", target = "chooseMonster", amount = -1 } }}
    }
    DEFS["da4c4a"] = { -- Hemoptise
        hasCounters = true, active = true, onActivate = putPoint,
        paid = {
            { label = "-1 Pt", costType = "counters", cost = 1, desc = "O ataque de um monstro vira 1", effect = { kind = "setMonsterAttack", target = "chooseMonster", amount = 1 } },
            { label = "-2 Pts", costType = "counters", cost = 2, desc = "1 dano em ate 2 alvos", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1, upTo = 2 } }
        }
    }
    DEFS["682df3"] = { hasCounters = true } -- Hipercoagulacao
    DEFS["6436b0"] = { -- O Osso
        hasCounters = true, active = true, onActivate = putPoint,
        paid = {
            { label = "-1 Pt (+1)", costType = "counters", cost = 1, desc = "+1 em rolagem", refuse = FS4.RollEffects.refuseWithoutRoll,
                handler = function(ctx) FS4.Stack.modifyTopRoll(1, ctx.ownerColor, FS4.Stack.findRoll()) end },
            { label = "-2 Pts (1d)", costType = "counters", cost = 2, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } },
            { label = "-5 Pts (Alma)", costType = "counters", cost = 5, desc = "Vira Alma!", refuse = FS4.SoulEffects.refuseBlockedSoul,
                handler = function(ctx) CustomCards.turnCardIntoSoul(ctx.guid, ctx.ownerColor, ctx.name) end }
        }
    }
    DEFS["86c5d3"] = { -- Saco de Artesanato
        hasCounters = true,
        paid = {
            { label = "Desc (+1Pt)", costType = "discardLoot", cost = 1, desc = "+1 Ponto", handler = putPoint },
            { label = "-4 Pts (Tes)", costType = "counters", cost = 4, desc = "+1 Tesouro", effect = { kind = "gainTreasure", amount = 1 } }
        }
    }
    DEFS["acd5b0"] = { -- Saco-de-Lixo
        paid = {
            { label = "$ 3c (+Loot)", costType = "coins", cost = 3, desc = "+1 jogada de Loot", effect = { kind = "extraLootPlay", amount = 1 } },
            { label = "$ 4c (Loot)", costType = "coins", cost = 4, desc = "+1 Loot", effect = { kind = "drawLoot", amount = 1 } },
            { label = "$ 6c (1d)", costType = "coins", cost = 6, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }
        }
    }
    DEFS["bbd0de"] = { -- Ibs
        paid = {
            { label = "Desc (+3c)", costType = "discardLoot", cost = 1, desc = "+3c", effect = { kind = "gainCoins", amount = 3 } },
            { label = "Desc (Canc)", costType = "discardLoot", cost = 1, desc = "Cancela o seu ataque a um monstro",
                refuse = FS4.CancelEffects.refuseCancelAttack, effect = { kind = "cancelOwnAttack" } },
            { label = "2 Desc", costType = "discardLoot", cost = 2, desc = "Cancela a habilidade de um item (ativar ou pagar) ou um loot na Pilha",
                refuse = FS4.CancelEffects.refuseCancelAbility, effect = { kind = "cancelOnStack", what = "ability" } }
        }
    }
    DEFS["398bf0"] = { active = true, onActivate = function(ctx) FS4.GroupFights.askRival(ctx.ownerColor, ctx.name) end } -- Rivalidade Entre Irmaos
    DEFS["3dcef8"] = { active = true, onActivate = use({ kind = "animaSola" }) } -- Anima Sola
    DEFS["5778db"] = { active = true, onActivate = use({ kind = "classicRoll" }) } -- Rolagem Classica
    DEFS["d20745"] = { active = true, onActivate = use({ kind = "gello" }) } -- Gello
    DEFS["df4482"] = { active = true, onActivate = function(ctx) -- Incubo
        CardEngine.openChoiceModal(ctx.ownerColor, "Incubo — Escolha um efeito:", {
            { label = "Olhar a mao de um jogador e trocar 1 carta", kind = "incubusLook", target = "chooseOtherPlayer" },
            { label = "+1 Loot e por 1 carta da mao no topo", kind = "incubusLoot" }
        })
    end }
    DEFS["f8399f"] = { active = true, onActivate = use({ kind = "raiseDiscard" }) } -- A Maldicao

    -- ------------------------------------------------------------------------
    -- TESOUROS QUE SO GUARDAM PONTOS (as regras estao em 10a, 10j e 10p)
    -- ------------------------------------------------------------------------
    DEFS["516e61"] = { hasCounters = true } -- Achocolatado
    DEFS["38091b"] = { hasCounters = true } -- Alma Amaldicoada
    DEFS["841f52"] = { hasCounters = true } -- Caixa do Alabastro
    DEFS["fa1f3f"] = { hasCounters = true } -- Fundo do Poco
    DEFS["c7a9e6"] = { hasCounters = true } -- Sombra de Judas
    DEFS["44c24e"] = { hasCounters = true } -- Gravidez Demoniaca
    DEFS["63add9"] = { hasCounters = true } -- Ultra Garoto de Carne
    DEFS["c35204"] = { hasCounters = true, hasLevels = true } -- Bum-Bo!
    DEFS["e4009a"] = { hasCounters = true, hasLevels = true } -- Doguinho Sangrento

    -- ------------------------------------------------------------------------
    -- TESOUROS PAGOS
    -- ------------------------------------------------------------------------
    DEFS["bff9f4"] = { -- Adaga de Sacrificio
        hasCounters = true,
        paid = {{ label = "-3 Pts (1d)", costType = "counters", cost = 3, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }}
    }
    DEFS["31526c"] = { -- Athame
        paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Um jogador descarta 2 loots", effect = { kind = "forceDiscardLoot", target = "choosePlayer", amount = 2, mustChoose = true } }}
    }
    DEFS["07e928"] = { -- Bateria de Carro
        active = true, onActivate = use({ kind = "mayRechargeOtherItems", amount = 3 }),
        paid = {{ label = "$ 7c (Rec)", costType = "coins", cost = 7, desc = "Recarregar Bateria de Carro", effect = { kind = "rechargeSelf" } }}
    }
    DEFS["9ab78a"] = { -- Caca-Niqueis Portatil
        paid = {{ label = "$ 3c (d6)", costType = "coins", cost = 3, desc = "Caca-Niqueis Portatil", rollTable = {
            { min = 1, max = 2, kind = "drawLoot", amount = 1, desc = "+1 Loot" },
            { min = 3, max = 4, kind = "gainCoins", amount = 4, desc = "+4c" },
            { min = 5, max = 6, kind = "reminder", amount = 1, desc = "Nada" }
        }}}
    }
    DEFS["08b397"] = { -- Chave do Papai
        paid = {{ label = "Desc. Loot", costType = "discardLoot", cost = 1, desc = "Topo de monstros -> espaco livre", effect = { kind = "placeTopMonsterNonCombat", amount = 1 } }}
    }
    DEFS["c90829"] = { -- Contrato de Baixo
        paid = {{ label = "Dest.2 (Roub)", costType = "coins", cost = 0, desc = "Destrua 2 itens seus para roubar 1 item", oneAtATime = true,
            refuse = FS4.ItemTrade.refuseContract, handler = use({ kind = "contractPick", left = 2 }) }}
    }
    DEFS["21c6f7"] = { -- D6 Eterno
        hasCounters = true, active = true, onActivate = putPoint,
        paid = {{ label = "-2 Pts", costType = "counters", cost = 2, desc = "2 ou 3 vira 1 ate fim do turno", effect = { kind = "eternalD6" } }}
    }
    DEFS["76af4d"] = { -- Fezes
        hasCounters = true,
        paid = {{ label = "-1 Pt (Prev)", costType = "counters", cost = 1, desc = "Previne proximo 1 dano", effect = { kind = "preventDamage", amount = 1 } }}
    }
    DEFS["53083c"] = { -- Fundidora
        paid = {{ label = "Desc (+3c)", costType = "discardLoot", cost = 1, desc = "Ganhe 3c", effect = { kind = "gainCoins", amount = 3 } }}
    }
    DEFS["f1a911"] = { -- Ganhador do Concurso
        paid = {{ label = "Destruir (d6x4c)", costType = "destroySelf", cost = 1, desc = "Ganhe 4x dado em moedas", handler = rollFor("contestWinnerRoll") }}
    }
    DEFS["79568f"] = { -- Gato Morto
        hasCounters = true,
        paid = {{ label = "-1 Pt (-1d)", costType = "counters", cost = 1, desc = "Previne 1 dano", effect = { kind = "preventDamage", amount = 1 } }}
    }
    DEFS["e7b89d"] = { -- Lamina Dourada
        paid = {{ label = "$ 5c (1d)", costType = "coins", cost = 5, desc = "1 dano em alvo", effect = { kind = "dealDamage", target = "chooseMonsterOrPlayer", amount = 1 } }}
    }
    DEFS["b740cd"] = { -- Maquina de Doacao
        paid = {{ label = "Dar Item (+8c)", costType = "coins", cost = 0, desc = "De 1 item seu a outro jogador e ganhe 8c", refuse = FS4.ItemTrade.refuseDonation, handler = use({ kind = "donatePick" }) }}
    }
    DEFS["fbc3d2"] = { -- O Pote
        paid = {{ label = "$ 4c (Prev)", costType = "coins", cost = 4, desc = "Previne 1 dano", effect = { kind = "preventDamage", target = "chooseMonsterOrPlayer", amount = 1, mustChoose = true } }}
    }
    DEFS["09a6f6"] = { -- Pacote de Baterias
        hasCounters = true,
        paid = {{ label = "-2 Pts (Rec)", costType = "counters", cost = 2, desc = "Recarregar todos itens de um jogador", effect = { kind = "rechargeAll", target = "choosePlayer" } }}
    }
    DEFS["990df1"] = { -- Pague para Jogar
        paid = {{ label = "$ 10c (Roub)", costType = "coins", cost = 10, desc = "Roube 1 item nao-eterno de um jogador", refuse = FS4.ItemTrade.refuseSteal, handler = use({ kind = "stealPlayerItem" }) }}
    }
    DEFS["6a71c9"] = { -- Sacola do Keeper
        paid = {{ label = "$ 4c (Dar)", costType = "coins", cost = 4, desc = "Dar para outro jogador", oneAtATime = true,
            handler = function(ctx) CustomCards.giveCardToOtherPlayer(ctx.guid, ctx.ownerColor, ctx.name, true) end }}
    }
    DEFS["79271b"] = { -- Sucubo
        paid = {{ label = "$ 3c (+2Loot)", costType = "coins", cost = 3, desc = "+2 jogadas de Loot no turno", effect = { kind = "extraLootPlay", amount = 2 } }}
    }
    DEFS["9a9e5e"] = { -- Tecnologia X
        hasCounters = true, active = true, onActivate = putPoint,
        paid = {{ label = "-3 Pts (Matar)", costType = "counters", cost = 3, desc = "Mate 1 jogador ou monstro", effect = { kind = "killTarget", target = "chooseMonsterOrPlayer", amount = 99 } }}
    }
    DEFS["be894c"] = { -- Terra Sagrada
        hasCounters = true,
        paid = {{ label = "-3 Pts (Topo)", costType = "counters", cost = 3, desc = "Topo do descarte de loot -> mao",
            refuse = function() return not FS4.TableAPI.isValid(FS4.TableAPI.getDiscardObject("LOOT")) and "O descarte de loot esta vazio." or nil end,
            handler = use({ kind = "topDiscardToHand" }) }}
    }
    DEFS["38b8e0"] = { -- Tratamento Experimental
        paid = {{ label = "Destruir (d6)", costType = "destroySelf", cost = 1, desc = "Tratamento Experimental (d6)", rollTable = {
            { min = 1, max = 1, kind = "killPlayer" },
            { min = 2, max = 2, kind = "drawLoot", amount = 3 },
            { min = 3, max = 3, kind = "gainCoins", amount = 9 },
            { min = 4, max = 4, kind = "gainTreasure", amount = 1 },
            { min = 5, max = 5, kind = "gainTreasure", amount = 2 },
            { min = 6, max = 6, kind = "becomeSoul" }
        }}}
    }
    DEFS["7f53f8"] = { -- Vagabundo Eletrico
        paid = {{ label = "$ 4c (Rec)", costType = "coins", cost = 4, desc = "Recarregue 1 item", effect = { kind = "rechargeChosenItem", amount = 1 } }}
    }

    -- ------------------------------------------------------------------------
    -- TESOUROS QUE ATIVAM
    -- ------------------------------------------------------------------------
    local function active(guid, onActivate) DEFS[guid] = { active = true, onActivate = onActivate } end

    -- Dano, vida e morte
    active("a7165e", destroyAnd(function(ctx) -- Mega Mae
        KINDS.damageAllMonsters({ amount = 3 }, ctx.ownerColor, ctx.name)
        KINDS.damageAllPlayers({ amount = 3 }, ctx.ownerColor, ctx.name)
    end))
    active("e2eef2", use({ kind = "guppysPaw" })) -- Pata do Guppy
    active("c55d52", useOn("choosePlayer", " — O proximo dano vira 1", { kind = "reduceNextDamage" })) -- Sutia da Mamae
    active("7d7afa", ifDestroyed(use({ kind = "planC" }))) -- Plano C

    -- Cartas que fazem um pouco de tudo
    active("8cbf66", use({ kind = "bible" })) -- A Biblia
    active("4733e7", destroyAnd(rollFor("pandoraRoll"))) -- Caixa de Pandora
    active("04f370", destroyAnd(use({ kind = "chaosCard" }))) -- Carta do Caos
    active("1ee418", destroyAnd(use({ kind = "rKey" }))) -- Tecla R

    -- Moedas e loot
    active("8af59d", useOn("choosePlayer", " — Escolha jogador (1-3 dobra / 4-6 zera):", { kind = "crookedPennyTarget", amount = 1 })) -- Moeda Torta
    active("e5549b", useOn("choosePlayer", " — Dobrar saques de Loot ate fim do turno:", { kind = "setDoubleLootColor", amount = 1 })) -- Dois de Paus
    active("632960", use({ kind = "secondHandOffer" })) -- Roupas de Segunda Mao
    active("93c585", useOn("chooseOtherPlayer", " — Quem da uma carta de loot?", { kind = "admirerAsk" })) -- Admirador Distante
    active("75976e", useOn("chooseOtherPlayer", "", { kind = "friendBag" })) -- Sacola da Amizade
    active("41089d", use({ kind = "passHandsLeft" })) -- Caos
    active("cd60a2", use({ kind = "compost" })) -- Adubo
    active("b1b42e", destroyAnd(use({ kind = "unlimitedLootPlays" }))) -- Caixa!
    active("c2303f", use({ kind = "blankCard" })) -- Carta em Branco

    -- Baralhos e descartes
    active("4d6bf1", use({ kind = "lookDeck", amount = 1, look = "discard" })) -- Mosca Inteligente
    active("6b124c", use({ kind = "ouijaBoard" })) -- Tabuleiro Ouija
    active("e88e25", use({ kind = "blackCandle" })) -- Vela Preta
    active("ea787b", use({ kind = "millAllDecks" })) -- Descascador de Batata
    active("41bc02", use({ kind = "shovelMonster" })) -- A Pa
    active("cade6e", use({ kind = "redKey" })) -- Chave Vermelha
    active("345fa0", function(ctx) -- Descarga!
        CardEngine.openChoiceModal(ctx.ownerColor, ctx.name .. " — Escolha um", {
            { label = "Monstros que nao estao sendo atacados: fundo do baralho", kind = "flushMonsters", mustChoose = true },
            { label = "Itens da Loja: fundo do baralho", kind = "flushTreasures", mustChoose = true }
        })
    end)

    -- Dado
    active("849bae", use({ kind = "treasureDice", what = "attack", adds = { 2, 1 } })) -- 20/20
    active("42e9ed", use({ kind = "treasureDice", what = "other", adds = { 2, 1 } })) -- Pe da Sorte
    active("46407e", use({ kind = "treasureDice", adds = { 1 } })) -- Dobrador de Colher
    active("00bc3d", use({ kind = "treasureDice", adds = { -2, -1 } })) -- Mini Cogumelo
    active("e213e5", use({ kind = "treasureDice", sets = { 6, 1 } })) -- Divindade
    active("bb7df3", use({ kind = "treasureDice", sets = { 3 } })) -- Libra
    active("de60c0", use({ kind = "askNumber", pick = "crystalPick" })) -- Bola de Cristal
    active("768a68", use({ kind = "askNumber", pick = "candlePick" })) -- Vela Vermelha
    active("1ca1e8", use({ kind = "saltyLemonade" })) -- Limonada Salgada
    active("733347", rollFor("whiteBeanRoll")) -- Feijao Branco

    -- Pilha
    active("f742d4", use({ kind = "cancelOnStack", what = "item" })) -- NAO!
    active("a46067", use({ kind = "cancelOnStack", what = "mine" })) -- Eu nao posso acreditar...

    -- Itens em jogo: destruir, rerolar, trocar, copiar
    active("10cdb5", ifDestroyed(useOn("choosePlayer", " — Rerolar todos os itens de", { kind = "rerollAllOf", mustChoose = true }))) -- O D4
    active("f81881", function(ctx) KINDS.glassCannon({ cannonGuid = ctx.guid }, ctx.ownerColor, ctx.name) end) -- Canhao de Vidro
    active("e99280", use({ kind = "detonator" })) -- Detonador Remoto
    active("d656ed", use({ kind = "mutantSpider" })) -- Aranha Mutante
    active("d36db6", use({ kind = "auction" })) -- Martelo de Leilao
    active("162a3c", destroyAnd(useOn("chooseOtherPlayer", " — Escolha outro jogador:", { kind = "divorcePapers", amount = 1 }))) -- Papeis do Divorcio
    active("769a3d", use({ kind = "decoyAsk" })) -- Isca
    active("de35a9", use({ kind = "diplopia" })) -- Diplopia
    active("79d4c2", use({ kind = "becomeAnyItem" })) -- Massa de Modelar
    active("a1d84e", use({ kind = "becomeEternalItem" })) -- Heranca
    active("529d4e", use({ kind = "undefinedAsk" })) -- Indefinido
    active("c44ff2", use({ kind = "copyTapAbility", notEternal = true })) -- Placebo
    active("4bb6cf", use({ kind = "marbles" })) -- Bolinhas de Gude
    active("d3d6f7", ifDestroyed(use({ kind = "clickerAsk" }))) -- Controle Remoto

    -- Pontos
    DEFS["3280f2"] = { hasCounters = true, active = true, onActivate = use({ kind = "jarOfFlies" }) } -- Jarro de Moscas
    DEFS["3888a4"] = { hasCounters = true, active = true, onActivate = pointThenGive(use({ kind = "coinsPerPoint" })) } -- Moeda do Keeper
    DEFS["809aa5"] = { hasCounters = true, active = true, onActivate = pointThenGive(use({ kind = "gainTreasure", amount = 1 })) } -- Pele Magica

    -- Almas
    active("3de8db", destroyAnd(use({ kind = "everyoneDestroysSoul" }))) -- Me Esquecam Agora
    active("99e4f7", use({ kind = "momsShovel" })) -- Pa da Mamae

    -- Monstros
    active("363693", use({ kind = "manualAsk" })) -- Manual do Monstro
    active("77d4fb", use({ kind = "friendBall" })) -- Bola da Amizade
end
