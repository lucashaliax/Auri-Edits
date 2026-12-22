S=os.getenv('PWD'); dofile(S..'/ajuda.lua')
carregarFotos('editado'); abrirMenu('Painel'); passar(3); tocar('Preferências')
require('Config').gravar=function(m) print('limpa',#m.clearCache,'mantem',#m.keepPaths); return {} end
RESP={'ok'}; tocar('Limpar cache',4); confere(MSG[#MSG][1]=='Cache limpo','limpar cache'); JAN.fecha(); passar(2); print('ERROS',#ERROS)
