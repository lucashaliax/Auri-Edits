# Auri Edits: contexto para o Claude

Plugin do Lightroom Classic (Lua) + motor em Swift (`auri-engine`) que copia a edição das
**âncoras** (fotos com rótulo AZUL, editadas à mão) para as outras fotos de um projeto.
O usuário é fotógrafo (Auri Memórias), não programa: explicar em português, passo a passo, sem jargão.

## Estrutura

- `engine/`: pacote Swift `AuriCore` + CLI `auri-engine`. O plugin chama o motor com arquivos JSON
  (`--job` / `--out`). Comandos: `analyze`, `scenes`, `propagate`, `config`, `fontes`.
- `plugin/AuriEdits.lrplugin/`: o plugin. Menu: **Auri Edits…** (janela flutuante com os passos Preparar,
  Editar, Propagar, Conferir e as Preferências), **Preparar fotos**, **Preparar selecionadas**, **Propagar…**.
  `Painel.lua` = telas; `Janela.lua` = peças do desenho (ler as regras no topo); `Extras.lua` = caixas de câmeras,
  histórico e cache; `img/` é gerada por `plugin/desenhos/gerar.sh` (o desenho está em `telas.py`); `fontes/` = Inter Tight e IBM Plex Mono.
- `publicar/empacotar.sh`: monta os arquivos do release (instalador .pkg em zip e plugin em zip); `divulgacao/`: as 4 imagens do README (`gerar.sh`).
- `Compilar Auri Edits.command`: compila o motor e monta `Compilado/AuriEdits.lrplugin`.
- `testes/` (fora do Git, só neste Mac): projeto teste, bases de regressão, XMPs das âncoras,
  exemplos de calibração e o contexto antigo (`CONTEXTO-AURI-EDITS.md`, v0.4.0).

## Compilar e testar

- Xcode instalado. Sempre usar `--scratch-path "$HOME/Library/Caches/Auri Edits Build/<engine|engine-debug>"`
  (o script já usa). Testes: `cd engine && swift test --scratch-path ...` (33 testes; precisam do Xcode: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer).
- Lua: `simulador/rodar.sh` roda a janela inteira num Lightroom de mentira (com a Lua do próprio
  Lightroom e o motor de verdade, em pastas isoladas) e gera o desenho das telas em HTML. Rodar a cada mudança nos .lua.
  `textos.py` (roda junto) acusa frase sem tradução. O c4 falha em "vao para Revisar" desde a v1.1.0: 4 RAW do teste saíram do disco Endurance.
- O usuário instala e testa no Lightroom. **Não operar o Lightroom.**

## Instalação (no Mac do usuário)

`~/Documents/Trabalho/Software/Lightroom Plugins/Auri Edits/`
- `AuriEdits.lrplugin`: trocar só esta pasta pela de `Compilado` a cada versão (Lightroom fechado).
- `Calibração/` (`cameras.json`, `settings.json`): sincronizada no iCloud, **nunca apagar nem limpar**.
  O plugin passa essa pasta ao motor em `AURI_CONFIG_DIR`.
- Cache (medidas, propagadas, as-shot, history): `~/Library/Application Support/Auri Edits`;
  registros ao lado do catálogo; temporários `auri-edits-*`. Botão "Limpar cache…" manda tudo para o Lixo.

## Regras que não mudam

- **Nunca alterar os XMP da pasta dos RAW.** O plugin só grava no catálogo.
- **Não revelar o RAW pelo macOS (Core Image / Preview) para medir.** Medir sempre pela renderização do
  próprio Lightroom (Analisar, antes de editar). Foto já editada ou azul não é medida de novo.
- Âncora = rótulo azul. O plugin só grava nas âncoras as chaves do painel Calibração.
- Antes de mandar versão nova, conferir contra o resultado aprovado
  (`python3 reg.py` em `simulador`: motor aprovado × motor novo, tem que dar 0 diferentes; a referência fica em `testes/regressao`).
- Textos para o usuário: "projeto", nunca "casamento". Interface com cara de produto acabado,
  janela de largura fixa (texto quebrado é medido por `linhasPara`).
- Commit e push só quando o usuário pedir. Não colocar dados de clientes no repositório.

## Decisões de calibração e balanço de branco (v0.5+)

- Calibração = só o painel Calibração (RedHue, RedSaturation, ...). Nunca temperatura/tint.
  É universal: toda foto de câmera calibrada recebe o painel (EOS R é a referência; R8 e 6D têm valores).
- Mesma sequência (mesma câmera, até 10 min): a âncora mais próxima no tempo ganha se estiver a até
  0,75 da mais parecida e mantiver confiança alta (`Propagator.sequenceMargin`; caso EOSR1474).
- Vizinhas: foto entre a anterior e a seguinte (mesma câmera, até 30 s) que usam a mesma âncora segue
  essa âncora (`Propagator.neighborSeconds`; casos EOSR1457 e EOSR2388).
- Exposição: compensa o brilho médio; quando foto e âncora têm brancos visíveis (topo do histograma entre
  -0,5 e -0,03) e a mesma velocidade e abertura, a posição dos brancos só pode DIMINUIR a compensação
  (véu, vestido). Nunca aumenta:
  à noite o topo do histograma são as luzes. O ISO não chega ao motor (a prévia do LR não traz).
