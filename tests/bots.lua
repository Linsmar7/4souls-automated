-- ============================================================================
-- bots.lua — partidas aleatorias completas, conferindo regras que nunca podem quebrar
--   python tests/run_real.py bots.lua [primeira semente] [ultima] [turnos] [jogadores] [detalhe, salas, jogadores, duelo, itens, iniciais, loots, tesouros, monstros ou especiais] [detalhe]
--   python tests/run_real.py bots.lua mutacao       prova que os bots percebem regras quebradas
-- A mesma semente repete a mesma partida. Os bots usam os mesmos botoes e janelas dos jogadores.
-- ============================================================================
local PRIMEIRA, ULTIMA = tonumber(ARGS[1]) or 1, tonumber(ARGS[2]) or tonumber(ARGS[1]) or 5
local TURNOS, NJOG = tonumber(ARGS[3]) or 12, tonumber(ARGS[4]) or 2
local DETALHE = ARGS[5] == "detalhe" or ARGS[6] == "detalhe"
-- "salas": cada partida usa uma Sala da etapa 4 o tempo todo, e as cinco Maldicoes comecam na mesa
local SALAS = ARGS[5] == "salas" and { "1d3d23", "37ced0", "45657e", "8064c8", "9231a8", "ca240a", "6b1bc9", "6f4e00" }
-- "jogadores": os monstros da etapa 5 abrem a partida e vao para o topo do baralho; Sobra de Olho e Rivalidade ja na mesa
local GRUPO = ARGS[5] == "jogadores" and { "12a90b", "bebd38", "1bbbee", "9c8b15", "2196fc", "be90fb" }
-- "duelo": sempre ha uma carta que deixa atacar jogadores (etapa 6); a Facada esta na mesa e o evento, perto do topo
local DUELO = ARGS[5] == "duelo" and { "7b3f82", "acbda9", "75f5ab", "f22bf0", "7b3f82", "752abe" }
-- "itens": os itens da etapa 7 espalhados pela mesa desde o comeco, e os bots os usam mais
local ITENS7 = ARGS[5] == "itens" and { "6a71c9", "4bb6cf", "79d4c2", "a1d84e", "de35a9", "d36db6", "e99280", "cd60a2", "d656ed", "975ef5", "9fdf4b",
    "0792fd", "4ff95c", "c16589", "162a3c", "97ed01", "8f9a76", "c8a151", "e78eb0", "de9ea1", "3e5afa", "44c24e", "c35204" }
-- "iniciais": todos os personagens e itens iniciais (etapa 8a) se revezam entre os jogadores
local INICIAIS = ARGS[5] == "iniciais" and {
    pers = { "03ba73", "05415d", "058ac2", "2f5d56", "3364b1", "365fe6", "37a273", "413aa4", "431af3", "47bf66", "49c4ff", "53e163", "64ccca", "6e60b6",
        "783629", "79c546", "7c0fce", "852b12", "8f51cf", "9c0335", "9c692e", "9de36f", "a1c815", "a26af7", "b9fe1b", "c0233e", "cd2808", "cf30fa",
        "d53914", "d58c36", "e56509", "e80d3d", "ea78cb", "eea5f7", "f07fcb", "f2b34b", "f94a54", "fbf08b", "fc81f6" },
    itens = { "020e88", "0c2bf7", "110acb", "181b3a", "2136ad", "25bca0", "2aa508", "398bf0", "3dcef8", "40d0f5", "43d6b0", "4bc7d9", "4fa78a", "5778db",
        "5a80ae", "6436b0", "682df3", "792bca", "815fce", "852559", "86c5d3", "8b9c0c", "8cef47", "8d4f7f", "ac3925", "acd5b0", "bbd0de", "c03bce",
        "c5b8ac", "d20745", "da4c4a", "df4482", "e3aec6", "e99d5a", "eaca10", "ee1a69", "eeeffc", "f37e11", "f8399f", "fc0b0f" }
}
-- "loots": as cartas da etapa 8b (sem as moedas) se revezam na mao dos bots, que jogam mais loots, tambem em resposta
local LOOTS = ARGS[5] == "loots" and { "004a27", "01700c", "023ffc", "03f9eb", "07d3a3", "08034b", "0a864c", "0af1f9", "0c0cca", "0c2043", "0dff93", "0f1985",
    "15186d", "16033c", "167b6f", "16f3be", "1cc810", "1ec42e", "238b4c", "27b7c0", "28cdbb", "294a4d", "2c81f6", "329ab1", "3525af", "37aa83", "41b698", "4c674d", "4cae7a",
    "4da4b2", "57417c", "595985", "65cffa", "67ed32", "6c412e", "749591", "78ac26", "7b8e1b", "7bcb46", "807ea9", "811c4e", "81a919", "834919", "88e7e3", "8cb65c",
    "8e088d", "8ff53f", "92f3dd", "9bf3bd", "9c0403", "9c171e", "9dcf56", "a0caea", "a1c887", "a50474", "a8f306", "a9801f", "b6535a", "b81489", "b8a42f", "bb75c6",
    "c4d22a", "c4f47a", "c68ee3", "c95391", "cc3472", "ccbb2b", "cebd49", "d31c42", "d37f86", "d3dd21", "d4873e", "d50cd2", "d70b39", "dae66c", "db0835", "debc2d",
    "e037a9", "e53888", "e638e6", "ead2d0", "efb121", "f2b378", "f4e55a", "f72dbb", "f7aa68", "0792fd", "4ff95c", "3e5afa", "1309d2" }
