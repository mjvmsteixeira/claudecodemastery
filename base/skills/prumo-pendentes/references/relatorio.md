# Relatório de pendentes

Como o resultado da triagem é apresentado a quem lê. A origem dos veredictos, os predicados e os `meaning` estão em `verificacao.md`; os padrões de detecção em `deteccao.md`.

## Estrutura

1. **Conclusão numa linha:** quantos abertos e o pior. Com K pequeno, a linha diz também «dos K blocos reconhecidos em N sessões» (ver «Recall fraco»).
2. **Abertos:** verificados e ainda a existir, mais os `indeterminado`.
3. **Resolvidos:** com a prova ao lado.
4. **Só humanos:** sem predicado possível, ou `fechado` sem confiança alta.
5. **Uma acção seguinte** concreta, executável em menos de dois minutos.

**Sem comparação entre corridas.** Nesta fase a triagem não é gravada: nada persiste veredictos entre corridas, por isso o relatório não diz «fecharam desde a última» nem «já não está aberto desde a corrida de X». Quem escrever isso inventa o que não mediu. A comparação chega na fase 3, que persiste a triagem.

## Limites por balde

- **Abertos:** máximo 5 no corpo, por consequência (o que custa mais se ficar esquecido primeiro). O excesso diz-se por contagem («mais 4 abertos»). É o único balde que cresce sem fim, e aí a contagem informa. Os excedentes não ficam guardados em lado nenhum nesta fase (o ledger tem os blocos, não a triagem): a contagem é a única referência, e o relatório não promete que estão no ledger.
- **Resolvidos:** máximo 5 no corpo, cada um com prova. **O excesso nunca se conta como resolvido**: um «mais 4 resolvidos» sem prova viola a regra fundadora. Diz-se «há mais N fechados, sem prova apresentada aqui». A diferença face a Abertos não é haver ou não limite; é o que acontece ao que fica de fora.
- **Só humanos:** nomeados um a um, nunca contados em bloco. Contá-los anula o propósito do balde.

Blocos descartados por ficarem fora das cinco classes dizem-se por contagem («3 blocos fora das cinco classes»), numa linha.

## Abertos

Um item por linha: o assunto, a origem (data da sessão) e o que o mantém aberto.

- `aberto`: o predicado mediu o estado e o desfecho ainda não aconteceu.
- `indeterminado`: entra aqui, marcado **não verificável agora**, com a razão (prazo esgotado, comando em falta, permissão negada, serviço que devolveu 404). Nunca em Resolvidos, nem com ressalva.

Exemplo:

> - Ficheiro com o token de inicialização do cofre ainda em disco. `test -e` encontrou-o.
> - Serviço de embeddings: **não verificável agora** (o `curl` esgotou o prazo). Conta como aberto.

## Resolvidos

Um item só aqui entra com predicado, veredicto `fechado` **e** `confiança` alta. A prova vai na mesma linha: o comando, o `meaning` e o que saiu. O lançador devolve só o veredicto (descarta stdout e stderr do comando), por isso «o que saiu» é o veredicto e, quando se deriva dele e do `meaning`, o código de saída. Não se cita output do comando que o lançador não devolveu. Com o `meaning` à vista, o leitor audita a prova; foi um `meaning` trocado que já custou um item.

> - Erro de validação do plugin X: `./scripts/validate.sh --plugin X` saiu 0, `open-on-failure` → fechado.
> - Serviço local a responder: `curl -sf -m 3 http://127.0.0.1:<porta>/api/tags` saiu 0, `open-on-failure` → fechado.

Um resolvido sem prova ao lado não se escreve. O veredicto vale para o momento desta corrida.

## Só humanos

Cada item é nomeado e acompanha-o a pergunta que o fecharia, escrita de forma a poder responder-se numa frase.

> - Qual embedder fica como padrão? (decisão, sem rasto verificável)
> - O token que apareceu no histórico foi rodado no fornecedor? (estado fora da máquina)

