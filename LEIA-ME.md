# Auri Edits (v0.7.0)

Plugin do Lightroom Classic. Tudo fica dentro do Lightroom: analisar, sugerir âncoras,
propagar, câmeras, ajustes do motor e histórico. O motor (`auri-engine`) vai dentro do
plugin, na pasta `bin`.

## 1. Compilar

Dê dois cliques em **Compilar Auri Edits.command** (precisa do Xcode instalado).
No fim abre a pasta `Compilado` com o **AuriEdits.lrplugin** (já com o motor dentro).
Os arquivos temporários da compilação ficam em `~/Library/Caches/Auri Edits Build`,
fora do iCloud.

Se aparecer algum erro, mande um print da janela do Terminal ou o arquivo
`compilacao.log` que fica nesta pasta.

## 2. Instalar

O plugin fica em `Lightroom Plugins/Auri Edits/`, igual ao Snapshotter:

- `Auri Edits/AuriEdits.lrplugin`: o plugin
- `Auri Edits/Calibração`: calibração das câmeras e ajustes do motor (sincronizada no
  iCloud; o "Limpar cache…" nunca mexe nela)

Para atualizar: feche o Lightroom (Cmd+Q), substitua só `Auri Edits/AuriEdits.lrplugin`
pelo de `Compilado` e abra o Lightroom. Em Arquivo > Gerenciador de plug-ins > Auri Edits,
a linha "Motor" deve mostrar 0.7.0.

## 3. Menu (Biblioteca > Extras de plug-in, ou Arquivo > Extras de plug-in)

- **Auri Edits…**: a janela com as abas abaixo.
- **Analisar**: mede as fotos do projeto e sugere as âncoras (igual ao passo 1).
- **Analisar selecionadas**: o mesmo, só com as fotos selecionadas. Na coleção "Editar estas",
  só as sugestões dessas fotos são trocadas; as do resto do projeto ficam.
- **Propagar…**: aplica as edições nas fotos selecionadas. Valem todas as âncoras azuis do
  projeto, mesmo as que não estão selecionadas.

As fotos rejeitadas (bandeira preta) ficam de fora de tudo. O plugin não mexe em rótulos de
cor: as fotos para revisar entram e saem sozinhas da coleção "Auri Edits · Revisar" a cada
propagação. A janela do Propagar pergunta se mantém as fotos que você corrigiu à mão.

### Cenas

Cena = mesmo lugar e mesma luz, em sequência. Cada foto só usa âncoras da própria cena.

- O primeiro **Analisar** do projeto põe a primeira foto de cada cena na coleção "Início de cena".
- Corrija a coleção: tire as que sobram, ponha as que faltam e rode Analisar de novo (é rápido,
  não mede outra vez). Se o projeto já tem fotos nela, o plugin não muda a coleção.
- Para o plugin dividir do zero, tire as fotos do projeto dessa coleção e rode Analisar.
- Com duas câmeras, marque a primeira foto da cena em cada uma. Câmera sem nenhuma marca segue
  o horário das marcas das outras.
- Cena sem âncora: o Propagar avisa antes, usa a âncora mais parecida de outra cena e manda as
  fotos para "Revisar".

## 4. A janela

- **Projeto**: 1. Analisar · 2. Editar as âncoras (rótulo azul) · 3. Propagar.
- **Câmeras**: painel Calibração de cada câmera (R8 e 6D em relação à EOS R). Vale para
  todas as fotos da câmera, inclusive as âncoras. Cada mudança guarda a versão anterior
  ("Voltar à versão anterior").
- **Ajustes**: pesos da escolha da âncora, limites de confiança, exposição e balanço de
  branco, com os padrões do projeto teste e "Voltar aos padrões".
- **Histórico**: as últimas propagações.
- **Cache**: mostra onde está a pasta Calibração e quanto o cache ocupa, com um botão
  "Limpar cache…" (vai para o Lixo; a calibração fica).

"Salvar e fechar" grava o que mudou em Câmeras e Ajustes; "Cancelar" descarta.

## 5. Como a propagação decide

- Cada foto copia a âncora mais parecida da mesma cena, de qualquer câmera (a da mesma câmera tem uma
  pequena preferência).
- Mesma câmera e mesma cena: balanço de branco igual ao da âncora.
- Outra câmera: a correção de balanço de branco da âncora vai relativa ao As Shot de cada
  câmera (R8 no As Shot ≈ R no As Shot).
- Painel Calibração da câmera em todas as fotos dela. Temperatura e tint nunca são
  "calibrados".
- A sugestão de âncoras divide as cenas por câmera: cada câmera ganha âncoras próprias.

Calibração e ajustes: `Lightroom Plugins/Auri Edits/Calibração` (cameras.json, settings.json).
Cache: `~/Library/Application Support/Auri Edits` (medidas/, propagadas/, as-shot.json,
history/) e os registros ao lado do catálogo.