-- "tesouros": os 208 tesouros da etapa 8c se revezam entre os jogadores (5 para cada um), que os usam mais, tambem em resposta
local TESOUROS = ARGS[5] == "tesouros" and {}
local USOS_TESOUROS = { "treasureDice", "rechargeItems", "rechargeItemPick", "rechargeOtherItem", "rechargeOtherOwnItem", "mayRechargeItem", "mayRechargeOwnItems", "killTarget", "killMonsterAt", "bibleKill", "pandoraRoll", "chaosMonster", "chaosItem", "destroyInPlay", "chaosSoul", "chaosSoulPick", "shovelMonster", "shovelPick", "flushMonsters", "flushTreasures", "mustDiscardShopItem", "discardShopCard", "lootTwoTopOne", "theChestSoul", "admirerAsk", "admirerGive", "reduceNextDamage", "hatShield", "jarSpend", "rerollAllOf", "manualAsk", "manualPick", "decoyAsk", "decoyPick", "undefinedAsk", "undefinedPick", "mayDiscardShopItem", "mayDiscardShopPick", "friendBall", "friendBallCatch", "friendBallDrop", "clickerAsk", "clickerPick", "crystalPick", "candlePick", "eternalD6", "rollReaction", "magicSkinStart", "magicSkinRoll", "rechargeOwnCharacter", "stealPlayerItem", "stealPlayerItemPick", "contractPick", "contractDestroy", "donatePick", "donateTo", "donateDone", "mayRechargeSelf", "roboSpider", "hurtRoller", "hurtRollerNow", "rerollRollerItem", "rerollRollerPick", "mayLootThenDiscard", "mayPlaceTopMonster", "hourglass", "hourglassPick", "fingerSwap", "fingerMine", "fingerDone", "cookieStart", "cookieItem", "cookieAdd", "toothPick", "toothDestroy", "restock", "restockPick", "goatHead", "goatDiscard", "goatDone", "shadowPick", "shadowDestroy" }
-- "monstros": os monstros conferidos na etapa 8d se revezam nos espacos e no topo do baralho, e as bombas ajudam a mata-los.
-- Do 1o ao 99o em ordem de nome (8d1); do 100o ao fim, e os 35 eventos (8d2)
local MONSTROS8D = ARGS[5] == "monstros" and {
    "0203de", "6d54bd", "7b3f82", "6c5a93", "2a4389", "885eb1", "853f2c", "110fa9", "a28f54", "4346c2", "bebd38", "8437ac", "8b5bcc", "6e0fcb", "5f8f00", "4c505d", "08b04f",
    "545a98", "41445c", "be90fb", "5d70ad", "a5bd44", "583908", "f9a269", "76f94c", "411ed6", "588b10", "b9664e", "dc87c4", "1bbe39", "a41518", "610985", "2b6f3f", "716be3",
    "49fe22", "a82bb7", "713bbd", "c81874", "56b488", "8aec20", "7d7490", "f43e6c", "cd520b", "021536", "d7ebe8", "f0baa7", "2269e1", "e9b551", "a099c7", "a0bbdd", "d9859d",
    "b1918c", "27b894", "a88cfa", "ad2dc1", "fa258e", "9bf212", "d6a9a9", "599c7d", "bc3287", "819b23", "89bcb1", "b09eae", "5d7ecd", "6459f8", "1d90f2", "c90503", "d47ce6",
    "707f6b", "d40082", "bf2184", "384f02", "b14f19", "12225d", "1623b6", "fc7368", "6f8f7e", "b080e7", "efa0f2", "cca464", "7d6d63", "f198c7", "725374", "1bbbee", "d5bfdb",
    "d457a2", "54ac5a", "2196fc", "de2275", "c8a342", "f4bb15", "657de3", "7dda0b", "a546cc", "6ccf23", "75f5ab", "f0b63e", "2bea83", "8aa375",
    "3d2b30", "5abe2d", "77b382", "c6a697", "0b8284", "6c91ec", "f53ca6", "9fe9a7", "2d8495", "17c5c1", "9aa582", "602b4c", "6cbb45", "80dfc3", "d6ec0d", "123428", "6ef387",
    "38cf60", "be93fc", "d1db09", "8e9ce3", "45c819", "12a90b", "2b135d", "31d3d6", "d41fb9", "91d04a", "c89dbb", "f4f3cd", "0689fc", "e68cc9", "933247", "0e753c", "80914b",
    "689c91", "7853da", "7a9393", "8754d5", "a8e826", "ae9fce", "dd98c3", "b8681c", "4b8ca1", "9604ef", "e6f216", "c5df93", "82a433", "096f51", "2f5aff", "fcce35", "f47858",
    "97f9c8", "4f5178", "e40983", "837058", "01306f", "238453", "501c75", "027f04", "9c8b15", "011710", "12fbcd", "a720f4", "a97f41", "1f2d03", "c6f940", "0f2873", "4d32c2",
    "ae8e24", "5f1a44", "5b14f1", "fce680", "afd3ae", "614f19", "61ebe6", "a48cce", "3217a3", "19e9ea", "b8763d", "e89a29", "ecc36e", "986c5d", "57a712", "afe57a", "f7773b",
    "64e792", "8af2a0", "bde067", "a0f6af", "8853c0", "28219e", "e8c3be", "27049c", "80e52a", "b985c0", "6d97a6", "22b47f", "2c8ef1", "062603" }
-- "especiais": as 61 Salas, 13 Maldicoes e 8 Almas Bonus (etapa 8e). Todo turno a proxima Sala vai para o topo do baralho
-- e o fim do turno pergunta se troca; os bots pagam as Salas, e as Maldicoes e Almas Bonus se revezam entre as partidas
local ESPECIAIS = ARGS[5] == "especiais" and { SALA = {}, MALDICAO = {}, ALMA_BONUS = {} }
local CORES = { "Blue", "Red", "Green", "Yellow", "Teal", "Orange" }
local TRAVOU = 180 -- acoes no mesmo turno. Com muitos loots e dois ataques obrigatorios, um turno normal passa de 120

