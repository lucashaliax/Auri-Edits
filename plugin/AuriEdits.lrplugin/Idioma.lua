--[[
Idioma.lua: português e inglês. Os textos do plugin são escritos em português, dentro de T 'texto'; a tradução fica na
tabela EN, com o próprio texto como chave. Frase sem tradução aparece em português: simulador/textos.py acusa as que faltam.
Os textos pintados nas imagens ficam em plugin/desenhos/ingles.py; os do motor, em tr(...) no Swift; os menus seguem o
idioma do Lightroom (Info.lua e TranslatedStrings_pt.txt).
]]
local LrPrefs = import 'LrPrefs'
local LrTasks = import 'LrTasks'

local Idioma = {}

local prefs = LrPrefs.prefsForPlugin()

-- 'pt' ou 'en'.
function Idioma.atual() return prefs.idioma == 'en' and 'en' or 'pt' end

-- Enquanto a pessoa não escolheu, vale o idioma do Mac. Chamar dentro de uma tarefa.
function Idioma.descobrir()
  if prefs.idioma then return end
  local portugues = LrTasks.execute('/usr/bin/defaults read -g AppleLanguages 2>/dev/null | /usr/bin/head -2 | /usr/bin/grep -q pt') == 0
  prefs.idioma = portugues and 'pt' or 'en'
end

-- T 'texto' ou T('texto com %s', valor)
function Idioma.T(pt, ...)
  local s = Idioma.atual() == 'en' and Idioma.EN[pt] or pt
  if select('#', ...) > 0 then return s:format(...) end
  return s
end

