--[[
Janela.lua: as peças da janela do Auri Edits (estilo do Select), feitas com o que o Lightroom desenha:
imagens prontas (img/, geradas por plugin/desenhos.swift), textos por cima e mostrar/esconder.

Regras do Lightroom no Mac que estas peças seguem:
- numa pilha (place = 'overlapping') o último item fica por cima; por isso a área de clique é a última;
- "visible" só funciona em molduras (f:view), não em linhas e colunas;
- peças lado a lado nunca se sobrepõem, senão a de cima rouba o clique da de baixo.
Medidas em pontos.
]]
local LrView = import 'LrView'
local LrColor = import 'LrColor'
local LrFileUtils = import 'LrFileUtils'
local LrPathUtils = import 'LrPathUtils'

local Janela = {}

local f = LrView.osFactory()
local bind = LrView.bind

Janela.LARG, Janela.ALT = 372, 676 -- tamanho da imagem de fundo
local UTIL = 340                   -- largura útil (16 de margem de cada lado)
Janela.UTIL = UTIL

local function cor(hex)
  return LrColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
end
Janela.FUNDO = cor '3a3a39'
local CLARO, CINZA, ESCURO, VERDE = cor 'f4f2ed', cor 'c6c4be', cor '222221', cor '6cc070'

-- A Jost é a fonte do Select. Mac sem ela usa a do sistema.
local temJost = LrFileUtils.exists(LrPathUtils.child(LrPathUtils.getStandardFilePath('home'), 'Library/Fonts/Jost-500.ttf')) == 'file'
local function fonte(tamanho, media)
  if temJost then return { name = media and 'Jost-Medium' or 'Jost-Regular', size = tamanho } end
  return media and '<system/bold>' or '<system>'
end

function Janela.arquivo(nome) return _PLUGIN:resourceId('img/' .. nome .. '.png') end

local function img(nome, larg, alt, extra)
  local t = { value = type(nome) == 'string' and Janela.arquivo(nome) or nome, width = larg, height = alt }
  for k, v in pairs(extra or {}) do t[k] = v end
  return f:picture(t)
end

local function pilha(larg, alt, itens)
  itens.place, itens.width, itens.height, itens.margin, itens.spacing = 'overlapping', larg, alt, 0, 0
  return f:view(itens)
end

-- Põe uma peça a x, y do canto de uma pilha.
local function em(x, y, peca) return f:view { margin = 0, margin_left = x, margin_top = y, spacing = 0, peca } end

-- Mostra a peça só quando teste(valor da chave) for verdadeiro.
local function quando(chave, teste, larg, alt, peca)
  return f:view { visible = bind { key = chave, transform = function(v) return teste(v) and true or false end },
    width = larg, height = alt, margin = 0, spacing = 0, peca }
end
Janela.quando = quando

-- t: texto ou bind. o: { tam, media, cor, linhas, centro }
local function texto(t, larg, o)
  o = o or {}
  return f:static_text { title = t, width = larg, height_in_lines = o.linhas or 1, font = fonte(o.tam or 15, o.media),
    text_color = o.cor or CLARO, alignment = o.centro and 'center' or 'left' }
end

-- Área de clique transparente: um texto vazio, a única peça em que o Lightroom promete o clique.
local function clique(larg, alt, acao, dica)
  return f:static_text { title = ' ', width = larg, height = alt, mouse_down = acao, tooltip = dica }
end

