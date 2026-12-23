#!/usr/bin/env python3
# Desenha as telas da janela do Auri Edits (visual analógico do Select) em HTML, uma página por tema.
# gerar.sh transforma cada peça em imagem (AuriEdits.lrplugin/img). Rodar só quando mudar o desenho.
#
# O que é fixo vai pintado na imagem. O que muda (números, nome do projeto, escolhas) o Lightroom escreve
# por cima: aqui fica com a classe "muda", que ocupa o lugar mas não aparece. "medidas" lista onde cada um
# está, para posicionar os textos em Janela.lua e Painel.lua.
import sys, os
AQUI = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1]
KEEP = open(os.path.join(AQUI, 'fotos.svg')).read().replace('\n', '').replace(' xmlns="http://www.w3.org/2000/svg"', '')

TL = "--ground:#ECE8DF;--gl:rgba(70,60,40,.07);--tb:#E3DDCF;--foot:#E6E0D2;--card:#F7F3E9;--card2:#FBF8F0;--taboff:#D8D1C0;--row:#EDE6D5;--t:#2B2925;--t2:#5F594E;--t3:#6B655A;--S:43,41,37;--sm:#FBF8F1;--m1:#FCFAF4;--m2:#ECE5D5;--tape:rgba(240,232,206,.8);--lb:#F6F1E3;--g1:rgba(255,254,248,.95);--g2:rgba(255,252,242,.55);--g3:rgba(255,252,242,0);--lg:rgba(120,105,70,.06);--film:#24221F;--cta:#2B2925;--ctk:#F3EEE2;--ring:#2B2925;--open:#3F7D3A;--hi:rgba(255,255,255,.8);--grain:.4;--blend:multiply;--well:#D3CBB9;--f1:#E3A93F;--k1:#2B2925;--f2:#B7C4CA;--k2:#2B2925;--f3:#BDB592;--k3:#2B2925;--f4:#F2EBD9;--k4:#2B2925;--f5:#2E2B27;--k5:#EFE8D8;--stamp:#A23422;--bar:#FFFFFF;--bark:#3A3936;--barl:#D9D7D2;--off:#DAD8D4;--dash:rgba(43,41,37,.3)"
TD = "--ground:#1B1916;--gl:rgba(255,236,200,.035);--tb:#25221E;--foot:#24211D;--card:#35312A;--card2:#312D27;--taboff:#2C2924;--row:#3E3830;--t:#ECE5D5;--t2:#A69E8C;--t3:#9C9483;--S:0,0,0;--sm:#E6DFCF;--m1:#E2DAC8;--m2:#C9BFA8;--tape:rgba(200,185,150,.3);--lb:#26231E;--g1:rgba(255,226,170,.13);--g2:rgba(255,220,160,.05);--g3:rgba(255,220,160,0);--lg:rgba(255,236,200,.035);--film:#121110;--cta:#E3A93F;--ctk:#1B1916;--ring:#E3A93F;--open:#86C878;--hi:rgba(255,255,255,.07);--grain:.08;--blend:screen;--well:#191714;--f1:#C99838;--k1:#1B1916;--f2:#4B5C65;--k2:#E8EFF2;--f3:#5E5940;--k3:#EFE9D3;--f4:#39342D;--k4:#ECE5D5;--f5:#0D0C0A;--k5:#E9E2D2;--stamp:#EC8C72;--bar:#2D2C2A;--bark:#DEDBD5;--barl:#171614;--off:#55534F;--dash:rgba(236,229,213,.24)"

