-- Catálogo ocupado: nada é gravado, e o resumo tem que dizer isso. Depois, dois projetos na mesma coleção.
S=os.getenv('PWD'); dofile(S..'/ajuda.lua'); carregarFotos('novo')
for i,f in ipairs(FOTOS) do if i%15==1 then f.d.colorNameForLabel='blue'; f.d.dev={WhiteBalance='Custom',Temperature=5200,Tint=8,Exposure2012=0.5} end end
local cat=import('LrApplication').activeCatalog(); local antes=cat.withWriteAccessDo
cat.withWriteAccessDo=function(self,nome,fn,o) if nome:find('edição de') then return 'aborted' end; return antes(self,nome,fn,o) end
RESP={'ok'}; SEL=FOTOS; abrirMenu('Propagar'); passar(200)
local g=0; for _,f in ipairs(FOTOS) do if f.gravou and f.d.colorNameForLabel~='blue' then g=g+1 end end
local m=MSG[#MSG][2]; confere(g==0 and m:find('^0 fotos editadas')~=nil and m:find('ocupado')~=nil,'catalogo ocupado conta como falha: '..m:gsub('\n',' / '))
confere(colecaoDe('Auri Edits · Revisar')==5,'as que falharam vao para Revisar')
cat.withWriteAccessDo=antes
local Cenas=require 'Cenas'; local a,b=FOTOS[1],FOTOS[2]; local porId={a={photo=a},b={photo=b}}
import('LrTasks').startAsyncTask(function() Cenas.montarColecao(cat,porId,{'a'},{a}); Cenas.montarColecao(cat,porId,{'b'},{b}) end); passar(3)
confere(colecaoDe('Auri Edits · Editar estas')==2,'preparar um projeto nao tira as fotos do outro')
print('ERROS',#ERROS,'FALHAS',rawget(_G,'FALHAS') or 0)
