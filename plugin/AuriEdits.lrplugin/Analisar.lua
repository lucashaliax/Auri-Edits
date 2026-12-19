--[[
Analisar.lua (menu): mede as fotos do projeto antes da edição e sugere as âncoras,
igual ao passo 1 da janela do Auri Edits.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local Comum = require 'Comum'
local Engine = require 'Engine'
local Passos = require 'Passos'

LrTasks.startAsyncTask(function()
  local ok, err = LrTasks.pcall(function()
    if not Engine.path() then
      LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
      return
    end
    local catalog = Comum.catalogo()
    local fotos = Comum.fotosDoProjeto(catalog)
    if #fotos == 0 then
      LrDialogs.message('Nenhuma foto', 'Selecione uma foto do projeto na Biblioteca e tente de novo.', 'info')
      return
    end
    local texto, okA = Passos.analisar(catalog, fotos)
    if okA then
      LrDialogs.message('Auri Edits: análise pronta', texto ..
        '\n\nAgora edite as fotos sugeridas, marque com rótulo azul e use Propagar.', 'info')
    else
      LrDialogs.message('Auri Edits', texto, 'warning')
    end
  end)
  if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
end)
