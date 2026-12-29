-- ============================================================================
-- 09d_death_penalty.lua — Pena de morte: as maldicoes saem, e o proprio jogador escolhe no painel dele
-- qual item nao eterno perde e qual loot descarta. Varios jogadores podem estar pagando ao mesmo tempo.
-- State.data.pendingDeaths[cor] guarda cada painel aberto
-- ============================================================================

FS4 = FS4 or {}

do
    local Combat = FS4.Combat
    local PlayerCards = FS4.PlayerCards
    local say, label = FS4.Common.say, FS4.Common.label

    -- Livro de regras: as maldicoes do morto sao descartadas. A propria carta pode dizer que fica ou que passa
    -- para outro jogador (maldicaoAoMorrer, no cadastro)
    function Combat.handleCursesOnDeath(color)
        for _, curse in ipairs(PlayerCards.curses(color)) do
            local db = FS4.CardsDB[curse.guid]
            local behavior = db and db.maldicaoAoMorrer
            if behavior == "manter" then
                say("TRIGGER", "Maldicao mantida ao morrer: " .. curse.name, "Esta maldicao esta marcada para permanecer na mesa ao morrer.", color)
            else
                if behavior == "passar" then
                    say("TRIGGER", "Maldicao vai para outro jogador: " .. curse.name, "Em vez de ir para o descarte, " .. label(color) .. " a da a outro jogador.", color)
                end
                FS4.TableAPI.discardCard(curse.card, "MONSTER", false) -- ou passa adiante (Curses.passesOnDiscard)
                if behavior ~= "passar" then
                    FS4.Notifier.notify({ category = "MORTE", title = "Maldicao descartada ao morrer: " .. curse.name, color = color,
                        reason = "Motivo (Extended Rulebook): Maldicoes vinculadas a " .. label(color) .. " sao descartadas ao morrer." })
                end
            end
        end
    end

    -- Carta que tira o dinheiro e o loot da pena de morte (Costela do Greed, Almas Ligadas), ou nil
    local function deathShield(color)
        for _, kind in ipairs({ "greedProtection", "deathPenaltyProtection" }) do
            local has, card = FS4.CardEngine.hasBoardEffect(color, kind)
            if has then return card.name end
        end
        return nil
    end

    -- A mao mudou por um efeito da propria morte (Vire): a pena escolhe entre as cartas de agora
    function Combat.refreshDeathLoots(color)
        local pd = (FS4.State.data.pendingDeaths or {})[color]
        if not pd or pd.lootPaid or deathShield(color) then return end
        pd.loots = PlayerCards.hand(color)
        pd.discardedLoot = #pd.loots == 0
        FS4.HUD.refreshDeathForColor(color)
    end

    -- Itens que podem pagar a pena: os que saem ANTES dela (Damocles, Assombradas) ja nao contam
    function Combat.getDeathItems(color)
        return FS4.DeathPassives.withoutLeaving(PlayerCards.destroyable(color))
    end

    -- Um item do morto foi destruido com o painel da pena aberto (Sombra da Guerra): sai da lista
    function Combat.dropDeathItem(color, guid)
        local pd = (FS4.State.data.pendingDeaths or {})[color]
        if not pd or pd.itemPaid then return end
        for i, it in ipairs(pd.items or {}) do
            if it.guid == guid then
                table.remove(pd.items, i)
                pd.destroyedItem = #pd.items == 0
                return FS4.HUD.refreshDeathForColor(color)
            end
        end
    end

    -- lostCoins = moedas que a pena de morte tirou agora
    function Combat.openDeathAssistant(playerColor, lostCoins)
        if not FS4.Config.isValidPlayerColor(playerColor) then return end

        if Combat.isActive() and Combat.getCurrent().attackerColor == playerColor then
            Combat.endCombat("Atacante morreu em combate", true)
            FS4.Stack.fizzleCombatRolls(label(playerColor) .. " morreu em combate")
        elseif Combat.isActive() and Combat.getCurrent().targetColor == playerColor then
            Combat.endCombat("O jogador atacado morreu")
            FS4.Stack.fizzleCombatRolls(label(playerColor) .. " morreu em combate")
        end
        local receiver, receiverCard = FS4.PlayerFights.getItemReceiver(playerColor)

        -- Descarta maldicoes vinculadas ao jogador morto (regra oficial, respeitando excecoes!)
        Combat.handleCursesOnDeath(playerColor)

        FS4.State.data.pendingDeaths = FS4.State.data.pendingDeaths or {}
        local items = Combat.getDeathItems(playerColor)
        if receiver then items = PlayerCards.withoutCurses(items) end
        local loots = PlayerCards.hand(playerColor)
        local shield = deathShield(playerColor)
        if shield then
            if (lostCoins or 0) > 0 then FS4.TableAPI.changeCoins(playerColor, lostCoins, true, true) end
            say("TRIGGER", shield .. " protegeu " .. label(playerColor) .. "!", "Penalidade de morte nao removeu moedas nem exigiu descarte de loot.", playerColor)
        end

        FS4.State.data.pendingDeaths[playerColor] = {
            playerColor = playerColor,
            discardedLoot = #loots == 0 or shield ~= nil,
            destroyedItem = #items == 0,
            items = items,
            loots = shield and {} or loots,
            shield = shield,
            lost = shield and 0 or (lostCoins or 0), -- moedas que ficaram perdidas (Sombra)
            giveTo = receiver, -- em vez de destruir, da o item a este jogador (Battle Royale, Luxuria de Sangue!)
            giveCard = receiverCard
        }

        FS4.HUD.refreshDeathForColor(playerColor)
    end

    -- Destroi o Item escolhido pelo jogador morto (envia pro Descarte de Tesouros)
    -- byShadow = a escolha veio do dono de Sombra (838851)
    function Combat.destroyItemForDeath(playerColor, index, byShadow)
        local pd = FS4.State.data.pendingDeaths and FS4.State.data.pendingDeaths[playerColor]
        if not byShadow and FS4.DeathPassives.waitsForShadow(playerColor) then return false end
        if not pd or not pd.items or not pd.items[index] or pd.itemPaid then return false end -- clique duplo: a pena e uma so
        local target = pd.items[index]
        if pd.giveTo and not FS4.CardEngine.hasBoardGuid(playerColor, target.guid) then
            -- O item saiu da mesa com o painel aberto: escolhe outro
            pd.items = PlayerCards.withoutCurses(Combat.getDeathItems(playerColor))
            if #pd.items == 0 then pd.destroyedItem = true end
            FS4.HUD.refreshDeathForColor(playerColor)
            return false
        end
        pd.itemPaid = true

        if pd.giveTo then
            FS4.CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = target.guid, destColor = pd.giveTo }, playerColor, target.name)
            pd.destroyedItem = true
            say("MORTE", label(playerColor) .. " deu " .. target.name .. " a " .. label(pd.giveTo), pd.giveCard .. " — o item que seria destruido pela pena de morte vai para o jogador ativo.", playerColor)
            FS4.HUD.refreshDeathForColor(playerColor)
            return true
        end
        local destroyed = FS4.CardEngine.destroyItem(target.guid, playerColor, target.name)
        pd.destroyedItem = true
        pd.items = Combat.getDeathItems(playerColor)
        if destroyed then
            say("MORTE", label(playerColor) .. " destruiu " .. target.name, "Penalidade de morte — item nao-eterno escolhido e enviado ao Descarte de Tesouros.", playerColor)
        end
        FS4.HUD.refreshDeathForColor(playerColor)
        return true
    end

    -- Descarta a carta de Loot escolhida da mao pelo jogador morto (Extended Rulebook: escolha do jogador!)
    function Combat.discardChosenLootForDeath(playerColor, index)
        local pd = FS4.State.data.pendingDeaths and FS4.State.data.pendingDeaths[playerColor]
        if not pd or not pd.loots or not pd.loots[index] or pd.lootPaid then return false end -- clique duplo: a pena e uma so
        pd.lootPaid = true

        local target = pd.loots[index]
        local card = getObjectFromGUID(target.guid)
        if FS4.TableAPI.isValid(card) then
            if pd.shadow then card.deal(1, pd.shadow) else FS4.TableAPI.discardCard(card, "LOOT", true) end
        end

        pd.discardedLoot = true
        pd.loots = PlayerCards.hand(playerColor)
        FS4.Notifier.notify({
            category = "MORTE",
            title = label(playerColor) .. (pd.shadow and " perdeu 1 loot para " .. label(pd.shadow) or " descartou " .. target.name),
            reason = pd.shadow and "Motivo: Sombra — quem tem a carta ganha o loot perdido na morte." or "Motivo: Penalidade de morte — carta de Loot escolhida da mao e enviada ao Descarte de Loots.",
            color = playerColor
        })
        FS4.HUD.refreshDeathForColor(playerColor)
        return true
    end

    function Combat.closeDeathAssistant(playerColor, andEndTurn)
        FS4.DeathPassives.onDeathClosed(playerColor)
        if FS4.State.data.pendingDeaths then
            FS4.State.data.pendingDeaths[playerColor] = nil
        end
        FS4.HUD.refreshDeathForColor(playerColor)

        if andEndTurn and playerColor == FS4.State.data.activeColor then
            FS4.TurnEngine.passTurn(playerColor)
        end
    end
end
