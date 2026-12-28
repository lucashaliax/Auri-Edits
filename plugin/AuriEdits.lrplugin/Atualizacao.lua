--[[
Atualizacao.lua: avisa quando há versão nova no GitHub. Só pergunta qual é a última; não manda nada sobre a pessoa ou as fotos.
]]
local LrHttp = import 'LrHttp'
local LrDate = import 'LrDate'
local LrPrefs = import 'LrPrefs'
local LrDialogs = import 'LrDialogs'
local LrPathUtils = import 'LrPathUtils'

local Engine = require 'Engine'
local Json = require 'Json'
local T = require('Idioma').T

local Atualizacao = {}

local prefs = LrPrefs.prefsForPlugin()
local INTERVALO = 20 * 60 * 60 -- no máximo uma vez por dia

Atualizacao.PAGINA = 'https://github.com/lucashaliax/Auri-Edits'
-- Os arquivos têm sempre o mesmo nome em todo release (ver publicar/empacotar.sh).
local BAIXAR = Atualizacao.PAGINA .. '/releases/latest/download/'

-- '1.10.0' é mais nova que '1.9.2'?
function Atualizacao.maisNova(a, b)
  local function partes(v)
    local x, y, z = tostring(v or ''):match('(%d+)%.(%d+)%.?(%d*)')
    return { tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0 }
  end
  local p, q = partes(a), partes(b)
  for i = 1, 3 do if p[i] ~= q[i] then return p[i] > q[i] end end
  return false
end

-- A versão do último release, ou nil se não deu para saber.
local function ultima()
  local corpo, resposta = LrHttp.get('https://api.github.com/repos/lucashaliax/Auri-Edits/releases/latest', nil, 10)
  if not corpo or not resposta or resposta.status ~= 200 then return nil end
  local r = Json.decode(corpo)
  return type(r) == 'table' and type(r.tag_name) == 'string' and r.tag_name:match('^v?(%d+%.%d+%.?%d*)$') or nil
end

-- pedida: a pessoa clicou em Procurar atualização (responde sempre). Sem isso, só fala quando há versão nova.
-- livre(): a janela continua aberta e parada? Chamar dentro de uma tarefa.
function Atualizacao.procurar(pedida, livre)
  local agora = LrDate.currentTime()
  if not pedida and prefs.procurouEm and agora - prefs.procurouEm < INTERVALO then return end
  local nova, atual = ultima(), Engine.version()
  if not nova or not atual then
    if pedida then LrDialogs.message(T 'Não consegui procurar atualização', T 'Confira a internet e tente de novo.', 'info') end
    return
  end
  if not Atualizacao.maisNova(nova, atual) then
    prefs.procurouEm = agora
    if pedida then LrDialogs.message(T 'O Auri Edits está em dia', T('Você já usa a versão mais nova (%s).', atual), 'info') end
    return
  end
  if not pedida and (prefs.pularVersao == nova or not livre()) then return end
  prefs.procurouEm = agora
  local como = Engine.peloInstalador()
    and T 'O navegador baixa um arquivo com o instalador e as instruções. Suas calibrações e projetos continuam como estão.'
    or T('O navegador baixa o plugin. Feche o Lightroom e troque só o AuriEdits.lrplugin que está em:\n%s', LrPathUtils.parent(_PLUGIN.path))
  local resp = LrDialogs.confirm(T('Auri Edits %s disponível', nova), T('Você usa a %s.', atual) .. ' ' .. como,
    T 'Baixar', T 'Depois', T 'Pular esta versão')
  if resp == 'ok' then LrHttp.openUrlInBrowser(BAIXAR .. (Engine.peloInstalador() and 'Auri-Edits.zip' or 'AuriEdits-plugin.zip'))
  elseif resp == 'other' then prefs.pularVersao = nova end
end

return Atualizacao
