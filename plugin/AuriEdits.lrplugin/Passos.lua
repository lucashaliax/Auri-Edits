--[[
Passos.lua: o passo "Analisar" (medir as fotos e sugerir âncoras), usado pelo menu e pela janela.
]]
local LrProgressScope = import 'LrProgressScope'
local LrPrefs = import 'LrPrefs'
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'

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
-- soSelecionadas: as cenas e sugestões valem só para essas fotos; na coleção, só as sugestões
-- delas são trocadas (as do resto do projeto ficam). Devolve (texto do resultado, ok).
function Passos.analisar(catalog, fotos, soSelecionadas)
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

  -- Projeto ainda sem marcas: a divisão do motor vira a coleção "Início de cena", para o usuário corrigir.
  local textoCenas
  if res.marked then
    textoCenas = 'As cenas seguem a sua coleção “' .. Comum.COLECAO_INICIOS .. '”.'
  elseif not soSelecionadas then
    local okI, erroI = Cenas.marcarInicios(catalog, porId, res.scenes)
    if not okI then return 'Não consegui montar a coleção “' .. Comum.COLECAO_INICIOS .. '”: ' .. erroI, false end
    textoCenas = 'A primeira foto de cada cena está na coleção “' .. Comum.COLECAO_INICIOS ..
      '”. Confira: tire as que sobram, ponha as que faltam e rode Analisar de novo.'
  end

  local col, qtd = Cenas.montarColecao(catalog, porId, res.suggestedIds, soSelecionadas and fotos or nil)
  if not col then return 'Não consegui atualizar a coleção “' .. Comum.COLECAO_SUGERIDAS .. '”: ' .. tostring(qtd), false end
  local linhas = {}
  if soSelecionadas then
    linhas[#linhas + 1] = 'Analisadas só as ' .. plural(#fotos, 'foto selecionada', 'fotos selecionadas') .. '.'
  end
  if resumo then linhas[#linhas + 1] = Analise.texto(resumo) end
  linhas[#linhas + 1] = string.format('%s, separadas por câmera. %s na coleção “%s”.',
    plural(#(res.scenes or {}), 'cena', 'cenas'),
    plural(qtd or 0, 'foto sugerida', 'fotos sugeridas'), Comum.COLECAO_SUGERIDAS)
  if textoCenas then linhas[#linhas + 1] = textoCenas end
  if (res.unmeasured or 0) > 0 then
    linhas[#linhas + 1] = plural(res.unmeasured, 'foto ficou', 'fotos ficaram') ..
      ' sem medida (já editadas). Elas entram no Propagar pela prévia da câmera.'
  end
  return table.concat(linhas, '\n'), true
end

-- Itens de menu "Analisar" e "Analisar selecionadas".
function Passos.menuAnalisar(soSelecionadas)
  local Engine = require 'Engine'
  LrTasks.startAsyncTask(function()
    local ok, err = LrTasks.pcall(function()
      if not Engine.path() then
        LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
        return
      end
      local catalog = Comum.catalogo()
      local fotos
      if soSelecionadas then
        fotos = Comum.fotosSelecionadas(catalog)
        if #fotos == 0 then
          LrDialogs.message('Nenhuma foto selecionada', 'Selecione na Biblioteca as fotos que quer analisar e tente de novo.', 'info')
          return
        end
      else
        fotos = Comum.fotosDoProjeto(catalog)
        if #fotos == 0 then
          LrDialogs.message('Nenhuma foto', 'Selecione uma foto do projeto na Biblioteca e tente de novo.', 'info')
          return
        end
      end
      local texto, okA = Passos.analisar(catalog, fotos, soSelecionadas)
      if okA then
        LrDialogs.message('Auri Edits: análise pronta', texto ..
          '\n\nAgora edite as fotos sugeridas, marque com rótulo azul e use Propagar.', 'info')
      else
        LrDialogs.message('Auri Edits', texto, 'warning')
      end
    end)
    if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
  end)
end

return Passos
