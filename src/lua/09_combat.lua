-- ============================================================================
-- 09_combat.lua — A luta: declarar o ataque, rolar, causar e sofrer dano, derrotar o monstro.
-- Regras de uma carta ficam nos arquivos dela (09b, 10*, 11*); a luta so chama os ganchos.
-- Ataques a mais: 09a. Pena de morte: 09d. Recompensas: 10l. Maldicoes: 10n
-- ============================================================================

FS4 = FS4 or {}

do
    local Combat = {}

    function Combat.isActive()
        return type(FS4.State.data.combat) == "table" and FS4.State.data.combat.active == true
    end

    function Combat.getCurrent()
        return FS4.State.data.combat or { active = false }
    end

    function Combat.getMonsterInfo(slotId)
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        if not slot then return nil end
        local counter = getObjectFromGUID(slot.counterGuid)
        if not FS4.TableAPI.isValid(counter) then return nil end

        local ok, info = pcall(function() return counter.call("FS4_obterInfoMonstro") end)
        if ok and type(info) == "table" then
            info.slotId = slotId
            info.counter = counter
            return info
        end
        return nil
    end

    function Combat.monsterNameOf(info)
        if not info then return "Monstro" end
        local face = info.guid and FS4.MonstersExtra.getDef(info.guid).name -- Os Cavaleiros: a outra face de A Fera!
        if face then return face end
        if info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] and FS4.CardsDB[info.guid].nome and FS4.CardsDB[info.guid].nome ~= "" then
            return FS4.CardsDB[info.guid].nome
        end
        if info.name and info.name ~= "" then return info.name end
        local card = info.guid and getObjectFromGUID(info.guid) or nil
        if FS4.TableAPI.isValid(card) and card.getName() ~= "" then return card.getName() end
        return "Monstro (Slot " .. tostring(info.slotId or "?") .. ")"
    end

    -- Classifica a carta em um slot de Monstro: "MONSTRO" | "MALDICAO" | "EVENTO" | "VAZIO"
    function Combat.classifyMonsterSlot(slotId)
        local info = Combat.getMonsterInfo(slotId)
        if not info or not info.ocupado then
            -- O contador de um slot fechado nao enxerga a carta; Eventos e Maldicoes nao dependem dele
            local slot = FS4.Config.MONSTER_SLOTS[slotId]
            local card = slot and FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS) or nil
            local guid = FS4.TableAPI.isValid(card) and card.getGUID() or nil
            local cardDb = guid and FS4.CardsDB and FS4.CardsDB[guid] or nil
            if not cardDb or (cardDb.tipo ~= "EVENTO_MONSTRO" and cardDb.tipo ~= "MALDICAO") then
                return "VAZIO", nil, nil
            end
            info = { ocupado = true, slotId = slotId, guid = guid, vida = 0 }
        end
        local name = Combat.monsterNameOf(info)

        if FS4.PlayerCards.isCurse(info.guid, name) then
            return "MALDICAO", info, name
        end

        if info.stats then
            return "MONSTRO", info, name
        end

        return "EVENTO", info, name
    end

    -- ------------------------------------------------------------------------
    -- DECLARAR ATAQUE EM UM SLOT DE MONSTRO (1..5)
    -- ------------------------------------------------------------------------
    -- Bonus de dano somado ao contador de Ataque. A luta e a espadinha usam esta mesma conta.
    function Combat.getAttackBonus(color, isFirstRoll)
        local d = FS4.State.data
        local total, sources = 0, {}
        local function add(n, name)
            n = tonumber(n) or 0
            if n == 0 then return end
            total = total + n
            table.insert(sources, name .. " (" .. (n > 0 and "+" or "") .. tostring(n) .. ")")
        end
        add(d.tempAttackBonusByColor and d.tempAttackBonusByColor[color], "ate o fim do turno")
        if FS4.Rooms and FS4.Rooms.getPlayerAttackBonus then
            local n, name = FS4.Rooms.getPlayerAttackBonus(color)
            add(n, "Sala " .. tostring(name))
        end
        for _, b in ipairs(FS4.CombatPassives.getAttackBonuses(color)) do add(b[1], b[2]) end
        if isFirstRoll and FS4.CardEngine and FS4.CardEngine.getFirstAttackDamageBonus then
            local n, names = FS4.CardEngine.getFirstAttackDamageBonus(color)
            if n > 0 then
                total = total + n
                for _, name in ipairs(names) do table.insert(sources, "1a rolagem: " .. name) end
            end
        end
        return total, sources
    end

    local shownBonus = {} -- [color] = ultimo texto enviado ao contador

    local function refreshAttackCounters()
        local d = FS4.State.data
        for _, color in ipairs(FS4.Config.COLORS) do
            local first = d.started and d.activeColor == color and (tonumber(d.attackRollsThisTurn) or 0) == 0
            local bonus, sources = Combat.getAttackBonus(color, first)
            local text = table.concat(sources, ", ")
            local key = tostring(bonus) .. "|" .. text
            if shownBonus[color] ~= key then
                local counter = FS4.TableAPI.getPlayerCounter(color, "Ataque")
                if FS4.TableAPI.isValid(counter)
                   and pcall(function() counter.call("FS4_definirBonus", { bonus = bonus, fontes = text }) end) then
                    shownBonus[color] = key
                end
            end
        end
    end

    function Combat.refreshAttackCounters()
        FS4.TableAPI.withScanCache(refreshAttackCounters)
    end

    -- Item atacavel (Saco de Pancadas) na mesa de algum jogador: devolve a carta e o dono.
    -- Sala atacavel (Gus) em jogo: o dono e "ROOM"
    local function findItemInPlay(guid)
        if FS4.Rooms.isAttackable(guid) then return FS4.Rooms.getActiveRoomCard(), "ROOM" end
        local card = getObjectFromGUID(guid)
        local owner = FS4.TableAPI.isValid(card) and FS4.CardButtons.findCardOwner(card) or nil
        if FS4.Config.isValidPlayerColor(owner) then return card, owner end
        return nil, nil
    end

    -- Ha uma luta em andamento contra um alvo que continua na mesa?
    local function isFightOngoing()
        if not Combat.isActive() then return false end
        local c = Combat.getCurrent()
        if c.itemGuid then return findItemInPlay(c.itemGuid) ~= nil end
        if c.targetColor then return FS4.PlayerFights.isAlive(c.targetColor) end
        local kind, info = Combat.classifyMonsterSlot(c.slotId)
        return kind == "MONSTRO" and info.guid == c.monsterGuid
    end

    local function warnFightOngoing(color)
        FS4.Notifier.warnPlayer(color, "Combate em andamento", "Termine ou encerre a luta contra " ..
            tostring(Combat.getCurrent().monsterName) .. " antes de atacar outro monstro.")
        return false
    end

    -- O jogador atacado morreu ou saiu da mesa: a luta acaba
    function Combat.endIfPlayerGone()
        local c = Combat.getCurrent()
        if not Combat.isActive() or not c.targetColor or FS4.PlayerFights.isAlive(c.targetColor) then return false end
        Combat.endCombat("O jogador atacado morreu ou saiu")
        FS4.Stack.fizzleCombatRolls("O jogador atacado morreu ou saiu")
        return true
    end

    -- O item ou a Sala que estava sendo atacado saiu de jogo: a luta acaba
    function Combat.endIfTargetGone()
        if Combat.endIfPlayerGone() then return true end
        local c = Combat.getCurrent()
        if not Combat.isActive() or not c.itemGuid or findItemInPlay(c.itemGuid) then return false end
        Combat.endCombat(tostring(c.monsterName) .. " saiu de jogo")
        FS4.Stack.fizzleCombatRolls(tostring(c.monsterName) .. " saiu de jogo")
        return true
    end

    function Combat.hasAttackLeft(color)
        local d = FS4.State.data
        return (tonumber(d.attacksRemaining) or 0) > 0 or d.freeDeckAttacks or FS4.CombatPassives.hasUnlimitedAttacks(color)
    end

    -- Modificador de dado de UM monstro neste turno: do jogador, do proprio monstro, de todos e da Sala
    function Combat.getMonsterRollMod(color, guid)
        local d = FS4.State.data
        local mod = (tonumber((d.monsterRollModByColor or {})[color]) or 0)
            + (guid and tonumber((d.monsterRollModByGuid or {})[guid]) or 0)
            + (tonumber(d.monsterRollModAll) or 0)
        mod = mod + FS4.MonstersExtra.getMonstersRollMod(guid)
        if FS4.Rooms and FS4.Rooms.getMonsterRollMod then mod = mod + (tonumber((FS4.Rooms.getMonsterRollMod())) or 0) end
        return mod
    end

    -- Le o HP real do contador (bombas e ajustes manuais tambem mudam a vida do monstro)
    function Combat.syncMonsterHP()
        if not Combat.isActive() then return end
        local c = Combat.getCurrent()
        if c.targetColor then c.monsterHP = FS4.TableAPI.getLife(c.targetColor) return end
        local info = Combat.getMonsterInfo(c.slotId)
        if info and info.ocupado and info.guid == c.monsterGuid and tonumber(info.vida) then
            c.monsterHP = tonumber(info.vida)
        end
    end

    -- Ataque de um jogador como a luta usa: contador + bonus
    local function getPlayerAttack(color, isFirstRoll)
        local bonus, sources = Combat.getAttackBonus(color, isFirstRoll)
        return math.max(1, FS4.TableAPI.getAttack(color) + bonus), bonus, sources
    end

    -- Dado que o alvo exige agora. Item atacavel e jogador nao sao monstro: nada que fale de monstros vale para eles
    local function effectiveRollNeeded(c)
        local mod = 0
        if not c.itemGuid and not c.targetColor then
            local guid, hp = c.monsterGuid, tonumber(c.monsterHP) or 2
            mod = Combat.getMonsterRollMod(c.attackerColor, guid) + FS4.CombatPassives.getMonsterRollMod() + FS4.MonstersExtra.getOwnMod(guid, hp, "roll")
        end
        return math.min(6, math.max(1, (tonumber(c.rollNeeded) or 4) + mod))
    end

    -- Dano que o alvo causa no erro. roll = nil mostra o valor sem os efeitos que dependem do dado
    local function effectiveMonsterAtk(c, roll)
        local atk, guid = tonumber(c.monsterAtk) or 1, c.monsterGuid
        if c.itemGuid then return atk end
        if guid then atk = tonumber(FS4.MonsterSlotEffects.getSetAttack(guid)) or atk end -- Hemoptise
        if c.targetColor then
            atk = getPlayerAttack(c.targetColor, false)
            return roll and (FS4.CombatPassives.modifyCombatDamageDealt(c.targetColor, roll, atk)) or atk
        end
        atk = math.max(0, atk + FS4.MonstersExtra.getOwnMod(guid, tonumber(c.monsterHP) or 2, "atk"))
        if FS4.Rooms and FS4.Rooms.getMonsterAttackBonus then
            atk = atk + math.max(0, tonumber((FS4.Rooms.getMonsterAttackBonus())) or 0)
        end
        atk = atk + FS4.CombatPassives.getMonsterAttackBonus() + FS4.MonstersExtra.getMonstersAtkMod(guid)
        return FS4.MonstersExtra.changeDamageByRoll(guid, roll, atk)
    end

    -- Dado e ataque do alvo como a luta vai usar (barra de combate)
    function Combat.getShownStats(c)
        return effectiveRollNeeded(c), effectiveMonsterAtk(c, nil)
    end

    -- Gasta o ataque do turno e avisa as cartas que reagem a declaracao
    -- guid = monstro atacado; nil se foi um item, uma Sala ou um jogador
    -- fromDeck = o ataque foi ao topo do baralho (com a Chave de ouro, nao gasta)
    local function commitAttack(attackerColor, guid, fromDeck)
        FS4.State.data.phase = "COMBATE"
        if FS4.State.data.activeColor == attackerColor then
            for _, guid in ipairs(FS4.State.data.mustAttackGuids or {}) do
                if guid == Combat.getCurrent().monsterGuid then FS4.State.data.mustAttackGuids = nil break end
            end
            FS4.State.data.attacksDeclaredThisTurn = (FS4.State.data.attacksDeclaredThisTurn or 0) + 1
            if (FS4.State.data.mandatoryAttacksRemaining or 0) > 0 then
                FS4.State.data.mandatoryAttacksRemaining = FS4.State.data.mandatoryAttacksRemaining - 1
            end
            local target = Combat.getCurrent().targetColor
            if target then FS4.PlayerFights.onPlayerAttacked(target) end
            if (FS4.State.data.attacksRemaining or 0) > 0 and not (fromDeck and FS4.State.data.freeDeckAttacks)
               and not FS4.CombatPassives.hasUnlimitedAttacks(attackerColor) then
                FS4.State.data.attacksRemaining = FS4.State.data.attacksRemaining - 1
            end
            if FS4.Rooms and FS4.Rooms.onAttackDeclared then FS4.Rooms.onAttackDeclared() end
        end
        if FS4.State.data.peekedAttack == attackerColor then FS4.State.data.peekedAttack = nil end
        FS4.CombatPassives.onDeclareAttack(attackerColor)
        FS4.TurnEffects.onAttackDeclared(guid)
        if not fromDeck then FS4.MonstersExtra.onAnyAttackDeclared(attackerColor) end -- no topo, ja reagiu antes de revelar
        FS4.GroupFights.onAttackDeclared(attackerColor, guid)
    end

    function Combat.startItemAttack(guid, attackerColor)
        if not FS4.Config.isValidPlayerColor(attackerColor) or attackerColor ~= FS4.State.data.activeColor then
            FS4.Notifier.warnPlayer(attackerColor, "Nao e sua vez", "So o jogador da vez pode declarar um ataque.")
            return false
        end
        local _, owner = findItemInPlay(guid)
        local db = FS4.Characters.getAttackStats(guid) or FS4.CardsDB and FS4.CardsDB[FS4.CardEngine.ruleGuid(guid)] or nil
        if not owner or not db then
            FS4.Notifier.warnPlayer(attackerColor, "Item fora da mesa", "O item precisa estar na mesa de um jogador para ser atacado.")
            return false
        end
        if FS4.TurnEngine.warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        if Combat.owesReservedAttack(attackerColor) or FS4.GroupFights.blocksNewAttack(attackerColor) then return false end
        if FS4.GroupFights.owesForcedAttack(attackerColor, guid) or not FS4.Rooms.allowsAttack(attackerColor) then return false end

        local hp = math.max(0, (tonumber(db.vida) or 1) - (tonumber((FS4.State.data.itemDamage or {})[guid]) or 0))
        FS4.State.data.combat = {
            active = true,
            itemGuid = guid,
            itemOwner = owner,
            attackerColor = attackerColor,
            monsterName = db.nome,
            monsterHP = hp,
            rollNeeded = tonumber(db.rolagem) or 4,
            monsterAtk = tonumber(db.ataque) or 1,
            monsterSouls = 0
        }
        FS4.Rooms.payAttackTax(attackerColor)
        commitAttack(attackerColor)
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = FS4.Config.getPlayerLabel(attackerColor) .. " declarou ataque em " .. tostring(db.nome) .. " (" .. tostring(db.rolagem) .. "+)",
            reason = "Motivo: " .. (owner == "ROOM" and "Sala que pode ser atacada" or "Item de " .. FS4.Config.getPlayerLabel(owner) .. " que pode ser atacado") .. " | HP: " .. tostring(hp) ..
                     " | ATK: " .. tostring(db.ataque) .. ". Clique em 'Rolar Ataque' quando estiver pronto.",
            color = attackerColor
        })
        if owner == "ROOM" then FS4.Rooms.onRoomAttacked(db.nome) end
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- Atacar outro jogador (11e_player_fights.lua diz quem pode ser atacado e com que dado)
    function Combat.startPlayerAttack(targetColor, attackerColor)
        if not FS4.Config.isValidPlayerColor(attackerColor) or attackerColor ~= FS4.State.data.activeColor then
            FS4.Notifier.warnPlayer(attackerColor, "Nao e sua vez", "So o jogador da vez pode declarar um ataque.")
            return false
        end
        if FS4.TurnEngine.warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        local roll = FS4.PlayerFights.getRoll(attackerColor, targetColor)
        if not roll then
            FS4.Notifier.warnPlayer(attackerColor, "Nao pode atacar este jogador", "Nenhuma carta em jogo permite, ou um dos dois esta morto.")
            return false
        end
        if not FS4.PlayerFights.hasAttackLeft(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Sem ataques", "Voce ja usou os ataques deste turno.")
            return false
        end
        if Combat.owesReservedAttack(attackerColor, targetColor) or FS4.GroupFights.blocksNewAttack(attackerColor) then return false end
        if not FS4.PlayerFights.isOwed(targetColor) and FS4.GroupFights.owesForcedAttack(attackerColor) then return false end
        if not FS4.Rooms.allowsAttack(attackerColor) then return false end

        local name = FS4.Config.getPlayerLabel(targetColor)
        local c = {
            active = true,
            targetColor = targetColor,
            attackerColor = attackerColor,
            monsterName = name,
            monsterHP = FS4.TableAPI.getLife(targetColor),
            rollNeeded = roll,
            monsterSouls = 0
        }
        FS4.State.data.combat = c
        FS4.Rooms.payAttackTax(attackerColor)
        commitAttack(attackerColor)
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = FS4.Config.getPlayerLabel(attackerColor) .. " declarou ataque em " .. name .. " (" .. tostring(roll) .. "+)",
            reason = "Motivo: Uma carta em jogo permite atacar jogadores | Vida: " .. tostring(c.monsterHP) .. " | ATK: " .. tostring(effectiveMonsterAtk(c)) ..
                     ". Clique em 'Rolar Ataque' quando estiver pronto.",
            color = attackerColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- Item atacavel sem HP: destruido, e a recompensa sai em onCardDestroyed. killer = quem deu o golpe final
    local function handleItemDefeated(c, killer)
        Combat.endCombat(tostring(c.monsterName) .. " derrotado", true)
        if FS4.Stack and FS4.Stack.fizzleCombatRolls then
            FS4.Stack.fizzleCombatRolls(tostring(c.monsterName) .. " foi destruido em combate")
        end
        local card, owner = findItemInPlay(c.itemGuid)
        if not card then return end
        if owner == "ROOM" then return FS4.Rooms.onRoomKilled(c.itemGuid, killer) end
        if FS4.Characters.onDefeated(c, owner) then return end
        if (FS4.State.data.eternalItemsThisTurn or {})[owner] then return end -- Eterno nao morre
        FS4.TableAPI.discardCard(card, "TREASURE", false)
        FS4.CardEngine.onCardDestroyed(c.itemGuid, owner, c.monsterName)
        FS4.Notifier.notify({
            category = "MORTE",
            title = tostring(c.monsterName) .. " DESTRUIDO!",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(c.attackerColor) .. " derrotou o item de " .. FS4.Config.getPlayerLabel(owner) .. ".",
            color = c.attackerColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Aplica dano ao alvo da luta. Devolve o mesmo formato do contador de monstro, ou nil
    local function damageTarget(c, dmg)
        if c.itemGuid then
            local before = tonumber(c.monsterHP) or 1
            local after = math.max(0, before - dmg)
            local d = FS4.State.data
            d.itemDamage = d.itemDamage or {}
            d.itemDamage[c.itemGuid] = (tonumber(d.itemDamage[c.itemGuid]) or 0) + before - after
            return { ok = true, vidaAntes = before, vidaDepois = after, morreu = after <= 0 }
        end
        local slot = FS4.Config.MONSTER_SLOTS[c.slotId]
        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
        if not FS4.TableAPI.isValid(counter) then return nil end
        local ok, res = pcall(function()
            return counter.call("FS4_causarDanoMonstro", { dano = dmg, atacante = c.attackerColor })
        end)
        return ok and type(res) == "table" and res.ok and res or nil
    end

    -- ------------------------------------------------------------------------
    -- DANO EM MONSTRO: toda fonte (ataque, bomba, area, clique direito) passa por aqui
    -- hit e so dados, para poder esperar na Pilha a rolagem de O Duque das Moscas:
    --   slotId, amount (99 = efeito que mata: nao e dano), color, source, name
    --   inFight = e golpe da luta (recompensa de quem ataca)
    --   silent = sem aviso proprio (dano em area avisa uma vez so); combat = { roll, needed, note } quando vem do ataque
    -- Devolve o resultado do contador, ou { pending = true } se o dano ficou esperando a rolagem
    -- ------------------------------------------------------------------------
    local KILL = 99

    local function fightingThis(hit, guid)
        local c = Combat.getCurrent()
        return Combat.isActive() and c.slotId == hit.slotId and c.monsterGuid == guid
    end

    local function afterCombatHit(hit, res)
        local c = Combat.getCurrent()
        local color, k = hit.color, hit.combat
        c.monsterHP = res.vidaDepois
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = "ACERTO (" .. tostring(k.roll) .. " vs " .. tostring(k.needed) .. "+) • -" .. tostring(hit.amount) .. " HP",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " acertou " .. tostring(c.monsterName) .. k.note ..
                     " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
            color = color
        })

        if c.itemGuid then
            if res.morreu then
                handleItemDefeated(c, color)
            elseif FS4.HUD and FS4.HUD.refreshAll then
                FS4.HUD.refreshAll()
            end
        elseif res.morreu then
            Combat.handleMonsterDefeated(c, res.guid, res.stats, color, k.roll)
        elseif FS4.HUD and FS4.HUD.refreshAll then
            FS4.HUD.refreshAll()
        end
        FS4.CombatPassives.onCombatDamageDealt(color, c.slotId, nil, k.roll)
    end

    local function afterEffectHit(hit, res)
        local shown = hit.amount
        if not hit.silent then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = tostring(hit.source) .. ": -" .. tostring(shown) .. " HP em " .. tostring(hit.name),
                reason = "Motivo: Dano de " .. tostring(hit.source) .. " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                color = hit.color
            })
        end
        if fightingThis(hit, res.guid) then Combat.getCurrent().monsterHP = res.vidaDepois end
        if res.morreu then
            local c = hit.inFight and fightingThis(hit, res.guid) and Combat.getCurrent() or nil
            Combat.handleMonsterDefeated({ slotId = hit.slotId, attackerColor = c and c.attackerColor or hit.color, monsterGuid = res.guid, monsterName = c and c.monsterName or hit.name }, res.guid, res.stats, hit.color)
        end
        if FS4.HUD and FS4.HUD.refreshCombat then FS4.HUD.refreshCombat() end
    end

    -- O monstro continua vivo no slot e, se o dano e da luta, ela continua? Devolve os dados dele
    function Combat.stillThere(slotId, guid, hit)
        local info = Combat.getMonsterInfo(slotId)
        local alive = info and info.ocupado and info.guid == guid and (tonumber(info.vida) or 0) > 0
        if not alive or (hit and hit.combat and not fightingThis(hit, guid)) then return nil end
        return info
    end

    local function applyHit(hit)
        if not hit.itemGuid and hit.amount > 0 and hit.amount < KILL then
            local info = Combat.getMonsterInfo(hit.slotId)
            if info and info.guid and FS4.Damage.preventsNext("preventNextMonster", info.guid, Combat.monsterNameOf(info), hit.amount, hit.source or FS4.Config.getPlayerLabel(hit.color)) then return { prevented = true } end
            if info and info.guid then
                hit.amount = FS4.MonsterSlotEffects.monsterDamage(info.guid, hit.amount, Combat.monsterNameOf(info))
                if hit.amount <= 0 then return { prevented = true } end
            end
        end
        local res = damageTarget(hit.itemGuid and Combat.getCurrent() or { slotId = hit.slotId, attackerColor = hit.color }, hit.amount)
        if not res then return nil end
        local dealer = hit.combat and hit.color or FS4.PlayerFights.getCredit(hit.color, hit.source, "dealDamage") -- nil: a fonte e um monstro ou Sala
        FS4.CombatPassives.onDamageDealt(dealer, hit.amount)
        if dealer and not hit.itemGuid and hit.amount > 0 and hit.amount < KILL then FS4.Rooms.onMonsterDamaged(dealer) end
        if hit.combat then afterCombatHit(hit, res) else afterEffectHit(hit, res) end
        if not hit.itemGuid and hit.amount > 0 and hit.amount < KILL then
            FS4.MonsterEffects.onDamageTaken({ guid = res.guid, name = hit.name, amount = hit.amount, dealer = dealer, combat = hit.combat ~= nil,
                roll = hit.combat and hit.combat.roll, died = res.morreu and not Combat.stillThere(hit.slotId, res.guid) })
        end
        FS4.MonstersExtra.onDamaged(hit.slotId, res)
        return res
    end

    function Combat.hitMonster(hit)
        if not hit.itemGuid and (tonumber(hit.amount) or 0) > 0 and hit.amount < KILL then
            local info = Combat.getMonsterInfo(hit.slotId)
            if info and info.ocupado and FS4.GroupFights.askScourge(hit, info, Combat.monsterNameOf(info)) then return { pending = true } end
            if info and info.ocupado and FS4.MonstersExtra.askToPreventDamage(hit, info) then return { pending = true } end
        end
        return applyHit(hit)
    end

    -- Dano que esperou outra coisa se resolver (votacao de O Acoite, dado de O Duque das Moscas).
    -- Nao acontece se o monstro saiu de jogo ou se a luta do golpe acabou
    function Combat.applyDelayedHit(hit, guid)
        if Combat.stillThere(hit.slotId, guid, hit) then return applyHit(hit) end
    end

    -- Cura parcial, sem passar da vida maxima
    function Combat.healMonster(slotId, amount, source)
        local info = Combat.getMonsterInfo(slotId)
        if not info or (tonumber(info.vida) or 0) <= 0 then return false end -- ja morreu
        local counter = getObjectFromGUID(FS4.Config.MONSTER_SLOTS[slotId].counterGuid)
        if not FS4.TableAPI.isValid(counter) then return false end
        local ok, res = pcall(function() return counter.call("FS4_curarMonstro", { quanto = amount }) end)
        if not ok or type(res) ~= "table" or not res.curado then return false end
        Combat.syncMonsterHP()
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = source .. ": curou " .. tostring(res.para - res.de) .. " de vida",
            reason = "Motivo: " .. source .. " (HP: " .. tostring(res.de) .. " -> " .. tostring(res.para) .. ").",
            color = FS4.State.data.activeColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- Ele pode atacar este monstro agora? Senao avisa, ou abre a pergunta que vem antes do ataque
    local function mayAttackMonster(slotId, attackerColor, guid, monsterName, topDeckTurn, answered)
        -- O monstro do topo chegou depois de a vez passar: fica no slot, sem luta
        if topDeckTurn and topDeckTurn ~= FS4.State.data.turnNumber then return false end
        if FS4.TurnEngine.warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        if not topDeckTurn and (Combat.owesReservedAttack(attackerColor) or FS4.GroupFights.blocksNewAttack(attackerColor)) then return false end
        if not FS4.MonstersExtra.canBeAttacked(guid) then
            -- Livro de regras: revelado por um ataque ao topo, ele fica no slot e o ataque (ja declarado) e cancelado
            if topDeckTurn then Combat.cancelDeckAttack(attackerColor, guid) end
            FS4.Notifier.warnPlayer(attackerColor, tostring(monsterName) .. " nao pode ser atacado",
                topDeckTurn and "O ataque ao topo do baralho foi cancelado." or "Escolha outro monstro ou o topo do baralho.")
            return false
        end
        if topDeckTurn then
            if not answered and FS4.Rooms.offerCancelDeckAttack(attackerColor, slotId, guid, monsterName, topDeckTurn) then return false end
        else
            if not answered and FS4.GroupFights.owesForcedAttack(attackerColor, guid) then return false end
            if not FS4.Rooms.allowsAttack(attackerColor) then return false end
            if not answered and FS4.GroupFights.offerRedirect(attackerColor, slotId, guid, monsterName) then return false end
        end
        return true
    end

    -- topDeckTurn: turno em que o ataque ao topo do baralho foi declarado (nil = ataque direto ao slot)
    -- answered: a janela sobre este ataque ja foi respondida (Intervencao Divina, Sobra de Olho da Mamae)
    function Combat.startAttack(slotId, attackerColor, topDeckTurn, answered)
        if not FS4.Config.isValidPlayerColor(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Cor invalida", "Sente em uma cor de jogador para atacar.")
            return false
        end

        local kind, info, monsterName = Combat.classifyMonsterSlot(slotId)
        if kind == "VAZIO" then
            FS4.Notifier.warnPlayer(attackerColor, "Slot " .. tostring(slotId) .. " vazio", "Revele um monstro neste slot primeiro.")
            return false
        end
        if kind == "MALDICAO" or kind == "EVENTO" then
            -- Livro de regras: o ataque foi declarado contra o baralho, entao foi usado, mesmo sem monstro para enfrentar
            if topDeckTurn and topDeckTurn == FS4.State.data.turnNumber then Combat.cancelDeckAttack(attackerColor) end
            if kind == "EVENTO" then return FS4.MonsterEvents.resolve(slotId, attackerColor) end
            return Combat.openCurseTargetPicker(slotId, attackerColor)
        end

        if not mayAttackMonster(slotId, attackerColor, info.guid, monsterName, topDeckTurn, answered) then return false end

        local stats = info.stats
        local vidaAtual = tonumber(info.vida) or tonumber(stats.vida) or 1
        local rollNeeded = tonumber(stats.rolagem) or 4
        -- O banco revisado manda: a tabela do script base nao tem o ATK 0 de alguns monstros
        local cardDb = info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] or nil
        local dbAtk = cardDb and tonumber(cardDb.ataque) or nil
        if stats.especial then dbAtk = nil end -- Cavaleiros/A Fera: o ATK depende da face
        local monsterAtk = dbAtk or tonumber(stats.ataque) or 1
        local monsterSouls = tonumber(stats.almas) or 0

        FS4.State.data.combat = {
            active = true,
            slotId = slotId,
            attackerColor = attackerColor,
            monsterGuid = info.guid,
            monsterName = monsterName,
            monsterHP = vidaAtual,
            rollNeeded = rollNeeded,
            monsterAtk = monsterAtk,
            monsterSouls = monsterSouls
        }
        if not topDeckTurn then FS4.Rooms.payAttackTax(attackerColor) end -- no topo, ja pagou ao declarar
        commitAttack(attackerColor, info.guid, topDeckTurn ~= nil)
        if FS4.MonstersExtra and FS4.MonstersExtra.onDeclareAttack and info and info.guid then
            FS4.MonstersExtra.onDeclareAttack(info.guid, attackerColor)
        end
        if Combat.isActive() then FS4.GroupFights.onMonsterAttacked(info.guid, attackerColor) end

        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = attackerLabel .. " declarou ataque em " .. monsterName .. " (" .. tostring(rollNeeded) .. "+)",
            reason = "Motivo: Intencao de ataque declarada no Slot " .. tostring(slotId) ..
                     " | HP: " .. tostring(vidaAtual) ..
                     " | Rolagem: " .. tostring(rollNeeded) .. "+" ..
                     " | ATK: " .. tostring(monsterAtk) ..
                     (monsterSouls > 0 and (" | Almas: " .. tostring(monsterSouls)) or "") ..
                     ". Clique em 'Rolar Ataque' ou use o Lancador de Dados quando estiver pronto.",
            color = attackerColor
        })

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        -- Triggers ao declarar ataque no monstro (ex: Orgulho: escolhe jogador para descartar 2 loots)
        FS4.MonsterEffects.run("onAttackDeclared", { guid = info.guid, name = monsterName })
        return true
    end

    -- Ataque ao topo cancelado depois de declarado: conta como feito, e a carta revelada fica no slot
    function Combat.cancelDeckAttack(attackerColor, monsterGuid)
        commitAttack(attackerColor, monsterGuid, true)
        FS4.State.data.phase = "ACAO"
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- declaredTurn: turno em que o jogador abriu a escolha do slot (nil = agora)
    function Combat.attackTopDeck(attackerColor, coverSlotId, declaredTurn)
        if not FS4.Config.isValidPlayerColor(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Cor invalida", "Sente em uma cor de jogador para atacar.")
            return false
        end

        local turn = FS4.State.data.turnNumber
        if declaredTurn and declaredTurn ~= turn then
            FS4.Notifier.warnPlayer(attackerColor, "Ataque cancelado", "O turno em que voce atacou o topo ja acabou.")
            return false
        end
        if FS4.TurnEngine.warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        if FS4.GroupFights.blocksNewAttack(attackerColor) then return false end
        if Combat.owesReservedAttack(attackerColor, "DECK") then return false end
        if (tonumber(FS4.State.data.mustAttackDeck) or 0) == 0 and FS4.GroupFights.owesForcedAttack(attackerColor) then return false end

        if not FS4.Rooms.allowsAttack(attackerColor) then return false end

        -- Usa um slot aberto e vazio; se todos estiverem ocupados, o jogador escolhe qual cobrir
        local slotId = nil
        local options = FS4.MonsterSlots.options({ kind = "attackTopCoverSlot", turn = turn })
        for _, opt in ipairs(options) do
            if opt.slotId == coverSlotId or (not coverSlotId and FS4.MonsterSlots.isEmpty(opt.slotId)) then slotId = opt.slotId break end
        end
        if not slotId then
            if #options == 0 then
                FS4.Notifier.warnPlayer(attackerColor, "Sem slot livre", "Termine o combate atual antes de atacar o topo.")
                return false
            end
            if #options > 1 then
                return FS4.CardEngine.openChoiceModal(attackerColor, "Atacar o Topo", options)
            end
            slotId = options[1].slotId
        end

        FS4.Rooms.payAttackTax(attackerColor)
        FS4.State.data.peekedAttack = nil
        FS4.State.data.deckAttackedThisTurn = true
        FS4.MonstersExtra.onAnyAttackDeclared(attackerColor)
        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        FS4.MonsterSlots.draw(slotId, function(card, realSlot)
            if not FS4.TableAPI.isValid(card) then return end
            -- Atacar o baralho cumpre a obrigacao, seja qual for a carta revelada
            if FS4.State.data.turnNumber == turn then Combat.spendDeckAttack() end

            FS4.Notifier.notify({
                category = "MONSTRO",
                title = attackerLabel .. " revelou do Topo de Monstros (Slot " .. tostring(realSlot) .. ")",
                reason = "Motivo: Carta revelada do topo do baralho de Monstros no Slot " .. tostring(realSlot) .. ".",
                color = attackerColor
            })

            Wait.time(function()
                Combat.startAttack(realSlot, attackerColor, turn)
            end, 1.15)
        end)

        return true
    end

    -- ------------------------------------------------------------------------
    -- JOGADORES QUE ATACAM JUNTO (Gus, Irmas Vis, Ultra Greed, Rivalidade): depois de cada jogada de ataque do jogador ativo, cada um deles
    -- faz a sua, na ordem de turno. Ficam na propria luta (c.helpers), entao somem com ela e vao no save.
    -- ------------------------------------------------------------------------
    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end

    -- Os outros jogadores, a partir da esquerda de quem ataca
    local function playersAfter(color)
        local players, start, list = FS4.State.data.activePlayers or {}, 0, {}
        for i, c in ipairs(players) do if c == color then start = i end end
        for i = 1, #players do
            local c = players[(start + i - 1) % #players + 1]
            if c ~= color then table.insert(list, c) end
        end
        return list
    end

    Combat.playersAfter = playersAfter

    -- source = a carta que manda atacar junto. Duas cartas no mesmo jogador sao duas jogadas por rodada
    function Combat.addHelper(color, source)
        local c = Combat.getCurrent()
        -- O proprio jogador atacado nao se ataca
        if not Combat.isActive() or color == c.attackerColor or color == c.targetColor then return false end
        local key = color .. ":" .. tostring(source)
        c.helpers, c.helperSources = c.helpers or {}, c.helperSources or {}
        if c.helperSources[key] then return false end
        c.helperSources[key] = true
        table.insert(c.helpers, color)
        return true
    end

    -- Cada jogador que nao ataca rola: minRoll ou mais = ataca junto ate a luta acabar
    function Combat.askHelpers(name, minRoll)
        local list = playersAfter(Combat.getCurrent().attackerColor)
        for i = #list, 1, -1 do -- a Pilha resolve de cima para baixo: o primeiro na ordem de turno fica no topo
            if isAlive(list[i]) then
                FS4.Stack.push({
                    type = "ROLAGEM",
                    ownerColor = list[i],
                    title = name .. " (d6)",
                    details = "Motivo: " .. FS4.Config.getPlayerLabel(list[i]) .. " rola: com " .. tostring(minRoll) .. " ou mais, deve atacar junto.",
                    rollBase = math.random(1, 6),
                    rollMod = 0,
                    rollSource = "CARD_ROLL",
                    rollTable = {
                        { min = 1, max = minRoll - 1, kind = "reminder", desc = "Nao ataca junto." },
                        { min = minRoll, max = 6, kind = "joinAttack" }
                    },
                    cardName = name,
                    fightRoll = "join"
                })
            end
        end
    end

    local pushAttackRoll

    -- Rola o ataque do proximo da fila. false = ninguem mais nesta rodada
    local function nextHelperRoll()
        local c = Combat.getCurrent()
        if FS4.GroupFights.isVoting() then return false end
        for _, it in ipairs(FS4.Stack.getItems()) do if it.monsterRoll or it.fightRoll then return false end end
        while c.helperQueue and c.helperQueue[1] do
            local color = table.remove(c.helperQueue, 1)
            if isAlive(color) then
                pushAttackRoll(c, color, true)
                return true
            end
        end
        return false
    end

    -- O dano da jogada anterior ficou esperando (dado do Duque das Moscas, votacao de O Acoite) e ja se resolveu
    function Combat.continueHelpers()
        if Combat.isActive() then nextHelperRoll() end
    end

    -- ------------------------------------------------------------------------
    -- ROLAR DADO DE ATAQUE (EMPURRA DIRETO PARA A PILHA COM PASSIVOS/PENALIDADES)
    -- ------------------------------------------------------------------------
    function Combat.rollAttackDie(clickedByColor)
        if not Combat.isActive() then
            FS4.Notifier.warnPlayer(clickedByColor, "Sem combate ativo", "Clique em 'Atacar' abaixo de um Monstro primeiro.")
            return false
        end

        if Combat.endIfTargetGone() then return false end
        if FS4.GroupFights.blocksAttackRoll(clickedByColor) or not Combat.isActive() then return false end

        local c = Combat.getCurrent()
        local rollerColor = c.attackerColor or clickedByColor

        local top = FS4.Stack.peek()
        if top and top.type == "ROLAGEM" and FS4.Stack.count() == 1 and FS4.Stack.isAutoResolving() then
            FS4.Stack.resolveTop(rollerColor)
            Wait.time(function()
                if Combat.isActive() then
                    Combat.rollAttackDie(rollerColor)
                end
            end, 0.15)
            return true
        end

        -- Uma rolagem de ataque por vez: o clique duplo colocava dois ataques na Pilha
        for _, it in ipairs(FS4.Stack.getItems()) do
            if it.fightRoll then
                FS4.Notifier.warnPlayer(clickedByColor, "Outros jogadores rolando", "Resolva a rolagem de " .. FS4.Config.getPlayerLabel(it.ownerColor) .. " antes de atacar de novo.")
                return false
            elseif it.rollSource == "COMBATE" then
                FS4.Notifier.warnPlayer(clickedByColor, "Ataque ja rolado", "Resolva a rolagem que esta na Pilha antes de rolar de novo.")
                return false
            elseif it.monsterRoll then
                FS4.Notifier.warnPlayer(clickedByColor, "Habilidade do monstro na Pilha", "Resolva a rolagem de " .. tostring(it.title) .. " antes de atacar de novo.")
                return false
            end
        end

        if nextHelperRoll() then return true end
        pushAttackRoll(c, rollerColor, false)
        return true
    end

    pushAttackRoll = function(c, rollerColor, isHelper)
        local d6 = math.random(1, 6)
        local passiveBonus, bonusSources = 0, {}
        if FS4.CardEngine and FS4.CardEngine.getCombatRollBonus then
            passiveBonus, bonusSources = FS4.CardEngine.getCombatRollBonus(rollerColor)
        end

        for _, b in ipairs(FS4.CombatPassives.getAttackRollBonuses(rollerColor)) do
            passiveBonus = passiveBonus + b[1]
            table.insert(bonusSources, b[2] .. " (+" .. tostring(b[1]) .. ")")
        end

        -- So a proxima jogada: do jogador ativo (Mordizita -1, Minhoca Redonda +1) ou de qualquer um (Multi-Cerebro -2)
        local nextMod = FS4.MonsterEffects.takeNextAttackRollMod(isHelper)
        if nextMod ~= 0 then
            passiveBonus = passiveBonus + nextMod
            table.insert(bonusSources, "Efeito de monstro (" .. (nextMod > 0 and "+" or "") .. tostring(nextMod) .. ")")
        end

        local tempRollBonus = (FS4.State.data.tempRollBonusByColor and tonumber(FS4.State.data.tempRollBonusByColor[rollerColor])) or 0
        if tempRollBonus ~= 0 then
            passiveBonus = passiveBonus + tempRollBonus
            table.insert(bonusSources, "Bonus temporario (" .. (tempRollBonus > 0 and "+" or "") .. tostring(tempRollBonus) .. ")")
        end

        Combat.syncMonsterHP()
        local rollNeeded = effectiveRollNeeded(c)
        local bonusNote = (#bonusSources > 0) and (" | Modificadores: " .. table.concat(bonusSources, ", ")) or ""

        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = rollerColor,
            title = "Ataque (" .. tostring(rollNeeded) .. "+)",
            details = "Motivo: Rolagem de ataque de " .. FS4.Config.getPlayerLabel(rollerColor) ..
                      " contra " .. tostring(c.monsterName) ..
                      " (d6 = " .. tostring(d6) .. ", precisa " .. tostring(rollNeeded) .. "+)" ..
                      bonusNote .. ". Aplique +1/-1/Rerolar ou Pause para responder.",
            rollBase = d6,
            rollMod = passiveBonus,
            rollSource = "COMBATE",
            combatSlotId = c.slotId,
            fightRoll = isHelper and "helper" or nil
        })
    end

    -- ------------------------------------------------------------------------
    -- RESOLUCAO DA ROLAGEM DE COMBATE QUANDO SAI DO TOPO DA PILHA
    -- ------------------------------------------------------------------------
    local resolveAttackRoll

    function Combat.onRollResolved(stackItem, finalVal)
        if not Combat.isActive() then return end
        local c = Combat.getCurrent()
        local isAttackRoll = (stackItem.rollSource == "COMBATE")
            or (stackItem.combatSlotId ~= nil)
            or (stackItem.ownerColor == c.attackerColor and stackItem.rollSource == "JOGADOR")
        if not isAttackRoll then
            if stackItem.monsterRoll then Combat.continueHelpers() end
            return
        end
        if Combat.endIfTargetGone() then return end

        local isHelper = stackItem.fightRoll == "helper"
        -- Quem morreu com a rolagem na Pilha nao ataca mais
        if not isHelper or isAlive(stackItem.ownerColor) then
            resolveAttackRoll(c, stackItem, finalVal, isHelper and stackItem.ownerColor or c.attackerColor, isHelper)
        end
        if not Combat.isActive() or Combat.getCurrent() ~= c then return end
        if not isHelper and c.helpers then
            c.helperQueue = {}
            for _, h in ipairs(playersAfter(c.attackerColor)) do
                for _, joined in ipairs(c.helpers) do if joined == h then table.insert(c.helperQueue, h) end end
            end
        end
        nextHelperRoll()
    end

    -- O ataque acertou o jogador atacado. Quem morre encerra a luta em openDeathAssistant
    local function hitPlayer(c, dealer, amount, roll, needed, note)
        local victim, who = c.targetColor, FS4.Config.getPlayerLabel(dealer)
        local dmg, immuneBy = FS4.CombatPassives.modifyCombatDamageTaken(victim, roll, amount)
        if dmg > 0 then dmg = FS4.CardEngine.consumeDamagePrevention(victim, dmg, who) end
        local counter = FS4.TableAPI.getPlayerCounter(victim, "Vida")
        local res = nil
        if dmg > 0 and FS4.TableAPI.isValid(counter) then
            local ok, r = pcall(FS4.PlayerFights.withKiller, dealer, function() return counter.call("FS4_causarDanoJogador", { dano = dmg }) end)
            if ok and type(r) == "table" and r.ok then res = r end
        end
        if not res then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "ACERTO (" .. tostring(roll) .. " vs " .. tostring(needed) .. "+) • sem dano em " .. c.monsterName,
                reason = "Motivo: " .. (immuneBy and (immuneBy .. " evita o dano de combate em rolagens de " .. tostring(roll)) or "O dano foi prevenido") .. ".",
                color = victim
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            return
        end
        c.monsterHP = FS4.TableAPI.getLife(victim)
        FS4.Notifier.notify({
            category = "MORTE",
            title = "ACERTO (" .. tostring(roll) .. " vs " .. tostring(needed) .. "+) • " .. c.monsterName .. " -" .. tostring(dmg) .. " Vida",
            reason = "Motivo: " .. who .. " acertou " .. c.monsterName .. note .. " (Vida: " .. tostring(res.vidaAntes) .. " -> " .. tostring(c.monsterHP) .. ").",
            color = dealer
        })
        FS4.CardEngine.onPlayerTookDamage(victim, dmg)
        FS4.CombatPassives.onDamageDealt(dealer, dmg)
        FS4.CombatPassives.onCombatDamageDealt(dealer, nil, victim, roll)
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Acerto: o jogador causa o dano de combate dele no alvo
    local function playerStrikes(c, attackerColor, finalVal, rollNeeded, isFirstRollOfTurn)
        local baseAtk, atkBonus, atkSources = getPlayerAttack(attackerColor, isFirstRollOfTurn)
        local playerAtk, dmgNotes = FS4.CombatPassives.modifyCombatDamageDealt(attackerColor, finalVal, baseAtk)
        local extraDmgNote = (atkBonus ~= 0)
            and (" [" .. (atkBonus > 0 and "+" or "") .. tostring(atkBonus) .. " ATK: " .. table.concat(atkSources, ", ") .. "]") or ""
        if #dmgNotes > 0 then extraDmgNote = extraDmgNote .. " [" .. table.concat(dmgNotes, ", ") .. "]" end

        if c.targetColor then return hitPlayer(c, attackerColor, playerAtk, finalVal, rollNeeded, extraDmgNote) end
        Combat.hitMonster({ slotId = c.slotId, itemGuid = c.itemGuid, amount = playerAtk, color = attackerColor, name = c.monsterName,
            combat = { roll = finalVal, needed = rollNeeded, note = extraDmgNote } })
    end

    -- Erro: o alvo causa o dano de combate dele no jogador (respeitando Peso Morto em 1, Campeoes Sombrios e escudos)
    local function targetStrikes(c, attackerColor, finalVal, rollNeeded, isHelper)
        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        local monsterAtk, immuneBy = FS4.CombatPassives.modifyCombatDamageTaken(attackerColor, finalVal, effectiveMonsterAtk(c, finalVal))
        -- Hornfel: o dano de combate no jogador ativo e prevenido antes de qualquer escudo
        local redirected = not isHelper and monsterAtk > 0 and FS4.MonstersExtra.redirectsDamage(c)
        if redirected then monsterAtk = 0 end
        local rawMonsterAtk = monsterAtk
        if monsterAtk > 0 and FS4.CardEngine and FS4.CardEngine.consumeDamagePrevention then
            monsterAtk = FS4.CardEngine.consumeDamagePrevention(attackerColor, monsterAtk, tostring(c.monsterName))
        end
        local vidaCounter = FS4.TableAPI.getPlayerCounter(attackerColor, "Vida")
        local ok, res = false, nil
        if FS4.TableAPI.isValid(vidaCounter) and monsterAtk > 0 then
            ok, res = pcall(FS4.PlayerFights.withKiller, c.targetColor, function()
                return vidaCounter.call("FS4_causarDanoJogador", { dano = monsterAtk })
            end)
        end

        if ok and type(res) == "table" and res.ok then
            FS4.Notifier.notify({
                category = "MORTE",
                title = "ERRO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+) • " .. attackerLabel .. " -" .. tostring(monsterAtk) .. " Vida",
                reason = "Motivo: " .. tostring(c.monsterName) .. " contra-atacou " .. attackerLabel ..
                         " (Vida: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                color = attackerColor
            })

            if res.morreu and not isHelper then
                Combat.endCombat("Jogador derrotado em combate", true)
            else
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            end
            if FS4.CardEngine and FS4.CardEngine.onPlayerTookDamage then
                FS4.CardEngine.onPlayerTookDamage(attackerColor, monsterAtk)
            end
            if c.targetColor then
                FS4.CombatPassives.onDamageDealt(c.targetColor, monsterAtk)
                FS4.CombatPassives.onCombatDamageDealt(c.targetColor, nil, attackerColor)
            end
            if c.monsterGuid then
                FS4.MonsterEffects.onDamageDealt({ guid = c.monsterGuid, name = c.monsterName, amount = monsterAtk, roll = finalVal, victim = attackerColor, toAttacker = not isHelper })
            end
        elseif rawMonsterAtk > 0 and monsterAtk == 0 then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "ERRO (" .. tostring(finalVal) .. ") • Dano prevenido em " .. attackerLabel .. "!",
                reason = "Motivo: Escudo de prevencao absorveu todo o dano (" .. tostring(rawMonsterAtk) .. ") de " .. tostring(c.monsterName) .. ".",
                color = attackerColor
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end

        if redirected then
            FS4.MonstersExtra.damageRandomPlayer(c.monsterName, 1, "o dano de combate no jogador ativo foi prevenido.")
        elseif rawMonsterAtk == 0 then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = "ERRO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+) • sem dano",
                reason = immuneBy and ("Motivo: " .. immuneBy .. " evita o dano de combate em rolagens de " .. tostring(finalVal) .. ".")
                         or ("Motivo: " .. tostring(c.monsterName) .. " nao causa dano neste ataque (ATK 0)."),
                color = attackerColor
            })
        end

        -- Triggers ao errar rolagem de ataque (ex: Tenia, Olho Rosa em rolagem 1!)
        if FS4.CardEngine and FS4.CardEngine.onMissedAttackRoll then
            FS4.CardEngine.onMissedAttackRoll(attackerColor, finalVal, c, monsterAtk > 0)
        end
        if c.monsterGuid and not isHelper then FS4.MonsterEffects.run("onAttackMissed", { guid = c.monsterGuid, name = c.monsterName, roll = finalVal }) end
    end

    -- attackerColor = quem fez ESTA jogada (o jogador ativo ou alguem que ataca junto)
    resolveAttackRoll = function(c, stackItem, finalVal, attackerColor, isHelper)
        -- "Jogada de ataque do turno" e a do jogador ativo; a de quem ataca junto nao entra na conta
        if not isHelper then FS4.State.data.attackRollsThisTurn = (tonumber(FS4.State.data.attackRollsThisTurn) or 0) + 1 end
        Combat.syncMonsterHP()
        local isFirstRollOfTurn = not isHelper and FS4.State.data.attackRollsThisTurn == 1

        local mGuid = c.monsterGuid

        -- Carta que mata pela jogada resolve antes do dano: se o monstro morre, o dano desta rolagem some com a luta
        local targetDied = false
        if not isHelper and FS4.CombatPassives.killsOnAttackRoll(c, finalVal) then
            local res = damageTarget(c, KILL)
            if res and res.morreu then
                targetDied = Combat.handleMonsterDefeated(c, res.guid, res.stats) ~= false
            end
        end

        local rollNeeded = effectiveRollNeeded(c)
        -- As cartas dizem "jogador atacante": a jogada de quem so ataca junto nao dispara (livro de regras).
        -- Resolvem antes do dano, mas nao mudam a propria rolagem
        if not isHelper and not c.itemGuid then
            FS4.MonsterEffects.run("onAttackRoll", { guid = c.monsterGuid, name = tostring(c.monsterName), roll = finalVal, died = targetDied })
        end

        -- O efeito acima encerrou a luta (Steven, Cerebro ou Ossudo mataram quem atacava): nao ha golpe
        if not targetDied and (not Combat.isActive() or Combat.getCurrent() ~= c) then return end

        -- O turno pode acabar antes do dano desta rolagem
        if not isHelper and FS4.CombatPassives.endTurnOnAttackRoll(attackerColor, finalVal) then return end
        if targetDied or FS4.MonstersExtra.endsTurnOnRoll(attackerColor, finalVal) then return end

        local immuneHit = FS4.MonstersExtra.avoidsAttackRoll(c, finalVal)
        local isHit = finalVal >= rollNeeded
        if isHit and immuneHit then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = tostring(c.monsterName) .. " IMUNE na rolagem " .. tostring(finalVal) .. "!",
                reason = "Motivo: Habilidade passiva de " .. tostring(c.monsterName) .. " impede dano nesta rolagem.",
                color = attackerColor
            })
        elseif isHit or (not isHelper and FS4.MonstersExtra.isAlsoHitOn(mGuid, finalVal)) then
            playerStrikes(c, attackerColor, finalVal, rollNeeded, isFirstRollOfTurn)
        end
        if not isHit then targetStrikes(c, attackerColor, finalVal, rollNeeded, isHelper) end

        -- Cocozinhos: depois do dano da 2a jogada de ataque do turno, o ataque e cancelado
        if not isHelper and FS4.State.data.attackRollsThisTurn == 2 and FS4.MonstersExtra.cancelsSecondRoll(mGuid)
           and Combat.isActive() and Combat.getCurrent() == c then
            Combat.endCombat(tostring(c.monsterName) .. " cancelou o ataque na 2a jogada do turno")
            FS4.Stack.fizzleCombatRolls(tostring(c.monsterName) .. " cancelou o ataque")
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end
    end

    -- Acha o monstro no banco pelo GUID; copias coladas na mesa ganham GUID novo, entao tenta pelo nome
    local function findMonsterEntry(guid, name)
        local db = FS4.CardsDB or {}
        local entry = guid and db[guid]
        if entry then return entry end
        for _, e in pairs(db) do
            if e.tipo == "MONSTRO" and e.nome == name then return e end
        end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- MONSTRO DERROTADO: ALMA/DESCARTE + RECOMPENSAS + REPOSICAO DO SLOT
    -- ------------------------------------------------------------------------
    -- killerColor = quem deu o golpe final (nil = quem ataca); attackRoll = a jogada de ataque cujo dano matou
    -- false = o monstro evitou a morte
    function Combat.handleMonsterDefeated(combatData, monsterGuid, stats, killerColor, attackRoll)
        local slotId = combatData.slotId
        local attackerColor = combatData.attackerColor
        monsterGuid = monsterGuid or combatData.monsterGuid
        killerColor = FS4.Config.isValidPlayerColor(killerColor) and killerColor or attackerColor
        local monsterName = combatData.monsterName or ("Monstro (Slot " .. tostring(slotId) .. ")")
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
        -- Livro de regras: recompensa (passo 3) e alma (passo 5) sao do jogador ativo, nao importa quem matou.
        -- Ultra Greed muda so a recompensa
        local soulWinner = FS4.Config.isValidPlayerColor(FS4.State.data.activeColor) and FS4.State.data.activeColor or killerColor
        local winner = FS4.MonstersExtra.killerGetsRewards(monsterGuid) and killerColor or soulWinner

        if FS4.MonstersExtra.replacesDeath(monsterGuid, slotId, stats, attackerColor) then return false end

        FS4.State.data.monsterDiedThisTurn = true
        FS4.MonstersExtra.onMonsterDying(monsterGuid)
        local fight = Combat.getCurrent()
        local rivals = fight.active and fight.slotId == slotId and fight.rivals or nil
        -- So encerra a luta se o monstro morto era o que estava sendo atacado
        if not Combat.isActive() or Combat.getCurrent().slotId == slotId then
            Combat.endCombat(monsterName .. " derrotado", true)
            if FS4.Stack and FS4.Stack.fizzleCombatRolls then
                FS4.Stack.fizzleCombatRolls(monsterName .. " morreu em combate")
            end
        end

        if FS4.TableAPI.isValid(counter) then
            Wait.time(function()
                if FS4.TableAPI.isValid(counter) then
                    pcall(function() counter.call("FS4_derrotarMonstro", { atacante = soulWinner }) end)
                end
            end, 0.35)
        end

        local card = findMonsterEntry(monsterGuid, monsterName)
        if FS4.CardEngine and FS4.CardEngine.onMonsterKilled then
            FS4.CardEngine.onMonsterKilled(killerColor, monsterName)
        end
        local death = { guid = monsterGuid, name = monsterName, slotId = slotId, card = card, winner = winner, killer = killerColor, roll = attackRoll, died = true }
        FS4.MonsterDeaths.resolve(death)
        FS4.GroupFights.onMonsterDied(death, rivals)
        if FS4.Rooms and FS4.Rooms.onMonsterKilled then
            FS4.Rooms.onMonsterKilled(killerColor)
        end

        Wait.time(function() FS4.MonsterSlots.refill(slotId, "Motivo: Reposicao automatica apos derrota do monstro anterior.") end, 2.2)

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    function Combat.endCombat(reason, silent)
        local wasActive = Combat.isActive()
        local c = Combat.getCurrent()
        FS4.State.data.combat = { active = false }
        if FS4.Stack and FS4.Stack.dropPendingCombatDamage then FS4.Stack.dropPendingCombatDamage() end
        FS4.GroupFights.onCombatEnded()
        if FS4.State.data.started and FS4.State.data.phase == "COMBATE" then
            FS4.State.data.phase = "ACAO"
        end

        if wasActive and not silent then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = "Combate encerrado",
                reason = "Motivo: " .. tostring(reason or "Combate finalizado manualmente") ..
                         (c.monsterName and (" (" .. c.monsterName .. ")") or "") .. ".",
                color = c.attackerColor
            })
        end

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    FS4.Combat = Combat
end
