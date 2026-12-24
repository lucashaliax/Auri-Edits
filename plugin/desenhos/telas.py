#!/usr/bin/env python3
# Desenha as telas da janela do Auri Edits (visual Mira) em HTML, uma página por tema.
# gerar.sh transforma cada peça em imagem (AuriEdits.lrplugin/img). Rodar só quando mudar o desenho.
#
# O que é fixo vai pintado na imagem. O que muda (números, nome do projeto, notas) o Lightroom escreve
# por cima: aqui fica com a classe "muda", que ocupa o lugar mas não aparece. "medidas" lista onde cada um
# está, para posicionar os textos em Janela.lua e Painel.lua.
import sys, os
OUT = sys.argv[1]
NOMES = 'bg panel raised raised2 lcd line line2 t1 t2 mute ink track on red'.split()
TEMAS = {
    'grafite': '2A2A28 31312E 3A3A37 44443F 20201E 3E3E3A 52524C EFECE5 D4D0C7 BAB6AD 1E1E1C 20201E 44443F E8483D',  # Mac no claro
    'preto': '0E0E0D 141413 1C1C1A 252523 0A0A09 242422 33322F ECE9E2 C9C5BC A9A59C 121211 0A0A09 252523 E0352B',    # Mac no escuro
}
LARG, ALT, TOPO, X, UTIL = 372, 556, 100, 20, 332

CSS = '''@font-face{font-family:IT;src:url(../../AuriEdits.lrplugin/fontes/InterTight.ttf);font-weight:100 900}
@font-face{font-family:PM;src:url(../../AuriEdits.lrplugin/fontes/IBMPlexMono-Regular.ttf);font-weight:400}@font-face{font-family:PM;src:url(../../AuriEdits.lrplugin/fontes/IBMPlexMono-Medium.ttf);font-weight:500}
*{box-sizing:border-box;margin:0}
.w{position:relative;width:372px;height:556px;background:var(--bg);color:var(--t1);font:400 12px/17px IT;overflow:hidden}
.mono{font-family:PM}.x{display:flex;align-items:center}.muda{visibility:hidden}
.topo{height:48px;padding:0 12px 0 20px;background:var(--panel);position:relative}
.ser{position:absolute;left:0;right:0;bottom:0;height:3px;background:repeating-linear-gradient(90deg,var(--line2) 0 1px,transparent 1px 4px)}
.ic{margin-left:auto;width:28px;height:28px;border-radius:6px;display:grid;place-items:center;color:var(--t2)}.ic.on{background:var(--raised2);box-shadow:inset 0 0 0 1px var(--t1);color:var(--t1)}
.seg{display:flex;justify-content:center;height:32px;padding:3px 0;border-radius:6px;background:var(--track)}
.op{flex:none;height:26px;display:flex;align-items:center;justify-content:center;gap:6px;border-radius:4px;color:var(--mute);font-weight:500;white-space:nowrap}
.op.on{background:var(--on);color:var(--t1)}
.pt{flex:none;width:6px;height:6px;border-radius:50%;background:var(--red)}
.c{padding:16px 20px 0}
h1{font-size:30px;line-height:34px;font-weight:500;letter-spacing:-.012em;white-space:nowrap}
.sub{margin-top:8px;color:var(--t2)}.nota{margin-top:8px;height:15px}
.rot{font-size:10px;line-height:12px;font-weight:500;letter-spacing:.16em;text-transform:uppercase;color:var(--mute);margin-bottom:8px;white-space:nowrap}
.ln{display:flex;align-items:center;height:40px;border-top:1px solid var(--line);font-weight:500}.ln.fim{border-bottom:1px solid var(--line)}
.ck{flex:none;width:14px;height:14px;border-radius:4px;border:1px solid var(--line2);display:grid;place-items:center;color:var(--ink)}.ck.on{background:var(--t1);border-color:var(--t1)}
.pe{position:absolute;left:0;right:0;bottom:0;height:56px;padding:0 20px;display:flex;align-items:center;justify-content:flex-end;gap:8px;background:var(--panel);box-shadow:inset 0 1px 0 var(--line)}
.b{height:32px;justify-content:center;padding:0 14px;border-radius:6px;display:flex;align-items:center;gap:8px;white-space:nowrap;font-weight:500;border:1px solid var(--line2);color:var(--t1)}
.b.p{background:var(--t1);border-color:var(--t1);color:var(--ink);font-weight:600}
.num{font:500 30px/34px PM}.barra{height:4px;background:var(--line2)}
.av{display:flex;gap:12px;padding:12px;border-radius:6px;background:var(--lcd);border:1px solid var(--line);color:var(--mute);font-size:11px;line-height:15px}
.av b{display:block;font-size:12px;line-height:17px;font-weight:600;color:var(--t1);margin-bottom:1px}
.tecla{flex:none;width:28px;height:28px;border-radius:4px;border:1px solid var(--line2);background:var(--raised);color:var(--t1);display:grid;place-items:center;font:500 14px PM}
.peca{position:absolute;left:0;top:0;overflow:hidden;display:none}'''

