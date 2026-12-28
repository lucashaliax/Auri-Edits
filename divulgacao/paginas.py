# As páginas das imagens de divulgação: texto, provas de contato e a janela do plugin, nas cores do tema.
import os,sys
AQUI=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,AQUI+'/../plugin/desenhos'); sys.argv=['',AQUI]; import telas as T
R='../simulador/.rodadas/vitrine/'
PAG=[('grafite','propagar',3,'Edite algumas.<br>O resto acompanha.','O Auri Edits leva a sua edição para as outras fotos do projeto, dentro do Lightroom Classic.'),
     ('claro','preparar',1,'Uma cena<br>de cada vez.','Ele olha a luz, separa o projeto em cenas e escolhe quais fotos vale a pena editar.'),
     ('grafite','editar',2,'A guia é<br>a sua edição.','Edite do seu jeito e marque de azul. O brilho e o balanço de branco são ajustados em cada foto.'),
     ('claro','conferir',4,'Confira só<br>as dúvidas.','As fotos com mais chance de erro ficam separadas. O que você corrigiu à mão continua como está.')]
CSS='''@font-face{font-family:J;src:url(../plugin/AuriEdits.lrplugin/fontes/InterTight.ttf);font-weight:100 900}@font-face{font-family:M;src:url(../plugin/AuriEdits.lrplugin/fontes/IBMPlexMono-Regular.ttf)}@font-face{font-family:M;font-weight:500;src:url(../plugin/AuriEdits.lrplugin/fontes/IBMPlexMono-Medium.ttf)}
html,body{width:1600px;height:1000px;overflow:hidden}body{background:var(--bg);color:var(--t1);font-family:IT;position:relative}
.t{overflow:hidden;white-space:pre-wrap;font-family:J}
.e{position:absolute;left:96px;top:96px;width:760px;bottom:96px;display:flex;flex-direction:column}
.marca{font-size:26px;font-weight:600}.e h1{font-size:92px;line-height:96px;font-weight:500;letter-spacing:-.025em;margin-top:72px}.e p{font-size:28px;line-height:40px;color:var(--t2);margin-top:28px;max-width:660px}
.folha{margin-top:auto;width:640px}.folha .fo{height:70px;border-radius:4px}.folha .cena{gap:16px}.folha .cena+.cena{margin-top:20px}.folha .az{width:14px;height:14px;right:6px;bottom:6px;box-shadow:0 0 0 2.5px #fff}.folha .fo.sel::after{inset:-6px;border-width:2.5px;border-radius:8px}.folha .fo.sel svg{border-radius:4px}
.jan{position:absolute;right:96px;top:50%;width:372px;height:584px;transform:translateY(-50%) scale(1.42);transform-origin:right center;border-radius:10px;overflow:hidden;box-shadow:0 0 0 1px var(--line2),0 24px 60px rgba(0,0,0,.28)}
.barraT{height:28px;background:var(--raised);font:600 12px/28px J;text-align:center;color:var(--t2);position:relative}.barraT i{position:absolute;left:10px;top:8px;width:12px;height:12px;border-radius:50%;background:var(--line2)}'''
for n,(tema,tela,modo,h,s) in enumerate(PAG,1):
    var=''.join(f'--{a}:#{c};' for a,c in zip(T.NOMES,T.TEMAS[tema].split()))
    jan=open(f'{AQUI}/{R}v-{tema}-{tela}.html').read().replace('src="Auri Edits/',f'src="{R}Auri Edits/')
    css=T.CSS.replace('../../AuriEdits','../plugin/AuriEdits')
    open(f'{AQUI}/.pagina-{n}.html','w').write(f'<!doctype html><meta charset=utf8><style>:root{{{var}}}{css}{CSS}</style><div class=e><div class=marca>Auri Edits</div><h1>{h}</h1><p>{s}</p><div class=folha>{T.provas(modo)}</div></div><div class=jan><div class=barraT><i></i>Auri Edits</div><div style="font-family:J;width:372px;height:556px">{jan}</div></div>')
