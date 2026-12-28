-- ============================================================================
-- cenarios_tts.lua — cenarios que rodam DENTRO do Tabletop Simulator, no script Global
-- Quem envia e le o resultado e tests/run_tts.py. Usa so funcoes do proprio TTS, por isso o
-- mesmo arquivo tambem roda na mesa simulada:  python tests/run_real.py cenarios_tts.lua
-- ============================================================================
local SACO, CANTIL, BUMBO, MONSTRO = "120f83", "f9787b", "c35204", "f198c7"
TESTE_AUTO = { fim = false, linhas = {}, falhas = 0 }
local R, S = TESTE_AUTO, FS4.State.data

local function esperar(seg)
    local co = coroutine.running()
    Wait.time(function()
        local vivo, erro = coroutine.resume(co)
        if not vivo then R.erroSolto = tostring(erro) end
    end, seg)
    coroutine.yield()
end
local function eq(a, b, m) if a ~= b then error(m .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 0) end end
-- O que esta escrito na tela do contador (nao a variavel)
local function mostra(cor, nome) return FS4.TableAPI.getPlayerCounter(cor, nome).getButtons()[1].label end
local function mao(cor) return Player[cor].getHandObjects() end

local function pegar(guid, pos, rotY)
    local rot = { 0, rotY or 180, 0 }
    local o = getObjectFromGUID(guid)
    if o then o.setLock(false) o.setRotation(rot) o.setPosition(pos) return o end
    for _, d in ipairs(getObjects()) do
        if d.type == "Deck" or d.type == "Bag" then
            for _, c in ipairs(d.getObjects()) do
                if c.guid == guid then
                    local achada = d.takeObject({ guid = guid, position = pos, rotation = rot, smooth = false })
                    esperar(0.5)
                    return achada
                end
            end
        end
    end
    error("carta " .. guid .. " nao esta na mesa", 0)
end
local function darItem(cor, slot, guid)
    local p = PONTOS[cor][slot]
    local o = pegar(guid, { p[1], 1.9, p[3] }, FS4.Config.COLOR_INFO[cor].rotY)
    esperar(1)
    onObjectDrop(cor, o) -- o mod so percebe a carta quando alguem a solta
    esperar(3)
    return o
end
-- Guarda a carta fora da mesa, presa e longe das outras, para nao virar um monte com elas.
-- A vaga e conferida na mesa, sem lista a parte: de um monte guardado sobra uma carta solta quando se tira a outra
local function vagaFora()
    local postas, n = {}, 0
    for _, o in ipairs(getObjects()) do
        if o.type == "Card" or o.type == "Deck" then table.insert(postas, o.getPosition()) end
    end
    while true do
        local p, livre = { (n % 20) * 5 - 47, 3, 60 + math.floor(n / 20) * 7 }, true
        for _, q in ipairs(postas) do livre = livre and FS4.TableAPI.distXZ(q, p) > 2 end
        if livre then return p end
        n = n + 1
    end
end
local function guardar(guid)
    local o = pegar(guid, vagaFora())
    o.setLock(true)
    return o
end
local function tirar(guid) guardar(guid) esperar(2.5) end
-- Itens ganhos como recompensa ocupam os espacos que os proximos cenarios usam
local function tirarItens(cor)
    for _, o in ipairs(getObjects()) do
        local dono, espaco = nil, nil
        if o.type == "Card" then dono, espaco = FS4.CardButtons.findCardOwner(o) end
        if dono == cor and espaco >= 4 then tirar(o.getGUID()) end
    end
end
local function esvaziarMao(cor)
    for _ = 1, 15 do
        local c = mao(cor)[1]
        if not c then return end
        FS4.TableAPI.discardCard(c, "LOOT", true)
        esperar(0.6)
    end
    error("a mao nao esvaziou", 0)
end
local function porMonstro(slot, guid)
    local s = FS4.Config.MONSTER_SLOTS[slot]
    pegar(guid, { s.pos.x, 2.6, s.pos.z }) esperar(4)
end
local function vidaMonstro(slot, n) FS4.Combat.getMonsterInfo(slot).counter.call("setValue", n) esperar(0.5) end
local function resolver(dado)
    local t = FS4.Stack.peek()
    if not t then error("nada na Pilha", 0) end
    t.rollBase, t.rollMod = dado, 0
    FS4.Stack.resolveTop("Blue") esperar(1.5)
end
local function atacar(dado) FS4.Combat.rollAttackDie("Blue") resolver(dado) end
local function ordemMonstros()
    local t = {}
    for i, c in ipairs(FS4.TableAPI.getDeckObject("MONSTER").getObjects()) do t[i] = c.guid end
    return t
end
local function escolher(i) FS4_UI_ChoicePick(Player.Blue, nil, "fs4_choice_btn_Blue_" .. i) esperar(1) end
-- Escolhe pelo GUID da carta ou pelo texto inteiro da opcao, abrindo "Ver mais" ate achar: a janela mostra 4 opcoes por vez
local function escolherOpcao(qual)
    local vistas = {}
    for _ = 1, 40 do
        local mais = nil
        for i, o in ipairs((S.pendingChoices.Blue or {}).choices or {}) do
            if o.targetGuid == qual or o.label == qual then return escolher(i) end
            if o.kind == "choicePage" then mais = i end
            table.insert(vistas, o.label)
        end
        if not mais then break end
        escolher(mais)
    end
    error("sem a opcao " .. qual .. " entre: " .. table.concat(vistas, ", "), 0)
end
-- Item no 1o espaco da Loja, reposto antes se ela ainda esta vazia
local function itemDaLoja()
    if not FS4.Shop.getCardInSlot(1) then FS4.Shop.refillEmptySlots("teste", false) esperar(4) end
    return FS4.Shop.getCardInSlot(1).getGUID()
end
-- Ataca o topo dos Monstros, com a carta escolhida pelo teste posta antes no topo do baralho
local function atacarTopo(guid)
    local carta = guardar(guid) esperar(1)
    carta.setLock(false) FS4.TableAPI.putInDeck(carta, "MONSTER", false) esperar(2)
    eq(FS4.DeckLook.deckOrder("MONSTER")[guid], 1, "preparo: a carta no topo do baralho")
    FS4.Combat.attackTopDeck("Blue", 1)
end
-- Poe a Sala no lugar dela e liga as Salas; a que estava la sai
local function porSala(guid)
    local antiga = FS4.TableAPI.getTopCardAt(FS4.Config.DECKS.ROOM.slotPos, 2.2)
    if antiga then FS4.TableAPI.discardCard(antiga, "ROOM", false) esperar(2) end
    local p = FS4.Config.DECKS.ROOM.slotPos
    S.roomsEnabled = true
    local o = pegar(guid, { p.x, 2.6, p.z }) esperar(3)
    return o
