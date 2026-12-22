--[[
Cenas.lua: pede ao motor a divisão do projeto em cenas (por câmera) e as fotos
sugeridas para editar como âncora.
]]
local LrTasks = import 'LrTasks'

local Comum = require 'Comum'

local Cenas = {}

local function acharColecao(catalog, nome)
  for _, c in ipairs(catalog:getChildCollections() or {}) do
    if c:getName() == nome then return c end
  end
  return nil
end

-- As fotos do projeto que estão na coleção "Início de cena", do jeito que o motor lê (nil se não houver).
function Cenas.inicios(catalog)
  local col = acharColecao(catalog, Comum.COLECAO_INICIOS)
  if not col then return nil end
  local doProjeto = {}
  for _, photo in ipairs((Comum.fotosDoProjeto(catalog))) do doProjeto[photo.localIdentifier] = true end
  local fotos = {}
  for _, photo in ipairs(col:getPhotos() or {}) do
    if doProjeto[photo.localIdentifier] then fotos[#fotos + 1] = photo end
  end
  if #fotos == 0 then return nil end
  local lista = Comum.coletar(catalog, fotos, { rejeitadas = true })
  return #lista > 0 and lista or nil
end

-- Primeira análise do projeto: põe na coleção "Início de cena" a primeira foto de cada cena achada pelo motor.
-- Só acrescenta. Quem chama confere antes que o projeto ainda não tem marcas.
function Cenas.marcarInicios(catalog, porId, cenas)
  local fotos = {}
  for _, c in ipairs(cenas or {}) do
    local p = porId[tostring((c.photoIds or {})[1])]
    if p then fotos[#fotos + 1] = p.photo end
  end
  if #fotos == 0 then return true end
  local ok, r = LrTasks.pcall(function()
    return catalog:withWriteAccessDo('Auri Edits: início de cena', function()
      catalog:createCollection(Comum.COLECAO_INICIOS, nil, true):addPhotos(fotos)
    end, { timeout = 30 })
  end)
  return ok and r ~= 'aborted', tostring(r)
end

-- Devolve (resultado, porId, contagens) ou (nil, erro).
function Cenas.calcular(catalog, fotos, sensibilidade, progresso)
  -- ajustes só das âncoras: para avisar de curva herdada de outra âncora
  local lista, porId, n = Comum.coletar(catalog, fotos, { ajustes = true }, progresso)
  if #lista == 0 then return nil, 'Nenhuma foto encontrada.' end
  local job = { version = 1, catalog = catalog:getPath(), photos = lista, sceneStarts = Cenas.inicios(catalog),
    options = { sceneSensitivity = sensibilidade or 3 } }
  local pasta = Comum.pastaTemporaria('auri-edits-cenas')
  local res, erro = Comum.rodarMotor('scenes', job, pasta)
  if not res then return nil, erro end
  return res, porId, n
end

-- Coloca as fotos sugeridas na coleção "Editar estas" (substitui o conteúdo anterior).
-- escopo (opcional): lista de fotos analisadas. Só elas saem da coleção antes de entrar as novas
-- sugestões; as sugestões de outras partes do projeto ficam.
function Cenas.montarColecao(catalog, porId, ids, escopo)
  local fotos = {}
  for _, id in ipairs(ids or {}) do
    local p = porId[tostring(id)]
    if p then fotos[#fotos + 1] = p.photo end
  end
  local col
  local ok, err = LrTasks.pcall(function()
    catalog:withWriteAccessDo('Auri Edits: fotos sugeridas', function()
      col = catalog:createCollection(Comum.COLECAO_SUGERIDAS, nil, true)
      if escopo then
        if #escopo > 0 then col:removePhotos(escopo) end
      else
        col:removeAllPhotos()
      end
      if #fotos > 0 then col:addPhotos(fotos) end
    end, { timeout = 30 })
  end)
  if not ok then return nil, tostring(err) end
  return col, #fotos
end

function Cenas.colecao(catalog)
  return acharColecao(catalog, Comum.COLECAO_SUGERIDAS)
end

-- Mostra uma coleção na Biblioteca (se o Lightroom permitir).
function Cenas.mostrar(catalog, col)
  if not col then return false end
  local ok = LrTasks.pcall(function() catalog:setActiveSources({ col }) end)
  return ok
end

return Cenas
