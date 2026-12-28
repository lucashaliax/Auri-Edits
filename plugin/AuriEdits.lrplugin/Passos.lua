--[[
Passos.lua: o passo "Preparar" (medir as fotos, dividir em cenas e escolher as fotos-guia),
usado pelo menu e pela janela.
]]
local LrPrefs = import 'LrPrefs'
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'

local Comum = require 'Comum'
local Engine = require 'Engine'
local Cenas = require 'Cenas'
local Analise = require 'Analise'
local plural = Comum.plural
local T = require('Idioma').T

local Passos = {}

local prefs = LrPrefs.prefsForPlugin()
-- Quantas fotos editar à mão: 2 = menos, 3 = normal, 4 = mais (a sensibilidade das cenas no motor).
prefs.sensibilidadeCenas = math.max(2, math.min(4, prefs.sensibilidadeCenas or 3))

-- Divide em cenas e pede as sugestões ao motor. Devolve (res, porId, n) ou (nil, erro).
function Passos.cenas(catalog, fotos, ui)
  local prog = Comum.progresso(ui, T 'lendo o projeto')
  local res, porId, n = Cenas.calcular(catalog, fotos, prefs.sensibilidadeCenas, prog)
  local cancelou = prog:isCanceled()
  prog:done()
  if cancelou then return nil, T 'Cancelado.' end
  return res, porId, n
end

-- Mede as fotos que faltam, sugere as fotos-guia e monta a coleção "Editar estas".
-- soSelecionadas: as cenas e sugestões valem só para essas fotos; na coleção, só as sugestões
-- delas são trocadas (as do resto do projeto ficam).
-- Devolve (texto do resultado, ok, aviso): aviso = só o que a pessoa precisa saber mesmo dando certo.
function Passos.analisar(catalog, fotos, soSelecionadas, ui)
  local res, porId = Passos.cenas(catalog, fotos, ui)
  if not res then return porId, false end

  local resumo
  if #(res.unmeasuredIds or {}) > 0 then
    local faltam = {}
    for _, id in ipairs(res.unmeasuredIds) do faltam[tostring(id)] = true end
    local erro
    resumo, erro = Analise.run(catalog, fotos, faltam, ui)
    if not resumo then return erro, false end
    -- Medida pela metade não vira cena: a divisão errada ficaria valendo como a do usuário.
    if resumo.interrompida then return Analise.texto(resumo), false end
    res, porId = Passos.cenas(catalog, fotos, ui)
    if not res then return porId, false end
  end
  if ui and ui.cancelado then return T 'Cancelado.', false end

  -- Projeto ainda sem marcas: a divisão do motor vira a coleção "Início de cena", para o usuário corrigir.
  local textoCenas
  if res.marked then
    textoCenas = T('As cenas seguem a sua coleção “%s”.', Comum.COLECAO_INICIOS)
  elseif not soSelecionadas then
    local okI, erroI = Cenas.marcarInicios(catalog, porId, res.scenes)
    if not okI then return T('Não consegui montar a coleção “%s”: %s', Comum.COLECAO_INICIOS, erroI), false end
    textoCenas = T('A primeira foto de cada cena está na coleção “%s”. Confira: tire as que sobram, ponha as que faltam e prepare de novo.',
      Comum.COLECAO_INICIOS)
  end

  local qtd, erroCol = Cenas.montarColecao(catalog, porId, res.suggestedIds, fotos)
  if not qtd then return T('Não consegui atualizar a coleção “%s”: %s', Comum.COLECAO_SUGERIDAS, erroCol), false end
  local linhas, avisos = {}, {}
  if soSelecionadas then
    linhas[#linhas + 1] = T('Preparadas só as %s.', plural(#fotos, 'foto selecionada', 'fotos selecionadas'))
  end
  if resumo then
    linhas[#linhas + 1] = Analise.texto(resumo)
    if (resumo.falhas or 0) + (resumo.erros or 0) > 0 then avisos[#avisos + 1] = Analise.texto(resumo) end
  end
  linhas[#linhas + 1] = T('%s, separadas por câmera. %s na coleção “%s”.',
    plural(#(res.scenes or {}), 'cena', 'cenas'),
    plural(qtd, 'foto para editar', 'fotos para editar'), Comum.COLECAO_SUGERIDAS)
  if textoCenas then linhas[#linhas + 1] = textoCenas end
  if (res.unmeasured or 0) > 0 then
    avisos[#avisos + 1] = plural(res.unmeasured, 'foto ficou', 'fotos ficaram') ..
      T ' sem medida, porque já estavam editadas. Elas entram no Propagar pela prévia da câmera, que é menos precisa.'
    linhas[#linhas + 1] = avisos[#avisos]
  end
  return table.concat(linhas, '\n'), true, #avisos > 0 and table.concat(avisos, '\n\n') or nil
end

-- Itens de menu "Preparar fotos" e "Preparar selecionadas".
function Passos.menuAnalisar(soSelecionadas)
  LrTasks.startAsyncTask(function()
    Comum.exclusivo(function()
      if not Engine.path() then
        LrDialogs.message(T 'O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
        return
      end
      local catalog = Comum.catalogo()
      local fotos
      if soSelecionadas then
        fotos = Comum.fotosSelecionadas(catalog)
        if #fotos == 0 then
          LrDialogs.message(T 'Nenhuma foto selecionada', T 'Selecione na Biblioteca as fotos que quer preparar e tente de novo.', 'info')
          return
        end
      else
        fotos = Comum.fotosDoProjeto(catalog)
        if #fotos == 0 then
          LrDialogs.message(T 'Nenhuma foto', T 'Selecione uma foto do projeto na Biblioteca e tente de novo.', 'info')
          return
        end
      end
      local texto, okA = Passos.analisar(catalog, fotos, soSelecionadas)
      if okA then
        LrDialogs.message(T 'Auri Edits: fotos preparadas', texto .. '\n\n' ..
          T 'Agora edite as fotos da coleção, marque com rótulo azul e use Propagar.', 'info')
      else
        LrDialogs.message('Auri Edits', texto, 'warning')
      end
    end)
  end)
end

return Passos