end
-- ----------------------------------------------------------------------------
-- Limpeza entre cenarios: o que um cenario deixou (ou nao tirou porque falhou no meio) nao pode
-- estragar os seguintes. Tudo o que nao estava nos espacos no comeco da rodada sai deles, inclusive montes
-- ----------------------------------------------------------------------------
local function copiar(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copiar(x) end
    return t
end
local ESPACOS = { FS4.Config.LOOT_PLAY_POS, FS4.Config.DECKS.ROOM.slotPos }
for _, s in ipairs(FS4.Config.MONSTER_SLOTS) do table.insert(ESPACOS, s.pos) end
for _, c in ipairs(FS4.Config.COLORS) do for _, p in ipairs(PONTOS[c]) do table.insert(ESPACOS, p) end end
local function nosEspacos()
    local lista = {}
    for _, o in ipairs(getObjects()) do
        if (o.type == "Card" or o.type == "Deck") and not o.getLock() then
            local pos = o.getPosition()
            for _, p in ipairs(ESPACOS) do
                if FS4.TableAPI.distXZ(pos, p) <= 1.6 then table.insert(lista, o) break end
            end
        end
    end
    return lista
end
local INICIO = { cartas = {}, moedas = {}, estado = copiar(S) }
for _, o in ipairs(nosEspacos()) do INICIO.cartas[o.getGUID()] = true end
for _, c in ipairs(FS4.Config.COLORS) do INICIO.moedas[c] = FS4.TableAPI.getCoins(c) end

local function limparMesa()
    FS4.Combat.endCombat("teste", true)
    -- Uma carta ainda a caminho so aparece na conferida seguinte
    for _ = 1, 6 do
        local tirou = false
        for _, o in ipairs(nosEspacos()) do
            if not INICIO.cartas[o.getGUID()] then
                o.setPosition(vagaFora()) o.setLock(true)
                tirou = true
            end
        end
        for _, c in ipairs(FS4.Config.COLORS) do
            for _, carta in ipairs(mao(c)) do FS4.TableAPI.discardCard(carta, "LOOT", true) tirou = true esperar(0.2) end
        end
        if not tirou then break end
        esperar(1.5) -- o mod percebe que a carta saiu (vida, espadinha, copias)
    end
    for k in pairs(copiar(S)) do if INICIO.estado[k] == nil then S[k] = nil end end
    local turno = S.turnNumber
    for k, v in pairs(INICIO.estado) do S[k] = copiar(v) end
    S.turnNumber = turno
    for c, n in pairs(INICIO.moedas) do FS4.TableAPI.changeCoins(c, n - FS4.TableAPI.getCoins(c), true, true, true) end
end

-- Recomeca o turno do Azul com dois jogadores, sem Salas. manter = nao tira o que o cenario anterior deixou
local function recomecar(manter)
    if not manter then limparMesa() end
    Turns.enable = false
    FS4.Combat.endCombat("teste", true)
    for _, c in ipairs({ "Blue", "Red" }) do
        if S.pendingDeaths[c] then FS4.Combat.closeDeathAssistant(c, false) end
        FS4.TableAPI.getPlayerCounter(c, "Vida").call("setValue", 2)
    end
    S.started, S.turnNumber, S.activeColor, S.activePlayers = true, (S.turnNumber or 0) + 10, "Blue", { "Blue", "Red" }
    S.roomsEnabled, S.phase, S.monsterDiedThisTurn, S.pendingRoomChoice = false, "ACAO", false, nil
    -- Pilha e janelas que sobraram do cenario anterior
    S.stack, S.pendingChoices, S.pendingTargets, S.pendingChoiceQueue, S.pendingTargetQueue = {}, {}, {}, {}, {}
    S.itemAsks, S.destroyDebts, S.spiderDice, S.compost = {}, {}, {}, 0
    FS4.State.resetTurnCounters()
    esperar(1.5)
end

local CENARIOS = {
    { "Saco de Pancadas: ferido, o coracao volta para 4 no fim do turno", function()
        darItem("Blue", 4, SACO)
        eq(mostra("Blue", "Vida"), "4", "coracao ao entrar")
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 3, "teste") esperar(1.5)
        eq(mostra("Blue", "Vida"), "1", "coracao ferido")
        FS4_UI_EndTurn(Player.Blue) esperar(7)
        eq(S.activeColor, "Red", "vez")
        eq(mostra("Blue", "Vida"), "4", "coracao depois do turno")
    end },
    { "Saco de Pancadas: morto, o coracao volta para 4 no fim do turno", function()
        darItem("Blue", 4, SACO)
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 9, "teste") esperar(3)
        eq(FS4.TableAPI.getLife("Blue"), 0, "vida")
        FS4.Combat.closeDeathAssistant("Blue", true) esperar(8)
        eq(S.activeColor, "Red", "vez")
        eq(mostra("Blue", "Vida"), "4", "coracao depois do turno")
    end },
    { "Cantil Vazio: a espadinha muda quando a mao fica vazia", function()
        tirar(SACO)
        esvaziarMao("Blue")
        FS4.TableAPI.changeCoins("Blue", 5) esperar(1)
        FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true) esperar(2.5)
        eq(#mao("Blue"), 1, "cartas na mao")
        darItem("Blue", 4, CANTIL)
        eq(mostra("Blue", "Ataque"), "1", "espadinha com 1 carta")
        esvaziarMao("Blue") esperar(3)
        eq(mostra("Blue", "Ataque"), "2", "espadinha de mao vazia")
        FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true) esperar(4)
        eq(mostra("Blue", "Ataque"), "1", "espadinha depois de comprar")
        tirar(CANTIL)
    end },
    { "Espadinha igual ao dano tirado do monstro", function()
        local s = FS4.Config.MONSTER_SLOTS[1]
        pegar(MONSTRO, { s.pos.x, 2.6, s.pos.z }) esperar(4)
        S.tempAttackBonusByColor.Blue = 1
        FS4.HUD.refreshAll() esperar(1)
        local espadinha = tonumber(mostra("Blue", "Ataque"))
        eq(espadinha, 2, "espadinha")
        local antes = FS4.Combat.getMonsterInfo(1).vida
        local sorteio = math.random
        math.random = function(a, b) if a == 1 and b == 6 then return 6 end if b then return sorteio(a, b) elseif a then return sorteio(a) end return sorteio() end
        FS4.Combat.startAttack(1, "Blue")
        FS4.Combat.rollAttackDie("Blue")
        math.random = sorteio
        FS4.Stack.resolveTop("Blue") esperar(1.5)
        eq(antes - FS4.Combat.getMonsterInfo(1).vida, espadinha, "dano")
    end },
    { "Filas: a ultima escolha e o ultimo alvo da fila fecham sem erro", function()
        porMonstro(1, MONSTRO)
        local antes = FS4.Combat.getMonsterInfo(1).vida
        for _, n in ipairs({ "A", "B" }) do FS4.CardEngine.openTargetPicker("Blue", n, { kind = "dealDamage", amount = 1 }, "chooseMonster") end
        for _ = 1, 2 do FS4.CardEngine.applyPickedTarget("Blue", "m", 1) esperar(1) end
        eq(antes - FS4.Combat.getMonsterInfo(1).vida, 2, "dano dos dois alvos")
        eq(S.pendingTargets.Blue, nil, "alvo aberto")
        for _, n in ipairs({ "A", "B" }) do FS4.CardEngine.openChoiceModal("Blue", n, { { label = "1c", kind = "gainCoins", amount = 1 } }) end
        for _ = 1, 2 do escolher(1) end
        eq(S.pendingChoices.Blue, nil, "escolha aberta")
        tirar(MONSTRO)
    end },
    { "Olhar cartas: duas janelas em fila fecham sem erro", function()
        for _, d in ipairs({ "LOOT", "TREASURE" }) do FS4.DeckLook.open("Blue", { title = "Teste", deckKey = d, amount = 2, dests = { "KEEP" } }) end
        esperar(2)
        for _ = 1, 2 do
            eq(S.looks.Blue ~= nil, true, "janela de olhar cartas")
            FS4_UI_LookConfirm(Player.Blue, nil, "fs4_look_ok_Blue") esperar(3)
        end
        eq(S.looks.Blue, nil, "janela aberta")
    end },
    { "O Instavel: descartar item da Loja troca a carta do slot", function()
        FS4.Shop.refillEmptySlots("teste", true) esperar(4)
        local antes = FS4.Shop.getCardInSlot(2).getGUID()
        FS4.CardEngine.runEffectDef(FS4.CardsDB["a26af7"].efeitos[1], "Blue", "O Instavel")
        escolher(2) escolher(2) esperar(4)
        local nova = FS4.Shop.getCardInSlot(2)
        eq(nova ~= nil and nova.getGUID() ~= antes, true, "slot 2 com carta nova")
    end },
    { "Pequena Assombracao vai para o Vermelho quando o Azul morre", function()
        local o = darItem("Blue", 4, "0141a7")
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 9, "teste") esperar(4)
        eq(FS4.CardButtons.findCardOwner(o), "Red", "novo dono")
        tirar("0141a7")
    end },
    { "Pedro nao pode ser atacado e o ataque nao e gasto", function()
        porMonstro(1, "689c91")
        FS4.Combat.startAttack(1, "Blue") esperar(1)
        eq(FS4.Combat.isActive(), false, "luta")
        eq(S.attacksRemaining, 1, "ataques")
        tirar("689c91")
    end },
    { "Atacar o topo e revelar Pedro cancela o ataque", function()
        atacarTopo("689c91") esperar(4)
        eq(FS4.Combat.isActive(), false, "luta")
        eq(S.attacksRemaining, 0, "ataques")
        tirar("689c91")
    end },
    { "Atacar o topo e passar a vez na mesma hora nao leva a luta junto", function()
        atacarTopo(MONSTRO) esperar(0.3)
        FS4_UI_EndTurn(Player.Blue) esperar(7)
        eq(S.activeColor, "Red", "vez")
        eq(FS4.Combat.isActive(), false, "luta")
        FS4.Combat.startAttack(1, "Red")
        eq(FS4.Combat.getCurrent().attackerColor, "Red", "o proximo jogador ataca")
    end },
    { "Trocar a Sala no fim do turno nao abre brecha para atacar", function()
        porMonstro(1, MONSTRO)
        S.roomsEnabled = true
        FS4.Rooms.revealInitialRoom(true) esperar(3)
        S.monsterDiedThisTurn = true
        FS4_UI_EndTurn(Player.Blue) esperar(0.5)
        eq(S.pendingRoomChoice ~= nil, true, "pergunta da Sala")
        FS4_UI_RoomSwap(Player.Blue)
        for _ = 1, 60 do
            if S.activeColor ~= "Blue" then break end
            FS4.Combat.startAttack(1, "Blue")
            eq(FS4.Combat.isActive(), false, "luta no fim do turno")
            esperar(0.1)
        end
        esperar(4)
        eq(S.activeColor, "Red", "vez")
        eq(FS4.Combat.isActive(), false, "luta depois")
        S.roomsEnabled = false
        tirar(MONSTRO)
    end },
    { "Chifre curvo jogado da mao: a espadinha acompanha em 1,5 s", function()
        local c = pegar("d50cd2", { 0, 3, 0 }) esperar(1)
        FS4.CardButtons.playLootFromHand(c, "Blue") esperar(1.5)
        FS4.Stack.resolveTop("Blue") esperar(1.5)
        eq(mostra("Blue", "Ataque"), "2", "espadinha")
        tirar("d50cd2")
    end },
    -- Etapa 2: baralho de verdade, contador do monstro e giro da carta podem agir diferente da mesa simulada
    { "Bau Amaldicoado: no 6, o item do Guppy escolhido chega a mesa e o baralho e embaralhado", function()
        porMonstro(1, "afd3ae")
        FS4.MonsterEvents.resolve(1, "Blue") esperar(1)
        resolver(6) esperar(1)
        local alvo
        for i, c in ipairs(S.pendingChoices.Blue.choices) do if c.targetGuid then alvo = c.targetGuid escolher(i) break end end
        eq(alvo ~= nil, true, "ha item do Guppy para escolher")
        esperar(6)
        local item = getObjectFromGUID(alvo)
        eq(item ~= nil and FS4.CardButtons.findCardOwner(item), "Blue", "dono do item")
        tirar(alvo)
    end },
    { "Larvao: ataque 1 cura 2 no contador", function()
        porMonstro(1, "c8a342") vidaMonstro(1, 1)
        FS4.Combat.startAttack(1, "Blue")
        atacar(1)
        eq(FS4.Combat.getMonsterInfo(1).vida, 3, "vida")
        FS4.Combat.endCombat("teste", true) tirar("c8a342")
    end },
    { "O Duque das Moscas: o dano espera a rolagem; 1 previne", function()
        porMonstro(1, "d41fb9")
        FS4.Combat.startAttack(1, "Blue")
        atacar(6)
        eq(FS4.Combat.getMonsterInfo(1).vida, 4, "esperando") resolver(1)
        eq(FS4.Combat.getMonsterInfo(1).vida, 4, "prevenido")
        atacar(6) resolver(2)
        eq(FS4.Combat.getMonsterInfo(1).vida, 3, "aplicado")
        FS4.Combat.endCombat("teste", true) tirar("d41fb9")
    end },
    { "Delirio: morto, volta como a 6a carta do baralho", function()
        porMonstro(1, "a82bb7") vidaMonstro(1, 1)
        local antes = ordemMonstros()
        FS4.Combat.startAttack(1, "Blue")
        atacar(6) esperar(14)
        local agora = ordemMonstros()
        -- Se havia um monstro coberto por ele, o slot nao e reposto e o baralho nao anda
        local andou = FS4.Combat.getMonsterInfo(1).guid == antes[1] and 1 or 0
        for i = 1, 5 - andou do eq(agora[i], antes[i + andou], "posicao " .. i) end
        eq(agora[6 - andou], "a82bb7", "posicao do Delirio")
        eq(agora[7 - andou], antes[6], "a carta seguinte")
        -- A recompensa sao 2 tesouros: cada um no seu espaco, e nao um em cima do outro
        eq(#FS4.Combat.getDestroyableItems("Blue"), 2, "tesouros na mesa")
        tirarItens("Blue")
    end },
    { "Gurdy Jr.: girar um item fere quem o ataca", function()
        porMonstro(1, "b080e7")
        local item = darItem("Blue", 4, "33bd1b")
        FS4.Combat.startAttack(1, "Blue")
        eq(FS4.Combat.isActive() and S.combat.monsterGuid, "b080e7", "luta")
        eq(FS4.CardButtons.findCardOwner(item), "Blue", "dono do item")
        local rot = FS4.Config.COLOR_INFO.Blue.rotY
        FS4.CardButtons.onPlayerRotated(item, rot + 90, rot, "Blue") esperar(1.5)
        eq(FS4.TableAPI.getLife("Blue"), 1, "vida")
        FS4.Combat.endCombat("teste", true) FS4.Stack.clearAll("Blue") tirar("33bd1b") tirar("b080e7")
    end },
    -- Etapa 3: animacao da morte, procura no baralho, descarte e almas podem agir diferente da mesa simulada
    { "Espreitador: O Inchado sai do baralho para o slot escolhido", function()
        porMonstro(1, "2269e1") vidaMonstro(1, 1)
        FS4.Combat.startAttack(1, "Blue")
        atacar(6) esperar(6)
        eq(S.pendingChoices.Blue ~= nil, true, "janela do slot")
        escolher(1) esperar(7)
        eq(FS4.Combat.getMonsterInfo(1).guid, "91d04a", "slot 1")
        eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "alma")
        eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
        tirar("2269e1") tirar("91d04a") tirarItens("Blue")
    end },
    { "Monstro Encantado: a alma passa pelo descarte e vai para o outro jogador", function()
        porMonstro(1, "3d2b30") vidaMonstro(1, 1)
        FS4.Combat.startAttack(1, "Blue")
        atacar(6) esperar(9)
        eq(FS4.TableAPI.countPlayerSouls("Red"), 1, "alma do Vermelho")
        eq(FS4.TableAPI.countPlayerSouls("Blue"), 0, "alma do Azul")
        tirar("3d2b30") tirarItens("Blue")
    end },
    { "Pedro: morre junto com outro monstro e o slot e reposto", function()
        porMonstro(1, "689c91") porMonstro(2, "fa258e") vidaMonstro(2, 1)
        FS4.Combat.startAttack(2, "Blue")
        atacar(5) esperar(12)
        local i = FS4.Combat.getMonsterInfo(1)
        eq(i.ocupado, true, "slot 1") eq(i.guid ~= "689c91", true, "Pedro saiu")
        tirar("689c91") tirar("fa258e")
    end },
    { "Pa da Mamae: entra deitada, rouba a alma e vai para o descarte", function()
        local p = PONTOS.Red[17]
        pegar("a0bbdd", { p[1], 1.9, p[3] }) esperar(2)
        local pa = darItem("Blue", 4, "99e4f7")
        FS4.HUD.refreshAll() esperar(3)
        local rot = FS4.Config.COLOR_INFO.Blue.rotY
        local giro = (pa.getRotation().y - rot) % 360
        eq(giro > 60 and giro < 120, true, "deitada (" .. tostring(giro) .. ")")
        FS4.CardEngine.pickVictimWith("soul", "Blue", "Pa da Mamae", { kind = "stealChosenSoul", destroyGuid = "99e4f7" })
        FS4.CardEngine.applyPickedTarget("Blue", "p", 1) esperar(4)
        eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "alma do Azul")
        eq(FS4.CardEngine.hasBoardGuid("Blue", "99e4f7"), false, "Pa destruida")
        tirar("a0bbdd") tirar("99e4f7")
    end },
    -- Etapa 4: contador do monstro, menu da Sala, recarga e monte de descarte podem agir diferente da mesa simulada
    { "Campeoes Vermelhos: o contador mostra +1, cura ate o novo maximo e volta sem a Sala", function()
        porMonstro(1, "c8a342")
        local vida = FS4.Combat.getMonsterInfo(1).vida
        porSala("45657e")
        eq(FS4.Combat.getMonsterInfo(1).counter.getButtons()[1].label, tostring(vida + 1), "contador")
        vidaMonstro(1, 1)
        FS4.Combat.getMonsterInfo(1).counter.call("FS4_curarMonstro") esperar(1)
        eq(FS4.Combat.getMonsterInfo(1).vida, vida + 1, "curado")
        tirar("45657e") esperar(2)
        eq(FS4.Combat.getMonsterInfo(1).vida, vida, "sem a Sala")
        tirar("c8a342")
    end },
    { "Gus: menu, rolagem para entrar, ataque junto, recompensa, alma e Sala nova", function()
        local o = porSala("6f4e00")
        eq(FS4.CardButtons.findCardOwner(o), "ROOM", "dono")
        FS4.Combat.startItemAttack("6f4e00", "Blue") esperar(0.5)
        eq(FS4.Stack.peek().ownerColor, "Red", "quem rola") resolver(5)
        atacar(6)
        eq(S.combat.monsterHP, 8, "ataque do Azul")
        eq(FS4.Stack.peek().fightRoll, "helper", "ataque do Vermelho")
        S.combat.monsterHP = 1
        resolver(3) esperar(10)
        eq(FS4.Combat.isActive(), false, "luta")
        eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "alma do jogador ativo") eq(FS4.TableAPI.countPlayerSouls("Red"), 0, "alma de quem matou")
        eq(#FS4.Combat.getDestroyableItems("Red") >= 1, true, "tesouro do Vermelho")
        eq(#FS4.Combat.getDestroyableItems("Blue") >= 1, true, "tesouro do Azul")
        eq(FS4.Rooms.getActiveRoomGuid() ~= nil and FS4.Rooms.getActiveRoomGuid() ~= "6f4e00", true, "Sala nova")
        S.roomsEnabled = false
        tirar("6f4e00") tirarItens("Blue") tirarItens("Red")
    end },
    { "Peso Pesado: dois itens virados, recarrega so o escolhido", function()
        local a, b = darItem("Red", 4, "004a9d"), darItem("Red", 5, "33bd1b")
        porSala("8064c8")
        local rot = FS4.Config.COLOR_INFO.Red.rotY
        for _, c in ipairs({ a, b }) do c.setRotation({ 0, rot + 90, 0 }) end
        esperar(1)
        FS4_UI_EndTurn(Player.Blue) esperar(6)
        eq(FS4.CardButtons.isCardTapped(a, "Red") and FS4.CardButtons.isCardTapped(b, "Red"), true, "esperam a escolha")
        FS4_UI_ChoicePick(Player.Red, nil, "fs4_choice_btn_Red_2") esperar(2)
        eq(FS4.CardButtons.isCardTapped(a, "Red"), true, "o outro")
        eq(FS4.CardButtons.isCardTapped(b, "Red"), false, "o escolhido")
        tirar("8064c8") tirar("004a9d") tirar("33bd1b")
    end },
    { "Intervencao Divina: o monstro chega ao slot e o ataque pode ser cancelado", function()
        porSala("ca240a")
        atacarTopo(MONSTRO) esperar(4)
        eq(FS4.Combat.isActive(), false, "espera a escolha")
        escolher(2)
        eq(FS4.Combat.isActive(), false, "luta")
        eq(S.attacksRemaining, 0, "ataques")
        eq(FS4.Combat.getMonsterInfo(1).guid, MONSTRO, "monstro no slot")
        tirar("ca240a") tirar(MONSTRO)
    end },
    { "Maldicao dos Sem Almas: o monstro com alma vai para o descarte, e a Maldicao passa ao outro", function()
        local m = pegar("6fd940", { PONTOS.Blue[15][1], 1.9, PONTOS.Blue[15][3] }) esperar(2)
        porMonstro(1, "a0bbdd") vidaMonstro(1, 1)
        FS4.Combat.startAttack(1, "Blue")
        atacar(6) esperar(9)
        eq(FS4.TableAPI.countPlayerSouls("Blue"), 0, "alma")
        eq(FS4.Combat.getMonsterInfo(1).guid ~= "a0bbdd", true, "slot")
        FS4.TableAPI.discardCard(m, "MONSTER", false) esperar(3)
        eq(FS4.CardEngine.hasBoardGuid("Red", "6fd940"), true, "Vermelho recebeu")
        tirar("6fd940") tirar("a0bbdd") tirarItens("Blue")
    end },
    { "O Acoite: chicote previne; recuar da 1 loot e o dano entra no contador", function()
        porMonstro(1, "12a90b")
        FS4.Combat.startAttack(1, "Blue") atacar(6)
        eq(FS4.Combat.getMonsterInfo(1).vida, 3, "o dano espera a votacao")
        escolher(1) FS4_UI_ChoicePick(Player.Red, nil, "fs4_choice_btn_Red_1") esperar(1.5)
        eq(FS4.Combat.getMonsterInfo(1).vida, 3, "chicote") eq(mostra("Red", "Vida"), "1", "coracao do Vermelho")
        local n = #mao("Blue")
        atacar(6) escolher(2) FS4_UI_ChoicePick(Player.Red, nil, "fs4_choice_btn_Red_2") esperar(2.5)
        eq(FS4.Combat.getMonsterInfo(1).vida, 2, "recuar") eq(#mao("Blue"), n + 1, "loot")
        FS4.Combat.endCombat("teste", true) tirar("12a90b")
    end },
    { "Assombracao Amaldicoada: dois dados, o Vermelho escolhe, a rerrolagem tambem", function()
        porMonstro(1, "bebd38")
        FS4_onDiceRolled({ color = "Blue", value = 2 }) esperar(0.5)
        local t = FS4.Stack.peek()
        for _ = 1, 40 do if t.dice then break end FS4.Stack.rerollTop("Blue") esperar(0.2) end
        eq(#t.dice, 2, "dados")
        FS4.Stack.resolveTop("Red") -- se ninguem esta na cadeira do Vermelho, vale o primeiro dado
        if FS4.Stack.count() > 0 then
            local b = t.dice[2]
            FS4_UI_ChoicePick(Player.Red, nil, "fs4_choice_btn_Red_2") esperar(1)
            eq(t.rollBase, b, "dado escolhido") FS4.Stack.resolveTop("Blue")
        end
        esperar(1)
        eq(FS4.Stack.peek() ~= t, true, "saiu da Pilha") eq(S.pendingChoices.Red, nil, "janela")
        tirar("bebd38")
    end },
    { "Irmas Vis: o outro jogador ataca junto e ganha 1 tesouro quando ela morre", function()
        porMonstro(1, "1bbbee") vidaMonstro(1, 2)
        FS4.Combat.startAttack(1, "Blue") atacar(6)
        eq(FS4.Stack.peek().ownerColor, "Red", "o Vermelho rola")
        resolver(6) esperar(8)
        eq(FS4.Combat.isActive(), false, "luta")
        eq(#FS4.Combat.getDestroyableItems("Red") >= 1, true, "tesouro do Vermelho")
        eq(#FS4.Combat.getDestroyableItems("Blue") >= 1, true, "tesouro do Azul")
        tirar("1bbbee") tirarItens("Blue") tirarItens("Red")
    end },
    { "Ultra Greed: quem ataca junto e mata leva as 40 moedas, e a alma e do jogador ativo", function()
        porMonstro(1, "9c8b15") vidaMonstro(1, 2)
        local b, r = FS4.TableAPI.getCoins("Blue"), FS4.TableAPI.getCoins("Red")
        FS4.Combat.startAttack(1, "Blue") atacar(6) resolver(6) esperar(6)
        eq(FS4.TableAPI.getCoins("Red"), r + 40, "moedas do Vermelho") eq(FS4.TableAPI.getCoins("Blue"), b, "moedas do Azul")
        eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "alma do Azul") eq(FS4.TableAPI.countPlayerSouls("Red"), 0, "alma do Vermelho")
        tirar("9c8b15") FS4.TableAPI.changeCoins("Red", -40)
    end },
    { "Sobra de Olho da Mamae: o Vermelho muda o alvo do ataque do Azul", function()
        darItem("Red", 4, "3003de")
        porMonstro(1, MONSTRO) porMonstro(2, "c8a342")
        FS4.Combat.startAttack(1, "Blue") esperar(1)
        eq(FS4.Combat.isActive(), false, "espera a resposta")
        FS4_UI_ChoicePick(Player.Red, nil, "fs4_choice_btn_Red_2") esperar(1)
        eq(S.combat.monsterGuid, "c8a342", "novo alvo")
        FS4.Combat.endCombat("teste", true) tirar("3003de") tirar(MONSTRO) tirar("c8a342")
    end },
    { "Rivalidade Entre Irmaos: girar, escolher, atacar junto e ganhar tambem", function()
        local o = darItem("Blue", 4, "398bf0")
        porMonstro(1, "c8a342") vidaMonstro(1, 2)
        FS4.CardButtons.handleActivateClick(o, "Blue") esperar(1)
        if FS4.Stack.count() > 0 then FS4.Stack.resolveTop("Blue") esperar(1) end
        FS4_UI_TargetPick(Player.Blue, nil, "fs4_target_p_Blue_1") esperar(1)
        local b, r = FS4.TableAPI.getCoins("Blue"), FS4.TableAPI.getCoins("Red")
        FS4.Combat.startAttack(1, "Blue") atacar(6) resolver(6) esperar(6)
        eq(FS4.TableAPI.getCoins("Blue"), b + 7, "moedas do Azul") eq(FS4.TableAPI.getCoins("Red"), r + 7, "moedas do Vermelho")
        tirar("398bf0") tirar("c8a342")
    end },
    { "Krampus: segura a vez ate ser atacado, e atacar outro nao serve", function()
        porMonstro(1, "2196fc") porMonstro(2, MONSTRO)
        FS4_UI_EndTurn(Player.Blue) esperar(2)
        eq(S.activeColor, "Blue", "a vez")
        FS4.Combat.startAttack(2, "Blue") eq(FS4.Combat.isActive(), false, "outro alvo")
        FS4.Combat.startAttack(1, "Blue") eq(FS4.Combat.isActive(), true, "Krampus")
        FS4.Combat.endCombat("teste", true)
        FS4_UI_EndTurn(Player.Blue) esperar(7)
        eq(S.activeColor, "Red", "a vez passou")
        tirar("2196fc") tirar(MONSTRO)
    end },
    { "Cavaleiro Sem-Cabeca: evita a morte e o contador volta para 2", function()
        porMonstro(1, "be90fb") vidaMonstro(1, 1)
        S.headlessRevived = false
        FS4.Combat.startAttack(1, "Blue") atacar(6) esperar(1)
        eq(FS4.Combat.getMonsterInfo(1).vida, 2, "vida") eq(FS4.Combat.isActive(), true, "a luta segue")
        FS4.Combat.endCombat("teste", true) tirar("be90fb")
    end },
    { "A Sereia: o botao Atacar Jogador aparece, a luta usa os dois contadores e some depois", function()
        FS4.HUD.refreshAll() esperar(1)
        eq(UI.getAttribute("fs4_pvp_bar", "active"), "false", "botao sem carta que permita")
        porMonstro(1, "7b3f82") esperar(1.5)
        eq(UI.getAttribute("fs4_pvp_bar", "active"), "true", "botao com A Sereia")
        FS4_UI_AttackPlayer(Player.Blue) esperar(1)
        eq(S.combat.targetColor, "Red", "atacado") eq(S.combat.rollNeeded, 4, "dado")
        eq(UI.getAttribute("fs4_pvp_bar", "active"), "false", "botao durante a luta")
        eq(UI.getAttribute("fs4_combat_bar", "active"), "true", "faixa de combate")
        atacar(4) eq(mostra("Red", "Vida"), "1", "coracao do atacado")
        atacar(3) eq(mostra("Blue", "Vida"), "1", "coracao do atacante")
        FS4.Combat.endCombat("teste", true) tirar("7b3f82")
    end },
    { "Battle Royale: o morto escolhe o item que vai para a mesa do Azul", function()
        porSala("acbda9") darItem("Red", 4, CANTIL)
        FS4_UI_AttackPlayer(Player.Blue) esperar(1)
        eq(S.combat.rollNeeded, 3, "dado")
        FS4.TableAPI.getPlayerCounter("Red", "Vida").call("setValue", 1) esperar(0.5)
        atacar(3) esperar(2)
        eq(FS4.Combat.isActive(), false, "luta") eq(S.activeColor, "Blue", "a vez continua")
        local pd = S.pendingDeaths.Red
        eq(pd and pd.giveTo, "Blue", "quem recebe")
        local qual = nil
        for i, it in ipairs(pd.items) do if it.guid == CANTIL then qual = i end end
        FS4_UI_DeathDestroyItem(Player.Red, nil, "fs4_death_item_Red_" .. tostring(qual)) esperar(4)
        eq(FS4.CardButtons.findCardOwner(getObjectFromGUID(CANTIL)), "Blue", "dono do item")
        tirar("acbda9") tirar(CANTIL)
    end },
    { "Luxuria de Sangue! (evento): sai do baralho, da um ataque extra contra o Vermelho e segura a vez", function()
        atacarTopo("a0f6af") esperar(5)
        eq(S.attacksRemaining, 1, "so o extra: revelar o evento usou o ataque da vez")
        eq(FS4.Combat.isActive(), false, "luta")
        FS4_UI_EndTurn(Player.Blue) esperar(2)
        eq(S.activeColor, "Blue", "a vez")
        FS4_UI_AttackPlayer(Player.Blue) esperar(1)
        eq(S.combat.targetColor, "Red", "atacado") eq(S.attacksRemaining, 0, "ataques")
        FS4.Combat.endCombat("teste", true)
        FS4_UI_EndTurn(Player.Blue) esperar(7)
        eq(S.activeColor, "Red", "a vez passou")
    end },
    { "Facada nas Costas: so contra quem tem mais almas, e matar da 1 loot", function()
        darItem("Blue", 4, "5a83e1") esperar(1.5)
        eq(UI.getAttribute("fs4_pvp_bar", "active"), "false", "botao com almas iguais")
        local p = PONTOS.Red[17]
        local alma = pegar("a0bbdd", { p[1], 1.9, p[3] }, FS4.Config.COLOR_INFO.Red.rotY) esperar(3)
        eq(FS4.TableAPI.countPlayerSouls("Red") >= 1, true, "alma do Vermelho")
        eq(UI.getAttribute("fs4_pvp_bar", "active"), "true", "botao com mais almas")
        FS4_UI_AttackPlayer(Player.Blue) esperar(1)
        FS4.TableAPI.getPlayerCounter("Red", "Vida").call("setValue", 1) esperar(0.5)
        local n = #mao("Blue")
        atacar(3) esperar(3)
        eq(#mao("Blue"), n + 1, "loot por matar")
        tirar("5a83e1") tirar("a0bbdd")
    end },
    { "Mega Satan: o unico vivo no fim do turno ganha a partida", function()
        porMonstro(1, "75f5ab")
        FS4.CardEngine.dealNonCombatDamageToPlayer("Red", 9, "teste") esperar(2)
        FS4_UI_EndTurn(Player.Blue) esperar(3)
        local venceu = S.winnerColor
        S.winnerColor = nil
        eq(venceu, "Blue", "vencedor")
        esperar(5) tirar("75f5ab")
    end },
    -- Etapa 7: o que depende da fisica, das maos e dos baralhos do jogo de verdade
    { "Sacola do Keeper: 14c ao ganhar, e pagar 4c leva a carta ao Vermelho", function()
        local m = FS4.TableAPI.getCoins("Blue")
        local o = darItem("Blue", 4, "6a71c9")
        eq(FS4.TableAPI.getCoins("Blue"), m + 14, "moedas")
        FS4.CardButtons.handlePayClick(o, "Blue", 1) esperar(1)
        FS4.Stack.resolveTop("Blue") esperar(1) escolher(1) esperar(3)
        eq(FS4.CardButtons.findCardOwner(getObjectFromGUID("6a71c9")), "Red", "dono")
        eq(FS4.TableAPI.getCoins("Blue"), m + 10, "pagou 4")
        tirar("6a71c9")
    end },
    { "Massa de Modelar: vira Enxofre, a nota aparece na carta e some ao sair de jogo", function()
        darItem("Red", 4, "c8a151")
        local o = darItem("Blue", 4, "79d4c2")
        FS4.CardEngine.executeEffect({ kind = "becomeCopy", targetGuid = "c8a151", cardGuid = "79d4c2", permanent = true }, "Blue", "Massa de Modelar") esperar(3)
        eq(o.getDescription():find("Copia de Enxofre", 1, true) ~= nil, true, "nota na descricao")
        eq(mostra("Blue", "Ataque"), "2", "espadinha")
        tirar("79d4c2") esperar(4)
        eq(getObjectFromGUID("79d4c2").getDescription():find("Copia de", 1, true), nil, "nota depois de sair")
        tirar("c8a151")
    end },
    { "Adubo: o proximo loot, inteiro, sai do topo do descarte", function()
        FS4.TableAPI.drawLootToPlayer("Blue", 2) esperar(3)
        local a, b = mao("Blue")[1], mao("Blue")[2]
        FS4.TableAPI.discardCard(a, "LOOT", true) esperar(2)
        FS4.TableAPI.discardCard(b, "LOOT", true) esperar(3)
        local pilha = FS4.TableAPI.getDiscardObject("LOOT").getObjects()
        local topo, segunda, n = pilha[#pilha].guid, pilha[#pilha - 1].guid, #mao("Blue")
        S.compost = 1
        FS4.TableAPI.drawLootToPlayer("Blue", 2) esperar(4)
        eq(#mao("Blue"), n + 2, "cartas na mao")
        local veio = 0
        for _, c in ipairs(mao("Blue")) do if c.getGUID() == topo or c.getGUID() == segunda then veio = veio + 1 end end
        eq(veio, 2, "as duas cartas de cima do descarte vieram")
        eq(S.compost, 0, "so uma vez")
    end },
    { "Martelo de Leilao: o Vermelho cobre, paga e leva o item; a Loja repoe", function()
        FS4.TableAPI.changeCoins("Red", 5, true, true) esperar(1)
        local item = itemDaLoja()
        local azul, vermelho = FS4.TableAPI.getCoins("Blue"), FS4.TableAPI.getCoins("Red")
        FS4.CardEngine.executeEffect({ kind = "auction", cardGuid = "d36db6" }, "Blue", "Martelo de Leilao") esperar(1)
        escolher(1) esperar(1)
        eq(S.pendingChoices.Red.choices[3].label, "Oferecer 2¢", "opcao")
        FS4.CardEngine.pickChoice("Red", 3) esperar(5)
        eq(FS4.CardButtons.findCardOwner(getObjectFromGUID(item)), "Red", "dono")
        eq(FS4.TableAPI.getCoins("Red"), vermelho - 2, "Vermelho pagou")
        eq(FS4.TableAPI.getCoins("Blue"), azul + 2, "Azul recebeu")
        eq(FS4.TableAPI.isValid(FS4.Shop.getCardInSlot(1)), true, "Loja reposta")
        tirar(item)
    end },
    { "Aranha Mutante: o proximo dado vira 4 e o dono escolhe", function()
        FS4.CardEngine.executeEffect({ kind = "mutantSpider" }, "Blue", "Aranha Mutante")
        local sorteio, i, v = math.random, 0, { 6, 3, 2 }
        math.random = function(a, b) if b == 6 then i = i + 1 return v[i] or 1 end return sorteio(a, b) end
        FS4_onDiceRolled({ color = "Red", value = 1 })
        math.random = sorteio esperar(1)
        eq(#S.pendingChoices.Blue.choices, 4, "opcoes")
        escolher(2)
        eq(FS4.Stack.peek().rollBase, 6, "valor")
    end },
    { "Olho do Guppy: abre as maos e volta ao normal quando sai", function()
        local antes = Hands and Hands.hiding
        FS4.TableAPI.drawLootToPlayer("Blue", 1) esperar(2)
        darItem("Blue", 4, "975ef5") esperar(2)
        -- Quem ve o que so da para conferir com outra pessoa conectada
        if Hands then eq(Hands.hiding, 3, "maos abertas") end
        tirar("975ef5") esperar(3)
        if Hands then eq(Hands.hiding, antes, "maos depois") end
        eq(next(S.handHidden), nil, "cartas ainda escondidas")
    end },
    -- Etapa 8a: cartas de dois lados, baralhos e contadores dos itens iniciais
    { "Anima Sola: virar de verdade, recarregar sem desvirar e lutar contra o verso", function()
        local A = "3dcef8"
        local carta = darItem("Blue", 4, A)
        FS4.CardEngine.executeEffect({ kind = "animaSola", cardGuid = A }, "Blue", "Anima Sola") esperar(3)
        eq(FS4.TableAPI.isFlipped(carta), true, "virou")
        FS4_UI_EndTurn(Player.Blue) esperar(8)
        eq(S.activeColor, "Red", "vez")
        eq(FS4.TableAPI.isFlipped(carta), true, "a recarga nao desvira")
        eq(FS4.CardButtons.findCardOwner(carta), "Blue", "dono")
        FS4.Combat.startItemAttack(A, "Red") esperar(1)
        local dado, atk = FS4.Combat.getShownStats(S.combat)
        eq(dado .. "/" .. atk, "3/2", "dado e ataque do verso")
        FS4.Combat.endCombat("teste", true)
        carta.setRotation({ 0, FS4.Config.COLOR_INFO.Blue.rotY, 0 }) esperar(1)
        tirar(A)
    end },
    { "O Enigma: o verso tem 1 de vida e 2 de ataque no coracao e na espadinha", function()
        local E = "b9fe1b"
        local carta = darItem("Blue", 1, E)
        eq(mostra("Blue", "Vida"), "2", "vida da frente")
        FS4.CardEngine.executeEffect({ kind = "vireDeath" }, "Blue", "Vire") esperar(3)
        eq(FS4.TableAPI.isFlipped(carta), true, "virou")
        eq(mostra("Blue", "Ataque"), "2", "espadinha do verso")
        FS4_UI_EndTurn(Player.Blue) esperar(8)
        eq(mostra("Blue", "Vida"), "1", "coracao do verso")
        eq(FS4.TableAPI.isFlipped(carta), true, "continua virado")
        carta.setRotation({ 0, FS4.Config.COLOR_INFO.Blue.rotY, 0 }) esperar(1)
        tirar(E)
        eq(mostra("Blue", "Ataque"), "1", "espadinha sem o Enigma")
    end },
    { "A Maldicao: topo do baralho vai ao descarte e volta para o topo", function()
        local antes = FS4.TableAPI.getDeckObject("TREASURE").getObjects()
        local a, z = antes[1].guid, antes[#antes].guid
        FS4.CardEngine.executeEffect({ kind = "millDeckPick", deckKey = "TREASURE" }, "Blue", "A Maldicao") esperar(3)
        eq(#FS4.TableAPI.getDeckObject("TREASURE").getObjects(), #antes - 1, "uma carta saiu")
        FS4.CardEngine.executeEffect({ kind = "raiseDiscardPick", deckKey = "TREASURE" }, "Blue", "A Maldicao") esperar(3)
        local depois = FS4.TableAPI.getDeckObject("TREASURE").getObjects()
        eq(#depois, #antes, "voltou")
        eq(depois[1].guid == a and depois[#depois].guid == z, true, "a mesma carta no topo")
    end },
    { "Fundo do baralho: os Tesouros recusados pelo Eden nao ficam no topo", function()
        local carta
        FS4.TableAPI.drawTopToPosition("TREASURE", { x = 40, y = 3, z = 60 }, { 0, 180, 0 }, function(c) carta = c end) esperar(3)
        local g = carta.getGUID()
        FS4.TableAPI.putInDeck(carta, "TREASURE", true) esperar(2)
        local outra
        FS4.TableAPI.drawTopToPosition("TREASURE", { x = 40, y = 3, z = 60 }, { 0, 180, 0 }, function(c) outra = c end) esperar(3)
        eq(outra.getGUID() ~= g, true, "o topo e outra carta")
        FS4.TableAPI.putInDeck(outra, "TREASURE", false) esperar(2)
    end },
    { "Hipercoagulacao e Abismo: os pontos mudam o coracao e a espadinha", function()
        darItem("Blue", 4, "682df3") darItem("Blue", 5, "0c2bf7")
        FS4.CustomCards.setCounters("682df3", 2) FS4.CustomCards.setCounters("0c2bf7", 4) esperar(3)
        eq(mostra("Blue", "Vida"), "4", "coracao") eq(mostra("Blue", "Ataque"), "3", "espadinha")
        FS4.CustomCards.setCounters("682df3", 0) FS4.CustomCards.setCounters("0c2bf7", 0) esperar(3)
        eq(mostra("Blue", "Vida"), "2", "coracao sem pontos") eq(mostra("Blue", "Ataque"), "1", "espadinha sem pontos")
        tirar("682df3") tirar("0c2bf7")
    end },
    { "Descartar da mao: a janela mostra todas as cartas e a escolhida sai", function()
        esvaziarMao("Blue")
        FS4.TableAPI.drawLootToPlayer("Blue", 6, nil, true) esperar(5)
        FS4.CardEngine.executeEffect({ kind = "forceDiscardLoot", amount = 1 }, "Blue", "teste") esperar(1)
        local lista = S.pendingChoices.Blue.choices
        eq(#lista, 4, "opcoes na primeira pagina") -- 3 cartas e o botao da pagina seguinte
        escolher(4) escolher(1) esperar(2)
        eq(#mao("Blue"), 5, "mao")
    end },
    -- Etapa 8b: loots
    { "Dois loots na Pilha viram um monte, e os dois chegam ao descarte", function()
        for _, g in ipairs({ "f84102", "4206ed" }) do
            pegar(g, { 60, 3, 60 }) esperar(1) S.lootPlaysRemaining = 2
            FS4.CardButtons.playLootFromHand(getObjectFromGUID(g), "Blue") esperar(2)
        end
        resolver() resolver() esperar(3)
        local pilha, achou = FS4.TableAPI.getDiscardObject("LOOT"), 0
        for _, x in ipairs(pilha.type == "Deck" and pilha.getObjects() or {}) do if x.guid == "f84102" or x.guid == "4206ed" then achou = achou + 1 end end
        eq(achou, 2, "cartas no descarte de Loot")
    end },
    { "Alma Perdida vira alma, e O Sol vai para o fundo do baralho", function()
        local antes = FS4.TableAPI.countPlayerSouls("Blue")
        for _, g in ipairs({ "16f3be", "c68ee3" }) do
            pegar(g, { 60, 3, 60 }) esperar(1) S.lootPlaysRemaining = 2
            FS4.CardButtons.playLootFromHand(getObjectFromGUID(g), "Blue") esperar(2) resolver() esperar(3)
        end
        eq(FS4.TableAPI.countPlayerSouls("Blue"), antes + 1, "almas")
        eq(S.extraTurnForColor, "Blue", "turno extra") S.extraTurnForColor = nil
        local cartas = FS4.TableAPI.getDeckObject("LOOT").getObjects()
        eq(cartas[#cartas].guid, "c68ee3", "carta do fundo")
        tirar("16f3be")
    end },
    { "Sacola do Almoco: o ponto da +1 de vida no coracao, e a vida sai junto com ele", function()
        darItem("Blue", 4, "e53888")
        FS4.CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = "e53888", itemOwnerColor = "Blue" }, "Blue", "teste") esperar(3)
        eq(mostra("Blue", "Vida"), "3", "coracao com o ponto")
        FS4.CustomCards.setCounters("e53888", 0) esperar(3)
        eq(mostra("Blue", "Vida"), "2", "coracao sem o ponto")
        tirar("e53888")
    end },
    { "Joker com 12 cartas: tres fileiras de copias e doze linhas na janela", function()
        esvaziarMao("Red")
        FS4.TableAPI.drawLootToPlayer("Red", 12, nil, true) esperar(8)
        FS4.CardEngine.KINDS.stealHandLoot({ casterColor = "Blue" }, "Red", "Joker") esperar(3)
        eq(#S.looks.Blue.cards, 12, "cartas mostradas")
        eq(UI.getAttribute("fs4_look_row_Blue_12", "active"):lower(), "true", "linha 12 da janela")
        FS4_UI_LookConfirm(Player.Blue, nil, "fs4_look_ok_Blue") esperar(2)
        eq(#mao("Red"), 12, "mao de quem foi olhado") esvaziarMao("Red")
    end },
    { "Limite de 10 cartas: passar a vez com 12 abre a janela e o descarte sai da mao", function()
        esvaziarMao("Blue")
        FS4.TableAPI.drawLootToPlayer("Blue", 12, nil, true) esperar(8)
        FS4.Loots.handLimit("Blue") esperar(1)
        escolher(1) esperar(1) escolher(1) esperar(2)
        eq(#mao("Blue"), 10, "mao") eq(S.pendingChoices.Blue, nil, "janela") esvaziarMao("Blue")
    end },
    -- Etapa 8c: tesouros
    { "Bola da Amizade: o monstro sai da mesa, fica guardado e volta para o espaco", function()
        porMonstro(1, "9c8b15")
        darItem("Blue", 4, "77d4fb")
        FS4.CardEngine.KINDS.friendBall({ cardGuid = "77d4fb" }, "Blue", "Bola da Amizade") esperar(1)
        for i, o in ipairs(S.pendingChoices.Blue.choices) do if o.targetGuid == "9c8b15" then escolher(i) break end end
        esperar(3)
        local m = getObjectFromGUID("9c8b15")
        eq(m ~= nil, true, "a carta existe")
        local p, s = m.getPosition(), FS4.Config.MONSTER_SLOTS[1].pos
        eq(math.abs(p.x - s.x) + math.abs(p.z - s.z) > 3, true, "saiu do espaco")
        eq(m.getLock(), true, "travado")
        eq(getObjectFromGUID("77d4fb").getDescription():find(FS4.CardsDB["9c8b15"].nome, 1, true) ~= nil, true, "nome na descricao da Bola")
        S.treasureKeep.balls = {} m.setLock(false) tirar("9c8b15") tirar("77d4fb")
    end },
    { "Terra Sagrada: a ultima carta descartada volta para a mao", function()
        esvaziarMao("Blue")
        for _, g in ipairs({ "494db9", "39d466" }) do local o = guardar(g) o.setLock(false) esperar(1) FS4.TableAPI.discardCard(o, "LOOT", false) esperar(3) end
        FS4.ItemAsks.takeTopDiscard("Blue") esperar(2)
        eq(#mao("Blue"), 1, "mao") eq(mao("Blue")[1].getGUID(), "39d466", "carta de cima") esvaziarMao("Blue")
    end },
    { "Reabastecer: descarta um item da Loja e outro entra no lugar", function()
        local antes = itemDaLoja()
        FS4.CardEngine.KINDS.restock({}, "Blue", "Reabastecer") esperar(1)
        escolher(1) esperar(3)
        eq(FS4.Shop.getCardInSlot(1).getGUID() ~= antes, true, "carta nova na Loja")
        eq(S.pendingChoices.Blue ~= nil, true, "pode continuar")
    end },
    { "Dois de Paus: 2 loots viram 4", function()
        esvaziarMao("Red") S.doubleLootColor = "Red"
        FS4.TableAPI.drawLootToPlayer("Red", 2, nil, true) esperar(5)
        eq(#mao("Red"), 4, "mao") S.doubleLootColor = nil esvaziarMao("Red")
    end },
    { "Sombra e Papai Assombrado: painel do morto, item escolhido e carta entregue", function()
        tirarItens("Red") tirarItens("Blue")
        darItem("Blue", 4, "838851") darItem("Red", 4, "8b2bea") darItem("Red", 5, "ab06ff") darItem("Red", 6, "a6f499")
        FS4.CardEngine.dealNonCombatDamageToPlayer("Red", 20, "teste") esperar(4)
        eq(FS4.CardButtons.findCardOwner(getObjectFromGUID("8b2bea")), "Blue", "Assombrada entregue antes da pena")
        eq(tostring(UI.getValue("fs4_death_status_Red")):find("Sombra", 1, true) ~= nil, true, "o painel avisa quem escolhe")
        local i = S.pendingChoices.Blue.choices[1].targetGuid == "a6f499" and 1 or 2
        escolher(i) esperar(3)
        eq(FS4.CardButtons.findCardOwner(getObjectFromGUID("ab06ff")), "Red", "o outro item fica")
        eq(S.pendingDeaths.Red.destroyedItem, true, "pena do item paga")
        FS4.Combat.closeDeathAssistant("Red", false) for _, g in ipairs({ "838851", "8b2bea", "ab06ff" }) do tirar(g) end
    end },
    { "Alma Amaldicoada: no fim do turno vai para o outro jogador, com os pontos", function()
        darItem("Blue", 4, "38091b") FS4.CustomCards.setCounters("38091b", 3)
        FS4.Treasures.onOwnerTurnEnd("Blue") esperar(4)
        eq(FS4.CardButtons.findCardOwner(getObjectFromGUID("38091b")), "Red", "dono")
        eq(FS4.CustomCards.getCounters("38091b"), 3, "pontos") FS4.CustomCards.setCounters("38091b", 0) tirar("38091b")
    end },
    -- Etapa R: regras pelo livro
    { "Item entregue deitado: continua deitado, com os pontos, na mesa do Ciano (outro angulo) e na do Verde", function()
        local o = darItem("Blue", 4, "33bd1b")
        FS4.CustomCards.setCounters("33bd1b", 2)
        o.setRotation({ 0, FS4.Config.COLOR_INFO.Blue.rotY + 90, 0 }) esperar(1)
        for _, c in ipairs({ "Teal", "Green" }) do
            FS4.CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = "33bd1b", destColor = c }, "Blue", "teste") esperar(4)
            eq(FS4.CardButtons.findCardOwner(o), c, "dono")
            local giro = (o.getRotation().y - FS4.Config.COLOR_INFO[c].rotY) % 360
            eq(giro > 60 and giro < 120, true, "deitada para " .. c .. " (" .. tostring(giro) .. ")")
            eq(FS4.CustomCards.getCounters("33bd1b"), 2, "pontos")
        end
        o.setRotation({ 0, FS4.Config.COLOR_INFO.Green.rotY, 0 }) esperar(1)
        FS4.CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = "33bd1b", destColor = "Teal" }, "Green", "teste") esperar(4)
        eq(FS4.CardButtons.isCardTapped(o, "Teal"), false, "a que estava em pe chega em pe")
    end },
    { "Loot sem jogada sobrando: solto no descarte, o loot e o acessorio voltam para a mao", function()
        local d = FS4.Config.DECKS.LOOT.discardPos
        for i, lugar in ipairs({ { d.x, 2.2, d.z }, { PONTOS.Blue[6][1], 2.2, PONTOS.Blue[6][3] } }) do
            local g = ({ "f84102", "0792fd" })[i] -- a segunda e um acessorio, solto na propria mesa
            local o = guardar(g) o.setLock(false) o.deal(1, "Blue") esperar(2)
            eq(#mao("Blue"), i, "preparo: na mao")
            S.lootPlaysRemaining = 0
            -- Como o jogador: segura no ar, fora da mao, e solta. O TTS ainda conta a carta na mao no instante em que ela
            -- sai; e esperar com ela ja no descarte nao serve, porque ela entra no monte
            o = getObjectFromGUID(g)
            o.setLock(true) o.setPosition({ lugar[1], 6, lugar[3] }) esperar(0.5)
            o.setLock(false) o.setPosition(lugar) onObjectDrop("Blue", o) esperar(3)
            eq(#mao("Blue"), i, "cartas na mao") eq(FS4.Stack.count(), 0, "Pilha")
        end
        S.lootPlaysRemaining = 1
        FS4.CardButtons.playLootFromHand(getObjectFromGUID("f84102"), "Blue") esperar(2)
        eq(FS4.Stack.count(), 1, "com uma jogada, entra na Pilha") eq(#mao("Blue"), 1, "saiu da mao")
    end },
    { "Ehwaz: monstro que cobre outro sai sozinho, e o de baixo fica", function()
        porMonstro(1, MONSTRO) porMonstro(1, "c8a342")
        eq(getObjectFromGUID(MONSTRO), nil, "preparo: viraram um monte")
        FS4.CardEngine.executeEffect({ kind = "ehwazReplaceMonsters" }, "Blue", "Ehwaz") esperar(5)
        local s, embaixo = FS4.Config.MONSTER_SLOTS[1].pos, false
        local monte = FS4.TableAPI.getTopCardAt(s, 1.45)
        for _, x in ipairs(monte.type == "Deck" and monte.getObjects() or {}) do embaixo = embaixo or x.guid == MONSTRO end
        eq(embaixo, true, "o de baixo ficou, coberto pelo novo") eq(FS4.Combat.getMonsterInfo(1).guid ~= "c8a342", true, "o de cima saiu")
    end },
    -- Etapa 8d: monstros
    { "Mega Satan (Indomavel): revelado do baralho, vai para um espaco novo e nao cobre ninguem", function()
        porMonstro(1, MONSTRO)
        local n = FS4.MonsterSlots.count()
        atacarTopo("75f5ab") esperar(6)
        eq(FS4.MonsterSlots.count(), n + 1, "espacos") eq(FS4.Combat.getMonsterInfo(n + 1).guid, "75f5ab", "no espaco novo")
        eq(FS4.Combat.getMonsterInfo(1).guid, MONSTRO, "o espaco 1 nao foi coberto") eq(S.combat.monsterGuid, "75f5ab", "e ele que esta sendo atacado")
    end },
    { "Dogma morre: Os Cavaleiros sobem da reserva para um espaco deles; no 4o ponto viram A Fera!", function()
        local fera, reserva = "0203de", getObjectFromGUID("0203de").getPosition()
        porMonstro(1, "7d7490")
        local n = FS4.MonsterSlots.count()
        FS4.Combat.hitMonster({ slotId = 1, amount = 99, color = "Blue", source = "teste", name = "Dogma" }) esperar(10)
        local info = FS4.Combat.getMonsterInfo(n + 1)
        eq(info.guid, fera, "Os Cavaleiros no espaco novo") eq(getObjectFromGUID(fera).is_face_down, true, "lado dos Cavaleiros")
        eq(tonumber(info.vida), info.stats.vida, "vida no contador")
        FS4.CustomCards.setCounters(fera, 3)
        FS4.Combat.hitMonster({ slotId = n + 1, amount = 20, color = "Blue", source = "teste", name = "Os Cavaleiros" }) esperar(5)
        info = FS4.Combat.getMonsterInfo(n + 1)
        eq(getObjectFromGUID(fera).is_face_down, false, "virou") eq(tonumber(info.vida), 6, "vida da Fera no contador") eq(FS4.CustomCards.getCounters(fera), 0, "pontos")
        FS4.Stack.clearAll("Blue")
        local o = getObjectFromGUID(fera) o.setPosition(reserva) o.setRotation({ 0, 180, 180 }) o.setLock(true)
    end },
    { "Aranha Mumificada com 6: volta ao topo do baralho e a reposicao a traz de novo", function()
        porMonstro(1, "a28f54")
        local rolar = FS4.Stack.rollThen
        FS4.Stack.rollThen = function(r, c, nome, efeito, luta) if efeito.kind == "roll16TopDeck" then efeito.roll = 6 return FS4.CardEngine.executeEffect(efeito, c, nome) end return rolar(r, c, nome, efeito, luta) end
        FS4.Combat.hitMonster({ slotId = 1, amount = 99, color = "Blue", source = "teste", name = "Aranha Mumificada" }) esperar(9)
        FS4.Stack.rollThen = rolar
        eq(FS4.Combat.getMonsterInfo(1).guid, "a28f54", "espaco 1") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
    end },
    { "Entupidor: as maos passam inteiras para a esquerda", function()
        S.activePlayers = { "Blue", "Red" }
        esvaziarMao("Blue") esvaziarMao("Red")
        FS4.TableAPI.drawLootToPlayer("Blue", 2) esperar(3)
        local minhas = {} for i, o in ipairs(mao("Blue")) do minhas[i] = o.getGUID() end
        FS4.CardEngine.executeEffect({ kind = "passHandsLeft" }, "Blue", "Entupidor") esperar(4)
        eq(#mao("Blue"), 0, "Azul ficou sem nada") eq(#mao("Red"), 2, "Vermelho recebeu")
        local dele = {} for _, o in ipairs(mao("Red")) do dele[o.getGUID()] = true end
        for _, g in ipairs(minhas) do eq(dele[g], true, "a mesma carta") end
        esvaziarMao("Red")
    end },
    { "Bombas Troll reveladas em cima de um monstro: so elas saem, ele continua no lugar e o ataque foi usado", function()
        porMonstro(1, MONSTRO)
        S.attacksRemaining = 1
        atacarTopo("986c5d") esperar(6)
        eq(FS4.Combat.getMonsterInfo(1).guid, MONSTRO, "o de baixo") eq(getObjectFromGUID("986c5d") == nil or not getObjectFromGUID("986c5d").getLock(), true, "evento solto")
        eq(FS4.TableAPI.getLife("Blue"), 0, "2 de dano") eq(S.attacksRemaining, 0, "ataque")
    end },
    { "Bomba Troll de Ouro!: volta para o baralho como a 4a carta", function()
        porMonstro(1, "ecc36e")
        FS4.MonsterEvents.resolve(1, "Blue") esperar(7)
        eq(FS4.DeckLook.deckOrder("MONSTER")["ecc36e"], 3, "4a, e a de cima repos o espaco") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
        eq(FS4.Combat.getMonsterInfo(1).ocupado, true, "espaco reposto")
    end },
    { "Bau Sagrado com 6: vira uma alma do Azul", function()
        local antes = FS4.TableAPI.countPlayerSouls("Blue")
        porMonstro(1, "3217a3")
        FS4.MonsterEvents.resolve(1, "Blue") esperar(2) resolver(6) esperar(6)
        eq(FS4.TableAPI.countPlayerSouls("Blue"), antes + 1, "almas") eq(getObjectFromGUID("3217a3") ~= nil, true, "fora do descarte")
        eq(FS4.Combat.getMonsterInfo(1).ocupado, true, "espaco reposto")
        tirar("3217a3")
    end },
    { "Penteadeira: os itens marcados saem juntos e entram outros tantos", function()
        local a, b = darItem("Blue", 4, SACO), darItem("Blue", 5, CANTIL)
        porMonstro(1, "8853c0")
        FS4.MonsterEvents.resolve(1, "Blue") esperar(1)
        escolher(2) escolher(2) esperar(7) -- a opcao 1 e Pronto; marcados os dois, segue sozinho
        local novos = 0
        for _, o in ipairs(getObjects()) do
            if o.type == "Card" and FS4.CardButtons.findCardOwner(o) == "Blue" then
                eq(o.getGUID() ~= SACO and o.getGUID() ~= CANTIL, true, "o marcado saiu")
                if FS4.CardsDB[o.getGUID()] and FS4.CardsDB[o.getGUID()].tipo == "TESOURO" then novos = novos + 1 end
            end
        end
        eq(novos, 2, "itens novos")
        tirarItens("Blue")
    end },
    { "Vamos Ir Mais Fundo!: monstros do descarte vao para o topo do baralho, o ultimo por cima", function()
        for _, g in ipairs({ "7a9393", "9fe9a7", "f53ca6" }) do local o = guardar(g) o.setLock(false) FS4.TableAPI.discardCard(o, "MONSTER", false) esperar(2.5) end
        porMonstro(1, "062603")
        FS4.MonsterEvents.resolve(1, "Blue") esperar(4)
        escolherOpcao("7a9393") esperar(2)
        escolherOpcao("f53ca6") esperar(2)
        if S.pendingChoices.Blue then escolherOpcao("Pronto, mais nenhum") esperar(1) end -- sem mais monstros no descarte, ja terminou
        local ordem = FS4.DeckLook.deckOrder("MONSTER")
        eq(ordem["7a9393"], (ordem["f53ca6"] or 0) + 1, "Mosca por cima do Pernil") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
    end },
    -- Etapa 8e: posicao dos botoes, trocas de carta que esperam uma a outra e monstros empilhados
    { "Sala paga: botao no desenho, e o 6 tira a Sala", function()
        local o = porSala("c33df6")
        FS4.TableAPI.changeCoins("Blue", 3) FS4.CardButtons.refreshAll() esperar(1.5)
        local b = o.getButtons()
        eq(b and #b, 1, "botoes")
        eq((b[1].position.z or b[1].position[3]) < 0.1, true, "botao fora do texto")
        local antes = FS4.TableAPI.getCoins("Blue")
        FS4.CardButtons.handlePayClick(o, "Blue", 1) esperar(1) resolver() resolver(6) esperar(5)
        eq(FS4.TableAPI.getCoins("Blue"), antes + 12, "pagou 3 e ganhou 15")
        eq(FS4.Rooms.getActiveRoomGuid() ~= nil and FS4.Rooms.getActiveRoomGuid() ~= "c33df6", true, "Sala nova")
        tirar("c33df6")
    end },
    { "Sala de Dados no fim do turno: sai, e a pergunta e sobre a Sala nova", function()
        porSala("eb37c9")
        S.monsterDiedThisTurn = true
        FS4_UI_EndTurn(Player.Blue) esperar(6)
        local nova = FS4.Rooms.getActiveRoomGuid()
        eq(nova ~= nil and nova ~= "eb37c9", true, "Sala nova")
        eq(S.pendingRoomChoice and S.pendingRoomChoice.roomName, FS4.Rooms.getActiveRoomName(), "pergunta")
        FS4_UI_RoomKeep(Player.Blue) esperar(5)
        eq(S.activeColor, "Red", "vez")
        eq(FS4.Rooms.getActiveRoomGuid(), nova, "mantida")
        tirar("eb37c9")
    end },
    { "Sala de Dados 5: tira o monstro de cima e o de baixo reaparece", function()
        porMonstro(1, "f198c7") porMonstro(1, "89bcb1") porMonstro(2, "c90503")
        eq(FS4.Combat.getMonsterInfo(1).guid, "89bcb1", "preparo: o de cima")
        local o = porSala("85b08d")
        FS4.Rooms.onRoomRevealed(o, "Blue") esperar(6)
        eq(FS4.Combat.getMonsterInfo(1).guid, "f198c7", "espaco 1")
        eq(FS4.Combat.getMonsterInfo(2).guid ~= "c90503", true, "espaco 2")
        for _, g in ipairs({ "85b08d", "f198c7", "89bcb1", "c90503" }) do tirar(g) end
    end },
    { "Eu Sou Um Erro: a carta do topo entra no lugar do monstro escolhido", function()
        porMonstro(1, "f198c7")
        local carta = guardar("89bcb1") esperar(1)
        carta.setLock(false) FS4.TableAPI.putInDeck(carta, "MONSTER", false) esperar(2)
        porSala("040f76")
        FS4.Rooms.onTurnStart("Blue") esperar(1) resolver(2) escolherOpcao("f198c7") esperar(4)
        eq(FS4.Combat.getMonsterInfo(1).guid, "89bcb1", "espaco 1")
        for _, g in ipairs({ "040f76", "f198c7", "89bcb1" }) do tirar(g) end
    end },
    { "Bencao da Maggy: o contador vai a 3 e volta a 2 sem a Sala", function()
        porSala("fc7b93") esperar(2)
        FS4.TableAPI.getPlayerCounter("Blue", "Vida").call("setValue", 3) esperar(1)
        eq(mostra("Blue", "Vida"), "3", "com a Sala")
        tirar("fc7b93")
        eq(mostra("Blue", "Vida"), "2", "sem a Sala")
    end },
    { "Alma do Orgulho: pontos fora da carta; Alma da Ganancia sai sozinha com 25c", function()
        local p = FS4.Config.DECKS.SOUL.bonusSlots[1]
        local antiga = FS4.TableAPI.getTopCardAt(p, 1.2)
        if antiga then tirar(antiga.getGUID()) end
        local o = pegar("46aebd", { p.x, 1.9, p.z }) esperar(3)
        FS4.CardEngine.executeEffect({ kind = "gainTreasure", amount = 1 }, "Blue", "teste") esperar(3)
        eq(FS4.CustomCards.getCounters("46aebd"), 1, "pontos")
        local b = o.getButtons()
        eq(-(b[1].position.z or b[1].position[3]) - b[1].height / 1000 >= 1.55, true, "pontos fora da carta")
        tirar("46aebd")
        pegar("a47b4a", { p.x, 1.9, p.z }) esperar(2)
        local antes = FS4.TableAPI.countPlayerSouls("Red")
        FS4.TableAPI.changeCoins("Red", 25 - FS4.TableAPI.getCoins("Red"), true, true, true) esperar(4)
        eq(FS4.TableAPI.countPlayerSouls("Red"), antes + 1, "alma")
        tirar("a47b4a") tirarItens("Blue")
    end },
    -- Os dois ultimos deixam as cartas na mesa: run_tts.py abre o menu de verdade e tira a foto
    { "Bum-Bo!: marcador Nv fora da carta (por numero)", function()
        FS4.TableAPI.changeCoins("Blue", 2)
        local carta = darItem("Blue", 4, BUMBO)
        FS4.CardButtons.refreshAll() esperar(1.5)
        local b = carta.getButtons()
        eq(b and #b, 1, "quantidade de marcadores")
        eq(tostring(b[1].label):sub(1, 3), "Nv:", "texto do marcador")
        local z = b[1].position.z or b[1].position[3]
        eq(-z - b[1].height / 1000 >= 1.55, true, "marcador fora da carta (posicao " .. tostring(z) .. ")")
    end },
    { "Saco de Pancadas na mesa do Vermelho, para abrir o menu", function()
        local o = darItem("Red", 4, SACO)
        eq(FS4.CardButtons.findCardOwner(o), "Red", "dono")
    end, manter = true },
}

local co = coroutine.create(function()
    local eu = Player.getPlayers()[1]
    if eu and eu.color ~= "Blue" then eu.changeColor("Blue") esperar(1.5) end
    -- TESTE_SO: parte do nome, ou "2/4" para rodar so a segunda de quatro partes
    local parte, partes = tostring(TESTE_SO):match("^(%d+)/(%d+)$")
    local function vai(i, c)
        if parte then return i % tonumber(partes) == tonumber(parte) % tonumber(partes) end
        return not TESTE_SO or c[1]:find(TESTE_SO, 1, true) ~= nil
    end
    for i, c in ipairs(CENARIOS) do if vai(i, c) then
        -- Um coroutine por cenario: o erro de um nao derruba os outros
        local acabou, certo, erro = false, false, nil
        local filho = coroutine.create(function() recomecar(c.manter) c[2]() acabou, certo = true, true end)
        local vivo, e = coroutine.resume(filho)
        if not vivo then acabou, erro = true, e end
        local limite = 90
        while not acabou and limite > 0 do
            esperar(0.5)
            limite = limite - 0.5
            if R.erroSolto then acabou, erro, R.erroSolto = true, R.erroSolto, nil end
        end
        if not certo then R.falhas = R.falhas + 1 end
        table.insert(R.linhas, (certo and "ok    " or "FALHA ") .. c[1] .. (certo and "" or "  -> " .. tostring(erro or "nao terminou em 90 s")))
    end end
    R.fim = true
end)
local vivo, erro = coroutine.resume(co)
if not vivo then error(erro, 0) end
