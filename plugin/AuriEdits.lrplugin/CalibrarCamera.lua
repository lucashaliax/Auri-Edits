--[[
CalibrarCamera.lua (menu): prepara os pares para calibrar uma câmera no app Auri Edits.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local Comum = require 'Comum'
local Calibrar = require 'Calibrar'

LrTasks.startAsyncTask(function()
  local ok, err = LrTasks.pcall(function()
    local catalog = Comum.catalogo()
    local fotos = Comum.fotosDoCasamento(catalog)
    if #fotos == 0 then
      LrDialogs.message('Auri Edits', 'Selecione uma foto do casamento na Biblioteca e tente de novo.', 'info')
      return
    end
    Calibrar.run(catalog, fotos)
  end)
  if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
end)
