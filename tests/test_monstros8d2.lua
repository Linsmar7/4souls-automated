-- ============================================================================
-- test_monstros8d2.lua — Etapa 8d2: do 100o monstro ao fim, em ordem de nome (Monstro Encantado ate Wizoob), e os 35 eventos.
-- Uso: python tests/run_real.py test_monstros8d2.lua [parte do nome, ou 1/4, 2/4...]   (ajudantes em apoio_monstros.lua)
-- ============================================================================

-- Numeros ----------------------------------------------------------------------------------------------------------------------
-- { vida, dado, ataque, almas, moedas, loots, tesouros, recompensa por dado } impressos na carta
local CARTAS = {
    ["3d2b30"]={4,3,1,1,0,0,2,""}, ["5abe2d"]={5,4,1,1,0,0,1,""}, ["77b382"]={3,5,1,0,0,0,1,""}, ["c6a697"]={4,3,1,0,0,0,1,""},
    ["0b8284"]={2,3,1,0,0,1,0,""}, ["6c91ec"]={3,4,2,1,0,0,1,""}, ["f53ca6"]={1,2,1,0,1,0,0,""}, ["9fe9a7"]={1,4,1,0,4,0,0,""},
    ["2d8495"]={1,3,1,0,0,1,0,""}, ["17c5c1"]={1,2,4,0,6,0,0,""}, ["9aa582"]={1,4,3,0,2,0,0,""}, ["602b4c"]={1,3,1,0,3,0,0,""},
    ["6cbb45"]={2,4,1,0,0,1,0,""}, ["80dfc3"]={1,3,1,0,3,0,0,""}, ["d6ec0d"]={3,3,1,1,0,3,0,""}, ["123428"]={4,4,1,1,0,0,1,""},
    ["6ef387"]={2,4,1,0,4,0,0,""}, ["38cf60"]={2,5,1,0,4,0,0,""}, ["be93fc"]={2,4,1,0,4,0,0,""}, ["d1db09"]={2,3,2,1,0,3,0,""},
    ["8e9ce3"]={3,4,1,0,0,0,0,"rollGainLoots"}, ["45c819"]={3,4,1,0,6,0,0,""}, ["12a90b"]={3,4,1,1,0,2,0,""}, ["2b135d"]={4,5,2,1,0,0,1,""},
    ["31d3d6"]={6,3,6,1,3,0,0,""}, ["d41fb9"]={4,3,1,1,0,2,0,""}, ["91d04a"]={4,4,1,1,0,0,1,""}, ["c89dbb"]={3,4,1,1,0,3,0,""},
    ["f4f3cd"]={1,4,2,0,0,1,0,""}, ["0689fc"]={1,4,2,0,0,1,0,""}, ["e68cc9"]={2,4,1,1,5,0,0,""}, ["933247"]={2,3,1,0,0,1,0,""},
    ["0e753c"]={2,3,1,0,5,0,0,""}, ["80914b"]={1,3,1,0,0,2,0,""}, ["689c91"]={3,0,0,0,0,1,0,""}, ["7853da"]={4,4,1,1,7,0,0,""},
    ["7a9393"]={2,3,1,0,4,0,0,""}, ["8754d5"]={2,3,1,0,0,1,0,""}, ["a8e826"]={4,4,1,1,0,2,0,""}, ["ae9fce"]={2,4,1,1,5,0,0,""},
    ["dd98c3"]={2,3,1,0,0,1,0,""}, ["b8681c"]={2,4,1,0,3,0,0,""}, ["4b8ca1"]={2,4,1,0,5,0,0,""}, ["9604ef"]={3,4,1,1,3,0,0,""},
    ["e6f216"]={2,4,1,0,5,0,0,""}, ["c5df93"]={3,4,1,1,0,0,1,""}, ["82a433"]={1,5,1,0,0,2,0,""}, ["096f51"]={3,4,2,0,6,0,0,""},
    ["2f5aff"]={2,3,1,0,3,0,0,""}, ["fcce35"]={1,4,2,0,4,0,0,""}, ["f47858"]={1,4,2,0,0,1,0,""}, ["97f9c8"]={6,4,2,2,0,0,2,""},
    ["4f5178"]={3,4,1,1,0,0,1,""}, ["e40983"]={4,2,1,1,0,0,1,""}, ["837058"]={4,2,1,0,3,0,0,""}, ["01306f"]={4,5,1,1,0,2,0,""},
    ["238453"]={1,5,1,0,3,0,0,""}, ["501c75"]={2,5,2,0,6,0,0,""}, ["027f04"]={3,4,1,0,0,0,0,"rollGainCoins"}, ["9c8b15"]={8,5,1,1,40,0,0,""},
    ["011710"]={2,5,0,0,3,0,0,""}, ["12fbcd"]={2,4,1,0,3,0,0,""}, ["a720f4"]={3,4,1,1,0,2,0,""}, ["a97f41"]={3,5,1,0,0,3,0,""},}
T("Numeros: vida, dado, ataque, alma e recompensa dos 64 monstros, no cadastro e no script base", function(M, FS4) confereNumeros(M, FS4, CARTAS) end)
T("Cartas sem texto: ataque comum, erro fere, acerto fere, morte paga", function(M, FS4)
    confereSemTexto(M, FS4, CARTAS, { "77b382", "f53ca6", "7a9393", "dd98c3", "f47858", "837058", "238453", "011710", "a720f4" })
end)