local TROCAR -- preenchido so no modo mutacao
local function partida(semente)
    local jog = {}
    for i = 1, NJOG do jog[i] = CORES[i] end
    local M = MESA.nova({ semente = semente, jogadores = jog, trocar = TROCAR })
    local G, FS4 = M.G, M.G.FS4
    local r = M.sorteio
    local historico, falhas, visto = {}, {}, {}
    local function D() return FS4.State.data end
    local function anota(t) historico[#historico + 1] = string.format("[t=%.1f turno %s %s] %s", M.agora, tostring(D().turnNumber), tostring(D().activeColor), t) end
    local function falha(regra, detalhe)
        if visto[regra] then return end
        visto[regra] = true
        local ultimas = {}
        for i = math.max(1, #historico - 5), #historico do ultimas[#ultimas + 1] = "        " .. historico[i] end
        falhas[#falhas + 1] = { regra = regra, detalhe = detalhe, turno = D().turnNumber, hist = table.concat(ultimas, "\n") }
    end

    -- Regras ------------------------------------------------------------------
    local censoInicial, sumidas = M.censo(), {}
    local turnoVisto, turnoAberto, desde = 0, 0, 0
    local semLoot = nil
    local notificar = FS4.Notifier.notify
    FS4.Notifier.notify = function(n)
        local titulo, motivo = tostring(n.title), tostring(n.reason)
        turnoAberto = tonumber(titulo:match("^TURNO #(%d+)")) or turnoAberto
        -- Adubo com o descarte vazio: aquele loot e de 0 cartas mesmo
        if titulo:find("Adubo: .* pega 0 loot") then semLoot = D().turnNumber end
        if motivo:find("Loot do turno NAO entregue", 1, true) and semLoot ~= D().turnNumber then falha("loot do turno entregue", titulo) end
        return notificar(n)
    end
    local function conferir()
        for _, c in ipairs(jog) do
            local v, m = FS4.TableAPI.getLife(c), FS4.TableAPI.getCoins(c)
            if v < 0 or v ~= math.floor(v) then falha("vida nunca negativa", c .. " = " .. v) end
            if m < 0 or m ~= math.floor(m) then falha("moedas nunca negativas", c .. " = " .. m) end
            local tela = M.mostra(c, "Vida")
            if tela ~= (v > 0 and tostring(v) or "") then falha("coracao mostra a vida", c .. ": tela '" .. tela .. "', vida " .. v) end
        end
        local d = D()
        for _, k in ipairs({ "attacksRemaining", "lootPlaysRemaining", "shopBuysRemaining" }) do
            if (tonumber(d[k]) or 0) < 0 then falha("contagem do turno nunca negativa", k .. " = " .. d[k]) end
        end
        for _, e in ipairs(M.erros) do falha("nenhum erro de script: " .. e:gsub("^%[t=[%d%.]+%] ", ""):sub(1, 160), e) end
        M.erros = {}
        -- O aviso "TURNO #n" so sai depois do loot: sem ele, o inicio do turno parou no meio
        if d.turnNumber ~= turnoVisto then turnoVisto, desde = d.turnNumber, M.agora end
        -- Os bots respondem uma janela por vez: quem ainda descarta ate ter 10 atrasa a janela de quem comeca o turno
        for _, e in G.pairs(d.pendingChoices or {}) do if tostring(e.cardName):find("Limite de 10 cartas", 1, true) then desde = M.agora end end
        -- Passou do ultimo turno: ninguem mais responde a janela que segura o loot (Olho do Cain)
        if d.turnNumber <= TURNOS and turnoAberto ~= d.turnNumber and M.agora - desde > 10 then falha("loot do turno entregue", "o inicio do turno " .. d.turnNumber .. " nao terminou") end
        if not pcall(G.onSave) then falha("a partida sempre pode ser salva", "onSave deu erro") end
    end
    -- Cartas: so depois de a mesa assentar, e duas leituras seguidas (carta no ar entre dois montes nao conta)
    local function conferirCartas()
        local agora, faltam = M.censo(), {}
        for g in G.pairs(censoInicial) do
            local n = agora[g] or 0
            if n ~= 1 then
                faltam[g] = true
                if sumidas[g] then
                    falha(n == 0 and "nenhuma carta some" or "nenhuma carta duplicada", g .. " " .. tostring(FS4.CardsDB[g] and FS4.CardsDB[g].nome) .. " (" .. n .. "x)")
                end
            end
        end
        sumidas = faltam
    end
    -- O numero da espadinha na hora do acerto tem de ser o dano que a luta vai usar
    local danoFinal = FS4.TreasuresExtra.modifyCombatDamageDealt
    FS4.TreasuresExtra.modifyCombatDamageDealt = function(cor, dado, dano)
        local tela = M.espadinha and M.espadinha[cor]
        if tela and tonumber(tela) ~= dano then falha("espadinha igual ao dano", cor .. ": espadinha " .. tela .. ", dano da luta " .. dano) end
        return danoFinal(cor, dado, dano)
    end

    -- Luta e morte de jogadores: quem foi atacado, a pena uma vez so e o item entregue a quem deve receber
    local abrirMorte, contas, moedasAntes = FS4.Combat.openDeathAssistant, { lutas = 0, mortes = 0, entregas = 0, eventos = 0 }, {}
    FS4.Combat.openDeathAssistant = function(cor, moedas)
        contas.mortes = contas.mortes + 1
        local quando = tostring(D().turnNumber) .. cor
        if moedasAntes[quando] then falha("uma morte por turno", cor) end
        moedasAntes[quando] = true
        return abrirMorte(cor, moedas)
    end
    local iniciarDuelo, marcar = FS4.Combat.startPlayerAttack, FS4.PlayerFights.startBloodlust
    FS4.Combat.startPlayerAttack = function(alvo, cor)
        local vivo, sobra = FS4.TableAPI.getLife(alvo) > 0, D().attacksRemaining
        local comecou = iniciarDuelo(alvo, cor)
        if comecou then
            contas.lutas = contas.lutas + 1
            if not vivo then falha("morto nao pode ser atacado", alvo) end
            if alvo == cor then falha("ninguem ataca a si mesmo", alvo) end
            if (sobra or 0) <= 0 and not FS4.TreasuresExtra.hasUnlimitedAttacks(cor) then falha("atacar jogador gasta um ataque", cor) end
        end
        return comecou
    end
    FS4.PlayerFights.startBloodlust = function(cor) contas.eventos = contas.eventos + 1 return marcar(cor) end
    local entregar = FS4.Combat.destroyItemForDeath
    FS4.Combat.destroyItemForDeath = function(cor, i)
        local pd = D().pendingDeaths[cor]
        local alvo, guid = pd and pd.giveTo, pd and pd.items[i] and pd.items[i].guid
        local certo = entregar(cor, i)
        if certo and alvo then
            contas.entregas = contas.entregas + 1
            M.passar(3)
            local onde = M.obj(guid) and FS4.CardButtons.findCardOwner(M.obj(guid))
            if onde ~= alvo then falha("o item da pena vai para o ativo", tostring(guid) .. " esta com " .. tostring(onde) .. ", devia estar com " .. alvo) end
        end
        return certo
    end

    -- Bots --------------------------------------------------------------------
    local function escolhe(l) return l[r(1, #l)] end
    local function pessoa(c) return M.Player[c] end
    local function cartaNo(c, i) local p = G.PONTOS[c][i] return FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) end

    -- Janelas abertas; devolve true se respondeu alguma
    local function janelas()
        local d = D()
        for _, c in ipairs(jog) do
            if d.pendingChoices[c] then
                local n = #d.pendingChoices[c].choices
                local i = r(1, n)
                anota(c .. " escolhe " .. i .. "/" .. n .. " em " .. tostring(d.pendingChoices[c].cardName) .. ": " .. tostring(d.pendingChoices[c].choices[i].label))
                G.FS4_UI_ChoicePick(pessoa(c), nil, "fs4_choice_btn_" .. c .. "_" .. i)
                return true
            end
            local pt = d.pendingTargets[c]
            if pt then
                local alvos = {}
                for i in ipairs(pt.monsters) do alvos[#alvos + 1] = "m_" .. c .. "_" .. i end
                for i in ipairs(pt.players) do alvos[#alvos + 1] = "p_" .. c .. "_" .. i end
                local a = #alvos > 0 and escolhe(alvos)
                anota(c .. " mira " .. tostring(a) .. " em " .. tostring(pt.cardName))
                if a then G.FS4_UI_TargetPick(pessoa(c), nil, "fs4_target_" .. a) else G.FS4_UI_TargetClose(pessoa(c), nil, "x_" .. c) end
                return true
            end
            if d.looks[c] then
                for i = 1, #d.looks[c].cards do if r(1, 3) == 1 then G.FS4_UI_LookDest(pessoa(c), nil, "fs4_look_dest_" .. c .. "_" .. i) end end
                anota(c .. " confirma " .. tostring(d.looks[c].title))
                G.FS4_UI_LookConfirm(pessoa(c), nil, "fs4_look_ok_" .. c)
                return true
            end
            local pd = d.pendingDeaths[c]
            -- Sombra: quem escolhe o item e outro jogador; o morto paga o loot e espera
            local espera = pd and FS4.Treasures.isShadowChoosing(c)
            if pd and not (espera and (pd.discardedLoot or #pd.loots == 0)) then
                if not pd.destroyedItem and #pd.items > 0 and not espera then anota(c .. " morto: destroi item") G.FS4_UI_DeathDestroyItem(pessoa(c), nil, "fs4_death_item_" .. c .. "_" .. r(1, math.min(4, #pd.items)))
                elseif not pd.discardedLoot and #pd.loots > 0 then anota(c .. " morto: descarta loot") G.FS4_UI_DeathDiscardLoot(pessoa(c), nil, "fs4_death_loot_" .. c .. "_" .. r(1, math.min(4, #pd.loots)))
                else anota(c .. " morto: encerra") G.FS4_UI_DeathEndTurn(pessoa(c), nil, "x_" .. c) end
                return true
            end
        end
        if d.pendingCurse then
            anota("da a maldicao")
            G.FS4_UI_CursePickTarget(pessoa(d.activeColor), nil, "fs4_curse_" .. r(1, NJOG))
            return true
        end
        if d.pendingRoomChoice then
            local troca = r(1, 2) == 1
            anota(troca and "troca a sala" or "mantem a sala")
            G[troca and "FS4_UI_RoomSwap" or "FS4_UI_RoomKeep"](pessoa(d.pendingRoomChoice.playerColor))
            return true
        end
        if d.pendingReward then G.FS4_UI_RewardClose(pessoa(d.activeColor)) return true end
        return false
    end

    -- Modo loots: a mao recebe a proxima carta da lista que ainda estiver no baralho ou no descarte
    local proximo = LOOTS and (semente * 7) % #LOOTS or 0
    local function daLoot(c)
        if FS4.DeckLook.isHeld("LOOT") then return end
        for _ = 1, #LOOTS do
            proximo = proximo % #LOOTS + 1
            local g = LOOTS[proximo]
            for _, monte in ipairs({ FS4.TableAPI.getDeckObject("LOOT") or {}, FS4.TableAPI.getDiscardObject("LOOT") or {} }) do
                for _, x in ipairs(monte.tag == "Deck" and monte.getObjects() or {}) do
                    if x.guid == g then
                        monte.takeObject({ guid = g, position = { 60, 3, 60 }, smooth = false }) M.passar(0.3) M.obj(g).deal(1, c) M.passar(0.7)
                        return
                    end
                end
            end
        end
    end

    local usos = {} -- modo itens: quantas vezes cada tipo de efeito novo agiu
    if ITENS7 or INICIAIS or LOOTS or TESOUROS then
        for _, nome in ipairs(TESOUROS and USOS_TESOUROS or LOOTS and { "lootLikeHand", "cancelItemOrLoot", "cancelLoot", "rerollRollId", "magicianNumber", "theFoolEndTurn", "blackHeartProtect", "strengthBuff", "placeTopMonsterAt",
            "discardSlotCard", "ehwazReplaceMonsters", "emergencyContact", "revivePlace", "rerollItemGuid", "copyTapAbilityOf", "devilDestroyOwnThenSteal", "devilStealPick", "destroySoulGuid", "lostSoul",
            "freeFirstShopBuyThisTurn", "goldenKey", "theSunExtraTurn", "setGoldTrinketTarget", "numberMarkerApply", "giveCardToLeftPlayer", "putHandCardTopLoot", "discardDownToCard" } or INICIAIS and { "discardPick", "lootThenDiscard", "preventNextDamage", "abyssPick", "markedDieHit", "stealFromShopPick", "glitchCopy", "bookShareLoot", "gello",
            "cancelOwnAttack", "cancelStackItem", "classicRollPick", "classicChooser", "hauntDie", "millDeckPick", "raiseDiscardPick", "vireDeath", "linkedSouls", "mantleProtect", "rechargeCharacter",
            "bargainAnswer", "animaSola", "addPoint", "hyperEnd", "becomeCopy" } or { "keeperSack", "marblesApply", "becomeCopy", "auctionStart", "auctionBid", "detonatorVote", "divorceGive", "debtDestroy", "compost", "mutantSpider", "phdAdjust", "hauntDie" }) do
            local f = FS4.CardEngine.KINDS[nome]
            usos[nome] = 0
            FS4.CardEngine.KINDS[nome] = function(...) usos[nome] = usos[nome] + 1 return f(...) end
        end
    end

    if MONSTROS8D then -- quantas vezes cada monstro da lista morreu, ou cada evento foi resolvido
        for _, g in ipairs(MONSTROS8D) do usos[g] = 0 end
        local resolver = FS4.MonsterDeaths.resolve
        FS4.MonsterDeaths.resolve = function(morte) if usos[morte.guid] then usos[morte.guid] = usos[morte.guid] + 1 end return resolver(morte) end
        local resolverEvento = FS4.MonsterEvents.resolve
        FS4.MonsterEvents.resolve = function(slot, ...) local g = (FS4.Combat.getMonsterInfo(slot) or {}).guid if usos[g] then usos[g] = usos[g] + 1 end return resolverEvento(slot, ...) end
    end

    if ESPECIAIS then
        if not ESPECIAIS.SALA[1] then
            for g, carta in G.pairs(FS4.CardsDB) do if ESPECIAIS[carta.tipo] then table.insert(ESPECIAIS[carta.tipo], g) end end
            for _, lista in pairs(ESPECIAIS) do table.sort(lista) end
        end
        for _, lista in pairs(ESPECIAIS) do for _, g in ipairs(lista) do usos[g] = 0 end end
        local chegou, ganhou = FS4.Rooms.onRoomChanged, FS4.BonusSouls.awardCard
        FS4.Rooms.onRoomChanged = function(g, ...) if usos[g] then usos[g] = usos[g] + 1 end return chegou(g, ...) end
        FS4.BonusSouls.awardCard = function(card, ...) local g = card.getGUID() local ok = ganhou(card, ...) if ok and usos[g] then usos[g] = usos[g] + 1 end return ok end
    end
    local salaDoTurno = 0
    local function preparaSala()
        if salaDoTurno == D().turnNumber then return end
        salaDoTurno = D().turnNumber
        local g = ESPECIAIS.SALA[((semente - 1) * TURNOS + salaDoTurno) % #ESPECIAIS.SALA + 1]
        if g ~= FS4.Rooms.getActiveRoomGuid() then M.trazer(g, { 60, 2, 60 }) M.passar(0.5) FS4.TableAPI.putInDeck(M.obj(g), "ROOM", false) M.passar(1) end
        D().monsterDiedThisTurn = true
    end
    local function pagaSala(cor)
        local x, paga = FS4.Rooms.getActiveRoomCard(), {}
        if not x or x.tag ~= "Card" then return end
        for _, b in ipairs(x._d.botoes) do if tostring(b.click_function):find("FS4_CB_Pay", 1, true) then paga[#paga + 1] = b end end
        if paga[1] then anota(cor .. " paga a Sala " .. x.getName()) G[escolhe(paga).click_function](x, cor, false)
        elseif FS4.Rooms.isRoomLocked() then anota(cor .. " da moedas pelo menu da Sala") FS4.Rooms.offerGift(cor) end
    end

    local function jogaBomba(cor)
        local s = r(1, 5)
        local alvo = FS4.Combat.getMonsterInfo(s)
        if not alvo or not alvo.ocupado or (tonumber(alvo.vida) or 0) <= 0 then return end
        anota("bomba no espaco " .. s) FS4.Combat.hitMonster({ slotId = s, amount = r(1, 3), color = cor, source = "Bomba!", name = FS4.CardsDB[alvo.guid].nome })
    end

    local acoes = 0
    local function agir()
        local d, c = D(), D().activeColor
        if janelas() then return end
        if ESPECIAIS then preparaSala() if r(1, 5) == 1 and FS4.Stack.count() < 6 then pagaSala(r(1, 5) == 1 and jog[r(1, #jog)] or c) return end end
        if MONSTROS8D and r(1, 4) == 1 then jogaBomba(jog[r(1, #jog)]) return end
        -- Modo iniciais: qualquer jogador usa personagem e itens iniciais em resposta, com a Pilha ou a luta aberta
        if (INICIAIS or TESOUROS) and (FS4.Stack.count() > 0 or FS4.Combat.isActive()) and FS4.Stack.count() < 6 and r(1, 4) == 1 then
            local quem = escolhe(jog)
            local x = cartaNo(quem, ({ 1, 9, 10, 11, 12 })[r(1, 5)])
            if x and x.tag == "Card" then
                local paga = {}
                for _, b in ipairs(x._d.botoes) do if tostring(b.click_function):find("FS4_CB_Pay", 1, true) then paga[#paga + 1] = b end end
                if #paga > 0 and r(1, 3) > 1 then anota(quem .. " paga em resposta " .. x.getName() .. " (" .. x.getGUID() .. ")") G[escolhe(paga).click_function](x, quem, false) return
                elseif FS4.CardButtons.isActivatable(x.getGUID()) and not FS4.CardButtons.isCardTapped(x, quem) then anota(quem .. " gira em resposta " .. x.getName() .. " (" .. x.getGUID() .. ")") M.girar(x, quem) return end
            end
        end
        if FS4.Stack.count() > 0 then
            local topo = FS4.Stack.peek()
            -- As vezes alguem responde com um loot antes de resolver
            if r(1, 6) == 1 then
                local outro = escolhe(jog)
                if LOOTS and FS4.Stack.count() < 6 then daLoot(outro) end
                local naMao = pessoa(outro).getHandObjects()
                local carta = naMao[LOOTS and #naMao or 1]
                if carta and (LOOTS and FS4.Stack.count() < 6 or outro == c and (d.lootPlaysRemaining or 0) > 0) then if LOOTS and not FS4.Stack.canPlayLoot(outro) then FS4.Stack.grantLootPlay(outro, 1) end anota(outro .. " responde com " .. carta.getName()) FS4.CardButtons.playLootFromHand(carta, outro) return end
            end
            anota("resolve " .. tostring(topo.title) .. (topo.rollBase and (" [dado " .. topo.rollBase .. "]") or ""))
            -- O numero da carta leva ate 2,5 s para atualizar depois que um item entra na mesa
            if topo.rollSource == "COMBATE" then M.passar(3) end
            if FS4.Stack.peek() ~= topo then return end
            if topo.rollSource == "COMBATE" then M.espadinha = {} for _, cor in ipairs(jog) do M.espadinha[cor] = M.mostra(cor, "Ataque") end end
            G.FS4_UI_StackResolveTop(pessoa(c))
            M.espadinha = nil
            return
        end
        local dono = FS4.Combat.isActive() and FS4.Combat.getCurrent().attackerColor
        if dono and dono ~= c then
            falha("a luta acaba junto com o turno", "luta de " .. dono .. " aberta no turno de " .. c)
            FS4.Combat.endCombat("bot", true) -- fecha para a partida seguir e achar outros problemas
            return
        end
        if FS4.Combat.isActive() then
            if r(1, 25) == 1 then anota("foge") G.FS4_UI_CombatEnd(pessoa(c)) else anota("rola o ataque") G.FS4_UI_CombatRoll(pessoa(c)) end
            return
        end
        acoes = acoes + 1
        local dado = r(1, 10)
        if (ITENS7 or INICIAIS or TESOUROS) and r(1, 2) == 1 then dado = 4 end
        if LOOTS and r(1, 2) == 1 and FS4.TableAPI.getHandCount(c) < 14 then
            daLoot(c)
            d.lootPlaysRemaining = math.max(d.lootPlaysRemaining, 1)
            dado = 2
        end
        if acoes > 14 or dado == 1 then
            acoes = 0
            anota("passa a vez")
            G.FS4_UI_EndTurn(pessoa(c))
            M.passar(4)
            -- So quem ainda esta na vez pode cumprir o ataque obrigatorio
            local bloqueado, porque = false, nil
            if D().activeColor == c then bloqueado, porque = FS4.TurnEngine.checkMandatoryAttackBlock(c) end
            if bloqueado then
                acoes = -4
                anota("ataque obrigatorio: " .. tostring(porque))
                local _, noTopo = FS4.Combat.getRequiredTarget()
                if noTopo then FS4.Combat.attackTopDeck(c) M.passar(1.5) -- Gaper: so o topo do baralho serve
                elseif FS4.PlayerFights.canDeclare(c) and r(1, 2) == 1 then G.FS4_UI_AttackPlayer(pessoa(c)) else FS4.Combat.startAttack(r(1, 2), c) end
            end
        elseif dado <= 3 then
            local mao = pessoa(c).getHandObjects()
            if #mao > 0 and (d.lootPlaysRemaining or 0) > 0 then local x = LOOTS and r(1, 3) > 1 and mao[#mao] or escolhe(mao) anota("joga " .. x.getName() .. " (" .. x.getGUID() .. ")") FS4.CardButtons.playLootFromHand(x, c) end
        elseif dado <= 5 then
            local i = r(1, 14)
            if (ITENS7 or TESOUROS) and r(1, 3) > 1 then i = r(9, 13) elseif INICIAIS and r(1, 4) > 1 then i = ({ 1, 2, 9, 10, 11, 12 })[r(1, 6)] end
            local x = cartaNo(c, i)
            if x and x.tag == "Card" then
                local paga = nil
                for _, b in ipairs(x._d.botoes) do if tostring(b.click_function):find("FS4_CB_Pay", 1, true) then paga = b end end
                if paga and r(1, 2) == 1 then anota("paga " .. x.getName() .. " (" .. x.getGUID() .. ")") G[paga.click_function](x, c, false)
                elseif FS4.CardButtons.isActivatable(x.getGUID()) then anota("gira " .. x.getName() .. " (" .. x.getGUID() .. ")") M.girar(x, c) end
            end
        elseif dado == 6 then
            if FS4.TableAPI.getCoins(c) >= 5 then anota("compra na loja") if r(1, 3) == 1 then FS4.Shop.buyTopDeck(c) else FS4.Shop.buySlot(r(1, 2), c) end end
        elseif FS4.TableAPI.getLife(c) > 0 then
            local sala = FS4.Rooms.getActiveRoomGuid()
            if FS4.PlayerFights.canDeclare(c) and r(1, 3) > 1 then anota("ataca um jogador") G.FS4_UI_AttackPlayer(pessoa(c))
            elseif FS4.Rooms.isAttackable(sala) and r(1, 2) == 1 then anota("ataca a Sala") FS4.Combat.startItemAttack(sala, c)
            elseif r(1, 5) == 1 then anota("ataca o topo") FS4.Combat.attackTopDeck(c) M.passar(1.5)
            else
                local s = r(1, MONSTROS8D and FS4.MonsterSlots.count() or 2)
                local forcado = FS4.GroupFights.getForcedMonster(c) -- pode estar num espaco novo (Os Cavaleiros)
                s = forcado and r(1, 3) > 1 and FS4.MonsterEffects.slotOf(forcado) or s
                anota("ataca o slot " .. s) FS4.Combat.startAttack(s, c) end
        end
    end

    -- Partida -----------------------------------------------------------------
    G.FS4_UI_StartGame(pessoa(jog[1]))
    M.passar(6)
    for volta = 1, 12 do
        local falta = false
        for _, c in ipairs(jog) do
            if D().pendingDrafts[c] then G.FS4_UI_DraftPick(pessoa(c), nil, "fs4_draft_opt_" .. c .. "_" .. r(1, #D().pendingDrafts[c].options)) falta = true
            else for i = 1, 3 do G["FS4_EDEN_Pick_" .. c .. "_" .. i](nil, c) end end
        end
        M.passar(3)
        if D().turnNumber > 0 then break end
    end
    M.passar(5)
    if SALAS then
        local p = FS4.Config.DECKS.ROOM.slotPos
        D().roomsEnabled = true
        M.trazer(SALAS[(semente - 1) % #SALAS + 1], { p.x, 2.6, p.z }, 180)
        -- Combinam as Maldicoes com as Salas de um jeito diferente a cada oito sementes
        for i, g in ipairs({ "811653", "1eb7e5", "00df77", "6fd940", "b00de2" }) do
            local dono = jog[(i + math.floor((semente - 1) / 8)) % #jog + 1]
            local q = G.PONTOS[dono][({ 15, 16, 14, 13, 12 })[i]]
            M.trazer(g, { q[1], 1.9, q[3] }, FS4.Config.COLOR_INFO[dono].rotY)
        end
        M.passar(3)
    end
    if ESPECIAIS then
        D().roomsEnabled = true
        for i = 1, 5 do
            local g, dono = ESPECIAIS.MALDICAO[(semente * 5 + i) % #ESPECIAIS.MALDICAO + 1], jog[(i + semente) % #jog + 1]
            local q = G.PONTOS[dono][({ 15, 16, 14, 13, 12 })[i]]
            M.trazer(g, { q[1], 1.9, q[3] }, FS4.Config.COLOR_INFO[dono].rotY)
            usos[g] = usos[g] + 1
        end
        for i, p in ipairs(FS4.Config.DECKS.SOUL.bonusSlots) do
            local antiga = FS4.TableAPI.getTopCardAt(p, 1.2)
            if antiga then antiga.setPosition({ 60 + i * 4, 2, 70 }) end
            M.trazer(ESPECIAIS.ALMA_BONUS[(semente * 3 + i) % #ESPECIAIS.ALMA_BONUS + 1], { p.x, 1.8, p.z }, 180)
        end
        for _, c in ipairs(jog) do FS4.TableAPI.changeCoins(c, 10, true, true) end
        M.passar(3)
    end
    if GRUPO then
        for i = #GRUPO, 1, -1 do
            local g = GRUPO[(i + semente) % #GRUPO + 1]
            if i <= 2 then M.porMonstro(i, g) else M.trazer(g, { 60, 2, 60 }) M.passar(0.5) FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) end
            M.passar(1)
        end
        M.darItem(jog[semente % #jog + 1], 12, "3003de")
        M.darItem(jog[(semente + 1) % #jog + 1], 13, "398bf0")
        M.passar(3)
    end
    if MONSTROS8D then
        for i = 1, 12 do
            local g = MONSTROS8D[((semente - 1) * 12 + i - 1) % #MONSTROS8D + 1]
            if g == "0203de" then M.porMonstro(1, g) M.passar(1) -- Os Cavaleiros/A Fera nunca entram no baralho
            elseif i <= 2 then M.porMonstro(i, g) M.passar(1)
            else M.trazer(g, { 60, 2, 60 }) M.passar(0.5) FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) M.passar(1) end
        end
        M.passar(3)
    end
    if DUELO then
        local carta = DUELO[(semente - 1) % #DUELO + 1]
        local p = FS4.Config.DECKS.ROOM.slotPos
        if FS4.CardsDB[carta].tipo == "SALA" then D().roomsEnabled = true M.trazer(carta, { p.x, 2.6, p.z }, 180) else M.porMonstro(1, carta) end
        for i, g in ipairs({ "2196fc", "bebd38", "a0f6af", "75f5ab", "7b3f82" }) do -- Krampus, Assombracao, o evento e os que permitem
            if g ~= carta and (i + semente) % 2 == 0 or g == "a0f6af" then M.trazer(g, { 60, 2, 60 }) M.passar(0.5) FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) M.passar(1) end
        end
        M.darItem(jog[semente % #jog + 1], 12, "5a83e1")
        M.darItem(jog[(semente + 1) % #jog + 1], 13, ({ "8f2d43", "51ccef", "93e5b2", "4da4b2", "e78eb0", "c8a151" })[semente % 6 + 1])
        M.passar(3)
    end
    if ITENS7 then
        G.Hands = { hiding = 1 }
        local lemegeton = M.obj("792bca") -- item inicial: entra no lugar de um tesouro
        for i = 1, NJOG * 5 do
            local g = ITENS7[(i * 5 + semente * 3) % #ITENS7 + 1]
            if i == NJOG * 5 and semente % 2 == 0 and not (lemegeton and FS4.CardButtons.findCardOwner(lemegeton)) then g = "792bca" end
            M.darItem(jog[i % #jog + 1], 9 + math.floor((i - 1) / NJOG), g)
        end
        for _, c in ipairs(jog) do FS4.TableAPI.changeCoins(c, 5, true, true) end
        D().lootPlaysRemaining = 1 -- os loots que ficam na mesa (Moeda Falsificada...) contaram como jogados
        M.passar(3)
    end
    if TESOUROS then
        if not TESOUROS[1] then
            for g, carta in G.pairs(FS4.CardsDB) do if carta.tipo == "TESOURO" then table.insert(TESOUROS, g) end end
            table.sort(TESOUROS)
        end
        for i = 1, NJOG * 5 do
            local g = TESOUROS[((semente - 1) * 21 + i - 1) % #TESOUROS + 1]
            if not (M.obj(g) and FS4.CardButtons.findCardOwner(M.obj(g))) then M.darItem(jog[i % #jog + 1], 9 + math.floor((i - 1) / NJOG), g) end
        end
        for _, c in ipairs(jog) do FS4.TableAPI.changeCoins(c, 8, true, true) end
        M.passar(3)
    end
    if INICIAIS then
        local function tira(c, i) local x = cartaNo(c, i) if x then x.setPosition({ 70 + i * 4, 2, 60 }) M.passar(1) end end
        for i, c in ipairs(jog) do
            tira(c, 1) tira(c, 2)
            M.darItem(c, 1, INICIAIS.pers[((semente - 1) * NJOG + i - 1) % #INICIAIS.pers + 1]) M.passar(2)
        end
        for i = 1, NJOG * 4 do
            local g = INICIAIS.itens[((semente - 1) * NJOG * 4 + i - 1) % #INICIAIS.itens + 1]
            if not (M.obj(g) and FS4.CardButtons.findCardOwner(M.obj(g))) then M.darItem(jog[i % #jog + 1], 9 + math.floor((i - 1) / NJOG), g) end
        end
        for _, c in ipairs(jog) do FS4.TableAPI.changeCoins(c, 5, true, true) end
        M.passar(3)
    end
    if D().turnNumber == 0 then falha("a partida comeca", "ninguem recebeu o turno 1") end
    for _, c in ipairs(jog) do if not GRUPO and not ITENS7 and not TESOUROS and #pessoa(c).getHandObjects() < 3 then falha("3 loots iniciais", c .. " tem " .. #pessoa(c).getHandObjects()) end end
    conferir()

    local parado, ultimo, passos = 0, "", 0
    while D().turnNumber > 0 and D().turnNumber <= TURNOS and not D().winnerColor and passos < TURNOS * 150 do
        passos = passos + 1
        local ok, e = pcall(agir)
        if not ok then falha("nenhum erro de script: " .. tostring(e):sub(1, 160), tostring(e)) end
        M.passar(r(1, 3) * 0.5)
        conferir()
        if passos % 12 == 0 then M.passar(3) conferirCartas() end
        local sinal = D().turnNumber .. "|" .. FS4.Stack.count() .. "|" .. #historico
        if D().turnNumber .. "|" .. tostring(D().activeColor) == ultimo then parado = parado + 1 else parado = 0 end
        ultimo = D().turnNumber .. "|" .. tostring(D().activeColor)
        if parado > TRAVOU then falha("o turno sempre avanca", "parado no turno " .. ultimo .. ", pilha " .. FS4.Stack.count() ..
            (FS4.Combat.isActive() and (", luta de " .. tostring(FS4.Combat.getCurrent().attackerColor) .. " aberta") or "")) break end
    end
    M.passar(5) conferirCartas() M.passar(5) conferirCartas() conferir()
    return falhas, D().turnNumber, passos, D().winnerColor, historico, contas, usos
end

-- bots.lua mutacao: quebra regras numa copia em memoria e confere se os bots percebem
if ARGS[1] == "mutacao" then
    TURNOS, NJOG = 8, 2
    local escaparam = 0
    for _, m in ipairs({
        { "espadinha igual ao dano", "FS4.TableAPI.getAttack(color) + bonus", "FS4.TableAPI.getAttack(color) + bonus + 1" },
        { "nenhuma carta some", "local existing = TableAPI.getDiscardObject(deckKey)", "do card.destruct() return true end local existing = TableAPI.getDiscardObject(deckKey)" },
        { "o turno sempre avanca", "TurnEngine.completePassTurnAfterRoom(current)\n    end", "\n    end" },
        { "loot do turno entregue", "FS4.TableAPI.drawLootToPlayer(newColor", "(function() end)(newColor" },
    }) do
        TROCAR = function(src)
            local i, j = src:find(m[2], 1, true)
            if not i then error("trecho da mutacao nao existe mais no codigo: " .. m[1], 0) end
            return src:sub(1, i - 1) .. m[3] .. src:sub(j + 1)
        end
        local achou
        for s = 1, 6 do
            for _, f in ipairs((partida(s))) do if f.regra == m[1] then achou = s end end
            if achou then break end
        end
        print((achou and "percebida " or "ESCAPOU   ") .. m[1] .. (achou and (" (semente " .. achou .. ")") or ""))
        if not achou then escaparam = escaparam + 1 end
    end
    if escaparam > 0 then error(escaparam .. " mutacao(oes) escaparam", 0) end
    return
end

local total, regras, usosTotal = 0, {}, {}
for s = PRIMEIRA, ULTIMA do
    local ok, falhas, turnos, passos, venceu, hist, contas, usos = pcall(partida, s)
    if not ok then falhas, turnos, passos = { { regra = "o proprio teste quebrou", detalhe = tostring(falhas), turno = 0, hist = "" } }, 0, 0 end
    print(string.format("semente %d: %s, %d turnos, %d acoes%s", s, #falhas == 0 and "ok" or (#falhas .. " FALHA(S)"), turnos, passos, venceu and (", venceu " .. venceu) or "") ..
        (DUELO and contas and string.format(" | %d ataques a jogador, %d mortes, %d itens entregues, %d eventos", contas.lutas, contas.mortes, contas.entregas, contas.eventos) or ""))
    for k, n in pairs(ok and usos or {}) do usosTotal[k] = (usosTotal[k] or 0) + n end
    if DETALHE then for _, h in ipairs(hist or {}) do print("    " .. h) end end
    for _, f in ipairs(falhas) do
        total = total + 1
        regras[f.regra] = regras[f.regra] or {}
        table.insert(regras[f.regra], s)
        if #regras[f.regra] <= 2 then print("    turno " .. f.turno .. " | " .. f.regra .. "\n      " .. f.detalhe .. "\n" .. f.hist) end
    end
end
for regra, sementes in pairs(regras) do print("RESUMO: " .. regra .. " -> " .. #sementes .. " partida(s), sementes " .. table.concat(sementes, " ")) end
if ITENS7 or INICIAIS or LOOTS or TESOUROS then
    local t = {}
    for k, n in pairs(usosTotal) do t[#t + 1] = k .. " " .. n end
    table.sort(t)
    print("usos: " .. table.concat(t, ", "))
end
if MONSTROS8D then
    local mortos, faltam = 0, {}
    for _, g in ipairs(MONSTROS8D) do if usosTotal[g] > 0 then mortos = mortos + 1 else faltam[#faltam + 1] = g end end
    print("monstros mortos e eventos resolvidos: " .. mortos .. " de " .. #MONSTROS8D .. "; nenhuma vez: " .. table.concat(faltam, " "))
end
if ESPECIAIS then
    for tipo, lista in pairs(ESPECIAIS) do
        local n, faltam = 0, {}
        for _, g in ipairs(lista) do if usosTotal[g] > 0 then n = n + 1 else faltam[#faltam + 1] = g end end
        print(tipo .. ": " .. n .. " de " .. #lista .. " apareceram (almas: foram ganhas); nenhuma vez: " .. table.concat(faltam, " "))
    end
end
print(string.format("%d partida(s), %d falha(s)", ULTIMA - PRIMEIRA + 1, total))
if total > 0 then error("alguma regra quebrou; repita com a mesma semente e 'detalhe'", 0) end
