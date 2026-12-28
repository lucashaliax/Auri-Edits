--[[
Guia.lua: a primeira abertura. Página 1: idioma e aparência; páginas 2 a 6: como usar. Cada página é uma imagem inteira (bv…).
]]
local LrDialogs = import 'LrDialogs'
local LrBinding = import 'LrBinding'
local LrPrefs = import 'LrPrefs'

local Comum = require 'Comum'
local J = require 'Janela'

local prefs = LrPrefs.prefsForPlugin()
local ULTIMA = 6

local Guia = {}

-- Mostra uma janela com o tema atual. Devolve true se é para abrir outra vez (o tema mudou).
local function mostrar(context, pagina)
  local p = LrBinding.makePropertyTable(context)
  local controle, outra
  J.preparar(prefs.aparencia)
  local escolhida = 1
  for i, nome in ipairs(J.APARENCIAS) do if nome == prefs.aparencia then escolhida = i end end

  local function pintar() p.fundo = J.arquivo(p.pagina == 1 and 'bv1-' .. escolhida or 'bv' .. p.pagina) end
  local function fechar() if controle then controle.close() end end
  local function ir(n) return function() p.pagina = n; pintar() end end
  local function lingua(l) return function() prefs.idioma = l; pintar() end end
  local function cara(i)
    return Comum.acao(function()
      prefs.aparencia, escolhida = J.APARENCIAS[i], i
      -- A cor do fundo da janela é a da abertura: se o tema muda, ela reabre.
      if J.temaDe(prefs.aparencia) ~= J.tema() then outra = true; fechar() else pintar() end
    end)
  end
  p.pagina = pagina
  pintar()

  local cliques = { {
    { 23, 207, 163, 26, 'Português', lingua 'pt' }, { 186, 207, 163, 26, 'English', lingua 'en' },
    { 24, 287, 108, 26, 'Sistema', cara(1) }, { 132, 287, 108, 26, 'Claro', cara(2) }, { 240, 287, 108, 26, 'Grafite', cara(3) },
    J.botao(264, 88, 'Continuar', ir(2)),
  } }
  for n = 2, ULTIMA do
    cliques[n] = { J.botao(190, 66, 'Voltar', ir(n - 1)), J.botao(264, 88, n == ULTIMA and 'Começar' or 'Continuar', n == ULTIMA and fechar or ir(n + 1)) }
    if n < ULTIMA then table.insert(cliques[n], 1, J.botao(20, 66, 'Pular', fechar)) end
  end

  LrDialogs.presentFloatingDialog(_PLUGIN, {
    title = 'Auri Edits', contents = J.montarGuia(p, cliques), background_color = J.FUNDO, blockTask = true,
    save_frame = 'auriJanela' .. J.ALT, -- abre no lugar da janela principal
    onShow = function(t) controle = t; Comum.janela = t end,
    windowWillClose = function() Comum.janela = nil end,
  })
  Comum.janela = nil
  return outra
end

-- Volta quando a janela fecha. Fechar no meio também conta como visto (dá para rever em Preferências).
function Guia.abrir(context, pagina)
  repeat local outra = mostrar(context, pagina or 1) until not outra
  prefs.guiaVisto = true
end

return Guia