- A âncora pode ser de qualquer câmera (a mais parecida; outra câmera tem penalidade `otherCameraPenalty`).
- Mesma câmera e mesma cena (até 10 min, `sceneWindowSeconds`): copia o balanço de branco da âncora
  (ignora os pulos do AWB; decisão do usuário em 20/12/2026). Mesma câmera em outro momento: relativo ao As Shot.
- Outra câmera: temperatura × (As Shot alvo / As Shot âncora) e tint + (diferença de As Shot).
  O plugin não consegue ler o As Shot de foto sem edição: o motor lê do JPEG da prévia, no Preparar (v1.0.1,
  `AsShotCache.Entry.preview`). Esse valor **nunca** entra entre fotos da mesma câmera: traria de volta os pulos do AWB.
  Offsets medidos por pixel foram testados e rejeitados (ruído entre ambientes).
- Painel: remove o da câmera da âncora (se ela já tinha) e soma o da câmera alvo. Vale por controle:
  âncora só com RedHue mexido ainda recebe o RedSaturation (`Propagator.isSet`).

## Decisões de uso (22/12/2026)

- O plugin não põe nem tira rótulo de cor; o usuário usa só o azul (âncora). A coleção "Revisar" é
  atualizada a cada Propagar: saem as fotos da rodada, entram as de confiança média/baixa e as que falharam.
- Rejeitadas (bandeira preta) ficam fora de tudo (`Comum.coletar`).
- Propagar pergunta toda vez se mantém as fotos corrigidas à mão (`PropagatedRecord.isManual`).
  Foto editada à mão que nunca passou pelo Propagar também conta (v1.0.1); depois de Limpar cache, todas as editadas contam.
- Menu Propagar: edita só as selecionadas, com as âncoras do projeto inteiro.
- Cena = mesmo lugar e mesma luz, em sequência; pose, pessoas e enquadramento não abrem cena.
  Vêm da coleção "Início de cena" (`Job.sceneStarts`, `SceneLines`), que o Analisar só preenche se o projeto não tiver marcas.
  Com marcas, só concorrem âncoras da mesma cena e o balanço de branco é copiado pela cena, não pelos 10 min.
  Cena sem âncora usa outra cena, com confiança no máximo média. Sem marcas, vale a regra antiga.
- Divisão automática: `Propagator.segment`. Gabarito e protótipos em `testes/cenas-gabarito/`.
- Interface (22/12/2026): nos textos, "foto-guia" (nunca "âncora") e "Preparar" (nunca "Analisar"); 3º passo = Propagar.
  Só o plugin, sem aplicativo separado e sem clique por foto. "Normal" nas escolhas = não manda
  nada ao motor. As escolhas ficam nas prefs do plugin, não no settings.json. Volta: tag `antes-da-interface` (v0.7.0).
- Visual Mira (v1.2.0, 24/12/2026): guia do usuário (instrumento escuro, um acento vermelho), preview em `testes/mockups/build-v7-mira.py`.
  Textos e botões fixos vão pintados nas imagens (mudou o texto = mudar `telas.py` e rodar `gerar.sh`); o que muda é escrito por cima.
  Fontes (Inter Tight e IBM Plex Mono) emprestadas pelo motor até o fim da sessão, sem instalar. Sem ilustrações.
  Cada número aparece uma vez: a quantidade de fotos fica no botão. Vermelho só no passo ativo e em tarefa. Volta: tag `v1.1.0`.
- v1.3.0 (28/12/2026), decisões do usuário:
  - Aparência: Sistema (padrão; Mac no claro = claro, no escuro = grafite), Claro ou Grafite. O tema preto foi removido. Trocar tema ou idioma fecha e reabre a janela.
  - Idiomas: português e inglês. Textos em português no código, dentro de `T '...'` (`Idioma.lua`); os pintados em `desenhos/ingles.py`; os do motor em `tr(...)`;
    os menus seguem o idioma do Lightroom (`TranslatedStrings_pt.txt`). Coleção que já existe no catálogo mantém o nome.
    Os botões e linhas têm que cair no mesmo lugar nos dois idiomas: `gerar.sh` para com erro se não couber.
  - Primeira abertura (`Guia.lua`): idioma e aparência, depois o guia. Sobre: "Desenvolvido para Auri Memórias por Lucas Haliax".
  - Atualização (`Atualizacao.lua`): pergunta ao GitHub qual é o último release, no máximo uma vez por dia. O repositório precisa ser público.
  - **Todo release** leva os dois arquivos de `publicar/empacotar.sh`, com os mesmos nomes de sempre (`Auri-Edits.zip`, `AuriEdits-plugin.zip`): o README e o aviso apontam para eles.
    Trocar a versão em `Info.lua` e `Job.swift`. Sem conta de desenvolvedor da Apple, o Mac pede "Abrir Mesmo Assim".
  - **O repositório é público**: nada de clientes nem e-mail pessoal. O instalador não é para o Mac do usuário (o plugin dele fica na pasta própria; dariam dois).
- Ponto de volta: tag `antes-das-cenas` (v0.6.13) e `testes/marco-antes-das-cenas/`.
