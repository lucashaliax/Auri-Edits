--[[
Janela.lua: as peças da janela do Auri Edits (visual Mira), feitas com o que o Lightroom desenha:
imagens prontas (img/, geradas por plugin/desenhos/gerar.sh), textos por cima e mostrar/esconder.

O que é fixo (títulos, rótulos, botões, avisos) já vem pintado nas imagens. Aqui entram só o que muda e as
áreas de clique. As posições são em pontos, a partir do canto da janela; plugin/desenhos/.gerado/medidas.txt
mostra onde cada texto fica no desenho (somar 100 na altura: é o tamanho da faixa do topo).

Regras do Lightroom no Mac que estas peças seguem:
- numa pilha (place = 'overlapping') o último item fica por cima; por isso as áreas de clique são as últimas;
- "visible" só funciona em molduras (f:view), não em linhas e colunas;
- áreas de clique nunca se sobrepõem, senão a de cima rouba o clique da de baixo;
- não dá para girar texto nem mudar o desenho ao passar o mouse.
]]
local LrView = import 'LrView'
local LrColor = import 'LrColor'
local LrPathUtils = import 'LrPathUtils'
local LrTasks = import 'LrTasks'

local Engine = require 'Engine'
local Idioma = require 'Idioma'

local Janela = {}

local f = LrView.osFactory()
local bind = LrView.bind
local T = Idioma.T

local LARG, ALT, TOPO = 372, 556, 100 -- a janela e a faixa do topo (nome do projeto e passos)
local X, UTIL = 20, 332               -- começo e largura do conteúdo
local BOTAO = ALT - 44                -- altura dos botões do rodapé
Janela.LARG, Janela.ALT, Janela.X, Janela.UTIL = LARG, ALT, X, UTIL

local function cor(hex)
  return LrColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
end
local TEMAS = {
  claro = { fundo = cor 'E1E2E3', texto = cor '1B1C1D', cinza = cor '36383A', apagado = cor '55585B', tinta = cor 'F3F4F5' },
  grafite = { fundo = cor '2A2A28', texto = cor 'EFECE5', cinza = cor 'D4D0C7', apagado = cor 'BAB6AD', tinta = cor '1E1E1C' },
}

local tema, temFontes = 'grafite', false

-- As escolhas de aparência, na ordem do seletor. Sistema: Mac no claro = claro; Mac no escuro = grafite.
Janela.APARENCIAS = { 'sistema', 'claro', 'grafite' }
function Janela.temaDe(aparencia)
  if TEMAS[aparencia] then return aparencia end
  local escuro = LrTasks.execute('/usr/bin/defaults read -g AppleInterfaceStyle 2>/dev/null | /usr/bin/grep -q Dark') == 0
  return escuro and 'grafite' or 'claro'
end

function Janela.tema() return tema end

-- Escolhe o tema e empresta as fontes ao Lightroom. Chamar dentro de uma tarefa, antes de montar.
-- A janela fica com o tema e o idioma de quando foi aberta: para trocar, ela reabre.
function Janela.preparar(aparencia)
  tema = Janela.temaDe(aparencia)
  -- As fontes valem até o fim da sessão do Mac e não são instaladas. Sem elas, vai a fonte do sistema.
  temFontes = Engine.run({ 'fontes', LrPathUtils.child(_PLUGIN.path, 'fontes') },
    LrPathUtils.child(LrPathUtils.getStandardFilePath('temp'), 'auri-edits-fontes.txt'))
  Janela.FUNDO = TEMAS[tema].fundo
  Janela.zonas = {}
end

-- Imagem do tema atual. As que têm texto pintado ficam numa pasta por idioma.
local SEM_TEXTO = { cheia = true, barra = true, vaivem = true, acao = true, marcado = true, azul = true, caixa = true }
function Janela.arquivo(nome)
  local pasta = SEM_TEXTO[nome:match('^%l+')] and '' or Idioma.atual() .. '/'
  return _PLUGIN:resourceId('img/' .. tema .. '/' .. pasta .. nome .. '.png')
end

local FONTES = { Regular = 'InterTight-Regular', Medium = 'InterTight-Regular_Medium', SemiBold = 'InterTight-Regular_SemiBold',
  Mono = 'IBMPlexMono-Regular', MonoMedium = 'IBMPlexMono-Medium' }
local function fonte(tam, peso)
  if temFontes then return { name = FONTES[peso or 'Regular'], size = tam } end
  return (peso == 'SemiBold' or peso == 'MonoMedium') and '<system/bold>' or '<system>'
end

