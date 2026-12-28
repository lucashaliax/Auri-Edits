--[[
Comum.lua: funções usadas por todos os passos do Auri Edits.
]]
local LrApplication = import 'LrApplication'
local LrTasks = import 'LrTasks'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrDate = import 'LrDate'
local LrDialogs = import 'LrDialogs'
local LrProgressScope = import 'LrProgressScope'

local Json = require 'Json'
local Engine = require 'Engine'
local Idioma = require 'Idioma'
local T = Idioma.T

local Comum = {}

-- As coleções do plugin. O nome segue o idioma só quando elas nascem: se o catálogo já tem uma delas, vale o nome que está lá.
local COLECOES = { COLECAO_SUGERIDAS = 'Auri Edits · Editar estas', COLECAO_REVISAO = 'Auri Edits · Revisar',
  COLECAO_INICIOS = 'Início de cena' } -- primeira foto de cada cena; o usuário corrige
for chave, nome in pairs(COLECOES) do Comum[chave] = nome end
function Comum.nomearColecoes(catalog)
  local tem = {}
  for _, c in ipairs(catalog:getChildCollections() or {}) do tem[c:getName()] = true end
  for chave, pt in pairs(COLECOES) do
    local atual, outro = T(pt), Idioma.atual() == 'en' and pt or Idioma.EN[pt]
    Comum[chave] = not tem[atual] and tem[outro] and outro or atual
  end
end

-- Ajustes que dizem se uma foto propagada foi corrigida à mão. Mesma lista de PropagatedRecord.keys (motor).
Comum.CHAVES_EDICAO = { 'ToneCurvePV2012', 'ToneCurvePV2012Red', 'ToneCurvePV2012Green', 'ToneCurvePV2012Blue',
  'Shadows2012', 'Highlights2012', 'Blacks2012', 'Whites2012', 'Contrast2012',
  'Exposure2012', 'Temperature', 'Tint', 'Texture', 'Clarity2012', 'Dehaze', 'Vibrance', 'Saturation',
  'Sharpness', 'LuminanceSmoothing', 'ColorNoiseReduction', 'GrainAmount', 'PostCropVignetteAmount',
  'ParametricShadows', 'ParametricDarks', 'ParametricLights', 'ParametricHighlights',
  'SplitToningShadowHue', 'SplitToningShadowSaturation', 'SplitToningHighlightHue', 'SplitToningHighlightSaturation',
  'SplitToningBalance', 'ColorGradeBlending', 'ColorGradeMidtoneHue', 'ColorGradeMidtoneSat', 'ColorGradeGlobalHue',
  'ColorGradeGlobalSat', 'ColorGradeShadowLum', 'ColorGradeMidtoneLum', 'ColorGradeHighlightLum', 'ColorGradeGlobalLum' }
