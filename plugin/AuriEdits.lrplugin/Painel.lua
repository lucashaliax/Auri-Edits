--[[
Painel.lua: a janela do Auri Edits. Fica aberta ao lado do Lightroom durante todo o trabalho.

Preparar  · mede as fotos, divide em cenas e escolhe quais editar
Editar    · abre a coleção das escolhidas e conta as marcadas de azul (foto-guia)
Propagar  · leva a edição das fotos-guia para as outras
Conferir  · abre a coleção das que merecem revisão
Preferências (ícone no alto) · brilho, quantas conferir, câmeras, histórico e cache

O desenho das peças fica em Janela.lua; os passos, em Passos.lua e Propagacao.lua.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrPrefs = import 'LrPrefs'
local LrDate = import 'LrDate'

local Comum = require 'Comum'
local Engine = require 'Engine'
local Cenas = require 'Cenas'
local Passos = require 'Passos'
local Propagacao = require 'Propagacao'
local Extras = require 'Extras'
local J = require 'Janela'
local plural = Comum.plural
local bind = LrView.bind

local prefs = LrPrefs.prefsForPlugin()
if prefs.voltar == nil then prefs.voltar = true end

local PASSOS = { 'Preparar', 'Editar', 'Propagar', 'Conferir' }
local TELAS = { 'preparar', 'editar', 'propagar', 'conferir' }

local NOTAS = {
  qtd = { 'Mais rápido. Junta momentos parecidos.', 'Recomendado.', 'Separa melhor as mudanças de luz.' },
  luz = { 'Todas com a exposição da foto-guia.', 'Corrige metade do Normal.', 'Clareia as escuras e escurece as claras.',
    'Deixa o brilho ainda mais parecido.' },
  rev = { 'Só as que têm mais chance de erro.', 'O equilíbrio recomendado.', 'Também as que têm uma pequena dúvida.' },
}

local function janela(context, catalog)
  local p = LrBinding.makePropertyTable(context)
  local aberta, controle = true, nil   -- controle: funções toFront e close da janela
  local ui                             -- andamento do trabalho atual (ver Comum.progresso)
  local meta, quadro, giro = 0, 0, 0   -- barra: até onde vai (nil = vaivém), onde está, quadro do vaivém
  local selecaoMudou, contarEm, modelos = false, 0, {}

  -- Vale também se a janela der erro ao abrir: o relógio para e o menu volta a seguir a seleção.
  context:addCleanupHandler(function() aberta = false; Comum.janela, Comum.pastas = nil, nil end)

  -- Estado -----------------------------------------------------------------------

  p.qtd = prefs.sensibilidadeCenas - 1
  p.luz, p.rev = prefs.brilho, prefs.revisar
  p.voltar, p.calibrar = prefs.voltar, prefs.calibrarCameras
  p.manter = true -- começa marcado a cada rodada, para não apagar correções sem querer
  p.quais, p.alvo = 1, 1
  p.barra = J.arquivo('barra00', true)
  p.adesivos = 0
  p.cenasIcone, p.cenasTitulo, p.cenasTexto = 'espera', 'Olhando as cenas…', ' '
  p.andaTitulo, p.andaTexto, p.andaFase, p.andaNum, p.andaResto = ' ', ' ', ' ', '', ' '

  -- As imagens de fundo seguem a tela e o passo.
  local function pintar()
    if not p.passo or not p.tela then return end
    local trabalho = p.passo == 1 and 1 or 3 -- só Preparar e Propagar têm andamento
    p.topo = J.arquivo((p.tela == 'pref' and 'topo-pref' or 'topo') .. (p.tela == 'andamento' and trabalho or p.passo))
    p.corpo = J.arquivo(p.tela == 'andamento' and 'andamento' .. trabalho or p.tela)
  end
  p:addObserver('tela', pintar)
  p:addObserver('passo', pintar)

  -- A escolha de quantas fotos editar mudou desde a última divisão deste projeto?
  local function mudouQtd()
    return prefs.qtdPasta == (Comum.pastas or {})[1] and prefs.qtdUsada ~= p.qtd
  end
  local function notas()
    p.notaQtd = not p.temCenas and NOTAS.qtd[p.qtd]
      or mudouQtd() and 'Ao preparar, dá para dividir as cenas de novo.'
      or 'As cenas seguem a sua coleção “' .. Comum.COLECAO_INICIOS .. '”.'
    p.notaLuz, p.notaRev = NOTAS.luz[p.luz], NOTAS.rev[p.rev]
  end
  local function guardar(chave, fn) p:addObserver(chave, function(_, _, v) fn(v); notas() end) end
  guardar('qtd', function(v) prefs.sensibilidadeCenas = v + 1 end)
  guardar('luz', function(v) prefs.brilho = v end)
  guardar('rev', function(v) prefs.revisar = v end)
  guardar('voltar', function(v) prefs.voltar = v end)
  guardar('calibrar', function(v) prefs.calibrarCameras = v end)

  local function contarSelecionadas()
    p.nSelecionadas = tostring(#Comum.fotosSelecionadas(catalog))
  end

  -- Relê o projeto: quantas fotos, quantas azuis, o que há em cada coleção.
  local function contar()
    local fotos, nomes = Comum.fotosDoProjeto(catalog)
    local raw = catalog:batchGetRawMetadata(fotos, { 'colorNameForLabel', 'pickStatus', 'isVirtualCopy', 'fileFormat' })
    local fmt = catalog:batchGetFormattedMetadata(fotos, { 'label', 'cameraModel' })
    local azul, visto, total, azuis = {}, {}, 0, 0
    modelos = {}
    for _, photo in ipairs(fotos) do
      local r, m = raw[photo] or {}, fmt[photo] or {}
      if r.fileFormat ~= 'VIDEO' and not r.isVirtualCopy and r.pickStatus ~= -1 then
        total = total + 1
        if Comum.ehAzul(r, m) then azuis = azuis + 1; azul[photo.localIdentifier] = true end
        if m.cameraModel and not visto[m.cameraModel] then visto[m.cameraModel] = true; modelos[#modelos + 1] = m.cameraModel end
      end
    end
    local editar = Cenas.naColecao(catalog, Comum.COLECAO_SUGERIDAS, fotos)
    local revisar = Cenas.naColecao(catalog, Comum.COLECAO_REVISAO, fotos)
    local cenas = Cenas.naColecao(catalog, Comum.COLECAO_INICIOS, fotos)
    local feitas = 0
    for _, photo in ipairs(editar) do if azul[photo.localIdentifier] then feitas = feitas + 1 end end

    p.projeto = #nomes > 0 and table.concat(nomes, ', ') or 'Projeto'
    p.fotos = plural(total, 'foto', 'fotos')
    p.nTodas = tostring(total)
    p.nAlvos = tostring(total - azuis)
    p.variasCameras = #modelos > 1
    p.temCenas, p.nCenas = #cenas > 0, tostring(#cenas)
    p.nEditar, p.nAzuis = #editar, azuis
    p.nRevisar = tostring(#revisar)
    if #editar > 0 then
      p.tituloEditar = 'Edite ' .. plural(#editar, 'foto', 'fotos') .. ' do seu jeito'
      p.contaNum, p.contaResto = tostring(feitas), string.format('de %d marcadas de azul', #editar)
      p.fracao = feitas / #editar
      p.notaAzuis = feitas == #editar and 'Tudo pronto para propagar.'
        or azuis > feitas and ('Mais ' .. plural(azuis - feitas, 'azul', 'azuis') .. ' fora da coleção.')
        or 'Atualiza sozinho enquanto você edita.'
    else
      p.tituloEditar = azuis > 0 and 'Nenhuma foto faltando' or 'Nenhuma foto escolhida'
      p.contaNum, p.contaResto = tostring(azuis), azuis == 1 and 'foto marcada de azul' or 'fotos marcadas de azul'
      p.fracao = azuis > 0 and 1 or 0
      p.notaAzuis = azuis > 0 and 'Tudo pronto para propagar.' or 'Use Preparar para escolher quais fotos editar.'
    end
    -- Os cromos do desenho são 12: os adesivos mostram a proporção (o primeiro já na primeira foto azul).
    p.adesivos = p.fracao > 0 and math.max(1, math.floor(p.fracao * J.CROMOS)) or 0
    if p.tela == 'editar' then meta = p.fracao * 50 end
    local deste = prefs.ultimaPasta == (Comum.pastas or {})[1]
    p.nEditadas = deste and tostring(prefs.ultimaQtd or 0) or '0'
    notas()
  end

  -- Caixa da aba Propagar: o que está faltando antes de propagar. Demora um pouco, então roda à parte.
  local rodada = 0
  local function caixa(icone, titulo, texto) p.cenasIcone, p.cenasTitulo, p.cenasTexto = icone, titulo, texto end
  local function verCenas()
    rodada = rodada + 1
    local minha = rodada
    if p.nAzuis == 0 then
      caixa('falta', 'Nenhuma foto-guia ainda', 'Edite uma foto de cada cena e marque de azul (tecla 9).')
      return
    end
    caixa('espera', 'Olhando as cenas…', ' ')
    LrTasks.startAsyncTask(function()
      local ok, erro = LrTasks.pcall(function()
        local dados, titulo, detalhe = Propagacao.ler(catalog, (Comum.fotosDoProjeto(catalog)), nil, true)
        local texto, res
        if dados then texto, res = Propagacao.cenas(dados) end
        if minha ~= rodada or not aberta then return end
        if not dados then caixa('falta', titulo, detalhe); return end
        if not texto then caixa('falta', 'Não consegui ler as cenas', tostring(res)); return end
        local herdadas = res.inheritedAnchors or {}
        local sem = res.scenesWithoutAnchor or 0
        if not dados.job.sceneStarts then
          caixa('cenas', 'Projeto sem cenas marcadas', 'Uma foto pode usar a guia de outra cena. Para separar, use Preparar.')
        elseif #herdadas > 0 then
          caixa('falta', plural(#herdadas, 'foto-guia com curva copiada', 'fotos-guia com curva copiada'),
            'Ajuste a curva antes: ' .. table.concat(herdadas, ', ', 1, math.min(2, #herdadas)) .. (#herdadas > 2 and '…' or '.'))
        elseif sem > 0 then
          caixa('cenas', plural(sem, 'cena sem foto-guia', 'cenas sem foto-guia'), 'Usam a de outra cena e ficam separadas para conferir.')
        else
          caixa('certo', 'Tudo certo', 'Todas as cenas têm foto-guia.')
        end
      end)
      if not ok and aberta and minha == rodada then caixa('falta', 'Não consegui ler as cenas', tostring(erro)) end
    end)
  end

  local function ir(i)
    if ui then return end -- trabalhando: a tela do andamento fica
    p.passo, p.tela = i, TELAS[i]
    contarEm = 0
    if i == 2 then quadro, meta = 0, (p.fracao or 0) * 50 end
    if i == 3 then verCenas() end
  end

  -- Descobre o projeto pela seleção e abre no passo em que ele está.
  local function carregar(pastas)
    Comum.pastas = pastas
    contar()
    contarSelecionadas()
    p.abriu = p.nAzuis > 0
    if prefs.ultimaPasta == pastas[1] then ir(4) elseif p.nEditar > 0 or p.nAzuis > 0 then ir(2) else ir(1) end
  end

  -- Trabalho -----------------------------------------------------------------------

  -- Roda fn(ui) mostrando o andamento na janela. fn devolve o passo seguinte, ou nil para ficar no atual.
  local function trabalhar(titulo, texto, fn)
    LrTasks.startAsyncTask(function()
      if ui then return end
      local voltarPara = p.passo
      Comum.exclusivo(function()
        ui = {}
        ui.passo = function(nome, feitas, total)
          if not aberta then return end
          p.andaNum, p.andaResto = feitas and tostring(feitas) or '', feitas and 'de ' .. total or ' '
          p.andaFase = feitas and ' ' or nome:sub(1, 1):upper() .. nome:sub(2) .. '…'
          meta = feitas and feitas / math.max(1, total) * 50 or nil
          if feitas == 1 then quadro = 0 end
        end
        p.andaTitulo, p.andaTexto, p.andaFase, p.andaNum, p.andaResto = titulo, texto, 'Começando…', '', ' '
        meta, quadro, p.tela = nil, 0, 'andamento'
        local ok, destino = LrTasks.pcall(fn, ui)
        ui = nil
        if aberta then
          contar()
          ir(ok and destino or voltarPara)
          if prefs.voltar and controle then controle.toFront() end
        end
        if not ok then error(destino, 0) end
      end)
    end)
  end

  local function escolhidas(chave)
    if p[chave] == 1 then return (Comum.fotosDoProjeto(catalog)) end
    local sel = Comum.fotosSelecionadas(catalog)
    if #sel == 0 then LrDialogs.message('Nenhuma foto selecionada', 'Selecione as fotos no Lightroom ou escolha “Projeto inteiro”.', 'info') end
    return sel
  end

  local function preparar()
    trabalhar('Olhando a luz das fotos', 'Não edite as fotos até terminar.', function(anda)
      local fotos = escolhidas 'quais'
      if #fotos == 0 then return end
      -- Com cenas marcadas, a quantidade só vale se elas forem divididas de novo.
      local marcas
      if p.quais == 1 and p.temCenas and mudouQtd() then
        local resp = LrDialogs.confirm('Dividir as cenas de novo?',
          'Você mudou quantas fotos quer editar. Para isso valer, as marcas da coleção “' .. Comum.COLECAO_INICIOS ..
          '” deste projeto são trocadas por uma divisão nova.\n\nSe você já corrigiu as cenas à mão, essas correções se perdem.',
          'Dividir de novo', 'Cancelar', 'Manter as cenas')
        if resp == 'cancel' then return end
        if resp == 'ok' then
          marcas = Cenas.naColecao(catalog, Comum.COLECAO_INICIOS)
          Cenas.mudarInicios(catalog, marcas, false)
        end
      end
      local rodou, texto, ok, aviso = LrTasks.pcall(Passos.analisar, catalog, fotos, p.quais == 2, anda)
      if marcas and not (rodou and ok) then Cenas.mudarInicios(catalog, marcas, true) end
      if not rodou then error(texto, 0) end
      if ok and p.quais == 1 and (marcas or not p.temCenas) then
        prefs.qtdPasta, prefs.qtdUsada = (Comum.pastas or {})[1], p.qtd
      end
      if not ok then
        if not anda.cancelado then LrDialogs.message('Auri Edits', texto, 'warning') end
        return
      end
      if aviso or not aberta then LrDialogs.message('Fotos preparadas', aviso or texto, 'info') end
      p.abriu = false
      return 2
    end)
  end

  local function propagar()
    trabalhar('Propagando a edição', prefs.voltar and 'Quando terminar, esta janela volta para a frente.' or 'Pode deixar trabalhando.', function(anda)
      local fotos = escolhidas 'alvo'
      if #fotos == 0 then return end
      fotos = Comum.comAncorasDoProjeto(catalog, fotos)
      local dados, titulo, detalhe = Propagacao.ler(catalog, fotos, anda)
      local r
      if dados then r, titulo, detalhe = Propagacao.aplicar(catalog, fotos, dados, p.manter, anda) end
      if not r then
        if not anda.cancelado then LrDialogs.message(titulo, detalhe, 'warning') end
        return
      end
      p.manter = true
      if r.problema or not aberta then LrDialogs.message(r.problema and 'Propagação com avisos' or 'Edição propagada', r.texto, r.problema and 'warning' or 'info') end
      return 4
    end)
  end

  local function cancelar()
    if not ui then return end
    ui.cancelado = true
    p.andaNum, p.andaResto, p.andaFase = '', ' ', 'Cancelando…'
    if ui.escopo then ui.escopo:cancel() end
  end

  -- Ações curtas, fora da linha do clique (o Lightroom só deixa ler o catálogo dentro de uma tarefa).
  local function acao(fn)
    return function()
      LrTasks.startAsyncTask(function()
        local ok, err = LrTasks.pcall(fn)
        if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
      end)
    end
  end
  local function abrir(nome, modulo, vazia)
    return acao(function()
      if Cenas.abrir(catalog, nome, modulo) == 0 then LrDialogs.message('Nenhuma foto para mostrar', vazia, 'info')
      elseif nome == Comum.COLECAO_SUGERIDAS then p.abriu = true end
    end)
  end
  local abrirEditar = abrir(Comum.COLECAO_SUGERIDAS, 'develop', 'Use Preparar para escolher quais fotos editar.')

  -- Telas -----------------------------------------------------------------------

  local texto, linha, botao = J.texto, J.linha, J.botao
  local function sim(v) return v end
  local QTD, QUAIS = { 'Menos', 'Normal', 'Mais' }, { { 'Projeto inteiro', bind 'nTodas' }, { 'Selecionadas', bind 'nSelecionadas' } }
  local ALVO = { { 'Projeto inteiro', bind 'nAlvos' }, { 'Selecionadas', bind 'nSelecionadas' } }
  local LUZ = { 'Não', 'Suave', 'Normal', 'Forte' }
  local function juntar(...) -- várias listas em uma
    local t = {}
    for _, lista in ipairs { ... } do for _, z in ipairs(lista) do t[#t + 1] = z end end
    return t
  end

  local telas = {}
  telas.preparar = {
    textos = { J.seletor('qtd', 360, QTD), J.nota(403, bind 'notaQtd'), J.seletor('quais', 464, QUAIS) },
    cliques = juntar({ J.zonasSeletor(p, 'qtd', 360, QTD) }, { J.zonasSeletor(p, 'quais', 464, QUAIS) },
      { botao(617, 'Preparar fotos', preparar) }),
  }

  local function continuar() ir(3) end
  telas.editar = {
    textos = {
      J.adesivos 'adesivos',
      texto(J.X, 238, J.UTIL, bind 'tituloEditar', { tam = 24, peso = 'ExtraBold' }),
      J.numero('contaNum', 'contaResto', J.X, 316, 26, { tam = 14, vao = 7, desce = 8 }),
      J.regua(356, bind 'barra'), J.nota(369, bind 'notaAzuis'),
      texto(270, 486, 50, bind 'nCenas', { tam = 12, peso = 'Mono', cinza = true, lado = 'right' }),
      -- Depois de abrir as fotos, os dois botões trocam de lugar.
      J.quando('abriu', sim, J.img(0, 546, J.LARG, 130, 'editar-aberto')),
    },
    cliques = {
      linha(479, 'Ver o início de cada cena', abrir(Comum.COLECAO_INICIOS, 'library', 'Use Preparar para separar as cenas.')),
      botao(569, 'principal', function() if p.abriu then continuar() else abrirEditar() end end),
      botao(619, 'secundario', function() if p.abriu then abrirEditar() else continuar() end end),
    },
  }

  local caixas = {}
  for _, nome in ipairs { 'falta', 'cenas', 'certo', 'espera' } do
    caixas[#caixas + 1] = J.quando('cenasIcone', function(v) return v == nome end, J.img(46, 373, 34, 34, 'caixa-' .. nome))
  end
  telas.propagar = {
    textos = juntar(caixas, {
      texto(92, 370, 238, bind 'cenasTitulo', { peso = 'Bold' }),
      texto(92, 389, 238, bind 'cenasTexto', { tam = 13, cinza = true, linhas = 2 }),
      J.seletor('alvo', 477, ALVO), J.marcado('manter', 521),
    }),
    cliques = juntar({ J.zonasSeletor(p, 'alvo', 477, ALVO) }, {
      linha(521, 'Não mexer nas que corrigi à mão', function() p.manter = not p.manter end),
      botao(617, 'Propagar edição', propagar),
    }),
  }

  telas.conferir = {
    textos = {
      texto(34, 315, 146, bind 'nEditadas', { tam = 36, peso = 'ExtraBold', lado = 'center' }),
      texto(192, 315, 146, bind 'nRevisar', { tam = 36, peso = 'ExtraBold', lado = 'center' }),
    },
    cliques = {
      linha(496, 'Resumo da última propagação', acao(function()
        LrDialogs.message('Resumo da última propagação', prefs.ultimoTexto or 'Nenhuma propagação ainda.', 'info')
      end)),
      botao(569, 'Abrir as separadas', abrir(Comum.COLECAO_REVISAO, 'develop', 'Nenhuma foto deste projeto ficou separada para conferir.')),
      botao(619, 'Propagar de novo', continuar),
    },
  }

  telas.andamento = {
    textos = {
      texto(J.X, 265, J.UTIL, bind 'andaTitulo', { tam = 25, peso = 'ExtraBold' }),
      texto(J.X, 300, J.UTIL, bind 'andaTexto', { cinza = true, linhas = 2 }),
      J.numero('andaNum', 'andaResto', J.X, 360, 52, { tam = 16, vao = 8, desce = 37 }),
      texto(J.X, 397, J.UTIL, bind 'andaFase', { tam = 16, peso = 'Bold' }),
      J.regua(434, bind 'barra'),
    },
    cliques = { botao(617, 'Cancelar', cancelar) },
  }

  local function fecharPref() ir(p.passo) end
  telas.pref = {
    textos = {
      J.seletor('luz', 209, LUZ), J.nota(252, bind 'notaLuz'), J.seletor('rev', 311, QTD), J.nota(354, bind 'notaRev'),
      J.marcado('voltar', 382),
      J.quando('variasCameras', sim, J.img(J.X, 416, J.UTIL, 34, 'calibrar'), J.marcado('calibrar', 416)),
    },
    cliques = juntar({ J.zonasSeletor(p, 'luz', 209, LUZ) }, { J.zonasSeletor(p, 'rev', 311, QTD) }, {
      linha(382, 'Trazer a janela para a frente ao terminar', function() p.voltar = not p.voltar end),
      linha(416, 'Deixar as câmeras com a mesma cor', function() if p.variasCameras then p.calibrar = not p.calibrar end end),
      linha(460, 'Cores das câmeras', acao(function() Extras.cameras(catalog, modelos) end)),
      linha(494, 'Histórico', acao(function() Extras.historico(catalog) end)),
      linha(528, 'Limpar cache', acao(function() Comum.exclusivo(function() Extras.limparCache(catalog) end) end)),
      botao(617, 'Pronto', fecharPref),
    }),
  }

  -- Abre ------------------------------------------------------------------------

  carregar(Comum.pastasDaSelecao(catalog))
  local conteudo = J.montar(p, PASSOS, ir,
    function() if p.tela == 'pref' then fecharPref() elseif not ui then p.tela = 'pref' end end, telas)

  -- Um relógio só: anda a barra, percebe a troca de seleção e reconta as azuis.
  LrTasks.startAsyncTask(function()
    while aberta do
      local ok = LrTasks.pcall(function()
        local nome
        if p.tela == 'andamento' and not meta then
          giro = (giro + 1) % 24
          nome = string.format('vaivem%02d', giro)
        else
          quadro = quadro + ((meta or 0) - quadro) * 0.35
          nome = string.format((p.tela == 'editar' and 'azul' or 'barra') .. '%02d', math.max(0, math.min(50, math.floor(quadro + 0.5))))
        end
        local arquivo = J.arquivo(nome, true)
        if p.barra ~= arquivo then p.barra = arquivo end

        if not Comum.ocupado and selecaoMudou then
          selecaoMudou = false
          local pastas, conhecidas, outro = Comum.pastasDaSelecao(catalog), {}, false
          for _, d in ipairs(Comum.pastas or {}) do conhecidas[d] = true end
          for _, d in ipairs(pastas) do if not conhecidas[d] then outro = true end end
          if outro then carregar(pastas) else contarSelecionadas() end
        end
        if not Comum.ocupado and (p.tela == 'editar' or p.tela == 'propagar') and LrDate.currentTime() >= contarEm then
          local inicio, antes = LrDate.currentTime(), p.nAzuis
          contar()
          -- Projeto grande demora mais para contar: espera proporcional, para não pesar enquanto se edita.
          contarEm = LrDate.currentTime() + math.max(3, 20 * (LrDate.currentTime() - inicio))
          if p.tela == 'propagar' and p.nAzuis ~= antes then verCenas() end
        end
      end)
      local andando = p.tela == 'andamento' or math.abs((meta or 0) - quadro) > 0.5
      LrTasks.sleep(not ok and 3 or andando and 0.06 or 0.3)
    end
  end)

  LrDialogs.presentFloatingDialog(_PLUGIN, {
    title = 'Auri Edits', contents = conteudo, background_color = J.FUNDO,
    blockTask = true, -- sem isto os dados da janela morrem assim que ela abre
    save_frame = 'auriJanela' .. J.ALT,
    onShow = function(t) controle = t; Comum.janela = t end,
    selectionChangeObserver = function() selecaoMudou = true end,
    sourceChangeObserver = function() selecaoMudou = true end,
    windowWillClose = function() aberta = false; Comum.janela = nil end,
  })
  aberta, Comum.janela = false, nil
  while ui do LrTasks.sleep(0.5) end -- fechada no meio do trabalho: ele termina e avisa
end

LrFunctionContext.postAsyncTaskWithContext('auriJanela', function(context)
  LrDialogs.attachErrorDialogToFunctionContext(context)
  if Comum.janela and LrTasks.pcall(Comum.janela.toFront) then return end -- já aberta: só traz para a frente
  local catalog = Comum.catalogo()
  if not Engine.path() then
    LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
  elseif Comum.ocupado then
    Comum.exclusivo()
  elseif #Comum.pastasDaSelecao(catalog) == 0 then
    LrDialogs.message('Nenhuma foto', 'Abra a pasta do projeto na Biblioteca (ou selecione uma foto dela) e abra o Auri Edits de novo.', 'info')
  else
    J.preparar()
    janela(context, catalog)
  end
end)
