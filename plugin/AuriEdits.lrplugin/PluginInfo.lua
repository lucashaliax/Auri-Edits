--[[ Seção do Auri Edits no Gerenciador de Plug-ins. ]]
local LrView = import 'LrView'
local LrTasks = import 'LrTasks'
local LrShell = import 'LrShell'
local LrFileUtils = import 'LrFileUtils'
local Engine = require 'Engine'

return {
  sectionsForTopOfDialog = function(f, propertyTable)
    local motor = Engine.path()
    propertyTable.versaoMotor = motor and 'verificando…' or 'não encontrado'
    if motor then
      LrTasks.startAsyncTask(function()
        propertyTable.versaoMotor = Engine.version() or 'não respondeu'
      end)
    end
    local bind = LrView.bind
    return {
      {
        title = 'Auri Edits',
        f:row {
          f:static_text { title = 'Motor:', width_in_chars = 14 },
          f:static_text { title = bind { key = 'versaoMotor', object = propertyTable }, fill_horizontal = 1 },
        },
        f:row {
          f:static_text { title = 'Local do motor:', width_in_chars = 14 },
          f:static_text { title = motor or 'Não encontrado: reinstale o plugin (o motor fica na pasta bin).',
            fill_horizontal = 1, truncation = 'middle', width_in_chars = 50 },
        },
        f:row {
          f:static_text { title = 'Calibração:', width_in_chars = 14 },
          f:static_text { title = Engine.pastaCalibracao(), fill_horizontal = 1, truncation = 'middle', width_in_chars = 50 },
          f:push_button {
            title = 'Abrir pasta',
            action = function()
              local d = Engine.pastaCalibracao()
              if LrFileUtils.exists(d) then LrShell.revealInShell(d) end
            end,
          },
        },
        f:static_text {
          title = 'Uso: Biblioteca > Extras de plug-in > Auri Edits… · 1. Preparar logo depois da seleção · 2. Editar as fotos separadas e marcar de azul · 3. Propagar · 4. Conferir.',
          width_in_chars = 70, height_in_lines = 2,
        },
      },
    }
  end,
}
