# Problemas e descobertas do motor (22/12/2026, v0.6.12)

Documento para a próxima sessão do Claude que for trabalhar no plugin. Nada no código foi alterado: só análise.

## Para quem vai consertar

- O usuário quer o motor confiável em três passos: **separar as cenas → editar as âncoras → propagar** com exposição, balanço de branco e diferença de câmeras corretos.
- **Treinamento está fora** (aprender com casamentos entregues). Ele rejeitou.
- **Juntar Select e Auri Edits num app só: adiado.** Seguir consertando o plugin.
- As regras do `CLAUDE.md` continuam valendo.

## Situação na v0.6.13 (22/12/2026)

- **Corrigidos:** P5, P6 (pergunta toda vez), P7 (o plugin não usa mais rótulos; só a coleção Revisar), P8 (só o aviso), P10, P11, P12 (ignoradas em tudo).
- **Abertos:** P9 (olhar a exposição faria um preset de importação impedir a medição).
- **v0.7.0 (a testar no Lightroom):** P1 a P3 (o Propagar respeita as cenas da coleção "Início de cena"; avisa cenas sem âncora). P4: âncora de outra câmera na mesma cena ainda pode ter confiança alta. A força da compensação de exposição não mudou.
- **Confirmado pelo usuário:** cena = mesmo lugar e mesma luz.
- Catálogo de teste novo: `/Volumes/TARS 1TB/Test Catalog` (519 fotos, EOS R).

### Gabarito de cenas (519 fotos, 1 câmera; marcado olhando as miniaturas)

39 cenas (38 cortes), 12 delas com 1 ou 2 fotos. Folga de 2 fotos no acerto. Protótipos em `testes/cenas-gabarito/`.

| Método | Cortes achados | Cortes feitos |
|---|---|---|
| Atual, sensibilidade 3 | 14 | 22 |
| Atual, sensibilidade 5 | 23 | 50 |
| Fusão de vizinhas (Ward) + pausa, melhor equilíbrio | 31 (82%) | 45 |

- Os parâmetros foram escolhidos neste mesmo projeto; escolhendo em metade das fotos e medindo na outra, a fusão acha 13 de 19 em cada metade. A meta de 90% **não** foi atingida com folga.
- Fotos com edição de outra cena no motor 0.6.13: 109 de 500 com as 18 âncoras sugeridas (39 com confiança alta); 73 de 479 com uma âncora por cena (24 com alta). Só pôr mais âncoras não resolve: o Propagar precisa respeitar a cena.

**Na v0.7.0 (motor real):** divisão automática acha 30 dos 38 cortes com 46 feitos. Com as marcas do usuário e as 23 sugeridas editadas: 0 fotos de outra cena com confiança alta; 45 de 496 vêm de outra cena (19 cenas pequenas sem âncora) e vão para Revisar. Projeto grande sem marcas: 0 de 4.634 diferentes da v0.6.13; divisão automática de 161 para 275 cenas e de 35 para 100 sugestões.

## 1. Problemas confirmados no código

### P1. O Propagar ignora as cenas (o principal)
`Propagator.run`, passo 4 (`engine/Sources/AuriCore/Propagator.swift:143-168`), procura a âncora mais parecida **no projeto inteiro**. `Scenes.swift` só serve para sugerir âncoras; o resultado das cenas nunca chega à propagação. Mesmo com cenas perfeitas, a foto continuaria pegando edição de outra cena.

Medido no resultado salvo da v0.5.0 (4.797 fotos, cenas na sensibilidade 3):
- 1.251 fotos (27%) recebem edição de outra cena; 616 delas saem com confiança **alta**.
- Dessas, 600 tinham âncora na própria cena e usaram outra.

### P2. O balanço de branco é copiado por relógio, não por cena
`Propagator.swift:285-288`: mesma câmera e até 10 min (`sceneWindowSeconds`) copia temperatura e tint da âncora, mesmo que a luz tenha mudado (ex.: de fora para dentro). Nas edições dele, o balanço fica até 15 mired em 82% das fotos a 10–60 s, mas só 66% a 3–10 min.