local function pilha(larg, alt, itens)
  itens.place, itens.width, itens.height, itens.margin, itens.spacing = 'overlapping', larg, alt, 0, 0
  return f:view(itens)
end

-- Põe uma peça a x, y do canto da janela.
local function em(x, y, peca) return f:view { margin = 0, margin_left = x, margin_top = y, spacing = 0, peca } end

-- Mostra as peças só quando teste(valor da chave) for verdadeiro.
local function quando(chave, teste, ...)
  return f:view { visible = bind { key = chave, transform = function(v) return teste(v) and true or false end },
    width = LARG, height = ALT, margin = 0, spacing = 0, pilha(LARG, ALT, { ... }) }
end
Janela.quando = quando

-- Imagem: nome do arquivo (sem .png) ou bind de um caminho.
function Janela.img(x, y, larg, alt, nome)
  return em(x, y, f:picture { value = type(nome) == 'string' and Janela.arquivo(nome) or nome, width = larg, height = alt })
end
local img = Janela.img

-- t: texto ou bind. o: { tam, peso, cinza, apagado, cor, linhas, lado, corta }
function Janela.texto(x, y, larg, t, o)
  o = o or {}
  return em(x, y, f:static_text { title = t, width = larg, height_in_lines = o.linhas or 1, font = fonte(o.tam or 12, o.peso),
    text_color = o.cor or (o.cinza and TEMAS[tema].cinza) or (o.apagado and TEMAS[tema].apagado) or TEMAS[tema].texto, alignment = o.lado or 'left',
    truncation = o.corta })
end
local texto = Janela.texto

-- Peças de tela -------------------------------------------------------------------

-- Seletor: os nomes estão pintados no fundo; a imagem da opção escolhida (op-conjunto-número) vai por cima. y = começo do trilho.
local OPCAO = { [2] = 163, [3] = 108, [4] = 81 }
local function inicio(n, i) return X + (UTIL - n * OPCAO[n]) / 2 + (i - 1) * OPCAO[n] end
function Janela.seletor(chave, y, nomes, conjunto)
  local n, itens = #nomes, {}
  for i in ipairs(nomes) do
    itens[i] = quando(chave, function(v) return v == i end, img(inicio(n, i), y + 3, OPCAO[n], 26, 'op-' .. (conjunto or chave) .. '-' .. i))
  end
  return pilha(LARG, ALT, itens)