CSS = """@font-face{font-family:Outfit;src:url(../AuriEdits.lrplugin/fontes/Outfit.ttf);font-weight:100 900}@font-face{font-family:'Space Mono';src:url(../AuriEdits.lrplugin/fontes/SpaceMono-Regular.ttf);font-weight:400}@font-face{font-family:'Space Mono';src:url(../AuriEdits.lrplugin/fontes/SpaceMono-Bold.ttf);font-weight:700}
body{margin:0}a{color:inherit;text-decoration:none}button{font:inherit;color:inherit;text-align:inherit}*{box-sizing:border-box}
.m{font-family:'Space Mono',ui-monospace,monospace;font-size:11px}.x{display:flex;align-items:center}
.w{position:relative;width:372px;height:676px;overflow:hidden;font-family:Outfit,system-ui,sans-serif;font-size:14px;line-height:19px;color:var(--t);background-color:var(--ground);background-image:linear-gradient(var(--gl) 1px,transparent 1px),linear-gradient(90deg,var(--gl) 1px,transparent 1px);background-size:24px 24px}
.a{position:absolute}.z{position:relative;z-index:60}
.light{background-color:var(--lb);background-image:radial-gradient(ellipse at 50% 45%,var(--g1) 0%,var(--g2) 45%,var(--g3) 80%),linear-gradient(var(--lg) 1px,transparent 1px),linear-gradient(90deg,var(--lg) 1px,transparent 1px);background-size:100% 100%,32px 32px,32px 32px;box-shadow:inset 0 3px 10px -4px rgba(var(--S),.3),inset 0 -1px 0 rgba(var(--S),.12)}
.sl{position:absolute;border-radius:4px;background:linear-gradient(160deg,var(--m1),var(--m2));box-shadow:0 0 0 1px rgba(var(--S),.14),0 1px 1px rgba(var(--S),.22),0 8px 12px -7px rgba(var(--S),.6)}
.ap{position:absolute;overflow:hidden;border-radius:2px;background:#1D1B18;box-shadow:0 0 0 1px rgba(0,0,0,.4)}
.pr{position:absolute;background:#FBF9F3;box-shadow:0 0 0 1px rgba(var(--S),.08),0 1px 2px rgba(var(--S),.3),0 12px 16px -9px rgba(var(--S),.65)}
.lab{position:absolute;padding:1px 7px;background:#FBF9F3;color:#2B2925;font-family:'Space Mono',ui-monospace,monospace;font-size:10px;line-height:16px;font-weight:700;letter-spacing:.06em;white-space:nowrap;box-shadow:0 1px 1px rgba(var(--S),.25),0 4px 6px -4px rgba(var(--S),.5)}
.tp{position:absolute;background:var(--tape);box-shadow:0 1px 2px rgba(0,0,0,.14)}
.holes{height:7px;background:repeating-linear-gradient(90deg,transparent 0 6px,#CFC6B0 6px 14px,transparent 14px 20px);opacity:.55}
.b{border:0;cursor:pointer;display:flex;align-items:center;justify-content:center;width:100%;height:42px;border-radius:4px;font-size:16px}
.cta{background:var(--cta);color:var(--ctk);font-weight:700;box-shadow:0 2px 0 #11100E,0 7px 12px -6px rgba(0,0,0,.55)}
.sec{background:var(--card);color:var(--t);font-weight:500;box-shadow:inset 0 1px 0 var(--hi),0 0 0 1px rgba(var(--S),.18),0 2px 3px -1px rgba(var(--S),.3)}
.seg{display:flex;padding:3px;border-radius:5px;background:var(--well);box-shadow:inset 0 1px 3px rgba(var(--S),.35)}
.seg button{position:relative;flex:1;height:32px;padding:0;border:0;background:transparent;cursor:pointer;text-align:center;font-weight:500;white-space:nowrap}
.th{position:absolute;inset:0;border-radius:3px;background:var(--card);box-shadow:inset 0 1px 0 var(--hi),0 1px 2px rgba(var(--S),.4)}
.ln{display:flex;align-items:center;width:100%;height:34px;padding:0;border:0;background:transparent;cursor:pointer}
.ck{flex:none;width:18px;height:18px;border-radius:3px;border:1.5px solid var(--t2);display:grid;place-items:center}.ck.on{background:var(--ring);border-color:var(--ring);color:var(--ctk)}
h1{margin:0;font-size:25px;font-weight:800;letter-spacing:-.01em;line-height:27px}p{margin:0}
.muda{visibility:hidden}"""

WIDE = {'flores', 'cafe', 'paisagem', 'amigos', 'noite', 'familia'}
def foto(n, zoom=''):
    vb = '0 0 150 100' if n in WIDE else '0 0 100 150'
    return f'<svg aria-hidden="true" viewBox="{zoom or vb}" preserveAspectRatio="xMidYMid slice" style="display:block;width:100%;height:100%"><use href="#{n}"></use></svg>'
