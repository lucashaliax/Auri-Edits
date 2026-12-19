--[[
Cenas.lua: pede ao motor a divisão do casamento em cenas (por câmera) e as fotos
sugeridas para editar como âncora.
]]
local LrTasks = import 'LrTasks'

local Comum = require 'Comum'

local Cenas = {}

-- Devolve (resultado, porId, contagens) ou (nil, erro).
function Cenas.calcular(catalog, fotos, sensibilidade, progresso)
  -- ajustes só das âncoras: para avisar de curva herdada de outra âncora
  local lista, porId, n = Comum.coletar(catalog, fotos, { ajustes = true }, progresso)
  if #lista == 0 then return nil, 'Nenhuma foto encontrada.' end
  local job = { version = 1, catalog = catalog:getPath(), photos = lista,
    options = { sceneSensitivity = sensibilidade or 3 } }
  local pasta = Comum.pastaTemporaria('auri-edits-cenas')
  local res, erro = Comum.rodarMotor('scenes', job, pasta, { '--extra-cache', Comum.seedDir() })
  if not res then return nil, erro end
  return res, porId, n
end

-- Coloca as fotos sugeridas na coleção "Editar estas" (substitui o conteúdo anterior).
function Cenas.montarColecao(catalog, porId, ids)
  local fotos = {}
  for _, id in ipairs(ids or {}) do
    local p = porId[tostring(id)]
    if p then fotos[#fotos + 1] = p.photo end
  end
  local col
  local ok, err = LrTasks.pcall(function()
    catalog:withWriteAccessDo('Auri Edits: fotos sugeridas', function()
      col = catalog:createCollection(Comum.COLECAO_SUGERIDAS, nil, true)
      col:removeAllPhotos()
      if #fotos > 0 then col:addPhotos(fotos) end
    end, { timeout = 30 })
  end)
  if not ok then return nil, tostring(err) end
  return col, #fotos
end

function Cenas.colecao(catalog)
  for _, c in ipairs(catalog:getChildCollections() or {}) do
    if c:getName() == Comum.COLECAO_SUGERIDAS then return c end
  end
  return nil
end

-- Mostra uma coleção na Biblioteca (se o Lightroom permitir).
function Cenas.mostrar(catalog, col)
  if not col then return false end
  local ok = LrTasks.pcall(function() catalog:setActiveSources({ col }) end)
  return ok
end

return Cenas
