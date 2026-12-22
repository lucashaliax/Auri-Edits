--[[
Propagacao.lua: aplica em cada foto a edição da âncora (rótulo azul) mais parecida.

1. Junta as fotos do projeto e as âncoras azuis entre elas.
2. Grava um arquivo de trabalho e chama o motor, que decide os ajustes.
3. Aplica os ajustes e atualiza a coleção de revisão. Não mexe em rótulos de cor.
]]

local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrProgressScope = import 'LrProgressScope'
local LrFunctionContext = import 'LrFunctionContext'
local LrBinding = import 'LrBinding'
local LrView = import 'LrView'
local LrPrefs = import 'LrPrefs'

local Engine = require 'Engine'
local Comum = require 'Comum'
local Cenas = require 'Cenas'

local TITULO = 'Auri Edits'
local COLECAO_REVISAO = Comum.COLECAO_REVISAO
local prefs = LrPrefs.prefsForPlugin()
if prefs.ajustarExposicao == nil then prefs.ajustarExposicao = true end
if prefs.calibrarCameras == nil then prefs.calibrarCameras = true end

-- Ajustes que versões antigas do Lightroom podem recusar; tirados se der erro.
local opcionais = { 'Glow', 'GlowDirection', 'GlowDirectionalSoftness', 'GlowRange',
  'GlowSpread', 'GlowStyle', 'GlowWarmth' }

local plural = Comum.plural

-- Janela de confirmação -------------------------------------------------------

local function confirmar(resumo)
  return LrFunctionContext.callWithContext('auriConfirmar', function(context)
    local f = LrView.osFactory()
    local p = LrBinding.makePropertyTable(context)
    p.ajustarExposicao = prefs.ajustarExposicao
    p.calibrarCameras = prefs.calibrarCameras
    p.manterCorrigidas = true -- sempre começa marcado, para não apagar correções sem querer

    local linhasCamera = {}
    for _, c in ipairs(resumo.cameras) do
      linhasCamera[#linhasCamera + 1] = f:row {
        f:static_text { title = c.modelo, width_in_chars = 18 },
        f:static_text { title = plural(c.fotos, 'foto', 'fotos'), width_in_chars = 10 },
        f:static_text { title = plural(c.ancoras, 'âncora', 'âncoras'),
          text_color = (c.ancoras == 0) and import 'LrColor'(0.75, 0.2, 0.1) or nil },
      }
    end

    local contents = f:column {
      bind_to_object = p,
      spacing = f:control_spacing(),
      fill_horizontal = 1,
      f:static_text {
        title = 'Propagar edições',
        font = '<system/bold>',
      },
      f:static_text {
        title = string.format('%s recebem a edição da âncora mais parecida. As %s azuis não são alteradas.',
          plural(resumo.alvos, 'foto', 'fotos'), plural(resumo.ancoras, 'âncora', 'âncoras')),
        width_in_chars = 52, height_in_lines = 2,
      },
      f:static_text {
        title = resumo.cenas, text_color = resumo.cenasAlerta and import 'LrColor'(0.75, 0.2, 0.1) or nil,
        width_in_chars = 52, height_in_lines = 3,
      },
      f:group_box {
        title = 'Câmeras',
        fill_horizontal = 1,
        f:column(linhasCamera),
      },
      f:group_box {
        title = 'Opções',
        fill_horizontal = 1,
        f:checkbox { title = 'Compensar a exposição foto a foto (desmarcado: igual à da âncora)', value = LrView.bind 'ajustarExposicao' },
        f:checkbox { title = 'Igualar as câmeras (painel Calibração em todas as fotos e balanço de branco entre câmeras)', value = LrView.bind 'calibrarCameras' },
        f:checkbox { title = 'Manter as fotos que corrigi à mão depois da última propagação (desmarcado: refazer)',
          value = LrView.bind 'manterCorrigidas' },
      },
      f:static_text {
        title = 'As fotos que merecem revisão vão para a coleção “' .. COLECAO_REVISAO .. '”. Dá para desfazer pelo Histórico de cada foto.',
        size = 'small',
        text_color = import 'LrColor'(0.45, 0.45, 0.45),
      },
    }

    local r = LrDialogs.presentModalDialog {
      title = TITULO,
      contents = contents,
      actionVerb = 'Propagar',
      cancelVerb = 'Cancelar',
    }
    if r ~= 'ok' then return nil end
    prefs.ajustarExposicao = p.ajustarExposicao
    prefs.calibrarCameras = p.calibrarCameras
    return { ajustarExposicao = p.ajustarExposicao, calibrarCameras = p.calibrarCameras, manterCorrigidas = p.manterCorrigidas }
  end)
end

-- Execução --------------------------------------------------------------------

local Propagacao = {}