def ico(d, t=16, s=1.6): return f'<svg width="{t}" height="{t}" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="{s}" stroke-linecap="round" stroke-linejoin="round" style="display:block">{d}</svg>'
CERTO = '<svg width="10" height="10" viewBox="0 0 12 12" style="display:block"><path d="M2 6.5L5 9.2 10 3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>'
SETA = f'<span style="color:var(--mute)">{ico("<path d=%sM8 5l5 5-5 5%s/>" % (chr(34), chr(34)), 14)}</span>'
AJUSTES = ico('<path d="M3 6h7M15 6h2M3 14h2M10 14h7"/><circle cx="12.5" cy="6" r="2.3"/><circle cx="7.5" cy="14" r="2.3"/>', 18, 1.5)
PT = '<span class="pt"></span>'

def muda(nome, html, estilo=''): return f'<span class="muda" data-m="{nome}" style="{estilo}">{html}</span>'
# Seletor: os nomes vão pintados apagados; a opção escolhida é uma imagem à parte (op-...), posta por cima.
OPCAO = {2: 163, 3: 108, 4: 81}
def op(n, nome, on=False): return f'<span class="op {"on" if on else ""}" style="width:{OPCAO[n]}px">{nome}</span>'
def seg(k, nomes): return f'<div class="seg" data-m="{k}">' + ''.join(op(len(nomes), n) for n in nomes) + '</div>'
def nota(k): return f'<div class="nota" data-m="{k}"></div>'
def rot(t): return f'<div class="rot">{t}</div>'
def esp(n): return f'<div style="height:{n}px"></div>'
def linha(t, c=''): return f'<div class="ln {c}" data-m="linha {t}"><span style="flex:1">{t}</span>{SETA}</div>'
def marca(k, t): return f'<div class="x" data-m="{k}" style="height:28px;gap:10px"><span class="ck"></span>{t}</div>'
def bt(t, p=False, w=0): return f'<div class="b {"p" if p else ""}" style="min-width:{w}px" data-m="botao {t}">{t}</div>'

QTD, QUAIS, LUZ = ['Menos', 'Normal', 'Mais'], ['Projeto inteiro', 'Selecionadas'], ['Não', 'Suave', 'Normal', 'Forte']
preparar = '<h1>Separar por cena</h1><p class="sub">Faça isto antes de editar. O Auri Edits olha a luz e escolhe quais fotos você edita.</p>' \
    + esp(28) + rot('Quantas editar à mão') + seg('qtd', QTD) + nota('notaQtd') + esp(24) + rot('Quais fotos') + seg('quais', QUAIS)
editar = '<h1>Editar do seu jeito</h1><p class="sub">Estas fotos servem de guia para as outras. O Auri Edits já separou todas em uma coleção.</p>' \
    + esp(24) + '<div class="num"><span class="muda" data-m="num">14</span></div>' \
    + '<div class="barra" data-m="barra" style="margin-top:10px"></div>' + nota('notaAzuis') + esp(20) \
    + '<div class="av"><span class="tecla">9</span><span><b>Terminou? Marque de azul</b>Selecione as que editou e aperte 9. Dá para marcar todas de uma vez.</span></div>' + esp(16) + linha('Ver o início de cada cena', 'fim')
propagar = '<h1>Levar às outras fotos</h1><p class="sub">Cada foto recebe a edição da foto-guia mais parecida, com o brilho e o balanço de branco ajustados para ela.</p>' \
    + esp(24) + '<div class="av" data-m="caixa" style="height:72px"></div>' \
    + esp(24) + rot('Em quais fotos') + seg('alvo', QUAIS) + esp(12) + marca('manter', 'Não mexer nas que corrigi à mão')
def andamento(t): return f'<h1>{t}</h1>' + '<p class="sub" data-m="andaTexto" style="height:34px"></p>' + esp(31) + '<div class="num"><span class="muda" data-m="num">312</span></div><div class="barra" data-m="barra" style="margin-top:12px"></div>'
conferir = '<h1>Edição propagada</h1><p class="sub">Confira as separadas. Nas outras, basta uma passada rápida.</p>' \
    + esp(28) + '<div class="num"><span class="muda" data-m="num">98</span></div>' + esp(24) \
    + '<div class="av"><span><b>Uma cena não ficou boa?</b>Edite uma foto dela, marque de azul e propague de novo.</span></div>' + esp(16) + linha('Resumo da última propagação', 'fim')
