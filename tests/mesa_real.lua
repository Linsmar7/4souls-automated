-- ============================================================================
-- mesa_real.lua — mesa simulada que carrega o SAVE COMPILADO de verdade
--
-- Diferenca para mock_tts.lua: aqui rodam o Global inteiro (script base + modulos) e os scripts
-- REAIS dos contadores (Vida, Moedas, Ataque, Vida do Monstro), com as cartas, baralhos e
-- posicoes do save. Continua sem fisica, tela nem clique: isso so o TTS mostra.
--
-- Entrada: global DADOS (tabela do save, gerada por run_real.py). Saida: global MESA.
-- Serve para LuaJIT e para o MoonSharp do jogo, por isso nada aqui depende de um dos dois.
-- ============================================================================

MESA = {}

local QUADRO = 1 / 60
local TEMPO_SUAVE = 0.30  -- quanto demora um setPositionSmooth (no jogo, uma viagem longa passa de 1 s: opcoes.suave)
local RAIO_MONTE = 0.7    -- cartas mais proximas que isso, com a mesma face, viram um monte

local carregar = setfenv and function(fonte, nome, env)
    fonte = fonte:gsub("!=", "~=") -- o MoonSharp do TTS aceita !=, o LuaJIT nao
    return setfenv(assert(loadstring(fonte, nome)), env)
end or function(fonte, nome, env)
    return assert(load(fonte, nome, "t", env))
end

-- ----------------------------------------------------------------------------
-- Sorteio proprio: a mesma semente da a mesma partida no LuaJIT e no MoonSharp
-- ----------------------------------------------------------------------------
local estado = 1
local function sorteio()
    estado = (estado * 16807) % 2147483647
    return estado / 2147483647
end
local function aleatorio(a, b)
    if not a then return sorteio() end
    if not b then a, b = 1, a end
    return a + math.floor(sorteio() * (b - a + 1))
end

