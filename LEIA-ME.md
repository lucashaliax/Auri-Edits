# Auri Edits (v1.3.0)

Plugin do Lightroom Classic. Tudo fica dentro do Lightroom: preparar, editar,
propagar, conferir, câmeras e histórico. O motor (`auri-engine`) vai dentro do
plugin, na pasta `bin`.

## 1. Compilar

Dê dois cliques em **Compilar Auri Edits.command** (precisa do Xcode instalado).
No fim abre a pasta `Compilado` com o **AuriEdits.lrplugin** (já com o motor dentro).
Os arquivos temporários da compilação ficam em `~/Library/Caches/Auri Edits Build`,
fora do iCloud.

Se aparecer algum erro, mande um print da janela do Terminal ou o arquivo
`compilacao.log` que fica nesta pasta.

## 2. Instalar

Para outras pessoas, o caminho é o instalador do [README](README.md). Ele põe o plugin em
`~/Library/Application Support/Adobe/Lightroom/Modules` e a calibração fica em
`~/Library/Application Support/Auri Edits/Calibração`. O que vem abaixo é a instalação à mão, em uma pasta própria.

O plugin fica em `Lightroom Plugins/Auri Edits/`, igual ao Snapshotter:

- `Auri Edits/AuriEdits.lrplugin`: o plugin
- `Auri Edits/Calibração`: calibração das câmeras e ajustes do motor (sincronizada no
  iCloud; o "Limpar cache…" nunca mexe nela)

Para atualizar: feche o Lightroom (Cmd+Q), substitua só `Auri Edits/AuriEdits.lrplugin`
pelo de `Compilado` e abra o Lightroom. Em Arquivo > Gerenciador de plug-ins > Auri Edits,
a linha "Motor" deve mostrar 1.3.0.

## 3. Menu (Biblioteca > Extras de plug-in, ou Arquivo > Extras de plug-in)

- **Auri Edits…**: a janela (ver 4). Para abrir pelo teclado: Ajustes do Sistema > Teclado > Atalhos
  de Teclado > Atalhos de Apps > + > Adobe Lightroom Classic. No título do menu, digite três espaços
  e `Auri Edits…` (com o caractere …, Option + ;) e escolha o atalho, por exemplo ⌃⌥A.
- **Preparar fotos**, **Preparar selecionadas** e **Propagar…**: os mesmos passos, sem abrir a janela.
  O Propagar… do menu edita só as fotos selecionadas, com as fotos-guia do projeto inteiro.

Foto-guia (nos arquivos do motor, "âncora") = foto editada à mão e marcada com o rótulo azul.
As fotos rejeitadas (bandeira preta) ficam de fora de tudo. O plugin não mexe em rótulos de
cor: as fotos para conferir entram e saem sozinhas da coleção "Auri Edits · Revisar" a cada
propagação.

### Cenas

Cena = mesmo lugar e mesma luz, em sequência. Cada foto só usa fotos-guia da própria cena.

- O primeiro **Preparar** do projeto põe a primeira foto de cada cena na coleção "Início de cena".
- Corrija a coleção: tire as que sobram, ponha as que faltam e prepare de novo (é rápido,
  não mede outra vez). Se o projeto já tem fotos nela, o plugin não muda a coleção.
- Para o plugin dividir do zero, tire as fotos do projeto dessa coleção e prepare.
- Com duas câmeras, marque a primeira foto da cena em cada uma. Câmera sem nenhuma marca segue
  o horário das marcas das outras.
- Cena sem foto-guia: o Propagar avisa antes, usa a foto-guia mais parecida de outra cena e manda as
  fotos para "Revisar".

## 4. A janela

Fica aberta ao lado do Lightroom. O projeto é a pasta da foto selecionada; ao selecionar uma foto
de outra pasta, a janela troca de projeto. A aparência padrão é a do sistema: clara com o Mac no modo claro, grafite com o Mac no escuro.

1. **Preparar**: antes de editar. Mede a luz das fotos, separa as cenas e escolhe quais você edita.
2. **Editar**: abre a coleção das escolhidas na Revelação e conta as marcadas de azul (tecla 9).
3. **Propagar**: cada foto recebe a edição da foto-guia mais parecida. "Não mexer nas que corrigi à
   mão" volta marcado a cada rodada.
4. **Conferir**: abre a coleção das fotos que merecem uma olhada.

Na primeira abertura, a janela pergunta o idioma e a aparência e mostra um guia de cinco páginas.

**Aparência e sobre** (dentro das Preferências): aparência (Sistema, Claro ou Grafite), idioma, versão, rever o guia e
procurar atualização. O aviso de versão nova aparece sozinho, no máximo uma vez por dia.

**Preferências** (ícone no alto): brilho, quantas fotos separar para conferir, trazer a janela para a
frente ao terminar, cores das câmeras, histórico e limpar cache. "Normal" é o comportamento padrão.

## 5. Como a propagação decide

- Cada foto copia a foto-guia mais parecida da mesma cena, de qualquer câmera (a da mesma câmera tem uma
  pequena preferência).
- Mesma câmera e mesma cena: balanço de branco igual ao da foto-guia.
- Outra câmera: a correção de balanço de branco da foto-guia vai relativa ao As Shot de cada
  câmera (R8 no As Shot ≈ R no As Shot). O As Shot é lido no Preparar: projeto preparado antes da 1.0.1
  não tem esse valor, e o resumo do Propagar avisa quando isso afeta alguma foto.
- Painel Calibração da câmera em todas as fotos dela. Temperatura e tint nunca são
  "calibrados".
- A sugestão de fotos-guia divide as cenas por câmera: cada câmera ganha fotos-guia próprias.

Calibração e ajustes do motor: `Lightroom Plugins/Auri Edits/Calibração` (cameras.json, settings.json).
Cache: `~/Library/Application Support/Auri Edits` (medidas/, propagadas/, as-shot/,
history/) e os registros ao lado do catálogo.