pref = rot('Ajustar o brilho de cada foto') + seg('luz', LUZ) + nota('notaLuz') + esp(18) + rot('Quantas separar para conferir') + seg('rev', QTD) + nota('notaRev') + esp(14) \
    + marca('voltar', 'Trazer a janela para a frente ao terminar') + '<div data-m="calibrar" style="height:28px"></div>' + esp(12) + linha('Cores das câmeras') + linha('Histórico') + linha('Limpar cache')

# janela: passos (qual está ativo e quantos têm o certo), conteúdo e botões. ativo 5 = Preferências.
def janela(ativo, feitos, corpo='', botoes=''):
    ps = ''.join(op(4, (PT if i == ativo else CERTO if i <= feitos else '') + n, i == ativo) for i, n in enumerate(['Preparar', 'Editar', 'Propagar', 'Conferir'], 1))
    return f'<div class="w"><div class="topo x">{muda("projeto", "Ensaio no campo", "font-size:16px;font-weight:600")}<span class="ic {"on" if ativo == 5 else ""}">{AJUSTES}</span><div class="ser"></div></div><div style="padding:12px 20px 8px"><div class="seg" data-m="passos">{ps}</div></div><div class="c">{corpo}</div><div class="pe">{botoes}</div></div>'

# peças: nome -> (largura, altura, x, y do recorte, html) ---------------------------------------------------------
P = {}
def corpo(nome, *a): P[nome] = (LARG, ALT - TOPO, 0, TOPO, janela(*a))
def solta(nome, w, h, html): P[nome] = (w, h, 0, 0, f'<div style="font:400 12px/17px IT;color:var(--t1)">{html}</div>')
for i in range(1, 5):
    P[f'topo{i}'] = (LARG, TOPO, 0, 0, janela(i, i - 1))
    P[f'topo-pref{i}'] = (LARG, TOPO, 0, 0, janela(5, i - 1))
corpo('preparar', 1, 0, preparar)
corpo('editar', 2, 1, editar, bt('Continuar', w=102) + bt('Abrir as fotos', 1, 104))
P['editar-aberto'] = (LARG, 56, 0, ALT - 56, janela(2, 1, '', bt('Abrir de novo', w=102) + bt('Continuar', 1, 104)))
corpo('propagar', 3, 2, propagar)
corpo('conferir', 4, 3, conferir, bt('Propagar de novo') + bt('Abrir as separadas', 1))
corpo('pref', 5, 0, pref, bt('Pronto', 1))
corpo('andamento1', 1, 0, andamento('Olhando a luz das fotos'), bt('Cancelar'))
corpo('andamento3', 3, 2, andamento('Propagando a edição'), bt('Cancelar'))
# Botão que começa uma tarefa: o texto tem a quantidade de fotos, então há uma largura para cada número de algarismos.
for w in sorted({b + d for b in (127, 153) for d in (0, 8, 16, 27, 35)}):
    solta(f'acao{w}', w, 32, f'<div class="b p" style="justify-content:flex-start">{PT}</div>')
for n, nomes in ((3, QTD), (2, QUAIS), (4, LUZ)):
    for i, nome in enumerate(nomes, 1): solta(f'op{n}-{i}', OPCAO[n], 26, op(n, nome, True))
solta('marcado', 14, 14, f'<span class="ck on">{CERTO}</span>')
solta('calibrar', UTIL, 28, marca('calibrar', 'Deixar as câmeras com a mesma cor'))
solta('azul', 8, 8, '<div style="width:8px;height:8px;border-radius:50%;background:#4F78BE"></div>')
for nome, d in (('cenas', '<rect x="2.5" y="4.5" width="15" height="11" rx="1.5" stroke-dasharray="3 2.6"/>'),
                ('falta', '<circle cx="10" cy="10" r="7.5"/><path d="M10 6v5M10 13.8v.1"/>'),
                ('certo', '<circle cx="10" cy="10" r="7.5"/><path d="M6.8 10.3l2.2 2.2 4.2-4.6"/>'),
                ('espera', '<circle cx="10" cy="10" r="7.5"/><path d="M10 6v4l2.6 1.6"/>')):
    solta('caixa-' + nome, 20, 20, f'<span style="color:var(--t2)">{ico(d, 20, 1.5)}</span>')

for tema, cores in TEMAS.items():
    ps = ''.join(f'<div class="peca" data-peca="{n}" data-w="{w}" data-h="{h}" style="width:{w}px;height:{h}px"><div style="position:absolute;left:{-x}px;top:{-y}px;min-width:{w}px">{html}</div></div>' for n, (w, h, x, y, html) in P.items())
    var = ''.join(f'--{n}:#{c};' for n, c in zip(NOMES, cores.split()))
    open(os.path.join(OUT, f'_{tema}.html'), 'w').write(f'<!doctype html><html lang="pt-BR"><meta charset="utf-8"><style>.t{{margin:0;{var}}}\n{CSS}</style><body class="t">{ps}</body></html>')
