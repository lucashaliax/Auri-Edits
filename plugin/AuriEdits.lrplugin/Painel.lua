--[[
Painel.lua: janela do Auri Edits, com quatro abas.

Projeto    · os três passos (Analisar, editar as âncoras, Propagar) e o andamento de cada um
Câmeras    · painel Calibração de cada câmera, aplicado em todas as fotos dela
Ajustes    · parâmetros do motor (escolha da âncora, confiança, exposição, balanço de branco)
Histórico  · as últimas propagações
Cache      · onde fica a calibração (guardada) e um botão para limpar o cache (vai para o Lixo)

Layout: larguras fixas em pontos e textos com o número de linhas calculado, para nada
quebrar no meio nem ficar cortado.
]]
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrPrefs = import 'LrPrefs'
local LrColor = import 'LrColor'
local LrDate = import 'LrDate'
local LrPathUtils = import 'LrPathUtils'
local LrShell = import 'LrShell'

local Comum = require 'Comum'
local Engine = require 'Engine'
local Cenas = require 'Cenas'
local Passos = require 'Passos'
local Config = require 'Config'
local Propagacao = require 'Propagacao'
local plural = Comum.plural

local prefs = LrPrefs.prefsForPlugin()
if prefs.sensibilidadeCenas == nil then prefs.sensibilidadeCenas = 3 end
if prefs.aba == nil or prefs.aba == 'casamento' then prefs.aba = 'projeto' end

local CINZA = LrColor(0.45, 0.45, 0.45)
local VERDE = LrColor(0.15, 0.5, 0.2)
local LARANJA = LrColor(0.8, 0.4, 0.05)

-- Medidas (pontos)
local LARG = 760            -- largura útil das abas
local CAIXA = LARG - 24     -- texto dentro de um group_box
local COLUNA = 370          -- cada coluna da aba Ajustes
local PT_POR_LETRA = 6.6    -- largura média de uma letra na fonte do sistema (com folga)

local NOMES_SENS = { 'bem menos cenas', 'menos cenas', 'padrão', 'mais cenas', 'bem mais cenas' }

-- Painel Calibração do Lightroom, na ordem do painel.
local PAINEL = {
  { key = 'ShadowTint', nome = 'Sombras · Tint' },
  { key = 'RedHue', nome = 'Vermelha · Matiz' },
  { key = 'RedSaturation', nome = 'Vermelha · Saturação' },
  { key = 'GreenHue', nome = 'Verde · Matiz' },
  { key = 'GreenSaturation', nome = 'Verde · Saturação' },
  { key = 'BlueHue', nome = 'Azul · Matiz' },
  { key = 'BlueSaturation', nome = 'Azul · Saturação' },
}

-- Ajustes do motor, em grupos. casas = casas decimais. coluna = 1 (esquerda) ou 2 (direita).
local AJUSTES = {
  { grupo = 'Escolha da âncora', coluna = 1,
    ajuda = 'Quanto cada diferença pesa ao procurar a âncora mais parecida. Peso maior = essa diferença afasta mais.',
    itens = {
      { key = 'minuteWeight', nome = 'Tempo (por minuto)', min = 0, max = 1, casas = 2 },
      { key = 'maxMinutes', nome = 'Tempo máximo (min)', min = 5, max = 240, casas = 0 },
      { key = 'histogramWeight', nome = 'Cores da imagem', min = 0, max = 10, casas = 1 },
      { key = 'colorWeight', nome = 'Cor da luz', min = 0, max = 10, casas = 1 },
      { key = 'brightnessWeight', nome = 'Brilho', min = 0, max = 3, casas = 2 },
      { key = 'flashPenalty', nome = 'Flash diferente', min = 0, max = 10, casas = 1 },
      { key = 'otherCameraPenalty', nome = 'Outra câmera', min = 0, max = 10, casas = 1 },
    } },
  { grupo = 'Balanço de branco', coluna = 1,
    ajuda = 'Entre momentos diferentes, quanto a temperatura acompanha a luz. Na mesma cena fica igual à âncora.',
    itens = {
      { key = 'whiteBalanceSlope', nome = 'Acompanhar a luz', min = 0, max = 0.5, casas = 2 },
    } },
  { grupo = 'Confiança', coluna = 2,
    ajuda = 'Nota da foto em relação à âncora. Abaixo do primeiro valor: alta. Até o segundo: média. Acima: baixa. Média e baixa vão para a coleção Revisar.',
    itens = {
      { key = 'highConfidenceBelow', nome = 'Alta abaixo de', min = 0.5, max = 10, casas = 1 },
      { key = 'mediumConfidenceBelow', nome = 'Média abaixo de', min = 1, max = 20, casas = 1 },
    } },
  { grupo = 'Exposição', coluna = 2,
    ajuda = 'Quanto da diferença de brilho entre a foto e a âncora é compensado. Na mesma cena compensa mais.',
    itens = {
      { key = 'exposureBase', nome = 'Entre cenas', min = 0, max = 1, casas = 2 },
      { key = 'exposureSameScene', nome = 'A mais na mesma cena', min = 0, max = 1, casas = 2 },
      { key = 'sceneWindowSeconds', nome = 'Mesma cena até (s)', min = 60, max = 3600, casas = 0 },
      { key = 'exposureLimit', nome = 'Limite (EV)', min = 0.1, max = 3, casas = 2 },
    } },
}

