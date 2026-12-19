# Auri Edits · Fase 3 (v0.4.0)

Plugin do Lightroom + app Auri Edits para Mac. O plugin faz o dia a dia dentro do
Lightroom (analisar, sugerir âncoras, propagar). O app cuida da manutenção: biblioteca
de câmeras, calibração de câmeras novas, ajustes do motor e histórico.

## 1. Compilar (no MacBook com Xcode)

Dê dois cliques em **Compilar Auri Edits.command**. O Terminal abre e compila o motor
e o app (na primeira vez leva alguns minutos). No fim abre a pasta `Compilado` com:

- **Auri Edits.app**
- **AuriEdits.lrplugin** (já com o motor dentro)

Se aparecer algum erro, mande um print da janela do Terminal ou o arquivo
`compilacao.log` que fica nesta pasta.

Se o macOS não deixar abrir o `.command`: clique com o botão direito > Abrir.

## 2. Instalar (no Mac mini)

1. Copie a pasta `Compilado` para o Mac mini (AirDrop serve).
2. Arraste **Auri Edits.app** para a pasta Aplicativos.
3. Na primeira vez o macOS avisa que não conhece o desenvolvedor. Abra Ajustes do
   Sistema > Privacidade e Segurança, role até o aviso do Auri Edits e clique em
   **Abrir Mesmo Assim**.
4. Troque o plugin: substitua a pasta `AuriEdits.lrplugin` antiga pela nova e, no
   Lightroom, Arquivo > Gerenciador de plug-ins > Auri Edits > **Recarregar plug-in**.
   A linha "Motor" deve mostrar 0.4.0.

## 3. O app

- **Câmeras**: a biblioteca (EOS R de referência, R8 e 6D calibradas). Dá para ajustar
  os valores à mão, desligar uma câmera, ver e restaurar versões anteriores.
  Câmeras que apareceram num casamento sem calibração aparecem em "Sem calibração".
- **Calibração**: as calibrações automáticas, com o antes e depois de cada par.
- **Ajustes do motor**: quanto compensar de exposição, limites de confiança etc., com
  os valores padrão do casamento teste e botão para restaurar.
- **Histórico**: cada vez que o Propagar rodou, com confiança, câmeras e avisos.

## 4. Calibrar uma câmera nova

1. Num casamento em que a câmera nova e a EOS R fotografaram juntas, analise, edite as
   âncoras e propague como sempre.
2. No Lightroom: Auri Edits… > grupo **Câmeras** > **Calibrar câmera…** (ou
   Biblioteca > Extras de plug-in > Calibrar câmera…). O plugin acha fotos das duas
   câmeras tiradas com menos de 30 segundos de diferença e exporta até 6 pares,
   como estão. Nada muda no catálogo.
3. O app abre na tela Calibração com o que mediu (brancos e pele) e a proposta.
   Confira o antes e depois, ajuste se quiser e clique em **Aprovar**.
4. Para conferir: propague de novo e rode Calibrar câmera mais uma vez. A rodada
   nova deve dizer "dentro da margem de medição".

Os dados ficam em `~/Library/Application Support/Auri Edits`
(cameras.json, settings.json, history/, calibracao/).
