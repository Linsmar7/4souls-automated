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
    -- Copia do efeito com a carta de origem (contadores e recarga precisam saber qual carta disparou)
    local function withGuid(ef, guid)
        local copy = {}
        for k, v in pairs(ef) do copy[k] = v end
        copy.cardGuid = guid
        return copy
    end

    local function scanBoardRaw(playerColor)
        local found = {}
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then
            return found
        end

        local seenGuids = {}
        local pontos = PONTOS[playerColor]
        -- Escaneia slots 1..14 (mesa) + 15..16 (maldicoes/pilulas) para disparar triggers de Maldicoes!
        for idx = 1, 16 do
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

    function CardEngine.scanPlayerBoard(playerColor)
        return FS4.TableAPI.withScanCache(function() return scanBoardRaw(playerColor) end)
    end

    -- Verifica se um jogador possui uma carta especifica pelo GUID na mesa (slots 1..14)
    function CardEngine.hasBoardGuid(playerColor, targetGuid)
        if not targetGuid then return false, nil end
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.guid == targetGuid then
                return true, c
            end
        end
        return false, nil
    end

    -- Verifica se um jogador tem determinado efeito passivo/custom na mesa (slots 1..14)
    function CardEngine.hasBoardEffect(playerColor, kindName)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.kind == kindName then
                        return true, c
                    end
                end
            end
        end
        return false, nil
    end

    local BITTEN_LEAF = "51ccef"

    -- Consome escudo de prevencao de dano (ex: V. O Hierofante, Coracao da Alma)
    function CardEngine.consumeDamagePrevention(targetColor, dmg, sourceName)
        dmg = tonumber(dmg) or 0
        if dmg <= 0 then return 0 end
        if FS4.TreasuresExtra and FS4.TreasuresExtra.capDamage then dmg = FS4.TreasuresExtra.capDamage(targetColor, dmg) end

        -- Folha Mordida: fora do proprio turno, previne todo dano (99 = efeito que mata, nao e dano)
        if dmg < 99 and FS4.State.data.activeColor ~= targetColor and CardEngine.hasBoardGuid(targetColor, BITTEN_LEAF) then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "Folha Mordida preveniu " .. tostring(dmg) .. " dano!",
                reason = "Motivo: " .. FS4.Config.getPlayerLabel(targetColor) .. " nao sofre dano fora do proprio turno (fonte: " .. tostring(sourceName or "efeito") .. ").",
                color = targetColor
            })
            return 0
        end

        -- Trinkets que rolam ao receber dano (Bola de pelo do Guppy: 6 previne 1)
        for _, c in ipairs(CardEngine.scanPlayerBoard(targetColor)) do
            for _, ef in ipairs(c.customEffects or {}) do
                if ef.kind == "rollPreventDamage" and dmg > 0 then
                    local d6 = math.random(1, 6)
                    local ok = d6 == (tonumber(ef.rollNumber) or 6)
                    if ok then dmg = math.max(0, dmg - (tonumber(ef.amount) or 1)) end
                    FS4.Notifier.notify({
                        category = "TRIGGER",
                        title = c.name .. " (" .. tostring(d6) .. "): " .. (ok and "preveniu 1 de dano!" or "nao preveniu"),
                        reason = "Motivo: Rolagem automatica ao receber dano de " .. tostring(sourceName or "efeito") ..
                                 " (precisa de " .. tostring(ef.rollNumber or 6) .. ").",
                        color = targetColor
                    })
                end
            end
        end
        if dmg <= 0 then return 0 end

        local pool = FS4.State and FS4.State.data and FS4.State.data.damagePreventByColor
        local shield = (pool and tonumber(pool[targetColor])) or 0
        if shield <= 0 then return dmg end
        local blocked = math.min(shield, dmg)
        pool[targetColor] = shield - blocked
        local rem = dmg - blocked
        FS4.Notifier.notify({
            category = "TRIGGER",
            title = "Escudo preveniu " .. tostring(blocked) .. " dano em " .. FS4.Config.getPlayerLabel(targetColor) .. "!",
            reason = "Motivo: Prevencao de dano absorveu " .. tostring(blocked) .. " de " .. tostring(dmg) ..
                     " (restam " .. tostring(pool[targetColor]) .. " de escudo; fonte: " .. tostring(sourceName or "efeito") .. ").",
            color = targetColor
        })
        return rem
    end

    -- Dispara efeitos quando uma carta/item e destruido (ex: Osso da Sorte -> +1 Tesouro)
    function CardEngine.onCardDestroyed(cardGuid, ownerColor, cardName)
        if not cardGuid or not FS4.Config.isValidPlayerColor(ownerColor) then return end
        if FS4.TreasuresExtra and FS4.TreasuresExtra.onItemDestroyed then FS4.TreasuresExtra.onItemDestroyed(cardGuid) end
        -- Sombra de Judas: ao ser destruida, X moedas e X loots (X = pontos nela)
        if cardGuid == "c7a9e6" and FS4.CustomCards then
            local pts = FS4.CustomCards.getCounters(cardGuid)
            if pts > 0 then
                FS4.CustomCards.setCounters(cardGuid, 0)
                FS4.TableAPI.changeCoins(ownerColor, pts)
                FS4.TableAPI.drawLootToPlayer(ownerColor, pts)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Sombra de Judas: +" .. tostring(pts) .. "c e +" .. tostring(pts) .. " Loot!",
                    reason = "Motivo: Foi destruida com " .. tostring(pts) .. " ponto(s).",
                    color = ownerColor
                })
            end
        end
        local db = FS4.CardsDB and FS4.CardsDB[cardGuid] or nil
        if db and type(db.efeitos) == "table" then
            for _, ef in ipairs(db.efeitos) do
                if ef.trigger == "onDestroyed" then
                    CardEngine.runEffectDef(ef, ownerColor, cardName or db.nome or "Item")
                end
            end
        end
    end

    -- Causa dano NAO-COMBATE a um jogador, respeitando Calo e Escudo de Prevencao de Dano!
    function CardEngine.dealNonCombatDamageToPlayer(targetColor, amount, cardName)
        amount = tonumber(amount) or 1
        if amount <= 0 then return false end
        local hasCallus, callusCard = CardEngine.hasBoardEffect(targetColor, "preventNonCombatDamage")
        if hasCallus then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = (callusCard and callusCard.name or "Calo") .. " preveniu " .. tostring(amount) .. " dano!",
                reason = "Motivo: Calo previne todo dano que nao seja de origem de combate em " ..
                         FS4.Config.getPlayerLabel(targetColor) .. " (fonte: " .. tostring(cardName or "efeito") .. ").",
                color = targetColor
            })
            return true
        end
        amount = CardEngine.consumeDamagePrevention(targetColor, amount, cardName)
        if amount <= 0 then return true end
        local vc = FS4.TableAPI.getPlayerCounter(targetColor, "Vida")
        if FS4.TableAPI.isValid(vc) then
            pcall(function() vc.call("FS4_causarDanoJogador", { dano = amount }) end)
        end
        CardEngine.onPlayerTookDamage(targetColor, amount)
        return true
    end

    -- Cartas que so valem na PRIMEIRA vez que o dono sofre dano em cada turno
    local FIRST_DAMAGE_ONLY = { ["a19804"] = true } -- O Habito

    -- Trigger ao jogador sofrer dano (ex: Moeda Cuspida: +1c; ou qualquer carta com trigger onTakeDamage)
    function CardEngine.onPlayerTookDamage(playerColor, amount)
        if not FS4.Config.isValidPlayerColor(playerColor) or (tonumber(amount) or 0) <= 0 then return end
        local d = FS4.State.data
        d.damageTakenThisTurn = d.damageTakenThisTurn or {}
        local hits = (tonumber(d.damageTakenThisTurn[playerColor]) or 0) + 1
        d.damageTakenThisTurn[playerColor] = hits
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onTakeDamage" and (hits == 1 or not FIRST_DAMAGE_ONLY[c.guid]) then
                        CardEngine.runEffectDef(withGuid(ef, c.guid), playerColor, c.name)
                    end
                end
            end
        end
    end

    -- Resolucao da rolagem de II. A Alta Sacerdotisa (dano igual ao numero rolado no alvo escolhido)
    function CardEngine.resolveHighPriestessRoll(ownerColor, finalVal, hpTarget, cardName)
        local dmg = math.max(1, tonumber(finalVal) or 1)
        local cName = tostring(cardName or "II. A Alta Sacerdotisa")
        if hpTarget.kind == "m" and hpTarget.slotId then
            local slot = FS4.Config.MONSTER_SLOTS[hpTarget.slotId]
            local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
            if FS4.TableAPI.isValid(counter) then
                local ok, res = pcall(function()
                    return counter.call("FS4_causarDanoMonstro", { dano = dmg, atacante = ownerColor })
                end)
                if ok and type(res) == "table" and res.ok then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = cName .. " (" .. tostring(dmg) .. "): -" .. tostring(dmg) .. " HP em " .. tostring(hpTarget.name),
                        reason = "Motivo: Dano igual ao numero rolado (" .. tostring(dmg) .. ") aplicado em " .. tostring(hpTarget.name) .. ".",
                        color = ownerColor
                    })
                    if res.morreu and FS4.Combat and FS4.Combat.handleMonsterDefeated then
                        FS4.Combat.handleMonsterDefeated({
                            slotId = hpTarget.slotId,
                            attackerColor = ownerColor,
                            monsterName = hpTarget.name
                        }, res.guid, res.stats)
                    end
                end
            end
        elseif hpTarget.kind == "p" and hpTarget.color then
            CardEngine.dealNonCombatDamageToPlayer(hpTarget.color, dmg, cName)
            FS4.Notifier.notify({
                category = "MORTE",
                title = cName .. " (" .. tostring(dmg) .. "): " .. FS4.Config.getPlayerLabel(hpTarget.color) .. " -" .. tostring(dmg) .. " Vida",
                reason = "Motivo: Dano igual ao numero rolado (" .. tostring(dmg) .. ") aplicado em " .. FS4.Config.getPlayerLabel(hpTarget.color) .. ".",
                color = hpTarget.color
            })
        end
    end

    -- Ficha de Poker: intercepta 1o ganho de moedas positivo do turno
    function CardEngine.interceptFirstCoinGain(playerColor, amount)
        if not FS4.Config.isValidPlayerColor(playerColor) or amount <= 0 then return false end
        FS4.State.data.coinGainCountThisTurn = FS4.State.data.coinGainCountThisTurn or {}
        if (tonumber(FS4.State.data.coinGainCountThisTurn[playerColor]) or 0) > 0 then
            return false
        end
        local hasChip, chipCard = CardEngine.hasBoardEffect(playerColor, "pokerChip")
        if not hasChip then
            FS4.State.data.coinGainCountThisTurn[playerColor] = 1
            return false
        end
        FS4.State.data.coinGainCountThisTurn[playerColor] = 1
        local d6 = math.random(1, 6)
        local cName = chipCard and chipCard.name or "Ficha de Poker"
        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = playerColor,
            title = cName .. " (+" .. tostring(amount) .. "c)",
            details = "Motivo: 1o ganho de moedas no turno com " .. cName .. " (1-3: ganha 1c; 4-6: ganha " .. tostring(amount * 2) .. "c).",
            rollBase = d6,
            rollMod = 0,
            rollSource = "POKER_CHIP",
            pokerChipAmount = amount,
            cardName = cName
        })
        return true
    end

    function CardEngine.resolvePokerChipRoll(playerColor, finalVal, origAmount)
        local gain = (finalVal <= 3) and 1 or (origAmount * 2)
        FS4.TableAPI.changeCoins(playerColor, gain, true)
        FS4.Notifier.notify({
            category = "TRIGGER",
            title = "Ficha de Poker (" .. tostring(finalVal) .. "): +" .. tostring(gain) .. "c",
            reason = "Motivo: Rolagem " .. tostring(finalVal) .. " transformou +" .. tostring(origAmount) .. "c em +" .. tostring(gain) .. "c para " .. FS4.Config.getPlayerLabel(playerColor) .. ".",
            color = playerColor
        })
    end

    -- Sacola do Almoco: intercepta a 1a destruicao e coloca 1 contador (+1 Vida) em vez de destruir
    function CardEngine.tryInterceptDestroy(cardGuid, ownerColor, cardName)
        if not cardGuid then return false end
        local db = FS4.CardsDB and FS4.CardsDB[cardGuid] or nil
        local hasShield = false
        if db and type(db.efeitos) == "table" then
            for _, ef in ipairs(db.efeitos) do
                if ef.kind == "lunchBagShield" then hasShield = true break end
            end
        end
        if not hasShield then return false end

        FS4.State.data.cardCounters = FS4.State.data.cardCounters or {}
        local cnt = tonumber(FS4.State.data.cardCounters[cardGuid]) or 0
        if cnt == 0 then
            FS4.State.data.cardCounters[cardGuid] = 1
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                local cur = tonumber(vc.getVar("val")) or 2
                pcall(function() vc.call("setValue", cur + 1) end)
            end
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = tostring(cardName or "Sacola do Almoco") .. ": +1 contador (+1 Vida)!",
                reason = "Motivo: Em vez de ser destruida, recebeu 1 contador e concede +1 de Vida para " .. FS4.Config.getPlayerLabel(ownerColor) .. ".",
                color = ownerColor
            })
            return true
        end
        return false
    end

    -- Coleta itens nao-eternos destruiveis de todos os jogadores (para Berkano / Perthro / Runa Negra)
    local function collectAllDestroyableItems(preferColor)
        local list = {}
        local order = {}
        if preferColor then table.insert(order, preferColor) end
        for _, c in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
            if c ~= preferColor then table.insert(order, c) end
        end
        for _, pColor in ipairs(order) do
            if FS4.Combat and FS4.Combat.getDestroyableItems then
                local items = FS4.Combat.getDestroyableItems(pColor)
                for _, it in ipairs(items) do
                    table.insert(list, {
                        guid = it.guid,
                        name = it.name,
                        ownerColor = pColor
                    })
                end
            end
        end
        return list
    end

    -- Resolve quantidade dinamica (amountExpr: X = mao, moedas, monstros, itens, almas)
    local function resolveAmount(effect, ownerColor)
        local expr = effect.amountExpr
        if not expr or expr == "" or expr == "fixed" then
            return tonumber(effect.amount) or 1
        end
        if expr == "handCount" then
            return FS4.TableAPI.getHandCount(ownerColor)
        elseif expr == "monsterSlots" then
            return tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS
        elseif expr == "monsterSlotsPlusHand" then
            return (tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS) + FS4.TableAPI.getHandCount(ownerColor)
        elseif expr == "coins" then
            return FS4.TableAPI.getCoins(ownerColor)
        elseif expr == "itemCount" then
            local b = CardEngine.scanPlayerBoard(ownerColor)
            local cnt = 0
            for _, c in ipairs(b) do
                if c.slot >= 2 then cnt = cnt + 1 end
            end
            return cnt
        elseif expr == "soulCount" then
            return FS4.TableAPI.countPlayerSouls(ownerColor)
        end
        return tonumber(effect.amount) or 1
    end

    -- ------------------------------------------------------------------------
    -- EXECUTOR DE EFEITOS AUTOMATICOS (USADO POR TRIGGERS E LOOTS)
    -- ------------------------------------------------------------------------
    local function trackTempLife(color, amount)
        local d = FS4.State.data
        d.tempLifeByColor = d.tempLifeByColor or {}
        d.tempLifeByColor[color] = (tonumber(d.tempLifeByColor[color]) or 0) + amount
    end

    function CardEngine.executeEffect(effect, ownerColor, cardName)
        if type(effect) ~= "table" then return false end
        local kind = effect.kind
        local amount = resolveAmount(effect, ownerColor)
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
            if CardEngine.hasBoardEffect(ownerColor, "greedProtection") then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Costela do Greed protegeu moedas de " .. label .. "!",
                    reason = "Motivo: Habilidades nao podem fazer " .. label .. " perder dinheiro (" .. cardName .. ").",
                    color = ownerColor
                })
                return true
            end
            FS4.TableAPI.changeCoins(ownerColor, -amount)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": -" .. tostring(amount) .. "c (" .. label .. ")",
                reason = "Motivo: Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "dealDamage" or kind == "damageSelf" then
            local hasCallus = CardEngine.hasBoardEffect(ownerColor, "preventNonCombatDamage")
            CardEngine.dealNonCombatDamageToPlayer(ownerColor, amount, cardName)
            if not hasCallus then
                FS4.Notifier.notify({
                    category = "MORTE",
                    title = cardName .. ": " .. label .. " sofreu " .. tostring(amount) .. " dano",
                    reason = "Motivo: Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "damageAllPlayers" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            for _, pColor in ipairs(players) do
                CardEngine.dealNonCombatDamageToPlayer(pColor, amount, cardName)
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
            for i = 1, math.max(1, amount) do
                -- Espera a carta anterior pousar, senao as duas vao para o mesmo slot
                Wait.time(function()
                    FS4.Shop.gainTopDeck(ownerColor, "Motivo: Efeito automatico de " .. cardName .. ".")
                    if FS4.BonusSouls and FS4.BonusSouls.onTreasureGained then
                        FS4.BonusSouls.onTreasureGained(ownerColor)
                    end
                end, (i - 1) * 0.9)
            end
            return true

        elseif kind == "becomeSoul" then
            local g = effect.sourceCardGuid
            FS4.TableAPI.withCard(g, "TREASURE", function()
                FS4.CustomCards.turnCardIntoSoul(g, ownerColor, cardName)
            end)
            return true

        elseif kind == "attackTopCoverSlot" then
            return FS4.Combat.attackTopDeck(ownerColor, effect.slotId)

        elseif kind == "returnPeekedCard" then
            local card = effect.cardGuid and getObjectFromGUID(effect.cardGuid) or nil
            if not FS4.TableAPI.putInDeck(card, effect.deckKey, effect.toBottom) then
                FS4.Notifier.warnPlayer(ownerColor, "Carta nao encontrada", "Devolva manualmente a carta que voce olhou ao baralho.")
                return true
            end
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": " .. label .. " deixou a carta no " .. (effect.toBottom and "fundo" or "topo"),
                reason = "Motivo: Olhou a carta do topo do baralho e escolheu onde devolve-la.",
                color = ownerColor
            })
            return true

        elseif kind == "secondHandAccept" then
            FS4.TableAPI.drawLootToPlayer(ownerColor, 1, function()
                -- Espera a carta comprada chegar na mao para ela tambem poder ser escolhida
                Wait.time(function()
                    CardEngine.executeEffect({ kind = "secondHandPick", destColor = effect.destColor, page = 0 }, ownerColor, cardName)
                end, 0.8)
            end)
            return true

        elseif kind == "secondHandPick" then
            local hand = FS4.Combat.getHandLootCards(ownerColor)
            if #hand == 0 then return true end
            -- O painel tem 4 botoes: 3 cartas por pagina quando a mao nao cabe
            local perPage = (#hand <= 4) and 4 or 3
            local first = (tonumber(effect.page) or 0) * perPage
            if first >= #hand then first = 0 end
            local opts = {}
            for i = first + 1, math.min(#hand, first + perPage) do
                table.insert(opts, { label = "Dar: " .. hand[i].name, kind = "giveLootCard", cardGuid = hand[i].guid, destColor = effect.destColor })
            end
            if #hand > perPage then
                table.insert(opts, { label = "Ver outras cartas", kind = "secondHandPick", destColor = effect.destColor, page = first / perPage + 1, onClose = true })
            else
                opts[1].onClose = true
            end
            return CardEngine.openChoiceModal(ownerColor, "Dar 1 Loot a " .. FS4.Config.getColorName(effect.destColor), opts)

        elseif kind == "giveLootCard" then
            local card = effect.cardGuid and getObjectFromGUID(effect.cardGuid) or nil
            if not FS4.TableAPI.isValid(card) then
                FS4.Notifier.warnPlayer(ownerColor, "Carta nao encontrada", "Entregue 1 Loot manualmente.")
                return true
            end
            card.deal(1, effect.destColor)
            FS4.Notifier.notify({
                category = "LOOT",
                title = label .. " deu 1 Loot a " .. FS4.Config.getPlayerLabel(effect.destColor),
                reason = "Motivo: Aceitou o Loot de " .. cardName .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "preventDamage" then
            FS4.State.data.damagePreventByColor = FS4.State.data.damagePreventByColor or {}
            FS4.State.data.damagePreventByColor[ownerColor] = (tonumber(FS4.State.data.damagePreventByColor[ownerColor]) or 0) + amount
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": previne proximo " .. tostring(amount) .. " dano (" .. label .. ")",
                reason = "Motivo: Escudo real de prevencao de dano ativo em " .. label .. " ate o fim do turno (total: " ..
                         tostring(FS4.State.data.damagePreventByColor[ownerColor]) .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "addTempLife" then
            local vidaCounter = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vidaCounter) then
                local cur = tonumber(vidaCounter.getVar("val")) or 2
                pcall(function() vidaCounter.call("setValue", cur + amount) end)
                trackTempLife(ownerColor, amount)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": +" .. tostring(amount) .. " Vida temp (" .. label .. ")",
                    reason = "Motivo: " .. cardName .. " aumentou a Vida de " .. tostring(cur) .. " para " .. tostring(cur + amount) .. ".",
                    color = ownerColor
                })
                return true
            end

        elseif kind == "healPlayer" then
            local vidaCounter = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vidaCounter) then
                local cur = tonumber(vidaCounter.getVar("val")) or 2
                local novo = cur + amount
                pcall(function() vidaCounter.call("setValue", novo) end)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": " .. label .. " curou +" .. tostring(amount) .. " Vida",
                    reason = "Motivo: " .. cardName .. " (Vida: " .. tostring(cur) .. " -> " .. tostring(novo) .. ").",
                    color = ownerColor
                })
                return true
            end

        elseif kind == "stealCoins" then
            local caster = effect.casterColor or FS4.State.data.activeColor or ownerColor
            local victim = ownerColor
            local avail = FS4.TableAPI.getCoins(victim)
            local stolen = math.min(avail, math.max(0, amount))
            if stolen > 0 then
                FS4.TableAPI.changeCoins(victim, -stolen)
                FS4.TableAPI.changeCoins(caster, stolen)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = FS4.Config.getPlayerLabel(caster) .. " roubou " .. tostring(stolen) .. "c de " .. label,
                reason = "Motivo: Efeito automatico de " .. cardName .. ".",
                color = caster
            })
            return true

        elseif kind == "tempAttackBonus" then
            FS4.State.data.tempAttackBonusByColor = FS4.State.data.tempAttackBonusByColor or {}
            FS4.State.data.tempAttackBonusByColor[ownerColor] = (tonumber(FS4.State.data.tempAttackBonusByColor[ownerColor]) or 0) + amount
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +" .. tostring(amount) .. " ATK ate o fim do turno (" .. label .. ")",
                reason = "Motivo: Bonus temporario de ataque aplicado automaticamente nos combates deste turno.",
                color = ownerColor
            })
            return true

        elseif kind == "tempRollBonus" then
            FS4.State.data.tempRollBonusByColor = FS4.State.data.tempRollBonusByColor or {}
            FS4.State.data.tempRollBonusByColor[ownerColor] = (tonumber(FS4.State.data.tempRollBonusByColor[ownerColor]) or 0) + amount
            local s = amount > 0 and ("+" .. tostring(amount)) or tostring(amount)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": " .. s .. " em rolagens de ataque no turno (" .. label .. ")",
                reason = "Motivo: Bonus temporario de rolagem aplicado automaticamente neste turno.",
                color = ownerColor
            })
            return true

        elseif kind == "destroyCardGuid" then
            local targetGuid = effect.targetGuid
            local itemOwner = effect.itemOwnerColor or ownerColor
            local card = targetGuid and getObjectFromGUID(targetGuid) or nil
            local cName = FS4.TableAPI.isValid(card) and FS4.TableAPI.getCardDisplayName(card, "Item") or "Item"
            if CardEngine.tryInterceptDestroy(targetGuid, itemOwner, cName) then return true end
            if FS4.TableAPI.isValid(card) then
                FS4.TableAPI.discardCard(card, "TREASURE", false)
            end
            CardEngine.onCardDestroyed(targetGuid, itemOwner, cName)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": destruiu " .. cName .. " (" .. FS4.Config.getColorName(itemOwner) .. ")",
                reason = "Motivo: Item nao-eterno destruido e enviado ao Descarte de Tesouros.",
                color = itemOwner
            })
            return true

        elseif kind == "destroyChosenItem" then
            local items = collectAllDestroyableItems(ownerColor)
            if #items == 0 then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cardName .. ": nenhum item destruivel na mesa",
                    reason = "Motivo: Nao ha itens nao-eternos para destruir.",
                    color = ownerColor
                })
                return true
            end
            local opts = {}
            for i = 1, math.min(4, #items) do
                local it = items[i]
                table.insert(opts, {
                    label = "Destruir: " .. it.name .. " (" .. FS4.Config.getColorName(it.ownerColor) .. ")",
                    kind = "destroyCardGuid",
                    targetGuid = it.guid,
                    itemOwnerColor = it.ownerColor
                })
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Destruir Item", opts)

        elseif kind == "discardMonsterOrRoom" then
            local opts = {}
            if FS4.State.data.roomsEnabled then
                table.insert(opts, { label = "Descartar Sala Ativa", kind = "discardSlotCard", slotKind = "ROOM" })
            end
            local combatSlot = (FS4.Combat and FS4.Combat.isActive()) and FS4.Combat.getCurrent().slotId or nil
            for i = 1, 5 do
                if i ~= combatSlot and #opts < 4 then
                    local k, _, mName = FS4.Combat.classifyMonsterSlot(i)
                    if k ~= "VAZIO" then
                        table.insert(opts, {
                            label = "Descartar: " .. tostring(mName),
                            kind = "discardSlotCard",
                            slotKind = "MONSTER",
                            slotId = i
                        })
                    end
                end
            end
            if #opts > 0 then
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Descartar Carta", opts)
            end
            return true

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

        elseif kind == "bittenLeafCancel" then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "Folha Mordida: " .. label .. " cancelou " .. tostring(effect.lootName) .. "!",
                reason = "Motivo: 1a vez no turno em que o loot de outro jogador escolheu " .. label .. " como alvo.",
                color = ownerColor
            })
            return true

        elseif kind == "bittenLeafAllow" then
            return CardEngine.applyEffectToPlayer(effect.casterColor, ownerColor, effect.leafEffect or {}, effect.lootName)

        elseif kind == "awardBonusSoul" then
            return FS4.BonusSouls.awardByGuid(effect.soulGuid, ownerColor, effect.soulReason)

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

            cardName = cardName:gsub(" — Escolha Item$", "")
            -- So itens que ativam (↷): personagem nao e item e passivo nao tem o que recarregar
            local function canRecharge(guid)
                if guid == "07e928" then return false end -- Bateria de Carro: so ela mesma se recarrega
                local db = FS4.CardsDB and FS4.CardsDB[guid] or nil
                if (type(PERSONAGENS) == "table" and PERSONAGENS[guid]) or (db and db.tipo == "PERSONAGEM") then return false end
                return db == nil or FS4.CardButtons.isActivatable(guid)
            end

            local tappedChoices = {}
            local searchColors = { ownerColor }
            for _, c in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
                if c ~= ownerColor then table.insert(searchColors, c) end
            end

            for _, pColor in ipairs(searchColors) do
                local boardCards = CardEngine.scanPlayerBoard(pColor)
                for _, c in ipairs(boardCards) do
                    if FS4.TableAPI.isValid(c.obj) and canRecharge(c.guid) and isTapped(c.obj, pColor) then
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
                    reason = "Motivo: Todos os itens na mesa ja estao recarregados.",
                    color = ownerColor
                })
                return true
            elseif #tappedChoices == 1 and tappedChoices[1].itemOwnerColor == ownerColor then
                return CardEngine.executeEffect(tappedChoices[1], ownerColor, cardName)
            else
                -- A janela tem 4 botoes: com mais itens, o ultimo leva a proxima pagina
                local page = tappedChoices
                if #tappedChoices > 4 then
                    local offset = tonumber(effect.offset) or 0
                    if offset >= #tappedChoices then offset = 0 end
                    page = {}
                    for i = offset + 1, math.min(offset + 3, #tappedChoices) do table.insert(page, tappedChoices[i]) end
                    table.insert(page, { label = "Ver mais itens...", kind = "rechargeChosenItem", offset = offset + 3 })
                end
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha Item", page)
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

        -- ====================================================================
        -- ACOES AVANCADAS DAS CARTAS REVISADAS (LOTE 1 - LOOTS)
        -- ====================================================================
        elseif kind == "aceOfDiamonds" then
            local mSlots = tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS
            local handCnt = FS4.TableAPI.getHandCount(ownerColor)
            local total = mSlots + handCnt
            if total > 0 then FS4.TableAPI.changeCoins(ownerColor, total) end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": +" .. tostring(total) .. "c (" .. label .. ")",
                reason = "Motivo: " .. tostring(mSlots) .. " espaco(s) de monstro + " .. tostring(handCnt) .. " loot(s) na mao = +" .. tostring(total) .. "c.",
                color = ownerColor
            })
            return true

        elseif kind == "jeraLoot" then
            local handCnt = FS4.TableAPI.getHandCount(ownerColor)
            if handCnt > 0 then
                FS4.TableAPI.drawLootToPlayer(ownerColor, handCnt)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": +" .. tostring(handCnt) .. " Loot (" .. label .. ")",
                reason = "Motivo: Jera comprou " .. tostring(handCnt) .. " carta(s) de loot (igual ao numero na mao).",
                color = ownerColor
            })
            return true

        elseif kind == "blackHeartProtect" then
            local caster = effect.casterColor or ownerColor
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                local cur = tonumber(vc.getVar("val")) or 2
                pcall(function() vc.call("setValue", cur + 1) end)
            end
            FS4.State.data.blackHeartMark = FS4.State.data.blackHeartMark or {}
            FS4.State.data.blackHeartMark[ownerColor] = caster
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": +1 prevencao em " .. label,
                reason = "Motivo: Proximo 1 dano prevenido (+1 Vida temp). Se " .. label .. " morrer neste turno, demais jogadores sofrem 2 dano!",
                color = ownerColor
            })
            return true

        elseif kind == "tempMonsterRollMod" then
            FS4.State.data.monsterRollModByColor = FS4.State.data.monsterRollModByColor or {}
            FS4.State.data.monsterRollModByColor[ownerColor] = (tonumber(FS4.State.data.monsterRollModByColor[ownerColor]) or 0) + amount
            local sinal = amount > 0 and ("+" .. tostring(amount)) or tostring(amount)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": monstros atacados tem " .. sinal .. " de dado",
                reason = "Motivo: Ate o fim do turno, a rolagem necessaria dos monstros atacados por " .. label .. " mudou em " .. sinal .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "discardHandCardGuid" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            if FS4.TableAPI.isValid(card) then
                local cName = FS4.TableAPI.getCardDisplayName(card, "Loot")
                FS4.TableAPI.discardCard(card, "LOOT", true)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = label .. " descartou " .. cName,
                    reason = "Motivo: Descarte forcado por " .. cardName .. ".",
                    color = ownerColor
                })
                return true
            end
            return false

        elseif kind == "forceDiscardLoot" then
            if CardEngine.hasBoardEffect(ownerColor, "greedProtection") then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Costela do Greed impediu descarte de " .. label .. "!",
                    reason = "Motivo: Habilidades nao podem fazer " .. label .. " descartar loot (" .. cardName .. ").",
                    color = ownerColor
                })
                return true
            end
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(ownerColor) or {}
            if #hand == 0 then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": " .. label .. " sem cartas na mao",
                    reason = "Motivo: Nenhuma carta de Loot na mao para descartar.",
                    color = ownerColor
                })
                return true
            elseif #hand == 1 then
                return CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = hand[1].guid }, ownerColor, cardName)
            else
                local opts = {}
                for i = 1, math.min(4, #hand) do
                    table.insert(opts, {
                        label = "Descartar: " .. hand[i].name,
                        kind = "discardHandCardGuid",
                        targetGuid = hand[i].guid,
                        desc = "Descarte forcado por " .. cardName
                    })
                end
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha 1 Loot p/ Descartar", opts)
            end

        elseif kind == "doubleRewardsThisTurn" then
            FS4.State.data.rewardMultiplierThisTurn = (tonumber(FS4.State.data.rewardMultiplierThisTurn) or 1) * 2
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": Recompensas DOBRADAS este turno!",
                reason = "Motivo: Multiplicador de recompensas agora e x" .. tostring(FS4.State.data.rewardMultiplierThisTurn) .. " ate o fim do turno.",
                color = ownerColor
            })
            return true

        elseif kind == "unlimitedTopDeckAttacks" then
            FS4.State.data.unlimitedTopDeckAttacksThisTurn = true
            FS4.State.data.attacksRemaining = 99
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": Ataques ilimitados ao Topo de Monstros!",
                reason = "Motivo: O jogador ativo pode atacar o baralho de monstros quantas vezes quiser ate o fim do turno.",
                color = ownerColor
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            return true

        elseif kind == "silenceOthersThisTurn" then
            FS4.State.data.silencedExceptColor = ownerColor
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": outros jogadores silenciados!",
                reason = "Motivo: Outros jogadores nao podem jogar Loots ou ativar itens ate o fim do turno (" .. label .. ").",
                color = ownerColor
            })
            return true

        elseif kind == "makeItemsEternalThisTurn" then
            FS4.State.data.eternalItemsThisTurn = FS4.State.data.eternalItemsThisTurn or {}
            FS4.State.data.eternalItemsThisTurn[ownerColor] = true
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": itens de " .. label .. " sao ETERNOS este turno!",
                reason = "Motivo: Nenhum item de " .. label .. " pode ser destruido ate o fim do turno.",
                color = ownerColor
            })
            return true

        elseif kind == "holyCardProtect" then
            FS4.State.data.holyCardPreventDeath = FS4.State.data.holyCardPreventDeath or {}
            FS4.State.data.holyCardPreventDeath[ownerColor] = true
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": proxima morte de " .. label .. " sera evitada!",
                reason = "Motivo: Se " .. label .. " morrer neste turno, a morte sera prevenida (e se for o turno dele, encerra o turno).",
                color = ownerColor
            })
            return true

        elseif kind == "freeFirstShopBuyThisTurn" then
            FS4.State.data.freeShopBuyThisTurn = FS4.State.data.freeShopBuyThisTurn or {}
            FS4.State.data.freeShopBuyThisTurn[ownerColor] = true
            FS4.Notifier.notify({
                category = "LOJA",
                title = cardName .. ": 1a compra na Loja custa 0c!",
                reason = "Motivo: A proxima compra na Loja de " .. label .. " neste turno sera gratuita.",
                color = ownerColor
            })
            return true

        elseif kind == "damageAllMonsters" then
            local hit = 0
            for i = 1, 5 do
                local k, info, mName = FS4.Combat.classifyMonsterSlot(i)
                if k == "MONSTRO" and info and i ~= effect.excludeSlotId then
                    local slot = FS4.Config.MONSTER_SLOTS[i]
                    local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
                    if FS4.TableAPI.isValid(counter) then
                        local ok, res = pcall(function()
                            return counter.call("FS4_causarDanoMonstro", { dano = amount, atacante = ownerColor })
                        end)
                        if ok and type(res) == "table" and res.ok then
                            hit = hit + 1
                            if res.morreu and FS4.Combat and FS4.Combat.handleMonsterDefeated then
                                FS4.Combat.handleMonsterDefeated({ slotId = i, attackerColor = ownerColor, monsterName = mName }, res.guid, res.stats)
                            end
                        end
                    end
                end
            end
            if hit == 0 and effect.excludeSlotId then return true end
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": -" .. tostring(amount) .. " HP em " .. tostring(hit) .. " monstro(s)!",
                reason = "Motivo: Dano em area aplicado a todos os monstros ativos na mesa.",
                color = ownerColor
            })
            if FS4.HUD and FS4.HUD.refreshCombat then FS4.HUD.refreshCombat() end
            return true

        elseif kind == "discardHandAndDraw" then
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(ownerColor) or {}
            for _, h in ipairs(hand) do
                local obj = getObjectFromGUID(h.guid)
                if FS4.TableAPI.isValid(obj) then
                    FS4.TableAPI.discardCard(obj, "LOOT", true)
                end
            end
            Wait.time(function()
                FS4.TableAPI.drawLootToPlayer(ownerColor, amount)
            end, 0.35)
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": descartou " .. tostring(#hand) .. " e comprou +" .. tostring(amount) .. " Loot",
                reason = "Motivo: " .. label .. " descartou toda a mao e comprou " .. tostring(amount) .. " cartas de Loot.",
                color = ownerColor
            })
            return true

        elseif kind == "rerollItemGuid" then
            local targetGuid = effect.targetGuid
            local itemOwner = effect.itemOwnerColor or ownerColor
            local card = targetGuid and getObjectFromGUID(targetGuid) or nil
            local cName = FS4.TableAPI.isValid(card) and FS4.TableAPI.getCardDisplayName(card, "Item") or "Item"
            if CardEngine.tryInterceptDestroy(targetGuid, itemOwner, cName) then
                return true
            end
            if FS4.TableAPI.isValid(card) then
                FS4.TableAPI.discardCard(card, "TREASURE", false)
            end
            Wait.time(function()
                FS4.Shop.gainTopDeck(itemOwner, "Motivo: Reroll de item por " .. cardName .. " (substituiu " .. cName .. ").")
            end, 0.45)
            FS4.Notifier.notify({
                category = "LOJA",
                title = cardName .. ": rerolou " .. cName .. " (" .. FS4.Config.getColorName(itemOwner) .. ")",
                reason = "Motivo: " .. cName .. " foi destruido e substituido pelo topo do baralho de Tesouros.",
                color = itemOwner
            })
            return true

        elseif kind == "rerollItem" then
            local items = collectAllDestroyableItems(ownerColor)
            if #items == 0 then
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = cardName .. ": nenhum item nao-eterno na mesa",
                    reason = "Motivo: Nao ha itens destruiveis disponiveis para rerolar.",
                    color = ownerColor
                })
                return true
            end
            local opts = {}
            for i = 1, math.min(4, #items) do
                local it = items[i]
                table.insert(opts, {
                    label = it.name .. " (" .. FS4.Config.getColorName(it.ownerColor) .. ")",
                    kind = "rerollItemGuid",
                    targetGuid = it.guid,
                    itemOwnerColor = it.ownerColor
                })
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha Item p/ Rerolar", opts)

        elseif kind == "gainShopSlotId" then
            local sId = tonumber(effect.slotId) or 1
            return FS4.Shop.gainSlot(sId, ownerColor)

        elseif kind == "destroyItemThenShopGuid" then
            local targetGuid = effect.targetGuid
            local itemOwner = effect.itemOwnerColor or ownerColor
            local card = targetGuid and getObjectFromGUID(targetGuid) or nil
            local cName = FS4.TableAPI.isValid(card) and FS4.TableAPI.getCardDisplayName(card, "Item") or "Item"
            if not CardEngine.tryInterceptDestroy(targetGuid, itemOwner, cName) then
                if FS4.TableAPI.isValid(card) then
                    FS4.TableAPI.discardCard(card, "TREASURE", false)
                end
                CardEngine.onCardDestroyed(targetGuid, itemOwner, cName)
            end
            FS4.Notifier.notify({
                category = "LOJA",
                title = cardName .. ": destruiu " .. cName .. " — escolha item da Loja!",
                reason = "Motivo: " .. FS4.Config.getPlayerLabel(itemOwner) .. " ganha 1 item gratis da Loja por " .. cardName .. ".",
                color = itemOwner
            })
            local shopOpts = {}
            local maxSlots = math.min(4, math.max(1, FS4.State.data.shopSlotsCount or 2))
            for i = 1, maxSlots do
                local sc = FS4.Shop.getCardInSlot(i)
                if FS4.TableAPI.isValid(sc) then
                    table.insert(shopOpts, {
                        label = "Loja " .. tostring(i) .. ": " .. FS4.TableAPI.getCardDisplayName(sc, "Tesouro"),
                        kind = "gainShopSlotId",
                        slotId = i
                    })
                end
            end
            if #shopOpts == 1 then
                return FS4.Shop.gainSlot(shopOpts[1].slotId, itemOwner)
            elseif #shopOpts > 1 then
                return CardEngine.openChoiceModal(itemOwner, cardName .. " — Roubar Item da Loja", shopOpts)
            else
                FS4.Shop.gainTopDeck(itemOwner, "Motivo: Loja vazia — ganhou topo de Tesouros por " .. cardName .. ".")
                return true
            end

        elseif kind == "destroyItemAndGainShop" then
            local items = collectAllDestroyableItems(ownerColor)
            if #items == 0 then
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = cardName .. ": nenhum item destruivel na mesa",
                    reason = "Motivo: Nao ha itens nao-eternos para destruir.",
                    color = ownerColor
                })
                return true
            end
            local opts = {}
            for i = 1, math.min(4, #items) do
                local it = items[i]
                table.insert(opts, {
                    label = it.name .. " (" .. FS4.Config.getColorName(it.ownerColor) .. ")",
                    kind = "destroyItemThenShopGuid",
                    targetGuid = it.guid,
                    itemOwnerColor = it.ownerColor
                })
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Destruir Item", opts)

        elseif kind == "copyItemGuid" then
            local targetGuid = effect.targetGuid
            local db = targetGuid and FS4.CardsDB and FS4.CardsDB[targetGuid] or nil
            local copiedName = effect.copiedName or (db and db.nome) or "Item"
            local ran = false
            if db and type(db.efeitos) == "table" then
                for _, ef in ipairs(db.efeitos) do
                    if ef.trigger == "onActivate" then
                        CardEngine.runEffectDef(ef, ownerColor, cardName .. " -> " .. copiedName)
                        ran = true
                    end
                end
            end
            if not ran then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cardName .. " copiou " .. copiedName .. "!",
                    reason = "Motivo: " .. label .. " copiou a habilidade de ativar de " .. copiedName .. " — aplique o efeito do item.",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "copyActivatedItem" then
            local opts = {}
            local order = { ownerColor }
            for _, c in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
                if c ~= ownerColor then table.insert(order, c) end
            end
            for _, pColor in ipairs(order) do
                local board = CardEngine.scanPlayerBoard(pColor)
                for _, c in ipairs(board) do
                    if c.slot >= 2 and #opts < 4 then
                        table.insert(opts, {
                            label = c.name .. " (" .. FS4.Config.getColorName(pColor) .. ")",
                            kind = "copyItemGuid",
                            targetGuid = c.guid,
                            copiedName = c.name
                        })
                    end
                end
            end
            if #opts == 0 then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": nenhum item na mesa para copiar",
                    reason = "Motivo: Nao ha itens ativos na mesa no momento.",
                    color = ownerColor
                })
                return true
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Copiar Item", opts)

        elseif kind == "peekSpecificDeck" then
            local dk = effect.deckKey or "LOOT"
            local deck = FS4.TableAPI.getDeckObject(dk)
            if not FS4.TableAPI.isValid(deck) then
                FS4.Notifier.warnPlayer(ownerColor, "Baralho vazio", "Nao foi possivel localizar o baralho " .. tostring(dk) .. ".")
                return false
            end
            local names = {}
            if deck.tag == "Deck" then
                local objs = deck.getObjects() or {}
                for i = 1, math.min(4, #objs) do
                    local o = objs[i]
                    local db = o.guid and FS4.CardsDB and FS4.CardsDB[o.guid] or nil
                    local n = (db and db.nome and db.nome ~= "") and db.nome or (o.name ~= "" and o.name or ("Carta #" .. tostring(o.guid)))
                    table.insert(names, tostring(i) .. ") " .. n)
                end
            else
                table.insert(names, "1) " .. FS4.TableAPI.getCardDisplayName(deck, "Carta"))
            end
            pcall(function()
                printToColor("[Ansuz — Topo de " .. tostring(dk) .. "]: " .. table.concat(names, " | ") ..
                             " (Use clique direito -> Search no deck para reordenar as 4 do topo.)", ownerColor, { 0.45, 0.85, 1.0 })
            end)
            FS4.Notifier.notify({
                category = "LOOT",
                title = label .. " olhou as 4 do topo de " .. tostring(dk),
                reason = "Motivo: Ansuz revelou privadamente no chat de " .. label .. " as 4 cartas do topo.",
                color = ownerColor
            })
            return true

        elseif kind == "peekDeck4" then
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha o Baralho (Topo 4)", {
                { label = "Baralho de Loots", kind = "peekSpecificDeck", deckKey = "LOOT" },
                { label = "Baralho de Tesouros", kind = "peekSpecificDeck", deckKey = "TREASURE" },
                { label = "Baralho de Monstros", kind = "peekSpecificDeck", deckKey = "MONSTER" },
                { label = "Baralho de Salas", kind = "peekSpecificDeck", deckKey = "ROOM" }
            })

        elseif kind == "stealCardGuid" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            local victim = effect.victimColor
            if FS4.TableAPI.isValid(card) then
                local cName = FS4.TableAPI.getCardDisplayName(card, "Loot")
                pcall(function() card.deal(1, ownerColor) end)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = label .. " roubou 1 Loot de " .. FS4.Config.getPlayerLabel(victim),
                    reason = "Motivo: Joker roubou " .. cName .. " da mao de " .. FS4.Config.getPlayerLabel(victim) .. ".",
                    color = ownerColor
                })
                return true
            end
            return false

        elseif kind == "stealHandLoot" then
            local caster = effect.casterColor or ownerColor
            local victim = ownerColor
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(victim) or {}
            if #hand == 0 then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": " .. FS4.Config.getPlayerLabel(victim) .. " sem cartas na mao",
                    reason = "Motivo: Mao do jogador escolhido esta vazia.",
                    color = caster
                })
                return true
            end
            local allNames = {}
            local opts = {}
            for i, h in ipairs(hand) do
                table.insert(allNames, tostring(i) .. ") " .. h.name)
                if i <= 4 then
                    table.insert(opts, {
                        label = "Roubar: " .. h.name,
                        kind = "stealCardGuid",
                        targetGuid = h.guid,
                        victimColor = victim
                    })
                end
            end
            pcall(function()
                printToColor("[Joker — Mao de " .. FS4.Config.getPlayerLabel(victim) .. "]: " .. table.concat(allNames, " | "), caster, { 0.95, 0.78, 0.3 })
            end)
            return CardEngine.openChoiceModal(caster, cardName .. " — Roubar de " .. FS4.Config.getColorName(victim), opts)

        elseif kind == "reviveDiscardMonsters" then
            local discard = FS4.TableAPI.getDiscardObject("MONSTER")
            if not FS4.TableAPI.isValid(discard) then
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = cardName .. ": descarte de monstros vazio",
                    reason = "Motivo: Nao ha monstros na pilha de descarte para trazer de volta.",
                    color = ownerColor
                })
                return true
            end
            local combatSlot = (FS4.Combat and FS4.Combat.isActive()) and FS4.Combat.getCurrent().slotId or nil
            local validSlots = {}
            local maxM = math.min(5, math.max(2, FS4.State.data.monsterSlotsCount or 2))
            for i = 1, maxM do
                if i ~= combatSlot then table.insert(validSlots, i) end
            end
            if #validSlots == 0 then validSlots = { 1 } end

            local placed = 0
            if discard.tag == "Deck" then
                local objs = discard.getObjects() or {}
                local toTake = {}
                for _, o in ipairs(objs) do
                    local db = o.guid and FS4.CardsDB and FS4.CardsDB[o.guid] or nil
                    local isNonEvent = (not db) or (db.tipo ~= "EVENTO_MONSTRO" and db.tipo ~= "MALDICAO")
                    if isNonEvent then
                        table.insert(toTake, o.guid)
                        if #toTake >= 3 then break end
                    end
                end
                for idx, g in ipairs(toTake) do
                    local sId = validSlots[((idx - 1) % #validSlots) + 1]
                    local slot = FS4.Config.MONSTER_SLOTS[sId]
                    if slot then
                        pcall(function()
                            discard.takeObject({
                                guid = g,
                                position = { slot.pos.x, slot.pos.y + 1.0 + idx * 0.25, slot.pos.z },
                                rotation = { 0, 180, 0 },
                                smooth = true
                            })
                        end)
                        placed = placed + 1
                    end
                end
            else
                local g = discard.getGUID()
                local db = g and FS4.CardsDB and FS4.CardsDB[g] or nil
                if (not db) or (db.tipo ~= "EVENTO_MONSTRO" and db.tipo ~= "MALDICAO") then
                    local slot = FS4.Config.MONSTER_SLOTS[validSlots[1]]
                    if slot then
                        discard.setPositionSmooth({ slot.pos.x, slot.pos.y + 1.0, slot.pos.z }, false, false)
                        discard.setRotationSmooth({ 0, 180, 0 }, false, false)
                        placed = 1
                    end
                end
            end
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": " .. tostring(placed) .. " monstro(s) retornaram do descarte!",
                reason = "Motivo: Monstros (nao-eventos) movidos do descarte para espacos que nao estao sendo atacados.",
                color = ownerColor
            })
            Wait.time(function()
                if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                    FS4.BoardButtons.refreshMonsterAttackButtons()
                end
            end, 0.8)
            return true

        elseif kind == "discardSlotCard" then
            if effect.slotKind == "ROOM" then
                if FS4.Rooms and FS4.Rooms.swapRoom then
                    FS4.Rooms.swapRoom(ownerColor, "Motivo: " .. cardName .. " descartou a Sala ativa.")
                    return true
                end
            elseif effect.slotKind == "MONSTER" and effect.slotId then
                local slot = FS4.Config.MONSTER_SLOTS[effect.slotId]
                local card = slot and FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS) or nil
                if FS4.TableAPI.isValid(card) then
                    local mName = FS4.TableAPI.getCardDisplayName(card, "Monstro")
                    FS4.TableAPI.discardCard(card, "MONSTER", false)
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = cardName .. ": descartou " .. mName,
                        reason = "Motivo: " .. label .. " descartou carta do Slot " .. tostring(effect.slotId) .. " via " .. cardName .. ".",
                        color = ownerColor
                    })
                    Wait.time(function()
                        FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, function()
                            Wait.time(function()
                                if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                                    FS4.BoardButtons.refreshMonsterAttackButtons()
                                end
                            end, 0.5)
                        end)
                    end, 0.65)
                    return true
                end
            end
            return true

        -- ====================================================================
        -- ACOES AVANCADAS — LOTE 2 (TAROT, RUNAS, PILULAS E TRINKETS)
        -- ====================================================================
        elseif kind == "sendDeckTopToBottom" then
            local dk = effect.deckKey or "LOOT"
            local deck = FS4.TableAPI.getDeckObject(dk)
            if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then
                local dp = deck.getPosition()
                deck.takeObject({
                    position = { dp.x, dp.y + 1.8, dp.z },
                    smooth = false,
                    callback_function = function(c)
                        FS4.TableAPI.putInDeck(c, dk, true)
                    end
                })
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": topo de " .. tostring(dk) .. " foi pro fundo",
                    reason = "Motivo: " .. label .. " enviou a carta do topo de " .. tostring(dk) .. " para o fundo do baralho.",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "peekLootKeep1Bottom4" then
            local deck = FS4.TableAPI.getDeckObject("LOOT")
            if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then
                local objs = deck.getObjects() or {}
                local names = {}
                for i = 1, math.min(5, #objs) do
                    local o = objs[i]
                    local db = o.guid and FS4.CardsDB and FS4.CardsDB[o.guid] or nil
                    local n = (db and db.nome and db.nome ~= "") and db.nome or (o.name ~= "" and o.name or ("#" .. tostring(o.guid)))
                    table.insert(names, tostring(i) .. ") " .. n)
                end
                pcall(function()
                    printToColor("[XVIII. A Lua — 5 do topo de LOOT]: " .. table.concat(names, " | ") ..
                                 " (Use clique direito -> Search no deck de Loot para deixar 1 no topo e 4 no fundo.)", ownerColor, { 0.45, 0.85, 1.0 })
                end)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = label .. " olhou as 5 do topo de Loot (A Lua)",
                reason = "Motivo: XVIII. A Lua revelou privadamente no chat de " .. label .. " as 5 cartas do topo.",
                color = ownerColor
            })
            return true

        elseif kind == "hangedMan" then
            local decks = { "LOOT", "TREASURE", "MONSTER", "ROOM" }
            local summary = {}
            local opts = {}
            for _, dk in ipairs(decks) do
                local deck = FS4.TableAPI.getDeckObject(dk)
                if FS4.TableAPI.isValid(deck) then
                    local topName = "Vazio"
                    if deck.tag == "Deck" then
                        local objs = deck.getObjects() or {}
                        if objs[1] then
                            local db = objs[1].guid and FS4.CardsDB and FS4.CardsDB[objs[1].guid] or nil
                            topName = (db and db.nome and db.nome ~= "") and db.nome or (objs[1].name ~= "" and objs[1].name or ("#" .. tostring(objs[1].guid)))
                        end
                    else
                        topName = FS4.TableAPI.getCardDisplayName(deck, "Carta")
                    end
                    table.insert(summary, dk .. ": " .. topName)
                    table.insert(opts, { label = "Fundo: " .. dk .. " (" .. topName .. ")", kind = "sendDeckTopToBottom", deckKey = dk })
                end
            end
            pcall(function()
                printToColor("[XII. O Enforcado — Topo dos Decks]: " .. table.concat(summary, " | "), ownerColor, { 0.45, 0.85, 1.0 })
            end)
            FS4.TableAPI.drawLootToPlayer(ownerColor, 2)
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": olhou topos e ganhou +2 Loot",
                reason = "Motivo: Topos dos 4 baralhos enviados no chat privado de " .. label .. " + 2 Loots comprados.",
                color = ownerColor
            })
            if #opts > 0 then
                CardEngine.openChoiceModal(ownerColor, cardName .. " — Enviar Topo pro Fundo?", opts)
            end
            return true

        elseif kind == "peekSpecificDeck5" then
            local dk = effect.deckKey or "MONSTER"
            local deck = FS4.TableAPI.getDeckObject(dk)
            if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then
                local objs = deck.getObjects() or {}
                local names = {}
                for i = 1, math.min(5, #objs) do
                    local o = objs[i]
                    local db = o.guid and FS4.CardsDB and FS4.CardsDB[o.guid] or nil
                    local n = (db and db.nome and db.nome ~= "") and db.nome or (o.name ~= "" and o.name or ("#" .. tostring(o.guid)))
                    table.insert(names, tostring(i) .. ") " .. n)
                end
                pcall(function()
                    printToColor("[Hagalaz — 5 do topo de " .. tostring(dk) .. "]: " .. table.concat(names, " | ") ..
                                 " (Use Search no deck se desejar reordenar.)", ownerColor, { 0.45, 0.85, 1.0 })
                end)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = label .. " olhou 5 do topo de " .. tostring(dk) .. " (Hagalaz)",
                reason = "Motivo: Agora escolha 1 Sala ou Monstro fora de combate para descartar.",
                color = ownerColor
            })
            return CardEngine.executeEffect({ kind = "discardMonsterOrRoom" }, ownerColor, cardName)

        elseif kind == "peekMonsterOrRoom5" then
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Olhar 5 do Topo", {
                { label = "Baralho de Monstros (5)", kind = "peekSpecificDeck5", deckKey = "MONSTER" },
                { label = "Baralho de Salas (5)", kind = "peekSpecificDeck5", deckKey = "ROOM" }
            })

        elseif kind == "setGoldTrinketTarget" then
            FS4.State.data.goldTrinketLinkedGuid = FS4.State.data.goldTrinketLinkedGuid or {}
            FS4.State.data.goldTrinketLinkedGuid[ownerColor] = effect.targetGuid
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": ponto dourado em " .. tostring(effect.copiedName or "Item"),
                reason = "Motivo: Acessorio de Ouro agora espelha as habilidades de " .. tostring(effect.copiedName or "Item") .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "goldTrinketMark" then
            local items = FS4.Combat and FS4.Combat.getDestroyableItems(ownerColor) or {}
            local opts = {}
            for i = 1, math.min(4, #items) do
                table.insert(opts, {
                    label = "Ponto dourado: " .. items[i].name,
                    kind = "setGoldTrinketTarget",
                    targetGuid = items[i].guid,
                    copiedName = items[i].name
                })
            end
            if #opts == 0 then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": sem outro item nao-eterno na mesa",
                    reason = "Motivo: Nenhum item nao-eterno controlado por " .. label .. " para receber ponto dourado.",
                    color = ownerColor
                })
                return true
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Ponto Dourado", opts)

        elseif kind == "theTickFirstKill" then
            if FS4.State.data.activeColor ~= ownerColor then return false end
            if FS4.State.data.tickUsedThisTurn then return false end
            FS4.State.data.tickUsedThisTurn = true
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                local cur = tonumber(vc.getVar("val")) or 2
                -- Curar nao passa da vida maxima (2 + vida ganha neste turno)
                local maxLife = 2 + FS4.TreasuresExtra.getLifeBonus(ownerColor) + ((FS4.State.data.tempLifeByColor or {})[ownerColor] or 0)
                if cur < maxLife then pcall(function() vc.call("setValue", cur + 1) end) end
            end
            FS4.State.data.attacksMax = (FS4.State.data.attacksMax or 1) + 1
            FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + 1
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": cura 1 e +1 Ataque extra (" .. label .. ")!",
                reason = "Motivo: Carrapato disparou na 1a morte de monstro do turno.",
                color = ownerColor
            })
            return true

        elseif kind == "placeTopMonsterNonCombat" then
            local combatSlot = (FS4.Combat and FS4.Combat.isActive()) and FS4.Combat.getCurrent().slotId or nil
            local targetSlot = nil
            local maxM = math.min(5, math.max(2, FS4.State.data.monsterSlotsCount or 2))
            for i = 1, maxM do
                if i ~= combatSlot then
                    local s = FS4.Config.MONSTER_SLOTS[i]
                    if s then targetSlot = s break end
                end
            end
            if targetSlot then
                FS4.TableAPI.drawTopToPosition("MONSTER", targetSlot.pos, { 0, 180, 0 }, function(card)
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = cardName .. ": novo monstro no Slot " .. tostring(targetSlot.id),
                        reason = "Motivo: Topo do baralho de monstros colocado em espaco fora de combate (" ..
                                 FS4.TableAPI.getCardDisplayName(card, "Monstro") .. ").",
                        color = ownerColor
                    })
                    Wait.time(function()
                        if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                            FS4.BoardButtons.refreshMonsterAttackButtons()
                        end
                    end, 0.5)
                end)
            end
            return true

        elseif kind == "putHandCardTopLoot" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            local deck = FS4.TableAPI.getDeckObject("LOOT")
            if FS4.TableAPI.isValid(card) and FS4.TableAPI.isValid(deck) then
                local dp = deck.getPosition()
                local cName = FS4.TableAPI.getCardDisplayName(card, "Loot")
                card.setVelocity({ 0, 0, 0 })
                card.setPosition({ dp.x, dp.y + 1.5, dp.z })
                card.setRotation(deck.getRotation())
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = label .. " devolveu 1 carta ao topo de Loot",
                    reason = "Motivo: " .. cName .. " colocada no topo do baralho de Loot por " .. cardName .. ".",
                    color = ownerColor
                })
                local rem = (tonumber(effect.remainingPutBack) or 1) - 1
                if rem > 0 then
                    Wait.time(function()
                        CardEngine.executeEffect({ kind = "promptPutHandTopLoot", amount = rem }, ownerColor, cardName)
                    end, 0.4)
                end
            end
            return true

        elseif kind == "promptPutHandTopLoot" then
            local rem = tonumber(effect.amount) or 1
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(ownerColor) or {}
            if #hand == 0 then return true end
            local opts = {}
            for i = 1, math.min(4, #hand) do
                table.insert(opts, {
                    label = "Topo Loot: " .. hand[i].name,
                    kind = "putHandCardTopLoot",
                    targetGuid = hand[i].guid,
                    remainingPutBack = rem
                })
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Devolver ao Topo (" .. tostring(rem) .. ")", opts)

        elseif kind == "lootAndPutTop" then
            local putBack = tonumber(effect.amount) or 1
            FS4.TableAPI.drawLootToPlayer(ownerColor, 3, function()
                Wait.time(function()
                    CardEngine.executeEffect({ kind = "promptPutHandTopLoot", amount = putBack }, ownerColor, cardName)
                end, 0.4)
            end)
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": +3 Loot (devolva " .. tostring(putBack) .. " ao topo)",
                reason = "Motivo: " .. label .. " comprou 3 Loots e escolhera " .. tostring(putBack) .. " carta(s) para o topo do deck.",
                color = ownerColor
            })
            return true

        elseif kind == "temperanceChoice" then
            local dmg = (amount == 2) and 2 or 1
            local coins = (amount == 2) and 8 or 4
            CardEngine.dealNonCombatDamageToPlayer(ownerColor, dmg, cardName)
            FS4.TableAPI.changeCoins(ownerColor, coins)
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": -" .. tostring(dmg) .. " Vida e +" .. tostring(coins) .. "c (" .. label .. ")",
                reason = "Motivo: XIV. Equilibrio aplicado em " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "killPlayer" then
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                pcall(function() vc.call("setValue", 0) end)
            end
            FS4.Notifier.notify({
                category = "MORTE",
                title = cardName .. " MATOU " .. label .. "!",
                reason = "Motivo: XIII. Morte eliminou " .. label .. " diretamente.",
                color = ownerColor
            })
            if type(processarMorteIsaac) == "function" then
                processarMorteIsaac({ cor = ownerColor })
            end
            return true

        elseif kind == "destroySoulOfPlayer" then
            local targetColor = effect.targetColor or ownerColor
            local destroyed = false
            if type(PONTOS) == "table" and PONTOS[targetColor] then
                for idx = 17, 20 do
                    local pt = PONTOS[targetColor][idx]
                    if pt then
                        local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                        if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                            local sName = FS4.TableAPI.getCardDisplayName(obj, "Alma")
                            FS4.TableAPI.discardCard(obj, "MONSTER", false)
                            destroyed = true
                            FS4.Notifier.notify({
                                category = "MORTE",
                                title = cardName .. ": destruiu Alma (" .. sName .. ") de " .. FS4.Config.getPlayerLabel(targetColor) .. "!",
                                reason = "Motivo: XX. Julgamento enviou 1 Alma de " .. FS4.Config.getPlayerLabel(targetColor) .. " ao descarte.",
                                color = targetColor
                            })
                            break
                        end
                    end
                end
            end
            if not destroyed then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": " .. FS4.Config.getPlayerLabel(targetColor) .. " nao tinha Almas",
                    reason = "Motivo: Nenhuma carta encontrada nos slots de Almas.",
                    color = targetColor
                })
            end
            Wait.time(function()
                if FS4.HUD and FS4.HUD.refreshScore then FS4.HUD.refreshScore() end
            end, 0.5)
            return true

        elseif kind == "judgementDestroySoul" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local minS, maxS = 99, -1
            local counts = {}
            for _, c in ipairs(players) do
                local s = FS4.TableAPI.countPlayerSouls(c)
                counts[c] = s
                if s < minS then minS = s end
                if s > maxS then maxS = s end
            end
            local opts = {}
            for _, c in ipairs(players) do
                if (counts[c] == maxS or counts[c] == minS) and #opts < 4 then
                    local tag = (counts[c] == maxS and counts[c] == minS) and "Empate" or (counts[c] == maxS and "Mais Almas" or "Menos Almas")
                    table.insert(opts, {
                        label = FS4.Config.getColorName(c) .. " (" .. tostring(counts[c]) .. " - " .. tag .. ")",
                        kind = "destroySoulOfPlayer",
                        targetColor = c
                    })
                end
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Destruir 1 Alma", opts)

        elseif kind == "justiceMatch" then
            local caster = effect.casterColor or FS4.State.data.activeColor or ownerColor
            local target = ownerColor
            local cCoins, tCoins = FS4.TableAPI.getCoins(caster), FS4.TableAPI.getCoins(target)
            local cHand, tHand = FS4.TableAPI.getHandCount(caster), FS4.TableAPI.getHandCount(target)
            local dCoins = math.max(0, tCoins - cCoins)
            local dHand = math.max(0, tHand - cHand)
            if dCoins > 0 then FS4.TableAPI.changeCoins(caster, dCoins) end
            if dHand > 0 then FS4.TableAPI.drawLootToPlayer(caster, dHand) end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": +" .. tostring(dCoins) .. "c e +" .. tostring(dHand) .. " Loot (" .. FS4.Config.getPlayerLabel(caster) .. ")",
                reason = "Motivo: VIII. Justica igualou moedas e loots de " .. FS4.Config.getPlayerLabel(caster) .. " aos de " .. label .. ".",
                color = caster
            })
            return true

        elseif kind == "emergencyContact" then
            if not (FS4.Combat and FS4.Combat.isActive()) then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": nenhum combate ativo",
                    reason = "Motivo: Nao ha ataque em andamento para cancelar.",
                    color = ownerColor
                })
                return true
            end
            local c = FS4.Combat.getCurrent()
            local slot = FS4.Config.MONSTER_SLOTS[c.slotId]
            local mName = c.monsterName or "Monstro"
            FS4.Combat.endCombat("Cancelado por Contato de Emergencia", true)
            if FS4.Stack and FS4.Stack.fizzleCombatRolls then
                FS4.Stack.fizzleCombatRolls("Contato de Emergencia cancelou o ataque")
            end
            if slot then
                local card = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
                local mDeck = FS4.TableAPI.getDeckObject("MONSTER")
                if FS4.TableAPI.isValid(card) and FS4.TableAPI.isValid(mDeck) then
                    local dp = mDeck.getPosition()
                    mDeck.setPosition({ dp.x, dp.y + 0.6, dp.z })
                    card.setPosition({ dp.x, dp.y - 0.15, dp.z })
                    card.setRotation(mDeck.getRotation())
                end
                Wait.time(function()
                    FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, function()
                        Wait.time(function()
                            if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                                FS4.BoardButtons.refreshMonsterAttackButtons()
                            end
                        end, 0.5)
                    end)
                end, 0.65)
            end
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": ataque cancelado e " .. mName .. " foi pro fundo!",
                reason = "Motivo: Combate encerrado, monstro enviado ao fundo do deck de monstros e slot reposto.",
                color = ownerColor
            })
            return true

        elseif kind == "strengthBuff" then
            FS4.State.data.tempAttackBonusByColor = FS4.State.data.tempAttackBonusByColor or {}
            FS4.State.data.tempAttackBonusByColor[ownerColor] = (tonumber(FS4.State.data.tempAttackBonusByColor[ownerColor]) or 0) + 1
            FS4.State.data.attacksMax = (FS4.State.data.attacksMax or 1) + 1
            FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + 1
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +1 ATK e +1 Ataque para " .. label .. "!",
                reason = "Motivo: XI. Forca concedeu +1 ATK ate o fim do turno e +1 ataque extra.",
                color = ownerColor
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            return true

        elseif kind == "chariotBuff" then
            FS4.State.data.tempAttackBonusByColor = FS4.State.data.tempAttackBonusByColor or {}
            FS4.State.data.tempAttackBonusByColor[ownerColor] = (tonumber(FS4.State.data.tempAttackBonusByColor[ownerColor]) or 0) + 1
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                local cur = tonumber(vc.getVar("val")) or 2
                pcall(function() vc.call("setValue", cur + 1) end)
                trackTempLife(ownerColor, 1)
            end
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +1 ATK e +1 Vida para " .. label .. "!",
                reason = "Motivo: VII. A Carruagem concedeu +1 ATK e +1 Vida ate o fim do turno.",
                color = ownerColor
            })
            return true

        elseif kind == "theWorldReveal" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local lines = {}
            for _, c in ipairs(players) do
                if c ~= ownerColor then
                    local hand = FS4.Combat and FS4.Combat.getHandLootCards(c) or {}
                    local names = {}
                    for _, h in ipairs(hand) do table.insert(names, h.name) end
                    table.insert(lines, FS4.Config.getColorName(c) .. ": " .. (#names > 0 and table.concat(names, ", ") or "(vazia)"))
                end
            end
            pcall(function()
                printToColor("[XXI. O Mundo — Maos dos Jogadores]: " .. table.concat(lines, " | "), ownerColor, { 0.95, 0.78, 0.3 })
            end)
            FS4.TableAPI.drawLootToPlayer(ownerColor, 2)
            FS4.Notifier.notify({
                category = "LOOT",
                title = label .. " revelou todas as maos e ganhou +2 Loot!",
                reason = "Motivo: XXI. O Mundo listou as maos privadamente no chat de " .. label .. " + 2 Loots.",
                color = ownerColor
            })
            return true

        elseif kind == "theSunExtraTurn" then
            FS4.State.data.extraTurnForColor = ownerColor
            FS4.TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card)
                FS4.TableAPI.putInDeck(card, "LOOT", true)
            end)
            FS4.Notifier.notify({
                category = "TURNO",
                title = cardName .. ": " .. label .. " ganhou um TURNO EXTRA!",
                reason = "Motivo: XIX. O Sol colocada no fundo do deck de Loot e turno extra agendado.",
                color = ownerColor
            })
            return true

        elseif kind == "mirrorPayTo1" then
            local vc = FS4.TableAPI.getPlayerCounter(ownerColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                pcall(function() vc.call("setValue", 1) end)
            end
            FS4.State.data.mirrorBonusActive = true
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "O Espelho: " .. label .. " pagou vida ate 1 HP!",
                reason = "Motivo: Cada vez que um monstro morrer neste turno, " .. label .. " ganhara +1 Tesouro!",
                color = ownerColor
            })
            return true

        elseif kind == "extraMandatoryAttack" then
            FS4.State.data.attacksMax = (FS4.State.data.attacksMax or 1) + amount
            FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + amount
            FS4.State.data.mandatoryAttacksRemaining = (FS4.State.data.mandatoryAttacksRemaining or 0) + amount
            FS4.State.data.mandatoryAttackReason = tostring(effect.desc or cardName)
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": +" .. tostring(amount) .. " ataque OBRIGATORIO!",
                reason = "Motivo: " .. tostring(effect.desc or cardName) .. " — voce deve atacar antes de encerrar o turno.",
                color = ownerColor
            })
            if FS4.HUD and FS4.HUD.refreshTopBar then FS4.HUD.refreshTopBar() end
            return true

        elseif kind == "setRedCandleNum" then
            FS4.State.data.redCandleNum = tonumber(effect.amount) or 1
            FS4.Notifier.notify({ category = "TRIGGER", title = "Vela Vermelha: numero " .. tostring(FS4.State.data.redCandleNum) .. " marcado!", reason = "Motivo: Cada vez que esse numero for rolado neste turno, cause 1 dano.", color = ownerColor })
            return true

        elseif kind == "setCrystalBallNum" then
            FS4.State.data.crystalBallNum = tonumber(effect.amount) or 1
            FS4.State.data.crystalBallOwner = ownerColor
            FS4.Notifier.notify({ category = "TRIGGER", title = "Bola de Cristal: apostou no " .. tostring(FS4.State.data.crystalBallNum) .. "!", reason = "Motivo: Se o proximo dado for " .. tostring(FS4.State.data.crystalBallNum) .. ", ganha +3 Loots!", color = ownerColor })
            return true

        elseif kind == "setDoubleLootColor" then
            FS4.State.data.doubleLootColor = targetColor or ownerColor
            FS4.Notifier.notify({ category = "LOOT", title = "Dois de Paus: saques dobrados para " .. FS4.Config.getColorName(FS4.State.data.doubleLootColor) .. "!", reason = "Motivo: Ate o fim do turno, saques de Loot sao dobrados.", color = ownerColor })
            return true

        elseif kind == "flushShop" then
            local maxS = math.min(5, math.max(2, FS4.State.data.shopSlotsCount or 2))
            for i = 1, maxS do
                local sc = FS4.Shop and FS4.Shop.getCardInSlot(i) or nil
                if FS4.TableAPI.isValid(sc) then FS4.TableAPI.discardCard(sc, "TREASURE", false) end
            end
            Wait.time(function() if FS4.Shop and FS4.Shop.refillEmptySlots then FS4.Shop.refillEmptySlots("Reposicao apos Descarga!", true) end end, 0.7)
            return true

        elseif kind == "crookedPennyTarget" then
            local tgt = targetColor or ownerColor
            local d6 = math.random(1, 6)
            local cur = FS4.TableAPI.getCoins(tgt)
            if d6 <= 3 then
                FS4.TableAPI.changeCoins(tgt, cur)
                FS4.Notifier.notify({ category = "LOJA", title = "Moeda Torta (" .. tostring(d6) .. "): dobrou moedas de " .. FS4.Config.getColorName(tgt) .. "!", reason = "Motivo: 1-3 dobra moedas.", color = tgt })
            else
                FS4.TableAPI.changeCoins(tgt, -cur)
                FS4.Notifier.notify({ category = "LOJA", title = "Moeda Torta (" .. tostring(d6) .. "): " .. FS4.Config.getColorName(tgt) .. " perdeu todas as moedas!", reason = "Motivo: 4-6 perde todas as moedas.", color = tgt })
            end
            return true

        elseif kind == "divorcePapers" then
            local tgt = targetColor or ownerColor
            local halfC = math.floor(FS4.TableAPI.getCoins(tgt) / 2)
            if halfC > 0 then
                FS4.TableAPI.changeCoins(tgt, -halfC)
                FS4.TableAPI.changeCoins(ownerColor, halfC)
            end
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(tgt) or {}
            local halfL = math.floor(#hand / 2)
            for i = 1, halfL do
                local obj = getObjectFromGUID(hand[i].guid)
                if FS4.TableAPI.isValid(obj) then pcall(function() obj.deal(1, ownerColor) end) end
            end
            FS4.Notifier.notify({ category = "TRIGGER", title = "Papeis do Divorcio: " .. FS4.Config.getColorName(tgt) .. " deu " .. tostring(halfC) .. "c e " .. tostring(halfL) .. " Loot(s)!", reason = "Motivo: Metade das moedas, metade dos Loots e 1 item transferidos.", color = ownerColor })
            return true

        elseif kind == "stealSoulFromPlayer" then
            local tgt = targetColor or ownerColor
            if type(PONTOS) == "table" and PONTOS[tgt] then
                for idx = 17, 20 do
                    local pt = PONTOS[tgt][idx]
                    local sc = pt and FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.2) or nil
                    if FS4.TableAPI.isValid(sc) and FS4.BonusSouls and FS4.BonusSouls.awardCard then
                        FS4.BonusSouls.awardCard(sc, ownerColor, "Alma roubada de " .. FS4.Config.getColorName(tgt) .. "!")
                        return true
                    end
                end
            end
            FS4.Notifier.warnPlayer(ownerColor, "Sem Almas", FS4.Config.getColorName(tgt) .. " nao possui Almas para roubar.")
            return true

        elseif kind == "setTopRoll" then
            local top = FS4.Stack and FS4.Stack.peek() or nil
            if top and top.type == "ROLAGEM" then
                top.rollBase = math.min(6, math.max(1, tonumber(effect.amount) or 1))
                top.rollMod = 0
                if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
                FS4.Notifier.notify({
                    category = "PILHA",
                    title = cardName .. ": resultado da rolagem definido para " .. tostring(top.rollBase) .. "!",
                    reason = "Motivo: Efeito de " .. cardName .. " escolheu " .. tostring(top.rollBase) .. " como resultado.",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "magicMarkerApply" then
            local delta = tonumber(effect.amount) or 1
            local top = FS4.Stack and FS4.Stack.peek() or nil
            if top and top.type == "ROLAGEM" then
                FS4.Stack.modifyTopRoll(delta, ownerColor)
            else
                local s = delta > 0 and ("+" .. tostring(delta)) or tostring(delta)
                FS4.Notifier.notify({
                    category = "PILHA",
                    title = cardName .. ": " .. s .. " no numero de texto da carta alvo (1-6)",
                    reason = "Motivo: " .. label .. " aplicou " .. s .. " em um numero do texto de efeito (min 1, max 6).",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "magicMarker" then
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Modificar Numero (1-6)", {
                { label = "+1 no numero da carta/rolagem", kind = "magicMarkerApply", amount = 1 },
                { label = "-1 no numero da carta/rolagem", kind = "magicMarkerApply", amount = -1 }
            })

        elseif kind == "giveCardToLeftPlayer" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local leftColor = ownerColor
            for i, c in ipairs(players) do
                if c == ownerColor then
                    leftColor = players[(i % #players) + 1]
                    break
                end
            end
            local card = effect.sourceCardGuid and getObjectFromGUID(effect.sourceCardGuid) or nil
            if FS4.TableAPI.isValid(card) then
                pcall(function() card.deal(1, leftColor) end)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. " foi para a mao de " .. FS4.Config.getPlayerLabel(leftColor) .. "!",
                reason = "Motivo: Rolagem 1-3 entregou a carta para o jogador a esquerda.",
                color = leftColor
            })
            return true

        elseif kind == "devilStealCardGuid" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            local victim = effect.victimColor
            local slotDest = FS4.TableAPI.findFreeItemSlot(ownerColor)
            if FS4.TableAPI.isValid(card) and slotDest then
                local cName = FS4.TableAPI.getCardDisplayName(card, "Item")
                card.setPositionSmooth({ slotDest.pos.x, slotDest.pos.y + 0.6, slotDest.pos.z }, false, false)
                card.setRotationSmooth(slotDest.rot, false, false)
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = label .. " roubou " .. cName .. " de " .. FS4.Config.getColorName(victim) .. "!",
                    reason = "Motivo: XV. O Diabo transferiu o item para a mesa de " .. label .. ".",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "devilDestroyOwnThenSteal" then
            local ownGuid = effect.targetGuid
            local ownCard = ownGuid and getObjectFromGUID(ownGuid) or nil
            local ownName = FS4.TableAPI.isValid(ownCard) and FS4.TableAPI.getCardDisplayName(ownCard, "Item") or "Item"
            if not CardEngine.tryInterceptDestroy(ownGuid, ownerColor, ownName) then
                if FS4.TableAPI.isValid(ownCard) then
                    FS4.TableAPI.discardCard(ownCard, "TREASURE", false)
                end
                CardEngine.onCardDestroyed(ownGuid, ownerColor, ownName)
            end
            local stealOpts = {}
            for _, pColor in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
                if pColor ~= ownerColor then
                    local items = FS4.Combat and FS4.Combat.getDestroyableItems(pColor) or {}
                    for _, it in ipairs(items) do
                        if #stealOpts < 3 then
                            table.insert(stealOpts, {
                                label = "Roubar: " .. it.name .. " (" .. FS4.Config.getColorName(pColor) .. ")",
                                kind = "devilStealCardGuid",
                                targetGuid = it.guid,
                                victimColor = pColor
                            })
                        end
                    end
                end
            end
            local maxSlots = math.min(4, math.max(1, FS4.State.data.shopSlotsCount or 2))
            for i = 1, maxSlots do
                if #stealOpts < 4 then
                    local sc = FS4.Shop.getCardInSlot(i)
                    if FS4.TableAPI.isValid(sc) then
                        table.insert(stealOpts, {
                            label = "Loja " .. tostring(i) .. ": " .. FS4.TableAPI.getCardDisplayName(sc, "Tesouro"),
                            kind = "gainShopSlotId",
                            slotId = i
                        })
                    end
                end
            end
            if #stealOpts > 0 then
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Roubar Item", stealOpts)
            end
            return true

        elseif kind == "theDevilSwap" then
            local myItems = FS4.Combat and FS4.Combat.getDestroyableItems(ownerColor) or {}
            if #myItems == 0 then
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = cardName .. ": voce nao possui item nao-eterno para destruir",
                    reason = "Motivo: XV. O Diabo exige destruir 1 item controlado por voce.",
                    color = ownerColor
                })
                return true
            end
            local opts = {}
            for i = 1, math.min(4, #myItems) do
                table.insert(opts, {
                    label = "Destruir: " .. myItems[i].name,
                    kind = "devilDestroyOwnThenSteal",
                    targetGuid = myItems[i].guid
                })
            end
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Destruir Seu Item", opts)

        -- ====================================================================
        -- ACOES AVANCADAS — LOTE 3 (FINAL DOS LOOTS)
        -- ====================================================================
        elseif kind == "destroyCurseGuid" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            if FS4.TableAPI.isValid(card) then
                local cName = FS4.TableAPI.getCardDisplayName(card, "Maldicao")
                FS4.TableAPI.discardCard(card, "MONSTER", false)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cardName .. ": destruiu maldicao " .. cName .. "!",
                    reason = "Motivo: Maldicao enviada ao Descarte de Monstros por " .. cardName .. ".",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "destroyCurse" then
            local curses = {}
            local seen = {}
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.Config.COLORS
            for _, pColor in ipairs(players) do
                if type(PONTOS) == "table" and PONTOS[pColor] then
                    for _, idx in ipairs({ 15, 16, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 }) do
                        local pt = PONTOS[pColor][idx]
                        if pt then
                            local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                            if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                                local g = obj.getGUID()
                                if not seen[g] then
                                    local db = FS4.CardsDB and FS4.CardsDB[g] or nil
                                    local n = FS4.TableAPI.getCardDisplayName(obj, "Maldicao")
                                    local low = n:lower()
                                    if (db and db.tipo == "MALDICAO") or obj.hasTag("M_CURSE") or low:find("maldi", 1, true) or low:find("curse", 1, true) then
                                        seen[g] = true
                                        table.insert(curses, { guid = g, name = n, owner = pColor })
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if #curses == 0 then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": nenhuma maldicao em jogo",
                    reason = "Motivo: Nenhuma carta de Maldicao encontrada na mesa dos jogadores.",
                    color = ownerColor
                })
                return true
            elseif #curses == 1 then
                return CardEngine.executeEffect({ kind = "destroyCurseGuid", targetGuid = curses[1].guid }, ownerColor, cardName)
            else
                local opts = {}
                for i = 1, math.min(4, #curses) do
                    table.insert(opts, {
                        label = curses[i].name .. " (" .. FS4.Config.getColorName(curses[i].owner) .. ")",
                        kind = "destroyCurseGuid",
                        targetGuid = curses[i].guid
                    })
                end
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Destruir Maldicao", opts)
            end

        elseif kind == "peekTopMonsterOptionBottom" or kind == "peekTopTreasureOptionBottom" or kind == "peekTopLootOptionBottom" then
            local dk = (kind == "peekTopMonsterOptionBottom") and "MONSTER"
                or ((kind == "peekTopTreasureOptionBottom") and "TREASURE" or "LOOT")
            local deck = FS4.TableAPI.getDeckObject(dk)
            if not FS4.TableAPI.isValid(deck) then return true end
            -- A carta vai para a mao do dono (so ele ve) e volta ao baralho conforme a escolha
            local function show(card)
                local g = card.getGUID()
                local topName = FS4.TableAPI.getCardDisplayName(card, "Carta")
                card.deal(1, ownerColor)
                CardEngine.openChoiceModal(ownerColor, cardName .. ": " .. topName .. " (na sua mao)", {
                    { label = "Devolver ao topo", kind = "returnPeekedCard", cardGuid = g, deckKey = dk, onClose = true },
                    { label = "Colocar no fundo", kind = "returnPeekedCard", cardGuid = g, deckKey = dk, toBottom = true }
                })
            end
            if deck.tag == "Deck" then
                local dp = deck.getPosition()
                deck.takeObject({
                    position = { dp.x, dp.y + 2.0, dp.z },
                    smooth = false,
                    callback_function = function(card)
                        if FS4.TableAPI.isValid(card) then show(card) end
                    end
                })
            else
                show(deck)
            end
            return true

        elseif kind == "peekMonsterKeep1Bottom4" or kind == "peekTreasureKeep1Bottom4" then
            local dk = (kind == "peekMonsterKeep1Bottom4") and "MONSTER" or "TREASURE"
            local deck = FS4.TableAPI.getDeckObject(dk)
            if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then
                local objs = deck.getObjects() or {}
                local names = {}
                for i = 1, math.min(5, #objs) do
                    local o = objs[i]
                    local db = o.guid and FS4.CardsDB and FS4.CardsDB[o.guid] or nil
                    local n = (db and db.nome and db.nome ~= "") and db.nome or (o.name ~= "" and o.name or ("#" .. tostring(o.guid)))
                    table.insert(names, tostring(i) .. ") " .. n)
                end
                pcall(function()
                    printToColor("[" .. cardName .. " — 5 do topo de " .. dk .. "]: " .. table.concat(names, " | ") ..
                                 " (Use Search no deck para deixar 1 no topo e 4 no fundo.)", ownerColor, { 0.45, 0.85, 1.0 })
                end)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = label .. " olhou as 5 do topo de " .. dk .. " (" .. cardName .. ")",
                reason = "Motivo: As 5 cartas do topo foram reveladas privadamente no chat de " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "empressBuff" then
            FS4.State.data.tempAttackBonusByColor = FS4.State.data.tempAttackBonusByColor or {}
            FS4.State.data.tempAttackBonusByColor[ownerColor] = (tonumber(FS4.State.data.tempAttackBonusByColor[ownerColor]) or 0) + 1
            FS4.State.data.tempAllRollsBonusByColor = FS4.State.data.tempAllRollsBonusByColor or {}
            FS4.State.data.tempAllRollsBonusByColor[ownerColor] = (tonumber(FS4.State.data.tempAllRollsBonusByColor[ownerColor]) or 0) + 1
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. ": +1 ATK e +1 em todos os dados para " .. label .. "!",
                reason = "Motivo: III. A Imperatriz ativa ate o fim do turno.",
                color = ownerColor
            })
            return true

        elseif kind == "theFoolEndTurn" then
            if FS4.Combat and FS4.Combat.isActive() then
                FS4.Combat.endCombat("Cancelado por " .. tostring(cardName), true)
            end
            if FS4.Stack and FS4.Stack.clearAll then
                FS4.Stack.clearAll(ownerColor)
            end
            FS4.Notifier.notify({
                category = "TURNO",
                title = cardName .. ": Pilha cancelada e turno encerrado!",
                reason = "Motivo: " .. tostring(cardName) .. " cancelou tudo que nao se resolveu e finalizou o turno.",
                color = ownerColor
            })
            Wait.time(function()
                FS4.TurnEngine.passTurn(ownerColor, effect.force == true)
            end, 0.45)
            return true

        elseif kind == "ehwazReplaceMonsters" then
            local combatSlot = (FS4.Combat and FS4.Combat.isActive()) and FS4.Combat.getCurrent().slotId or nil
            local maxM = math.min(5, math.max(2, FS4.State.data.monsterSlotsCount or 2))
            local replaced = 0
            for i = 1, maxM do
                if i ~= combatSlot then
                    local slot = FS4.Config.MONSTER_SLOTS[i]
                    local card = slot and FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS) or nil
                    if FS4.TableAPI.isValid(card) then
                        FS4.TableAPI.discardCard(card, "MONSTER", false)
                        replaced = replaced + 1
                        local sCopy = slot
                        Wait.time(function()
                            FS4.TableAPI.drawTopToPosition("MONSTER", sCopy.pos, { 0, 180, 0 })
                        end, 0.55 + replaced * 0.25)
                    end
                end
            end
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": " .. tostring(replaced) .. " monstro(s) substituidos!",
                reason = "Motivo: Ehwaz descartou todos os monstros fora de combate e revelou novos do topo.",
                color = ownerColor
            })
            Wait.time(function()
                if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                    FS4.BoardButtons.refreshMonsterAttackButtons()
                end
            end, 1.5)
            return true

        elseif kind == "magicianApplyNum" then
            local val = math.min(6, math.max(1, tonumber(effect.amount) or 6))
            local top = FS4.Stack and FS4.Stack.peek() or nil
            if top and top.type == "ROLAGEM" then
                top.rollBase = val
                top.rollMod = 0
                FS4.Notifier.notify({
                    category = "PILHA",
                    title = cardName .. ": rolagem alterada para " .. tostring(val) .. "!",
                    reason = "Motivo: " .. label .. " definiu o resultado da rolagem no topo da Pilha para " .. tostring(val) .. ".",
                    color = ownerColor
                })
                if FS4.HUD and FS4.HUD.refreshStack then FS4.HUD.refreshStack() end
            else
                FS4.Notifier.notify({
                    category = "PILHA",
                    title = cardName .. ": resultado definido para " .. tostring(val),
                    reason = "Motivo: Nenhuma rolagem na Pilha — use o valor " .. tostring(val) .. " na rolagem alvo.",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "magicianPickRange" then
            if effect.range == "low" then
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha (1 a 3)", {
                    { label = "Mudar dado para 1", kind = "magicianApplyNum", amount = 1 },
                    { label = "Mudar dado para 2", kind = "magicianApplyNum", amount = 2 },
                    { label = "Mudar dado para 3", kind = "magicianApplyNum", amount = 3 }
                })
            else
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Escolha (4 a 6)", {
                    { label = "Mudar dado para 4", kind = "magicianApplyNum", amount = 4 },
                    { label = "Mudar dado para 5", kind = "magicianApplyNum", amount = 5 },
                    { label = "Mudar dado para 6", kind = "magicianApplyNum", amount = 6 }
                })
            end

        elseif kind == "magicianSetRoll" then
            return CardEngine.openChoiceModal(ownerColor, cardName .. " — Mudar Dado Para:", {
                { label = "Escolher 1, 2 ou 3", kind = "magicianPickRange", range = "low" },
                { label = "Escolher 4, 5 ou 6", kind = "magicianPickRange", range = "high" },
                { label = "Atalho rapido: 6!", kind = "magicianApplyNum", amount = 6 },
                { label = "Atalho rapido: 1!", kind = "magicianApplyNum", amount = 1 }
            })

        -- ====================================================================
        -- ACOES DE PERSONAGENS, ITENS INICIAIS E SALAS (LOTE 4)
        -- ====================================================================
        elseif kind == "rechargeSelf" then
            local card = effect.cardGuid and getObjectFromGUID(effect.cardGuid) or nil
            if FS4.TableAPI.isValid(card) then
                local rotY = (FS4.Config.COLOR_INFO[ownerColor] and FS4.Config.COLOR_INFO[ownerColor].rotY) or 0
                card.setRotationSmooth({ 0, rotY, 0 }, false, false)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cardName .. " recarregado (" .. label .. ")",
                    reason = "Motivo: Efeito automatico de recarga de " .. cardName .. ".",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "discardShopSlot" then
            local opts = {}
            local maxS = math.min(4, math.max(1, FS4.State.data.shopSlotsCount or 2))
            for i = 1, maxS do
                local sc = FS4.Shop.getCardInSlot(i)
                if FS4.TableAPI.isValid(sc) then
                    table.insert(opts, {
                        label = "Descartar Loja " .. tostring(i) .. ": " .. FS4.TableAPI.getCardDisplayName(sc, "Tesouro"),
                        kind = "swapShopSlotId",
                        slotId = i
                    })
                end
            end
            if #opts > 0 then
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Descartar Item da Loja", opts)
            end
            return true

        elseif kind == "swapShopSlotId" then
            local sId = tonumber(effect.slotId) or 1
            return FS4.Shop.swapSlot(sId, ownerColor)

        elseif kind == "cancelCombatAndExtraAttack" then
            if FS4.Combat and FS4.Combat.isActive() then
                local att = FS4.Combat.getCurrent().attackerColor or ownerColor
                FS4.Combat.endCombat("Cancelado por " .. cardName, true)
                if FS4.Stack and FS4.Stack.fizzleCombatRolls then
                    FS4.Stack.fizzleCombatRolls("Ataque cancelado por " .. cardName)
                end
                FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + 1
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = cardName .. ": ataque cancelado (+1 ataque extra)!",
                    reason = "Motivo: " .. FS4.Config.getPlayerLabel(att) .. " pode atacar novamente neste turno.",
                    color = att
                })
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            end
            return true

        elseif kind == "woodenNickelRoll" then
            local d6 = math.random(1, 6)
            FS4.TableAPI.changeCoins(ownerColor, d6)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = cardName .. " (" .. tostring(d6) .. "): +" .. tostring(d6) .. "c (" .. label .. ")",
                reason = "Motivo: Moeda de Madeira rolou " .. tostring(d6) .. " e concedeu +" .. tostring(d6) .. "c.",
                color = ownerColor
            })
            return true

        elseif kind == "discardHandAndDrawSame" then
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(ownerColor) or {}
            local n = #hand
            for _, h in ipairs(hand) do
                local obj = getObjectFromGUID(h.guid)
                if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "LOOT", true) end
            end
            if n > 0 then
                Wait.time(function() FS4.TableAPI.drawLootToPlayer(ownerColor, n) end, 0.35)
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": trocou " .. tostring(n) .. " carta(s) da mao",
                reason = "Motivo: Vacuo descartou " .. tostring(n) .. " e comprou " .. tostring(n) .. " Loot.",
                color = ownerColor
            })
            return true

        -- ====================================================================
        -- RESOLUCAO UNIFICADA DE BOTOES 3D (ATIVAR ↷ / PAGAR $) + TESOUROS LOTE 5
        -- ====================================================================
        elseif kind == "resolveCardActivation" then
            local g = effect.cardGuid
            local db = g and FS4.CardsDB and FS4.CardsDB[g] or nil
            local cdef = g and FS4.CustomCards and FS4.CustomCards.DEFS and FS4.CustomCards.DEFS[g] or nil
            local cObj = g and getObjectFromGUID(g) or nil
            local cName = (db and db.nome and db.nome ~= "") and db.nome or (FS4.TableAPI.isValid(cObj) and FS4.TableAPI.getCardDisplayName(cObj, "Item") or cardName)

            if cdef and type(cdef.onActivate) == "function" then
                cdef.onActivate({ guid = g, obj = cObj, ownerColor = ownerColor, name = cName })
                return true
            end

            local ran = false
            if db and type(db.efeitos) == "table" then
                for _, ef in ipairs(db.efeitos) do
                    if ef.trigger == "onActivate" then
                        local efCopy = {}
                        for k, v in pairs(ef) do efCopy[k] = v end
                        efCopy.cardGuid = g
                        if CardEngine.runEffectDef(efCopy, ownerColor, cName) then ran = true end
                    end
                end
            end
            if not ran and ((type(PERSONAGENS) == "table" and PERSONAGENS[g]) or (db and db.tipo == "PERSONAGEM")) then
                return CardEngine.activateCharacter(ownerColor, cObj)
            end
            if not ran then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = cName .. " ativada (" .. label .. ")",
                    reason = "Motivo: Habilidade ativada resolvida da Pilha.",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "resolvePaidAbility" then
            local g = effect.cardGuid
            local idx = tonumber(effect.payIndex) or 1
            local cdef = g and FS4.CustomCards and FS4.CustomCards.DEFS and FS4.CustomCards.DEFS[g] or nil
            local pDef = cdef and cdef.paid and cdef.paid[idx] or nil
            if not pDef then return false end
            local db = g and FS4.CardsDB and FS4.CardsDB[g] or nil
            local cName = (db and db.nome and db.nome ~= "") and db.nome or cardName
            local handler = pDef.handler or pDef.fn
            if type(handler) == "function" then
                handler({ guid = g, ownerColor = ownerColor, name = cName })
                return true
            elseif type(pDef.rollTable) == "table" then
                return CardEngine.runEffectDef({ mode = "rollTable", rollTable = pDef.rollTable, sourceCardGuid = g }, ownerColor, cName)
            elseif type(pDef.effect) == "table" then
                local eCopy = {}
                for k, v in pairs(pDef.effect) do eCopy[k] = v end
                eCopy.cardGuid = g
                return CardEngine.runEffectDef(eCopy, ownerColor, cName)
            end
            return true

        elseif kind == "transferCardGuidToPlayer" then
            local card = effect.targetGuid and getObjectFromGUID(effect.targetGuid) or nil
            local dest = effect.destColor
            if FS4.TableAPI.isValid(card) and FS4.Config.isValidPlayerColor(dest) then
                local slotDest = FS4.TableAPI.findFreeItemSlot(dest)
                if slotDest then
                    card.setPositionSmooth({ slotDest.pos.x, slotDest.pos.y + 0.6, slotDest.pos.z }, false, false)
                    card.setRotationSmooth(slotDest.rot, false, false)
                    FS4.Notifier.notify({
                        category = "TRIGGER",
                        title = cardName .. " entregue para " .. FS4.Config.getPlayerLabel(dest),
                        reason = "Motivo: Carta transferida para a mesa de " .. FS4.Config.getPlayerLabel(dest) .. ".",
                        color = dest
                    })
                    Wait.time(function()
                        if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
                    end, 0.7)
                end
            end
            return true

        elseif kind == "addCounterSelf" then
            if effect.cardGuid and FS4.CustomCards then
                FS4.CustomCards.addCounters(effect.cardGuid, amount, cardName, ownerColor)
            end
            return true

        elseif kind == "alabasterBoxTick" then
            if effect.cardGuid and FS4.CustomCards then
                local pts = FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, ownerColor)
                if pts == 2 then
                    FS4.TableAPI.changeCoins(ownerColor, 10)
                    FS4.Notifier.notify({ category = "LOJA", title = cardName .. " (2 pts): +10c!", reason = "Motivo: 2o ponto na Caixa do Alabastro.", color = ownerColor })
                elseif pts == 4 then
                    FS4.TableAPI.drawLootToPlayer(ownerColor, 4)
                    FS4.Notifier.notify({ category = "LOOT", title = cardName .. " (4 pts): +4 Loot!", reason = "Motivo: 4o ponto na Caixa do Alabastro.", color = ownerColor })
                elseif pts == 6 then
                    FS4.Shop.gainTopDeck(ownerColor, "Motivo: 6o ponto na Caixa do Alabastro (+2 Tesouros).")
                    Wait.time(function() FS4.Shop.gainTopDeck(ownerColor, "Motivo: 2o tesouro da Caixa do Alabastro.") end, 0.5)
                end
            end
            return true

        elseif kind == "chocolateMilkTick" then
            if effect.cardGuid and FS4.CustomCards then
                local pts = FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, ownerColor)
                if pts >= 3 then
                    FS4.CustomCards.setCounters(effect.cardGuid, 0)
                    CardEngine.openTargetPicker(ownerColor, cardName .. " (3 pts -> 1 dano)", { kind = "dealDamage", amount = 1, desc = "Achocolatado: 3 pts removidos -> 1 dano" }, "chooseMonsterOrPlayer")
                end
            end
            return true

        elseif kind == "cursedSoulTick" then
            if effect.cardGuid and FS4.CustomCards then
                CardEngine.dealNonCombatDamageToPlayer(ownerColor, 1, cardName)
                local pts = FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, ownerColor)
                if pts >= 6 then
                    FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, ownerColor, cardName)
                end
            end
            return true

        elseif kind == "consolationPrize" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local myS = FS4.TableAPI.countPlayerSouls(ownerColor)
            local maxS = myS
            for _, c in ipairs(players) do
                local s = FS4.TableAPI.countPlayerSouls(c)
                if s > maxS then maxS = s end
            end
            local diff = math.max(0, maxS - myS)
            if diff > 0 then
                FS4.TableAPI.drawLootToPlayer(ownerColor, diff)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = cardName .. ": +" .. tostring(diff) .. " Loot (" .. label .. ")",
                    reason = "Motivo: Diferenca de almas para o lider (" .. tostring(maxS) .. " - " .. tostring(myS) .. ").",
                    color = ownerColor
                })
            end
            return true

        elseif kind == "edenBlessingEnd" then
            if FS4.TableAPI.getCoins(ownerColor) == 0 then
                FS4.TableAPI.changeCoins(ownerColor, 6)
                FS4.Notifier.notify({ category = "LOJA", title = cardName .. ": +6c (0 moedas)!", reason = "Motivo: Bencao do Eden disparou no fim do turno.", color = ownerColor })
            end
            return true

        elseif kind == "polaroidEnd" then
            if FS4.TableAPI.getHandCount(ownerColor) == 0 then
                FS4.TableAPI.drawLootToPlayer(ownerColor, 2)
                FS4.Notifier.notify({ category = "LOOT", title = cardName .. ": +2 Loot (mao vazia)!", reason = "Motivo: Polaroid disparou no fim do turno.", color = ownerColor })
            end
            return true

        elseif kind == "starterDeckEnd" then
            if FS4.TableAPI.getHandCount(ownerColor) >= 8 then
                FS4.TableAPI.drawLootToPlayer(ownerColor, 2)
                FS4.Notifier.notify({ category = "LOOT", title = cardName .. ": +2 Loot (8+ cartas)!", reason = "Motivo: Deck Inicial disparou no fim do turno.", color = ownerColor })
            end
            return true

        elseif kind == "theChestSoul" then
            if effect.cardGuid and FS4.CustomCards then
                FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, ownerColor, cardName)
            end
            return true

        elseif kind == "cambionTick" then
            if effect.cardGuid and FS4.CustomCards then
                local pts = FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, ownerColor)
                if pts >= 6 then
                    FS4.CustomCards.setCounters(effect.cardGuid, 0)
                    FS4.Shop.gainTopDeck(ownerColor, "Motivo: 6o ponto em Gravidez Demoniaca (+1 Tesouro).")
                end
            end
            return true

        elseif kind == "ultraMeatBoyCheck" then
            if effect.cardGuid and FS4.CustomCards then
                if FS4.CustomCards.getCounters(effect.cardGuid) >= 12 then
                    FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, ownerColor, cardName)
                end
            end
            return true

        -- ====================================================================
        -- ACOES DE MONSTROS, EVENTOS E MALDICOES (LOTE 7)
        -- ====================================================================
        elseif kind == "expandShopSlots" then
            local cur = tonumber(FS4.State.data.shopSlotsCount) or FS4.Config.DEFAULT_SHOP_SLOTS
            FS4.State.data.shopSlotsCount = math.min(5, cur + amount)
            FS4.Shop.refillEmptySlots("Slots da loja expandidos por " .. cardName, false)
            return true

        elseif kind == "expandMonsterSlots" then
            local cur = tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS
            FS4.State.data.monsterSlotsCount = math.min(5, cur + amount)
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = cardName .. ": Slots de Monstros expandidos para " .. tostring(FS4.State.data.monsterSlotsCount) .. "!",
                reason = "Motivo: Efeito automatico de " .. cardName .. ".",
                color = ownerColor
            })
            if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                FS4.BoardButtons.refreshMonsterAttackButtons()
            end
            return true

        elseif kind == "rollGainCoins" then
            local d6 = math.random(1, 6)
            FS4.TableAPI.changeCoins(ownerColor, d6)
            FS4.Notifier.notify({
                category = "LOJA",
                title = cardName .. " (Recomp. d6=" .. tostring(d6) .. "): +" .. tostring(d6) .. "c!",
                reason = "Motivo: Recompensa variavel de " .. cardName .. " para " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "rollGainLoots" then
            local d6 = math.random(1, 6)
            FS4.TableAPI.drawLootToPlayer(ownerColor, d6)
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. " (Recomp. d6=" .. tostring(d6) .. "): +" .. tostring(d6) .. " Loot!",
                reason = "Motivo: Recompensa variavel de " .. cardName .. " para " .. label .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "greedWipeRichest" then
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local maxC = -1
            for _, c in ipairs(players) do
                local v = FS4.TableAPI.getCoins(c)
                if v > maxC then maxC = v end
            end
            local opts = {}
            for _, c in ipairs(players) do
                if FS4.TableAPI.getCoins(c) == maxC and #opts < 4 then
                    table.insert(opts, { label = FS4.Config.getColorName(c) .. " (" .. tostring(maxC) .. "c -> 0c)", kind = "wipeCoinsOfColor", targetColor = c })
                end
            end
            if #opts == 1 then
                return CardEngine.executeEffect(opts[1], ownerColor, cardName)
            elseif #opts > 1 then
                return CardEngine.openChoiceModal(ownerColor, cardName .. " — Zerar Moedas do Mais Rico", opts)
            end
            return true

        elseif kind == "wipeCoinsOfColor" then
            local tc = effect.targetColor or ownerColor
            local cur = FS4.TableAPI.getCoins(tc)
            if cur > 0 then FS4.TableAPI.changeCoins(tc, -cur) end
            FS4.Notifier.notify({
                category = "LOJA",
                title = cardName .. ": " .. FS4.Config.getPlayerLabel(tc) .. " perdeu todas as " .. tostring(cur) .. "c!",
                reason = "Motivo: Evento Ganancia zerou as moedas do jogador mais rico.",
                color = tc
            })
            return true

        elseif kind == "discardAllHand" then
            local hand = FS4.Combat and FS4.Combat.getHandLootCards(ownerColor) or {}
            for _, h in ipairs(hand) do
                local obj = getObjectFromGUID(h.guid)
                if FS4.TableAPI.isValid(obj) then FS4.TableAPI.discardCard(obj, "LOOT", true) end
            end
            FS4.Notifier.notify({
                category = "LOOT",
                title = cardName .. ": " .. label .. " descartou toda a mao (" .. tostring(#hand) .. ")!",
                reason = "Motivo: Efeito automatico de " .. cardName .. ".",
                color = ownerColor
            })
            return true

        elseif kind == "monsterTempAtkPlus" then
            if FS4.Combat and FS4.Combat.isActive() then
                local c = FS4.Combat.getCurrent()
                c.monsterAtk = (tonumber(c.monsterAtk) or 1) + amount
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = cardName .. ": +" .. tostring(amount) .. " ATK (agora " .. tostring(c.monsterAtk) .. ")!",
                    reason = "Motivo: Efeito ao sofrer dano de " .. cardName .. ".",
                    color = ownerColor
                })
            end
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

    -- Um painel por vez: o proximo espera na fila em vez de apagar o que esta aberto
    local function enqueue(queueName, color, entry)
        local queues = FS4.State.data[queueName]
        queues[color] = queues[color] or {}
        table.insert(queues[color], entry)
    end

    local function dequeue(queueName, color)
        local queue = FS4.State.data[queueName][color]
        return queue and table.remove(queue, 1) or nil
    end

    local function openNextChoice(color)
        if FS4.State.data.pendingChoices[color] then return end
        local entry = dequeue("pendingChoiceQueue", color)
        if entry then CardEngine.openChoiceModal(color, entry.cardName, entry.choices) end
    end

    local function openNextTarget(color)
        if FS4.State.data.pendingTargets[color] then return end
        local entry = dequeue("pendingTargetQueue", color)
        if entry then CardEngine.openTargetPicker(color, entry.cardName, entry.effect, entry.targetMode) end
    end

    function CardEngine.openChoiceModal(playerColor, cardName, choices)
        if not FS4.Config.isValidPlayerColor(playerColor) or type(choices) ~= "table" or #choices == 0 then
            return false
        end
        if FS4.State.data.pendingChoices[playerColor] then
            enqueue("pendingChoiceQueue", playerColor, { cardName = cardName, choices = choices })
            return true
        end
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
        CardEngine.runEffectDef(chosen, playerColor, cardName)
        openNextChoice(playerColor)
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    function CardEngine.closeChoice(playerColor)
        local pc = FS4.State.data.pendingChoices[playerColor]
        for i, ch in ipairs(pc and pc.choices or {}) do
            -- Fechar no X equivale a esta opcao (ex: devolver ao topo a carta olhada)
            if ch.onClose then return CardEngine.pickChoice(playerColor, i) end
        end
        FS4.State.data.pendingChoices[playerColor] = nil
        if FS4.HUD and FS4.HUD.refreshChoiceForColor then
            FS4.HUD.refreshChoiceForColor(playerColor)
        end
        openNextChoice(playerColor)
    end

    function CardEngine.resolveRollTable(rollTable, finalVal, ownerColor, cardName)
        if type(rollTable) ~= "table" then return false end
        for _, row in ipairs(rollTable) do
            local mn = tonumber(row.min) or 1
            local mx = tonumber(row.max) or 6
            if finalVal >= mn and finalVal <= mx then
                return CardEngine.runEffectDef(row, ownerColor, tostring(cardName or "Dado") .. " (" .. tostring(finalVal) .. ")")
            end
        end
        return false
    end

    function CardEngine.openTargetPicker(playerColor, cardName, effect, targetMode)
        if not FS4.Config.isValidPlayerColor(playerColor) then return false end
        if FS4.State.data.pendingTargets[playerColor] then
            enqueue("pendingTargetQueue", playerColor, { cardName = cardName, effect = effect, targetMode = targetMode })
            return true
        end
        local allowMonsters = (targetMode == "chooseMonsterOrPlayer" or targetMode == "chooseMonster")
        local allowPlayers = (targetMode == "chooseMonsterOrPlayer" or targetMode == "choosePlayer" or targetMode == "chooseOtherPlayer")
        local excludeSelf = (targetMode == "chooseOtherPlayer")

        local monsters = {}
        if allowMonsters and FS4.Combat and FS4.Combat.classifyMonsterSlot then
            for i = 1, 5 do
                local k, info, mName = FS4.Combat.classifyMonsterSlot(i)
                if k == "MONSTRO" and info and not (effect and effect.excludeSlotId == i) then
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
                local allowed = true
                if effect and effect.onlyColors then
                    allowed = false
                    for _, oc in ipairs(effect.onlyColors) do if oc == c then allowed = true end end
                end
                if allowed and FS4.Config.isValidPlayerColor(c) and (not excludeSelf or c ~= playerColor) then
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

    -- Folha Mordida: no 1o loot de outro jogador que mirar o dono em cada turno, ele pode cancelar
    local function offerBittenLeaf(casterColor, targetColor, eff, cardName)
        if casterColor == targetColor or not CardEngine.hasBoardGuid(targetColor, BITTEN_LEAF) then return false end
        local isLoot = false
        for _, e in pairs(FS4.CardsDB or {}) do
            if e.tipo == "LOOT" and e.subtipo ~= "TRINKET" and e.nome == cardName then isLoot = true break end
        end
        if not isLoot then return false end
        local d = FS4.State.data
        d.bittenLeafUsed = d.bittenLeafUsed or {}
        if d.bittenLeafUsed[targetColor] then return false end
        d.bittenLeafUsed[targetColor] = true
        return CardEngine.openChoiceModal(targetColor, "Folha Mordida — " .. cardName .. " mirou voce", {
            { label = "Cancelar " .. cardName, kind = "bittenLeafCancel", lootName = cardName },
            { label = "Deixar acontecer", kind = "bittenLeafAllow", lootName = cardName, casterColor = casterColor, leafEffect = eff, onClose = true }
        })
    end

    function CardEngine.applyEffectToPlayer(ownerColor, targetColor, eff, cardName)
        if eff.kind == "highPriestessRoll" then
            local d6 = math.random(1, 6)
            FS4.Stack.push({
                type = "ROLAGEM",
                ownerColor = ownerColor,
                title = cardName .. " -> " .. FS4.Config.getColorName(targetColor),
                details = "Motivo: Rolagem de " .. cardName .. " para causar dano igual ao dado em " .. FS4.Config.getPlayerLabel(targetColor) .. ".",
                rollBase = d6,
                rollMod = 0,
                rollSource = "HIGH_PRIESTESS",
                hpTarget = { kind = "p", color = targetColor, name = FS4.Config.getPlayerLabel(targetColor) },
                cardName = cardName
            })
            return true
        end
        local effCopy = {}
        for k, v in pairs(eff) do effCopy[k] = v end
        effCopy.target = "self"
        effCopy.casterColor = ownerColor
        return CardEngine.executeEffect(effCopy, targetColor, cardName)
    end

    local function applyTarget(ownerColor, targetType, idx)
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
            if eff.kind == "highPriestessRoll" then
                local d6 = math.random(1, 6)
                FS4.Stack.push({
                    type = "ROLAGEM",
                    ownerColor = ownerColor,
                    title = cardName .. " -> " .. m.rawName,
                    details = "Motivo: Rolagem de " .. cardName .. " para causar dano igual ao dado em " .. m.rawName .. ".",
                    rollBase = d6,
                    rollMod = 0,
                    rollSource = "HIGH_PRIESTESS",
                    hpTarget = { kind = "m", slotId = m.slotId, name = m.rawName },
                    cardName = cardName
                })
                return true
            end
            local slot = FS4.Config.MONSTER_SLOTS[m.slotId]
            local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
            local dmg = (eff.kind == "killMonster") and 99 or resolveAmount(eff, ownerColor)
            if FS4.TableAPI.isValid(counter) then
                local ok, res = pcall(function()
                    return counter.call("FS4_causarDanoMonstro", { dano = dmg, atacante = ownerColor })
                end)
                if ok and type(res) == "table" and res.ok then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = cardName .. ": -" .. tostring(amount) .. " HP em " .. m.rawName,
                        reason = "Motivo: " .. FS4.Config.getPlayerLabel(ownerColor) .. " escolheu " .. m.rawName ..
                                 " como alvo de " .. cardName .. " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                        color = ownerColor
                    })
                    if FS4.HUD and FS4.HUD.refreshCombat then FS4.HUD.refreshCombat() end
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
            if offerBittenLeaf(ownerColor, p.color, eff, cardName) then return true end
            return CardEngine.applyEffectToPlayer(ownerColor, p.color, eff, cardName)
        end
        return false
    end

    function CardEngine.applyPickedTarget(ownerColor, targetType, idx)
        local result = applyTarget(ownerColor, targetType, idx)
        openNextTarget(ownerColor)
        -- O efeito roda fora da Pilha: atualiza a tela (espadinha, contadores) aqui
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return result
    end

    function CardEngine.closeTargetPicker(ownerColor)
        if FS4.State.data.pendingTargets then
            FS4.State.data.pendingTargets[ownerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshTargetForColor then
            FS4.HUD.refreshTargetForColor(ownerColor)
        end
        openNextTarget(ownerColor)
    end

    function CardEngine.runEffectDef(ef, ownerColor, cardName)
        if type(ef) ~= "table" then return false end
        local mode = ef.mode or (ef.rollTable and "rollTable") or (ef.choices and "choice") or "simple"

        if mode == "rollTable" and type(ef.rollTable) == "table" then
            local d6 = math.random(1, 6)
            local rtCopy = ef.rollTable
            if ef.sourceCardGuid then
                rtCopy = {}
                for i, r in ipairs(ef.rollTable) do
                    local rc = {}
                    for k, v in pairs(r) do rc[k] = v end
                    rc.sourceCardGuid = ef.sourceCardGuid
                    rtCopy[i] = rc
                end
            end
            FS4.Stack.push({
                type = "ROLAGEM",
                ownerColor = ownerColor,
                title = tostring(cardName) .. " (d6)",
                details = "Motivo: Tabela de dado automatica de " .. tostring(cardName) .. " (d6 = " .. tostring(d6) .. ").",
                rollBase = d6,
                rollMod = 0,
                rollSource = "CARD_ROLL",
                rollTable = rtCopy,
                cardName = cardName
            })
            return true
        elseif mode == "choice" and type(ef.choices) == "table" then
            return CardEngine.openChoiceModal(ownerColor, cardName, ef.choices)
        else
            if ef.target == "chooseMonsterOrPlayer" or ef.target == "chooseMonster" or ef.target == "choosePlayer" or ef.target == "chooseOtherPlayer" then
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
                            CardEngine.runEffectDef(withGuid(ef, c.guid), pColor, c.name)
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
                        if ef.kind == "rechargeSelf" then
                            -- Recarga passiva nao precisa de resposta: aplica direto, sem Pilha
                            CardEngine.executeEffect(withGuid(ef, c.guid), playerColor, c.name)
                        elseif ef.mode == "rollTable" or ef.mode == "choice" then
                            CardEngine.runEffectDef(withGuid(ef, c.guid), playerColor, c.name)
                        else
                            FS4.Stack.push({
                                type = "TRIGGER",
                                ownerColor = playerColor,
                                title = c.name .. " (" .. hookLabel .. ")",
                                details = "Motivo: " .. tostring(ef.desc or ("Trigger de " .. hookLabel)),
                                cardGuid = c.guid,
                                effect = { kind = ef.kind, amount = ef.amount or 1, desc = ef.desc, targetColor = playerColor, cardGuid = c.guid }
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
                        CardEngine.runEffectDef(withGuid(ef, c.guid), playerColor, c.name)
                        matched = true
                    end
                end
            end
            if not matched and c.rule and c.rule.onMonsterKilled then
                CardEngine.executeEffect(c.rule.onMonsterKilled, playerColor, c.name)
            end
        end
    end

    -- Triggers ao errar rolagem de ataque (Olho Rosa em 1, Tenia em qualquer erro)
    function CardEngine.onMissedAttackRoll(attackerColor, finalVal, combatData, tookCombatDamage)
        local cards = CardEngine.scanPlayerBoard(attackerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.kind == "pinkEye" and finalVal == 1 and tookCombatDamage and combatData then
                        local slot = FS4.Config.MONSTER_SLOTS[combatData.slotId]
                        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
                        if FS4.TableAPI.isValid(counter) then
                            local ok, res = pcall(function()
                                return counter.call("FS4_causarDanoMonstro", { dano = 1, atacante = attackerColor })
                            end)
                            if ok and type(res) == "table" and res.ok then
                                FS4.Notifier.notify({
                                    category = "TRIGGER",
                                    title = c.name .. ": devolveu 1 dano em " .. tostring(combatData.monsterName) .. "!",
                                    reason = "Motivo: Olho Rosa disparou ao sofrer dano de combate em rolagem de ataque 1.",
                                    color = attackerColor
                                })
                                if res.morreu and FS4.Combat and FS4.Combat.handleMonsterDefeated then
                                    FS4.Combat.handleMonsterDefeated(combatData, res.guid, res.stats)
                                end
                            end
                        end
                    elseif ef.kind == "tapeworm" then
                        CardEngine.openTargetPicker(attackerColor, c.name .. " (Errou Ataque)", {
                            kind = "dealDamage",
                            amount = tonumber(ef.amount) or 1,
                            desc = "Tenia: 1 dano a outro jogador ao errar ataque"
                        }, "chooseOtherPlayer")
                    elseif ef.trigger == "onMissedAttackRoll" then
                        CardEngine.runEffectDef(withGuid(ef, c.guid), attackerColor, c.name)
                    elseif ef.trigger == "onMissedAttackRoll1" and finalVal == 1 and tookCombatDamage then
                        CardEngine.runEffectDef(withGuid(ef, c.guid), attackerColor, c.name)
                    end
                end
            end
        end
    end

    -- Trigger ao ativar um item na mesa (ex: Controle Quebrado ou qualquer carta com trigger onItemActivated)
    function CardEngine.onItemActivated(playerColor, itemObj)
        local board = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(board) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onItemActivated" then
                        CardEngine.runEffectDef(withGuid(ef, c.guid), playerColor, c.name)
                    end
                end
            end
        end
        local hasRemote, remoteCard = CardEngine.hasBoardEffect(playerColor, "brokenRemote")
        if not hasRemote then return end
        local opts = {}
        if FS4.State.data.roomsEnabled then
            table.insert(opts, { label = "Descartar Sala Ativa", kind = "discardSlotCard", slotKind = "ROOM" })
        end
        local combatSlot = (FS4.Combat and FS4.Combat.isActive()) and FS4.Combat.getCurrent().slotId or nil
        for i = 1, 5 do
            if i ~= combatSlot and #opts < 3 then
                local k, _, mName = FS4.Combat.classifyMonsterSlot(i)
                if k ~= "VAZIO" then
                    table.insert(opts, {
                        label = "Descartar: " .. tostring(mName),
                        kind = "discardSlotCard",
                        slotKind = "MONSTER",
                        slotId = i
                    })
                end
            end
        end
        if #opts > 0 then
            table.insert(opts, { label = "Nao descartar nada", kind = "reminder", desc = "Optou por nao descartar via " .. (remoteCard and remoteCard.name or "Controle Quebrado") })
            CardEngine.openChoiceModal(playerColor, (remoteCard and remoteCard.name or "Controle Quebrado") .. " — Descartar?", opts)
        end
    end

    function CardEngine.onPlayerDeath(playerColor)
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            local matched = false
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onPlayerDeath" then
                        CardEngine.runEffectDef(withGuid(ef, c.guid), playerColor, c.name)
                        matched = true
                    end
                end
            end
            if not matched and c.rule and c.rule.onPlayerDeath then
                CardEngine.executeEffect(c.rule.onPlayerDeath, playerColor, c.name)
            end
        end

        -- Triggers de OUTROS jogadores quando alguem morre (ex: Mao Esquerda: recarregar 1 item!)
        local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
        for _, otherColor in ipairs(players) do
            if otherColor ~= playerColor then
                local otherCards = CardEngine.scanPlayerBoard(otherColor)
                for _, c in ipairs(otherCards) do
                    if c.customEffects then
                        for _, ef in ipairs(c.customEffects) do
                            if ef.trigger == "onOtherPlayerDeath" then
                                CardEngine.runEffectDef(withGuid(ef, c.guid), otherColor, c.name)
                            end
                        end
                    end
                end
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
                        local efCopy = {}
                        for k, v in pairs(ef) do efCopy[k] = v end
                        efCopy.sourceCardGuid = stackItem.cardGuid
                        if ef.kind == "theSunExtraTurn" or (ef.mode == "rollTable" and stackItem.cardGuid == "f2b378") then
                            stackItem.keepCardAfterResolve = true
                        end
                        if CardEngine.runEffectDef(efCopy, stackItem.ownerColor, name) then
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
