--[[
Analisar.lua (menu): mede as fotos selecionadas antes da edição. O painel do Auri Edits
faz o mesmo no passo 1, junto com a sugestão de âncoras.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local Comum = require 'Comum'
local Analise = require 'Analise'

LrTasks.startAsyncTask(function()
  local ok, err = LrTasks.pcall(function()
    local catalog = Comum.catalogo()
    local fotos = catalog:getTargetPhotos()
    if #fotos == 0 then
      LrDialogs.message('Nenhuma foto selecionada', 'Selecione as fotos do casamento na Biblioteca e tente de novo.', 'info')
      return
    end
    local r, erro = Analise.run(catalog, fotos, nil, true)
    if not r then LrDialogs.message('Auri Edits', erro, 'critical'); return end
    if r.cancelado then return end
    if (r.medidas or 0) == 0 and (r.falhas or 0) == 0 then
      LrDialogs.message('Nada para analisar',
        'Todas as fotos selecionadas já estão editadas ou são âncoras azuis. Rode este passo logo depois da seleção, antes de editar.', 'info')
      return
    end
    LrDialogs.message('Auri Edits: análise pronta', Analise.texto(r) ..
      '\n\nAgora edite as âncoras, marque com rótulo azul e use "Propagar edições das âncoras".', 'info')
  end)
  if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
end)
