--[[
Calibrar.lua: prepara a calibração de uma câmera para o app Auri Edits.

1. O motor procura pares de fotos tiradas quase ao mesmo tempo pela câmera de referência
   (EOS R) e pela câmera escolhida.
2. O plugin exporta as duas fotos de cada par como estão (com a edição de cada uma) para
   Application Support/Auri Edits/calibracao/<câmera>/rodada-N, junto com pares.json.
3. O app mede a diferença de cor que sobra e propõe a calibração. Nada é alterado no catálogo.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrProgressScope = import 'LrProgressScope'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrExportSession = import 'LrExportSession'
local LrPrefs = import 'LrPrefs'
local LrDate = import 'LrDate'

local Json = require 'Json'
local Engine = require 'Engine'
local Comum = require 'Comum'
local plural = Comum.plural

local Calibrar = {}
local MAX_PARES = 6

function Calibrar.nomeSeguro(modelo)
  return (tostring(modelo):gsub('[^%w]+', '-'))
end

function Calibrar.biblioteca()
  local p = LrPathUtils.child(Engine.supportDir(), 'cameras.json')
  if LrFileUtils.exists(p) ~= 'file' then return nil end
  local lib = Json.decode(LrFileUtils.readFile(p) or '')
  if type(lib) ~= 'table' or type(lib.cameras) ~= 'table' then return nil end
  return lib
end

-- Modelo sem o número de série que as cenas acrescentam ("Canon EOS R8 #123").
function Calibrar.modeloBase(nome)
  return (tostring(nome or ''):gsub('%s+#.*$', ''))
end

-- Câmeras do casamento que não estão na biblioteca (para o aviso do painel).
function Calibrar.camerasForaDaBiblioteca(nomes)
  local lib = Calibrar.biblioteca()
  local conhecidas = {}
  for _, c in ipairs((lib or {}).cameras or {}) do conhecidas[c.model] = true end
  local fora, vistas = {}, {}
  for _, n in ipairs(nomes) do
    local m = Calibrar.modeloBase(n)
    if m ~= '' and not vistas[m] then
      vistas[m] = true
      if lib and not conhecidas[m] then fora[#fora + 1] = m end
    end
  end
  table.sort(fora)
  return fora
end

-- O que já está aplicado nas fotos da câmera (a calibração da biblioteca, se o Propagar usou).
local function valoresAplicados(modelo)
  local zero = { temperatureScale = 1, tintOffset = 0, adjustments = {} }
  local prefs = LrPrefs.prefsForPlugin()
  if prefs.calibrarCameras == false then return zero end
  for _, c in ipairs((Calibrar.biblioteca() or {}).cameras or {}) do
    if c.model == modelo and c.enabled ~= false and not c.isReference then
      return { temperatureScale = tonumber(c.temperatureScale) or 1, tintOffset = tonumber(c.tintOffset) or 0,
        adjustments = type(c.adjustments) == 'table' and c.adjustments or {} }
    end
  end
  return zero
end

local function proximaRodada(pastaModelo)
  local n = 0
  if LrFileUtils.exists(pastaModelo) == 'directory' then
    for caminho in LrFileUtils.directoryEntries(pastaModelo) do
      local k = tonumber(LrPathUtils.leafName(caminho):match('^rodada%-(%d+)$'))
      if k and k > n then n = k end
    end
  end
  return n + 1
end

local function escolherModelo(modelos, referencia)
  return LrFunctionContext.callWithContext('auriCalibrar', function(context)
    local f = LrView.osFactory()
    local p = LrBinding.makePropertyTable(context)
    local itens = {}
    p.modelo = modelos[1].model
    for i = #modelos, 1, -1 do
      if not modelos[i].inLibrary then p.modelo = modelos[i].model end
    end
    for _, m in ipairs(modelos) do
      itens[#itens + 1] = {
        title = string.format('%s · %s%s', m.model, plural(#m.pairs, 'par', 'pares'),
          m.inLibrary and ' · já calibrada (conferir)' or ' · ainda sem calibração'),
        value = m.model,
      }
    end
    local r = LrDialogs.presentModalDialog {
      title = 'Auri Edits: calibrar câmera',
      contents = f:column {
        bind_to_object = p, spacing = f:control_spacing(),
        f:static_text { title = 'Calibrar câmera', font = '<system/bold>' },
        f:static_text {
          title = string.format('O plugin procurou fotos tiradas quase ao mesmo tempo pela %s (referência) e por outra câmera. ' ..
            'Ele exporta até %d desses pares como estão, com a edição de cada foto, e o app Auri Edits mede a diferença de cor ' ..
            'e propõe a correção. Nada é alterado no catálogo.', referencia, MAX_PARES),
          width_in_chars = 60, height_in_lines = 4,
        },
        f:row {
          f:static_text { title = 'Câmera:' },
          f:popup_menu { value = LrView.bind 'modelo', items = itens, width_in_chars = 44 },
        },
        f:static_text {
          title = 'Use depois de propagar: as fotos dos pares precisam estar editadas (âncoras ou propagadas).',
          width_in_chars = 60, height_in_lines = 2,
        },
      },
      actionVerb = 'Gerar pares',
    }
    if r ~= 'ok' then return nil end
    for _, m in ipairs(modelos) do if m.model == p.modelo then return m end end
    return nil
  end)
end

local function exportar(fotos, pasta, progresso)
  local sessao = LrExportSession {
    photosToExport = fotos,
    exportSettings = {
      LR_export_destinationType = 'specificFolder',
      LR_export_destinationPathPrefix = pasta,
      LR_export_useSubfolder = false,
      LR_collisionHandling = 'rename',
      LR_format = 'JPEG',
      LR_jpeg_quality = 0.85,
      LR_export_colorSpace = 'sRGB',
      LR_size_doConstrain = true,
      LR_size_doNotEnlarge = true,
      LR_size_maxWidth = 1200,
      LR_size_maxHeight = 1200,
      LR_size_resizeType = 'wh',
      LR_size_units = 'pixels',
      LR_size_resolution = 72,
      LR_outputSharpeningOn = false,
      LR_minimizeEmbeddedMetadata = false,
      LR_removeLocationMetadata = true,
      LR_reimportExportedPhoto = false,
      LR_renamingTokensOn = false,
      LR_includeVideoFiles = false,
      LR_useWatermark = false,
    },
  }
  local caminhos, falhas = {}, 0
  for _, rendition in sessao:renditions { progressScope = progresso, renderProgressPortion = 1, stopIfCanceled = true } do
    local ok, caminho = rendition:waitForRender()
    if ok then caminhos[rendition.photo] = caminho else falhas = falhas + 1 end
  end
  return caminhos, falhas
end

local function gerar(catalog, porId, modelo, referencia)
  local escolhidos, pb, semEdicao = {}, 0, 0
  for _, par in ipairs(modelo.pairs or {}) do
    if #escolhidos >= MAX_PARES then break end
    local r, n = porId[tostring(par.refId)], porId[tostring(par.newId)]
    if r and n then
      local dr, dn = r.photo:getDevelopSettings() or {}, n.photo:getDevelopSettings() or {}
      if dr.ConvertToGrayscale or dn.ConvertToGrayscale then
        pb = pb + 1
      elseif dr.WhiteBalance == 'As Shot' or dn.WhiteBalance == 'As Shot' then
        semEdicao = semEdicao + 1
      else
        escolhidos[#escolhidos + 1] = { par = par, ref = r, new = n }
      end
    end
  end
  if #escolhidos == 0 then
    local motivo = 'Nenhum par serviu.'
    if semEdicao > 0 then motivo = motivo .. ' ' .. plural(semEdicao, 'par ainda não está editado', 'pares ainda não estão editados') .. ': propague o casamento antes de calibrar.' end
    if pb > 0 then motivo = motivo .. ' ' .. plural(pb, 'par está', 'pares estão') .. ' em preto e branco.' end
    LrDialogs.message('Auri Edits: calibrar câmera', motivo, 'info')
    return
  end

  local pastaModelo = LrPathUtils.child(LrPathUtils.child(Engine.supportDir(), 'calibracao'), Calibrar.nomeSeguro(modelo.model))
  local rodada = proximaRodada(pastaModelo)
  local pasta = LrPathUtils.child(pastaModelo, 'rodada-' .. rodada)
  LrFileUtils.createAllDirectories(pasta)

  local fotos = {}
  for _, e in ipairs(escolhidos) do fotos[#fotos + 1] = e.ref.photo; fotos[#fotos + 1] = e.new.photo end
  local progresso = LrProgressScope { title = 'Auri Edits: exportando ' .. plural(#escolhidos, 'par', 'pares') .. ' para calibrar' }
  local caminhos, falhas = exportar(fotos, pasta, progresso)
  local cancelado = progresso:isCanceled()
  progresso:done()
  if cancelado then LrFileUtils.delete(pasta); return end

  local pares = {}
  for _, e in ipairs(escolhidos) do
    local cr, cn = caminhos[e.ref.photo], caminhos[e.new.photo]
    if cr and cn then
      pares[#pares + 1] = {
        ref = { name = e.ref.item.name, path = e.ref.item.path, render = LrPathUtils.leafName(cr) },
        new = { name = e.new.item.name, path = e.new.item.path, render = LrPathUtils.leafName(cn) },
        seconds = e.par.seconds,
      }
    end
  end
  if #pares == 0 then
    LrFileUtils.delete(pasta)
    LrDialogs.message('Auri Edits: calibrar câmera', 'O Lightroom não conseguiu exportar os pares (' .. falhas .. ' falhas).', 'critical')
    return
  end

  local info = {
    version = 1, model = modelo.model, reference = referencia, round = rodada,
    date = LrDate.timeToW3CDate(LrDate.currentTime()), catalog = catalog:getPath(),
    applied = valoresAplicados(modelo.model), pairs = pares,
  }
  local fh = io.open(LrPathUtils.child(pasta, 'pares.json'), 'w')
  if not fh then
    LrDialogs.message('Auri Edits: calibrar câmera', 'Não consegui gravar os pares em ' .. pasta, 'critical')
    return
  end
  fh:write(Json.encode(info))
  fh:close()

  local abriu = LrTasks.execute('/usr/bin/open "auriedits://calibracao/' .. Calibrar.nomeSeguro(modelo.model) .. '"') == 0
  local texto = string.format('%s da %s %s prontos (rodada %d).', plural(#pares, 'par', 'pares'), modelo.model,
    #pares == 1 and 'está' or 'estão', rodada)
  if abriu then
    texto = texto .. ' O app Auri Edits abriu na tela Calibração: confira a proposta e aprove por lá.'
  else
    texto = texto .. ' Abra o app Auri Edits e vá em Calibração para ver a proposta.'
  end
  if pb + semEdicao > 0 then
    texto = texto .. '\n\n' .. plural(pb + semEdicao, 'par foi pulado', 'pares foram pulados') .. ' (preto e branco ou sem edição).'
  end
  LrDialogs.message('Auri Edits: calibrar câmera', texto, 'info')
end

function Calibrar.run(catalog, fotos)
  if not Engine.path() then
    LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
    return
  end
  local prog = LrProgressScope { title = 'Auri Edits: procurando pares para calibrar' }
  prog:setIndeterminate()
  local lista, porId = Comum.coletar(catalog, fotos, {}, prog)
  local res, erro
  if #lista > 0 then
    res, erro = Comum.rodarMotor('calib-pairs', { version = 1, catalog = catalog:getPath(), photos = lista },
      Comum.pastaTemporaria('auri-edits-calibrar'))
  end
  prog:done()
  if #lista == 0 then
    LrDialogs.message('Auri Edits: calibrar câmera', 'Nenhuma foto encontrada. Abra a pasta do casamento na Biblioteca.', 'info')
    return
  end
  if not res then
    LrDialogs.message('Auri Edits: o motor não respondeu', tostring(erro), 'critical')
    return
  end

  local modelos = {}
  for _, m in ipairs(res.models or {}) do
    if type(m.pairs) == 'table' and #m.pairs > 0 then modelos[#modelos + 1] = m end
  end
  if #modelos == 0 then
    local linhas = { string.format('Não encontrei fotos da %s e de outra câmera tiradas com menos de 30 segundos de diferença.',
      tostring(res.reference or 'câmera de referência')) }
    for _, w in ipairs(res.warnings or {}) do linhas[#linhas + 1] = w end
    linhas[#linhas + 1] = 'Para calibrar, as duas câmeras precisam ter fotografado os mesmos momentos (o horário certo no Lightroom ajuda).'
    LrDialogs.message('Auri Edits: nenhum par encontrado', table.concat(linhas, '\n\n'), 'info')
    return
  end

  local escolhido = escolherModelo(modelos, res.reference or 'câmera de referência')
  if escolhido then gerar(catalog, porId, escolhido, res.reference or 'Canon EOS R') end
end

return Calibrar
