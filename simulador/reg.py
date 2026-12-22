# Compara o motor aprovado (0.7.0, em testes/regressao) com o compilado agora. Tem que dar 0 diferentes.
import json,os,subprocess,shutil,glob
S=os.getcwd()+'/reg'; shutil.rmtree(S,ignore_errors=True); os.makedirs(S+'/med1'); H=os.path.expanduser('~'); A=H+'/Developer/auri-edits'
CAL=H+'/Documents/Trabalho/Software/Lightroom Plugins/Auri Edits/Calibração'
R=A+'/testes/regressao/projeto-pequeno'
E={'070':os.environ.get('MOTOR_ANTIGO',A+'/testes/regressao/motor-antigo'),'novo':A+'/Compilado/AuriEdits.lrplugin/bin/auri-engine'}
[shutil.copy(f,S+'/med1') for f in glob.glob(R+'/medidas/*.json')]
J={'j1':json.load(open(R+'/trabalho.json')),'j2':json.load(open(A+'/testes/regressao/job-ultima-propagacao.json'))}; M={'j1':S+'/med1','j2':A+'/testes/medidas'}
def run(j,e,opt={}):
    d=S+'/t'; shutil.rmtree(d,ignore_errors=True); os.makedirs(d+'/s'); os.makedirs(d+'/c')
    for f in('cameras.json','settings.json'): shutil.copy(CAL+'/'+f,d+'/c')
    if j=='j1': shutil.copy(R+'/as-shot.json',d+'/s')
    x=dict(J[j]); x['catalog']='/nao/x.lrcat'; x['options']={**(x.get('options') or {}),'keepManualEdits':False,**opt}; json.dump(x,open(d+'/j.json','w'))
    p=subprocess.run([E[e],'propagate','--job',d+'/j.json','--out',d+'/o.json','--extra-cache',M[j]],env={**os.environ,'AURI_SUPPORT_DIR':d+'/s','AURI_CONFIG_DIR':d+'/c'},capture_output=True,text=True)
    assert p.returncode==0,p.stderr
    return json.load(open(d+'/o.json'))
for j in J:
    a=run(j,'070'); b=run(j,'novo'); A_={r['id']:r for r in a['results']}; B={r['id']:r for r in b['results']}
    print(j,len(A_),'fotos; diferentes:',sum(A_[i]!=B.get(i) for i in A_),'| guias iguais:',a['anchorUpdates']==b['anchorUpdates'])
    for n,o in {'suave':{'exposureStrength':.5},'forte':{'exposureStrength':1.35},'menos':{'reviewBelow':3},'mais':{'reviewBelow':1.5}}.items():
        c={r['id']:r for r in run(j,'novo',o)['results']}
        print('  ',n,'troca de guia:',sum(B[i]['anchorId']!=c[i]['anchorId'] for i in B),'ajuste diferente:',sum(B[i]['settings']!=c[i]['settings'] for i in B),'conferir:',sum(r['confidence']!='alta' for r in B.values()),'->',sum(r['confidence']!='alta' for r in c.values()))
