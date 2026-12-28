# Confere a tradução: toda frase de T e de plural nos .lua tem inglês em Idioma.lua, e nada em português ficou fora de T.
import re,glob,sys,os
P=os.path.dirname(os.path.abspath(__file__))+'/../plugin/AuriEdits.lrplugin/'
STR=r"'((?:[^'\\]|\\.)*)'"
en=open(P+'Idioma.lua').read(); en=en[en.index('Idioma.EN = {'):]
EN={k for k in re.findall(r"\["+STR+r"\]\s*=",en)}; ruim=0
for f in sorted(glob.glob(P+'*.lua')):
    n=os.path.basename(f)
    if n in('Idioma.lua','Json.lua','Info.lua'): continue
    for i,l in enumerate(open(f),1):
        c=re.sub(r"\s--.*$|^--.*$",'',l) if "'" not in l.split('--')[-1] or l.strip().startswith('--') else l
        usadas=re.findall(r"\bT\s*\(?\s*"+STR,c)+[x for m in re.findall(r"plural\((.*)",c) for x in re.findall(STR,m)[:2]]
        for a in re.findall(r"\bT\((?!')([^)]*)\)",c): usadas+=re.findall(STR,a)
        for u in usadas:
            if u not in EN and re.search('[a-z]{2}',u): print(f'{n}:{i} sem inglês: {u[:90]}'); ruim+=1
        for u in re.findall(STR,c):
            if re.search('[áéíóúãõçâêôÁÉÍÓÚ…]|[a-z]{3,} [a-z]{2,} [a-z]',u) and u not in usadas and u not in EN: print(f'{n}:{i} conferir: {u[:90]}')
print('sem inglês:',ruim); sys.exit(ruim>0)
