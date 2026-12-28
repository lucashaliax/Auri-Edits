-- As telas de verdade, com um projeto de exemplo, para as imagens de divulgação (divulgacao/gerar.sh).
S=os.getenv('PWD'); dofile(S..'/ajuda.lua'); carregarFotos('novo')
for _,tema in ipairs{'grafite','claro'} do
  PREFS.aparencia=tema; PREFS.idioma='pt'; abrirMenu('Painel'); passar(2)
  local function foto(tela,passo,v) local q=p(); q.passo=passo; q.tela=tela; for k,x in pairs(v) do q[k]=x end; q.projeto='Ensaio no campo'; FOTOSHTML={}; retrato(''); local f=io.open(S..'/v-'..tema..'-'..tela..'.html','w'); f:write((FOTOSHTML[1]:gsub('^.-outline:1px solid red">',''):gsub('</div></div>$',''))); f:close() end
  foto('preparar',1,{total=519,nPreparar='519',notaQtd='Recomendado.'})
  foto('editar',2,{contaNum='14',contaResto='de 23 marcadas de azul',notaAzuis='Atualiza sozinho enquanto você edita.',nCenas='39',barra=require('Janela').arquivo('cheia30')})
  foto('propagar',3,{cenasIcone='certo',cenasTitulo='Tudo certo',cenasTexto='Todas as cenas têm foto-guia.',nPropagar='496'})
  foto('conferir',4,{nRevisar='38',restoRevisar='fotos separadas para conferir',nEditadas='496 fotos'})
  JAN.fecha(); passar(3)
end
print('ERROS',#ERROS)