-- pairs em ordem fixa: a ordem natural muda de uma execucao para outra e a falha nao se repetiria
local function paresEmOrdem(t)
    local nums, textos, outros = {}, {}, {}
    for k in pairs(t) do
        local tk = type(k)
        if tk == "number" then nums[#nums + 1] = k elseif tk == "string" then textos[#textos + 1] = k else outros[#outros + 1] = k end
    end
    table.sort(nums)
    table.sort(textos)
    for _, k in ipairs(textos) do nums[#nums + 1] = k end
    for _, k in ipairs(outros) do nums[#nums + 1] = k end
    local i = 0
    return function()
        while true do
            i = i + 1
            local k = nums[i]
            if k == nil then return nil end
            if t[k] ~= nil then return k, t[k] end
        end
    end
end

-- ----------------------------------------------------------------------------
-- JSON (so o que os scripts usam)
-- ----------------------------------------------------------------------------
local JSON = {}
local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
function JSON.encode(v)
    local t = type(v)
    if t == "nil" then return "null" end
    if t == "boolean" or t == "number" then return tostring(v) end
    if t == "string" then return '"' .. v:gsub('["\\\n\r\t]', ESC) .. '"' end
    if t ~= "table" then error("JSON.encode: tipo invalido " .. t) end -- igual ao TTS: funcao derruba o save
    local out = {}
    if #v > 0 then
        for _, x in ipairs(v) do out[#out + 1] = JSON.encode(x) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    for k, x in paresEmOrdem(v) do out[#out + 1] = JSON.encode(tostring(k)) .. ":" .. JSON.encode(x) end
    return "{" .. table.concat(out, ",") .. "}"
end
local UNESC = { n = "\n", r = "\r", t = "\t", b = "\b", f = "\f", ["/"] = "/", ["\\"] = "\\", ['"'] = '"' }
function JSON.decode(s)
    local pos = 1
    local valor
    local function espaco() pos = s:find("%S", pos) or #s + 1 end
    local function texto()
        local out = {}
        pos = pos + 1
        while true do
            local i = s:find('["\\]', pos)
            if not i then error("JSON: texto sem fim") end
            out[#out + 1] = s:sub(pos, i - 1)
            if s:sub(i, i) == '"' then pos = i + 1 return table.concat(out) end
            local c = s:sub(i + 1, i + 1)
            if c == "u" then out[#out + 1] = "?" pos = i + 6 else out[#out + 1] = UNESC[c] or c pos = i + 2 end
        end
    end
    function valor()
        espaco()
        local c = s:sub(pos, pos)
        if c == '"' then return texto() end
        if c == "{" or c == "[" then
            local fim, out, n = (c == "{") and "}" or "]", {}, 0
            pos = pos + 1
            espaco()
            if s:sub(pos, pos) == fim then pos = pos + 1 return out end
            while true do
                espaco()
                local k
                if c == "{" then k = texto() espaco() pos = pos + 1 else n = n + 1 k = n end
                out[k] = valor()
                espaco()
                local sep = s:sub(pos, pos)
                pos = pos + 1
                if sep == fim then return out end
                if sep ~= "," then error("JSON: esperado , em " .. pos) end
            end
        end
        local palavra = s:match("^[%w%.%+%-]+", pos)
        if not palavra then error("JSON: valor invalido em " .. pos) end
        pos = pos + #palavra
        if palavra == "true" then return true elseif palavra == "false" then return false elseif palavra == "null" then return nil end
        return tonumber(palavra) or error("JSON: " .. palavra)
    end
    return valor()
end
MESA.JSON = JSON

-- ----------------------------------------------------------------------------
-- Uma mesa nova
-- ----------------------------------------------------------------------------
function MESA.nova(opcoes)
    opcoes = opcoes or {}
    estado = (opcoes.semente or 1) * 7919 + 13
    local M = { erros = {}, avisos = {}, ui = {}, conversa = {}, agora = 0 }
    local objetos, maos, G = {}, {}, nil
    local cores = opcoes.jogadores or { "Blue", "Red" }
    local ordem, timers = 0, {}

    local function erro(onde, e) M.erros[#M.erros + 1] = string.format("[t=%.1f] %s: %s", M.agora, onde, tostring(e)) end

    -- Tempo ------------------------------------------------------------------
    local Wait = {}
    function Wait.time(f, t, n)
        if type(f) ~= "function" then error("Wait.time sem funcao") end
        ordem = ordem + 1
        local w = { em = M.agora + (tonumber(t) or 0), ord = ordem, f = f, cada = tonumber(t) or 0, vezes = n or 1 }
        timers[#timers + 1] = w
        return ordem
    end
    function Wait.frames(f, n) return Wait.time(f, (n or 1) * QUADRO) end
    function Wait.stop(id) for i, w in ipairs(timers) do if w.id == id or w.ord == id then table.remove(timers, i) return true end end return false end
    function Wait.stopAll() timers = {} end

    function M.passar(seg)
        local limite = M.agora + seg
        while true do
            local b
            for i, w in ipairs(timers) do
                if w.em <= limite and (not b or w.em < timers[b].em or (w.em == timers[b].em and w.ord < timers[b].ord)) then b = i end
            end
            if not b then break end
            local w = table.remove(timers, b)
            M.agora = math.max(M.agora, w.em)
            G.Time.time = M.agora
            local ok, e = pcall(w.f)
            if not ok then erro("timer", e) end
            if w.vezes ~= 1 then
                w.id = w.id or w.ord
                w.vezes = w.vezes - 1
                ordem = ordem + 1
                w.ord = ordem
                w.em = M.agora + math.max(w.cada, QUADRO)
                timers[#timers + 1] = w
            end
        end
        M.agora = limite
        G.Time.time = M.agora
    end

    -- Objetos ----------------------------------------------------------------
    local function vetor(p, padrao)
        p = p or padrao or {}
        local x, y, z = p.x or p[1] or 0, p.y or p[2] or 0, p.z or p[3] or 0
        return { x = x, y = y, z = z, [1] = x, [2] = y, [3] = z }
    end
    local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
    local function deCostas(o) local z = math.abs((o._d.rot.z + 180) % 360 - 180) local x = math.abs((o._d.rot.x + 180) % 360 - 180) return (z > 90) ~= (x > 90) end
    local function ehCarta(o) return o._d.tag == "Card" or o._d.tag == "Deck" end
    local function evento(nome, ...)
        if type(G[nome]) ~= "function" then return end
        local ok, r = pcall(G[nome], ...)
        if not ok then erro(nome, r) return nil end
        return r
    end
    local nguid = 0
    local function novoGuid() nguid = nguid + 1 return string.format("z%05d", nguid) end
    local ehTag = { Card = "Card", CardCustom = "Card", Deck = "Deck", DeckCustom = "Deck", Bag = "Bag", Custom_Model_Bag = "Bag",
        Infinite_Bag = "Infinite", Custom_Model_Infinite_Bag = "Infinite" }

    local criar, pousar, mover
    local function remover(o)
        if o._d.morto then return end
        o._d.morto = true
        for i, x in ipairs(objetos) do if x == o then table.remove(objetos, i) break end end
        for _, m in pairs(maos) do for i, x in ipairs(m) do if x == o then table.remove(m, i) break end end end
    end
    local function dadosDe(o)
        local d = o._d
        local c = {}
        for k, v in pairs(d.dados) do c[k] = v end
        c.GUID, c.Nickname, c.LuaScriptState = d.guid, d.nome, o.script_state
        c.Transform = { posX = d.pos.x, posY = d.pos.y, posZ = d.pos.z, rotX = d.rot.x, rotY = d.rot.y, rotZ = d.rot.z }
        if d.dentro then c.ContainedObjects = d.dentro end
        return c
    end
    local saindo = {} -- carta que acabou de sair da mao: { cor, ate }
    local function sairDaMao(o)
        if not o._d.mao then return end
        for i, x in ipairs(maos[o._d.mao]) do if x == o then table.remove(maos[o._d.mao], i) break end end
        o._d.mao = nil
    end
    local function entrarNaMao(o, cor)
        sairDaMao(o)
        o._d.mao, o._d.vez = cor, (o._d.vez or 0) + 1
        table.insert(maos[cor], o)
        o._d.pos = vetor(M.posMao[cor])
        o._d.rot = vetor({ 0, 180, 0 })
    end
    local function zonaDaMao(p)
        for cor, m in paresEmOrdem(M.posMao) do
            if math.abs(p.x - m.x) <= m.lx and math.abs(p.z - m.z) <= m.lz then return cor end
        end
    end

    -- Monte de cartas: no TTS, "dentro[1]" e o topo de um monte virado para baixo e o fundo de um virado para cima
    local function porNoMonte(monte, carta, emCima)
        local itens = carta._d.tag == "Deck" and carta._d.dentro or { dadosDe(carta) }
        local noComeco = emCima == deCostas(monte)
        if noComeco then for i = #itens, 1, -1 do table.insert(monte._d.dentro, 1, itens[i]) end
        else for _, x in ipairs(itens) do table.insert(monte._d.dentro, x) end end
        remover(carta)
    end
    local function podeEntrar(recipiente, carta) return evento("tryObjectEnterContainer", recipiente, carta) ~= false end

    -- Depois de solta, a carta cai: fica por cima do que houver ou se junta ao monte
    function pousar(o)
        o._d.vez = (o._d.vez or 0) + 1
        local vez = o._d.vez
        Wait.time(function()
            local d = o._d
            if d.morto or d.vez ~= vez or d.travado or d.mao or not ehCarta(o) or d.pos.y < -1 then return end
            local cor = d.tag == "Card" and zonaDaMao(d.pos)
            if cor then return entrarNaMao(o, cor) end
            local alvo, alto = nil, 1.45
            for _, x in ipairs(objetos) do
                if x ~= o and ehCarta(x) and not x._d.mao and not x._d.travado and x._d.pos.y > -1 and dist(x._d.pos, d.pos) <= 1.2 then
                    if x._d.pos.y >= alto and x._d.pos.y <= d.pos.y + 0.5 then alvo, alto = x, x._d.pos.y end
                end
            end
            if alvo and dist(alvo._d.pos, d.pos) <= RAIO_MONTE and deCostas(alvo) == deCostas(o) and podeEntrar(alvo, o) and podeEntrar(o, alvo) then
                if alvo._d.tag == "Deck" then
                    evento("onObjectEnterContainer", alvo, o)
                    porNoMonte(alvo, o, true)
                else
                    local monte = criar({ Name = "Deck", Nickname = "", GUID = novoGuid(), ContainedObjects = { dadosDe(alvo) } }, alvo._d.pos, alvo._d.rot)
                    remover(alvo)
                    porNoMonte(monte, o, true)
                end
            else
                d.pos = vetor({ d.pos.x, alvo and alto + 0.05 or 1.5, d.pos.z })
            end
        end, 0.12)
    end
    function mover(o, p, suave)
        local d = o._d
        if d.morto then return end
        -- O TTS ainda lista a carta na mao no instante em que ela sai: some no quadro seguinte
        if d.mao then saindo[o] = { cor = d.mao, ate = M.agora } end
        sairDaMao(o)
        d.pos = o.getPosition() -- um movimento novo parte de onde a carta esta, no meio do anterior
        d.vez = (d.vez or 0) + 1
        local vez = d.vez
        if not suave then d.pos = vetor(p) if not d.travado then pousar(o) end return end
        d.viagem, d.trajeto = vez, { de = d.pos, para = vetor(p), t0 = M.agora }
        Wait.time(function()
            if d.morto or d.vez ~= vez then return end
            d.viagem = nil
            d.pos = vetor(p)
            if not d.travado then pousar(o) end
        end, opcoes.suave or TEMPO_SUAVE)
    end
    -- Monte com uma carta so deixa de existir e vira a carta
    local function conferirMonte(o)
        local d = o._d
        if d.tag ~= "Deck" or #d.dentro > 1 then return end
        remover(o)
        if d.dentro[1] then criar(d.dentro[1], d.pos, d.rot) end
    end
    local function lista(o)
        local out = {}
        for i, c in ipairs(o._d.dentro or {}) do
            out[i] = { guid = c.GUID, name = c.Nickname or "", nickname = c.Nickname or "", description = c.Description or "", index = i - 1, tags = c.Tags or {} }
        end
        return out
    end

    local METODO = {}
    function METODO.isDestroyed(o) return o._d.morto == true end
    function METODO.getGUID(o) return o._d.guid end
    function METODO.getName(o) return o._d.nome end
    function METODO.setName(o, n) o._d.nome = n return true end
    function METODO.getDescription(o) return o._d.dados.Description or "" end
    function METODO.setDescription(o, n) o._d.dados.Description = n end
    function METODO.getGMNotes(o) return o._d.dados.GMNotes or "" end
    function METODO.setGMNotes(o, n) o._d.dados.GMNotes = n end
    -- No meio de um movimento suave a carta esta no meio do caminho, nao parada na origem
    function METODO.getPosition(o)
        local d, t = o._d, o._d.trajeto
        if not t or d.viagem ~= d.vez or not d.viagem then return vetor(d.pos) end
        local f = math.min(1, (M.agora - t.t0) / (opcoes.suave or TEMPO_SUAVE))
        return vetor({ t.de.x + (t.para.x - t.de.x) * f, t.de.y + (t.para.y - t.de.y) * f, t.de.z + (t.para.z - t.de.z) * f })
    end
    function METODO.getRotation(o) return vetor(o._d.rot) end
    function METODO.getScale(o) return vetor({ 1, 1, 1 }) end
    function METODO.setScale() return true end
    function METODO.setPosition(o, p) mover(o, p) return true end
    function METODO.setPositionSmooth(o, p) mover(o, p, true) return true end
    function METODO.setRotation(o, r) o._d.rot = vetor(r) return true end
    METODO.setRotationSmooth = METODO.setRotation
    function METODO.flip(o) o._d.rot = vetor({ o._d.rot.x, o._d.rot.y, (o._d.rot.z + 180) % 360 }) return true end
    function METODO.setVelocity() return true end
    METODO.setAngularVelocity, METODO.setColorTint, METODO.highlightOn, METODO.highlightOff = METODO.setVelocity, METODO.setVelocity, METODO.setVelocity, METODO.setVelocity
    function METODO.setLock(o, v) o._d.travado = v == true if not v and ehCarta(o) and (not o._d.viagem or o._d.viagem ~= o._d.vez) then pousar(o) end return true end -- destravar nao interrompe um movimento suave
    function METODO.getLock(o) return o._d.travado == true end
    function METODO.drop(o) o.held_by_color = nil end
    function METODO.isSmoothMoving() return false end
    function METODO.hasTag(o, t) for _, x in ipairs(o._d.dados.Tags or {}) do if x == t then return true end end return false end
    function METODO.addTag(o, t)
        if METODO.hasTag(o, t) then return end
        local n = { t } -- copia: a lista original e dos dados do save
        for _, x in ipairs(o._d.dados.Tags or {}) do n[#n + 1] = x end
        o._d.dados.Tags = n
    end
    function METODO.setHiddenFrom(o, t) o._d.escondida = t return true end
    function METODO.getQuantity(o) return o._d.dentro and #o._d.dentro or (o._d.tag == "Infinite" and -1 or 1) end
    function METODO.getObjects(o) return lista(o) end
    function METODO.getData(o) return dadosDe(o) end
    function METODO.getJSON(o) return JSON.encode(dadosDe(o)) end
    function METODO.getCustomObject() return {} end
    function METODO.getStates() return nil end
    -- Botoes e menus: guardados para o teste ler
    function METODO.clearButtons(o) o._d.botoes = {} return true end
    function METODO.createButton(o, b) local c = {} for k, v in pairs(b) do c[k] = v end table.insert(o._d.botoes, c) return true end
    function METODO.editButton(o, b) local c = o._d.botoes[(b.index or 0) + 1] if not c then return false end for k, v in pairs(b) do c[k] = v end return true end
    function METODO.getButtons(o) if #o._d.botoes == 0 then return nil end for i, b in ipairs(o._d.botoes) do b.index = i - 1 end return o._d.botoes end
    function METODO.clearInputs() return true end
    METODO.createInput, METODO.editInput = METODO.clearInputs, METODO.clearInputs
    function METODO.getInputs() return nil end
    function METODO.clearContextMenu(o) o._d.menu = {} return true end
    function METODO.addContextMenuItem(o, rotulo, f) table.insert(o._d.menu, { rotulo = rotulo, f = f }) return true end
    -- Scripts
    function METODO.getVar(o, k) return o._d.env and o._d.env[k] or nil end
    function METODO.setVar(o, k, v) if o._d.env then o._d.env[k] = v end return true end
    METODO.getTable, METODO.setTable = METODO.getVar, METODO.setVar
    function METODO.call(o, nome, p)
        local f = o._d.env and o._d.env[nome]
        if type(f) ~= "function" then error("call: funcao '" .. tostring(nome) .. "' nao existe em " .. o._d.nome .. " (" .. o._d.guid .. ")") end
        return f(p)
    end
    -- Recipientes
    function METODO.shuffle(o)
        local t = o._d.dentro or {}
        for i = #t, 2, -1 do local j = aleatorio(1, i) t[i], t[j] = t[j], t[i] end
        return true
    end
    METODO.randomize = METODO.shuffle
    function METODO.takeObject(o, p)
        p = p or {}
        local d = o._d
        if d.morto then error("takeObject em objeto destruido") end
        if not d.dentro or #d.dentro == 0 then error("takeObject: recipiente vazio " .. d.guid) end
        local i = (d.tag == "Bag" or deCostas(o)) and 1 or #d.dentro
        if p.top == false then i = i == 1 and #d.dentro or 1 end
        if p.index then i = p.index + 1 end
        if p.guid then
            i = nil
            for k, c in ipairs(d.dentro) do if c.GUID == p.guid then i = k break end end
            if not i then error("takeObject: " .. p.guid .. " nao esta em " .. d.guid) end
        end
        local dados = table.remove(d.dentro, i)
        local destino = p.position or { d.pos.x + 4, d.pos.y, d.pos.z }
        local c = criar(dados, p.smooth == false and destino or d.pos, p.rotation or d.rot)
        c._d.chegando = true
        conferirMonte(o)
        if p.smooth ~= false then mover(c, destino, true) else pousar(c) end
        evento("onObjectLeaveContainer", o, c)
        if p.callback_function then
            Wait.frames(function() p.callback_function(c) end, 3)
        end
        return c
    end
    function METODO.putObject(o, c)
        if c._d.morto then error("putObject: objeto destruido") end
        if not podeEntrar(o, c) then return nil end
        if o._d.tag == "Card" then
            local monte = criar({ Name = "Deck", GUID = novoGuid(), ContainedObjects = { dadosDe(o) } }, o._d.pos, o._d.rot)
            remover(o)
            porNoMonte(monte, c, c._d.pos.y >= monte._d.pos.y)
            return monte
        end
        evento("onObjectEnterContainer", o, c)
        if o._d.tag == "Bag" then table.insert(o._d.dentro, dadosDe(c)) remover(c) else porNoMonte(o, c, c._d.pos.y >= o._d.pos.y) end
        return o
    end
    function METODO.deal(o, n, cor)
        for _ = 1, n or 1 do
            local lst = cor and { cor } or cores
            for _, c in ipairs(lst) do
                if not maos[c] then error("deal: cor invalida " .. tostring(c)) end
                if o._d.tag == "Card" then entrarNaMao(o, c) return true end
                if #o._d.dentro == 0 or o._d.morto then return false end
                local carta = criar(table.remove(o._d.dentro, deCostas(o) and 1 or #o._d.dentro), M.posMao[c], { 0, 180, 0 })
                entrarNaMao(carta, c)
                conferirMonte(o)
            end
        end
        return true
    end
    function METODO.destruct(o) evento("onObjectDestroy", o) remover(o) return true end
    METODO.destroy = METODO.destruct

    local META = { __index = function(o, k)
        if k == "is_face_down" then return deCostas(o) end
        if k == "tag" or k == "type" then return rawget(o, "_d").tag end
        if k == "guid" then return rawget(o, "_d").guid end
        local m = METODO[k]
        if not m then return nil end
        local function f(...) return m(o, ...) end
        rawset(o, k, f)
        return f
    end }

    function criar(dados, pos, rot)
        local copia = {}
        for k, v in pairs(dados) do copia[k] = v end
        local tf = dados.Transform or {}
        local guid = dados.GUID
        if not guid or guid == "" then guid = novoGuid() end
        for _, x in ipairs(objetos) do if x._d.guid == guid then guid = novoGuid() break end end -- o TTS troca GUID repetido
        local o = { interactable = true, script_state = dados.LuaScriptState or "", resting = true }
        o._d = {
            guid = guid, tag = ehTag[dados.Name] or "Generic", nome = dados.Nickname or "", dados = copia,
            pos = vetor(pos or { tf.posX, tf.posY, tf.posZ }), rot = vetor(rot or { tf.rotX, tf.rotY, tf.rotZ }),
            travado = dados.Locked == true, botoes = {}, menu = {}
        }
        if dados.ContainedObjects then
            o._d.dentro = {}
            for i, c in ipairs(dados.ContainedObjects) do o._d.dentro[i] = c end
        elseif o._d.tag == "Bag" then o._d.dentro = {} end
        setmetatable(o, META)
        table.insert(objetos, o)
        return o
    end

    -- Globais do TTS ----------------------------------------------------------
    local function ambiente(eu)
        local env = { self = eu }
        env._G = env
        for _, k in ipairs({ "assert", "error", "ipairs", "next", "pcall", "rawequal", "rawget", "rawset", "select", "setmetatable",
            "getmetatable", "tonumber", "tostring", "type", "unpack", "xpcall", "coroutine", "string", "table" }) do env[k] = _G[k] end
        env.unpack = env.unpack or table.unpack
        env.pairs = paresEmOrdem
        env.math = {}
        for k, v in pairs(math) do env.math[k] = v end
        env.math.random = function(a, b)
            if a == 1 and b == 6 and type(M.dado) == "table" and M.dado[1] then return table.remove(M.dado, 1) end -- um valor por dado
            if type(M.dado) == "number" and a == 1 and b == 6 then return M.dado end
            return aleatorio(a, b)
        end
        env.math.randomseed = function() end
        env.os = { time = function() return 1800000000 + math.floor(M.agora) end, clock = function() return M.agora end, date = function() return "" end }
        env.JSON, env.Wait, env.Time = JSON, Wait, M.Time
        env.print = function(...) local t = { ... } for i = 1, #t do t[i] = tostring(t[i]) end M.conversa[#M.conversa + 1] = table.concat(t, " ") end
        env.log = env.print
        env.printToAll = function(m) M.conversa[#M.conversa + 1] = m end
        env.broadcastToAll = function(m) M.avisos[#M.avisos + 1] = m M.conversa[#M.conversa + 1] = m end
        env.printToColor = function(m) M.conversa[#M.conversa + 1] = m end
        env.broadcastToColor = function(m, c) M.avisos[#M.avisos + 1] = m M.conversa[#M.conversa + 1] = "(" .. tostring(c) .. ") " .. m end
        env.stringColorToRGB = function() return { r = 1, g = 1, b = 1 } end
        env.getObjects = function() local t = {} for i, o in ipairs(objetos) do t[i] = o end return t end
        env.getAllObjects = env.getObjects
        env.getObjectFromGUID = function(g) for _, o in ipairs(objetos) do if o._d.guid == g then return o end end return nil end
        env.destroyObject = function(o) return o.destruct() end
        env.spawnObjectData = function(p)
            local o = criar(p.data, p.position, p.rotation)
            if p.callback_function then Wait.frames(function() p.callback_function(o) end, 3) end
            return o
        end
        env.spawnObjectJSON = function(p) p.data = JSON.decode(p.json) return env.spawnObjectData(p) end
        env.Player, env.Turns, env.UI, env.Global = M.Player, M.Turns, M.UI, M.Global
        return env
    end

    M.Time = { time = 0, delta_time = QUADRO }
    M.UI = {
        loading = false,
        setAttribute = function(id, a, v) if type(v) ~= "string" and type(v) ~= "number" and type(v) ~= "boolean" then error("UI.setAttribute valor " .. type(v)) end M.ui[id .. "." .. a] = tostring(v) return true end,
        setValue = function(id, v) M.ui[id] = tostring(v) return true end,
        getAttribute = function(id, a) return M.ui[id .. "." .. a] end,
        getValue = function(id) return M.ui[id] end
    }
    M.posMao, M.Player = {}, {}
    local sentados = {}
    for _, c in ipairs(cores) do sentados[c] = true end
    for _, c in ipairs({ "Red", "Blue", "Green", "Yellow", "Teal", "Orange", "Black" }) do
        maos[c] = {}
        M.Player[c] = {
            color = c, seated = sentados[c] == true, host = c == cores[1], admin = c == cores[1], steam_name = "Bot " .. c, steam_id = c, promoted = false,
            getHandObjects = function() local t = {} for i, o in ipairs(maos[c]) do t[i] = o end
                for o, s in pairs(saindo) do
                    if s.ate < M.agora or o._d.morto or o._d.mao then saindo[o] = nil elseif s.cor == c then t[#t + 1] = o end
                end
                return t end,
            getHandTransform = function() local m = M.posMao[c] return { position = vetor(m), rotation = vetor({ 0, 0, 0 }), scale = vetor({ 1, 1, 1 }) } end,
            broadcast = function(m) M.avisos[#M.avisos + 1] = m end, print = function() end, lookAt = function() end, pingTable = function() end
        }
    end
    M.Player.getPlayers = function() local t = {} for i, c in ipairs(cores) do t[i] = M.Player[c] end return t end
    M.Player.getColors = function() return { "Red", "Blue", "Green", "Yellow", "Teal", "Orange", "Black", "Grey" } end
    local tcor, tativo = "", false
    M.Turns = setmetatable({ order = {}, type = 1, pass_turns = true,
        getNextTurnColor = function()
            local o = #M.Turns.order > 0 and M.Turns.order or cores
            for i, c in ipairs(o) do if c == tcor then return o[i % #o + 1] end end
            return o[1]
        end
    }, { __index = function(_, k) if k == "turn_color" then return tcor elseif k == "enable" then return tativo end end,
        __newindex = function(t, k, v)
            if k ~= "turn_color" and k ~= "enable" then rawset(t, k, v) return end
            local antes = tcor
            if k == "turn_color" then
                tcor = v
                if not tativo or antes == v then return end
            else
                local ligou = v and not tativo
                tativo = v
                if not ligou or tcor == "" then return end
                antes = ""
            end
            local agora = tcor
            Wait.frames(function() evento("onPlayerTurn", M.Player[agora], antes ~= "" and M.Player[antes] or nil) end, 1)
        end })

    M.Global = { getGUID = function() return "-1" end, getName = function() return "Global" end, isDestroyed = function() return false end,
        getVar = function(k) return G[k] end, setVar = function(k, v) G[k] = v end, getTable = function(k) return G[k] end, setTable = function(k, v) G[k] = v end,
        call = function(nome, p) if type(G[nome]) ~= "function" then error("Global.call: '" .. tostring(nome) .. "' nao existe") end return G[nome](p) end }

    -- Carrega o save -----------------------------------------------------------
    for _, d in ipairs(DADOS.ObjectStates) do
        if d.Name == "HandTrigger" then
            local t = d.Transform
            local deitada = math.abs(math.sin(math.rad(t.rotY))) > 0.5
            M.posMao[d.FogColor] = { x = t.posX, y = t.posY, z = t.posZ, lx = (deitada and t.scaleZ or t.scaleX) / 2, lz = (deitada and t.scaleX or t.scaleZ) / 2 }
        end
    end
    for _, d in ipairs(DADOS.ObjectStates) do if d.Name ~= "HandTrigger" then criar(d) end end
    G = ambiente(M.Global)
    M.G = G
    local fonte = DADOS.LuaScript
    if opcoes.trocar then fonte = opcoes.trocar(fonte) end -- teste de mutacao: quebra uma regra de proposito
    carregar(fonte, "=Global", G)()
    for _, o in ipairs(M.G.getObjects()) do
        local src = o._d.dados.LuaScript
        if src and src:find("%S") then
            if opcoes.trocarObjeto then src = opcoes.trocarObjeto(src, o._d.nome) end
            o._d.env = ambiente(o)
            local ok, e = pcall(function() carregar(src, "=" .. o._d.nome .. " " .. o._d.guid, o._d.env)() end)
            if not ok then erro("script de " .. o._d.nome, e) end
        end
    end
    -- Um erro protegido pelo mod nao trava a partida, mas e um bug: guarda para o teste
    local guardOriginal = G.FS4.Notifier.guard
    G.FS4.Notifier.guard = function(rotulo, f, ...)
        local r = { pcall(f, ...) }
        if r[1] then return true, r[2] end
        erro("carta/etapa '" .. tostring(rotulo) .. "'", r[2])
        return guardOriginal(rotulo, function() error(r[2], 0) end)
    end
    evento("onLoad", DADOS.LuaScriptState or "")
    for _, o in ipairs(M.G.getObjects()) do
        local env = o._d.env
        if env and type(env.onLoad) == "function" then
            local ok, e = pcall(env.onLoad, o.script_state)
            if not ok then erro("onLoad de " .. o._d.nome, e) end
        end
    end

    -- Ajuda para os testes -------------------------------------------------------
    M.objetos, M.maos, M.criar = objetos, maos, criar
    M.obj = G.getObjectFromGUID
    function M.sorteio(a, b) return aleatorio(a, b) end

    -- Tira a carta de onde estiver (baralho, bolsa ou mesa) e poe no lugar pedido
    function M.trazer(guid, pos, rotY)
        local o = M.obj(guid)
        if not o then
            for _, x in ipairs(G.getObjects()) do
                for _, c in ipairs(x._d.dentro or {}) do
                    if c.GUID == guid then o = x.takeObject({ guid = guid, position = pos, rotation = { 0, rotY or 180, 0 }, smooth = false }) break end
                end
                if o then break end
            end
        else o.setRotation({ 0, rotY or 180, 0 }) o.setPosition(pos) end
        if not o then error("carta " .. guid .. " nao esta no save") end
        return o
    end
    function M.darItem(cor, slot, guid)
        local p = G.PONTOS[cor][slot]
        local o = M.trazer(guid, { p[1], 1.9, p[3] }, G.FS4.Config.COLOR_INFO[cor].rotY)
        M.passar(0.2)
        -- Preparo de teste: sem jogada de loot, o acessorio entra como se ja estivesse em jogo (senao volta a mao)
        local pilha = G.FS4.Stack
        if pilha.canPlayLoot and not pilha.canPlayLoot(cor) then pilha.markTrinket(guid, o) end
        evento("onObjectDrop", cor, o) -- o jogador soltou a carta com a mao
        return o
    end
    function M.soltou(cor, o) evento("onObjectDrop", cor, o) end -- o jogador soltou a carta com a mao
    function M.porMonstro(slot, guid)
        local s = G.FS4.Config.MONSTER_SLOTS[slot].pos
        return M.trazer(guid, { s.x, 2.2, s.z }, 180)
    end
    function M.contador(cor, nome) return G.FS4.TableAPI.getPlayerCounter(cor, nome) end
    function M.mostra(cor, nome) return M.contador(cor, nome)._d.botoes[1].label end
    -- Jogador gira a carta com Q/E
    function M.girar(o, cor, graus)
        local antes = o._d.rot.y
        o._d.rot = vetor({ o._d.rot.x, (antes + (graus or 90)) % 360, o._d.rot.z })
        evento("onObjectRotate", o, o._d.rot.y, o._d.rot.z, cor, antes, o._d.rot.z)
    end
    -- Jogador clica com o direito e escolhe a opcao que contem o texto
    function M.clicarMenu(o, texto, cor)
        for _, m in ipairs(o._d.menu) do if m.rotulo:find(texto, 1, true) then m.f(cor, vetor(o._d.pos), o) return true end end
        return false
    end
    function M.clicarBotao(o, texto, cor, direito)
        for _, b in ipairs(o._d.botoes) do
            if tostring(b.label):find(texto, 1, true) then
                local env = b.function_owner == M.Global and G or (b.function_owner and b.function_owner._d.env) or o._d.env or G
                env[b.click_function](o, cor, direito == true)
                return true
            end
        end
        return false
    end
    -- Todas as cartas da mesa, em qualquer lugar: [guid] = quantas
    function M.censo()
        local t = {}
        local function conta(d) if ehTag[d.Name] == "Card" and d.GMNotes ~= "FS4_COPIA" then t[d.GUID] = (t[d.GUID] or 0) + 1 end end
        for _, o in ipairs(objetos) do
            if o._d.tag == "Card" and o._d.dados.GMNotes ~= "FS4_COPIA" then t[o._d.guid] = (t[o._d.guid] or 0) + 1 end
            if o._d.tag ~= "Infinite" then for _, c in ipairs(o._d.dentro or {}) do conta(c) end end
        end
        return t
    end
    -- Comeca direto no turno de alguem, sem sorteio de personagem
    function M.comecar(cor)
        local d = G.FS4.State.data
        -- Uma de cada vez: no Lua do jogo, a atribuicao multipla deixava enable = nil (turnos desligados)
        G.Turns.type = 2
        G.Turns.order = cores
        G.Turns.turn_color = cor or cores[1]
        G.Turns.enable = true
        M.passar(0.5)
        d.started, d.turnNumber, d.activeColor, d.activePlayers = true, 1, cor or cores[1], cores
        d.roomsEnabled, d.phase = false, "ACAO"
        M.passar(2)
        G.FS4.HUD.refreshAll()
    end
    M.passar(1)
    return M
end