-- Número com as casas pedidas, sem zeros sobrando ("2", "0.12", "600").
local function numero(v, casas)
  local s = string.format('%.' .. (casas or 0) .. 'f', tonumber(v) or 0)
  if s:find('%.') then s = s:gsub('0+$', ''):gsub('%.$', '') end
  return s
end

-- Quantas linhas um texto ocupa numa largura (conta letras, não bytes).
local function linhasPara(t, largura)
  local letras = select(2, tostring(t or ''):gsub('[^\128-\191]', ''))
  local porLinha = math.max(10, math.floor(largura / PT_POR_LETRA))
  return math.max(1, math.ceil(letras / porLinha))
end

-- "2026-12-18T23-42-33Z" → "18/12 20:42" (no horário do Mac)
local function dataLocal(s)
  local y, mo, d, h, mi, se = tostring(s or ''):match('^(%d+)%-(%d+)%-(%d+)T(%d+)%-(%d+)%-(%d+)')
  if not y then return tostring(s or '') end
  local ok, t = pcall(LrDate.timeFromComponents, tonumber(y), tonumber(mo), tonumber(d),
    tonumber(h), tonumber(mi), tonumber(se), 'utc')
  if not ok or not t then return tostring(s) end
  return LrDate.timeToUserFormat(t, '%d/%m %H:%M')
end

