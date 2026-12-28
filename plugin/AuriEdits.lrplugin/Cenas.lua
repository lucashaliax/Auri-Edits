--[[
Cenas.lua: pede ao motor a divisão do projeto em cenas (por câmera) e as fotos
sugeridas para editar como foto-guia (âncora).
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrApplicationView = import 'LrApplicationView'

local Comum = require 'Comum'
local T = require('Idioma').T

local Cenas = {}

local function acharColecao(catalog, nome)
  for _, c in ipairs(catalog:getChildCollections() or {}) do
    if c:getName() == nome then return c end
  end
  return nil
end

-- As fotos do projeto que estão numa coleção do plugin. Devolve a lista e a coleção.
-- projeto (opcional): fotos do projeto, se quem chama já tem.
function Cenas.naColecao(catalog, nome, projeto)
  local col = acharColecao(catalog, nome)
  if not col then return {}, nil end
  local doProjeto = {}
  for _, photo in ipairs(projeto or (Comum.fotosDoProjeto(catalog))) do doProjeto[photo.localIdentifier] = true end
  local fotos = {}
  for _, photo in ipairs(col:getPhotos() or {}) do
    if doProjeto[photo.localIdentifier] then fotos[#fotos + 1] = photo end
  end
  return fotos, col
end

-- As fotos do projeto que estão na coleção "Início de cena", do jeito que o motor lê (nil se não houver).
function Cenas.inicios(catalog)
  local fotos = Cenas.naColecao(catalog, Comum.COLECAO_INICIOS)
  if #fotos == 0 then return nil end
  local lista = Comum.coletar(catalog, fotos, { rejeitadas = true })
  return #lista > 0 and lista or nil
end

-- Tira (ou devolve) as marcas de início de cena deste projeto. As fotos não mudam.
function Cenas.mudarInicios(catalog, fotos, por)
  local ok, erro = Comum.gravar(catalog, 'início de cena', function()
    local col = catalog:createCollection(Comum.COLECAO_INICIOS, nil, true)
    if por then col:addPhotos(fotos) else col:removePhotos(fotos) end
  end)
  if not ok then error(T('Não consegui mudar a coleção “%s”: %s', Comum.COLECAO_INICIOS, erro), 0) end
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
  return Comum.gravar(catalog, 'início de cena', function()
    catalog:createCollection(Comum.COLECAO_INICIOS, nil, true):addPhotos(fotos)
  end)
end

-- Devolve (resultado, porId, contagens) ou (nil, erro).
function Cenas.calcular(catalog, fotos, sensibilidade, progresso)
  -- ajustes só das âncoras: para avisar de curva herdada de outra âncora
  local lista, porId, n = Comum.coletar(catalog, fotos, { ajustes = true }, progresso)
  if #lista == 0 then return nil, T 'Nenhuma foto encontrada.' end
  local job = { version = 1, catalog = catalog:getPath(), photos = lista, sceneStarts = Cenas.inicios(catalog),
    options = { sceneSensitivity = sensibilidade or 3 } }
  local pasta = Comum.pastaTemporaria('auri-edits-cenas')
  local res, erro = Comum.rodarMotor('scenes', job, pasta)
  if not res then return nil, T 'O motor não respondeu: ' .. tostring(erro) end
  return res, porId, n
end

-- Coloca as fotos sugeridas na coleção "Editar estas". escopo: as fotos analisadas. Só elas saem da
-- coleção antes de entrar as novas; as sugestões de outros projetos (ou do resto deste) ficam.
-- Devolve quantas entraram, ou nil e o erro.
function Cenas.montarColecao(catalog, porId, ids, escopo)
  local fotos = {}
  for _, id in ipairs(ids or {}) do
    local p = porId[tostring(id)]
    if p then fotos[#fotos + 1] = p.photo end
  end
  local ok, erro = Comum.gravar(catalog, 'fotos sugeridas', function()
    local col = catalog:createCollection(Comum.COLECAO_SUGERIDAS, nil, true)
    if #escopo > 0 then col:removePhotos(escopo) end
    if #fotos > 0 then col:addPhotos(fotos) end
  end)
  if not ok then return nil, erro end
  return #fotos
end

-- Abre uma coleção do plugin no módulo pedido ('library' ou 'develop'), na primeira foto do projeto.
-- Devolve quantas fotos do projeto há nela (0 = não abriu nada).
function Cenas.abrir(catalog, nome, modulo)
  local fotos, col = Cenas.naColecao(catalog, nome)
  if #fotos == 0 then return 0 end
  local raw = catalog:batchGetRawMetadata(fotos, { 'dateTimeOriginal' })
  local primeira, hora = fotos[1], math.huge
  for _, photo in ipairs(fotos) do
    local h = tonumber((raw[photo] or {}).dateTimeOriginal) or math.huge
    if h < hora then primeira, hora = photo, h end
  end
  local ok = LrTasks.pcall(function()
    catalog:setActiveSources({ col })
    LrTasks.sleep(0.3) -- a seleção só pega depois que a tira de filme troca
    catalog:setSelectedPhotos(primeira, {})
    LrApplicationView.switchToModule(modulo)
  end)
  if not ok then LrDialogs.message('Auri Edits', T('Abra a coleção “%s” no painel Coleções.', nome), 'info') end
  return #fotos
end

return Cenas
