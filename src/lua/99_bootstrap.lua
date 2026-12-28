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
            FS4.Notifier.guard("Cartas da mesa", FS4.TreasuresExtra.watchBoard)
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
        FS4.Notifier.guard("Bonus de vida", FS4.TreasuresExtra.restoreLifeBonus)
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

    function processarMorteIsaac(params)
        local killer = FS4.PlayerFights.takeKiller()
        -- Carta Santa: evita a proxima morte deste jogador neste turno!
        if type(params) == "table" and params.cor and FS4.State and FS4.State.data
           and (FS4.State.data.holyCardPreventDeath[params.cor] or FS4.State.data.mantleProtect[params.cor]) then
            local pColor = params.cor
            local savers = FS4.State.data.holyCardPreventDeath[pColor] and FS4.State.data.holyCardPreventDeath or FS4.State.data.mantleProtect
            local saver = type(savers[pColor]) == "string" and savers[pColor] or "Carta Santa"
            savers[pColor] = nil
            local vc = FS4.TableAPI.getPlayerCounter(pColor, "Vida")
            if FS4.TableAPI.isValid(vc) then
                pcall(function() vc.call("setValue", 1) end)
            end
            local label = FS4.Config.getPlayerLabel(pColor)
            local isTurn = (FS4.State.data.activeColor == pColor)
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = saver .. " evitou a morte de " .. label .. "!",
                reason = isTurn and "Motivo: Morte prevenida por " .. saver .. "; pilha cancelada e turno encerrado."
                         or "Motivo: Morte prevenida por " .. saver .. " (1 HP restaurado).",
                color = pColor
            })
            if isTurn then
                if FS4.Combat and FS4.Combat.isActive() then
                    FS4.Combat.endCombat("Cancelado por " .. saver, true)
                end
                if FS4.Stack and FS4.Stack.clearAll then
                    FS4.Stack.clearAll(pColor)
                end
                Wait.time(function()
                    FS4.TurnEngine.passTurn(pColor, true)
                end, 0.45)
            end
            return false
        end

        -- Vida Extra (a81066): no seu turno, destroi a si mesma e evita a morte com vida cheia!
        if type(params) == "table" and params.cor and FS4.State and FS4.State.data
           and FS4.State.data.activeColor == params.cor and FS4.CardEngine and FS4.CardEngine.hasBoardEffect then
            local has1Up, upCard = FS4.CardEngine.hasBoardEffect(params.cor, "oneUpRevive")
            if has1Up and upCard then
                local pColor = params.cor
                if FS4.TableAPI.isValid(upCard.obj) then FS4.TableAPI.discardCard(upCard.obj, "TREASURE", false) end
                local vc = FS4.TableAPI.getPlayerCounter(pColor, "Vida")
                if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 2 + FS4.TreasuresExtra.getLifeBonus(pColor)) end) end
                if FS4.Combat and FS4.Combat.isActive() then FS4.Combat.endCombat("Cancelado por Vida Extra", true) end
                FS4.State.data.attacksRemaining = (FS4.State.data.attacksRemaining or 0) + 1
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Vida Extra salvou " .. FS4.Config.getPlayerLabel(pColor) .. " (+1 Ataque)!",
                    reason = "Motivo: Vida Extra destruida — vida cheia restaurada, ataque cancelado e +1 ataque extra.",
                    color = pColor
                })
                return false
            end
        end

        -- Colar do Guppy (de9ea1): ao morrer, rola d6 -> em 1-3 previne a morte!
        if type(params) == "table" and params.cor and FS4.CardEngine and FS4.CardEngine.hasBoardEffect
           and FS4.CardEngine.hasBoardEffect(params.cor, "guppyCollar") then
            local pColor = params.cor
            local d6 = FS4.GroupFights.instantRoll(pColor, function(v) return v <= 3 end)
            local label = FS4.Config.getPlayerLabel(pColor)
            if d6 <= 3 then
                local vc = FS4.TableAPI.getPlayerCounter(pColor, "Vida")
                if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 1) end) end
                local isTurn = (FS4.State.data.activeColor == pColor)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Colar do Guppy (" .. tostring(d6) .. "): evitou a morte de " .. label .. "!",
                    reason = isTurn and "Motivo: Rolou " .. tostring(d6) .. " (1-3) — morte prevenida, pilha cancelada e turno encerrado."
                             or "Motivo: Rolou " .. tostring(d6) .. " (1-3) — morte prevenida (1 HP restaurado).",
                    color = pColor
                })
                if isTurn then
                    if FS4.Combat and FS4.Combat.isActive() then FS4.Combat.endCombat("Cancelado por Colar do Guppy", true) end
                    if FS4.Stack and FS4.Stack.clearAll then FS4.Stack.clearAll(pColor) end
                    Wait.time(function() FS4.TurnEngine.passTurn(pColor, true) end, 0.45)
                end
                return false
            end
        end

        -- Ankh Quebrado: ao morrer, rola d6 -> em 6 previne a morte (e encerra turno se for sua vez)!
        if type(params) == "table" and params.cor and FS4.CardEngine and FS4.CardEngine.hasBoardEffect
           and FS4.CardEngine.hasBoardEffect(params.cor, "brokenAnkh") then
            local pColor = params.cor
            local d6 = FS4.GroupFights.instantRoll(pColor, function(v) return v == 6 end)
            local label = FS4.Config.getPlayerLabel(pColor)
            if d6 == 6 then
                local vc = FS4.TableAPI.getPlayerCounter(pColor, "Vida")
                if FS4.TableAPI.isValid(vc) then
                    pcall(function() vc.call("setValue", 1) end)
                end
                local isTurn = (FS4.State.data.activeColor == pColor)
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Ankh Quebrado (6!): evitou a morte de " .. label .. "!",
                    reason = isTurn and "Motivo: Rolou 6 no Ankh Quebrado — morte prevenida, pilha cancelada e turno encerrado."
                             or "Motivo: Rolou 6 no Ankh Quebrado — morte prevenida (1 HP restaurado).",
                    color = pColor
                })
                if isTurn then
                    if FS4.Combat and FS4.Combat.isActive() then
                        FS4.Combat.endCombat("Cancelado por Ankh Quebrado", true)
                    end
                    if FS4.Stack and FS4.Stack.clearAll then
                        FS4.Stack.clearAll(pColor)
                    end
                    Wait.time(function()
                        FS4.TurnEngine.passTurn(pColor, true)
                    end, 0.45)
                end
                return false
            else
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Ankh Quebrado (" .. tostring(d6) .. "): nao salvou " .. label,
                    reason = "Motivo: Precisava de 6 para prevenir a morte.",
                    color = pColor
                })
            end
        end

        local ok = false
        local coinsBefore = type(params) == "table" and params.cor and FS4.TableAPI.getCoins(params.cor) or 0
        if type(_orig_processarMorteIsaac) == "function" then
            ok = _orig_processarMorteIsaac(params)
        end

        if ok and type(params) == "table" and params.cor then
            local label = FS4.Config.getPlayerLabel(params.cor)
            FS4.Notifier.notify({
                category = "MORTE",
                title = label .. " MORREU!",
                reason = "Penalidade automatica: cartas viradas e -1c. Assistente de morte aberto para descartar 1 Loot, destruir 1 Item nao-eterno e encerrar turno.",
                color = params.cor
            })
            -- Coracao Negro: se o jogador protegido morrer neste turno, da 2 de dano nos demais!
            if FS4.State and FS4.State.data and FS4.State.data.blackHeartMark
               and FS4.State.data.blackHeartMark[params.cor] then
                local caster = FS4.State.data.blackHeartMark[params.cor]
                FS4.State.data.blackHeartMark[params.cor] = nil
                local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
                for _, other in ipairs(players) do
                    if other ~= params.cor and other ~= caster then
                        if FS4.CardEngine and FS4.CardEngine.dealNonCombatDamageToPlayer then
                            FS4.PlayerFights.withKiller(caster, function() FS4.CardEngine.dealNonCombatDamageToPlayer(other, 2, "Coracao Negro") end)
                        else
                            local vc = FS4.TableAPI.getPlayerCounter(other, "Vida")
                            if FS4.TableAPI.isValid(vc) then
                                pcall(function() vc.call("FS4_causarDanoJogador", { dano = 2 }) end)
                            end
                        end
                    end
                end
                FS4.Notifier.notify({
                    category = "MORTE",
                    title = "Coracao Negro disparou: 2 dano nos outros jogadores!",
                    reason = "Motivo: " .. label .. " morreu no turno em que foi alvo de Coracao Negro.",
                    color = caster
                })
            end
            FS4.PlayerFights.onPlayerKilled(params.cor, killer)
            if FS4.Combat and FS4.Combat.openDeathAssistant then
                FS4.Combat.openDeathAssistant(params.cor, coinsBefore - FS4.TableAPI.getCoins(params.cor))
            end
            if FS4.CardEngine and FS4.CardEngine.onPlayerDeath then
                FS4.CardEngine.onPlayerDeath(params.cor)
            end
            if FS4.Rooms and FS4.Rooms.onPlayerDeath then
                FS4.Rooms.onPlayerDeath(params.cor)
            end
            if FS4.BonusSouls and FS4.BonusSouls.onPlayerDeath then
                FS4.BonusSouls.onPlayerDeath(params.cor)
            end
            if FS4.TreasuresExtra and FS4.TreasuresExtra.onPlayerDeath then
                FS4.TreasuresExtra.onPlayerDeath(params.cor)
            end
        end
        return ok
    end

    -- O contador so grava a vida 0 depois que esta funcao termina. Um dano causado pela propria morte
    -- (Olho a Laser! com Artes Sombrias) matava de novo o jogador, sem parar
    local _processarMorteUmaVez, morrendo = processarMorteIsaac, {}
    function processarMorteIsaac(params)
        local cor = type(params) == "table" and params.cor or nil
        if not cor then return _processarMorteUmaVez(params) end
        if morrendo[cor] then return false end
        morrendo[cor] = true
        local certo, res = pcall(_processarMorteUmaVez, params)
        morrendo[cor] = nil
        if not certo then error(res, 0) end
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
            FS4.Notifier.guard("Tesouros (morte de monstro)", FS4.Treasures.onAnyMonsterDeath)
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

    -- Comandos uteis de chat (!iniciar, !passar, !loot, !repor, !trigger, !ajuda)
    function onChat(mensagem, jogador)
        local texto = tostring(mensagem or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local lower = texto:lower()
        local color = jogador and jogador.color or FS4.State.data.activeColor

        if lower == "!ajuda" or lower == "!fs4" then
            printToAll("=== Four Souls Automated PT-BR (" .. FS4.Config.VERSION .. ") ===", { 0.96, 0.77, 0.26 })
            printToAll("!iniciar — Embaralha decks, da 3c/3 Loots, abre Loja/Monstros e inicia turnos", { 0.9, 0.9, 0.9 })
            printToAll("!sortear3 — Sorteia 3 opcoes aleatorias de Personagem so para voce escolher", { 0.9, 0.9, 0.9 })
            printToAll("!ativar   — Ativa seu Personagem (vira 90 graus e aplica +1 Loot ou efeito proprio)", { 0.9, 0.9, 0.9 })
            printToAll("!passar  — Executa fim de turno (cura monstros, checa mao, troca sala) e passa a vez", { 0.9, 0.9, 0.9 })
            printToAll("!loot [N] — Puxa N cartas de Loot para sua mao", { 0.9, 0.9, 0.9 })
            printToAll("!moedas [+/-N] — Adiciona ou remove N moedas (ex: !moedas +4 ou !moedas -2)", { 0.9, 0.9, 0.9 })
            printToAll("!repor   — Repoe slots vazios da Loja", { 0.9, 0.9, 0.9 })
            printToAll("!pilha <texto> | !resolver | !cancelar | !desfazer — Controle rapido da Pilha", { 0.9, 0.9, 0.9 })
            printToAll("!atacar <1-5|topo> | !rolar | !fugir — Controle rapido de Combate", { 0.9, 0.9, 0.9 })
            printToAll("!mesa    — Lista cartas, passivos e triggers detectados na sua mesa", { 0.9, 0.9, 0.9 })
            printToAll("!placar  — Abre/exibe o placar de Vida, ATK, Moedas e Almas dos jogadores", { 0.9, 0.9, 0.9 })
            printToAll("!sala    — Troca a Sala ativa manualmente (ou mostra a sala atual)", { 0.9, 0.9, 0.9 })
            printToAll("!almas N — Define a meta de Almas para vencer (padrao 4)", { 0.9, 0.9, 0.9 })
            printToAll("!resetar — Reseta o estado da automacao (Pilha, Combate, Turnos)", { 0.9, 0.9, 0.9 })
            printToAll("!lembrete inicio <texto> | !lembrete fim <texto> — Cria trigger de inicio/fim de turno", { 0.9, 0.9, 0.9 })
            return false
        elseif lower == "!sala" then
            if FS4.Rooms then
                FS4.Rooms.discardAndReplace(color)
            end
            return false
        elseif lower == "!sortear3" or lower == "!draft" then
            if FS4.CharDraft then FS4.CharDraft.openDraft(color) end
            return false
        elseif lower == "!ativar" then
            FS4_UI_ActivateChar({ color = color })
            return false
        elseif lower == "!placar" then
            if FS4.Config.isValidPlayerColor(color) then
                FS4.State.data.scoreOpenByColor[color] = not FS4.State.data.scoreOpenByColor[color]
                FS4.HUD.refreshScore()
            end
            return false
        elseif lower:sub(1, 6) == "!almas" then
            local meta = tonumber(lower:match("^!almas%s+(%d+)"))
            if meta and meta >= 1 and meta <= 10 then
                FS4.State.data.winSouls = meta
                FS4.State.data.winnerColor = nil
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = "Meta de Vitoria alterada para " .. tostring(meta) .. " Almas",
                    reason = "Motivo: Alterado via !almas por " .. FS4.Config.getPlayerLabel(color) .. "."
                })
                FS4.HUD.refreshScore()
            end
            return false
        elseif lower == "!resetar" then
            FS4.State.reset()
            Turns.enable = false
            FS4.HUD.refreshAll()
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "Automacao resetada",
                reason = "Motivo: Estado de turnos, Pilha e Combate limpos por " .. FS4.Config.getPlayerLabel(color) .. "."
            })
            return false
        elseif lower == "!mesa" then
            if FS4.CardEngine and FS4.CardEngine.printBoardSummary then
                FS4.CardEngine.printBoardSummary(color)
            end
            return false
        elseif lower:sub(1, 7) == "!atacar" then
            local alvo = lower:match("^!atacar%s+(%S+)")
            if alvo == "topo" then
                if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.Combat.attackTopDeck(color) end
            else
                local slotNum = tonumber(alvo) or 1
                if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.Combat.startAttack(slotNum, color) end
            end
            return false
        elseif lower == "!rolar" then
            FS4.Combat.rollAttackDie(color)
            return false
        elseif lower == "!fugir" then
            FS4.Combat.endCombat("Encerrado via !fugir por " .. FS4.Config.getPlayerLabel(color))
            return false
        elseif lower:sub(1, 6) == "!pilha" then
            local desc = texto:match("^![Pp][Ii][Ll][Hh][Aa]%s+(.+)$")
            if desc then
                FS4.Stack.push({
                    type = "EFEITO",
                    ownerColor = color,
                    title = desc,
                    details = "Motivo: Empilhado via chat por " .. FS4.Config.getPlayerLabel(color) .. "."
                })
            else
                FS4.HUD.toggleStack(color)
            end
            return false
        elseif lower == "!resolver" then
            FS4.Stack.resolveTop(color)
            return false
        elseif lower == "!cancelar" then
            FS4.Stack.cancelTop(color)
            return false
        elseif lower == "!desfazer" then
            FS4.Stack.undoTop(color)
            return false
        elseif lower == "!iniciar" then
            FS4.TurnEngine.startGame(color)
            return false
        elseif lower == "!passar" then
            if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.TurnEngine.passTurn(color) end
            return false
        elseif lower == "!repor" then
            FS4.Shop.refillEmptySlots("Motivo: Comando !repor executado por " .. FS4.Config.getPlayerLabel(color) .. ".", false)
            return false
        elseif lower:sub(1, 5) == "!loot" then
            local qtd = tonumber(lower:match("^!loot%s+(%d+)")) or 1
            FS4.TurnEngine.actionDrawLoot(color, qtd, "Motivo: Comando !loot.")
            return false
        elseif lower:sub(1, 7) == "!moedas" then
            local delta = tonumber(lower:match("^!moedas%s+([+-]?%d+)"))
            if delta and FS4.Config.isValidPlayerColor(color) then
                FS4.TableAPI.changeCoins(color, delta, false, true) -- correcao manual nao e ganhar: nenhuma carta reage
                local sinal = delta >= 0 and ("+" .. tostring(delta)) or tostring(delta)
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = FS4.Config.getPlayerLabel(color) .. ": " .. sinal .. "c",
                    reason = "Motivo: Ajuste via comando !moedas.",
                    color = color
                })
            end
            return false
        elseif lower:sub(1, 9) == "!lembrete" then
            local tipo, desc = texto:match("^![Ll][Ee][Mm][Bb][Rr][Ee][Tt][Ee]%s+(%S+)%s+(.+)$")
            if tipo and desc then
                local hook = (tipo:lower() == "fim") and "onTurnEnd" or "onTurnStart"
                local id = "rem_" .. tostring(math.floor(Time.time * 1000))
                FS4.State.registerTrigger(hook, {
                    id = id,
                    ownerColor = color,
                    cardName = "Lembrete",
                    description = desc,
                    effectType = "reminder"
                })
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Trigger registrado (" .. (hook == "onTurnStart" and "Inicio" or "Fim") .. " do Turno)",
                    reason = FS4.Config.getPlayerLabel(color) .. ": " .. desc,
                    color = color
                })
            else
                FS4.Notifier.warnPlayer(color, "Uso incorreto", "Exemplo: !lembrete inicio Ganhar +1 moeda pela carta X")
            end
            return false
        end

        if type(_orig_onChat) == "function" then
            return _orig_onChat(mensagem, jogador)
        end
    end
end