-- Jogada de ataque com um numero certo: resolve antes do dano dela ---------------------------------------------------------------
local function novaLuta(M, guid, vidaM) M.G.FS4.Combat.endCombat("x", true) D(M).attacksRemaining, D(M).phase = 3, "ACAO" por(M, 1, guid, vidaM) luta(M) eq(alvo(M), guid, "luta") end
local function passou(M) M.passar(6) return D(M).activeColor ~= "Blue" end
T("Satan!: 6 mata um jogador vivo a escolha, sem recusar, e o golpe acerta", function(M, FS4)
    todosCom(M, 5) daVida(M, "Green", 0) novaLuta(M, "97f9c8") ataca(M, 6) eq(#mira(M).players, 2, "so os vivos") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) eq(mira(M) ~= nil, true, "obrigatorio") aponta(M, "Red") vidas(M, 5, 0, 0) eq(hp(M, 1), 5, "golpe") ataca(M, 5) eq(mira(M), nil, "5 nao")
end, TRES)
T("Mao da Mamae: 6 do atacante cancela tudo e passa a vez, sem golpe, mesmo devendo um ataque", function(M)
    novaLuta(M, "be93fc") D(M).mandatoryAttacksRemaining = 1 ataca(M, 6) eq(hp(M, 1), 2, "sem golpe") eq(lutando(M), false, "luta") eq(pilha(M), 0, "Pilha") eq(passou(M), true, "vez")
end)
T("Mao da Mamae: 6 de quem nao ataca nao encerra", function(M) novaLuta(M, "be93fc") dado(M, "Red", 6) eq(lutando(M), true, "luta") eq(passou(M), false, "vez") end)
T("Steven: 2 fere o atacante em 2 e o golpe acerta; 6 encerra o turno, mesmo devendo um ataque", function(M)
    todosCom(M, 5) novaLuta(M, "e40983") ataca(M, 2) eq(vida(M, "Blue"), 3, "2 de dano") eq(hp(M, 1), 3, "2 acerta") D(M).mandatoryAttacksRemaining = 1 ataca(M, 6) eq(hp(M, 1), 3, "6 sem golpe") eq(passou(M), true, "vez")
end)
T("Steven: se o 2 mata quem ataca, nao ha golpe", function(M) daVida(M, "Blue", 2) novaLuta(M, "e40983") ataca(M, 2) eq(vida(M, "Blue"), 0, "morreu") eq(hp(M, 1), 4, "sem golpe") end)
T("Ossudo: 1 da +2 de ataque, ja neste golpe e ate o fim do turno", function(M)
    todosCom(M, 9) novaLuta(M, "933247") ataca(M, 1) eq(vida(M, "Blue"), 6, "1 + 2") M.G.FS4.Combat.endCombat("x", true) D(M).attacksRemaining, D(M).phase = 1, "ACAO" luta(M) eq(ataque(M), 3, "noutra luta") ataca(M, 1) eq(ataque(M), 5, "soma") M.G.FS4.Combat.endCombat("x", true) vira(M) D(M).phase = "ACAO" luta(M, 1, D(M).activeColor) eq(ataque(M), 1, "acabou")
end)
T("Ossudo Encantado: 6 fere um jogador a escolha; morto, outro ganha 5c depois da recompensa", function(M, FS4)
    todosCom(M, 5) novaLuta(M, "0e753c", 9) ataca(M, 6) FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) aponta(M, "Red") vidas(M, 5, 4, 5) FS4.Combat.endCombat("x", true)
    local b, g = moedas(M, "Blue"), moedas(M, "Green") morre(M, "0e753c", "Red") eq(#mira(M).players, 2, "outros") eq(moedas(M, "Blue"), b + 5, "recompensa antes") aponta(M, "Green") eq(moedas(M, "Green"), g + 5, "Green")
end, TRES)
T("Pernas Longas do Papai: 1 da +1 de dado a cada monstro ate o fim do turno", function(M)
    todosCom(M, 9) novaLuta(M, "7853da") ataca(M, 1) eq(precisa(M), 5, "ele") M.G.FS4.Combat.endCombat("x", true) D(M).phase = "ACAO" luta(M, 2) eq(precisa(M), 3, "o outro") M.G.FS4.Combat.endCombat("x", true) vira(M) eq(D(M).monsterRollModAll, 0, "acabou")
end)
T("Pin, Saltador e Saltador Flamejante nao sofrem dano no 6; no 5, sim", function(M)
    todosCom(M, 9) for _, g in ipairs({ "ae9fce", "2f5aff", "fcce35" }) do novaLuta(M, g, 9) ataca(M, 6) eq(hp(M, 1), 9, g .. " 6") ataca(M, 5) eq(hp(M, 1), 8, g .. " 5") bate(M, 1, 1) eq(hp(M, 1), 7, g .. " bomba") end eq(vida(M, "Blue"), 9, "6 nao e erro")
end)
T("Rainha da Carnica: sem dano com 4 ou 5", function(M) novaLuta(M, "c5df93") for _, n in ipairs({ 4, 5 }) do ataca(M, n) eq(hp(M, 1), 3, n) end ataca(M, 6) eq(hp(M, 1), 2, "6") end)
T("Nulo: jogada de ataque sim, jogada nao, enquanto estiver em jogo; bomba sempre", function(M) novaLuta(M, "45c819", 9) ataca(M, 6) eq(hp(M, 1), 8, "1a") ataca(M, 6) eq(hp(M, 1), 8, "2a") ataca(M, 6) eq(hp(M, 1), 7, "3a") bate(M, 1, 1) eq(hp(M, 1), 6, "bomba") end)
T("Cerebro e Enxame: quem so ataca junto nao dispara (9c8b15 e a prova)", function(M)
    todosCom(M, 9) novaLuta(M, "9c8b15") ataca(M, 6) eq(topo(M) and topo(M).ownerColor, "Red", "todos os outros atacam") resolve(M, 6) eq(topo(M).ownerColor, "Green", "na ordem") resolve(M, 1) eq(hp(M, 1), 6, "dois acertos") vidas(M, 9, 9, 8)
end, TRES)
T("Ultra Greed: quem mata ganha as 40c; a alma e do ativo", function(M)
    todosCom(M, 9) novaLuta(M, "9c8b15", 1) local b, r, a = moedas(M, "Blue"), moedas(M, "Red"), almas(M, "Blue") ataca(M, 1) resolve(M, 6) M.passar(5) eq(moedas(M, "Red"), r + 40, "Red") eq(moedas(M, "Blue"), b, "Blue") eq(almas(M, "Blue"), a + 1, "alma")
end)

-- Ao causar ou sofrer dano --------------------------------------------------------------------------------------------------------------
T("Monstro II: a cada dano que causa, o ativo rola: 1-3 direita, 4-6 esquerda", function(M)
    todosCom(M, 9) novaLuta(M, "5abe2d") ataca(M, 1) dadoDoAtivo(M, 3) vidas(M, 8, 9, 8) ataca(M, 1) dadoDoAtivo(M, 4) vidas(M, 7, 8, 8) ataca(M, 6) eq(pilha(M), 0, "sofrer dano nao rola") M.G.FS4.CardEngine.executeEffect({ kind = "preventDamage", amount = 1 }, "Blue", "x") ataca(M, 1) eq(pilha(M), 0, "prevenido nao rola")
end, TRES)
T("Raiva Rastejante: o mesmo dano no jogador a esquerda, com bonus", function(M) todosCom(M, 9) novaLuta(M, "82a433", 9) ataca(M, 1) vidas(M, 8, 8, 9) D(M).monsterAtkModByGuid["82a433"] = 2 ataca(M, 1) vidas(M, 5, 5, 9) end, TRES)
T("Verruga: cura 1 a cada dano que causa, sem passar do maximo; prevenido nao", function(M)
    todosCom(M, 9) novaLuta(M, "12fbcd", 1) M.G.FS4.CardEngine.executeEffect({ kind = "preventDamage", amount = 1 }, "Blue", "x") ataca(M, 1) eq(hp(M, 1), 1, "prevenido") ataca(M, 1) eq(hp(M, 1), 2, "curou") ataca(M, 1) eq(hp(M, 1), 2, "maximo")
end)
T("O Inchado: dano de combate fere tambem cada nao ativo em 1", function(M) todosCom(M, 9) novaLuta(M, "91d04a") ataca(M, 1) vidas(M, 8, 8, 8) end, TRES)
T("Redondinho: dano de combate fere cada monstro em 1, ele tambem", function(M) todosCom(M, 9) por(M, 2, HUSH) novaLuta(M, "096f51") ataca(M, 1) eq(vida(M, "Blue"), 7, "Blue") eq(hp(M, 1), 2, "ele") eq(hp(M, 2), 7, "o outro") end)
T("Pulador: dano dobrado no 1", function(M) todosCom(M, 9) novaLuta(M, "e6f216") ataca(M, 1) eq(vida(M, "Blue"), 7, "1") ataca(M, 2) eq(vida(M, "Blue"), 6, "2") end)
T("Mordizita: -1 so na proxima jogada do atacante, por dano de combate", function(M)
    novaLuta(M, "0b8284", 9) bate(M, 1, 1) rola(M, 6) eq(topo(M).rollMod or 0, 0, "bomba nao") resolve(M, 6) rola(M, 6) eq(topo(M).rollMod, -1, "proxima") resolve(M, 1) rola(M, 6) eq(topo(M).rollMod or 0, 0, "acabou")
end)
T("Multi-Cerebro: qualquer dano da -2 na proxima jogada de ataque", function(M) novaLuta(M, "d6ec0d", 9) bate(M, 1, 1) rola(M, 6) eq(topo(M).rollMod, -2, "bomba") resolve(M, 1) rola(M, 6) eq(topo(M).rollMod or 0, 0, "so uma") end)
T("Multi-Cerebro: a proxima jogada pode ser de quem ataca junto", function(M)
    todosCom(M, 9) novaLuta(M, "9c8b15") por(M, 2, "d6ec0d") rola(M, 1) bate(M, 2, 1) resolve(M, 1) eq(topo(M).ownerColor, "Red", "Red ataca") eq(topo(M).rollMod, -2, "Red com -2") resolve(M, 1) rola(M, 1) eq(topo(M).rollMod or 0, 0, "Blue sem")
end)
T("Sombrio: +1 de ataque a cada dano, ate o fim do turno", function(M) todosCom(M, 9) novaLuta(M, "4f5178", 9) bate(M, 1, 1, "Red") eq(ataque(M), 2, "bomba") ataca(M, 6) eq(ataque(M), 3, "golpe") ataca(M, 1) eq(vida(M, "Blue"), 6, "dano") M.G.FS4.Combat.endCombat("x", true) vira(M) eq(next(D(M).monsterAtkModByGuid), nil, "acabou") end)
T("Tumor: cada nao ativo sofre 1 a cada dano, tambem no golpe final", function(M) por(M, 1, "501c75") todosCom(M, 9) bate(M, 1, 1, "Red") vidas(M, 9, 8, 8) bate(M, 1, 1) vidas(M, 9, 7, 7) end, TRES)
T("Mascara da Infamia: +2 de dado com 1 de vida; Tripinhas: -1 com 2 ou menos", function(M) novaLuta(M, "123428", 2) eq(precisa(M), 4, "2") bate(M, 1, 1) eq(precisa(M), 6, "1") novaLuta(M, "01306f", 3) eq(precisa(M), 5, "3") bate(M, 1, 1) eq(precisa(M), 4, "2") bate(M, 1, 1) eq(precisa(M), 4, "1") end)
T("O Duque das Moscas: o ativo rola a cada dano; 1 previne", function(M) por(M, 1, "d41fb9") bate(M, 1, 1, "Red") eq(hp(M, 1), 4, "espera") dadoDoAtivo(M, 1) eq(hp(M, 1), 4, "1") bate(M, 1, 2) dadoDoAtivo(M, 2) eq(hp(M, 1), 2, "2") end)
T("O Acoite: chicote evita o dano e fere os nao ativos; empate da 1 loot ao ativo", function(M)
    todosCom(M, 5) por(M, 1, "12a90b") bate(M, 1, 1) opta(M, "hicote") opta(M, "hicote", "Red") M.passar(1) eq(hp(M, 1), 3, "evitou") vidas(M, 5, 4) local n = mao(M, "Blue") bate(M, 1, 1) opta(M, "hicote") opta(M, "ecuar", "Red") M.passar(2) eq(hp(M, 1), 2, "sofreu") eq(mao(M, "Blue"), n + 1, "loot") vidas(M, 5, 4)
end)
T("Orgulho: atacado, o ativo escolhe um jogador, que descarta 2; pode ser ele mesmo", function(M, FS4)
    poeMao(M, "Red", 3) local n = mao(M, "Red") por(M, 1, "e68cc9") luta(M) eq(#mira(M).players, 2, "todos") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) aponta(M, "Red") for _ = 1, 2 do if escolha(M, "Red") then FS4.CardEngine.pickChoice("Red", 1) end M.passar(1.5) end eq(mao(M, "Red"), n - 2, "descartou 2") eq(lutando(M), true, "a luta segue")
end)

-- Rolagens de qualquer jogador -------------------------------------------------------------------------------------------------------------
T("Tumor Amaldicoado: 4 de qualquer jogador fere cada jogador em 1; a recompensa e o dado", function(M)
    todosCom(M, 9) por(M, 1, "027f04") dado(M, "Red", 4) vidas(M, 8, 8, 8, "4") dado(M, "Blue", 3) vidas(M, 8, 8, 8, "3") luta(M) ataca(M, 4) vidas(M, 7, 7, 7, "ataque 4") M.G.FS4.Combat.endCombat("x", true) local c = moedas(M, "Blue") M.dado = 5 morre(M, "027f04") M.dado = nil eq(moedas(M, "Blue"), c + 5, "Xc")
end, TRES)
T("Mao Amaldicoada da Mae: 6 do ativo encerra o turno; no ataque, a qualquer monstro, sem dano", function(M)
    por(M, 2, "6ef387") por(M, 1, HUSH) dado(M, "Red", 6) eq(passou(M), false, "6 de outro") D(M).mandatoryAttacksRemaining = 1 luta(M) ataca(M, 6) eq(hp(M, 1), 8, "sem golpe") eq(lutando(M), false, "luta") eq(passou(M), true, "vez")
end)
T("Mao Amaldicoada da Mae: 6 em rolagem comum do ativo tambem, com a Pilha cancelada", function(M, FS4) por(M, 2, "6ef387") FS4.Stack.push({ type = "TRIGGER", ownerColor = "Red", title = "x" }) dado(M, "Blue", 6) eq(pilha(M), 0, "Pilha") eq(passou(M), true, "vez") end)
T("Olho da Mae Sagrado: 2 de qualquer jogador: quem rolou pode recarregar 1 item, ou nao", function(M, FS4)
    local function virado() return math.floor(M.obj("de35a9").getRotation().y - FS4.Config.COLOR_INFO.Red.rotY + 0.5) % 360 == 90 end
    item(M, "Red", "de35a9", 4) M.obj("de35a9").setRotation({ 0, (FS4.Config.COLOR_INFO.Red.rotY + 90) % 360, 0 }) M.passar(0.5) por(M, 1, "0689fc") dado(M, "Red", 2) opta(M, "Nao recarregar", "Red") eq(virado(), true, "recusou") dado(M, "Red", 2) FS4.CardEngine.pickChoice("Red", 1) M.passar(1.5) eq(virado(), false, "recarregou")
end)
T("Ossudo Sagrado: 6 de qualquer jogador: quem rolou olha 3 cartas de um baralho", function(M, FS4) por(M, 1, "80914b") dado(M, "Red", 6) if escolha(M, "Red") then FS4.CardEngine.pickChoice("Red", 1) M.passar(1) end eq(D(M).looks.Red ~= nil, true, "Red olha") end)
T("O Mestre da Chuva: 1 de qualquer jogador da 1 loot a ele; morto, procura uma Maldicao", function(M, FS4)
    por(M, 1, "c89dbb") local n = mao(M, "Red") dado(M, "Red", 1) M.passar(2) eq(mao(M, "Red"), n + 1, "loot") bate(M, 1, 9) M.passar(4) local e = escolha(M) eq(e ~= nil, true, "procura") for _, o in ipairs(e.choices) do if o.targetGuid then eq(FS4.CardsDB[o.targetGuid].tipo, "MALDICAO", o.label) end end FS4.CardEngine.pickChoice("Blue", 1) M.passar(2)
    local s = escolha(M) and escolha(M).choices[1].slotId or nil if s then FS4.CardEngine.pickChoice("Blue", 1) M.passar(3) eq(FS4.Combat.classifyMonsterSlot(s), "MALDICAO", "no espaco") end
end)

-- Ao morrer ----------------------------------------------------------------------------------------------------------------------------------
T("Monstro Encantado: a alma vai para outro jogador a escolha", function(M) local b = almas(M, "Blue") morre(M, "3d2b30") aponta(M, "Green") M.passar(4) eq(almas(M, "Blue"), b, "Blue") eq(almas(M, "Green"), 1, "Green") end, TRES)
T("Morcegao e Pernil Encantados: depois da recompensa, outro escolhido ganha 1 tesouro, 1 loot", function(M)
    local b, g = tesouros(M, "Blue"), tesouros(M, "Green") morre(M, "c6a697") aponta(M, "Green") M.passar(4) eq(tesouros(M, "Blue"), b + 1, "Blue") eq(tesouros(M, "Green"), g + 1, "Green")
    b, g = mao(M, "Blue"), mao(M, "Green") morre(M, "8754d5") aponta(M, "Green") M.passar(3) eq(mao(M, "Blue"), b + 1, "Blue loot") eq(mao(M, "Green"), g + 1, "Green loot")
end, TRES)
T("Morte: o ativo mata outro jogador vivo", function(M) todosCom(M, 5) morre(M, "6c91ec", "Red") eq(#mira(M).players, 2, "outros") aponta(M, "Green") vidas(M, 5, 5, 0) end, TRES)
T("Mosca Explosiva e Mosquito: 1 em cada jogador", function(M) todosCom(M, 5) morre(M, "9fe9a7") vidas(M, 4, 4, 4) morre(M, "2d8495") vidas(M, 3, 3, 3) end, TRES)
T("Mulliboom: o ativo causa 3 a um jogador vivo, sem recusar, e a morte conta como dele", function(M, FS4)
    todosCom(M, 5) daVida(M, "Red", 3) item(M, "Blue", "5a83e1", 5) local n = mao(M, "Blue") morre(M, "17c5c1", "Red") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) aponta(M, "Red") M.passar(2) vidas(M, 5, 0, 5) eq(mao(M, "Blue"), n + 1, "Facada nas Costas")
end, TRES)
T("Mulliboom Amaldicoado: a cada morte, a dele tambem, 3 em um vivo sorteado", function(M)
    por(M, 1, "9aa582") por(M, 2, "853f2c", 1) todosCom(M, 9) daVida(M, "Green", 0) bate(M, 2, 1) M.passar(4) eq(vida(M, "Blue") + vida(M, "Red"), 15, "outro morreu") bate(M, 1, 9) M.passar(4) eq(vida(M, "Blue") + vida(M, "Red"), 12, "ele morreu") eq(vida(M, "Green"), 0, "morto nao entra")
end, TRES)
T("Mulliboom Amaldicoado: o sorteio nunca cai em quem ja morreu", function(M) por(M, 1, "9aa582") for i = 1, 6 do daVida(M, "Blue", 9) daVida(M, "Red", 0) por(M, 2, "853f2c", 1) bate(M, 2, 1) M.passar(4) eq(vida(M, "Blue"), 6, "vez " .. i) end end)
T("Mulligan: +1 espaco; Mulligan Sagrado: +2 e pode atacar de novo", function(M)
    local n, a = slots(M), D(M).attacksRemaining morre(M, "602b4c") eq(slots(M), n + 1, "1") eq(D(M).attacksRemaining, a, "sem ataque") D(M).monsterSlotsCount = 2 morre(M, "80dfc3") eq(slots(M), 4, "2") eq(D(M).attacksRemaining, a + 1, "ataque") eq(preso(M), false, "pode")
end)
T("Mulligan Amaldicoada: +1 espaco a cada morte, a dela tambem", function(M) local n = slots(M) por(M, 1, "6cbb45") por(M, 2, "853f2c", 1) bate(M, 2, 1) M.passar(4) eq(slots(M), n + 1, "outro") bate(M, 1, 9) M.passar(4) eq(slots(M), n + 2, "ela") end)
T("Portal Sagrado: +1 ataque a cada morte, a dele tambem, sem obrigacao", function(M) por(M, 1, "4b8ca1") por(M, 2, "853f2c", 1) local a = D(M).attacksRemaining bate(M, 2, 1) M.passar(4) eq(D(M).attacksRemaining, a + 1, "outro") bate(M, 1, 9) M.passar(4) eq(D(M).attacksRemaining, a + 2, "ele") eq(preso(M), false, "pode") end)
T("Portal: o ataque adicional e obrigatorio, em qualquer alvo", function(M) D(M).attacksRemaining = 0 morre(M, "b8681c") eq(D(M).attacksRemaining, 1, "ataque") eq(preso(M), true, "deve") luta(M, 2) eq(lutando(M), true, "ataca") M.G.FS4.Combat.endCombat("x", true) eq(preso(M), false, "cumpriu") end)
T("Mao Morta da Mamae: o ativo pode roubar um item nao eterno de outro", function(M, FS4)
    item(M, "Red", "a1d84e", 5) morre(M, "38cf60", "Red") if mira(M) then aponta(M, "Red") end M.passar(1) opta(M, FS4.CardsDB["a1d84e"].nome) M.passar(2) eq(FS4.CardButtons.findCardOwner(M.obj("a1d84e")), "Blue", "dono")
end)
T("Mumia: com 1 ou 6 volta ao topo depois de pagar; com 3, vira alma do ativo", function(M)
    local n = mao(M, "Blue") M.dado = 1 morre(M, "d1db09") M.passar(3) M.dado = nil eq(info(M, 1).guid, "d1db09", "voltou pela reposicao") eq(mao(M, "Blue"), n + 3, "loots") eq(almas(M, "Blue"), 0, "sem alma") M.dado = 3 bate(M, 1, 9) M.passar(5) M.dado = nil eq(almas(M, "Blue"), 1, "alma")
end)
T("Negro Ossudo: fere quem o matou; o ativo ganha X loots", function(M) todosCom(M, 5) local n = mao(M, "Blue") M.dado = 2 morre(M, "8e9ce3", "Red") M.dado = nil M.passar(2) vidas(M, 5, 4) eq(mao(M, "Blue"), n + 2, "loots") end)
T("O Caido: olha 5 do baralho de monstros antes da reposicao", function(M, FS4) morre(M, "2b135d") eq(FS4.DeckLook.isHeld("MONSTER"), true, "olhando") eq(#D(M).looks.Blue.cards, 5, "cartas") FS4.DeckLook.confirm("Blue") M.passar(6) eq(FS4.DeckLook.isHeld("MONSTER"), false, "devolveu") eq(info(M, 1).ocupado, true, "reposto") end)
T("O Cordeiro: o jogador escolhido da uma alma ao ativo", function(M) local p = M.G.PONTOS.Red[17] M.trazer("c8a342", { p[1], 1.9, p[3] }, 180) M.passar(1) eq(almas(M, "Red"), 1, "preparo") morre(M, "31d3d6") if mira(M) then aponta(M, "Red") end M.passar(3) eq(almas(M, "Red"), 0, "Red") eq(almas(M, "Blue"), 2, "Blue, com a do Cordeiro") end)
T("Olho da Mamae: o ativo pode olhar a mao de outro", function(M, FS4) morre(M, "f4f3cd", "Red") eq(#mira(M).players, 1, "outros") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) eq(mira(M), nil, "pode recusar") end)
T("Pedro: +1 de dado em todos, nao pode ser atacado, morre com qualquer outro e paga", function(M)
    por(M, 2, "689c91") por(M, 1, "853f2c", 1) luta(M, 2) eq(lutando(M), false, "atacado") luta(M, 1) eq(precisa(M), 5, "+1") M.G.FS4.Combat.endCombat("x", true) local n = mao(M, "Blue") bate(M, 1, 1) M.passar(5) eq(info(M, 2).guid ~= "689c91", true, "morreu junto") eq(mao(M, "Blue"), n + 2, "as duas recompensas")
end)
T("Peste: 2 de dano divididos entre dois alvos, sem recusar", function(M, FS4)
    todosCom(M, 5) por(M, 2, HUSH) morre(M, "a8e826", "Red") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) eq(#mira(M).monsters, 1, "nao ela mesma") aponta(M, "Red") vidas(M, 5, 5, 5, "espera o 2o") miraMonstro(M, 2) vidas(M, 5, 4, 5) eq(hp(M, 2), 7, "Hush")
end, TRES)
T("Peste: os 2 no mesmo alvo sao um golpe so, e a morte conta como do ativo", function(M)
    todosCom(M, 5) daVida(M, "Red", 2) item(M, "Blue", "5a83e1", 5) morre(M, "a8e826") M.passar(2) local n = mao(M, "Blue") aponta(M, "Red") eq(vida(M, "Red"), 2, "espera") salva(M) aponta(M, "Red") M.passar(2) vidas(M, 5, 0, 5) eq(mao(M, "Blue"), n + 1, "Facada nas Costas")
end, TRES)
T("Preguica: quem matou descarta a mao; a recompensa e do ativo", function(M) poeMao(M, "Red", 2) local c, n = moedas(M, "Blue"), mao(M, "Blue") morre(M, "9604ef", "Red") M.passar(2) eq(mao(M, "Red"), 0, "Red") eq(mao(M, "Blue"), n, "Blue") eq(moedas(M, "Blue"), c + 3, "3c") end)
T("Wizoob: o jogador escolhido poe uma alma dele no descarte", function(M) local p = M.G.PONTOS.Red[17] M.trazer("c8a342", { p[1], 1.9, p[3] }, 180) M.passar(1) morre(M, "a97f41") aponta(M, "Red") M.passar(3) eq(almas(M, "Red"), 0, "Red") end)

-- Eventos ------------------------------------------------------------------------------------------------------------------------------------
-- O evento entra no espaco e quem clica no botao e o Vermelho: quem resolve e o jogador da vez (Azul)
local function evento(M, guid, s) s = s or 1 por(M, s, guid) M.G.FS4.Combat.startAttack(s, "Red") M.passar(0.5) end
local function noDescarte(M, guid) local o = M.G.FS4.TableAPI.getDiscardObject("MONSTER") if not o then return false end if o.tag ~= "Deck" then return o.getGUID() == guid end for _, c in ipairs(o.getObjects()) do if c.guid == guid then return true end end return false end
local function saiu(M, guid) M.passar(4) eq(noDescarte(M, guid), true, guid .. " no descarte") eq(info(M, 1).ocupado, true, "espaco reposto") end
local function noBaralho(M, guid) return M.G.FS4.DeckLook.deckOrder("MONSTER")[guid] end
T("Evento: quem resolve e o jogador da vez, nao quem clicou, e a carta vai para o descarte", function(M) local b, r = moedas(M, "Blue"), moedas(M, "Red") evento(M, "fce680") dadoDoAtivo(M, 5) eq(moedas(M, "Blue"), b + 6, "Blue") eq(moedas(M, "Red"), r, "Red") saiu(M, "fce680") end)
T("Evento revelado por ataque ao topo: o ataque foi usado, e o monstro que ele cobriu continua em jogo", function(M)
    noTopo(M, "986c5d") todosCom(M, 5) atacaTopo(M, 2) M.passar(2) eq(vida(M, "Blue"), 3, "2 de dano") eq(D(M).attacksRemaining, 0, "ataque usado") eq(lutando(M), false, "sem luta") eq(noDescarte(M, "986c5d"), true, "descarte") eq(info(M, 2).guid, COMUM, "monstro coberto volta") eq(noDescarte(M, COMUM), false, "nao foi descartado")
end)
T("Maldicao revelada por ataque ao topo tambem gasta o ataque", function(M) noTopo(M, "00df77") atacaTopo(M, 2) eq(D(M).attacksRemaining, 0, "ataque") eq(D(M).pendingCurse ~= nil, true, "escolhe o alvo") end)
T("Evento na reposicao do espaco nao gasta ataque", function(M) evento(M, "986c5d") eq(D(M).attacksRemaining, 1, "ataque") end)
T("Bau, Bau Dourado, Bau Sombrio, Quarto Secreto!, Quarto do Anjo: cada faixa do dado", function(M, FS4)
    local faixas = { -- { rolou, moedas, loots, tesouros, vida }
        ["5b14f1"] = { { 2, 0, 1, 0, 0 }, { 3, 0, 2, 0, 0 }, { 6, 0, 3, 0, 0 } }, ["fce680"] = { { 1, 1, 0, 0, 0 }, { 4, 3, 0, 0, 0 }, { 5, 6, 0, 0, 0 } },
        ["614f19"] = { { 1, 0, 0, 1, 0 }, { 4, 0, 1, 0, 0 }, { 5, 0, 2, 0, 0 } }, ["61ebe6"] = { { 2, 0, 0, 1, 0 }, { 3, 5, 0, 0, 0 }, { 6, 7, 0, 0, 0 } },
        ["19e9ea"] = { { 2, 0, 1, 0, 0 }, { 3, 3, 0, 0, 0 }, { 5, 0, 0, 0, -2 } }, ["b8763d"] = { { 1, 1, 0, 0, 0 }, { 4, 0, 2, 0, 0 }, { 6, 0, 0, 0, -2 } },
        ["28219e"] = { { 1, 0, 0, 0, -3 }, { 4, 7, 0, 0, 0 }, { 5, 7, 0, 0, 0 }, { 6, 0, 0, 1, 0 } }, ["e8c3be"] = { { 1, 0, 0, 2, 0 }, { 2, 0, 0, 1, 0 }, { 3, 0, 0, 1, 0 }, { 4, 0, 2, 0, 0 } },
        ["a48cce"] = { { 2, 0, 0, 0, -1 }, { 3, 0, 1, 0, -1 }, { 6, 0, 0, 1, -1 } }
    }
    for g, linhas in pairs(faixas) do for _, l in ipairs(linhas) do
        daVida(M, "Blue", 9) local c, m, t = moedas(M, "Blue"), mao(M, "Blue"), tesouros(M, "Blue") evento(M, g) eq(vida(M, "Blue"), 9, g .. " antes do dado") dadoDoAtivo(M, l[1]) M.passar(4) local q = g .. " com " .. l[1]
        eq(moedas(M, "Blue") - c, l[2], q .. " moedas") eq(mao(M, "Blue") - m, l[3], q .. " loots") eq(tesouros(M, "Blue") - t, l[4], q .. " tesouros") eq(vida(M, "Blue") - 9, l[5], q .. " vida") eq(noDescarte(M, g), true, q .. " descarte")
    end end
end)
T("Quarto Secreto!: 2-3 descarta 2", function(M, FS4) poeMao(M, "Blue", 3) local n = mao(M, "Blue") evento(M, "28219e") dadoDoAtivo(M, 3) for _ = 1, 2 do if escolha(M) then FS4.CardEngine.pickChoice("Blue", 1) end M.passar(1.5) end eq(mao(M, "Blue"), n - 2, "loots") end)
T("Bau Espinhoso: se o dano mata, o dado ja foi rolado e o tesouro ainda vem", function(M) daVida(M, "Blue", 1) local t = tesouros(M, "Blue") evento(M, "a48cce") dadoDoAtivo(M, 5) M.passar(3) eq(vida(M, "Blue"), 0, "morreu") eq(tesouros(M, "Blue"), t + 1, "tesouro") end)
T("Bau Sagrado: 1-2 previne 2 e da um ataque; 3-5 da 7c; 6 vira uma alma de verdade", function(M)
    todosCom(M, 9) evento(M, "3217a3") local a = D(M).attacksRemaining dadoDoAtivo(M, 2) eq(D(M).attacksRemaining, a + 1, "ataque") eq(preso(M), false, "pode") efeito(M, "Blue", { kind = "damageSelf", amount = 3 }) eq(vida(M, "Blue"), 8, "preveniu 2 de 3")
    M.passar(3) local c = moedas(M, "Blue") evento(M, "3217a3") dadoDoAtivo(M, 4) eq(moedas(M, "Blue"), c + 7, "7c") M.passar(3) local s = almas(M, "Blue") evento(M, "3217a3") M.passar(2) dadoDoAtivo(M, 6) M.passar(4) eq(almas(M, "Blue"), s + 1, "alma") eq(noDescarte(M, "3217a3"), false, "saiu do descarte") eq(info(M, 1).ocupado, true, "espaco reposto")
end)
T("Bombas Troll: 2 em quem esta na vez; Bomba Mega Troll!: 2 em todos", function(M) for _, g in ipairs({ "986c5d", "57a712", "afe57a" }) do todosCom(M, 5) evento(M, g) vidas(M, 3, 5, 5, g) M.passar(3) end todosCom(M, 5) evento(M, "e89a29") vidas(M, 3, 3, 3) saiu(M, "e89a29") end, TRES)
T("Bomba Troll de Ouro!: 2 em um jogador a escolha, sem recusar, e volta como a 4a do baralho", function(M, FS4)
    todosCom(M, 5) evento(M, "ecc36e") M.passar(4) FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) aponta(M, "Red") vidas(M, 5, 3, 5) eq(noDescarte(M, "ecc36e"), false, "descarte") eq(noBaralho(M, "ecc36e"), 3, "4a, e a de cima repos o espaco") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
end, TRES)
T("Sombra da Mamae!: mata quem tem mais itens, empatados tambem, sem contar Maldicao, e volta como a 6a", function(M, FS4)
    todosCom(M, 5) for i, x in ipairs({ { "Red", "a1d84e" }, { "Green", "de35a9" } }) do item(M, x[1], x[2], 5) end local q = M.G.PONTOS.Blue for i, g in ipairs({ "811653", "1eb7e5" }) do M.trazer(g, { q[8 + i][1], 1.9, q[8 + i][3] }, FS4.Config.COLOR_INFO.Blue.rotY) end M.passar(1)
    evento(M, "80e52a") M.passar(1) vidas(M, 5, 0, 0) M.passar(5) eq(noBaralho(M, "80e52a"), 5, "6a, e a de cima repos o espaco") eq(info(M, 1).ocupado, true, "espaco reposto")
end, TRES)
T("Sombra da Mamae!: morte nao e dano, o Calo nao evita", function(M, FS4) local calo for g, c in pairs(FS4.CardsDB) do for _, e in ipairs(c.efeitos or {}) do if e.kind == "preventNonCombatDamage" then calo = g end end end eq(calo ~= nil, true, "carta") item(M, "Red", calo, 5) evento(M, "80e52a") M.passar(1) eq(vida(M, "Red"), 0, "Red") end)
T("Barril TNT: escolhe antes de rolar; 1-4 fere os dois em 2, 5-6 so o alvo em 4", function(M, FS4)
    todosCom(M, 5) evento(M, "5f1a44") eq(pilha(M), 0, "sem dado ainda") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) aponta(M, "Red") dadoDoAtivo(M, 4) vidas(M, 3, 3) M.passar(3) evento(M, "5f1a44") aponta(M, "Red") dadoDoAtivo(M, 5) vidas(M, 3, 0)
    M.passar(3) por(M, 2, HUSH) evento(M, "5f1a44") M.passar(3) miraMonstro(M, 2) salva(M) dadoDoAtivo(M, 6) eq(hp(M, 2), 4, "Hush 6") daVida(M, "Blue", 5) evento(M, "5f1a44") miraMonstro(M, 2) dadoDoAtivo(M, 1) eq(hp(M, 2), 2, "Hush 1") eq(vida(M, "Blue"), 3, "Blue 1")
end)
T("Barril TNT: em si mesmo, 2 uma vez so ou 4", function(M) todosCom(M, 9) evento(M, "5f1a44") aponta(M, "Blue") dadoDoAtivo(M, 2) vidas(M, 7, 9) M.passar(3) evento(M, "5f1a44") aponta(M, "Blue") dadoDoAtivo(M, 6) vidas(M, 3, 9) end)
T("A Emboscada: dois ataques obrigatorios, so no baralho", function(M)
    evento(M, "1f2d03") eq(D(M).attacksRemaining, 3, "ataques") eq(preso(M), true, "deve") M.passar(3) D(M).attacksRemaining = 2 luta(M, 2) eq(lutando(M), false, "monstro em jogo nao serve")
    for i = 1, 2 do noTopo(M, "986c5d") todosCom(M, 9) atacaTopo(M, 2) M.passar(2) eq(preso(M), i == 1, "depois do " .. i) end eq(D(M).attacksRemaining, 0, "gastou")
end)
T("Eu Sou Um Erro!: 1-2 ataque obrigatorio no baralho, 3-4 tres loots, 5-6 um tesouro", function(M)
    evento(M, "64e792") dadoDoAtivo(M, 1) eq(D(M).mustAttackDeck, 1, "baralho") eq(preso(M), true, "deve") M.passar(3) local n = mao(M, "Blue") evento(M, "64e792") dadoDoAtivo(M, 4) M.passar(2) eq(mao(M, "Blue"), n + 3, "loots") n = tesouros(M, "Blue") evento(M, "64e792") dadoDoAtivo(M, 5) M.passar(2) eq(tesouros(M, "Blue"), n + 1, "tesouro")
end)
T("Alcapao!: 1-3 olha 3 monstros e pode atacar de novo; 4-6 sofre 1", function(M, FS4)
    todosCom(M, 5) evento(M, "c6f940") M.passar(3) dadoDoAtivo(M, 3) eq(#D(M).looks.Blue.cards, 3, "cartas") eq(D(M).attacksRemaining, 2, "ataque") FS4.DeckLook.confirm("Blue") M.passar(3) eq(preso(M), false, "pode") evento(M, "c6f940") dadoDoAtivo(M, 4) eq(vida(M, "Blue"), 4, "dano")
end)
T("Andar XL! +1 espaco de monstro e Atualizacao da Loja! +2 da Loja; os dois dao um ataque", function(M, FS4)
    local s, l = slots(M), tonumber(D(M).shopSlotsCount) or FS4.Config.DEFAULT_SHOP_SLOTS evento(M, "0f2873") eq(slots(M), s + 1, "monstros") eq(D(M).attacksRemaining, 2, "ataque") M.passar(4) evento(M, "ae8e24") M.passar(3) eq(D(M).shopSlotsCount, l + 2, "loja") for i = 1, l + 2 do eq(FS4.Shop.getCardInSlot(i) ~= nil, true, "Loja " .. i) end eq(D(M).attacksRemaining, 3, "outro ataque") eq(preso(M), false, "pode")
end)
T("Armadilha!: encerra o turno mesmo devendo um ataque, e cancela a Pilha", function(M, FS4) FS4.Stack.push({ type = "TRIGGER", ownerColor = "Red", title = "x" }) D(M).mandatoryAttacksRemaining = 1 evento(M, "4d32c2") eq(pilha(M), 0, "Pilha") eq(passou(M), true, "vez") saiu(M, "4d32c2") end)
T("Eu Vejo Tudo!: olha 6 de loot e so depois ganha 1", function(M, FS4) local n = mao(M, "Blue") evento(M, "8af2a0") M.passar(2) eq(#D(M).looks.Blue.cards, 6, "cartas") eq(mao(M, "Blue"), n, "espera") FS4.DeckLook.confirm("Blue") M.passar(6) eq(mao(M, "Blue"), n + 1, "loot") end)
T("Ganancia (evento): o mais rico perde tudo; empate, o da vez escolhe, sem recusar", function(M, FS4)
    for c, n in pairs({ Blue = 5, Red = 9, Green = 9 }) do FS4.TableAPI.changeCoins(c, n - moedas(M, c)) end evento(M, "bde067") FS4.CardEngine.closeChoice("Blue") M.passar(0.5) eq(#escolha(M).choices, 2, "so os empatados") opta(M, FS4.Config.getPlayerLabel("Green")) eq(moedas(M, "Green"), 0, "Green") eq(moedas(M, "Red"), 9, "Red") M.passar(3) evento(M, "bde067") eq(moedas(M, "Red"), 0, "sozinho, direto") eq(moedas(M, "Blue"), 5, "Blue")
end, TRES)
T("Luxuria de Sangue! (evento): ataque adicional contra outro jogador, com 4+", function(M) evento(M, "a0f6af") M.passar(1) aponta(M, "Green") eq(D(M).attacksRemaining, 2, "ataque") eq(preso(M), true, "deve") saiu(M, "a0f6af") end, TRES)
T("Penteadeira: rerola quantos itens seus quiser, todos juntos; os dos outros e os eternos nao entram", function(M, FS4)
    item(M, "Blue", "a1d84e", 5) item(M, "Blue", "de35a9", 6) item(M, "Blue", "5a83e1", 7) item(M, "Red", "79568f", 5) local n = tesouros(M, "Blue") evento(M, "8853c0") eq(#escolha(M).choices, 4, "tres itens e Pronto")
    opta(M, "Rerolar: " .. FS4.CardsDB["a1d84e"].nome) eq(FS4.CardButtons.findCardOwner(M.obj("a1d84e")), "Blue", "so marcou") opta(M, "Rerolar: " .. FS4.CardsDB["5a83e1"].nome) opta(M, "Pronto") M.passar(5) eq(tesouros(M, "Blue"), n, "trocou 2 por 2") eq(M.obj("de35a9") ~= nil and FS4.CardButtons.findCardOwner(M.obj("de35a9")), "Blue", "o nao marcado fica") for _, g in ipairs({ "a1d84e", "5a83e1" }) do eq(M.obj(g) ~= nil and FS4.CardButtons.findCardOwner(M.obj(g)) or nil, nil, g .. " saiu") end
end)
T("Penteadeira: pode nao rerolar nenhum, e sem itens nao trava", function(M, FS4) evento(M, "8853c0") eq(escolha(M), nil, "sem itens") item(M, "Blue", "a1d84e", 5) M.passar(3) evento(M, "8853c0") FS4.CardEngine.closeChoice("Blue") M.passar(3) eq(FS4.CardButtons.findCardOwner(M.obj("a1d84e")), "Blue", "ficou") end)
T("Tesouro em Dobro: escolhe outro jogador, sem recusar, e os dois ganham 1", function(M, FS4) local b, r, g = tesouros(M, "Blue"), tesouros(M, "Red"), tesouros(M, "Green") evento(M, "b985c0") FS4.CardEngine.closeTargetPicker("Blue") M.passar(0.5) eq(#mira(M).players, 2, "outros") aponta(M, "Green") M.passar(4) eq(tesouros(M, "Blue"), b + 1, "Blue") eq(tesouros(M, "Green"), g + 1, "Green") eq(tesouros(M, "Red"), r, "Red") end, TRES)
T("Transbordar!: cada um rola o seu dado; 1-2 pula o proximo turno, e os dados contam para outras cartas", function(M)
    por(M, 2, "4c505d") local r = moedas(M, "Green") M.dado = { 3, 2, 4 } evento(M, "22b47f") M.dado = nil eq(D(M).skipNextTurn.Blue, nil, "Blue") eq(D(M).skipNextTurn.Red, true, "Red") eq(D(M).skipNextTurn.Green, nil, "Green") eq(moedas(M, "Green"), r + 2, "Cabeca Sagrada do Keeper viu o 4") vira(M) eq(D(M).activeColor, "Green", "Red pulou")
end, TRES)
T("Traumatismo Craniano: quem esta na vez descarta 2", function(M, FS4) poeMao(M, "Blue", 3) local n = mao(M, "Blue") evento(M, "2c8ef1") for _ = 1, 2 do if escolha(M) then FS4.CardEngine.pickChoice("Blue", 1) end M.passar(1.5) end eq(mao(M, "Blue"), n - 2, "loots") end)
T("Vamos Ir Mais Fundo!: quantos monstros do descarte quiser vao para o topo, o ultimo por cima, e mais um ataque", function(M, FS4)
    for _, g in ipairs({ HUSH, "f53ca6", "7a9393", "986c5d" }) do M.trazer(g, { 60, 2, 60 }) M.passar(0.5) FS4.TableAPI.discardCard(M.obj(g), "MONSTER", false) M.passar(1.5) end evento(M, "062603") eq(D(M).attacksRemaining, 2, "ataque") for _, o in ipairs(escolha(M).choices) do eq(o.label:find("Bombas Troll"), nil, "evento nao entra") end
    M.passar(4) opta(M, FS4.CardsDB[HUSH].nome) M.passar(1.5) opta(M, "Pernil") M.passar(1.5) opta(M, "Pronto") M.passar(2) eq(noBaralho(M, "7a9393"), 1, "ultimo") eq(noBaralho(M, HUSH), 2, "primeiro") eq(noDescarte(M, "f53ca6"), true, "o nao escolhido fica") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
end)
T("Vamos Ir Mais Fundo!: descarte sem monstro da so o ataque", function(M) evento(M, "062603") eq(escolha(M), nil, "sem janela") eq(D(M).attacksRemaining, 2, "ataque") end)
T("Bau Amaldicoado, Demonio da Troca, Traicao! e Rushar o Chefe! tambem sao de quem esta na vez", function(M, FS4)
    todosCom(M, 5) evento(M, "afd3ae") dadoDoAtivo(M, 5) vidas(M, 3, 5) M.passar(3) local n = mao(M, "Blue") evento(M, "f7773b") opta(M, "2 Loot") M.passar(2) vidas(M, 2, 5) eq(mao(M, "Blue"), n + 2, "loots") FS4.TableAPI.changeCoins("Red", 9) local r = moedas(M, "Red") evento(M, "6d97a6") dadoDoAtivo(M, 2) eq(moedas(M, "Red"), r - 5, "Traicao") M.passar(3)
    noTopo(M, "c8a342") noTopo(M, "b080e7") M.trazer("27049c", { 60, 2, 60 }) evento(M, "27049c") M.passar(4) for _ = 1, 2 do opta(M, "Slot 1") M.passar(3) end eq(D(M).attacksRemaining, 2, "ataque") eq(preso(M), true, "deve atacar um dos chefes")
end)
T("Evento resolvido com o jogador da vez morto: ninguem trava", function(M, FS4) daVida(M, "Blue", 0) daVida(M, "Red", 0) for i = 1, 5 do if info(M, i).ocupado then por(M, i, "986c5d") end end evento(M, "5f1a44", 1) eq(mira(M), nil, "sem alvo") evento(M, "ecc36e", 1) eq(mira(M), nil, "sem alvo vivo") end)

resumo()
