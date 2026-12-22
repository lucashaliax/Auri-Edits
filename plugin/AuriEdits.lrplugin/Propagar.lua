--[[
Propagar.lua (menu): aplica as edições das fotos-guia azuis nas fotos selecionadas.
]]
local LrTasks = import 'LrTasks'
local Comum = require 'Comum'
local Propagacao = require 'Propagacao'

LrTasks.startAsyncTask(function()
  Comum.exclusivo(function()
    local catalog = Comum.catalogo()
    -- Só as selecionadas recebem edição, mas todas as fotos-guia do projeto contam.
    Propagacao.run(catalog, Comum.comAncorasDoProjeto(catalog, catalog:getTargetPhotos()))
  end)
end)