def cromo(n, x, y, t, rot=0, azul=False, z=0):
    w, h = (.8, .56) if n in WIDE else (.5, .74)
    dot = f'<span class="a" style="right:3px;top:3px;width:{max(7, t//7)}px;height:{max(7, t//7)}px;border-radius:50%;background:#3E7BD6;box-shadow:0 0 0 1px rgba(20,40,90,.5)"></span>' if azul else ''
    top = .13 if n not in WIDE else .22
    return f'<span class="sl" style="left:{x}px;top:{y}px;width:{t}px;height:{t}px;transform:rotate({rot}deg);z-index:{z}"><span class="ap" style="left:{t*(1-w)/2:.1f}px;top:{t*top:.1f}px;width:{t*w:.1f}px;height:{t*h:.1f}px">{foto(n)}</span>{dot}</span>'
def copia(n, x, y, w, h, rot, extra='', b=5):
    return f'<span class="pr" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;padding:{b}px;transform:rotate({rot}deg)">{foto(n)}{extra}</span>'
CERTO = '<svg aria-hidden="true" width="12" height="12" viewBox="0 0 12 12"><path d="M2 6.5L5 9.2 10 3" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"></path></svg>'
SETA = '<svg aria-hidden="true" width="8" height="12" viewBox="0 0 8 12"><path d="M1.5 1.5L6 6 1.5 10.5" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"></path></svg>'
GRAO = '<svg aria-hidden="true" style="position:absolute;inset:0;width:100%;height:100%;pointer-events:none;z-index:50;mix-blend-mode:var(--blend);opacity:var(--grain)"><defs><filter id="gr" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" stitchTiles="stitch"></feTurbulence><feColorMatrix type="matrix" values="0 0 0 0 .3  0 0 0 0 .25  0 0 0 0 .18  1.3 0 0 0 -0.75"></feColorMatrix><feComponentTransfer><feFuncA type="discrete" tableValues="0 .09 .15 .22 .28 .34 .4 .46 .52 .58 .64 .7 .76 .82 .9 1"></feFuncA></feComponentTransfer></filter></defs><rect width="100%" height="100%" fill="#fff" filter="url(#gr)"></rect></svg>'

def muda(nome, html, estilo=''): return f'<span class="muda" data-m="{nome}" style="{estilo}">{html}</span>'
def seg(k, n):   # só o trilho: a opção escolhida é uma imagem à parte (opcao2..4) e os nomes são escritos por cima
    return f'<div class="seg" data-m="{k}" style="height:38px"></div>'
def notas(k): return f'<div data-m="{k}" style="height:20px;margin-top:5px;font-size:13px"></div>'
def marca(k, t):
    return f'<div class="ln" data-m="{k}" style="gap:11px"><span class="ck"></span><span>{t}</span></div>'
def perg(t): return f'<div style="font-size:15px;line-height:20px;font-weight:700;margin-bottom:7px">{t}</div>'
def linha(t, v='', borda=True):
    b = 'border-top:1px dashed var(--dash)' if borda else ''
    return f'<div class="ln" data-m="linha {t}" style="{b}"><span style="flex:1;font-weight:500">{t}</span><span class="m muda" data-m="valor" style="font-size:12px;margin-right:10px">{v}</span><span style="color:var(--t2)">{SETA}</span></div>'
def regua():
    return f'<div data-m="regua" style="position:relative;height:14px;border-bottom:1px solid var(--t)"><span class="a" style="inset:0;opacity:.35;background:repeating-linear-gradient(90deg,var(--t) 0 1px,transparent 1px 12px)"></span></div>'
def bilhete(icone, t, d, rot):
    return f'<div style="position:relative;display:flex;height:66px;background:var(--card);border-radius:3px;transform:rotate({rot}deg);box-shadow:0 0 0 1px rgba(var(--S),.1),0 1px 1px rgba(var(--S),.22),0 12px 20px -11px rgba(var(--S),.55)"><span class="tp" style="top:-8px;left:150px;width:58px;height:17px;transform:rotate(2deg)"></span><span style="flex:none;width:50px;display:grid;place-items:center;background:#E3A93F;color:#2B2925;border-right:2px dashed rgba(43,41,37,.35);border-radius:3px 0 0 3px">{icone}</span><span style="padding:8px 10px 0 12px;font-size:13px;line-height:1.3"><b style="display:block;font-size:14px">{t}</b><span style="color:var(--t2)">{d}</span></span></div>'
