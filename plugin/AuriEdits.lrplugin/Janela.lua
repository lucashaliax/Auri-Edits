--[[
Janela.lua: as peças da janela do Auri Edits (visual analógico do Select), feitas com o que o Lightroom desenha:
imagens prontas (img/, geradas por plugin/desenhos/gerar.sh), textos por cima e mostrar/esconder.

O que é fixo (títulos, etiquetas, botões, bilhetes) já vem pintado nas imagens. Aqui entram só o que muda e as
áreas de clique. As posições são em pontos, a partir do canto da janela; plugin/desenhos/.gerado/medidas.txt
mostra onde cada texto fica no desenho (somar 94 na altura: é o tamanho da faixa do topo).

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

local Janela = {}

local f = LrView.osFactory()
local bind = LrView.bind

local LARG, ALT, TOPO = 372, 676, 94 -- a janela e a faixa do topo (nome do projeto e abas)
local X, UTIL = 34, 304              -- começo e largura do conteúdo da ficha
Janela.LARG, Janela.ALT, Janela.X, Janela.UTIL = LARG, ALT, X, UTIL

local function cor(hex)
  return LrColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
end
local TEMAS = {
  claro = { fundo = cor 'ECE8DF', texto = cor '2B2925', cinza = cor '5F594E' },
  escuro = { fundo = cor '1B1916', texto = cor 'ECE5D5', cinza = cor 'A69E8C' },
}
local PAPEL = cor '2B2925' -- texto sobre a etiqueta do projeto, que é clara nos dois temas

local tema, temFontes = 'claro', false

-- Escolhe o tema do Mac e empresta as fontes ao Lightroom. Chamar dentro de uma tarefa, antes de montar.
-- A janela fica com o tema de quando foi aberta.
function Janela.preparar()
  local escuro = LrTasks.execute('/usr/bin/defaults read -g AppleInterfaceStyle 2>/dev/null | /usr/bin/grep -q Dark') == 0
  tema = escuro and 'escuro' or 'claro'
  -- As fontes valem até o fim da sessão do Mac e não são instaladas. Sem elas, vai a fonte do sistema.
  temFontes = Engine.run({ 'fontes', LrPathUtils.child(_PLUGIN.path, 'fontes') },
    LrPathUtils.child(LrPathUtils.getStandardFilePath('temp'), 'auri-edits-fontes.txt'))
  Janela.FUNDO = TEMAS[tema].fundo
  Janela.zonas = {}
end

-- Imagem do tema atual; comum = as que valem para os dois (réguas).
function Janela.arquivo(nome, comum)
  return _PLUGIN:resourceId('img/' .. (comum and '' or tema .. '/') .. nome .. '.png')
end

local function fonte(tam, peso)
  if temFontes then return { name = peso == 'Mono' and 'SpaceMono-Regular' or 'Outfit-' .. (peso or 'Regular'), size = tam } end
  return (peso == 'Bold' or peso == 'ExtraBold') and '<system/bold>' or '<system>'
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

-- t: texto ou bind. o: { tam, peso, cinza, cor, linhas, lado, corta }
function Janela.texto(x, y, larg, t, o)
  o = o or {}
  return em(x, y, f:static_text { title = t, width = larg, height_in_lines = o.linhas or 1, font = fonte(o.tam or 14, o.peso),
    text_color = o.cor or (o.cinza and TEMAS[tema].cinza) or TEMAS[tema].texto, alignment = o.lado or 'left',
    truncation = o.corta })
end
local texto = Janela.texto

-- Peças de tela -------------------------------------------------------------------

-- Opções do trilho: a imagem da escolhida aparece embaixo do nome. n = quantas; y = começo do trilho.
local OPCAO = { [2] = 149, [3] = 99, [4] = 74 }
local function inicio(n, i) return X + math.floor((UTIL - n * OPCAO[n]) / 2) + (i - 1) * OPCAO[n] end
-- nomes: texto, ou { texto, bind da quantidade } nas de duas opções.
function Janela.seletor(chave, y, nomes)
  local n, itens = #nomes, {}
  for i in ipairs(nomes) do
    itens[#itens + 1] = quando(chave, function(v) return v == i end, img(inicio(n, i) - 2, y + 1, OPCAO[n] + 4, 37, 'opcao' .. n))
  end
  for i, nome in ipairs(nomes) do
    if type(nome) == 'table' then
      itens[#itens + 1] = texto(inicio(n, i), y + 10, 107, nome[1], { peso = 'Medium', lado = 'right' })
      itens[#itens + 1] = texto(inicio(n, i) + 109, y + 10, 38, nome[2], { tam = 12, peso = 'Mono', cinza = true })
    else
      itens[#itens + 1] = texto(inicio(n, i), y + 10, OPCAO[n], nome, { peso = 'Medium', lado = 'center' })
    end
  end
  return pilha(LARG, ALT, itens)
end
function Janela.zonasSeletor(p, chave, y, nomes)
  local z = {}
  for i, nome in ipairs(nomes) do
    z[i] = { inicio(#nomes, i), y + 3, OPCAO[#nomes], 32, type(nome) == 'table' and nome[1] or nome, function() p[chave] = i end }
  end
  return unpack(z)
end

function Janela.nota(y, t) return texto(X, y, UTIL, t, { tam = 13, cinza = true }) end

-- O quadradinho vazio já está pintado; a imagem é ele marcado. y = começo da linha.
function Janela.marcado(chave, y) return quando(chave, function(v) return v end, img(X, y + 8, 18, 18, 'marcado')) end

-- Número grande e, logo depois dele, um texto menor. O Lightroom não encosta um texto no outro sozinho,
-- então há uma versão para cada quantidade de algarismos.
function Janela.numero(chave, resto, x, y, tam, o)
  local itens = {}
  for n = 1, 4 do
    itens[n] = quando(chave, function(v) return #(v or '') == n end,
      texto(x, y, math.ceil(n * tam * 0.62) + 6, bind(chave), { tam = tam, peso = 'ExtraBold' }),
      texto(x + math.ceil(n * tam * 0.575) + o.vao, y + o.desce, UTIL - n * tam * 0.6, bind(resto), { tam = o.tam, peso = 'Bold' }))
  end
  return pilha(LARG, ALT, itens)
end

-- A parte cheia da régua de progresso (a régua está pintada no fundo).
function Janela.regua(y, chave) return em(X, y, f:picture { value = chave, width = UTIL, height = 6 }) end

-- Adesivos azuis nos 12 cromos da aba Editar: quantos a chave disser.
local ADESIVOS = { { 67, 114 }, { 120, 115 }, { 173, 116 }, { 224, 115 }, { 276, 115 }, { 328, 115 },
  { 68, 168 }, { 119, 167 }, { 173, 169 }, { 224, 168 }, { 276, 168 }, { 328, 168 } }
Janela.CROMOS = #ADESIVOS
function Janela.adesivos(chave)
  local itens = {}
  for i, p in ipairs(ADESIVOS) do
    itens[i] = quando(chave, function(v) return (v or 0) >= i end, img(p[1], p[2], 9, 9, 'adesivo'))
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

-- Os botões do rodapé: um (y = 617) ou dois (569 e 619).
function Janela.botao(y, nome, acao) return { 18, y, 336, 42, nome, acao } end
-- Linha clicável da ficha.
function Janela.linha(y, nome, acao) return { X, y, UTIL, 34, nome, acao } end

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
  local topo = { { 326, 9, 34, 33, 'Preferências', ajustes, 'Preferências' } }
  for i, nome in ipairs(passos) do topo[#topo + 1] = { 8 + (i - 1) * 86, 52, 86, 41, nome, function() ir(i) end } end
  return f:view { bind_to_object = p, margin = 0, spacing = 0, pilha(LARG, ALT, {
    em(0, 0, f:picture { value = bind 'topo', width = LARG, height = TOPO }),
    em(0, TOPO, f:picture { value = bind 'corpo', width = LARG, height = ALT - TOPO }),
    texto(26, 14, 190, bind 'projeto', { tam = 17, peso = 'Bold', cor = PAPEL, corta = 'middle' }),
    texto(222, 16, 94, bind 'fotos', { tam = 12, peso = 'Mono', cinza = true, lado = 'right' }),
    pilha(LARG, ALT, textos),
    f:column { spacing = 0, margin = 0, cliques('topo', 0, TOPO, topo), pilha(LARG, ALT - TOPO, zonas) },
  }) }
end

return Janela
