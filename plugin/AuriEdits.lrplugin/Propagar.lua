--[[
Propagar.lua (menu): aplica as edições das âncoras azuis nas fotos do projeto.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local Comum = require 'Comum'
local Propagacao = require 'Propagacao'

LrTasks.startAsyncTask(function()
  local ok, err = LrTasks.pcall(function()
    local catalog = Comum.catalogo()
    -- Só as selecionadas recebem edição, mas todas as âncoras do projeto contam.
    Propagacao.run(catalog, Comum.comAncorasDoProjeto(catalog, catalog:getTargetPhotos()))
  end)
  if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
end)
