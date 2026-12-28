--[[
Painel.lua: a janela do Auri Edits. Fica aberta ao lado do Lightroom durante todo o trabalho.

Preparar  · mede as fotos, divide em cenas e escolhe quais editar
Editar    · abre a coleção das escolhidas e conta as marcadas de azul (foto-guia)
Propagar  · leva a edição das fotos-guia para as outras
Conferir  · abre a coleção das que merecem revisão
Preferências (ícone no alto) · brilho, quantas conferir, câmeras, histórico e cache
Sobre (dentro das Preferências) · aparência, idioma, guia, atualização

Na primeira vez, antes desta janela, aparece o guia (Guia.lua).

O desenho das peças fica em Janela.lua; os passos, em Passos.lua e Propagacao.lua.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrPrefs = import 'LrPrefs'
local LrDate = import 'LrDate'
local LrHttp = import 'LrHttp'

local Comum = require 'Comum'
local Engine = require 'Engine'
local Cenas = require 'Cenas'
local Passos = require 'Passos'
local Propagacao = require 'Propagacao'
local Extras = require 'Extras'
local Guia = require 'Guia'
local Atualizacao = require 'Atualizacao'
local Idioma = require 'Idioma'
local T = Idioma.T
local J = require 'Janela'
local plural, milhar = Comum.plural, Comum.milhar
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

-- telaInicial: abre nela (ao trocar de aparência ou idioma). Devolve o que fazer depois de fechar: 'sobre', 'guia' ou nil.
local function janela(context, catalog, telaInicial)
  local depois
  local p = LrBinding.makePropertyTable(context)
  local aberta, controle = true, nil   -- controle: funções toFront e close da janela
  local ui                             -- andamento do trabalho atual (ver Comum.progresso)
  local meta, quadro, giro = 0, 0, 0   -- barra: até onde vai (nil = vaivém), onde está, quadro do vaivém
  local selecaoMudou, contarEm, modelos = false, 0, {}
  local validas = {}                   -- fotos que contam no projeto: id -> true se for azul

  -- Vale também se a janela der erro ao abrir: o relógio para e o menu volta a seguir a seleção.
  context:addCleanupHandler(function() aberta = false; Comum.janela, Comum.pastas = nil, nil end)

  -- Estado -----------------------------------------------------------------------

  p.qtd = prefs.sensibilidadeCenas - 1
  p.luz, p.rev = prefs.brilho, prefs.revisar
  p.voltar, p.calibrar = prefs.voltar, prefs.calibrarCameras
  p.manter = true -- começa marcado a cada rodada, para não apagar correções sem querer
  p.quais, p.alvo = 1, 1
  p.barra = J.arquivo 'barra00'
  p.cenasIcone, p.cenasTitulo, p.cenasTexto = 'espera', T 'Olhando as cenas…', ' '
  p.andaTexto, p.andaFase, p.andaNum, p.andaResto = ' ', ' ', '', ' '

  -- As imagens de fundo seguem a tela e o passo.
  local function pintar()
    if not p.passo or not p.tela then return end
    local trabalho = p.passo == 1 and 1 or 3 -- só Preparar e Propagar têm andamento
    p.topo = J.arquivo(((p.tela == 'pref' or p.tela == 'sobre') and 'topo-pref' or 'topo') .. (p.tela == 'andamento' and trabalho or p.passo))
    p.corpo = J.arquivo(p.tela == 'andamento' and 'andamento' .. trabalho or p.tela)
  end
  p:addObserver('tela', pintar)
  p:addObserver('passo', pintar)

  -- A escolha de quantas fotos editar mudou desde a última divisão deste projeto?
  local function mudouQtd()
    return prefs.qtdPasta == (Comum.pastas or {})[1] and prefs.qtdUsada ~= p.qtd
  end
  local function notas()
    p.notaQtd = not p.temCenas and T(NOTAS.qtd[p.qtd])
      or mudouQtd() and T 'Ao preparar, dá para dividir as cenas de novo.'
      or T('As cenas seguem a sua coleção “%s”.', Comum.COLECAO_INICIOS)
    p.notaLuz, p.notaRev = T(NOTAS.luz[p.luz]), T(NOTAS.rev[p.rev])
  end
  local function guardar(chave, fn) p:addObserver(chave, function(_, _, v) fn(v); notas() end) end
  guardar('qtd', function(v) prefs.sensibilidadeCenas = v + 1 end)
  guardar('luz', function(v) prefs.brilho = v end)
  guardar('rev', function(v) prefs.revisar = v end)
  guardar('voltar', function(v) prefs.voltar = v end)
  guardar('calibrar', function(v) prefs.calibrarCameras = v end)

  -- Os botões Preparar e Propagar dizem em quantas fotos vão mexer, conforme a escolha de quais.
  local function botoes()
    p.nPreparar = milhar(p.quais == 1 and p.total or p.selecionadas or 0)
    p.nPropagar = milhar(p.alvo == 1 and (p.total or 0) - (p.nAzuis or 0) or p.selecionadasSemAzul or 0)
  end
  p:addObserver('quais', botoes)
  p:addObserver('alvo', botoes)

  local function contarSelecionadas()
    local n, semAzul = 0, 0
    for _, photo in ipairs(Comum.fotosSelecionadas(catalog)) do
      local azul = validas[photo.localIdentifier]
      if azul ~= nil then n = n + 1; if not azul then semAzul = semAzul + 1 end end
    end
    p.selecionadas, p.selecionadasSemAzul = n, semAzul
    botoes()
  end

  -- Relê o projeto: quantas fotos, quantas azuis, o que há em cada coleção.
  local function contar()
    local fotos, nomes = Comum.fotosDoProjeto(catalog)
    local raw = catalog:batchGetRawMetadata(fotos, { 'colorNameForLabel', 'pickStatus', 'isVirtualCopy', 'fileFormat' })
    local fmt = catalog:batchGetFormattedMetadata(fotos, { 'label', 'cameraModel' })
    local visto, total, azuis = {}, 0, 0
    modelos, validas = {}, {}
    for _, photo in ipairs(fotos) do
      local r, m = raw[photo] or {}, fmt[photo] or {}
      if r.fileFormat ~= 'VIDEO' and not r.isVirtualCopy and r.pickStatus ~= -1 then
        total = total + 1
        local azul = Comum.ehAzul(r, m) and true or false
        validas[photo.localIdentifier] = azul
        if azul then azuis = azuis + 1 end
        if m.cameraModel and not visto[m.cameraModel] then visto[m.cameraModel] = true; modelos[#modelos + 1] = m.cameraModel end
      end
    end
    local editar = Cenas.naColecao(catalog, Comum.COLECAO_SUGERIDAS, fotos)
    local revisar = Cenas.naColecao(catalog, Comum.COLECAO_REVISAO, fotos)
    local cenas = Cenas.naColecao(catalog, Comum.COLECAO_INICIOS, fotos)
    local feitas = 0
    for _, photo in ipairs(editar) do if validas[photo.localIdentifier] then feitas = feitas + 1 end end

    p.projeto = #nomes > 0 and table.concat(nomes, ', ') or T 'Projeto'
    p.total = total
    p.variasCameras = #modelos > 1
    p.temCenas, p.nCenas = #cenas > 0, milhar(#cenas)
    p.nEditar, p.nAzuis = #editar, azuis
    p.nRevisar, p.restoRevisar = milhar(#revisar), T(#revisar == 1 and 'foto separada para conferir' or 'fotos separadas para conferir')
    if #editar > 0 then
      p.contaNum, p.contaResto = milhar(feitas), T('de %s marcadas de azul', milhar(#editar))
      p.fracao = feitas / #editar
      p.notaAzuis = feitas == #editar and T 'Tudo pronto para propagar.'
        or azuis > feitas and T('Mais %s fora da coleção.', plural(azuis - feitas, 'azul', 'azuis'))
        or T 'Atualiza sozinho enquanto você edita.'
    else
      p.contaNum, p.contaResto = milhar(azuis), T(azuis == 1 and 'foto marcada de azul' or 'fotos marcadas de azul')
      p.fracao = azuis > 0 and 1 or 0
      p.notaAzuis = azuis > 0 and T 'Tudo pronto para propagar.' or T 'Use Preparar para escolher quais fotos editar.'
    end
    if p.tela == 'editar' then meta = p.fracao * 50 end
    local deste = prefs.ultimaPasta == (Comum.pastas or {})[1]
    local editadas = deste and prefs.ultimaQtd or 0
    p.nEditadas = milhar(editadas) .. ' ' .. T(editadas == 1 and 'foto' or 'fotos')
    notas()
    contarSelecionadas()
  end

  -- Caixa da aba Propagar: o que está faltando antes de propagar. Demora um pouco, então roda à parte.
  local rodada = 0
  local function caixa(icone, titulo, texto) p.cenasIcone, p.cenasTitulo, p.cenasTexto = icone, titulo, texto end
  local function verCenas()
    rodada = rodada + 1
    local minha = rodada
    if p.nAzuis == 0 then
      caixa('falta', T 'Nenhuma foto-guia ainda', T 'Edite uma foto de cada cena e marque de azul (tecla 9).')
      return
    end
    caixa('espera', T 'Olhando as cenas…', ' ')
    LrTasks.startAsyncTask(function()
      local ok, erro = LrTasks.pcall(function()
        local dados, titulo, detalhe = Propagacao.ler(catalog, (Comum.fotosDoProjeto(catalog)), nil, true)
        local texto, res
        if dados then texto, res = Propagacao.cenas(dados) end
        if minha ~= rodada or not aberta then return end
        if not dados then caixa('falta', titulo, detalhe); return end
        if not texto then caixa('falta', T 'Não consegui ler as cenas', tostring(res)); return end
        local herdadas = res.inheritedAnchors or {}
        local sem = res.scenesWithoutAnchor or 0
        if not dados.job.sceneStarts then
          caixa('cenas', T 'Projeto sem cenas marcadas', T 'Uma foto pode usar a guia de outra cena. Para separar, use Preparar.')
        elseif #herdadas > 0 then
          caixa('falta', plural(#herdadas, 'foto-guia com curva copiada', 'fotos-guia com curva copiada'),
            T 'Ajuste a curva antes: ' .. table.concat(herdadas, ', ', 1, math.min(2, #herdadas)) .. (#herdadas > 2 and '…' or '.'))
        elseif sem > 0 then
          caixa('cenas', plural(sem, 'cena sem foto-guia', 'cenas sem foto-guia'), T 'Usam a de outra cena e ficam separadas para conferir.')
        else
          caixa('certo', T 'Tudo certo', T 'Todas as cenas têm foto-guia.')
        end
      end)
      if not ok and aberta and minha == rodada then caixa('falta', T 'Não consegui ler as cenas', tostring(erro)) end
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
    p.abriu = p.nAzuis > 0
    if prefs.ultimaPasta == pastas[1] then ir(4) elseif p.nEditar > 0 or p.nAzuis > 0 then ir(2) else ir(1) end
  end

  -- Trabalho -----------------------------------------------------------------------

  -- Roda fn(ui) mostrando o andamento na janela. fn devolve o passo seguinte, ou nil para ficar no atual.
  local function trabalhar(texto, fn)
    LrTasks.startAsyncTask(function()
      if ui then return end
      local voltarPara = p.passo
      Comum.exclusivo(function()
        ui = {}
        ui.passo = function(nome, feitas, total)
          if not aberta then return end
          p.andaNum, p.andaResto = feitas and milhar(feitas) or '', feitas and T('de %s fotos', milhar(total)) or ' '
          p.andaFase = feitas and ' ' or nome:sub(1, 1):upper() .. nome:sub(2) .. '…'
          meta = feitas and feitas / math.max(1, total) * 50 or nil
          if feitas == 1 then quadro = 0 end
        end
        p.andaTexto, p.andaFase, p.andaNum, p.andaResto = texto, T 'Começando…', '', ' '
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
    if #sel == 0 then LrDialogs.message(T 'Nenhuma foto selecionada', T 'Selecione as fotos no Lightroom ou escolha “Projeto inteiro”.', 'info') end
    return sel
  end

  local function preparar()
    trabalhar(T 'Não edite as fotos até terminar.', function(anda)
      local fotos = escolhidas 'quais'
      if #fotos == 0 then return end
      -- Com cenas marcadas, a quantidade só vale se elas forem divididas de novo.
      local marcas
      if p.quais == 1 and p.temCenas and mudouQtd() then
        local resp = LrDialogs.confirm(T 'Dividir as cenas de novo?',
          T('Você mudou quantas fotos quer editar. Para isso valer, as marcas da coleção “%s” deste projeto são trocadas por uma divisão nova.\n\nSe você já corrigiu as cenas à mão, essas correções se perdem.',
            Comum.COLECAO_INICIOS), T 'Dividir de novo', T 'Cancelar', T 'Manter as cenas')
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
      if aviso or not aberta then LrDialogs.message(T 'Fotos preparadas', aviso or texto, 'info') end
      p.abriu = false
      return 2
    end)
  end

  local function propagar()
    trabalhar(prefs.voltar and T 'Quando terminar, esta janela volta para a frente.' or T 'Pode deixar trabalhando.', function(anda)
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
      if r.problema or not aberta then LrDialogs.message(r.problema and T 'Propagação com avisos' or T 'Edição propagada', r.texto, r.problema and 'warning' or 'info') end
      return 4
    end)
  end

  local function cancelar()
    if not ui then return end
    ui.cancelado = true
    p.andaNum, p.andaResto, p.andaFase = '', ' ', T 'Cancelando…'
    if ui.escopo then ui.escopo:cancel() end
  end

  local acao = Comum.acao
  local function abrir(nome, modulo, vazia)
    return acao(function()
      if Cenas.abrir(catalog, nome, modulo) == 0 then LrDialogs.message(T 'Nenhuma foto para mostrar', vazia, 'info')
      elseif nome == Comum.COLECAO_SUGERIDAS then p.abriu = true end
    end)
  end
  local abrirEditar = abrir(Comum.COLECAO_SUGERIDAS, 'develop', T 'Use Preparar para escolher quais fotos editar.')

  -- Telas -----------------------------------------------------------------------

  local texto, linha, botao = J.texto, J.linha, J.botao
  local function sim(v) return v end
  local QTD, QUAIS = { 'Menos', 'Normal', 'Mais' }, { 'Projeto inteiro', 'Selecionadas' }
  local LUZ = { 'Não', 'Suave', 'Normal', 'Forte' }
  local function juntar(...) -- várias listas em uma
    local t = {}
    for _, lista in ipairs { ... } do for _, z in ipairs(lista) do t[#t + 1] = z end end
    return t
  end

  local telas = {}
  telas.preparar = {
    textos = { J.seletor('qtd', 240, QTD), J.nota(281, bind 'notaQtd'), J.seletor('quais', 339, QUAIS), J.acao('nPreparar', Idioma.atual() == 'en' and 130 or 127, T 'Preparar') },
    cliques = juntar({ J.zonasSeletor(p, 'qtd', 240, QTD) }, { J.zonasSeletor(p, 'quais', 339, QUAIS) },
      { botao(210, 142, 'Preparar fotos', preparar) }),
  }

  local function continuar() ir(3) end
  telas.editar = {
    textos = {
      J.numero('contaNum', 'contaResto', 213, true),
      J.barra(260, bind 'barra'), J.nota(273, bind 'notaAzuis'),
      texto(228, 409, 100, bind 'nCenas', { peso = 'Mono', apagado = true, lado = 'right' }),
      -- Depois de abrir as fotos, os dois botões trocam de lugar.
      J.quando('abriu', sim, J.img(0, J.ALT - 56, J.LARG, 56, 'editar-aberto')),
    },
    cliques = {
      linha(397, 'Ver o início de cada cena', abrir(Comum.COLECAO_INICIOS, 'library', T 'Use Preparar para separar as cenas.')),
      botao(138, 102, 'secundario', function() if p.abriu then abrirEditar() else continuar() end end),
      botao(248, 104, 'principal', function() if p.abriu then continuar() else abrirEditar() end end),
    },
  }

  local caixas = {}
  for _, nome in ipairs { 'falta', 'cenas', 'certo', 'espera' } do
    caixas[#caixas + 1] = J.quando('cenasIcone', function(v) return v == nome end, J.img(33, 231, 20, 20, 'caixa-' .. nome))
  end
  telas.propagar = {
    textos = juntar(caixas, {
      texto(65, 230, 274, bind 'cenasTitulo', { peso = 'SemiBold' }),
      texto(65, 248, 274, bind 'cenasTexto', { tam = 11, apagado = true, linhas = 2 }),
      J.seletor('alvo', 332, QUAIS, 'quais'), J.marcado('manter', 376), J.acao('nPropagar', Idioma.atual() == 'en' and 165 or 153, T 'Propagar em'),
    }),
    cliques = juntar({ J.zonasSeletor(p, 'alvo', 332, QUAIS) }, {
      linha(376, 'Não mexer nas que corrigi à mão', function() p.manter = not p.manter end, 28),
      botao(184, 168, 'Propagar edição', propagar),
    }),
  }

  telas.conferir = {
    textos = {
      J.numero('nRevisar', 'restoRevisar', 200),
      texto(208, 348, 120, bind 'nEditadas', { peso = 'Mono', apagado = true, lado = 'right' }),
    },
    cliques = {
      linha(336, 'Resumo da última propagação', acao(function()
        LrDialogs.message(T 'Resumo da última propagação', prefs.ultimoTexto or T 'Nenhuma propagação ainda.', 'info')
      end)),
      botao(90, 123, 'Propagar de novo', continuar),
      botao(221, 131, 'Abrir as separadas', abrir(Comum.COLECAO_REVISAO, 'develop', T 'Nenhuma foto deste projeto ficou separada para conferir.')),
    },
  }

  telas.andamento = {
    textos = {
      texto(J.X, 159, J.UTIL, bind 'andaTexto', { cinza = true, linhas = 2 }),
      J.numero('andaNum', 'andaResto', 220),
      texto(J.X, 239, J.UTIL, bind 'andaFase', { peso = 'Medium' }),
      J.barra(269, bind 'barra'),
    },
    cliques = { botao(275, 77, 'Cancelar', cancelar) },
  }

  local function fecharPref() ir(p.passo) end
  telas.pref = {
    textos = {
      J.seletor('luz', 136, LUZ), J.nota(177, bind 'notaLuz'), J.seletor('rev', 229, QTD, 'qtd'), J.nota(270, bind 'notaRev'),
      J.marcado('voltar', 298),
      J.quando('variasCameras', sim, J.img(J.X, 326, J.UTIL, 28, 'calibrar'), J.marcado('calibrar', 326)),
    },
    cliques = juntar({ J.zonasSeletor(p, 'luz', 136, LUZ) }, { J.zonasSeletor(p, 'rev', 229, QTD) }, {
      linha(298, 'Trazer a janela para a frente ao terminar', function() p.voltar = not p.voltar end, 28),
      linha(326, 'Deixar as câmeras com a mesma cor', function() if p.variasCameras then p.calibrar = not p.calibrar end end, 28),
      linha(366, 'Cores das câmeras', acao(function() Extras.cameras(catalog, modelos) end)),
      linha(406, 'Histórico', acao(function() Extras.historico(catalog) end)),
      linha(446, 'Limpar cache', acao(function() Comum.exclusivo(function() Extras.limparCache(catalog) end) end)),
      botao(20, 128, 'Aparência e sobre', function() p.tela = 'sobre' end), botao(286, 66, 'Pronto', fecharPref),
    }),
  }

  -- Trocar de tema ou de idioma troca todas as imagens: a janela fecha e abre de novo na mesma tela.
  local function reabrir(o) depois = o; if controle then controle.close() end end
  local CARA, LINGUA = { 'Sistema', 'Claro', 'Grafite' }, { 'Português', 'English' }
  p.lingua = Idioma.atual() == 'en' and 2 or 1
  p.cara = 1
  for i, nome in ipairs(J.APARENCIAS) do if nome == prefs.aparencia then p.cara = i end end
  p:addObserver('lingua', function(_, _, v)
    prefs.idioma = v == 2 and 'en' or 'pt'
    acao(function() Comum.nomearColecoes(catalog); reabrir 'sobre' end)()
  end)
  p:addObserver('cara', function(_, _, v)
    prefs.aparencia = J.APARENCIAS[v]
    acao(function() if J.temaDe(prefs.aparencia) ~= J.tema() then reabrir 'sobre' end end)()
  end)
  telas.sobre = {
    textos = { texto(J.X, 158, J.UTIL, bind 'versao', { peso = 'Mono', apagado = true }),
      J.seletor('cara', 236, CARA, 'tema'), J.seletor('lingua', 306, LINGUA) },
    cliques = juntar({ J.zonasSeletor(p, 'cara', 236, CARA) }, { J.zonasSeletor(p, 'lingua', 306, LINGUA) }, {
      linha(354, 'Ver o guia de novo', function() reabrir 'guia' end),
      linha(394, 'Procurar atualização', acao(function() Atualizacao.procurar(true) end)),
      linha(434, 'Página no GitHub', function() LrHttp.openUrlInBrowser(Atualizacao.PAGINA) end),
      botao(286, 66, 'Voltar', function() p.tela = 'pref' end),
    }),
  }

  -- Abre ------------------------------------------------------------------------

  carregar(Comum.pastasDaSelecao(catalog))
  if telaInicial then p.tela = telaInicial end
  p.versao = ' '
  LrTasks.startAsyncTask(function()
    p.versao = T('Versão %s', Engine.version() or '?')
    LrTasks.pcall(Atualizacao.procurar, false, function() return aberta and not ui end)
  end)
  local conteudo = J.montar(p, PASSOS, ir,
    function() if p.tela == 'pref' or p.tela == 'sobre' then fecharPref() elseif not ui then p.tela = 'pref' end end, telas)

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
          nome = string.format((p.tela == 'editar' and 'cheia' or 'barra') .. '%02d', math.max(0, math.min(50, math.floor(quadro + 0.5))))
        end
        local arquivo = J.arquivo(nome)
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
  Comum.pastas = nil
  return depois
end

LrFunctionContext.postAsyncTaskWithContext('auriJanela', function(context)
  LrDialogs.attachErrorDialogToFunctionContext(context)
  if Comum.janela and LrTasks.pcall(Comum.janela.toFront) then return end -- já aberta: só traz para a frente
  local catalog = Comum.catalogo()
  if not prefs.guiaVisto then
    Guia.abrir(context)
    Comum.nomearColecoes(catalog) -- o idioma pode ter mudado
  end
  if not Engine.path() then
    LrDialogs.message(T 'O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
  elseif Comum.ocupado then
    Comum.exclusivo()
  elseif #Comum.pastasDaSelecao(catalog) == 0 then
    LrDialogs.message(T 'Nenhuma foto', T 'Abra a pasta do projeto na Biblioteca (ou selecione uma foto dela) e abra o Auri Edits de novo.', 'info')
  else
    local depois
    repeat
      J.preparar(prefs.aparencia)
      depois = janela(context, catalog, depois)
      if depois == 'guia' then Guia.abrir(context, 2); depois = 'sobre' end
    until not depois
  end
end)