-- Empilha { altura, peça } de cima para baixo, com 16 de margem; número = espaço vazio.
-- Com alt, o rodapé (última lista) fica encostado embaixo.
function Janela.coluna(itens, alt, rodape)
  local col, total = { spacing = 0, margin = 0 }, 0
  local function por(lista)
    for _, it in ipairs(lista) do
      if type(it) == 'number' then
        col[#col + 1] = f:spacer { width = Janela.LARG, height = it }
        total = total + it
      else
        col[#col + 1] = f:row { spacing = 0, f:spacer { width = 16, height = it[1] },
          f:view { width = UTIL, height = it[1], margin = 0, spacing = 0, it[2] } }
        total = total + it[1]
      end
    end
  end
  por(itens)
  if rodape then
    local altura = 0
    for _, it in ipairs(rodape) do altura = altura + (type(it) == 'number' and it or it[1]) end
    por { math.max(0, alt - total - altura) }
    por(rodape)
  end
  Janela.sobra = alt and alt - total or nil -- negativo = a tela não coube (o teste confere)
  return f:column(col)
end

-- Peças -------------------------------------------------------------------------
-- Cada uma devolve { altura, peça }, para a coluna.

function Janela.titulo(t) return { 34, texto(t, UTIL, { tam = 23, media = true }) } end

function Janela.paragrafo(t, linhas, tam)
  return { (tam == 14 and 20 or 22) * linhas, texto(t, UTIL, { cor = CINZA, linhas = linhas, tam = tam }) }
end

function Janela.pergunta(icone, t)
  return { 24, pilha(UTIL, 24, { img(icone .. '-claro', 20, 20), em(29, 0, texto(t, UTIL - 29, { tam = 16, media = true })) }) }
end

function Janela.contagem(t) return { 24, texto(t, UTIL, { tam = 16, media = true }) } end

-- Seletor de 2 a 4 opções; p[chave] guarda o número da escolhida. opcoes: textos ou binds.
function Janela.seletor(p, chave, opcoes)
  local n = #opcoes
  local larg = ({ [2] = 166, [3] = 110, [4] = 83 })[n]
  local linha = { spacing = 0, margin = 0 }
  for i, t in ipairs(opcoes) do
    linha[#linha + 1] = pilha(larg, 36, {
      quando(chave, function(v) return v == i end, larg, 36, img('opcao' .. n, larg, 36)),
      em(0, 7, texto(t, larg, { centro = true })),
      clique(larg, 36, function() p[chave] = i end),
    })
  end
  return { 44, pilha(UTIL, 44, { img('seletor', UTIL, 44), em(4, 4, f:row(linha)) }) }
end

