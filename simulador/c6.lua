-- Primeira abertura, Sobre, troca de tema e idioma, aviso de atualização e a janela inteira em inglês.
S=os.getenv('PWD'); dofile(S..'/ajuda.lua'); carregarFotos('novo')
local A=require 'Atualizacao'
confere(A.maisNova('1.10.0','1.9.2') and A.maisNova('2.0','1.9.9') and not A.maisNova('1.3.0','1.3.0') and not A.maisNova('1.2.9','1.3.0'),'compara versoes')
PREFS.guiaVisto=nil
local function fundo(t) return p().fundo:find(t,1,true)~=nil end
abrirMenu('Painel'); passar(1)
confere(PREFS.idioma=='pt' and fundo('claro/pt/bv1-1'),'primeira vez: pergunta, com o idioma e o tema do Mac'); retrato('guia 1')
abrirMenu('Painel'); passar(1); confere(NJAN==1,'abrir de novo so traz o guia para a frente')
tocar('English'); confere(PREFS.idioma=='en' and fundo('claro/en/bv1-1') and NJAN==1,'troca o idioma na hora')
tocar('Claro'); confere(fundo('claro/en/bv1-2') and NJAN==1,'mesmo tema nao reabre')
tocar('Grafite'); confere(fundo('grafite/en/bv1-3') and NJAN==2,'tema diferente reabre'); tocar('Português'); tocar('Sistema'); confere(fundo('claro/pt/bv1-1') and NJAN==3,'volta ao sistema')
for n=2,6 do tocar('Continuar'); confere(p().pagina==n and fundo('bv'..n),'guia '..n); retrato('guia '..n) end
tocar('Voltar'); confere(p().pagina==5,'volta uma pagina'); tocar('Continuar'); tocar('Começar',3)
confere(PREFS.guiaVisto and p().tela=='preparar','do guia vai para a janela'); JAN.fecha(); passar(2)
local n=NJAN; abrirMenu('Painel'); passar(2); confere(NJAN==n+1 and p().tela=='preparar','segunda vez nao mostra o guia')
-- Sobre
tocar('Preferências'); tocar('Aparência e sobre'); print(tela()); retrato('sobre'); confere(p().versao:find('^Versão %d+%.%d+%.%d+$')~=nil,'mostra a versao')
tocar('Ver o guia de novo',2); confere(p().pagina==2,'reve o guia'); tocar('Pular',3); confere(p().tela=='sobre','pular volta para o Sobre')
tocar('Página no GitHub'); confere(SITE=='https://github.com/lucashaliax/Auri-Edits','abre a pagina')
tocar('Procurar atualização',2); confere(MSG[#MSG][1]=='Não consegui procurar atualização','sem internet avisa so quando pedido')
local atual=p().versao:match('[%d%.]+')
REDE={status=200,corpo='{"tag_name":"v'..atual..'"}'}; tocar('Procurar atualização',2); confere(MSG[#MSG][1]=='O Auri Edits está em dia','em dia')
JAN.fecha(); passar(2); local m,q=#MSG,PEDIDOS; abrirMenu('Painel'); passar(3); confere(#MSG==m and PEDIDOS==q,'procura no maximo uma vez por dia'); JAN.fecha(); passar(2)
REDE={status=200,corpo='{"tag_name":"v99.0.0"}'}; PREFS.procurouEm=nil; RESP={'other'}; abrirMenu('Painel'); passar(3); confere(MSG[#MSG][1]=='Auri Edits 99.0.0 disponível','avisa sozinho'); JAN.fecha(); passar(2)
PREFS.procurouEm=nil; m=#MSG; abrirMenu('Painel'); passar(3); confere(#MSG==m,'versao pulada nao avisa de novo'); JAN.fecha(); passar(2)
PREFS.pularVersao=nil; PREFS.procurouEm=nil; RESP={'ok'}; abrirMenu('Painel'); passar(3); confere(SITE:find('releases/latest/download/AuriEdits-plugin.zip',1,true)~=nil,'baixa o plugin: '..SITE)
REDE={status=404,corpo='{"message":"Not Found"}'}; PREFS.procurouEm=nil; m=#MSG; JAN.fecha(); passar(2); abrirMenu('Painel'); passar(3); confere(#MSG==m,'resposta estranha do site nao incomoda')
-- Inglês
tocar('Preferências'); tocar('Aparência e sobre'); n=NJAN; tocar('English',3); confere(NJAN==n+1 and p().tela=='sobre' and p().corpo:find('/en/')~=nil,'idioma reabre em ingles'); 
local pt={}; local function ingles(onde) local t=tela(); print(t); if t:gsub('Auri Memórias',''):find('[ãõçáéíóúâêô]') or t:find('foto') then pt[#pt+1]=onde..': '..t end; retrato('en '..onde) end
ingles('sobre'); tocar('Voltar'); ingles('pref'); tocar('Pronto'); ingles('preparar'); m=#MSG
tocar('Preparar fotos',0.3); ingles('andamento'); espera(300); passar(1); ingles('editar'); confere(colecaoDe('Scene start')>0 and colecaoDe('Auri Edits · Edit these')>0,'colecoes novas em ingles')
for i,f in ipairs(FOTOS) do if i%15==1 then f.d.colorNameForLabel='blue'; f.d.dev={WhiteBalance='Custom',Temperature=5200,Tint=8,Exposure2012=0.5} end end; passar(6); ingles('editar azuis')
tocar('Propagar',5); ingles('propagar'); tocar('Propagar edição',0.5); espera(600); passar(2); ingles('conferir'); tocar('Resumo da última propagação')
RESP={'cancel'}; tocar('Preferências'); tocar('Limpar cache',3); NOMODAL={function(t) return 'cancel' end}; tocar('Cores das câmeras',2); tocar('Histórico',2)
for i=m+1,#MSG do local t=MSG[i][1]..' '..tostring(MSG[i][2]); if t:find('[ãõçáéíóúâêô]') or t:find('fotos?') then pt[#pt+1]=t end end
confere(#pt==0,'nada em portugues: '..table.concat(pt,'\n'))
-- As coleções que já existem mantêm o nome ao trocar de idioma
tocar('Pronto'); tocar('Preferências'); tocar('Aparência e sobre'); tocar('Português',3); tocar('Voltar'); tocar('Pronto'); confere(p().temCenas and require('Comum').COLECAO_INICIOS=='Scene start' and #COLS==3,'em portugues usa as colecoes que ja existem ('..#COLS..')')
JAN.fecha(); passar(3); confere(vivas()==0,'sem tarefas'); print('ERROS',#ERROS,'FALHAS',rawget(_G,'FALHAS') or 0); gravarHtml('c6')
