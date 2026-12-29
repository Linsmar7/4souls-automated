-- ============================================================================
-- 99_bootstrap.lua — Integracao nao-destrutiva com o script base PT-BR (3832076756)
-- Preserva 100% do sorteio de personagens, monstros, Cavaleiros/Fera e contadores.
-- ============================================================================

do
    local _orig_onSave = onSave
    local _orig_onLoad = onLoad
    local _orig_onPlayerTurn = onPlayerTurn
    local _orig_onObjectDrop = onObjectDrop
    local _orig_onObjectRotate = onObjectRotate
    local _orig_onPlayerChangeColor = onPlayerChangeColor
    local _orig_onChat = onChat
    local _orig_processarMorteIsaac = processarMorteIsaac
    local _orig_concluirDerrotaMonstro = concluirDerrotaMonstro
    local _orig_planejarDerrotaMonstro = planejarDerrotaMonstro

    function onSave()
        local baseTable = {}
        if type(_orig_onSave) == "function" then
            local raw = _orig_onSave()
            if type(raw) == "string" and raw ~= "" then
                local ok, decoded = pcall(JSON.decode, raw)
                if ok and type(decoded) == "table" then
                    baseTable = decoded
                end
            end
        end

        baseTable.fs4 = FS4.State.serialize()
        return JSON.encode(baseTable)
    end

    function onLoad(saved_data)
        if type(_orig_onLoad) == "function" then
            _orig_onLoad(saved_data)
        end

        if type(saved_data) == "string" and saved_data ~= "" then
            local ok, decoded = pcall(JSON.decode, saved_data)
            if ok and type(decoded) == "table" and type(decoded.fs4) == "table" then
                FS4.State.deserialize(decoded.fs4)
            else
                FS4.State.reset()
            end
        else
            FS4.State.reset()
        end

        -- Reenvia a tela inteira apos o carregamento, caso o XML ainda nao estivesse pronto
        for _, sec in ipairs({ 3, 8 }) do
            Wait.time(function() FS4.HUD.clearCache() FS4.HUD.refreshAll() end, sec)
        end

        Wait.time(function() FS4.Notifier.guard("Procura no baralho", FS4.MonstersExtra.resumeSearch) end, 3)

        Wait.time(function()
            FS4.Notifier.guard("Cartas da mesa", FS4.BoardWatch.tick)
            FS4.Notifier.guard("Sala em jogo", FS4.Rooms.watchRoom)
            FS4.Notifier.guard("Almas Bonus", FS4.BonusSouls.watch)
            FS4.Notifier.guard("Itens ganhos", FS4.CardEngine.checkGainedItems)
            FS4.Notifier.guard("Olho do Guppy", FS4.ItemAsks.syncHands)
            FS4.Notifier.guard("Luta com varios jogadores", FS4.GroupFights.sync)
            FS4.Notifier.guard("Jogador ataca jogador", FS4.PlayerFights.sync)
        end, 1, -1)

        Wait.frames(function()
            FS4.HUD.refreshAll()
            if FS4.CardButtons and FS4.CardButtons.refreshAll then
                FS4.CardButtons.refreshAll()
            end
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "Four Souls Automated PT-BR " .. FS4.Config.VERSION,
                reason = "HUD, Pilha, Salas e Botoes 3D nas cartas prontos! Solte Loots no campo de Descarte de Loots para empilhar."
            })
        end, 15)
    end

    -- Cura de fim de turno do script base (volta todos para 2) + bonus de vida das cartas
    local _orig_encerrarTurnoIsaac = encerrarTurnoIsaac
    function encerrarTurnoIsaac(...)
        local res
        if type(_orig_encerrarTurnoIsaac) == "function" then res = _orig_encerrarTurnoIsaac(...) end
        FS4.Notifier.guard("Bonus de vida", FS4.MaxLife.restoreLifeBonus)
        return res
    end

    -- O script base tambem desvirava todas as cartas no inicio do turno, por fora da etapa de recarga, e
    -- passava por cima de quem limita a recarga (Maldicao da Fadiga, Peso Pesado, Mamae Assombrada)
    local _orig_iniciarTurnoIsaac = iniciarTurnoIsaac
    function iniciarTurnoIsaac(cor)
        if FS4.State.data.started then return true end
        return _orig_iniciarTurnoIsaac(cor)
    end

    function onPlayerTurn(player, previous_player)
        FS4.TurnEngine.handleTTSPlayerTurn(player, previous_player, function()
            if type(_orig_onPlayerTurn) == "function" then
                _orig_onPlayerTurn(player, previous_player)
            end
        end)
    end

    function onObjectDrop(player_color, objeto)
        if type(_orig_onObjectDrop) == "function" then
            _orig_onObjectDrop(player_color, objeto)
        end
        if FS4.Stack and FS4.Stack.onCardDropped then
            FS4.Stack.onCardDropped(player_color, objeto)
        end
        -- Checa se uma carta foi colocada na mesa para atualizar placar, botoes de monstro e botoes 3D nas cartas
        if FS4.TableAPI.isValid(objeto) and (objeto.tag == "Card" or objeto.tag == "Deck") then
            Wait.time(function()
                FS4.TableAPI.checkVictory(nil)
                if FS4.HUD and FS4.HUD.refreshScore then FS4.HUD.refreshScore() end
                if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                    FS4.BoardButtons.refreshMonsterAttackButtons()
                end
                if FS4.CardButtons and FS4.CardButtons.refreshAll then
                    FS4.CardButtons.refreshAll()
                end
            end, 0.55)
        end
    end

    -- Girar 90° (Q/E) uma carta com ↷ ativa a habilidade; "Desfazer" na Pilha cancela um giro acidental.
    function onObjectRotate(obj, spin, flip, player_color, old_spin, old_flip)
        if type(_orig_onObjectRotate) == "function" then
            _orig_onObjectRotate(obj, spin, flip, player_color, old_spin, old_flip)
        end
        if not FS4.TableAPI.isValid(obj) or obj.tag ~= "Card" then return end
        if FS4.CardButtons and FS4.CardButtons.onPlayerRotated then
            FS4.Notifier.guard("Ativar carta", FS4.CardButtons.onPlayerRotated, obj, spin, old_spin, player_color)
        end
        Wait.time(function()
            if FS4.CardButtons and FS4.CardButtons.refreshCard then
                FS4.CardButtons.refreshCard(obj, nil)
            end
        end, 0.25)
    end

    function onPlayerChangeColor(player_color)
        if type(_orig_onPlayerChangeColor) == "function" then
            _orig_onPlayerChangeColor(player_color)
        end
        if FS4.State.data.started then
            local seated = FS4.TableAPI.getSeatedColors()
            if #seated >= 2 then
                FS4.State.data.activePlayers = seated
                if Turns.enable then
                    Turns.order = seated
                end
            end
        end
        Wait.frames(function()
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.clearCache() FS4.HUD.refreshAll() end
        end, 5)
    end

    -- O script base cobra a pena basica; as cartas que evitam a morte ou reagem a ela vem antes e depois
    local function killPlayer(params)
        local killer = FS4.PlayerFights.takeKiller()
        local color = type(params) == "table" and params.cor or nil
        if color and FS4.DeathPrevention.save(color) then return false end

        local coinsBefore = color and FS4.TableAPI.getCoins(color) or 0
        local ok = type(_orig_processarMorteIsaac) == "function" and _orig_processarMorteIsaac(params) or false
        if not ok or not color then return ok end

        FS4.Notifier.notify({
            category = "MORTE",
            title = FS4.Config.getPlayerLabel(color) .. " MORREU!",
            reason = "Penalidade automatica: cartas viradas e -1c. Assistente de morte aberto para descartar 1 Loot, destruir 1 Item nao-eterno e encerrar turno.",
            color = color
        })
        FS4.Damage.fireBlackHeart(color)
        FS4.PlayerFights.onPlayerKilled(color, killer)
        FS4.Combat.openDeathAssistant(color, coinsBefore - FS4.TableAPI.getCoins(color))
        FS4.CardEngine.onPlayerDeath(color)
        FS4.Rooms.onPlayerDeath(color)
        FS4.BonusSouls.onPlayerDeath(color)
        FS4.MaxLife.onPlayerDeath(color)
        FS4.DeathPassives.onDeath(color)
        return ok
    end

    -- O contador so grava a vida 0 depois que esta funcao termina. Um dano causado pela propria morte
    -- (Olho a Laser! com Artes Sombrias) matava de novo o jogador, sem parar
    local dying = {}
    function processarMorteIsaac(params)
        local color = type(params) == "table" and params.cor or nil
        if not color then return killPlayer(params) end
        if dying[color] then return false end
        dying[color] = true
        local ok, res = pcall(killPlayer, params)
        dying[color] = nil
        if not ok then error(res, 0) end
        return res
    end

    -- Monstro Encantado: a alma nao vai para o jogador ativo; a carta espera a escolha no descarte
    function planejarDerrotaMonstro(params)
        if type(params) == "table" and FS4.MonstersExtra.givesSoulAway(params.guid, params.cor) then
            return { tipo = "descarte", guid = params.guid, cor = params.cor }
        end
        -- Quem nao pode ganhar almas (Maldicao dos Sem Almas, Vespera): o monstro vai para o descarte
        local dados = type(params) == "table" and FS4.Config.isValidPlayerColor(params.cor) and consultarMonstro(params) or nil
        if dados and (tonumber(dados.almas) or 0) > 0 and dados.face ~= "cavaleiros" and FS4.BonusSouls.isSoulBlocked(params.cor) then
            return { tipo = "descarte", guid = params.guid, cor = params.cor }
        end
        return _orig_planejarDerrotaMonstro(params)
    end

    -- Os contadores perguntam a vida do monstro aqui: Campeoes Vermelhos vale para os que chegam depois,
    -- para a cura e para o maximo
    local _orig_consultarMonstro = consultarMonstro
    function consultarMonstro(params)
        local dados = _orig_consultarMonstro(params)
        local bonus = tonumber(FS4.State.data.monsterLifeBonus) or 0
        if bonus == 0 or type(dados) ~= "table" or (tonumber(dados.vida) or 0) <= 0 then return dados end
        local copia = {}
        for k, v in pairs(dados) do copia[k] = v end
        copia.vida = dados.vida + bonus
        return copia
    end

    function concluirDerrotaMonstro(params)
        local ok = false
        -- Os Cavaleiros abrem um espaco so para eles (Indomavel), em vez de ocupar o do Dogma
        if type(params) == "table" and type(params.plano) == "table" and params.plano.dogma and params.sucesso and params.origem then
            params.origem = FS4.MonstersExtra.getHorsemenSpot(params.origem) or params.origem
        end
        if type(_orig_concluirDerrotaMonstro) == "function" then
            ok = _orig_concluirDerrotaMonstro(params)
        end

        if type(params) == "table" and type(params.plano) == "table" and params.sucesso then
            FS4.State.data.monsterDiedThisTurn = true
            local plano = params.plano
            FS4.Notifier.guard("Tesouros (morte de monstro)", FS4.CardEngine.onAnyMonsterDeath)
            if FS4.BonusSouls and FS4.BonusSouls.onMonsterKilled then
                FS4.BonusSouls.onMonsterKilled(plano.cor or FS4.State.data.activeColor)
            end
            if FS4.MonstersExtra and FS4.MonstersExtra.onMonsterKilled then
                FS4.MonstersExtra.onMonsterKilled(plano.guid or params.guid, plano.cor or FS4.State.data.activeColor, plano.tipo == "alma")
            end
            if plano.tipo == "alma" and plano.cor then
                local label = FS4.Config.getPlayerLabel(plano.cor)
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = label .. " ganhou +" .. tostring(plano.almas or 1) .. " Alma!",
                    reason = "Motivo: Monstro derrotado e carta de Alma movida automaticamente para a area do jogador.",
                    color = plano.cor
                })
                if FS4.Rooms and FS4.Rooms.onSoulGained then
                    FS4.Rooms.onSoulGained(plano.cor)
                end
                Wait.time(function()
                    FS4.TableAPI.checkVictory(plano.cor)
                    if FS4.BonusSouls and FS4.BonusSouls.checkAll then FS4.BonusSouls.checkAll(plano.cor) end
                    if FS4.HUD and FS4.HUD.refreshScore then FS4.HUD.refreshScore() end
                end, 0.6)
            elseif plano.dogma then
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = "DOGMA DERROTADO — Os Cavaleiros apareceram!",
                    reason = "Motivo: Regra especial de Dogma invocou Os Cavaleiros/A Fera no slot."
                })
            end
        end
        return ok
    end

    function onChat(mensagem, jogador)
        if FS4.Chat.run(mensagem, jogador) then return false end
        if type(_orig_onChat) == "function" then
            return _orig_onChat(mensagem, jogador)
        end
    end
end
