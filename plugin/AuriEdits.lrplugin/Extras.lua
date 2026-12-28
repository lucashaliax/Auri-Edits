--[[
Extras.lua: as caixas abertas pelas Preferências da janela.

cameras    · painel Calibração de cada câmera, aplicado em todas as fotos dela
historico  · as últimas propagações
limparCache · manda para o Lixo as medidas e os registros (a calibração fica)

Layout: larguras fixas em pontos e textos com o número de linhas calculado, para nada
quebrar no meio nem ficar cortado.
]]
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrFunctionContext = import 'LrFunctionContext'
local LrColor = import 'LrColor'
local LrDate = import 'LrDate'
local LrPathUtils = import 'LrPathUtils'

local Comum = require 'Comum'
local Config = require 'Config'
local plural = Comum.plural
local T = require('Idioma').T

local Extras = {}

local CINZA = LrColor(0.45, 0.45, 0.45)
local LARANJA = LrColor(0.8, 0.4, 0.05)

local LARG = 700            -- largura útil das caixas
local PT_POR_LETRA = 6.6    -- largura média de uma letra na fonte do sistema (com folga)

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
  return LrDate.timeToUserFormat(t, T '%d/%m %H:%M')
end

local function texto(f, t, cor)
  return f:static_text { title = t, text_color = cor or CINZA, width = LARG, height_in_lines = linhasPara(t, LARG) }
end

-- A configuração do motor, ou nil depois de avisar o erro.
local function lerConfig(catalog)
  local cfg, erro = Config.ler(catalog:getPath())
  if not cfg then LrDialogs.message(T 'Não consegui ler as câmeras e o histórico', tostring(erro), 'critical') end
  return cfg
end

