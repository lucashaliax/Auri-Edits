S=os.getenv('PWD'); dofile(S..'/ajuda.lua')
carregarFotos('editado'); TEMA='escuro'
for i=1,60 do FOTOS[i*3].d.cameraModel='Canon EOS R8' end; FOTOS[9].d.cameraModel='Canon EOS XYZ'; FOTOS[12].d.pickStatus=-1
local nomes={}; for _,f in ipairs(FOTOS) do nomes[f.d.path]=f end
local c
ESCREVENDO=true; do local cat=import('LrApplication').activeCatalog(); c=cat:createCollection('Início de cena',nil,true); local l={}; for _,x in ipairs(TRAB.sceneStarts) do l[#l+1]=PORID[x.id] end; c:addPhotos(l) end; ESCREVENDO=false
PREFS.ajustarExposicao=false; PREFS.sensibilidadeCenas=5
abrirMenu('Painel'); passar(3); print(tela()); confere(p().tela=='editar','projeto com azuis abre em Editar'); retrato('editar sem colecao')
confere(PREFS.brilho==1 and PREFS.sensibilidadeCenas==4,'escolhas antigas convertidas')
tocar('Preferências'); confere(p().variasCameras,'varias cameras mostra a caixa'); retrato('preferencias 2 cameras')
NOMODAL={function(t) local pp=t.contents.bind_to_object; print('     cams',pp.cam,pp.camInfo); return 'adicionar' end,
 function(t) local pp=t.contents.bind_to_object; pp.adj_RedHue=7; return 'ok' end, function(t) local pp=t.contents.bind_to_object; print('     RedHue salvo',pp.adj_RedHue); return 'cancel' end}
tocar('Cores das câmeras',2); tocar('Cores das câmeras',2)
tocar('Normal'); tocar('Pronto')
tocar('Propagar',5); print(tela()); retrato('propagar real')
tocar('Propagar edição',0.4); JAN.fecha(); print('fechou no meio'); passar(60)
confere(vivas()==0,'terminou com a janela fechada'); confere(MSG[#MSG][1]=='Propagação com avisos' and MSG[#MSG][2]:find('sem converter')~=nil,'camera sem As Shot avisa no fim: '..MSG[#MSG][1])
-- menu com a janela fechada e aberta
RESP={'cancel'}; abrirMenu('Propagar'); passar(5); RESP={'ok'}; abrirMenu('Propagar'); passar(0.5); abrirMenu('Analisar'); passar(60)
abrirMenu('Painel'); passar(3); confere(p().tela=='conferir','reabre em Conferir'); print(tela()); retrato('conferir reaberto'); 
-- previas falhando
tocar('Preparar'); SEL={}; avisa(); passar(1); tocar('Selecionadas'); tocar('Preparar fotos',2); confere(p().tela=='preparar','sem selecao fica em Preparar'); tocar('Projeto inteiro')
-- cancelar durante as previas
for i=100,110 do FOTOS[i].d.colorNameForLabel='grey'; FOTOS[i].d.dev={WhiteBalance='As Shot'} end
RENDER.falha=2; tocar('Preparar fotos',1); print(tela()); tocar('Cancelar',1); espera(100); passar(1); confere(p().tela=='preparar','cancelou as previas'); print(tela())
-- motor quebrado
os.execute('mv "'..PL..'/bin/auri-engine" "'..PL..'/bin/x"; printf "#!/bin/sh\necho deu ruim; exit 1\n" > "'..PL..'/bin/auri-engine"'); tocar('Preparar fotos',1); espera(50); passar(1); confere(p().tela=='preparar','motor com erro volta'); tocar('Propagar',3); print(tela())
JAN.fecha(); passar(3); confere(vivas()==0,'sem tarefas'); print('ERROS',#ERROS,'FALHAS',rawget(_G,'FALHAS') or 0); gravarHtml('c2')