Idioma.EN = {
  -- palavras contadas (Comum.plural)
  ['foto'] = 'photo', ['fotos'] = 'photos', ['foto-guia'] = 'guide photo', ['fotos-guia'] = 'guide photos',
  ['cena'] = 'scene', ['cenas'] = 'scenes', ['azul'] = 'blue one', ['azuis'] = 'blue ones',
  ['foto selecionada'] = 'selected photo', ['fotos selecionadas'] = 'selected photos',
  ['foto para editar'] = 'photo to edit', ['fotos para editar'] = 'photos to edit',
  ['foto medida'] = 'photo measured', ['fotos medidas'] = 'photos measured',

  -- coleções
  ['Auri Edits · Editar estas'] = 'Auri Edits · Edit these', ['Auri Edits · Revisar'] = 'Auri Edits · Review', ['Início de cena'] = 'Scene start',
  ['início de cena'] = 'scene start', ['fotos sugeridas'] = 'suggested photos', ['coleção de revisão'] = 'review collection',

  -- comuns
  ['motor não encontrado'] = 'engine not found',
  ['o catálogo está ocupado. Tente de novo.'] = 'the catalog is busy. Try again.',
  ['Não consegui gravar o arquivo de trabalho em '] = 'Could not write the job file to ',
  ['Resposta do motor ilegível: '] = 'Unreadable answer from the engine: ',
  ['O Auri Edits ainda está trabalhando'] = 'Auri Edits is still working',
  ['Espere terminar ou cancele pela barra de progresso no alto do Lightroom.'] = 'Wait for it to finish or cancel from the progress bar at the top of Lightroom.',
  ['Auri Edits: algo deu errado'] = 'Auri Edits: something went wrong',
  ['O programa auri-engine não está na pasta "bin" do plugin. Instale o Auri Edits de novo.'] = 'The auri-engine program is missing from the plug-in\'s "bin" folder. Install Auri Edits again.',
  ['O motor do Auri Edits não foi encontrado.'] = 'The Auri Edits engine was not found.',
  ['Cancelar'] = 'Cancel', ['Cancelado'] = 'Canceled', ['Cancelado.'] = 'Canceled.', ['Nenhuma foto foi alterada.'] = 'No photo was changed.',
  ['Nenhuma foto'] = 'No photos', ['Nenhuma foto selecionada'] = 'No photos selected', ['vazio'] = 'empty',

  -- cenas
  ['Não consegui mudar a coleção “%s”: %s'] = 'Could not change the “%s” collection: %s',
  ['Nenhuma foto encontrada.'] = 'No photos found.', ['O motor não respondeu: '] = 'The engine did not answer: ',
  ['Abra a coleção “%s” no painel Coleções.'] = 'Open the “%s” collection in the Collections panel.',

  -- Preparar
  ['gerando prévias de '] = 'rendering previews of ', ['medindo '] = 'measuring ', ['lendo o projeto'] = 'reading the project',
  ['Não consegui gerar as prévias. '] = 'Could not render the previews. ', ['O motor não conseguiu medir as fotos. '] = 'The engine could not measure the photos. ',
  ['Interrompido. O que já foi medido fica guardado: prepare de novo para medir o resto.'] = 'Stopped. What was already measured is kept: prepare again to measure the rest.',
  ['prévia falhou'] = 'preview failed', ['prévias falharam'] = 'previews failed',
  ['foto não pôde ser medida: '] = 'photo could not be measured: ', ['fotos não puderam ser medidas: '] = 'photos could not be measured: ',
  ['As cenas seguem a sua coleção “%s”.'] = 'Scenes follow your “%s” collection.',
  ['Não consegui montar a coleção “%s”: %s'] = 'Could not create the “%s” collection: %s',
  ['Não consegui atualizar a coleção “%s”: %s'] = 'Could not update the “%s” collection: %s',
  ['A primeira foto de cada cena está na coleção “%s”. Confira: tire as que sobram, ponha as que faltam e prepare de novo.'] = 'The first photo of each scene is in the “%s” collection. Check it: remove the extra ones, add the missing ones and prepare again.',
  ['Preparadas só as %s.'] = 'Prepared only the %s.',
  ['%s, separadas por câmera. %s na coleção “%s”.'] = '%s, split by camera. %s in the “%s” collection.',
  ['foto ficou'] = 'photo was left', ['fotos ficaram'] = 'photos were left',
  [' sem medida, porque já estavam editadas. Elas entram no Propagar pela prévia da câmera, que é menos precisa.'] = ' unmeasured because of existing edits. Propagate will use the camera preview for them, which is less accurate.',
  ['Selecione na Biblioteca as fotos que quer preparar e tente de novo.'] = 'In the Library, select the photos you want to prepare and try again.',
  ['Selecione uma foto do projeto na Biblioteca e tente de novo.'] = 'Select a photo from the project in the Library and try again.',
  ['Auri Edits: fotos preparadas'] = 'Auri Edits: photos prepared', ['Fotos preparadas'] = 'Photos prepared',
  ['Agora edite as fotos da coleção, marque com rótulo azul e use Propagar.'] = 'Now edit the photos in the collection, give them the blue label and use Propagate.',

  -- Propagar
  ['Selecione as fotos na Biblioteca e tente de novo.'] = 'Select the photos in the Library and try again.', ['lendo o catálogo'] = 'reading the catalog',
  ['Nenhuma foto-guia no projeto'] = 'No guide photo in this project',
  ['Edite algumas fotos de cada cena e marque com o rótulo azul (tecla 9). Depois propague.'] = 'Edit a few photos from each scene and give them the blue label (key 9). Then propagate.',
  ['Só há fotos-guia na seleção'] = 'Only guide photos are selected',
  ['Todas as fotos selecionadas têm rótulo azul. Selecione também as que devem receber a edição.'] = 'All selected photos have the blue label. Also select the ones that should receive the edit.',
  ['Este projeto ainda não tem as cenas marcadas, então uma foto pode usar a foto-guia de outra cena. Para separar as cenas, use Preparar.'] = 'This project has no scenes marked yet, so a photo may use the guide photo of another scene. To split the scenes, use Prepare.',
  ['Todas as cenas têm foto-guia.'] = 'Every scene has a guide photo.',
  ['%s sem foto-guia. As fotos delas usam a foto-guia mais parecida de outra cena e entram na coleção “%s”.'] = '%s without a guide photo. Those photos use the closest guide photo from another scene and go to the “%s” collection.',
  ['cena está'] = 'scene is', ['cenas estão'] = 'scenes are',
  ['comparando '] = 'comparing ', ['aplicando edições'] = 'applying edits', ['O motor não conseguiu terminar.'] = 'The engine could not finish.',
  ['edição de %s'] = 'edit from %s', ['calibração de %s'] = 'calibration of %s',
  ['foto editada.'] = 'photo edited.', ['fotos editadas.'] = 'photos edited.',
  ['Confiança alta: %d · média: %d · baixa: %d'] = 'Confidence high: %d · medium: %d · low: %d', ['%s de %d usadas.'] = '%s of %d used.',
  ['Cancelado no meio: as fotos que faltavam ficaram como estavam.'] = 'Canceled halfway: the remaining photos were left as they were.',
  ['foto corrigida à mão ficou como estava.'] = 'photo corrected by hand was left as it was.', ['fotos corrigidas à mão ficaram como estavam.'] = 'photos corrected by hand were left as they were.',
  ['Para refazer essas também, desmarque “Não mexer nas que corrigi à mão”.'] = 'To redo those too, untick “Leave the ones I corrected by hand”.',
  ['Painel Calibração aplicado em %s.'] = 'Calibration panel applied to %s.',
  ['foto-guia recebeu'] = 'guide photo received', ['fotos-guia receberam'] = 'guide photos received', [' só o painel Calibração da câmera.'] = ' only the camera\'s Calibration panel.',
  ['foto usou'] = 'photo used', ['fotos usaram'] = 'photos used', [' foto-guia de outra câmera.'] = ' a guide photo from another camera.',
  ['foto de cena sem foto-guia usou a de outra cena.'] = 'photo from a scene without a guide used one from another scene.',
  ['fotos de cenas sem foto-guia usaram a de outra cena.'] = 'photos from scenes without a guide used one from another scene.',
  ['foto-guia em preto e branco não serviu'] = 'black-and-white guide photo was not used', ['fotos-guia em preto e branco não serviram'] = 'black-and-white guide photos were not used',
  [' de base para fotos coloridas.'] = ' as a base for color photos.',
  ['Dica: use Preparar logo depois da seleção, antes de editar. A medição fica bem mais precisa.'] = 'Tip: use Prepare right after culling, before editing. The measurement is much more accurate.',
  ['%s (ex.: %s: %s).'] = '%s (e.g. %s: %s).', ['foto não pôde ser lida'] = 'photo could not be read', ['fotos não puderam ser lidas'] = 'photos could not be read',
  ['Não consegui gravar em %s. Motivo: %s'] = 'Could not write to %s. Reason: %s',
  ['As fotos para revisar estão na coleção “%s”.'] = 'The photos to review are in the “%s” collection.',
  ['O motor não conseguiu ler as cenas.'] = 'The engine could not read the scenes.', ['Propagar para %s?'] = 'Propagate to %s?',
  ['Cada foto recebe a edição da foto-guia mais parecida, com o brilho e o balanço de branco ajustados para ela.'] = 'Each photo gets the edit of the closest guide photo, with brightness and white balance adjusted to it.',
  ['“Propagar” não mexe nas fotos que você corrigiu à mão. “Refazer todas” troca também a edição delas.'] = '“Propagate” leaves the photos you corrected by hand. “Redo all” replaces their edit too.',
  ['Propagar'] = 'Propagate', ['Refazer todas'] = 'Redo all', ['Auri Edits: pronto'] = 'Auri Edits: done',

  -- janela
  ['Preferências'] = 'Preferences', ['Projeto'] = 'Project',
  ['Mais rápido. Junta momentos parecidos.'] = 'Faster. Joins similar moments.', ['Recomendado.'] = 'Recommended.', ['Separa melhor as mudanças de luz.'] = 'Better at splitting changes of light.',
  ['Todas com a exposição da foto-guia.'] = 'All with the guide photo\'s exposure.', ['Corrige metade do Normal.'] = 'Half the correction of Normal.',
  ['Clareia as escuras e escurece as claras.'] = 'Lifts the dark ones and lowers the bright ones.', ['Deixa o brilho ainda mais parecido.'] = 'Makes brightness even more alike.',
  ['Só as que têm mais chance de erro.'] = 'Only the ones most likely to be off.', ['O equilíbrio recomendado.'] = 'The recommended balance.', ['Também as que têm uma pequena dúvida.'] = 'Also the ones with a small doubt.',
  ['Olhando as cenas…'] = 'Looking at the scenes…', ['Ao preparar, dá para dividir as cenas de novo.'] = 'When preparing, you can split the scenes again.',
  ['foto separada para conferir'] = 'photo flagged for review', ['fotos separadas para conferir'] = 'photos flagged for review',
  ['de %s marcadas de azul'] = 'of %s labeled blue', ['foto marcada de azul'] = 'photo labeled blue', ['fotos marcadas de azul'] = 'photos labeled blue',
  ['Tudo pronto para propagar.'] = 'Ready to propagate.', ['Mais %s fora da coleção.'] = 'Plus %s outside the collection.',
  ['Atualiza sozinho enquanto você edita.'] = 'Updates by itself while you edit.', ['Use Preparar para escolher quais fotos editar.'] = 'Use Prepare to pick which photos to edit.',
  ['Nenhuma foto-guia ainda'] = 'No guide photo yet', ['Edite uma foto de cada cena e marque de azul (tecla 9).'] = 'Edit one photo per scene and label it blue (key 9).',
  ['Não consegui ler as cenas'] = 'Could not read the scenes', ['Projeto sem cenas marcadas'] = 'No scenes marked in this project',
  ['Uma foto pode usar a guia de outra cena. Para separar, use Preparar.'] = 'A photo may use a guide from another scene. To split them, use Prepare.',
  ['foto-guia com curva copiada'] = 'guide photo with a copied curve', ['fotos-guia com curva copiada'] = 'guide photos with a copied curve', ['Ajuste a curva antes: '] = 'Adjust the curve first: ',
  ['cena sem foto-guia'] = 'scene without a guide photo', ['cenas sem foto-guia'] = 'scenes without a guide photo', ['Usam a de outra cena e ficam separadas para conferir.'] = 'They use one from another scene and are flagged for review.',
  ['Tudo certo'] = 'All set', ['de %s fotos'] = 'of %s photos', ['Começando…'] = 'Starting…', ['Cancelando…'] = 'Canceling…',
  ['Selecione as fotos no Lightroom ou escolha “Projeto inteiro”.'] = 'Select the photos in Lightroom or choose “Whole project”.',
  ['Não edite as fotos até terminar.'] = 'Do not edit the photos until it finishes.',
  ['Dividir as cenas de novo?'] = 'Split the scenes again?',
  ['Você mudou quantas fotos quer editar. Para isso valer, as marcas da coleção “%s” deste projeto são trocadas por uma divisão nova.\n\nSe você já corrigiu as cenas à mão, essas correções se perdem.'] = 'You changed how many photos you want to edit. For that to take effect, this project\'s marks in the “%s” collection are replaced by a new split.\n\nIf you corrected the scenes by hand, those corrections are lost.',
  ['Dividir de novo'] = 'Split again', ['Manter as cenas'] = 'Keep the scenes',
  ['Quando terminar, esta janela volta para a frente.'] = 'This window comes back to the front when it is done.', ['Pode deixar trabalhando.'] = 'You can leave it working.',
  ['Propagação com avisos'] = 'Propagation with warnings', ['Edição propagada'] = 'Edit propagated', ['Nenhuma foto para mostrar'] = 'No photos to show',
  ['Preparar'] = 'Prepare', ['Propagar em'] = 'Propagate to', ['Use Preparar para separar as cenas.'] = 'Use Prepare to split the scenes.',
  ['Resumo da última propagação'] = 'Last propagation summary', ['Nenhuma propagação ainda.'] = 'No propagation yet.',
  ['Nenhuma foto deste projeto ficou separada para conferir.'] = 'No photo in this project was flagged for review.',
  ['Abra a pasta do projeto na Biblioteca (ou selecione uma foto dela) e abra o Auri Edits de novo.'] = 'Open the project folder in the Library (or select one of its photos) and open Auri Edits again.',
  ['Versão %s'] = 'Version %s',

  -- atualização
  ['Auri Edits %s disponível'] = 'Auri Edits %s is available', ['Você usa a %s.'] = 'You are using %s.',
  ['O navegador baixa um arquivo com o instalador e as instruções. Suas calibrações e projetos continuam como estão.'] = 'Your browser downloads a file with the installer and instructions. Your calibrations and projects stay as they are.',
  ['O navegador baixa o plugin. Feche o Lightroom e troque só o AuriEdits.lrplugin que está em:\n%s'] = 'Your browser downloads the plug-in. Quit Lightroom and replace only the AuriEdits.lrplugin found in:\n%s',
  ['Baixar'] = 'Download', ['Depois'] = 'Later', ['Pular esta versão'] = 'Skip this version',
  ['O Auri Edits está em dia'] = 'Auri Edits is up to date', ['Você já usa a versão mais nova (%s).'] = 'You already have the newest version (%s).',
  ['Não consegui procurar atualização'] = 'Could not check for updates', ['Confira a internet e tente de novo.'] = 'Check your internet connection and try again.',

  -- câmeras
  ['Sombras · Tint'] = 'Shadows · Tint', ['Vermelha · Matiz'] = 'Red · Hue', ['Vermelha · Saturação'] = 'Red · Saturation', ['Verde · Matiz'] = 'Green · Hue',
  ['Verde · Saturação'] = 'Green · Saturation', ['Azul · Matiz'] = 'Blue · Hue', ['Azul · Saturação'] = 'Blue · Saturation',
  ['Não consegui ler as câmeras e o histórico'] = 'Could not read the cameras and history', ['  (referência)'] = '  (reference)',
  ['Câmera de referência: as outras são calibradas para ficar com a cor desta. Ela nunca recebe correção.'] = 'Reference camera: the others are calibrated to match its color. It never receives a correction.',
  ['Atualizada em %s'] = 'Updated on %s', ['Sem data'] = 'No date', ['versão anterior guardada'] = 'previous version kept', ['versões anteriores guardadas'] = 'previous versions kept',
  ['Painel Calibração'] = 'Calibration panel',
  ['Cada câmera recebe estes valores do painel Calibração em todas as fotos, inclusive nas fotos-guia. Temperatura e tint não mudam aqui: entre câmeras, o balanço de branco segue o As Shot de cada uma.'] = 'Each camera gets these Calibration panel values on all its photos, guide photos included. Temperature and tint do not change here: between cameras, white balance follows each one\'s As Shot.',
  ['Neste projeto, sem calibração: '] = 'In this project, without calibration: ', ['Adicionar'] = 'Add', ['Nenhuma câmera cadastrada.'] = 'No cameras yet.',
  ['Câmera:'] = 'Camera:', ['Usar a calibração desta câmera'] = 'Use this camera\'s calibration', ['Notas:'] = 'Notes:', ['Zerar esta câmera'] = 'Reset this camera',
  ['Voltar à versão anterior'] = 'Back to previous version',
  ['As mudanças valem a partir do próximo Propagar. Cada mudança guarda a versão anterior, para voltar atrás.'] = 'Changes apply from the next Propagate. Each change keeps the previous version, so you can go back.',
  ['Cores das câmeras'] = 'Camera colors', ['Salvar'] = 'Save', ['Não consegui salvar as mudanças'] = 'Could not save the changes',

  -- histórico e cache
  ['Histórico'] = 'History', ['Quando'] = 'When', ['Catálogo'] = 'Catalog', ['Fotos'] = 'Photos', ['Alta · Média · Baixa'] = 'High · Medium · Low',
  ['Fotos-guia'] = 'Guide photos', ['Outra câmera'] = 'Other camera', ['%d de %d'] = '%d of %d', ['%d/%m %H:%M'] = '%m/%d %H:%M', ['Fechar'] = 'Close',
  ['As últimas propagações, da mais recente para a mais antiga. “Outra câmera” = fotos que usaram foto-guia de outra câmera.'] = 'The latest propagations, newest first. “Other camera” = photos that used a guide photo from another camera.',
  ['Limpar cache'] = 'Clear cache', ['O cache já está vazio.'] = 'The cache is already empty.', ['Limpar o cache do Auri Edits?'] = 'Clear the Auri Edits cache?',
  ['Vão para o Lixo (%s): medidas das fotos, registros das rodadas, As Shot guardado, histórico e arquivos temporários.\n\nFicam: a calibração das câmeras, os ajustes do motor e as medidas das fotos-guia azuis deste projeto.\n\n⚠ Para preparar de novo, as outras fotos precisam estar sem edição (Revelação > Configurações > Redefinir). Outros projetos em andamento também precisam disso. No próximo Propagar, toda foto já editada conta como corrigida à mão: para refazer, desmarque “Não mexer nas que corrigi à mão”.'] =
    'Moved to the Trash (%s): photo measurements, run records, stored As Shot values, history and temporary files.\n\nKept: camera calibration, engine settings and the measurements of this project\'s blue guide photos.\n\n⚠ To prepare again, the other photos must have no edits (Develop > Settings > Reset). The same goes for other projects in progress. On the next Propagate, every edited photo counts as corrected by hand: to redo them, untick “Leave the ones I corrected by hand”.',
  ['Não consegui limpar o cache'] = 'Could not clear the cache', ['Cache limpo'] = 'Cache cleared', ['%s foram para o Lixo.'] = '%s moved to the Trash.',

  -- Gerenciador de plug-ins
  ['Motor:'] = 'Engine:', ['verificando…'] = 'checking…', ['não encontrado'] = 'not found', ['não respondeu'] = 'did not answer', ['Local do motor:'] = 'Engine location:',
  ['Calibração:'] = 'Calibration:', ['Abrir pasta'] = 'Open folder',
  ['Uso: Biblioteca > Extras de plug-in > Auri Edits… · 1. Preparar logo depois da seleção · 2. Editar as fotos separadas e marcar de azul · 3. Propagar · 4. Conferir.'] = 'Use: Library > Plug-in Extras > Auri Edits… · 1. Prepare right after culling · 2. Edit the chosen photos and label them blue · 3. Propagate · 4. Review.',
  ['Desenvolvido para Auri Memórias por Lucas Haliax.'] = 'Developed for Auri Memórias by Lucas Haliax.',
}

return Idioma
