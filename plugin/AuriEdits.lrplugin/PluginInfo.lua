--[[ Seção do Auri Edits no Gerenciador de Plug-ins. ]]
local LrView = import 'LrView'
local LrTasks = import 'LrTasks'
local LrShell = import 'LrShell'
local LrFileUtils = import 'LrFileUtils'
local Engine = require 'Engine'
local T = require('Idioma').T

return {
  sectionsForTopOfDialog = function(f, propertyTable)
    local motor = Engine.path()
    propertyTable.versaoMotor = motor and T 'verificando…' or T 'não encontrado'
    if motor then
      LrTasks.startAsyncTask(function()
        propertyTable.versaoMotor = Engine.version() or T 'não respondeu'
      end)
    end
    local bind = LrView.bind
    return {
      {
        title = 'Auri Edits',
        f:row {
          f:static_text { title = T 'Motor:', width_in_chars = 14 },
          f:static_text { title = bind { key = 'versaoMotor', object = propertyTable }, fill_horizontal = 1 },
        },
        f:row {
          f:static_text { title = T 'Local do motor:', width_in_chars = 14 },
          f:static_text { title = motor or T 'O programa auri-engine não está na pasta "bin" do plugin. Instale o Auri Edits de novo.',
            fill_horizontal = 1, truncation = 'middle', width_in_chars = 50 },
        },
        f:row {
          f:static_text { title = T 'Calibração:', width_in_chars = 14 },
          f:static_text { title = Engine.pastaCalibracao(), fill_horizontal = 1, truncation = 'middle', width_in_chars = 50 },
          f:push_button {
            title = T 'Abrir pasta',
            action = function()
              local d = Engine.pastaCalibracao()
              if LrFileUtils.exists(d) then LrShell.revealInShell(d) end
            end,
          },
        },
        f:static_text {
          title = T 'Uso: Biblioteca > Extras de plug-in > Auri Edits… · 1. Preparar logo depois da seleção · 2. Editar as fotos separadas e marcar de azul · 3. Propagar · 4. Conferir.',
          width_in_chars = 70, height_in_lines = 2,
        },
        f:static_text { title = T 'Desenvolvido para Auri Memórias por Lucas Haliax.' },
      },
    }
  end,
}
