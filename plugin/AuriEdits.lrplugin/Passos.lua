--[[
Passos.lua: o passo "Analisar" (medir as fotos e sugerir âncoras), usado pelo menu e pela janela.
]]
local LrProgressScope = import 'LrProgressScope'
local LrPrefs = import 'LrPrefs'

local Comum = require 'Comum'
local Cenas = require 'Cenas'
local Analise = require 'Analise'
local plural = Comum.plural

local Passos = {}

local prefs = LrPrefs.prefsForPlugin()
if prefs.sensibilidadeCenas == nil then prefs.sensibilidadeCenas = 3 end

-- Divide em cenas e pede as sugestões ao motor. Devolve (res, porId, n) ou (nil, erro).
function Passos.cenas(catalog, fotos)
  local prog = LrProgressScope { title = 'Auri Edits: lendo o projeto' }
  local res, porId, n = Cenas.calcular(catalog, fotos, prefs.sensibilidadeCenas, prog)
  prog:done()
  return res, porId, n
end

-- Mede as fotos que faltam, sugere âncoras e monta a coleção "Editar estas".
-- Devolve (texto do resultado, ok).
function Passos.analisar(catalog, fotos)
  local res, porId = Passos.cenas(catalog, fotos)
  if not res then return 'O motor não respondeu: ' .. tostring(porId), false end

  local resumo
  if #(res.unmeasuredIds or {}) > 0 then
    local faltam = {}
    for _, id in ipairs(res.unmeasuredIds) do faltam[tostring(id)] = true end
    local erro
    resumo, erro = Analise.run(catalog, fotos, faltam, false)
    if not resumo then return erro, false end
    if resumo.cancelado then return 'Análise cancelada.', false end
    res, porId = Passos.cenas(catalog, fotos)
    if not res then return 'O motor não respondeu: ' .. tostring(porId), false end
  end

  local _, qtd = Cenas.montarColecao(catalog, porId, res.suggestedIds)
  local linhas = {}
  if resumo then linhas[#linhas + 1] = Analise.texto(resumo) end
  linhas[#linhas + 1] = string.format('%s, separadas por câmera. %s na coleção “%s”.',
    plural(#(res.scenes or {}), 'cena', 'cenas'),
    plural(qtd or 0, 'foto sugerida', 'fotos sugeridas'), Comum.COLECAO_SUGERIDAS)
  if (res.unmeasured or 0) > 0 then
    linhas[#linhas + 1] = plural(res.unmeasured, 'foto ficou', 'fotos ficaram') ..
      ' sem medida (já editadas). Elas entram no Propagar pela prévia da câmera.'
  end
  return table.concat(linhas, '\n'), true
end

return Passos