-- fotos: lista de LrPhoto (as fotos do casamento). Mostra a confirmação, aplica e mostra o resumo.
function Propagacao.run(catalog, fotos)
  if #fotos == 0 then
    LrDialogs.message('Nenhuma foto selecionada', 'Selecione as fotos do projeto na Biblioteca e tente de novo.', 'info')
    return
  end
  if not Engine.path() then
    LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
    return
  end

  -- 1. Junta os dados das fotos.
  local progresso = LrProgressScope { title = 'Auri Edits: lendo o catálogo' }
  local lista, porId, n = Comum.coletar(catalog, fotos, { ajustes = true, balanco = true }, progresso)
  progresso:done()
  local job = { version = 1, catalog = catalog:getPath(), photos = lista, options = {}, sceneStarts = Cenas.inicios(catalog) }
  local ancoras, alvos = n.ancoras, n.alvos
  local cameras, ordemCam = {}, {}
  for _, item in ipairs(lista) do
    local modelo = item.cameraModel or 'Desconhecida'
    if not cameras[modelo] then cameras[modelo] = { modelo = modelo, fotos = 0, ancoras = 0 }; ordemCam[#ordemCam + 1] = modelo end
    cameras[modelo].fotos = cameras[modelo].fotos + 1
    if item.isAnchor then cameras[modelo].ancoras = cameras[modelo].ancoras + 1 end
  end

  if ancoras == 0 then
    LrDialogs.message('Nenhuma âncora encontrada no projeto.',
      'Edite algumas fotos de cada momento e marque-as com o rótulo azul. Depois rode de novo.', 'info')
    return
  end
  if alvos == 0 then
    LrDialogs.message('Só há âncoras na seleção', 'Todas as fotos selecionadas têm rótulo azul. Selecione também as fotos que devem receber a edição.', 'info')
    return
  end

  local resumo = { alvos = alvos, ancoras = ancoras, cameras = {} }
  table.sort(ordemCam)
  for _, m in ipairs(ordemCam) do resumo.cameras[#resumo.cameras + 1] = cameras[m] end
  local pasta = Comum.pastaTemporaria('auri-edits')
  if job.sceneStarts then
    local cenas, erroCenas = Comum.rodarMotor('scenes', job, pasta)
    if not cenas then
      LrDialogs.message('O motor não conseguiu ler as cenas.', tostring(erroCenas), 'critical')
      return
    end
    local sem = cenas.scenesWithoutAnchor or 0
    resumo.cenasAlerta = sem > 0
    resumo.cenas = sem == 0 and 'Cada foto usa só as âncoras da própria cena. Todas as cenas têm âncora.'
      or string.format('%s sem âncora. As fotos delas vão usar a âncora mais parecida de outra cena e entrar na coleção “%s”.',
        plural(sem, 'cena está', 'cenas estão'), COLECAO_REVISAO)
  else
    resumo.cenasAlerta = true
    resumo.cenas = 'Este projeto ainda não tem as cenas marcadas, então uma foto pode usar a âncora de outra cena. Para separar as cenas, cancele e rode Analisar.'
  end
  local opcoes = confirmar(resumo)
  if not opcoes then return end
  job.options = { adjustExposure = opcoes.ajustarExposicao, applyCameraCalibration = opcoes.calibrarCameras,
    keepManualEdits = opcoes.manterCorrigidas }

  -- 2. Chama o motor.
  progresso = LrProgressScope { title = 'Auri Edits: analisando ' .. plural(#job.photos, 'foto', 'fotos') }
  progresso:setIndeterminate()
  local resultado, erroMotor = Comum.rodarMotor('propagate', job, pasta)
  progresso:done()
  if not resultado then
    LrDialogs.message('O motor não conseguiu terminar a análise.', tostring(erroMotor), 'critical')
    return
  end

  -- 3. Aplica.
  local lista = resultado.results or {}
  progresso = LrProgressScope { title = 'Auri Edits: aplicando edições' }
  local aplicadas, falhas, primeiroErro, semOpcionais = 0, 0, nil, false
  local revisar = {}
  local pendentes = {} -- não processadas (cancelou no meio): ficam como estão na coleção
  for _, item in ipairs(lista) do pendentes[item.id] = true end

  local function aplica(item, alvo, s)
    return LrTasks.pcall(function()
      catalog:withWriteAccessDo('Auri Edits: edição de ' .. (item.anchorName or 'âncora'), function()
        alvo.photo:applyDevelopSettings(s)
      end, { timeout = 60 })
    end)
  end

  for j, item in ipairs(lista) do
    if progresso:isCanceled() then break end
    local alvo = porId[item.id]
    if alvo and alvo.label ~= 'blue' then
      local s = item.settings or {}
      if semOpcionais then for _, k in ipairs(opcionais) do s[k] = nil end end
      local okApl, err = aplica(item, alvo, s)
      if not okApl and not semOpcionais then
        primeiroErro = primeiroErro or tostring(err)
        semOpcionais = true
        for _, k in ipairs(opcionais) do s[k] = nil end
        okApl, err = aplica(item, alvo, s)
      end
      pendentes[item.id] = nil
      if not okApl or item.confidence ~= 'alta' then revisar[#revisar + 1] = alvo.photo end
      if okApl then
        aplicadas = aplicadas + 1
      else
        falhas = falhas + 1
        primeiroErro = primeiroErro or tostring(err)
        if falhas >= 5 and aplicadas == 0 then break end
      end
    end
    progresso:setPortionComplete(j, #lista)
  end
  progresso:done()

  -- Âncoras: só o painel Calibração da própria câmera (o resto da âncora não muda).
  local ancorasCalibradas = 0
  for _, upd in ipairs(resultado.anchorUpdates or {}) do
    local alvo = porId[upd.id]
    if alvo and upd.settings then
      local okA, errA = LrTasks.pcall(function()
        catalog:withWriteAccessDo('Auri Edits: calibração de ' .. (upd.name or 'âncora'), function()
          alvo.photo:applyDevelopSettings(upd.settings)
        end, { timeout = 60 })
      end)
      if okA then ancorasCalibradas = ancorasCalibradas + 1
      else primeiroErro = primeiroErro or tostring(errA) end
    end
  end

  -- Coleção de revisão
  -- Saem todas as fotos desta rodada (as corrigidas e as que viraram âncora também) e entram só as
  -- que precisam de revisão agora. As de outros projetos ficam.
  for _, e in ipairs(resultado.errors or {}) do
    local alvo = porId[e.id]
    if alvo and alvo.label ~= 'blue' then revisar[#revisar + 1] = alvo.photo end
  end
  local sair = {}
  for _, photo in ipairs(fotos) do
    if not pendentes[tostring(photo.localIdentifier)] then sair[#sair + 1] = photo end
  end
  local okCol, erroCol = LrTasks.pcall(function()
    return catalog:withWriteAccessDo('Auri Edits: coleção de revisão', function()
      local col = catalog:createCollection(COLECAO_REVISAO, nil, true)
      if #sair > 0 then col:removePhotos(sair) end
      if #revisar > 0 then col:addPhotos(revisar) end
    end, { timeout = 30 })
  end)

  -- 4. Resumo
  local st = resultado.stats or {}
  local linhas = {
    string.format('%s editadas em %.0f segundos.', plural(aplicadas, 'foto', 'fotos'), st.seconds or 0),
    string.format('Confiança alta: %d · média: %d · baixa: %d', st.alta or 0, st.media or 0, st.baixa or 0),
    string.format('%s de %d usadas.', plural(st.anchorsUsed or 0, 'âncora', 'âncoras'), st.anchors or 0),
  }
  local mantidas = #(resultado.kept or {})
  if mantidas > 0 then
    linhas[#linhas + 1] = plural(mantidas, 'foto corrigida à mão ficou como estava.', 'fotos corrigidas à mão ficaram como estavam.')
  end
  if (st.calibrated or 0) > 0 then
    linhas[#linhas + 1] = string.format('Painel Calibração aplicado em %s.', plural(st.calibrated, 'foto', 'fotos'))
  end
  if ancorasCalibradas > 0 then
    linhas[#linhas + 1] = string.format('%s receberam só o painel Calibração da câmera.', plural(ancorasCalibradas, 'âncora', 'âncoras'))
  end
  if (st.otherCamera or 0) > 0 then
    linhas[#linhas + 1] = string.format('%s usaram âncora de outra câmera (balanço de branco compensado).', plural(st.otherCamera, 'foto', 'fotos'))
  end
  if (st.otherScene or 0) > 0 then
    linhas[#linhas + 1] = plural(st.otherScene, 'foto de cena sem âncora usou a âncora de outra cena.', 'fotos de cenas sem âncora usaram a âncora de outra cena.')
  end
  if (st.blackAndWhiteAnchors or 0) > 0 then
    linhas[#linhas + 1] = string.format('%s em preto e branco não serviram de base para fotos coloridas.',
      plural(st.blackAndWhiteAnchors, 'âncora', 'âncoras'))
  end
  if (st.measuredByCamera or 0) > 0 and (st.measuredByLightroom or 0) == 0 then
    linhas[#linhas + 1] = 'Dica: rode "Analisar" logo depois da seleção, antes de editar as âncoras. A medição fica bem mais precisa.'
  end
  for _, w in ipairs(resultado.warnings or {}) do linhas[#linhas + 1] = '⚠ ' .. w end
  local erros = resultado.errors or {}
  if #erros > 0 then
    linhas[#linhas + 1] = string.format('%s não puderam ser lidas (ex.: %s: %s).', plural(#erros, 'foto', 'fotos'),
      erros[1].name or '?', erros[1].message or '')
  end
  if falhas > 0 then
    linhas[#linhas + 1] = string.format('Falhou ao aplicar em %s. Erro: %s', plural(falhas, 'foto', 'fotos'), tostring(primeiroErro))
  end
  if not okCol or erroCol == 'aborted' then -- 'aborted' = o catálogo ficou ocupado
    linhas[#linhas + 1] = '⚠ Não consegui atualizar a coleção “' .. COLECAO_REVISAO .. '”: ' .. tostring(erroCol)
  elseif #revisar > 0 then
    linhas[#linhas + 1] = 'As fotos para revisar estão na coleção “' .. COLECAO_REVISAO .. '”.'
  end
  LrDialogs.message('Auri Edits: pronto', table.concat(linhas, '\n'), 'info')
end

return Propagacao