local function modelosDasCenas(res)
  local vistos, lista = {}, {}
  for _, c in ipairs(res.scenes or {}) do
    local m = (c.camera or ''):gsub(' #.*$', '')
    if m ~= '' and not vistos[m] then vistos[m] = true; lista[#lista + 1] = m end
  end
  return lista
end

local function textoCameras(res)
  local cont, ordem = {}, {}
  for _, c in ipairs(res.scenes or {}) do
    local nome = Config.nomeCurto((c.camera or '?'):gsub(' #.*$', ''))
    if not cont[nome] then cont[nome] = 0; ordem[#ordem + 1] = nome end
    cont[nome] = cont[nome] + (c.count or 0)
  end
  table.sort(ordem)
  local partes = {}
  for _, n in ipairs(ordem) do partes[#partes + 1] = n .. ' (' .. cont[n] .. ')' end
  return table.concat(partes, ' · ')
end

-- Janela --------------------------------------------------------------------------

-- est: { res, n, nomes, cfg, aviso, corAviso, temColecao }
-- Devolve { acao, mudancas, limpar }: mudancas = o que mudou nas abas Câmeras e Ajustes (ou nil);
-- limpar = itens marcados na aba Cache.
local function mostrarJanela(est)
  return LrFunctionContext.callWithContext('auriJanela', function(context)
    local f = LrView.osFactory()
    local bind = LrView.bind
    local p = LrBinding.makePropertyTable(context)

    local res, n, cfg = est.res or {}, est.n or {}, est.cfg or {}
    local cameras = (cfg.library or {}).cameras or {}
    local settings = cfg.settings or {}
    local defaults = cfg.defaults or {}

    p.aba = prefs.aba
    p.sens = prefs.sensibilidadeCenas
    p.sensNome = NOMES_SENS[p.sens]
    p:addObserver('sens', function(props, _, value)
      local v = math.max(1, math.min(5, math.floor((tonumber(value) or 3) + 0.5)))
      if v ~= value then props.sens = v end
      props.sensNome = NOMES_SENS[v]
    end)

    local function botao(titulo, acao, ativo, largura)
      return f:push_button {
        title = titulo, enabled = ativo ~= false, width = largura or 230,
        action = function(b) LrDialogs.stopModalWithResult(b, acao) end,
      }
    end
    -- Texto com largura fixa e as linhas que ele precisa.
    local function texto(t, cor, largura, fonte)
      largura = largura or CAIXA
      return f:static_text { title = t, text_color = cor, font = fonte, width = largura,
        height_in_lines = linhasPara(t, largura) }
    end
    local function nota(t, largura) return texto(t, CINZA, largura) end

    -- ===== Aba Projeto =====
    local total = res.photos or 0
    local faltaMedir = res.unmeasured or 0
    local sugeridas = #(res.suggestedIds or {})
    local nCenas = #(res.scenes or {})
    local ancoras = n.ancoras or 0
    local alvos = n.alvos or 0

    local st1, cor1
    if total == 0 then
      st1, cor1 = 'Nenhuma foto.', CINZA
    elseif faltaMedir == 0 then
      st1, cor1 = string.format('✓ Todas as %d fotos analisadas · %s', total, plural(nCenas, 'cena', 'cenas')), VERDE
    elseif faltaMedir == total then
      st1, cor1 = string.format('%s ainda sem análise. Rode antes de editar as âncoras.', plural(total, 'foto', 'fotos')), LARANJA
    else
      st1, cor1 = string.format('%d de %d fotos analisadas. Faltam %d.', total - faltaMedir, total, faltaMedir), LARANJA
    end

    local st2, cor2
    local semAncora = res.scenesWithoutAnchor or 0
    if semAncora == 0 and sugeridas == 0 and ancoras > 0 then
      st2, cor2 = string.format('✓ %s · todas as cenas têm âncora', plural(ancoras, 'âncora azul', 'âncoras azuis')), VERDE
    elseif ancoras == 0 then
      st2, cor2 = string.format('Nenhuma âncora azul ainda. Sugestão: editar %s.', plural(sugeridas, 'foto', 'fotos')), LARANJA
    else
      st2, cor2 = string.format('%s · %s sem âncora · %s', plural(ancoras, 'âncora azul', 'âncoras azuis'),
        plural(semAncora, 'cena', 'cenas'), plural(sugeridas, 'foto sugerida', 'fotos sugeridas')), LARANJA
    end

    local st3, cor3
    if ancoras == 0 then
      st3, cor3 = 'Precisa de pelo menos uma âncora azul.', CINZA
    else
      st3, cor3 = string.format('%s vão receber a edição da âncora mais parecida.', plural(alvos, 'foto', 'fotos')), nil
    end

    local herdadas = res.inheritedAnchors or {}
    local avisoHerdadas = f:spacer { height = 0 }
    if #herdadas > 0 then
      local lista = {}
      for i = 1, math.min(6, #herdadas) do lista[#lista + 1] = herdadas[i] end
      avisoHerdadas = texto(string.format('⚠ %s ainda com a curva copiada de outra âncora: %s%s. Ajuste a curva delas antes de propagar.',
        plural(#herdadas, 'âncora', 'âncoras'), table.concat(lista, ', '), #herdadas > 6 and '…' or ''), LARANJA)
    end

    local fora = Config.foraDaBiblioteca(cfg, modelosDasCenas(res))
    local linhaCameras
    if #fora == 0 then
      linhaCameras = texto('✓ Todas as câmeras deste projeto estão na aba Câmeras.', VERDE, LARG)
    else
      local curtos = {}
      for _, m in ipairs(fora) do curtos[#curtos + 1] = Config.nomeCurto(m) end
      linhaCameras = f:row {
        texto('⚠ Sem calibração: ' .. table.concat(curtos, ', ') .. '.', LARANJA, LARG - 210),
        botao('Adicionar à aba Câmeras', 'adicionarCameras', true, 200),
      }
    end

    local projeto = f:column {
      spacing = f:control_spacing(),
      width = LARG,
      f:group_box {
        title = '1. Analisar', width = LARG,
        texto(st1, cor1),
        nota('Mede cor e luz de cada foto numa prévia do Lightroom, divide em cenas (cada câmera separada) e sugere qual foto editar em cada cena. Rode logo depois da seleção, antes de editar. A primeira foto de cada cena vai para a coleção “' .. Comum.COLECAO_INICIOS .. '”: corrija e rode de novo. "Analisar selecionadas" vale só para as fotos selecionadas na Biblioteca e mantém as sugestões do resto do projeto.'),
        f:row {
          f:static_text { title = res.marked and 'Cenas: valem as suas' or 'Divisão em cenas:', width = 140 },
          f:slider { value = bind 'sens', min = 1, max = 5, integral = true, width = 170, enabled = not res.marked },
          f:static_text { title = bind 'sensNome', width = 130 },
        },
        f:row {
          f:spacer { width = CAIXA - 230 - 180 - 30 },
          botao((est.nSelecionadas or 0) > 0 and ('Analisar selecionadas (' .. est.nSelecionadas .. ')') or 'Analisar selecionadas',
            'analisarSel', (est.nSelecionadas or 0) > 0, 230),
          botao('Analisar o projeto', 'analisar', total > 0, 180),
        },
      },
      f:group_box {
        title = '2. Editar as âncoras', width = LARG,
        texto(st2, cor2),
        avisoHerdadas,
        nota('Edite as sugeridas a partir do seu preset e marque cada uma com o rótulo azul (tecla 9). Pode trocar por outra foto da mesma cena.'),
        f:row {
          botao('Mostrar as sugeridas', 'mostrar', sugeridas > 0 or est.temColecao),
          botao('Marcar selecionadas como âncora', 'marcar', true, 260),
        },
      },
      f:group_box {
        title = '3. Propagar', width = LARG,
        texto(st3, cor3),
        nota('Cada foto recebe a edição da âncora mais parecida da mesma cena, de qualquer câmera. As que merecem revisão vão para a coleção “' .. Comum.COLECAO_REVISAO .. '”.'),
        f:row {
          f:spacer { width = CAIXA - 180 - 10 },
          botao('Propagar…', 'propagar', ancoras > 0 and alvos > 0, 180),
        },
      },
      linhaCameras,
    }

    -- ===== Aba Câmeras =====
    -- Valores editados de cada câmera (a janela mostra uma câmera por vez).
    local estado, original, itensCam, porModelo = {}, {}, {}, {}
    for _, c in ipairs(cameras) do
      porModelo[c.model] = c
      local adj = {}
      for _, k in ipairs(PAINEL) do adj[k.key] = tonumber((c.adjustments or {})[k.key]) or 0 end
      estado[c.model] = { enabled = c.enabled ~= false, notes = c.notes or '', adj = adj }
      local copia = {}
      for k, v in pairs(adj) do copia[k] = v end
      original[c.model] = { enabled = c.enabled ~= false, notes = c.notes or '', adj = copia }
      itensCam[#itensCam + 1] = { title = Config.nomeCurto(c.model) .. (c.isReference and '  (referência)' or ''), value = c.model }
    end

    local function carregarCamera(props, modelo)
      local c, e = porModelo[modelo], estado[modelo]
      if not c or not e then return end
      props.camRef = c.isReference == true
      props.camEditavel = not props.camRef
      props.camOn = e.enabled
      props.camNotas = e.notes
      for _, k in ipairs(PAINEL) do props['adj_' .. k.key] = e.adj[k.key] end
      local hist = c.history or {}
      props.camTemVersao = #hist > 0 and not props.camRef
      if props.camRef then
        props.camInfo = 'Câmera de referência: as outras são calibradas para ficar com a cor desta. Ela nunca recebe correção.'
      else
        props.camInfo = ((c.updated and c.updated ~= '') and ('Atualizada em ' .. c.updated) or 'Sem data') ..
          (#hist > 0 and (' · ' .. plural(#hist, 'versão anterior guardada', 'versões anteriores guardadas')) or '')
      end
    end

    p.cam = prefs.camera
    if not porModelo[p.cam or ''] then
      p.cam = nil
      for _, c in ipairs(cameras) do if not c.isReference then p.cam = c.model; break end end
      p.cam = p.cam or (cameras[1] and cameras[1].model)
    end
    if p.cam then carregarCamera(p, p.cam) end
    p:addObserver('cam', function(props, _, modelo) carregarCamera(props, modelo) end)
    p:addObserver('camOn', function(props, _, v) if estado[props.cam] then estado[props.cam].enabled = v end end)
    p:addObserver('camNotas', function(props, _, v) if estado[props.cam] then estado[props.cam].notes = v or '' end end)
    for _, k in ipairs(PAINEL) do
      p:addObserver('adj_' .. k.key, function(props, key, v)
        local r = math.floor((tonumber(v) or 0) + 0.5)
        if r ~= v then props[key] = r; return end
        if estado[props.cam] then estado[props.cam].adj[k.key] = r end
      end)
    end

    local linhasPainel = { title = 'Painel Calibração', width = LARG, spacing = f:control_spacing() }
    for _, k in ipairs(PAINEL) do
      linhasPainel[#linhasPainel + 1] = f:row {
        f:static_text { title = k.nome, width = 170 },
        f:slider { value = bind('adj_' .. k.key), min = -50, max = 50, integral = true, width = 360,
          enabled = bind 'camEditavel' },
        f:edit_field { value = bind('adj_' .. k.key), min = -100, max = 100, precision = 0, width = 60,
          enabled = bind 'camEditavel' },
      }
    end

    local abaCameras
    if #cameras == 0 then
      abaCameras = f:column { width = LARG, nota('A biblioteca de câmeras está vazia.', LARG) }
    else
      abaCameras = f:column {
        spacing = f:control_spacing(),
        width = LARG,
        nota('Cada câmera recebe estes valores do painel Calibração em todas as fotos, inclusive nas âncoras. Temperatura e tint não mudam aqui: entre câmeras, o balanço de branco segue o As Shot de cada uma.', LARG),
        f:row {
          f:static_text { title = 'Câmera:', width = 60 },
          f:popup_menu { items = itensCam, value = bind 'cam', width = 240 },
          f:spacer { width = 20 },
          f:checkbox { title = 'Usar a calibração desta câmera', value = bind 'camOn', enabled = bind 'camEditavel', width = 300 },
        },
        f:static_text { title = bind 'camInfo', text_color = CINZA, width = LARG, height_in_lines = 1 },
        f:group_box(linhasPainel),
        f:row {
          f:static_text { title = 'Notas:', width = 60 },
          f:edit_field { value = bind 'camNotas', width = LARG - 80, enabled = bind 'camEditavel' },
        },
        f:row {
          f:push_button { title = 'Zerar esta câmera', width = 200, enabled = bind 'camEditavel',
            action = function() for _, k in ipairs(PAINEL) do p['adj_' .. k.key] = 0 end end },
          f:push_button { title = 'Voltar à versão anterior', width = 220, enabled = bind 'camTemVersao',
            action = function(b) LrDialogs.stopModalWithResult(b, 'restaurar') end },
        },
        nota('As mudanças valem a partir do próximo Propagar. Cada mudança guarda a versão anterior, para voltar atrás.', LARG),
      }
    end

    -- ===== Aba Ajustes (duas colunas) =====
    local colunas = { { spacing = f:control_spacing(), width = COLUNA }, { spacing = f:control_spacing(), width = COLUNA } }
    local alterouAjuste = false
    local dentro = COLUNA - 24
    for _, g in ipairs(AJUSTES) do
      local linhas = { title = g.grupo, width = COLUNA, nota(g.ajuda, dentro) }
      for _, it in ipairs(g.itens) do
        local chave = 'set_' .. it.key
        p[chave] = tonumber(settings[it.key]) or tonumber(defaults[it.key]) or it.min
        p:addObserver(chave, function() alterouAjuste = true end)
        linhas[#linhas + 1] = f:row {
          f:static_text { title = it.nome, width = 140 },
          f:slider { value = bind(chave), min = it.min, max = it.max, integral = it.casas == 0, width = 90 },
          f:edit_field { value = bind(chave), min = it.min, max = it.max, precision = it.casas, width = 52 },
          f:static_text { title = 'padrão ' .. numero(defaults[it.key], it.casas), text_color = CINZA, width = 72 },
        }
      end
      local col = colunas[g.coluna]
      col[#col + 1] = f:group_box(linhas)
    end
    local abaAjustes = f:column {
      spacing = f:control_spacing(),
      width = LARG,
      f:row { spacing = 20, f:column(colunas[1]), f:column(colunas[2]) },
      f:row {
        f:push_button { title = 'Voltar aos padrões', width = 200,
          action = function(b) LrDialogs.stopModalWithResult(b, 'padroes') end },
        f:static_text { title = 'Os padrões foram ajustados no projeto teste.', text_color = CINZA, width = LARG - 220 },
      },
    }

    -- ===== Aba Histórico =====
    local hist = cfg.history or {}
    local abaHistorico
    -- colunas: título, largura (pontos)
    local COLS = { { 'Quando', 100 }, { 'Catálogo', 150 }, { 'Fotos', 60 }, { 'Alta · Média · Baixa', 170 },
      { 'Âncoras', 80 }, { 'Outra câmera', 110 } }
    if #hist == 0 then
      abaHistorico = f:column { width = LARG, nota('Nenhuma propagação ainda.', LARG) }
    else
      local function celula(t, i, negrito)
        return f:static_text { title = t, width = COLS[i][2], font = negrito and '<system/bold>' or nil, truncation = 'middle' }
      end
      local cab = { spacing = 6 }
      for i, c in ipairs(COLS) do cab[#cab + 1] = celula(c[1], i, true) end
      local linhas = { spacing = f:label_spacing(), f:row(cab) }
      for _, h in ipairs(hist) do
        local st = h.stats or {}
        local cat = h.catalog and LrPathUtils.removeExtension(LrPathUtils.leafName(h.catalog)) or '?'
        linhas[#linhas + 1] = f:row {
          spacing = 6,
          celula(dataLocal(h.date), 1),
          celula(cat, 2),
          celula(tostring(st.targets or 0), 3),
          celula(string.format('%d · %d · %d', st.alta or 0, st.media or 0, st.baixa or 0), 4),
          celula(string.format('%d de %d', st.anchorsUsed or 0, st.anchors or 0), 5),
          celula(tostring(st.otherCamera or 0), 6),
        }
      end
      abaHistorico = f:column {
        spacing = f:control_spacing(),
        width = LARG,
        nota('As últimas propagações, da mais recente para a mais antiga. "Outra câmera" = fotos que usaram âncora de outra câmera.', LARG),
        f:scrolled_view { width = LARG, height = 380, horizontal_scroller = false, f:column(linhas) },
      }
    end

    -- ===== Aba Cache =====
    -- Calibração (guardada, sincronizada) e cache (um botão só).
    local temp = est.temporarios or { bytes = 0, arquivos = 0 }
    local totalCache = tonumber(temp.bytes) or 0
    for _, c in ipairs(cfg.cache or {}) do totalCache = totalCache + (tonumber(c.bytes) or 0) end
    local pastaCal = Engine.pastaCalibracao()
    local abaCache = f:column {
      spacing = f:control_spacing(),
      width = LARG,
      f:group_box {
        title = 'Calibração', width = LARG,
        nota('Câmeras e ajustes do motor. Ficam na pasta Calibração, ao lado do plugin, sincronizada pelo iCloud. O cache nunca mexe nela.'),
        f:row {
          f:static_text { title = pastaCal, width = CAIXA - 200, truncation = 'middle' },
          f:push_button { title = 'Mostrar no Finder', width = 190,
            action = function() LrShell.revealInShell(pastaCal) end },
        },
      },
      f:group_box {
        title = 'Cache', width = LARG,
        nota('Medidas das fotos, registros das rodadas, As Shot guardado, histórico e arquivos temporários. A calibração e os ajustes do motor ficam.'),
        texto('Para analisar de novo depois de limpar, as fotos precisam estar sem edição (Revelação > Configurações > Redefinir). Foto editada ou com rótulo azul não é medida.', LARANJA),
        f:row {
          f:static_text { title = 'Ocupando ' .. Config.tamanho(totalCache), font = '<system/bold>', width = CAIXA - 200 },
          botao('Limpar cache…', 'limparCache', totalCache > 0, 190),
        },
      },
    }

    -- ===== Montagem =====
    local corpo = {
      spacing = f:control_spacing(),
      bind_to_object = p,
      f:column {
        spacing = f:label_spacing(),
        f:static_text { title = 'Auri Edits', font = '<system/bold>' },
        texto(string.format('%s%s · %s', (#(est.nomes or {}) > 0 and (table.concat(est.nomes, ', ') .. ' · ') or ''),
          plural(total, 'foto', 'fotos'), textoCameras(res)), CINZA, LARG),
      },
    }
    if est.aviso then corpo[#corpo + 1] = texto(est.aviso, est.corAviso or VERDE, LARG) end
    corpo[#corpo + 1] = f:tab_view {
      value = bind 'aba',
      f:tab_view_item { title = 'Projeto', identifier = 'projeto', projeto },
      f:tab_view_item { title = 'Câmeras', identifier = 'cameras', abaCameras },
      f:tab_view_item { title = 'Ajustes', identifier = 'ajustes', abaAjustes },
      f:tab_view_item { title = 'Histórico', identifier = 'historico', abaHistorico },
      f:tab_view_item { title = 'Cache', identifier = 'cache', abaCache },
    }

    local acao = LrDialogs.presentModalDialog {
      title = 'Auri Edits', contents = f:column(corpo),
      actionVerb = 'Salvar e fechar', cancelVerb = 'Cancelar',
    }
    prefs.sensibilidadeCenas = p.sens
    prefs.aba = p.aba
    prefs.camera = p.cam
    if acao == 'cancel' then return { acao = 'cancel' } end

    -- O que mudou nas abas Câmeras e Ajustes.
    local mudancas, mudou = { cameras = {} }, false
    for modelo, e in pairs(estado) do
      local o = original[modelo]
      local diferente = e.enabled ~= o.enabled or e.notes ~= o.notes
      for _, k in ipairs(PAINEL) do if e.adj[k.key] ~= o.adj[k.key] then diferente = true end end
      if diferente and not porModelo[modelo].isReference then
        local adj = {}
        for _, k in ipairs(PAINEL) do if e.adj[k.key] ~= 0 then adj[k.key] = e.adj[k.key] end end
        mudancas.cameras[#mudancas.cameras + 1] = { model = modelo, enabled = e.enabled, notes = e.notes, adjustments = adj }
        mudou = true
      end
    end
    if alterouAjuste then
      local s = {}
      for k, v in pairs(settings) do s[k] = v end
      for _, g in ipairs(AJUSTES) do for _, it in ipairs(g.itens) do s[it.key] = tonumber(p['set_' .. it.key]) end end
      mudancas.settings = s
      mudou = true
    end
    if acao == 'restaurar' and p.cam then
      -- voltar à versão anterior descarta o que foi mexido agora nesta câmera
      for i = #mudancas.cameras, 1, -1 do
        if mudancas.cameras[i].model == p.cam then table.remove(mudancas.cameras, i) end
      end
      mudancas.restore = { p.cam }; mudou = true
    end
    if acao == 'padroes' then mudancas.settings = nil; mudancas.resetSettings = true; mudou = true end
    if acao == 'adicionarCameras' and #fora > 0 then mudancas.add = fora; mudou = true end
    if #mudancas.cameras == 0 then mudancas.cameras = nil end
    return { acao = acao, mudancas = mudou and mudancas or nil, total = totalCache, cache = cfg.cache or {} }
  end)
end

-- Fluxo ---------------------------------------------------------------------------

local function janela()
  local catalog = Comum.catalogo()
  if not Engine.path() then
    LrDialogs.message('O motor do Auri Edits não foi encontrado.', Comum.motorAusente(), 'critical')
    return
  end
  local fotos, nomes = Comum.fotosDoProjeto(catalog)
  if #fotos == 0 then
    LrDialogs.message('Nenhuma foto', 'Abra a pasta do projeto na Biblioteca (ou selecione uma foto dela) e abra o Auri Edits de novo.', 'info')
    return
  end

  local aviso, corAviso
  while true do
    local res, porId, n = Passos.cenas(catalog, fotos)
    if not res then
      LrDialogs.message('Auri Edits: o motor não respondeu', tostring(porId), 'critical')
      return
    end
    local cfg, erroCfg = Config.ler(catalog:getPath())
    if not cfg then
      aviso, corAviso = 'Não consegui ler as câmeras e os ajustes: ' .. tostring(erroCfg), LARANJA
      cfg = {}
    end
    local r = mostrarJanela { res = res, n = n, nomes = nomes, cfg = cfg, aviso = aviso,
      corAviso = corAviso, temColecao = Cenas.colecao(catalog) ~= nil, temporarios = Config.temporarios(),
      nSelecionadas = #Comum.fotosSelecionadas(catalog) } or {}
    local acao, mudancas = r.acao, r.mudancas
    aviso, corAviso = nil, nil

    -- Grava o que mudou nas abas antes de qualquer passo.
    if mudancas then
      local ok, erro = Config.gravar(mudancas, catalog:getPath())
      if ok then
        aviso, corAviso = 'Mudanças salvas.', VERDE
      else
        aviso, corAviso = 'Não consegui salvar as mudanças: ' .. tostring(erro), LARANJA
      end
    end

    if acao == 'analisar' then
      local texto, ok = Passos.analisar(catalog, fotos)
      aviso, corAviso = texto, ok and VERDE or LARANJA
    elseif acao == 'analisarSel' then
      local sel = Comum.fotosSelecionadas(catalog)
      if #sel == 0 then
        aviso, corAviso = 'Selecione na Biblioteca as fotos que quer analisar.', LARANJA
      else
        local texto, ok = Passos.analisar(catalog, sel, true)
        aviso, corAviso = texto, ok and VERDE or LARANJA
      end
    elseif acao == 'mostrar' then
      local col = Cenas.colecao(catalog) or Cenas.montarColecao(catalog, porId, res.suggestedIds)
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
    elseif acao == 'limparCache' then
      local msg = 'Vão para o Lixo (' .. Config.tamanho(r.total) .. '): medidas das fotos, registros das rodadas, ' ..
        'As Shot guardado, histórico e arquivos temporários.\n\nFicam: a calibração das câmeras, os ajustes do motor ' ..
        'e as medidas das âncoras azuis deste projeto.\n\n' ..
        '⚠ Para analisar de novo, as outras fotos precisam estar sem edição (Revelação > Configurações > Redefinir). ' ..
        'Outros projetos em andamento também precisam disso. As correções feitas à mão deixam de ser reconhecidas no próximo Propagar.'
      if LrDialogs.confirm('Limpar o cache do Auri Edits?', msg, 'Limpar cache', 'Cancelar') == 'ok' then
        local ids = {}
        for _, c in ipairs(r.cache or {}) do ids[#ids + 1] = c.id end
        local okL, erroL = true, nil
        -- As medidas das âncoras azuis ficam: foto já editada não pode ser medida de novo.
        local manter = {}
        for _, p in pairs(porId or {}) do
          if p.item and p.item.isAnchor and p.item.path then manter[#manter + 1] = p.item.path end
        end
        if #ids > 0 then okL, erroL = Config.gravar({ clearCache = ids, keepPaths = manter }, catalog:getPath()) end
        Config.limparTemporarios()
        if okL then
          aviso, corAviso = 'Cache limpo (' .. Config.tamanho(r.total) .. ' foram para o Lixo).', VERDE
        else
          aviso, corAviso = 'Não consegui limpar o cache: ' .. tostring(erroL), LARANJA
        end
      end
    elseif acao == 'restaurar' or acao == 'padroes' or acao == 'adicionarCameras' then
      -- reabre a janela na mesma aba, com os valores novos
    else
      -- Salvar e fechar (ou Cancelar)
      if mudancas and corAviso == LARANJA then LrDialogs.message('Auri Edits', aviso, 'warning') end
      return
    end
  end
end

LrTasks.startAsyncTask(function()
  local ok, err = LrTasks.pcall(janela)
  if not ok then LrDialogs.message('Auri Edits: algo deu errado', tostring(err), 'critical') end
end)