end
function Janela.zonasSeletor(p, chave, y, nomes)
  local z = {}
  for i, nome in ipairs(nomes) do z[i] = { inicio(#nomes, i), y + 3, OPCAO[#nomes], 26, nome, function() p[chave] = i end } end
  return unpack(z)
end

function Janela.nota(y, t) return texto(X, y, UTIL, t, { tam = 11, apagado = true }) end

-- O quadradinho vazio já está pintado; a imagem é ele marcado. y = começo da linha.
function Janela.marcado(chave, y) return quando(chave, function(v) return v end, img(X, y + 7, 14, 14, 'marcado')) end

-- Número de destaque e, logo depois dele, um texto menor (com a bolinha azul, se bola). O Lightroom não encosta um
-- texto no outro sozinho, então há uma versão para cada tamanho de número (até 99.999).
function Janela.numero(chave, resto, y, bola)
  local itens = {}
  for n = 1, 6 do
    local x = X + n * 18 + 10
    itens[n] = quando(chave, function(v) return #(v or '') == n end,
      texto(X, y, n * 18 + 6, bind(chave), { tam = 30, peso = 'MonoMedium' }),
      texto(x + (bola and 15 or 0), y + 19, LARG - x - 40, bind(resto), { cinza = true }),
      bola and img(x, y + 23, 8, 8, 'azul') or nil)
  end
  return pilha(LARG, ALT, itens)
end

-- A parte cheia da barra de progresso (o trilho está pintado no fundo).
function Janela.barra(y, chave) return em(X, y, f:picture { value = chave, width = UTIL, height = 4 }) end

-- Botão que começa uma tarefa, com a quantidade de fotos no texto: a largura acompanha o tamanho do número.
local FOLGA = { 0, 8, 16, 16, 27, 35 }
function Janela.acao(chave, base, antes)
  local itens = {}
  for n, folga in ipairs(FOLGA) do
    local larg = base + folga
    local x = X + UTIL - larg
    itens[n] = quando(chave, function(v) return #(v or '') == n end, img(x, BOTAO, larg, 32, 'acao' .. larg),
      texto(x + 28, BOTAO + 8, larg - 30, bind { key = chave, transform = function(v) return antes .. ' ' .. (v or '') .. ' ' .. T(v == '1' and 'foto' or 'fotos') end },
        { peso = 'SemiBold', cor = TEMAS[tema].tinta }))
  end
  return pilha(LARG, ALT, itens)
end

-- Áreas de clique -------------------------------------------------------------------

-- lista de { x, y, largura, altura, nome, ação, dica }, de cima para baixo, sem se sobrepor. ini/fim: a faixa que ocupam.
local function cliques(onde, ini, fim, lista)
  local col, y = { spacing = 0, margin = 0 }, ini
  local i = 1
  while i <= #lista do
    local linha, x, topo, alt = { spacing = 0, margin = 0 }, 0, lista[i][2], lista[i][4]
    if topo < y then error('áreas de clique sobrepostas: ' .. lista[i][5]) end
    if topo > y then col[#col + 1] = f:spacer { width = LARG, height = topo - y } end
    while lista[i] and lista[i][2] == topo do
      local z = lista[i]
      if z[1] < x or z[4] ~= alt then error('áreas de clique desalinhadas: ' .. z[5]) end
      if z[1] > x then linha[#linha + 1] = f:spacer { width = z[1] - x, height = alt } end
      -- Um texto vazio é a única peça em que o Lightroom promete o clique.
      linha[#linha + 1] = f:static_text { title = ' ', width = z[3], height = alt, mouse_down = z[6], tooltip = z[7] }
      Janela.zonas[#Janela.zonas + 1] = { onde = onde, nome = z[5], acao = z[6] } -- para o simulador achar os botões
      x, i = z[1] + z[3], i + 1
    end
    col[#col + 1] = f:row(linha)
    y = topo + alt
  end
  if y < fim then col[#col + 1] = f:spacer { width = LARG, height = fim - y } end
  return f:column(col)
end

-- Botão do rodapé: x e largura.
function Janela.botao(x, larg, nome, acao) return { x, BOTAO, larg, 32, nome, acao } end
-- Linha clicável: 40 de altura nas listas, 28 nas caixas de marcar.
function Janela.linha(y, nome, acao, alt) return { X, y, UTIL, alt or 40, nome, acao } end

-- A janela inteira ------------------------------------------------------------------

-- p.topo e p.corpo guardam as imagens de fundo; p.tela, a tela visível. telas[nome] = { textos = {...}, cliques = {...} }.
function Janela.montar(p, passos, ir, ajustes, telas)
  local textos, zonas = {}, {}
  for nome, t in pairs(telas) do
    local function visivel(v) return v == nome end
    textos[#textos + 1] = quando('tela', visivel, unpack(t.textos))
    zonas[#zonas + 1] = f:view { visible = bind { key = 'tela', transform = visivel }, width = LARG, height = ALT - TOPO,
      margin = 0, spacing = 0, cliques(nome, TOPO, ALT, t.cliques) }
  end
  local topo = { { 332, 10, 28, 28, 'Preferências', ajustes, T 'Preferências' } }
  for i, nome in ipairs(passos) do topo[#topo + 1] = { inicio(4, i), 60, OPCAO[4], 32, nome, function() ir(i) end } end
  return f:view { bind_to_object = p, margin = 0, spacing = 0, pilha(LARG, ALT, {
    em(0, 0, f:picture { value = bind 'topo', width = LARG, height = TOPO }),
    em(0, TOPO, f:picture { value = bind 'corpo', width = LARG, height = ALT - TOPO }),
    texto(X, 14, 300, bind 'projeto', { tam = 16, peso = 'SemiBold', corta = 'middle' }),
    pilha(LARG, ALT, textos),
    f:column { spacing = 0, margin = 0, cliques('topo', 0, TOPO, topo), pilha(LARG, ALT - TOPO, zonas) },
  }) }
end

-- As páginas da primeira abertura: cada uma é uma imagem inteira (p.fundo). cliquesDe[página] = áreas de clique.
function Janela.montarGuia(p, cliquesDe)
  local zonas = {}
  for n, lista in ipairs(cliquesDe) do
    zonas[n] = f:view { visible = bind { key = 'pagina', transform = function(v) return v == n end }, width = LARG, height = ALT,
      margin = 0, spacing = 0, cliques(n, 0, ALT, lista) }
  end
  return f:view { bind_to_object = p, margin = 0, spacing = 0, pilha(LARG, ALT, {
    em(0, 0, f:picture { value = bind 'fundo', width = LARG, height = ALT }), pilha(LARG, ALT, zonas) }) }
end

return Janela