TECLA9 = '<b class="m" style="display:grid;place-items:center;width:28px;height:28px;border-radius:4px;background:#FBF9F3;font-size:16px;box-shadow:0 0 0 1px rgba(43,41,37,.3),0 2px 0 rgba(43,41,37,.45)">9</b>'
LAPIS = '<svg aria-hidden="true" width="24" height="24" viewBox="0 0 20 20"><path d="M3.5 16.5L4.5 12.5 13 4 16 7 7.5 15.5ZM11.3 5.7L14.3 8.7" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round"></path></svg>'
CIRC = lambda w, h: f'<svg aria-hidden="true" width="{w}" height="{h}" viewBox="0 0 100 60" preserveAspectRatio="none" style="position:absolute;inset:0"><path d="M30 6C60 0 95 8 96 30 96 50 66 57 42 55 18 53 3 44 5 27 7 12 28 4 58 6" fill="none" stroke="#C8452B" stroke-width="2.2" vector-effect="non-scaling-stroke" stroke-linecap="round" opacity=".85"></path></svg>'

def tira(fotos, h, atual=None):
    fs = ''
    for i, n in enumerate(fotos):
        w = h * 1.5 if n in WIDE else h * .667
        ring = 'box-shadow:0 0 0 2px #E3A93F' if i == atual else ''
        fs += f'<span style="flex:none;width:{w:.0f}px;height:{h}px;border-radius:2px;overflow:hidden;{ring}">{foto(n)}</span>'
    return f'<div class="z" style="margin:0 -16px;padding:6px 0;background:var(--film);display:flex;flex-direction:column;gap:6px;overflow:hidden;box-shadow:0 8px 12px -9px rgba(var(--S),.7)"><div class="holes"></div><div style="display:flex;gap:6px;padding:0 6px">{fs}</div><div class="holes"></div></div>'


# telas: (passo ativo, conteudo da ficha, rodape)
def mesa(h, itens): return f'<div class="light z" style="margin:-16px -16px 0;height:{h}px;border-radius:3px 3px 0 0;overflow:hidden">{itens}</div>'

preparar = mesa(126,
    cromo('retrato', 20, 26, 58, -5, z=1) + cromo('flores', 48, 36, 58, 3, z=2)
    + cromo('casal', 124, 28, 58, 4, z=1) + cromo('paisagem', 142, 40, 58, -4, z=2) + cromo('retrato', 166, 30, 58, 2, z=3)
    + cromo('noite', 250, 28, 58, -3, z=1) + cromo('amigos', 266, 40, 58, 5, z=2)
    + ''.join(f'<span class="lab" style="left:{x}px;top:{y}px;transform:rotate({r}deg);z-index:9">CENA 0{i}</span><span class="tp" style="left:{x+17}px;top:{y-6}px;width:28px;height:10px;transform:rotate({r+3}deg);z-index:10"></span>' for i, x, y, r in ((1, 26, 12, -1.5), (2, 140, 10, 1.2), (3, 258, 12, -1)))
    ) + '<h1 style="margin-top:16px">Separar as fotos por cena</h1><p style="margin:5px 0 18px;color:var(--t2)">Faça isto antes de editar. O Auri Edits olha a luz e escolhe quais fotos você edita.</p>' \
    + perg('Quantas fotos editar à mão?') + seg('qtd', 3) + notas('qtd') \
    + '<div style="height:14px"></div>' + perg('Quais fotos?') + seg('quais', 2)

