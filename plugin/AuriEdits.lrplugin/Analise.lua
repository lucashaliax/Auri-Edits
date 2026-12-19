--[[
Analise.lua: mede cada foto numa renderização do próprio Lightroom, antes da edição.

As medidas ficam guardadas e o Propagar e as sugestões usam essas medidas (mais fiéis
que a prévia gravada pela câmera). Fotos já editadas (azuis ou com balanço de branco
alterado) são puladas, porque a renderização delas já teria a edição.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrProgressScope = import 'LrProgressScope'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrExportSession = import 'LrExportSession'

local Json = require 'Json'
local Engine = require 'Engine'
local Comum = require 'Comum'
local plural = Comum.plural

local Analise = {}

-- fotos: lista de LrPhoto. soEstes: conjunto de ids (localIdentifier em texto) a medir, ou nil para todas.
-- perguntar: mostra a confirmação antes. Devolve um resumo, ou nil e uma mensagem.
function Analise.run(catalog, fotos, soEstes, perguntar)
  if not Engine.path() then return nil, 'O motor do Auri Edits não foi encontrado. ' .. Comum.motorAusente() end

  local raw = catalog:batchGetRawMetadata(fotos, { 'path', 'colorNameForLabel', 'isVirtualCopy', 'fileFormat', 'dateTimeOriginal' })
  local fmt = Comum.formatados(catalog, fotos, { 'label', 'cameraModel' })
  local candidatas, info = {}, {}
  local azuis, editadas = 0, 0
  for i, photo in ipairs(fotos) do
    local r, m = raw[photo] or {}, fmt[photo] or {}
    local id = tostring(photo.localIdentifier)
    if r.fileFormat ~= 'VIDEO' and not r.isVirtualCopy and r.path and (soEstes == nil or soEstes[id]) then
      if Comum.ehAzul(r, m) then
        azuis = azuis + 1
      else
        local dev = photo:getDevelopSettings() or {}
        local wb = dev.WhiteBalance
        if wb == nil or wb == 'As Shot' then
          candidatas[#candidatas + 1] = photo
          info[photo] = { id = id, path = r.path, captureTime = tonumber(r.dateTimeOriginal),
            cameraModel = m.cameraModel, cameraSerial = m.cameraSerialNumber and tostring(m.cameraSerialNumber) or nil }
        else
          editadas = editadas + 1
        end
      end
    end
    if i % 200 == 0 then LrTasks.yield() end
  end

  local resumo = { medidas = 0, puladasAzuis = azuis, puladasEditadas = editadas, falhas = 0 }
  if #candidatas == 0 then return resumo end

  if perguntar then
    local pulo = {}
    if azuis > 0 then pulo[#pulo + 1] = plural(azuis, 'âncora azul', 'âncoras azuis') end
    if editadas > 0 then pulo[#pulo + 1] = plural(editadas, 'foto já editada', 'fotos já editadas') end
    local detalhe = 'O Lightroom vai gerar uma prévia pequena de cada foto para o motor medir cor e luz. ' ..
      'Nada é alterado no catálogo. Leva alguns minutos.'
    if #pulo > 0 then
      detalhe = detalhe .. '\n\nSerão puladas: ' .. table.concat(pulo, ' e ') ..
        '. Elas serão medidas pela prévia da câmera, que é menos precisa.'
    end
    local resp = LrDialogs.confirm('Analisar ' .. plural(#candidatas, 'foto', 'fotos') .. '?', detalhe, 'Analisar', 'Cancelar')
    if resp ~= 'ok' then resumo.cancelado = true; return resumo end
  end

  local pasta = Comum.pastaTemporaria('auri-edits-analise')
  local renders = LrPathUtils.child(pasta, 'renders')
  LrFileUtils.createAllDirectories(renders)

  local progresso = LrProgressScope { title = 'Auri Edits: gerando prévias de ' .. plural(#candidatas, 'foto', 'fotos') }
  local sessao = LrExportSession {
    photosToExport = candidatas,
    exportSettings = {
      LR_export_destinationType = 'specificFolder',
      LR_export_destinationPathPrefix = renders,
      LR_export_useSubfolder = false,
      LR_collisionHandling = 'rename',
      LR_format = 'JPEG',
      LR_jpeg_quality = 0.8,
      LR_export_colorSpace = 'sRGB',
      LR_size_doConstrain = true,
      LR_size_doNotEnlarge = true,
      LR_size_maxWidth = 512,
      LR_size_maxHeight = 512,
      LR_size_resizeType = 'wh',
      LR_size_units = 'pixels',
      LR_size_resolution = 72,
      LR_outputSharpeningOn = false,
      LR_minimizeEmbeddedMetadata = true,
      LR_removeLocationMetadata = true,
      LR_reimportExportedPhoto = false,
      LR_renamingTokensOn = false,
      LR_includeVideoFiles = false,
      LR_useWatermark = false,
    },
  }

  local job = { version = 1, catalog = catalog:getPath(), photos = {} }
  local primeiraFalha = nil
  for _, rendition in sessao:renditions { progressScope = progresso, renderProgressPortion = 1, stopIfCanceled = true } do
    local ok, caminho = rendition:waitForRender()
    local i = info[rendition.photo]
    if ok and i then
      job.photos[#job.photos + 1] = { id = i.id, path = i.path, renderPath = caminho, isAnchor = false,
        captureTime = i.captureTime, cameraModel = i.cameraModel, cameraSerial = i.cameraSerial }
    else
      resumo.falhas = resumo.falhas + 1
      primeiraFalha = primeiraFalha or tostring(caminho)
    end
  end
  resumo.interrompida = progresso:isCanceled()
  progresso:done()
  resumo.primeiraFalha = primeiraFalha

  if #job.photos == 0 then return nil, 'Não consegui gerar as prévias. ' .. tostring(primeiraFalha) end

  progresso = LrProgressScope { title = 'Auri Edits: medindo ' .. plural(#job.photos, 'foto', 'fotos') }
  progresso:setIndeterminate()
  local res, erro = Comum.rodarMotor('analyze', job, pasta)
  progresso:done()
  LrFileUtils.delete(renders)
  if not res then return nil, 'O motor não conseguiu medir as fotos. ' .. tostring(erro) end
  resumo.medidas = res.analyzed or 0
  if res.errors and #res.errors > 0 then
    resumo.erros = #res.errors
    resumo.primeiroErro = tostring(res.errors[1].name) .. ' (' .. tostring(res.errors[1].message) .. ')'
  end
  return resumo
end

function Analise.texto(r)
  local linhas = { plural(r.medidas or 0, 'foto medida', 'fotos medidas') .. '.' }
  if r.interrompida then linhas[#linhas + 1] = 'Análise interrompida: rode de novo para medir o resto.' end
  if (r.falhas or 0) > 0 then linhas[#linhas + 1] = plural(r.falhas, 'prévia falhou', 'prévias falharam') .. ': ' .. tostring(r.primeiraFalha) end
  if (r.erros or 0) > 0 then linhas[#linhas + 1] = plural(r.erros, 'foto não pôde', 'fotos não puderam') .. ' ser medida(s): ' .. r.primeiroErro end
  return table.concat(linhas, '\n')
end

return Analise
