--[[
Propagacao.lua: aplica em cada foto a edição da foto-guia (âncora, rótulo azul) mais parecida.

1. ler: junta as fotos do projeto e as fotos-guia azuis entre elas.
2. aplicar: grava um arquivo de trabalho, chama o motor (que decide os ajustes), aplica os ajustes e
   atualiza a coleção de revisão. Não mexe em rótulos de cor.
A janela chama as duas partes; o menu usa Propagacao.run, que pergunta antes e mostra o resumo.
]]

local LrDialogs = import 'LrDialogs'
local LrPrefs = import 'LrPrefs'

local Engine = require 'Engine'
local Comum = require 'Comum'
local Cenas = require 'Cenas'

-- Escolhas da janela (Preferências). brilho: 1 = não, 2 = suave, 3 = normal, 4 = forte.
-- revisar: 1 = menos, 2 = normal, 3 = mais. O normal não manda nada: valem os ajustes do motor.
local prefs = LrPrefs.prefsForPlugin()
if prefs.brilho == nil then prefs.brilho = prefs.ajustarExposicao == false and 1 or 3 end
if prefs.revisar == nil then prefs.revisar = 2 end
if prefs.calibrarCameras == nil then prefs.calibrarCameras = true end
local FORCA_DO_BRILHO = { [2] = 0.5, [4] = 1.35 }
local REVISAR_ACIMA_DE = { [1] = 3, [3] = 1.5 }

local plural = Comum.plural
local T = require('Idioma').T

local Propagacao = {}

-- Junta os dados das fotos. soCenas: só o que Propagacao.cenas usa (mais rápido, não serve para aplicar).
-- Devolve { job, porId, ancoras, alvos } ou (nil, título, detalhe).
function Propagacao.ler(catalog, fotos, ui, soCenas)
  if not Engine.path() then return nil, T 'O motor do Auri Edits não foi encontrado.', Comum.motorAusente() end
  if #fotos == 0 then return nil, T 'Nenhuma foto selecionada', T 'Selecione as fotos na Biblioteca e tente de novo.' end
  local progresso = Comum.progresso(ui, T 'lendo o catálogo')
  local lista, porId, n = Comum.coletar(catalog, fotos, { ajustes = true, balanco = not soCenas }, progresso)
  local cancelou = progresso:isCanceled()
  progresso:done()
  if cancelou then return nil, T 'Cancelado', T 'Nenhuma foto foi alterada.' end
  if n.ancoras == 0 then
    return nil, T 'Nenhuma foto-guia no projeto', T 'Edite algumas fotos de cada cena e marque com o rótulo azul (tecla 9). Depois propague.'
  end
  if n.alvos == 0 then
    return nil, T 'Só há fotos-guia na seleção', T 'Todas as fotos selecionadas têm rótulo azul. Selecione também as que devem receber a edição.'
  end
  return { porId = porId, ancoras = n.ancoras, alvos = n.alvos,
    job = { version = 1, catalog = catalog:getPath(), photos = lista, sceneStarts = Cenas.inicios(catalog) } }
end

-- Como estão as cenas para propagar. Devolve (texto, res do motor) ou (nil, erro).
function Propagacao.cenas(dados)
  if not dados.job.sceneStarts then
    return T 'Este projeto ainda não tem as cenas marcadas, então uma foto pode usar a foto-guia de outra cena. Para separar as cenas, use Preparar.', {}
  end
  local res, erro = Comum.rodarMotor('scenes', dados.job, Comum.pastaTemporaria('auri-edits'))
  if not res then return nil, erro end
  local sem = res.scenesWithoutAnchor or 0
  return sem == 0 and T 'Todas as cenas têm foto-guia.'
    or T('%s sem foto-guia. As fotos delas usam a foto-guia mais parecida de outra cena e entram na coleção “%s”.',
      plural(sem, 'cena está', 'cenas estão'), Comum.COLECAO_REVISAO), res
end