Vão para aqui:

- Um item sem predicado. **Nunca** aparece em Resolvidos.
- Um `fechado` com `confiança` média ou baixa. Dar um `fechado` assim por resolvido é o erro que a fase existe para evitar; o relatório diz o que o predicado mediu e pergunta ao humano se isso fecha o pendente.

## Recall fraco: o que o detector não encontra pode existir

O detector foi calibrado contra um estilo de fecho de turno estável (listas de «o que fica em aberto» no fim das respostas). Noutro projecto o recall cai. Um zero confiante seria uma verificação a validar a condição errada: «nada pendente» quando o detector só não reconheceu a linguagem.

### Os três números e a sua fonte

- **K, blocos:** o número de linhas do stdout de `pendentes-scan.sh`. Na prática sai do `K=` que o bloco da `## Acção` do `SKILL.md` imprime, contado no ficheiro temporário do `tee` na mesma passagem que registou os blocos. **Nunca** o número que o `append` imprime: esse conta os itens *novos*, e numa segunda corrida é 0 num projecto saudável.
- **M, mensagens:** o número de linhas de `pendentes-scan.sh --mensagens`.
- **N, sessões:** as sessões distintas dessas linhas (primeira coluna).

### Dois casos que não se confundem

| Caso | Como se reconhece | O relatório diz |
|---|---|---|
| a pasta de transcrições não existe | stdout vazio, exit 0, nota «nenhuma pasta de transcrições» em stderr | **Não houve varredura.** A nota de stderr chega ao relatório. Não é um resultado sobre pendentes, é ausência de dados: não se escrevem N, M, K nem «sem pendentes». |
| há sessões e poucos ou nenhuns blocos | N e M positivos | segue a regra abaixo |

Stdout vazio com exit 0 lê-se como «sem pendentes» e não é: ler sempre o stderr.

### A regra

Com N sessões e K blocos:

- **N de 20 ou mais e K inferior a N/10:** recall fraco. O relatório não afirma que não há pendentes. Afirma que o detector não reconheceu o estilo do projecto, com N, M e K ao lado, e propõe uma acção que sobreviva às actualizações do plugin (ver o exemplo abaixo).
- **N = 0** (só existe a sessão viva, ou todas as sessões têm menos de duas mensagens): não houve o que varrer. O relatório diz isso, e não escreve «sem blocos nestas 0 sessões» nem «sem pendentes»: zero sessões não é um resultado sobre pendentes.
- **N entre 1 e 19 e K = 0:** «Sem blocos nestas N sessões», observação sobre o scan.
- **Caso contrário:** relatório normal.

O limiar (20 e N/10) é uma ordem de grandeza, não calibrada com dados de vários projectos. Perante a dúvida, usa-se a formulação do recall fraco.

### A conclusão leva a ressalva com K pequeno

Quando K é pequeno (recall fraco, ou N de 1 a 19 com K = 0; com N = 0 não há sessões a que a ressalva se refira), a **linha de conclusão** diz «dos K blocos reconhecidos em N sessões», não só uma nota depois. Os blocos são o que o detector reconheceu, não o inventário do que ficou em aberto, e a conclusão não o pode omitir.

> O detector não reconheceu o estilo de escrita deste projecto: N sessões, M mensagens, K blocos. Isto não significa que não haja pendentes. Os padrões actuais foram calibrados noutro estilo. Próximo passo: ler o fecho da sessão mais recente e acrescentar ao ledger, à mão, o que ficou em aberto (o ledger vive fora do plugin e sobrevive às actualizações). Os padrões de detecção fazem parte do plugin: um fecho de turno real deste projecto, levado ao mantenedor, é o que permite alargá-los.

> 2 abertos, dos 3 blocos reconhecidos em 42 sessões. O pior: um ficheiro com credenciais ainda em disco.
