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
          f:static_text { title = motor or 'Instale o app Auri Edits ou coloque auri-engine na pasta bin do plugin.',
            fill_horizontal = 1, truncation = 'middle', width_in_chars = 50 },
        },
        f:row {
          f:static_text { title = 'Dados:', width_in_chars = 14 },
          f:static_text { title = Engine.supportDir(), fill_horizontal = 1, truncation = 'middle', width_in_chars = 50 },
          f:push_button {
            title = 'Abrir pasta',
            action = function()
              local d = Engine.supportDir()
              if LrFileUtils.exists(d) then LrShell.revealInShell(d) end
            end,
          },
        },
        f:static_text {
          title = 'Uso: edite algumas fotos de cada momento, marque com rótulo azul, selecione o casamento inteiro e use Biblioteca > Extras de plug-in > Propagar edições das âncoras.',
          width_in_chars = 70, height_in_lines = 2,
        },
      },
    }
  end,
}