-- Botão principal (claro) ou secundário (cinza, sem ícone).
function Janela.botao(icone, t, acao)
  local itens = { img(icone and 'botao' or 'botao2', UTIL, 42) }
  if icone then
    -- largura do texto estimada para centralizar ícone e texto juntos
    local letras = select(2, t:gsub('[^\128-\191]', ''))
    local bloco = 29 + letras * 8
    local x = math.floor((UTIL - bloco) / 2)
    itens[2] = em(x, 11, img(icone .. '-escuro', 20, 20))
    itens[3] = em(x + 29, 9, texto(t, UTIL - x - 29, { tam = 16, media = true, cor = ESCURO }))
  else
    itens[2] = em(0, 9, texto(t, UTIL, { tam = 16, centro = true }))
  end
  itens[#itens + 1] = clique(UTIL, 42, acao)
  return { 42, pilha(UTIL, 42, itens) }
end

-- Caixa com ícone, título e duas linhas. icone: nome, ou { chave = 'x', a = 'img1', b = 'img2' } (troca pela chave).
function Janela.caixa(icone, t, detalhe)
  local itens = { img('caixa', UTIL, 90) }
  if type(icone) == 'string' then
    itens[2] = em(14, 14, img(icone, 20, 20))
  else
    for valor, nome in pairs(icone.imagens) do
      itens[#itens + 1] = em(14, 14, quando(icone.chave, function(v) return v == valor end, 20, 20, img(nome, 20, 20)))
    end
  end
  itens[#itens + 1] = em(46, 12, texto(t, UTIL - 58, { media = true }))
  itens[#itens + 1] = em(46, 34, texto(detalhe, UTIL - 58, { cor = CINZA, linhas = 2 }))
  return { 90, pilha(UTIL, 90, itens) }
end

function Janela.numeros(a, rotuloA, b, rotuloB)
  local function um(v, r)
    return pilha(165, 84, { img('numero', 165, 84), em(14, 6, texto(v, 140, { tam = 34, media = true })),
      em(14, 52, texto(r, 140, { cor = CINZA })) })
  end
  return { 84, f:row { spacing = 0, um(a, rotuloA), f:spacer { width = 10, height = 84 }, um(b, rotuloB) } }
end

-- Linha clicável com ícone e, à direita, um valor e a seta.
function Janela.linha(icone, t, acao, valor)
  return { 32, pilha(UTIL, 32, {
    em(10, 6, img(icone .. '-cinza', 20, 20)),
    em(41, 5, texto(t, 220)),
    em(UTIL - 90, 5, f:static_text { title = valor or ' ', width = 52, font = fonte(15), text_color = CINZA, alignment = 'right' }),
    em(UTIL - 30, 6, img('right-cinza', 20, 20)),
    clique(UTIL, 32, acao),
  }) }
end

-- Caixa de marcar; p[chave] = true/false.
function Janela.marca(p, chave, t)
  return { 34, pilha(UTIL, 34, {
    em(0, 8, quando(chave, function(v) return not v end, 18, 18, img('marca0', 18, 18))),
    em(0, 8, quando(chave, function(v) return v end, 18, 18, img('marca1', 18, 18))),
    em(29, 6, texto(t, UTIL - 29)),
    clique(UTIL, 34, function() p[chave] = not p[chave] end),
  }) }
end

function Janela.risco() return { 1, img('linha', UTIL, 1) } end

function Janela.barra(chave) return { 8, img(bind(chave), UTIL, 8) } end

-- Os quatro passos. p.passo = passo atual; os anteriores ficam verdes com um certo.
function Janela.passos(nomes, ir)
  local linha = { spacing = 0, margin = 0 }
  for i, n in ipairs(nomes) do
    local function estado(teste, icone, c, fundo)
      local itens = { em(32, 5, img(icone, 20, 20)), em(0, 27, texto(n.nome, 85, { tam = 14, centro = true, cor = c })) }
      if fundo then table.insert(itens, 1, img('passo', 85, 54)) end
      return quando('passo', teste, 85, 54, pilha(85, 54, itens))
    end
    linha[#linha + 1] = pilha(85, 54, {
      estado(function(v) return v == i end, n.icone .. '-claro', CLARO, true),
      estado(function(v) return v > i end, 'ok-verde', VERDE),
      estado(function(v) return v < i end, n.icone .. '-cinza', CINZA),
      clique(85, 54, function() ir(i) end),
    })
  end
  return f:row { spacing = 0, f:spacer { width = 12, height = 62 }, pilha(348, 62, { img('passos', 348, 62), em(4, 4, f:row(linha)) }) }
end

-- Nome do projeto, quantas fotos e o botão das Preferências.
function Janela.cabecalho(projeto, fotos, chave, ehPref, abrir)
  return f:row { spacing = 0, f:spacer { width = 16, height = 50 },
    pilha(UTIL, 50, {
      em(0, 12, f:static_text { title = projeto, width = 170, font = fonte(17, true), text_color = CLARO, truncation = 'middle' }),
      em(176, 13, f:static_text { title = fotos, width = 116, font = fonte(15), text_color = CINZA, alignment = 'right' }),
      em(302, 6, pilha(38, 38, {
        quando(chave, ehPref, 38, 38, img('ajustes', 38, 38)),
        em(9, 9, img('gear-claro', 20, 20)),
        clique(38, 38, abrir, 'Preferências'),
      })),
    }) }
end

-- Junta tudo: fundo, cabeçalho, passos e as telas (uma visível por vez, pela chave p.tela).
function Janela.montar(p, cabecalho, passos, telas)
  local lista = {}
  for nome, tela in pairs(telas) do
    lista[#lista + 1] = quando('tela', function(v) return v == nome end, Janela.LARG, Janela.ALT_TELA, tela)
  end
  return f:view { bind_to_object = p, margin = 0, spacing = 0, pilha(Janela.LARG, Janela.ALT, {
    img('fundo', Janela.LARG, Janela.ALT),
    f:column { spacing = 0, margin = 0, cabecalho, passos, pilha(Janela.LARG, Janela.ALT_TELA, lista) },
  }) }
end
Janela.ALT_TELA = Janela.ALT - 50 - 62

return Janela