### P3. Cena pode ficar sem âncora própria, sem aviso
`Scenes.swift:141-163`: uma cena conta como "coberta" por âncora (ou sugestão) de **outra cena** ou de **outra câmera**, então não recebe sugestão. Cenas com menos de 6 fotos (`minGroup`) nunca recebem. Na medição, com as âncoras que ele editou: 53 de 154 cenas sem âncora (quanto disso vem desta regra não foi medido).

### P4. Âncora de outra câmera pode sair com confiança alta
`Propagator.swift:152-154` (penalidade de só 0,5). Na medição: 302 fotos usaram outra câmera, 77 com confiança alta. Outra câmera não substitui âncora própria: EOS R 70% perto com a própria contra 25% com a outra; R8 34% contra 18%.

### P5. Calibração: um controle mexido à mão engana o motor
`Propagator.swift:234-236` e `306-308`: se **qualquer** controle da calibração da câmera estiver diferente de zero na âncora, o motor acha que a calibração inteira já foi aplicada. Nos dados dele há âncoras R8 com só `RedHue` 6 ou 7 (e `RedSaturation` 0). Efeito: a âncora não recebe a calibração; fotos R8 dela ficam sem o `RedSaturation -3`; fotos de outra câmera recebem um ajuste invertido (+3).
Na v0.5.0: 5 âncoras suspeitas, 113 fotos que as usam (109 R8, 4 R).

### P6. Rodar o Propagar de novo apaga correções feitas à mão
`plugin/AuriEdits.lrplugin/Propagacao.lua:180-186`: aplica em toda foto que não é azul. Se ele corrigir uma foto amarela ou vermelha e rodar de novo (depois de criar mais âncoras, por exemplo), a correção é sobrescrita.

### P7. Propagar troca as cores de rótulo dele
`Propagacao.lua:167-175`: confiança média vira amarelo e baixa vira vermelho por cima de qualquer cor (verde, roxo, cores da seleção). Confiança alta apaga amarelo/vermelho mesmo que tenha sido ele quem marcou.

### P8. Âncora e foto podem ser medidas de fontes diferentes
`Analise.lua:34-35` não mede foto azul. Se a âncora for editada e marcada antes de "Analisar", ela é medida pela prévia da câmera e as outras pela renderização do Lightroom. O motor compara as duas como se fossem iguais (afeta escolha da âncora e compensação de exposição). O aviso existe, mas só conta quantas fotos; não diz que são âncoras.

### P9. "Já editada" é decidida só pelo balanço de branco
`Analise.lua:39`: foto com exposição, curva etc. mexidas, mas WB "As Shot", é medida com a edição.

### P10. Duas câmeras do mesmo modelo
As cenas separam por número de série (`Scenes.swift:136-139`); o Propagar separa só por modelo (`Propagator.swift:152` e `177`). Com dois corpos iguais, "mesma cena" e "vizinhas" misturam os dois.

### P11. O menu "Propagar…" e o botão da janela usam conjuntos diferentes
`Propagar.lua:12` usa as fotos selecionadas; a janela usa as pastas inteiras (`Painel.lua:536` e `601`). Pelo menu, âncora fora da seleção não conta.

### P12. Fotos rejeitadas entram em tudo
Não há filtro de rejeitadas (bandeira) em lugar nenhum do plugin. Elas são editadas, contam nas cenas e podem ser sugeridas como âncora.

## 2. Descobertas das medições (para decidir os ajustes)

Método: simulação em Python das regras (não é o motor real), escondendo cada uma das 154 âncoras coloridas do projeto de teste e prevendo pelas outras. "Perto" = até 0,3 de exposição, 15 mired e 5 de tint. Os scripts não foram guardados.

| Medida | Resultado |
|---|---|
| Regra atual, perto da edição dele | 42–44% (erro de exposição 0,305; balanço 11 mired) |
| Com âncora na própria cena / sem | 69% / 29% |
| Escolha perfeita entre as âncoras existentes | 83% (só até 10 min: 67%) |
| Limite humano (âncoras parecidas, até 3 min) | 0,19 de exposição, 5 mired, 1 tint |