-- fotos: as mesmas de Propagacao.ler. manter: não mexe nas corrigidas à mão.
-- Devolve { aplicadas, revisar, texto, problema } ou (nil, título, detalhe). problema = algo falhou.
function Propagacao.aplicar(catalog, fotos, dados, manter, ui)
  local job, porId = dados.job, dados.porId
  job.options = { adjustExposure = prefs.brilho > 1, applyCameraCalibration = prefs.calibrarCameras, keepManualEdits = manter,
    exposureStrength = FORCA_DO_BRILHO[prefs.brilho], reviewBelow = REVISAR_ACIMA_DE[prefs.revisar] }

  local progresso = Comum.progresso(ui, T 'comparando ' .. plural(#job.photos, 'foto', 'fotos'))
  progresso:setIndeterminate()
  local resultado, erroMotor = Comum.rodarMotor('propagate', job, Comum.pastaTemporaria('auri-edits'))
  local cancelou = progresso:isCanceled()
  progresso:done()
  if not resultado then return nil, T 'O motor não conseguiu terminar.', tostring(erroMotor) end
  if cancelou or (ui and ui.cancelado) then return nil, T 'Cancelado', T 'Nenhuma foto foi alterada.' end

  -- Aplica.
  local lista = resultado.results or {}
  progresso = Comum.progresso(ui, T 'aplicando edições')
  local aplicadas, falhas, primeiroErro = 0, 0, nil
  local revisar = {}
  local pendentes = {} -- não processadas (cancelou no meio): ficam como estão na coleção
  for _, item in ipairs(lista) do pendentes[item.id] = true end

  for j, item in ipairs(lista) do
    if progresso:isCanceled() then break end
    local alvo = porId[item.id]
    if alvo and alvo.label ~= 'blue' then
      local okApl, err = Comum.gravar(catalog, T('edição de %s', item.anchorName or T 'foto-guia'), function()
        alvo.photo:applyDevelopSettings(item.settings or {})
      end, 60)
      pendentes[item.id] = nil
      if not okApl or item.confidence ~= 'alta' then revisar[#revisar + 1] = alvo.photo end
      if okApl then
        aplicadas = aplicadas + 1
      else
        falhas = falhas + 1
        primeiroErro = primeiroErro or err
        if falhas >= 5 and aplicadas == 0 then break end
      end
    end
    progresso:setPortionComplete(j, #lista)
    if ui then ui.passo(T 'aplicando edições', j, #lista) end
  end
  cancelou = progresso:isCanceled()
  progresso:done()

  -- Fotos-guia: só o painel Calibração da própria câmera (o resto delas não muda).
  local ancorasCalibradas, ancorasFalhas = 0, 0
  for _, upd in ipairs(cancelou and {} or resultado.anchorUpdates or {}) do
    local alvo = porId[upd.id]
    if alvo and upd.settings then
      local okA, errA = Comum.gravar(catalog, T('calibração de %s', upd.name or T 'foto-guia'), function()
        alvo.photo:applyDevelopSettings(upd.settings)
      end, 60)
      if okA then ancorasCalibradas = ancorasCalibradas + 1
      else ancorasFalhas = ancorasFalhas + 1; primeiroErro = primeiroErro or errA end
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
  local okCol, erroCol = Comum.gravar(catalog, 'coleção de revisão', function()
    local col = catalog:createCollection(Comum.COLECAO_REVISAO, nil, true)
    if #sair > 0 then col:removePhotos(sair) end
    if #revisar > 0 then col:addPhotos(revisar) end
  end)

  -- Resumo
  local st = resultado.stats or {}
  local linhas = {
    plural(aplicadas, 'foto editada.', 'fotos editadas.'),
    T('Confiança alta: %d · média: %d · baixa: %d', st.alta or 0, st.media or 0, st.baixa or 0),
    T('%s de %d usadas.', plural(st.anchorsUsed or 0, 'foto-guia', 'fotos-guia'), st.anchors or 0),
  }
  if cancelou then table.insert(linhas, 1, T 'Cancelado no meio: as fotos que faltavam ficaram como estavam.') end
  local mantidas = #(resultado.kept or {})
  if mantidas > 0 then
    linhas[#linhas + 1] = plural(mantidas, 'foto corrigida à mão ficou como estava.', 'fotos corrigidas à mão ficaram como estavam.')
    if aplicadas == 0 then linhas[#linhas + 1] = T 'Para refazer essas também, desmarque “Não mexer nas que corrigi à mão”.' end
  end
  if (st.calibrated or 0) > 0 then
    linhas[#linhas + 1] = T('Painel Calibração aplicado em %s.', plural(st.calibrated, 'foto', 'fotos'))
  end
  if ancorasCalibradas > 0 then
    linhas[#linhas + 1] = plural(ancorasCalibradas, 'foto-guia recebeu', 'fotos-guia receberam') .. T ' só o painel Calibração da câmera.'
  end
  if (st.otherCamera or 0) > 0 then
    linhas[#linhas + 1] = plural(st.otherCamera, 'foto usou', 'fotos usaram') .. T ' foto-guia de outra câmera.'
  end
  if (st.otherScene or 0) > 0 then
    linhas[#linhas + 1] = plural(st.otherScene, 'foto de cena sem foto-guia usou a de outra cena.', 'fotos de cenas sem foto-guia usaram a de outra cena.')
  end
  if (st.blackAndWhiteAnchors or 0) > 0 then
    linhas[#linhas + 1] = plural(st.blackAndWhiteAnchors, 'foto-guia em preto e branco não serviu', 'fotos-guia em preto e branco não serviram') ..
      T ' de base para fotos coloridas.'
  end
  if (st.measuredByCamera or 0) > 0 and (st.measuredByLightroom or 0) == 0 then
    linhas[#linhas + 1] = T 'Dica: use Preparar logo depois da seleção, antes de editar. A medição fica bem mais precisa.'
  end
  for _, w in ipairs(resultado.warnings or {}) do linhas[#linhas + 1] = '⚠ ' .. w end
  local erros = resultado.errors or {}
  if #erros > 0 then
    linhas[#linhas + 1] = T('%s (ex.: %s: %s).', plural(#erros, 'foto não pôde ser lida', 'fotos não puderam ser lidas'),
      erros[1].name or '?', erros[1].message or '')
  end
  if falhas + ancorasFalhas > 0 then
    linhas[#linhas + 1] = T('Não consegui gravar em %s. Motivo: %s', plural(falhas + ancorasFalhas, 'foto', 'fotos'), tostring(primeiroErro))
  end
  if not okCol then
    linhas[#linhas + 1] = '⚠ ' .. T('Não consegui atualizar a coleção “%s”: %s', Comum.COLECAO_REVISAO, tostring(erroCol))
  elseif #revisar > 0 then
    linhas[#linhas + 1] = T('As fotos para revisar estão na coleção “%s”.', Comum.COLECAO_REVISAO)
  end
  local texto = table.concat(linhas, '\n')
  -- A aba Conferir mostra a última propagação, tenha sido pela janela ou pelo menu.
  prefs.ultimaPasta, prefs.ultimaQtd, prefs.ultimoTexto = (Comum.pastas or Comum.pastasDaSelecao(catalog))[1], aplicadas, texto
  return { aplicadas = aplicadas, revisar = #revisar, texto = texto,
    problema = aplicadas == 0 or cancelou or falhas + ancorasFalhas > 0 or #erros > 0 or not okCol or resultado.attention }
end

-- Menu "Propagar…": pergunta, aplica e mostra o resumo. fotos: as que recebem a edição e as fotos-guia.
function Propagacao.run(catalog, fotos)
  local dados, titulo, detalhe = Propagacao.ler(catalog, fotos)
  if not dados then LrDialogs.message(titulo, detalhe, 'info'); return end
  local cenas, erro = Propagacao.cenas(dados)
  if not cenas then LrDialogs.message(T 'O motor não conseguiu ler as cenas.', tostring(erro), 'critical'); return end
  local resp = LrDialogs.confirm(T('Propagar para %s?', plural(dados.alvos, 'foto', 'fotos')),
    T 'Cada foto recebe a edição da foto-guia mais parecida, com o brilho e o balanço de branco ajustados para ela.' .. '\n\n' .. cenas .. '\n\n' ..
    T '“Propagar” não mexe nas fotos que você corrigiu à mão. “Refazer todas” troca também a edição delas.',
    T 'Propagar', T 'Cancelar', T 'Refazer todas')
  if resp ~= 'ok' and resp ~= 'other' then return end
  local r, t, d = Propagacao.aplicar(catalog, fotos, dados, resp == 'ok')
  if r then LrDialogs.message(T 'Auri Edits: pronto', r.texto, 'info') else LrDialogs.message(t, d, 'warning') end
end

return Propagacao