-- Mostra as câmeras. Devolve a ação e as mudanças a gravar (nil se nada mudou). fora = câmeras do projeto sem calibração.
local function mostrarCameras(cfg, fora, escolhida)
  return LrFunctionContext.callWithContext('auriCameras', function(context)
    local f = LrView.osFactory()
    local bind = LrView.bind
    local p = LrBinding.makePropertyTable(context)
    local cameras = (cfg.library or {}).cameras or {}

    -- Valores editados de cada câmera (a caixa mostra uma câmera por vez).
    local estado, original, itensCam, porModelo = {}, {}, {}, {}
    for _, c in ipairs(cameras) do
      porModelo[c.model] = c
      local adj = {}
      for _, k in ipairs(PAINEL) do adj[k.key] = tonumber((c.adjustments or {})[k.key]) or 0 end
      estado[c.model] = { enabled = c.enabled ~= false, notes = c.notes or '', adj = adj }
      local copia = {}
      for k, v in pairs(adj) do copia[k] = v end
      original[c.model] = { enabled = c.enabled ~= false, notes = c.notes or '', adj = copia }
      itensCam[#itensCam + 1] = { title = Config.nomeCurto(c.model) .. (c.isReference and T '  (referência)' or ''), value = c.model }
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
        props.camInfo = T 'Câmera de referência: as outras são calibradas para ficar com a cor desta. Ela nunca recebe correção.'
      else
        props.camInfo = ((c.updated and c.updated ~= '') and T('Atualizada em %s', c.updated) or T 'Sem data') ..
          (#hist > 0 and (' · ' .. plural(#hist, 'versão anterior guardada', 'versões anteriores guardadas')) or '')
      end
    end

    p.cam = escolhida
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

    local linhasPainel = { title = T 'Painel Calibração', width = LARG, spacing = f:control_spacing() }
    for _, k in ipairs(PAINEL) do
      linhasPainel[#linhasPainel + 1] = f:row {
        f:static_text { title = T(k.nome), width = 170 },
        f:slider { value = bind('adj_' .. k.key), min = -50, max = 50, integral = true, width = 360,
          enabled = bind 'camEditavel' },
        f:edit_field { value = bind('adj_' .. k.key), min = -100, max = 100, precision = 0, width = 60,
          enabled = bind 'camEditavel' },
      }
    end

    local corpo = {
      spacing = f:control_spacing(),
      bind_to_object = p,
      width = LARG,
      texto(f, T 'Cada câmera recebe estes valores do painel Calibração em todas as fotos, inclusive nas fotos-guia. Temperatura e tint não mudam aqui: entre câmeras, o balanço de branco segue o As Shot de cada uma.'),
    }
    if #fora > 0 then
      local curtos = {}
      for _, m in ipairs(fora) do curtos[#curtos + 1] = Config.nomeCurto(m) end
      corpo[#corpo + 1] = f:row {
        f:static_text { title = T 'Neste projeto, sem calibração: ' .. table.concat(curtos, ', ') .. '.', text_color = LARANJA, width = LARG - 130 },
        f:push_button { title = T 'Adicionar', width = 110, action = function(b) LrDialogs.stopModalWithResult(b, 'adicionar') end },
      }
    end
    if #cameras == 0 then
      corpo[#corpo + 1] = texto(f, T 'Nenhuma câmera cadastrada.')
    else
      for _, v in ipairs {
        f:row {
          f:static_text { title = T 'Câmera:', width = 60 },
          f:popup_menu { items = itensCam, value = bind 'cam', width = 240 },
          f:spacer { width = 20 },
          f:checkbox { title = T 'Usar a calibração desta câmera', value = bind 'camOn', enabled = bind 'camEditavel', width = 300 },
        },
        f:static_text { title = bind 'camInfo', text_color = CINZA, width = LARG, height_in_lines = 1 },
        f:group_box(linhasPainel),
        f:row {
          f:static_text { title = T 'Notas:', width = 60 },
          f:edit_field { value = bind 'camNotas', width = LARG - 80, enabled = bind 'camEditavel' },
        },
        f:row {
          f:push_button { title = T 'Zerar esta câmera', width = 200, enabled = bind 'camEditavel',
            action = function() for _, k in ipairs(PAINEL) do p['adj_' .. k.key] = 0 end end },
          f:push_button { title = T 'Voltar à versão anterior', width = 220, enabled = bind 'camTemVersao',
            action = function(b) LrDialogs.stopModalWithResult(b, 'restaurar') end },
        },
        texto(f, T 'As mudanças valem a partir do próximo Propagar. Cada mudança guarda a versão anterior, para voltar atrás.'),
      } do corpo[#corpo + 1] = v end
    end

    local acao = LrDialogs.presentModalDialog {
      title = T 'Cores das câmeras', contents = f:column(corpo), actionVerb = T 'Salvar', cancelVerb = T 'Cancelar',
    }
    if acao == 'cancel' then return acao end

    -- O que mudou.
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
    if acao == 'restaurar' and p.cam then
      -- voltar à versão anterior descarta o que foi mexido agora nesta câmera
      for i = #mudancas.cameras, 1, -1 do
        if mudancas.cameras[i].model == p.cam then table.remove(mudancas.cameras, i) end
      end
      mudancas.restore = { p.cam }; mudou = true
    end
    if acao == 'adicionar' then mudancas.add = fora; mudou = true end
    if #mudancas.cameras == 0 then mudancas.cameras = nil end
    return acao, mudou and mudancas or nil, p.cam
  end)
end

-- modelos: câmeras usadas no projeto.
function Extras.cameras(catalog, modelos)
  local cfg, escolhida = lerConfig(catalog), nil
  while cfg do
    local acao, mudancas, cam = mostrarCameras(cfg, Config.foraDaBiblioteca(cfg, modelos), escolhida)
    if mudancas then
      local nova, erro = Config.gravar(mudancas, catalog:getPath())
      if not nova then LrDialogs.message(T 'Não consegui salvar as mudanças', tostring(erro), 'critical'); return end
      cfg = nova
    end
    -- Adicionar e Voltar à versão anterior reabrem a caixa com os valores novos.
    if acao ~= 'adicionar' and acao ~= 'restaurar' then return end
    escolhida = cam
  end
end

function Extras.historico(catalog)
  local cfg = lerConfig(catalog)
  if not cfg then return end
  local hist = cfg.history or {}
  if #hist == 0 then
    LrDialogs.message(T 'Histórico', T 'Nenhuma propagação ainda.', 'info')
    return
  end
  local f = LrView.osFactory()
  -- colunas: título, largura (pontos)
  local COLS = { { 'Quando', 100 }, { 'Catálogo', 150 }, { 'Fotos', 60 }, { 'Alta · Média · Baixa', 170 },
    { 'Fotos-guia', 90 }, { 'Outra câmera', 110 } }
  local function celula(t, i, negrito)
    return f:static_text { title = t, width = COLS[i][2], font = negrito and '<system/bold>' or nil, truncation = 'middle' }
  end
  local cab = { spacing = 6 }
  for i, c in ipairs(COLS) do cab[#cab + 1] = celula(T(c[1]), i, true) end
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
      celula(T('%d de %d', st.anchorsUsed or 0, st.anchors or 0), 5),
      celula(tostring(st.otherCamera or 0), 6),
    }
  end
  LrDialogs.presentModalDialog {
    title = T 'Histórico', cancelVerb = '< exclude >', actionVerb = T 'Fechar',
    contents = f:column {
      spacing = f:control_spacing(),
      width = LARG,
      texto(f, T 'As últimas propagações, da mais recente para a mais antiga. “Outra câmera” = fotos que usaram foto-guia de outra câmera.'),
      f:scrolled_view { width = LARG, height = 380, horizontal_scroller = false, f:column(linhas) },
    },
  }
end

function Extras.limparCache(catalog)
  local cfg = lerConfig(catalog)
  if not cfg then return end
  local total, ids = tonumber(Config.temporarios().bytes) or 0, {}
  for _, c in ipairs(cfg.cache or {}) do
    total = total + (tonumber(c.bytes) or 0)
    ids[#ids + 1] = c.id
  end
  if total == 0 then
    LrDialogs.message(T 'Limpar cache', T 'O cache já está vazio.', 'info')
    return
  end
  local msg = T('Vão para o Lixo (%s): medidas das fotos, registros das rodadas, As Shot guardado, histórico e arquivos temporários.\n\nFicam: a calibração das câmeras, os ajustes do motor e as medidas das fotos-guia azuis deste projeto.\n\n⚠ Para preparar de novo, as outras fotos precisam estar sem edição (Revelação > Configurações > Redefinir). Outros projetos em andamento também precisam disso. No próximo Propagar, toda foto já editada conta como corrigida à mão: para refazer, desmarque “Não mexer nas que corrigi à mão”.', Config.tamanho(total))
  if LrDialogs.confirm(T 'Limpar o cache do Auri Edits?', msg, T 'Limpar cache', T 'Cancelar') ~= 'ok' then return end
  -- As medidas das fotos-guia azuis ficam: foto já editada não pode ser medida de novo.
  local manter = {}
  for _, item in ipairs((Comum.coletar(catalog, (Comum.fotosDoProjeto(catalog))))) do
    if item.isAnchor and item.path then manter[#manter + 1] = item.path end
  end
  local ok, erro = true, nil
  if #ids > 0 then ok, erro = Config.gravar({ clearCache = ids, keepPaths = manter }, catalog:getPath()) end
  if not ok then LrDialogs.message(T 'Não consegui limpar o cache', tostring(erro), 'critical'); return end
  Config.limparTemporarios()
  LrDialogs.message(T 'Cache limpo', T('%s foram para o Lixo.', Config.tamanho(total)), 'info')
end

return Extras
