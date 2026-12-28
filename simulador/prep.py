import json,os,shutil,subprocess,glob,sys
H=os.path.expanduser('~'); S=os.getcwd(); A=H+'/Developer/auri-edits'
for c in ('novo','editado'):
    d=f'{S}/{c}'; shutil.rmtree(d,ignore_errors=True)
for d in ('Auri Edits','home','tmp','cat','sup'): shutil.rmtree(S+'/'+d,ignore_errors=True)
for d in ('Auri Edits/Calibração','home/Library/Fonts','tmp','cat','sup/medidas'): os.makedirs(S+'/'+d)
shutil.copytree(A+'/plugin/AuriEdits.lrplugin',S+'/Auri Edits/AuriEdits.lrplugin',ignore=shutil.ignore_patterns('bin'))
os.makedirs(S+'/Auri Edits/AuriEdits.lrplugin/bin')
shutil.copy(A+'/Compilado/AuriEdits.lrplugin/bin/auri-engine',S+'/Auri Edits/AuriEdits.lrplugin/bin/')
CAL=H+'/Documents/Trabalho/Software/Lightroom Plugins/Auri Edits/Calibração'
for f in('cameras.json','settings.json'): shutil.copy(CAL+'/'+f,S+'/Auri Edits/Calibração/')
open(S+'/home/Library/Fonts/Jost-500.ttf','w').close()
R=A+'/testes/regressao/projeto-pequeno'
j=json.load(open(R+'/trabalho.json')); shutil.copy(R+'/as-shot.json',S+'/sup')
m=json.load(open(glob.glob(R+'/medidas/*.json')[0]))
print(type(m),list(m)[:3] if isinstance(m,dict) else m[0], {k:(type(v).__name__,len(v) if hasattr(v,'__len__') else v) for k,v in m.items()} if len(m)<20 else '')
json.dump(j,open(S+'/trab.json','w'))
shutil.copy(glob.glob(R+'/medidas/*.json')[0],S+'/medidas-orig.json')
if not os.path.exists(S+'/render.jpg'): subprocess.run(['sips','-s','format','jpeg','-z','340','512',A+'/plugin/AuriEdits.lrplugin/img/grafite/pt/preparar.png','--out',S+'/render.jpg'],capture_output=True)
p=j['photos'][0]; cat=S+'/cat/x.lrcat'
json.dump({'version':1,'catalog':cat,'photos':[{'id':p['id'],'path':p['path'],'renderPath':S+'/render.jpg','isAnchor':False,'captureTime':p['captureTime'],'cameraModel':p['cameraModel']}]},open(S+'/tmp/a.json','w'))
env={**os.environ,'AURI_SUPPORT_DIR':S+'/sup','AURI_CONFIG_DIR':S+'/Auri Edits/Calibração'}
r=subprocess.run([S+'/Auri Edits/AuriEdits.lrplugin/bin/auri-engine','analyze','--job',S+'/tmp/a.json','--out',S+'/tmp/o.json'],env=env,capture_output=True,text=True); print(r.stdout,r.stderr)
f=glob.glob(S+'/sup/medidas/*.json'); print(f)
for x in j['photos'][100:104]: m['entries'].pop(x['path'])
json.dump(m,open(f[0],'w')); 