ord12 = ['retrato', 'flores', 'casal', 'cafe', 'paisagem', 'familia', 'amigos', 'casal', 'noite', 'flores', 'retrato', 'paisagem']
rots = [-2, 1, 2, -1, 1.5, -1.5, 1, -2, 2, -1, 1.5, -.5]
editar = mesa(122, ''.join(cromo(n, 14 + (i % 6) * 52, 10 + (i // 6) * 53, 47, rots[i]) for i, n in enumerate(ord12))
    ) + '<h1 style="margin-top:14px;font-size:24px">'+muda('tituloEditar','Edite 23 fotos do seu jeito')+'</h1><p style="margin:4px 0 12px;color:var(--t2)">Elas servem de guia para as outras. O Auri Edits já separou todas em uma coleção.</p>' \
    + '<div class="x" style="gap:7px;margin-bottom:3px"><b class="muda" data-m="num" style="font-size:26px;font-weight:800;line-height:1">14</b><span class="muda" data-m="resto" style="font-weight:700">de 23 marcadas de azul</span></div>' + regua() \
    + '<p style="margin:5px 0 17px;font-size:13px;line-height:18px;color:var(--t2)">'+muda("notaAzuis","Atualiza sozinho enquanto você edita.")+'</p>' \
    + bilhete(TECLA9, 'Terminou? Marque de azul', 'Selecione as que editou e aperte 9. Dá para marcar todas de uma vez.', -1) \
    + '<div style="height:10px"></div>' + linha('Ver o início de cada cena', '39', False)

guia = '<span class="a" style="right:-5px;top:-5px;width:15px;height:15px;border-radius:50%;background:#3E7BD6;box-shadow:0 0 0 1px rgba(20,40,90,.5),0 1px 2px rgba(0,0,0,.4)"></span>'
propagar = mesa(136,
    copia('casal', 28, 16, 74, 100, -3, guia, 5) + '<span class="tp" style="left:46px;top:8px;width:40px;height:14px;transform:rotate(-6deg)"></span><span class="lab" style="left:20px;top:108px;transform:rotate(-2deg);z-index:4">FOTO-GUIA</span>'
    + '<svg aria-hidden="true" class="a" style="left:112px;top:40px" width="56" height="46" viewBox="0 0 56 46"><path d="M3 30C14 12 30 9 50 20M40 11L51 20.5 38 27" fill="none" stroke="#C8452B" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" opacity=".9"></path></svg>'
    + copia('familia', 226, 16, 84, 59, 5, b=4) + copia('casal', 176, 22, 58, 80, -4, b=4) + copia('paisagem', 212, 62, 88, 61, 2, b=4)
    ) + '<h1 style="margin-top:16px">Propagar às outras fotos</h1><p style="margin:5px 0 16px;color:var(--t2)">Cada foto recebe a edição da foto-guia mais parecida, com o brilho e o balanço de branco ajustados para ela.</p>' \
    + '<div style="position:relative;display:flex;gap:12px;padding:10px 12px;border-radius:3px;background:var(--card);box-shadow:0 0 0 1px rgba(var(--S),.12),0 1px 1px rgba(var(--S),.2),0 8px 14px -10px rgba(var(--S),.5)"><span class="sl" style="position:relative;flex:none;width:34px;height:34px;margin-top:3px"><span class="muda" data-m="icone"></span></span><span style="font-size:13px;line-height:18px"><b class="muda" data-m="cenasTitulo" style="display:block;font-size:14px">19 cenas sem foto-guia</b><span class="muda" data-m="cenasTexto">Usam a de outra cena e ficam separadas para conferir.</span></span></div>' \
    + '<div style="height:16px"></div>' + perg('Propagar em quais fotos?') + seg('alvo', 2) + '<div style="height:6px"></div>' + marca('manter', 'Não mexer nas que corrigi à mão')

def ficha(num, t, circ=False):
    c = f'<span class="a" style="left:23px;top:5px;width:100px;height:48px">{CIRC(100, 48)}</span>' if circ else ''
    return f'<span style="position:relative;flex:1;height:88px;padding:8px 0;text-align:center;border-radius:3px;background:var(--card);box-shadow:0 0 0 1px rgba(var(--S),.12),0 1px 1px rgba(var(--S),.2),0 8px 14px -10px rgba(var(--S),.5)">{c}<b style="display:block;font-size:36px;font-weight:800;letter-spacing:-.02em;line-height:44px"><span class="muda" data-m="n {t}">{num}</span></b><span style="display:block;margin-top:6px;font-size:13px;color:var(--t2)">{t}</span></span>'
conferir = '<div style="margin-top:-16px"></div>' + tira(['casal', 'noite', 'retrato', 'amigos', 'paisagem'], 66) \
    + '<div style="position:relative;margin-top:16px"><h1>Edição propagada</h1><span class="m" style="position:absolute;right:0;top:1px;padding:3px 9px;border:2px solid var(--stamp);border-radius:3px;color:var(--stamp);font-weight:700;letter-spacing:.12em;transform:rotate(-5deg)">PRONTA</span></div>' \
    + '<p style="margin:7px 0 13px;color:var(--t2)">Confira as separadas. Nas outras, basta uma passada rápida.</p>' \
    + f'<div style="display:flex;gap:12px">{ficha(496, "fotos editadas")}{ficha(98, "para conferir", True)}</div><div style="height:22px"></div>' \
    + bilhete(LAPIS, 'Uma cena não ficou boa?', 'Edite uma foto dela, marque de azul e propague de novo.', .8) \
    + '<div style="height:12px"></div>' + linha('Resumo da última propagação', '', False)

andamento = '<div style="margin-top:-16px"></div>' + tira(['retrato', 'paisagem', 'casal', 'noite', 'flores'], 104, 2) \
    + '<h1 style="margin-top:22px">'+muda('andaTitulo','Propagando a edição')+'</h1><p style="margin:5px 0 30px;color:var(--t2)">'+muda('andaTexto','Quando terminar, esta janela volta para a frente.')+'</p>' \
    + '<div class="x" style="align-items:baseline;gap:8px;margin-bottom:8px"><b class="muda" data-m="num" style="font-size:52px;font-weight:800;letter-spacing:-.03em;line-height:1">312</b><span class="muda" data-m="resto" style="font-size:16px;font-weight:700">de 496</span></div>' + regua()

pref = '<h1>Preferências</h1><p style="margin:3px 0 14px;color:var(--t2)">Na dúvida, deixe em Normal.</p>' \
    + perg('Ajustar o brilho de cada foto?') + seg('luz', 4) + notas('luz') + '<div style="height:12px"></div>' \
    + perg('Quantas separar para conferir?') + seg('rev', 3) + notas('rev') + '<div style="height:8px"></div>' \
    + marca('voltar', 'Trazer a janela para a frente ao terminar') + '<div style="height:34px"></div>' + '<div style="height:10px"></div>' \
    + linha('Cores das câmeras') + linha('Histórico') + linha('Limpar cache')

# janela: abas (qual está na frente e quantas têm o certo), cor da pasta, conteúdo da ficha e botões --------------
NOMES = ['Preparar', 'Editar', 'Propagar', 'Conferir']
AJUSTES = '<svg aria-hidden="true" width="18" height="18" viewBox="0 0 20 20"><path d="M3 6H10M15 6H17M3 14H5M10 14H17" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"></path><path d="M10.2 6a2.3 2.3 0 1 0 4.6 0 2.3 2.3 0 1 0-4.6 0ZM5.2 14a2.3 2.3 0 1 0 4.6 0 2.3 2.3 0 1 0-4.6 0Z" fill="none" stroke="currentColor" stroke-width="1.7"></path></svg>'
def janela(ativo, feitos, corpo='', botoes=()):
    abas = ''
    for i, n in enumerate(NOMES, 1):
        on = i == ativo
        ok = f'<span style="display:block;margin-right:3px">{CERTO}</span>' if i <= feitos else ''
        abas += f'<span style="position:absolute;left:{8 + (i-1)*86}px;top:{52 if on else 58}px;width:100px;height:{42 if on else 36}px;z-index:{9 if on else 5-i};filter:drop-shadow(0 -2px 3px rgba(var(--S),.26))"><span style="display:flex;align-items:center;height:100%;padding:0 0 1px 9px;background:var(--f{i});color:var(--k{i});border-radius:4px 0 0 0;clip-path:polygon(0 0,calc(100% - 17px) 0,100% 100%,0 100%);font-size:13px;font-weight:700">{ok}{n}</span></span>'
    alt = 74 if len(botoes) < 2 else 122
    bot = ''.join(f'<div class="b {c}">{t}</div>' for c, t in botoes)
    return f'''<div class="w">
<span class="a" style="left:12px;top:9px;width:206px;height:33px;background:#FBF9F3;box-shadow:0 0 0 1px rgba(var(--S),.1),0 1px 1px rgba(var(--S),.25),0 8px 12px -8px rgba(var(--S),.55)"></span><span class="tp" style="left:4px;top:4px;width:36px;height:13px;transform:rotate(-34deg)"></span>
<span class="a sec" style="right:12px;top:9px;width:34px;height:33px;display:grid;place-items:center;border-radius:4px;{"background:var(--cta);color:var(--ctk)" if ativo == 5 else ""}">{AJUSTES}</span>
{abas}
<div class="a" style="left:8px;right:8px;top:93px;bottom:0;z-index:8;background:var(--f{ativo});border-radius:0 4px 0 0;box-shadow:{"0 -2px 5px rgba(var(--S),.3)" if ativo == 5 else "0 -1px 3px -1px rgba(var(--S),.25)"}"><div class="a" style="left:10px;right:10px;top:10px;bottom:0;padding:16px 16px 0;border-radius:3px 3px 0 0;background:var(--card2);box-shadow:0 0 0 1px rgba(var(--S),.08),0 1px 3px rgba(var(--S),.35)">{corpo}</div></div>
<div class="a" style="left:0;right:0;bottom:0;height:{alt}px;z-index:20;padding:15px 18px 0;display:flex;flex-direction:column;gap:8px;background:var(--foot);border-top:1px solid rgba(var(--S),.2);box-shadow:0 -5px 9px -5px rgba(var(--S),.35)">{bot}</div>
{GRAO}</div>'''

# peças: nome -> (largura, altura, x, y do recorte, html) ---------------------------------------------------------
TOPO, ALT = 94, 676
P = {}
def corpo(nome, *a): P[nome] = (372, ALT - TOPO, 0, TOPO, janela(*a))
def solta(nome, w, h, html): P[nome] = (w, h, 0, 0, html)
for i in range(1, 5):
    P[f'topo{i}'] = (372, TOPO, 0, 0, janela(i, i - 1))
    P[f'topo-pref{i}'] = (372, TOPO, 0, 0, janela(5, i - 1))
abrir, seguir = 'Abrir as fotos no Lightroom', 'Continuar para Propagar'
corpo('preparar', 1, 0, preparar, [('cta', 'Preparar fotos')])
corpo('editar', 2, 1, editar, [('cta', abrir), ('sec', seguir)])
P['editar-aberto'] = (372, 130, 0, ALT - 130, janela(2, 1, editar, [('cta', seguir), ('sec', 'Abrir as fotos de novo')]))
corpo('propagar', 3, 2, propagar, [('cta', 'Propagar edição')])
corpo('conferir', 4, 3, conferir, [('cta', 'Abrir as separadas'), ('sec', 'Propagar de novo')])
corpo('pref', 5, 0, pref, [('cta', 'Pronto')])
corpo('andamento1', 1, 0, andamento, [('sec', 'Cancelar')])
corpo('andamento3', 3, 2, andamento, [('sec', 'Cancelar')])
fundo2 = 'font-family:Outfit;font-size:14px;line-height:1.35;color:var(--t)'
for n, w in ((2, 149), (3, 99), (4, 74)):
    solta(f'opcao{n}', w + 4, 37, f'<div style="position:absolute;left:2px;top:2px;width:{w}px;height:32px"><span class="th"></span></div>')
solta('marcado', 18, 18, f'<span class="ck on">{CERTO}</span>')
solta('calibrar', 304, 34, f'<div style="{fundo2}">{marca("calibrar", "Deixar as câmeras com a mesma cor")}</div>')
solta('adesivo', 9, 9, '<span class="a" style="left:1px;top:1px;width:7px;height:7px;border-radius:50%;background:#3E7BD6;box-shadow:0 0 0 1px rgba(20,40,90,.5)"></span>')
moldura = lambda cor: f'<span class="a" style="left:5px;top:9px;width:24px;height:16px;border:1.5px dashed {cor};border-radius:2px"></span>'
solta('caixa-cenas', 34, 34, moldura('#A23422'))
solta('caixa-falta', 34, 34, '<b class="a" style="left:0;top:3px;width:34px;text-align:center;font:800 22px/28px Outfit;color:#A23422">!</b>')
solta('caixa-certo', 34, 34, f'<span class="a" style="left:8px;top:8px;color:#3F7D3A"><svg width="18" height="18" viewBox="0 0 12 12"><path d="M2 6.5L5 9.2 10 3" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"></path></svg></span>')
solta('caixa-espera', 34, 34, moldura('#9A9282'))

def pagina(tema):
    ps = ''.join(f'<div class="peca" data-peca="{n}" data-w="{w}" data-h="{h}" style="width:{w}px;height:{h}px"><div style="position:absolute;left:{-x}px;top:{-y}px">{html}</div></div>' for n, (w, h, x, y, html) in P.items())
    return f'''<!doctype html><html lang="pt-BR"><meta charset="utf-8"><style>.t{{{tema}}}\n{CSS}\n.peca{{position:absolute;left:0;top:0;overflow:hidden;display:none}}</style><body class="t">{KEEP}{ps}</body></html>'''
for nome, tema in (('claro', TL), ('escuro', TD)):
    open(os.path.join(OUT, f'_{nome}.html'), 'w').write(pagina(tema))