for _, tipo in ipairs { 'Hue', 'Saturation', 'Luminance' } do
  for _, cor in ipairs { 'Red', 'Orange', 'Yellow', 'Green', 'Aqua', 'Blue', 'Purple', 'Magenta' } do
    Comum.CHAVES_EDICAO[#Comum.CHAVES_EDICAO + 1] = tipo .. 'Adjustment' .. cor
  end
end

-- 4634 -> 4.634 (4,634 em inglês)
function Comum.milhar(n) return (tostring(n):reverse():gsub('(%d%d%d)(%d)', Idioma.atual() == 'en' and '%1,%2' or '%1.%2'):reverse()) end

-- um e varios em português: a tradução é feita aqui.
function Comum.plural(n, um, varios) return tostring(n) .. ' ' .. T(n == 1 and um or varios) end

function Comum.ehAzul(raw, fmt)
  local rotulo = string.lower(tostring((fmt or {}).label or ''))
  return ((raw or {}).colorNameForLabel == 'blue') or rotulo == 'azul' or rotulo == 'blue'
end

-- Pastas das fotos selecionadas (ou da tira de filme, se nada estiver selecionado).
function Comum.pastasDaSelecao(catalog)
  local alvo = catalog:getTargetPhotos()
  local raw = #alvo > 0 and catalog:batchGetRawMetadata(alvo, { 'path' }) or {}
  local pastas, ordem = {}, {}
  for _, photo in ipairs(alvo) do
    local p = (raw[photo] or {}).path
    if p then
      local dir = LrPathUtils.parent(p)
      if dir and not pastas[dir] then pastas[dir] = true; ordem[#ordem + 1] = dir end
    end
  end
  return ordem
end

-- Fotos do projeto: todas as fotos das pastas da seleção. Assim funciona mesmo de dentro das coleções
-- do plugin. Com a janela aberta, valem as pastas dela (Comum.pastas): a seleção muda enquanto se edita.
function Comum.fotosDoProjeto(catalog)
  local ordem = Comum.pastas or Comum.pastasDaSelecao(catalog)
  local fotos, vistas, nomes = {}, {}, {}
  for _, dir in ipairs(ordem) do
    local ok, pasta = LrTasks.pcall(function() return catalog:getFolderByPath(dir) end)
    if ok and pasta then
      nomes[#nomes + 1] = pasta:getName()
      for _, photo in ipairs(pasta:getPhotos(false) or {}) do
        if not vistas[photo.localIdentifier] then vistas[photo.localIdentifier] = true; fotos[#fotos + 1] = photo end
      end
    end
  end
  if #fotos == 0 then return catalog:getTargetPhotos(), {} end
  return fotos, nomes
end

-- Só as fotos selecionadas na Biblioteca (vazio se nada estiver selecionado).
function Comum.fotosSelecionadas(catalog)
  if not catalog:getTargetPhoto() then return {} end
  return catalog:getTargetPhotos() or {}
end

-- As fotos mais as fotos-guia azuis do projeto que ficaram fora delas.
function Comum.comAncorasDoProjeto(catalog, fotos)
  local vistas, todas = {}, {}
  for _, photo in ipairs(fotos) do vistas[photo.localIdentifier] = true; todas[#todas + 1] = photo end
  local projeto = Comum.fotosDoProjeto(catalog)
  local raw = catalog:batchGetRawMetadata(projeto, { 'colorNameForLabel' })
  local fmt = catalog:batchGetFormattedMetadata(projeto, { 'label' })
  for _, photo in ipairs(projeto) do
    if not vistas[photo.localIdentifier] and Comum.ehAzul(raw[photo], fmt[photo]) then todas[#todas + 1] = photo end
  end
  return todas
end

-- Metadados formatados com o número de série da câmera, quando o Lightroom tiver esse campo.
function Comum.formatados(catalog, fotos, chaves)
  local comSerie = { 'cameraSerialNumber' }
  for _, k in ipairs(chaves) do comSerie[#comSerie + 1] = k end
  local ok, fmt = LrTasks.pcall(function() return catalog:batchGetFormattedMetadata(fotos, comSerie) end)
  if ok and fmt then return fmt end
  return catalog:batchGetFormattedMetadata(fotos, chaves)
end

-- Lê do catálogo o que o motor precisa de cada foto.
-- opcoes.ajustes: manda os ajustes das âncoras; opcoes.balanco: manda o balanço de branco e os
-- ajustes principais de todas. Rejeitadas (bandeira preta), vídeos e cópias virtuais ficam de fora
-- (opcoes.rejeitadas: aceita as rejeitadas; uma delas ainda pode marcar o início de uma cena).
function Comum.coletar(catalog, fotos, opcoes, progresso)
  opcoes = opcoes or {}
  local raw = catalog:batchGetRawMetadata(fotos, { 'path', 'colorNameForLabel', 'isVirtualCopy', 'fileFormat', 'dateTimeOriginal', 'pickStatus' })
  local fmt = Comum.formatados(catalog, fotos, { 'fileName', 'cameraModel', 'label' })
  local lista, porId = {}, {}
  local n = { ancoras = 0, alvos = 0, ignoradas = 0 }
  for i, photo in ipairs(fotos) do
    local r, m = raw[photo] or {}, fmt[photo] or {}
    if r.fileFormat == 'VIDEO' or r.isVirtualCopy or not r.path or (r.pickStatus == -1 and not opcoes.rejeitadas) then
      n.ignoradas = n.ignoradas + 1
    else
      local id = tostring(photo.localIdentifier)
      local azul = Comum.ehAzul(r, m)
      local item = {
        id = id, path = r.path, name = m.fileName, isAnchor = azul,
        -- horário e câmera como o Lightroom mostra (com correções de relógio feitas no catálogo)
        captureTime = tonumber(r.dateTimeOriginal), cameraModel = m.cameraModel,
        cameraSerial = m.cameraSerialNumber and tostring(m.cameraSerialNumber) or nil,
      }
      if opcoes.balanco or (opcoes.ajustes and azul) then
        local dev = photo:getDevelopSettings() or {}
        item.whiteBalance = dev.WhiteBalance
        item.temperature = tonumber(dev.Temperature)
        item.tint = tonumber(dev.Tint)
        if azul then
          if opcoes.ajustes then item.settings = Comum.ajustesSimples(dev) end
        else
          item.settings = {}
          for _, k in ipairs(Comum.CHAVES_EDICAO) do item.settings[k] = dev[k] end
        end
      end
      lista[#lista + 1] = item
      porId[id] = { photo = photo, label = azul and 'blue' or r.colorNameForLabel, item = item }
      if azul then n.ancoras = n.ancoras + 1 else n.alvos = n.alvos + 1 end
    end
    if i % 100 == 0 then
      if progresso then progresso:setPortionComplete(i, #fotos) end
      LrTasks.yield()
    end
  end
  return lista, porId, n
end

-- Só valores simples e curvas; o resto (máscaras, retoques) não interessa ao motor.
function Comum.ajustesSimples(s)
  local out = {}
  for k, v in pairs(s or {}) do
    local t = type(v)
    if t == 'number' or t == 'string' or t == 'boolean' then
      out[k] = v
    elseif t == 'table' and #v > 0 then
      local soNumeros = true
      for _, x in ipairs(v) do if type(x) ~= 'number' then soNumeros = false; break end end
      if soNumeros then out[k] = v end
    end
  end
  return out
end

-- Grava no catálogo. Devolve true, ou false e o motivo. Catálogo ocupado não dá erro no Lightroom:
-- ele devolve 'aborted' e não grava nada.
function Comum.gravar(catalog, titulo, fn, segundos)
  local ok, r = LrTasks.pcall(function()
    return catalog:withWriteAccessDo('Auri Edits: ' .. T(titulo), fn, { timeout = segundos or 30 })
  end)
  if ok and r == 'aborted' then return false, T 'o catálogo está ocupado. Tente de novo.' end
  return ok, not ok and tostring(r) or nil
end

function Comum.pastaTemporaria(prefixo)
  local pasta = LrPathUtils.child(LrPathUtils.getStandardFilePath('temp'),
    (prefixo or 'auri-edits') .. '-' .. tostring(math.floor(LrDate.currentTime() * 1000)))
  LrFileUtils.createAllDirectories(pasta)
  return pasta
end

-- Grava o trabalho, roda o motor e lê a resposta. Devolve (resultado, erro).
function Comum.rodarMotor(comando, job, pasta, extras)
  local jobPath = LrPathUtils.child(pasta, comando .. '-job.json')
  local outPath = LrPathUtils.child(pasta, comando .. '-result.json')
  local fh = io.open(jobPath, 'w')
  if not fh then return nil, T 'Não consegui gravar o arquivo de trabalho em ' .. pasta end
  fh:write(Json.encode(job))
  fh:close()
  local args = { comando, '--job', jobPath, '--out', outPath }
  for _, a in ipairs(extras or {}) do args[#args + 1] = a end
  local ok, log = Engine.run(args, LrPathUtils.child(pasta, comando .. '.log'))
  if not ok or LrFileUtils.exists(outPath) ~= 'file' then return nil, (log or ''):sub(1, 600) end
  local res, erro = Json.decode(LrFileUtils.readFile(outPath) or '')
  if not res then return nil, T 'Resposta do motor ilegível: ' .. tostring(erro) end
  return res
end

-- Andamento: a barra do Lightroom e, com a janela aberta, a barra dela (ui).
-- ui: { passo = function(titulo, feitas, total), escopo = barra atual, cancelado = true/nil }
function Comum.progresso(ui, titulo)
  local escopo = LrProgressScope { title = 'Auri Edits: ' .. titulo }
  if ui then ui.escopo = escopo; ui.passo(titulo) end
  return escopo
end

-- Ações curtas de um clique, fora da linha do clique (o Lightroom só deixa ler o catálogo dentro de uma tarefa).
function Comum.acao(fn)
  return function()
    LrTasks.startAsyncTask(function()
      local ok, err = LrTasks.pcall(fn)
      if not ok then LrDialogs.message(T 'Auri Edits: algo deu errado', tostring(err), 'critical') end
    end)
  end
end

-- Roda uma coisa por vez (janela e menu dividem a trava) e mostra o erro, se der. Devolve true se rodou bem.
function Comum.exclusivo(fn)
  if Comum.ocupado then
    LrDialogs.message(T 'O Auri Edits ainda está trabalhando', T 'Espere terminar ou cancele pela barra de progresso no alto do Lightroom.', 'info')
    return false
  end
  Comum.ocupado = true
  local ok, err = LrTasks.pcall(fn)
  Comum.ocupado = false
  if not ok then LrDialogs.message(T 'Auri Edits: algo deu errado', tostring(err), 'critical') end
  return ok
end

function Comum.motorAusente()
  return T 'O programa auri-engine não está na pasta "bin" do plugin. Instale o Auri Edits de novo.'
end

-- O catálogo aberto, já com o nome das coleções acertado. Chamar dentro de uma tarefa.
function Comum.catalogo()
  Idioma.descobrir()
  local catalog = LrApplication.activeCatalog()
  Comum.nomearColecoes(catalog)
  return catalog
end

return Comum
