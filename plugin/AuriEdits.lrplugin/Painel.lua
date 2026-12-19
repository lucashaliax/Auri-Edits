--[[
Painel.lua: janela principal do Auri Edits, com os três passos e o andamento de cada um.

1. Analisar e sugerir: mede as fotos (antes de editar) e sugere uma âncora por cena.
2. Editar as âncoras: você edita as sugeridas e marca com rótulo azul.
3. Propagar: cada foto recebe a edição da âncora mais parecida.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrProgressScope = import 'LrProgressScope'
local LrPrefs = import 'LrPrefs'
local LrColor = import 'LrColor'

local Comum = require 'Comum'
local Engine = require 'Engine'
local Cenas = require 'Cenas'
local Analise = require 'Analise'
local Propagacao = require 'Propagacao'
local Calibrar = require 'Calibrar'
local plural = Comum.plural

local prefs = LrPrefs.prefsForPlugin()
if prefs.sensibilidadeCenas == nil then prefs.sensibilidadeCenas = 3 end

local CINZA = LrColor(0.45, 0.45, 0.45)
local VERDE = LrColor(0.15, 0.5, 0.2)
local LARANJA = LrColor(0.8, 0.4, 0.05)

local NOMES_SENS = { 'bem menos cenas', 'menos cenas', 'padrão', 'mais cenas', 'bem mais cenas' }

-- Resumo das câmeras para o cabeçalho.
local function textoCameras(res)
  local cont, ordem = {}, {}
  for _, c in ipairs(res.scenes or {}) do
    local nome = (c.camera or '?'):gsub('^Canon ', '')
    if not cont[nome] then cont[nome] = 0; ordem[#ordem + 1] = nome end
    cont[nome] = cont[nome] + (c.count or 0)
  end
  table.sort(ordem)
  local partes = {}
  for _, n in ipairs(ordem) do partes[#partes + 1] = n .. ' (' .. cont[n] .. ')' end
  return table.concat(partes, ' · ')
end

local function mostrarPainel(est)
  return LrFunctionContext.callWithContext('auriPainel', function(context)
    local f = LrView.osFactory()
    local p = LrBinding.makePropertyTable(context)
    p.sens = prefs.sensibilidadeCenas
    p.sensNome = NOMES_SENS[p.sens]
    p:addObserver('sens', function(props, key, value)
      local v = math.max(1, math.min(5, math.floor((tonumber(value) or 3) + 0.5)))
      if v ~= value then props.sens = v end
      props.sensNome = NOMES_SENS[v]
    end)

    local res, n = est.res or {}, est.n or {}
    local total = res.photos or 0
    local faltaMedir = res.unmeasured or 0
    local sugeridas = #(res.suggestedIds or {})
    local cenas = #(res.scenes or {})

    local function botao(titulo, acao, ativo)
      return f:push_button {
        title = titulo, enabled = ativo ~= false, width = 230,
        action = function(b) LrDialogs.stopModalWithResult(b, acao) end,
      }
    end
    local function texto(t, cor, linhas)
      return f:static_text { title = t, text_color = cor, width_in_chars = 58, height_in_lines = linhas or 1 }
    end

    -- Passo 1
    local st1, cor1
    if faltaMedir == 0 then
      st1, cor1 = string.format('✓ Todas as %d fotos medidas · %s', total, plural(cenas, 'cena', 'cenas')), VERDE
    elseif faltaMedir == total then
      st1, cor1 = string.format('%s ainda sem medida. Rode antes de editar as âncoras.', plural(total, 'foto', 'fotos')), LARANJA
    else
      st1, cor1 = string.format('%d de %d fotos medidas. Faltam %d.', total - faltaMedir, total, faltaMedir), LARANJA
    end

    -- Passo 2
    local ancoras = n.ancoras or 0
    local st2, cor2
    if sugeridas == 0 and ancoras > 0 then
      st2, cor2 = string.format('✓ %s · todas as cenas têm âncora', plural(ancoras, 'âncora azul', 'âncoras azuis')), VERDE
    elseif ancoras == 0 then
      st2, cor2 = string.format('Nenhuma âncora azul ainda. Sugestão: editar %s.', plural(sugeridas, 'foto', 'fotos')), LARANJA
    else
      st2, cor2 = string.format('%s · faltam âncoras em %s (%s)', plural(ancoras, 'âncora azul', 'âncoras azuis'),
        plural(res.scenesNeedingAnchor or 0, 'cena', 'cenas'), plural(sugeridas, 'foto sugerida', 'fotos sugeridas')), LARANJA
    end

    -- Passo 3
    local alvos = n.alvos or 0
    local st3, cor3
    if ancoras == 0 then
      st3, cor3 = 'Precisa de pelo menos uma âncora azul.', CINZA
    else
      st3, cor3 = string.format('%s vão receber a edição da âncora mais parecida.', plural(alvos, 'foto', 'fotos')), nil
    end

    local cabecalho = f:column {
      spacing = f:label_spacing(),
      f:static_text { title = 'Auri Edits', font = '<system/bold>' },
      texto(string.format('%s%s · %s', (#est.nomes > 0 and (table.concat(est.nomes, ', ') .. ' · ') or ''),
        plural(total, 'foto', 'fotos'), textoCameras(res)), CINZA, 2),
    }
    local itens = { cabecalho }
    if est.aviso then itens[#itens + 1] = texto(est.aviso, est.corAviso or VERDE, 3) end

    itens[#itens + 1] = f:group_box {
      title = '1. Analisar e sugerir âncoras', fill_horizontal = 1,
      texto(st1, cor1),
      texto('Mede cor e luz de cada foto numa prévia do Lightroom, divide o casamento em cenas por câmera e sugere qual foto editar em cada cena. Rode logo depois da seleção, antes de editar.', CINZA, 3),
      f:row {
        f:static_text { title = 'Divisão em cenas:' },
        f:slider { value = LrView.bind 'sens', min = 1, max = 5, integral = true, width = 160 },
        f:static_text { title = LrView.bind 'sensNome', width_in_chars = 14 },
      },
      botao('Analisar e sugerir', 'analisar'),
    }
    local herdadas = res.inheritedAnchors or {}
    local avisoHerdadas = f:spacer { height = 0 }
    if #herdadas > 0 then
      local lista = {}
      for i = 1, math.min(6, #herdadas) do lista[#lista + 1] = herdadas[i] end
      avisoHerdadas = texto(string.format('⚠ %s ainda com a curva que o plugin copiou de outra âncora: %s%s. Ajuste a curva delas antes de propagar.',
        plural(#herdadas, 'âncora', 'âncoras'), table.concat(lista, ', '), #herdadas > 6 and '…' or ''), LARANJA, 3)
    end
    itens[#itens + 1] = f:group_box {
      title = '2. Editar as âncoras', fill_horizontal = 1,
      texto(st2, cor2),
      avisoHerdadas,
      texto('Edite as fotos sugeridas a partir do seu preset (não da edição propagada) e marque cada uma com o rótulo azul (tecla 9). Pode trocar por outra foto da mesma cena se preferir.', CINZA, 3),
      f:row {
        botao('Mostrar fotos sugeridas', 'mostrar', sugeridas > 0 or est.temColecao),
        botao('Marcar selecionadas como âncora', 'marcar'),
      },
    }
    itens[#itens + 1] = f:group_box {
      title = '3. Propagar', fill_horizontal = 1,
      texto(st3, cor3),
      texto('Amarelo = vale uma olhada · Vermelho = revisar. Dá para desfazer pelo Histórico de cada foto.', CINZA),
      botao('Propagar…', 'propagar', ancoras > 0 and alvos > 0),
    }
    -- Câmeras fora da biblioteca
    local nomesCam = {}
    for _, c in ipairs(res.scenes or {}) do nomesCam[#nomesCam + 1] = c.camera end
    local fora = Calibrar.camerasForaDaBiblioteca(nomesCam)
    local stCam, corCam
    if #fora == 0 then
      stCam, corCam = '✓ Todas as câmeras deste casamento estão na biblioteca.', VERDE
    else
      stCam, corCam = string.format('⚠ Sem calibração: %s. Edite e propague, depois calibre aqui.', table.concat(fora, ', ')), LARANJA
    end
    itens[#itens + 1] = f:group_box {
      title = 'Câmeras', fill_horizontal = 1,
      texto(stCam, corCam, #fora == 0 and 1 or 2),
      f:row {
        botao('Calibrar câmera…', 'calibrar'),
        f:static_text { title = 'Gera pares com a câmera de referência para o app Auri Edits.', text_color = CINZA },
      },
    }
    itens.spacing = f:control_spacing()
    itens.bind_to_object = p

    local r = LrDialogs.presentModalDialog {
      title = 'Auri Edits', contents = f:column(itens),
      actionVerb = 'Fechar', cancelVerb = '< exclude >',
    }
    prefs.sensibilidadeCenas = p.sens
    return r
  end)
end

local function calcular(catalog, fotos)
  local prog = LrProgressScope { title = 'Auri Edits: lendo o casamento' }
  local res, porId, n = Cenas.calcular(catalog, fotos, prefs.sensibilidadeCenas, prog)
  prog:done()
  return res, porId, n
end

local function painel()
  local catalog = Comum.catalogo()
  if not Engine.path() then
    LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
    return
  end
  local fotos, nomes = Comum.fotosDoCasamento(catalog)
  if #fotos == 0 then
    LrDialogs.message('Nenhuma foto', 'Abra a pasta do casamento na Biblioteca (ou selecione uma foto dela) e abra o Auri Edits de novo.', 'info')
    return
  end

  local aviso, corAviso
  while true do
    local res, porId, n = calcular(catalog, fotos)
    if not res then
      LrDialogs.message('Auri Edits: o motor não respondeu', tostring(porId), 'critical')
      return
    end
    local acao = mostrarPainel { res = res, n = n, nomes = nomes, aviso = aviso, corAviso = corAviso,
      temColecao = Cenas.colecao(catalog) ~= nil }
    aviso, corAviso = nil, nil

    if acao == 'analisar' then
      local faltam = {}
      for _, id in ipairs(res.unmeasuredIds or {}) do faltam[tostring(id)] = true end
      local resumo, erro
      if #(res.unmeasuredIds or {}) > 0 then
        resumo, erro = Analise.run(catalog, fotos, faltam, false)
        if not resumo then
          aviso, corAviso = erro, LARANJA
        end
      end
      if not erro then
        local res2, porId2 = calcular(catalog, fotos)
        if res2 then
          local _, qtd = Cenas.montarColecao(catalog, porId2, res2.suggestedIds)
          local linhas = {}
          if resumo then linhas[#linhas + 1] = Analise.texto(resumo) end
          linhas[#linhas + 1] = string.format('%s em %s. %s na coleção “%s”.',
            plural(#(res2.scenes or {}), 'cena', 'cenas'), 'câmeras separadas',
            plural(qtd or 0, 'foto sugerida', 'fotos sugeridas'), Comum.COLECAO_SUGERIDAS)
          if (res2.unmeasured or 0) > 0 then
            linhas[#linhas + 1] = plural(res2.unmeasured, 'foto ficou', 'fotos ficaram') ..
              ' sem medida (já editadas). Elas entram no Propagar pela prévia da câmera.'
          end
          aviso, corAviso = table.concat(linhas, '\n'), VERDE
        end
      end
    elseif acao == 'mostrar' then
      local col = Cenas.colecao(catalog)
      if not col then
        local _, porId2 = res, porId
        col = Cenas.montarColecao(catalog, porId2, res.suggestedIds)
      end
      if not Cenas.mostrar(catalog, col) then
        LrDialogs.message('Auri Edits', 'Abra a coleção “' .. Comum.COLECAO_SUGERIDAS .. '” no painel Coleções.', 'info')
      end
      return
    elseif acao == 'marcar' then
      if not catalog:getTargetPhoto() then
        aviso, corAviso = 'Selecione na Biblioteca as fotos que você editou e clique de novo em “Marcar selecionadas como âncora”.', LARANJA
      else
        local sel = catalog:getTargetPhotos()
        local ok = LrTasks.pcall(function()
          catalog:withWriteAccessDo('Auri Edits: marcar âncoras', function()
            for _, photo in ipairs(sel) do photo:setRawMetadata('colorNameForLabel', 'blue') end
          end, { timeout = 30 })
        end)
        aviso = ok and (plural(#sel, 'foto marcada', 'fotos marcadas') .. ' como âncora (azul).') or 'Não consegui marcar as fotos.'
        corAviso = ok and VERDE or LARANJA
      end
    elseif acao == 'propagar' then
      Propagacao.run(catalog, fotos)
      return
    elseif acao == 'calibrar' then
      Calibrar.run(catalog, fotos)
      return
    else
      return
    end
  end
end

LrTasks.startAsyncTask(function()
  local ok, err = LrTasks.pcall(painel)
  if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
end)
