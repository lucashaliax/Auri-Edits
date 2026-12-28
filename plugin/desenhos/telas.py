#!/usr/bin/env python3
# Desenha as telas da janela do Auri Edits (visual Mira) em HTML, uma página por tema e idioma.
# Os textos são escritos em português; a tradução fica em ingles.py (frase sem tradução dá erro).
# gerar.sh transforma cada peça em imagem (AuriEdits.lrplugin/img). Rodar só quando mudar o desenho.
#
# O que é fixo vai pintado na imagem. O que muda (números, nome do projeto, notas) o Lightroom escreve
# por cima: aqui fica com a classe "muda", que ocupa o lugar mas não aparece. "medidas" lista onde cada um
# está, para posicionar os textos em Janela.lua e Painel.lua.
import sys, os
sys.dont_write_bytecode = True
from ingles import EN
OUT = sys.argv[1]
NOMES = 'bg panel raised raised2 lcd line line2 t1 t2 mute ink track on red borda'.split()
TEMAS = {
    'claro': 'E1E2E3 D5D6D8 EAEBEC F1F2F3 ECEDEE C3C5C8 A4A7AB 1B1C1D 36383A 55585B F3F4F5 C9CBCE FAFAFB C8302A A4A7AB',
    'grafite': '2A2A28 31312E 3A3A37 44443F 20201E 3E3E3A 52524C EFECE5 D4D0C7 BAB6AD 1E1E1C 20201E 44443F E8483D 44443F',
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
.op.on{background:var(--on);color:var(--t1);box-shadow:inset 0 0 0 1px var(--borda)}
.pt{flex:none;width:6px;height:6px;border-radius:50%;background:var(--red)}
.c{padding:16px 20px 0}
h1{font-size:30px;line-height:34px;font-weight:500;letter-spacing:-.012em;white-space:nowrap}
.sub{margin-top:8px;color:var(--t2)}.nota{margin-top:8px;height:15px}
.rot{font-size:10px;line-height:12px;font-weight:500;letter-spacing:.16em;text-transform:uppercase;color:var(--mute);margin-bottom:8px;white-space:nowrap}
.ln{display:flex;align-items:center;height:40px;border-top:1px solid var(--line);font-weight:500}.ln.fim{border-bottom:1px solid var(--line)}
.ck{flex:none;width:14px;height:14px;border-radius:4px;border:1px solid var(--line2);display:grid;place-items:center;color:var(--ink)}.ck.on{background:var(--t1);border-color:var(--t1)}
.pe{position:absolute;left:0;right:0;bottom:0;height:56px;padding:0 20px;display:flex;align-items:center;justify-content:flex-end;gap:8px;background:var(--panel);box-shadow:inset 0 1px 0 var(--line)}
.b{height:32px;justify-content:center;border-radius:6px;display:flex;align-items:center;gap:8px;white-space:nowrap;font-weight:500;border:1px solid var(--line2);color:var(--t1)}
.b.p{background:var(--t1);border-color:var(--t1);color:var(--ink);font-weight:600}
.num{font:500 30px/34px PM}.barra{height:4px;background:var(--line2)}
.av{display:flex;gap:12px;padding:12px;border-radius:6px;background:var(--lcd);border:1px solid var(--line);color:var(--mute);font-size:11px;line-height:15px}
.av b{display:block;font-size:12px;line-height:17px;font-weight:600;color:var(--t1);margin-bottom:1px}
.tecla{flex:none;width:28px;height:28px;border-radius:4px;border:1px solid var(--line2);background:var(--raised);color:var(--t1);display:grid;place-items:center;font:500 14px PM}
.fo{position:relative;height:36px;border-radius:2px;overflow:hidden}.fo svg{display:block;width:100%;height:100%}.fo.sel{overflow:visible}.fo.sel svg{border-radius:2px}
.fo.sel::after{content:"";position:absolute;inset:-3px;border:1.5px solid var(--t1);border-radius:4px}
.az{position:absolute;right:3px;bottom:3px;width:8px;height:8px;border-radius:50%;background:#4F78BE;box-shadow:0 0 0 1.5px #fff}
.cena{display:grid;grid-template-columns:repeat(6,1fr);gap:8px}.cena+.cena{margin-top:12px}
.peca{position:absolute;left:0;top:0;overflow:hidden;display:none}'''

lingua = 'pt'
def t(s): return EN[s] if lingua == 'en' else s

def ico(d, t=16, s=1.6): return f'<svg width="{t}" height="{t}" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="{s}" stroke-linecap="round" stroke-linejoin="round" style="display:block">{d}</svg>'
CERTO = '<svg width="10" height="10" viewBox="0 0 12 12" style="display:block"><path d="M2 6.5L5 9.2 10 3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>'
SETA = f'<span style="color:var(--mute)">{ico("<path d=%sM8 5l5 5-5 5%s/>" % (chr(34), chr(34)), 14)}</span>'
AJUSTES = ico('<path d="M3 6h7M15 6h2M3 14h2M10 14h7"/><circle cx="12.5" cy="6" r="2.3"/><circle cx="7.5" cy="14" r="2.3"/>', 18, 1.5)
PT = '<span class="pt"></span>'

def muda(nome, html, estilo=''): return f'<span class="muda" data-m="{nome}" style="{estilo}">{html}</span>'
# Seletor: os nomes vão pintados apagados; a opção escolhida é uma imagem à parte (op-...), posta por cima.
OPCAO = {2: 163, 3: 108, 4: 81}
def op(n, nome, on=False): return f'<span class="op {"on" if on else ""}" style="width:{OPCAO[n]}px">{nome}</span>'
def seg(k, nomes, on=0): return f'<div class="seg" data-m="{k}">' + ''.join(op(len(nomes), t(n), i == on) for i, n in enumerate(nomes, 1)) + '</div>'
def nota(k): return f'<div class="nota" data-m="{k}"></div>'
def rot(s): return f'<div class="rot">{t(s)}</div>'
def tit(s, sub): return f'<h1>{t(s)}</h1><p class="sub">{t(sub)}</p>'
def av(forte, s, antes=''): return f'<div class="av">{antes}<span><b>{t(forte)}</b>{t(s)}</span></div>'
def esp(n): return f'<div style="height:{n}px"></div>'
def linha(s, c=''): return f'<div class="ln {c}" data-m="linha {s}"><span style="flex:1">{t(s)}</span>{SETA}</div>'
def marca(k, s): return f'<div class="x" data-m="{k}" style="height:28px;gap:10px"><span class="ck"></span>{t(s)}</div>'
# w = largura do botão, igual nos dois idiomas: é a área de clique em Painel.lua.
def bt(s, w, p=False, esq=False): return f'<div class="b {"p" if p else ""}" style="width:{w}px{";margin-right:auto" if esq else ""}" data-m="botao {s}"><span data-cabe="{w - 16}">{t(s)}</span></div>'

QTD, QUAIS, LUZ = ['Menos', 'Normal', 'Mais'], ['Projeto inteiro', 'Selecionadas'], ['Não', 'Suave', 'Normal', 'Forte']
CARA, LINGUA = ['Sistema', 'Claro', 'Grafite'], ['Português', 'English']
TECLA = '<span class="tecla">9</span>'

# Fotos do guia: uma paisagem simples por cena, antes (crua) e depois da edição.
CENAS = [('7F8A92 6E7468 4A4E46 A9A79F', 'BFD3DF 9DB07C 56693F FFE9B8'), ('6A6660 57504A 3A3532 8E877C', 'EBC79A B9805A 6A4433 FFF1D2'), ('3A3F4A 2F323A 1E2026 6C6A66', '4E6590 34466E 1B2440 FFC98A')]
def foto(cena, i, editada, sel=False, azul=False):
    c = ['#' + x for x in CENAS[cena][editada].split()]
    x, h = 14 + (i * 23 + cena * 9) % 44, 24 + (i * 5) % 8
    return f'<div class="fo {"sel" if sel else ""}"><svg viewBox="0 0 72 54" preserveAspectRatio="xMidYMid slice"><path fill="{c[0]}" d="M0 0h72v54H0z"/><circle cx="{x}" cy="{h - 9}" r="6" fill="{c[3]}"/><path fill="{c[1]}" d="M0 {h + 8}Q{x} {h - 8} 72 {h + 4}V54H0z"/><path fill="{c[2]}" d="M0 {h + 18}Q{70 - x} {h + 8} 72 {h + 20}V54H0z"/></svg>{"<i class=az></i>" if azul else ""}</div>'
ESCOLHIDAS = {(0, 1), (1, 3), (2, 2)}
def provas(modo):   # modo: 1 preparar, 2 editar, 3 propagar, 4 conferir
    def uma(c, i):
        guia = (c, i) in ESCOLHIDAS
        return foto(c, i, modo > 2 or modo == 2 and guia, guia if modo < 3 else modo == 4 and (c, i) in {(1, 5), (2, 4)}, guia and modo in (2, 3))
    return '<div style="padding:3px">' + ''.join('<div class="cena">' + ''.join(uma(c, i) for i in range(6)) + '</div>' for c in range(3)) + '</div>'

def telas():
    global preparar, editar, propagar, andamento, conferir, pref, sobre, bv
    preparar = tit('Separar por cena', 'Faça isto antes de editar. O Auri Edits olha a luz e escolhe quais fotos você edita.') \
        + esp(28) + rot('Quantas editar à mão') + seg('qtd', QTD) + nota('notaQtd') + esp(24) + rot('Quais fotos') + seg('quais', QUAIS)
    editar = tit('Editar do seu jeito', 'Estas fotos servem de guia para as outras. O Auri Edits já separou todas em uma coleção.') \
        + esp(24) + '<div class="num"><span class="muda" data-m="num">14</span></div>' \
        + '<div class="barra" data-m="barra" style="margin-top:10px"></div>' + nota('notaAzuis') + esp(20) \
        + av('Terminou? Marque de azul', 'Selecione as que editou e aperte 9. Dá para marcar todas de uma vez.', TECLA) + esp(16) + linha('Ver o início de cada cena', 'fim')
    propagar = tit('Levar às outras fotos', 'Cada foto recebe a edição da foto-guia mais parecida, com o brilho e o balanço de branco ajustados para ela.') \
        + esp(24) + '<div class="av" data-m="caixa" style="height:72px"></div>' \
        + esp(24) + rot('Em quais fotos') + seg('alvo', QUAIS) + esp(12) + marca('manter', 'Não mexer nas que corrigi à mão')
    def andamento(s): return f'<h1>{t(s)}</h1>' + '<p class="sub" data-m="andaTexto" style="height:34px"></p>' + esp(31) + '<div class="num"><span class="muda" data-m="num">312</span></div><div class="barra" data-m="barra" style="margin-top:12px"></div>'
    conferir = tit('Edição propagada', 'Confira as separadas. Nas outras, basta uma passada rápida.') \
        + esp(28) + '<div class="num"><span class="muda" data-m="num">98</span></div>' + esp(24) \
        + av('Uma cena não ficou boa?', 'Edite uma foto dela, marque de azul e propague de novo.') + esp(16) + linha('Resumo da última propagação', 'fim')
    pref = rot('Ajustar o brilho de cada foto') + seg('luz', LUZ) + nota('notaLuz') + esp(18) + rot('Quantas separar para conferir') + seg('rev', QTD) + nota('notaRev') + esp(14) \
        + marca('voltar', 'Trazer a janela para a frente ao terminar') + '<div data-m="calibrar" style="height:28px"></div>' + esp(12) + linha('Cores das câmeras') + linha('Histórico') + linha('Limpar cache')
    sobre = '<h1>Auri Edits</h1><p class="sub mono" data-m="versao" style="height:17px"></p>' + f'<p style="margin-top:4px;color:var(--t2)">{t("Desenvolvido para Auri Memórias por Lucas Haliax.")}</p>' \
        + esp(20) + rot('Aparência') + seg('tema', CARA) + esp(18) + rot('Idioma') + seg('lingua', LINGUA) + esp(16) \
        + linha('Ver o guia de novo') + linha('Procurar atualização') + linha('Página no GitHub')
    # Primeira abertura: escolha de idioma e aparência, depois o guia.
    def escolha(i): return tit('Boas-vindas', 'Escolha o idioma e a aparência. Dá para mudar depois, em Preferências.') + esp(32) + rot('Idioma') + seg('lingua', LINGUA, 1 if lingua == 'pt' else 2) \
        + esp(28) + rot('Aparência') + seg('tema', CARA, i) + f'<div class="nota" style="font-size:11px;line-height:15px;color:var(--mute)">{t(["Claro ou grafite, conforme o modo do Mac.", "Sempre claro.", "Sempre grafite."][i - 1])}</div>'
    bv = {f'bv1-{i}': escolha(i) for i in (1, 2, 3)}
    bv['bv2'] = tit('Edite poucas fotos', 'Você edita algumas fotos de cada projeto. O Auri Edits leva a sua edição para as outras, com o brilho e o balanço de branco ajustados foto por foto.') + esp(20) + provas(3) + esp(16) \
        + av('Seus arquivos ficam intactos', 'O Auri Edits grava só no catálogo do Lightroom. Nada muda na pasta das fotos.')
    bv['bv3'] = tit('Antes de editar', 'Selecione uma foto do projeto e use Preparar. O Auri Edits olha a luz, separa as cenas e escolhe quais fotos você edita.') + esp(20) + provas(1) + esp(16) \
        + av('Prepare com as fotos sem edição', 'O melhor momento é logo depois de importar e selecionar. Foto já editada não pode ser medida.')
    bv['bv4'] = tit('Edite as escolhidas', 'Elas ficam juntas em uma coleção do Lightroom. Edite do seu jeito, na Revelação. Cada uma vira a guia da cena dela.') + esp(20) + provas(2) + esp(16) \
        + av('Terminou? Marque de azul', 'Selecione as que editou e aperte 9. É a cor azul que diz ao Auri Edits qual edição usar.', TECLA)
    bv['bv5'] = tit('Leve às outras fotos', 'Cada foto recebe a edição da foto-guia mais parecida. A coleção “Início de cena” diz onde cada cena começa: corrija se precisar.') + esp(20) + provas(3) + esp(16) \
        + av('O que você corrigiu continua seu', 'Fotos que você editou à mão não mudam, a menos que você desmarque essa opção.')
    bv['bv6'] = tit('Confira as dúvidas', 'As fotos com mais chance de erro ficam em uma coleção à parte. Uma cena não ficou boa? Edite uma foto dela, marque de azul e propague de novo.') + esp(20) + provas(4) + esp(16) \
        + av('Para abrir outra vez', 'Selecione uma foto do projeto e vá em Biblioteca > Extras de plug-in > Auri Edits…')

# janela: passos (qual está ativo e quantos têm o certo), conteúdo e botões. ativo 5 = Preferências.
def janela(ativo, feitos, corpo='', botoes=''):
    ps = ''.join(op(4, (PT if i == ativo else CERTO if i <= feitos else '') + t(n), i == ativo) for i, n in enumerate(['Preparar', 'Editar', 'Propagar', 'Conferir'], 1))
    return f'<div class="w"><div class="topo x">{muda("projeto", "Ensaio no campo", "font-size:16px;font-weight:600")}<span class="ic {"on" if ativo == 5 else ""}">{AJUSTES}</span><div class="ser"></div></div><div style="padding:12px 20px 8px"><div class="seg" data-m="passos">{ps}</div></div><div class="c">{corpo}</div><div class="pe">{botoes}</div></div>'

# Página da primeira abertura: sem projeto no alto; o contador diz em que página está.
def guia(n, corpo, botoes):
    ps = ''.join(op(4, (PT if i == n - 2 else CERTO if i < n - 2 else '') + t(nome), i == n - 2) for i, nome in enumerate(['Preparar', 'Editar', 'Propagar', 'Conferir'], 1))
    passos = f'<div style="padding:12px 20px 8px"><div class="seg">{ps}</div></div>' if n > 2 else ''
    return f'<div class="w"><div class="topo x"><span style="font-size:16px;font-weight:600">Auri Edits</span><span class="mono" style="margin-left:auto;margin-right:8px;color:var(--mute)">{n}/6</span><div class="ser"></div></div>{passos}<div class="c" style="padding-top:{16 if n > 2 else 28}px">{corpo}</div><div class="pe">{botoes}</div></div>'

# peças: nome -> (largura, altura, x, y do recorte, html) ---------------------------------------------------------
P = {}
def corpo(nome, *a): P[nome] = (LARG, ALT - TOPO, 0, TOPO, janela(*a))
def solta(nome, w, h, html): P[nome] = (w, h, 0, 0, f'<div style="font:400 12px/17px IT;color:var(--t1)">{html}</div>')
def pecas():
    P.clear(); telas()
    for i in range(1, 5):
        P[f'topo{i}'] = (LARG, TOPO, 0, 0, janela(i, i - 1))
        P[f'topo-pref{i}'] = (LARG, TOPO, 0, 0, janela(5, i - 1))
    corpo('preparar', 1, 0, preparar)
    corpo('editar', 2, 1, editar, bt('Continuar', 102) + bt('Abrir as fotos', 104, 1))
    P['editar-aberto'] = (LARG, 56, 0, ALT - 56, janela(2, 1, '', bt('Abrir de novo', 102) + bt('Continuar', 104, 1)))
    corpo('propagar', 3, 2, propagar)
    corpo('conferir', 4, 3, conferir, bt('Propagar de novo', 123) + bt('Abrir as separadas', 131, 1))
    corpo('pref', 5, 0, pref, bt('Aparência e sobre', 128, esq=True) + bt('Pronto', 66, 1))
    corpo('sobre', 5, 0, sobre, bt('Voltar', 66))
    corpo('andamento1', 1, 0, andamento('Olhando a luz das fotos'), bt('Cancelar', 77))
    corpo('andamento3', 3, 2, andamento('Propagando a edição'), bt('Cancelar', 77))
    for nome, html in bv.items():
        n = int(nome[2])
        botoes = bt('Continuar', 88, 1) if n == 1 else bt('Pular', 66, esq=True) * (n < 6) + bt('Voltar', 66) + bt('Começar' if n == 6 else 'Continuar', 88, 1)
        P[nome] = (LARG, ALT, 0, 0, guia(n, html, botoes))
    for conj, nomes in (('qtd', QTD), ('quais', QUAIS), ('luz', LUZ), ('tema', CARA), ('lingua', LINGUA)):
        for i, nome in enumerate(nomes, 1): solta(f'op-{conj}-{i}', OPCAO[len(nomes)], 26, op(len(nomes), t(nome), True))
    solta('calibrar', UTIL, 28, marca('calibrar', 'Deixar as câmeras com a mesma cor'))
def pecas_sem_texto():   # iguais nos dois idiomas
    P.clear()
    # Botão que começa uma tarefa: o texto tem a quantidade de fotos, então há uma largura para cada número de algarismos.
    for w in sorted({b + d for b in BASES for d in (0, 8, 16, 27, 35)}):
        solta(f'acao{w}', w, 32, f'<div class="b p" style="padding:0 14px;justify-content:flex-start">{PT}</div>')
    solta('marcado', 14, 14, f'<span class="ck on">{CERTO}</span>')
    solta('azul', 8, 8, '<div style="width:8px;height:8px;border-radius:50%;background:#4F78BE"></div>')
    for nome, d in (('cenas', '<rect x="2.5" y="4.5" width="15" height="11" rx="1.5" stroke-dasharray="3 2.6"/>'),
                    ('falta', '<circle cx="10" cy="10" r="7.5"/><path d="M10 6v5M10 13.8v.1"/>'),
                    ('certo', '<circle cx="10" cy="10" r="7.5"/><path d="M6.8 10.3l2.2 2.2 4.2-4.6"/>'),
                    ('espera', '<circle cx="10" cy="10" r="7.5"/><path d="M10 6v4l2.6 1.6"/>')):
        solta('caixa-' + nome, 20, 20, f'<span style="color:var(--t2)">{ico(d, 20, 1.5)}</span>')
BASES = (130, 127, 153, 165)   # largura do botão com um algarismo: Prepare, Preparar, Propagar em, Propagate to (Painel.lua)

def pagina(nome, cores):
    ps = ''.join(f'<div class="peca" data-peca="{n}" data-w="{w}" data-h="{h}" style="width:{w}px;height:{h}px"><div style="position:absolute;left:{-x}px;top:{-y}px;min-width:{w}px">{html}</div></div>' for n, (w, h, x, y, html) in P.items())
    var = ''.join(f'--{n}:#{c};' for n, c in zip(NOMES, cores.split()))
    open(os.path.join(OUT, f'_{nome}.html'), 'w').write(f'<!doctype html><html lang="{lingua}"><meta charset="utf-8"><style>.t{{margin:0;{var}}}\n{CSS}</style><body class="t">{ps}</body></html>')
if __name__ == '__main__':
    for tema, cores in TEMAS.items():
        for lingua in ('pt', 'en'): pecas(); pagina(f'{tema}-{lingua}', cores)
        pecas_sem_texto(); pagina(tema, cores)
