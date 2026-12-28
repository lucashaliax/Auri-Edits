S=os.getenv('PWD'); dofile(S..'/ajuda.lua')
carregarFotos('novo')
abrirMenu('Painel'); passar(2)
confere(JAN and p().tela=='preparar','projeto novo abre em Preparar'); print(tela()); retrato('preparar')
tocar('Mais'); confere(p().qtd==3 and PREFS.sensibilidadeCenas==4,'Mais grava 4'); tocar('Normal'); 
abrirMenu('Painel'); passar(1); confere(NJAN==1 and FRENTE==1,'abrir de novo so traz para a frente')
tocar('Preparar fotos',0.3); print(tela()); retrato('andamento'); espera(300); passar(1)
confere(p().tela=='editar' and p().contaNum=='0','vai para Editar'); print(tela()); retrato('editar-inicio')
confere(colecaoDe('Início de cena')>0,'inicio de cena '..colecaoDe('Início de cena')); confere(FRENTE==2,'voltou para a frente')
tocar('principal',2); confere(MODULO=='develop' and ATIVA=='Auri Edits · Editar estas' and p().abriu,'abriu colecao na Revelacao'); print(tela()); retrato('editar-aberto')
tocar('principal',3); print(tela()); retrato('propagar-sem-guia'); confere(p().cenasIcone=='falta','avisa sem foto-guia')
tocar('Editar',1)
-- edita e marca de azul como nas ancoras reais
local n=0; for _,c in ipairs(COLS) do if c.nome=='Auri Edits · Editar estas' then for _,f in ipairs(c:getPhotos()) do n=n+1; if n>2 then f.d.colorNameForLabel='blue'; f.d.dev={WhiteBalance='Custom',Temperature=5200,Tint=8,Exposure2012=0.5,Shadows2012=20,ProcessVersion='15.4'} end end end end
passar(6); print(tela()); retrato('editar-contando'); confere(tonumber(p().contaNum)>0,'azuis contadas: '..p().contaNum)
tocar('Ver o início de cada cena',2); confere(MODULO=='library' and ATIVA=='Início de cena','abre inicio de cena')
tocar('Propagar',5); print(tela()); retrato('propagar')
tocar('Propagar edição',0.5); retrato('propagando'); espera(600); passar(2)
confere(p().tela=='conferir','vai para Conferir'); print(tela()); retrato('conferir')
local g,a=0,0; for _,f in ipairs(FOTOS) do if f.gravou then g=g+1; if f.d.colorNameForLabel=='blue' and f.gravou then a=a+1 end end end
confere(g>400,'fotos gravadas '..g..' azuis tocadas '..a)
tocar('Abrir as separadas',2); confere(ATIVA=='Auri Edits · Revisar','abre Revisar')
tocar('Resumo da última propagação'); 
tocar('Preferências'); print(tela()); retrato('preferencias'); tocar('Suave'); confere(PREFS.brilho==2,'brilho suave'); tocar('Forte'); tocar('Menos'); confere(PREFS.revisar==1,'revisar menos'); print(tela())
tocar('Trazer a janela'); confere(PREFS.voltar==false,'desliga voltar'); tocar('Trazer a janela')
-- caixas
NOMODAL={function(t) return 'cancel' end}; tocar('Cores das câmeras',2)
tocar('Histórico',2); RESP={'cancel'}; tocar('Limpar cache',3)
tocar('Pronto'); confere(p().tela=='conferir','Pronto volta')
tocar('Propagar de novo',3); tocar('Não mexer nas'); confere(p().manter==false,'desmarca manter'); 
local antes=g; tocar('Propagar edição',0.2); passar(0.3); tocar('Cancelar',1); espera(600); passar(1); print(p().tela,tela()); confere(p().tela=='propagar' or p().tela=='conferir','cancelar volta')
tocar('Preparar'); tocar('Mais'); passar(1); print(tela()); RESP={'ok'}; tocar('Preparar fotos',0.3); espera(300); passar(1); print(tela())
-- selecionadas
tocar('Preparar'); SEL={FOTOS[5],FOTOS[6],FOTOS[7]}; avisa(); passar(1); confere(p().selecionadas==3,'conta selecionadas'); tocar('Selecionadas'); confere(p().nPreparar=='3','botao diz 3'); tocar('Preparar fotos',0.3); espera(300); passar(1); print(p().tela)
-- outro projeto
novaFoto(1,{path='/outro/a.CR3',cameraModel='Canon EOS R8',fileFormat='RAW',pickStatus=0,dateTimeOriginal=1,colorNameForLabel='grey',label='',dev={}}); SEL={FOTOS[#FOTOS]}; avisa(); passar(2); confere(p().projeto=='outro','troca de projeto pela selecao'); print(tela())
JAN.fecha(); passar(5); confere(vivas()==0 and rawget(require('Comum'),'pastas')==nil,'fechou tudo, tarefas vivas '..vivas())
abrirMenu('Painel'); passar(2); confere(NJAN==2,'abre outra vez depois de fechar'); confere(p().corpo:find('/claro/pt/')~=nil,'Mac claro: claro'); JAN.fecha(); passar(3); TEMA='escuro'; abrirMenu('Painel'); passar(2); confere(p().corpo:find('/grafite/pt/')~=nil,'Mac escuro: grafite'); JAN.fecha(); passar(3)
local ni=0; for _ in pairs(IMG) do ni=ni+1 end; print('imagens usadas',ni)
print('ERROS',#ERROS,'FALHAS',rawget(_G,'FALHAS') or 0); gravarHtml('c1')