- **Exposição:** compensar menos baixa o erro de 0,305 para 0,273. Sugestão a testar: `exposureBase` 0,10 e `exposureSameScene` 0,20 (hoje 0,12 e 0,55), mantendo a regra dos brancos.
- **Sem rosto** na foto ou na âncora, copiar a exposição (0,322) é melhor que a regra atual (0,372).
- **Fotos quase iguais:** 3,7% trocam de âncora e 2,9% pulam mais de 0,3 de exposição entre si.
- **Entre câmeras:** o tint relativo ao As Shot funciona (erro de ~11 para ~3); a temperatura não (22–26 mired). Em 14 casamentos, a 6D pede em geral +0,33 de exposição e tint −13 em relação à R; o motor não compensa a exposição. Na R8 a exposição varia de casamento para casamento.
- **Não melhorou:** grupos ou impressão visual do Select, igualar brilho da pele, usar ISO/velocidade/abertura.

### Cortes de cena
963 pares de âncoras (mesma câmera, até 20 min). Testado o corte atual nas 5 sensibilidades e 12 variações.
- Dentro de uma mesma cena formada, os pares têm a mesma luz só 63–78% das vezes.
- O corte atual quebra demais: na sensibilidade 3, só 19% dos pares de mesma luz ficam juntos (154 cenas); na 1, 74% (47 cenas).
- **Nenhum corte automático foi confiável sozinho.** O usuário precisa poder conferir e corrigir.
- As cenas do Select separam pose e rosto (cerca de 1.500), não luz.

## 3. Caminho proposto (ainda não aprovado)

1. **Cena = mesmo lugar e mesma luz** (definição ainda não confirmada por ele).
2. O motor propõe cenas maiores (perto da sensibilidade 1) e ele corrige por uma coleção "Início de cena" (primeira foto de cada cena, por câmera).
3. Pelo menos uma âncora por cena e por câmera; avisar antes de propagar "X cenas sem âncora".
4. Propagar nesta ordem: mesma cena e câmera → mesma cena, outra câmera (amarelo) → outra cena (vermelho, listada).
5. Balanço de branco copiado pela cena, não pelo relógio; exposição mais fraca; diferença entre câmeras tirada das âncoras da própria cena.

**Antes de mudar o plugin:** ele marca as cenas de luz do projeto de teste (gabarito), e cada regra é testada num protótipo do motor real, fora da pasta do projeto (`AURI_SUPPORT_DIR` e `AURI_CONFIG_DIR` temporários). Aprovar se: acha pelo menos 90% dos cortes dele sem mais que dobrar as cenas; nenhuma foto recebe edição de outra cena com confiança alta; erros de exposição e balanço menores que na v0.6.12, em cada câmera. Comparar com `testes/regressao`.

P5, P6, P7, P11 e P12 não dependem das cenas e podem ser consertados antes. Em P6, P7 e P12, perguntar a ele como quer o comportamento.

## 4. A conferir (suspeitas não testadas)

- Perfil criativo (`Look`) da âncora não é copiado (o motor só recebe valores simples). Só importa se o preset não for aplicado nas fotos antes.
- Máscaras não são copiadas (é de propósito).
- 57 das 163 âncoras estavam com WB "As Shot": o balanço automático daquela foto é copiado para a cena. Confirmar se é o que ele quer.
- Depois de "Limpar cache…", o As Shot das fotos já propagadas se perde e o balanço relativo pode mudar ao propagar de novo.
- "Renomear" os arquivos muda o caminho e perde as medidas guardadas.
- Momentos do Select (making of, cerimônia, festa) como divisa de cena: não testado.

## Onde estão os dados

- `testes/regressao/`: trabalho e resultados salvos (fora do Git).
- `testes/CONTEXTO-AURI-EDITS.md`: contexto antigo.
- Backup do catálogo (abrir só em leitura): `/Volumes/TARS 1TB/Catalog Backup/20-12-2026/`.
- Plano detalhado: `~/.claude/plans/constru-esse-plugin-para-glittery-swing-of-30573497-579c-4ae1-8347-1927d2c2445a.md`.

Os 23 testes do motor **não** foram rodados nesta análise e nada foi compilado.
