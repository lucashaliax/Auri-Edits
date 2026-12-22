-- Cancelar pela barra do Lightroom antes de aplicar: nenhuma foto muda. Editada à mão sem azul: fica como está.
S=os.getenv('PWD'); dofile(S..'/ajuda.lua'); carregarFotos('novo')
for i,f in ipairs(FOTOS) do if i%15==1 then f.d.colorNameForLabel='blue'; f.d.dev={WhiteBalance='Custom',Temperature=5200,Tint=8,Exposure2012=0.5} end end
local function gravadas() local g=0; for _,f in ipairs(FOTOS) do if f.gravou then g=g+1 end end; return g end
local Comum=require 'Comum'; local antes=Comum.progresso; SEL=FOTOS
for _,etapa in ipairs{'lendo','comparando'} do
  Comum.progresso=function(ui,t) local e=antes(ui,t); if t:find(etapa) then e:cancel() end; return e end
  RESP={'ok'}; abrirMenu('Propagar'); passar(200); confere(gravadas()==0 and MSG[#MSG][1]=='Cancelado','cancelou em '..etapa)
end
Comum.progresso=antes
local mao=FOTOS[3]; mao.d.dev={WhiteBalance='Custom',Temperature=6100,Tint=20,Exposure2012=1.2}
RESP={'ok'}; abrirMenu('Propagar'); passar(200)
confere(gravadas()>400 and not mao.gravou,'editada a mao sem azul nao muda ('..gravadas()..' gravadas)')
confere((import('LrPrefs').prefsForPlugin().ultimaQtd or 0)>400 and import('LrPrefs').prefsForPlugin().ultimaPasta~=nil,'a aba Conferir sabe da propagacao feita pelo menu')
print('ERROS',#ERROS,'FALHAS',rawget(_G,'FALHAS') or 0)
