# Relatório de pendentes

Como o resultado da triagem é apresentado a quem lê. A origem dos veredictos, os predicados e os `meaning` estão em `verificacao.md`; os padrões de detecção em `deteccao.md`.

## Estrutura

1. **Conclusão numa linha:** quantos abertos e o pior. Com K pequeno, a linha diz também «dos K blocos reconhecidos em N sessões» (ver «Recall fraco»). Em `modo=incremental` o denominador é `ITENS`: «dos ITENS blocos no ledger, em N sessões».
2. **O que mudou:** uma linha, logo a seguir à conclusão, com números do ledger (ver «Comparação entre corridas»). A conclusão não a substitui nem é substituída por ela.
3. **Abertos:** verificados e ainda a existir, mais os `indeterminado`.
4. **Caducados:** o prazo passou; uma pergunta só (ver «Caducados»).
5. **Resolvidos:** com a prova ao lado.
6. **Só humanos:** sem predicado possível e sem registo que o feche, ou `fechado` sem confiança alta.
7. **Uma acção seguinte** concreta, executável em menos de dois minutos.

Os `promovido` não entram em nenhum balde: já têm destino registado (`promocao.md`). Contam no `agora` da linha comparativa e em nenhum dos totais por estado do `pendentes-delta.sh`, que não os conhece; o relatório não os soma a «abertos» nem a «resolvidos».

## Comparação entre corridas

A triagem fica gravada no ledger (`SKILL.md`, passo 8), por isso há com que comparar. Os números saem de `pendentes-delta.sh`, que compara o `read` do ledger **antes** da varredura com o `read` **depois** de a triagem ser gravada. Nada se escreve de memória: um número que o `pendentes-delta.sh` não imprimiu não entra no relatório.

**Conta blocos, não assuntos.** O ledger tem um item por bloco; o corpo do relatório agrupa por assunto. A linha comparativa diz «blocos» e nunca é misturada com a contagem de assuntos da conclusão.

### Três situações

| Situação | Como se reconhece | A linha diz |
|---|---|---|
| primeira corrida | `antes=0` e `modo=completa` | «Primeira corrida neste projecto: N sessões varridas, K blocos registados.» N e K saem da varredura completa (ver «Os três números»). |
| corrida com anterior | `antes` maior que 0, `modo=incremental` | `mudou=1`: «Desde a corrida anterior: triados T, fecharam X, abriram Y (blocos novos abertos), reabriram Z, caducaram W.» `mudou=0`: «Nada mudou desde a corrida anterior: ITENS blocos no ledger, A abertos» e, se `por_triar` for maior que 0, «e P por triar». |
| ledger anterior sem estado de varredura | `antes` maior que 0, `modo=completa` | como a anterior, com a frase «as N sessões foram revarridas por inteiro: o ledger vinha de antes do estado incremental.» |

«Triados» é `triados` (itens `por-triar` que a triagem desta corrida classificou), «fecharam» é `resolveram`, «abriram» é `novos_abertos` (blocos novos que acabaram `aberto`; um novo que a triagem fechou, caducou ou descartou na mesma corrida conta em `resolveram`, `caducaram` ou `descartaram`, nunca em «abriram»; os que ficaram `por-triar` só se dizem por `novos`), «reabriram» é `reabriram` (um `resolvido` que o predicado voltou a dar `aberto`, ou um estado mudado à mão), «caducaram» é `caducaram`. Só se escrevem os que são maiores que 0; `descartaram`, `sairam` e `regrediram` (itens postos de volta por triar à mão) acrescentam-se do mesmo modo quando o são. Casos fora da tabela: `antes=0` com `modo=incremental` (ledger esvaziado à mão com o estado a ficar) não é primeira corrida; diz-se «o ledger estava vazio» e as sessões já vistas não são relidas (apagar o bloco `<!-- estado-varredura -->` força a releitura). Os totais por estado (`abertos`, `resolvidos`, `caducados`, `descartados`, `por_triar`) saem da mesma linha de `pendentes-delta.sh`.

**O que o ledger não sabe, e por isso o relatório não diz:**

- **Quando foi a corrida anterior.** O estado de varredura não tem data. Nunca «desde a corrida de 12 de Dezembro».
- **O que a pessoa mudou à mão entre as corridas.** O instantâneo «antes» é o ledger como o encontrou, por isso um item descartado à mão já vem descartado e não conta como mudança.
- **Desde quando um item está aberto.** O ledger tem a data da sessão de origem, não a data a que o item passou a aberto.

Um `mudou=0` diz o que o ledger mostra, que é nada ter mudado **nos blocos registados**. Não diz que não há pendentes novos nas conversas: para isso vale a varredura (`K=0` em `modo=incremental` quer dizer «nada de novo», nunca «não há pendentes»).

## Caducados

Um item cujo enunciado traz um prazo que já passou fica `caducado`, com `- prazo: <data>` registado (`SKILL.md`, passo 7). Não é aberto, não é resolvido e não leva predicado: um prazo vencido ou já falhou ou já foi tratado, e a pergunta «ainda está por fazer?» está errada nos dois casos.

Cada um traz o assunto, o prazo e **a mesma pergunta**: aconteceu ou foi tratado? Máximo 5 no corpo, o excesso por contagem («mais 4 caducados»). A resposta da pessoa decide o estado seguinte (`resolvido` com a prova, ou `descartado` com a razão); o relatório não decide por ela.

> - Certificado do serviço X, prazo 19 de Agosto: aconteceu ou foi tratado?

## Limites por balde

- **Abertos:** máximo 5 no corpo, por consequência (o que custa mais se ficar esquecido primeiro). O excesso diz-se por contagem («mais 4 abertos»). É o único balde que cresce sem fim, e aí a contagem informa. Os excedentes ficam no ledger como `aberto` (a triagem é gravada), por isso a contagem não perde nada; o relatório não os lista.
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

Um item só aqui entra com predicado, veredicto `fechado` **e** `confiança` alta; **ou** por confronto com os registos (`SKILL.md`, passo 6b), com a prova por citação. A prova vai na mesma linha: o comando, o `meaning` e o que saiu. O lançador devolve só o veredicto (descarta stdout e stderr do comando), por isso «o que saiu» é o veredicto e, quando se deriva dele e do `meaning`, o código de saída. Não se cita output do comando que o lançador não devolveu. Com o `meaning` à vista, o leitor audita a prova; foi um `meaning` trocado que já custou um item.

> - Erro de validação do plugin X: `./scripts/validate.sh --plugin X` saiu 0, `open-on-failure` → fechado.
> - Serviço local a responder: `curl -sf -m 3 http://127.0.0.1:<porta>/api/tags` saiu 0, `open-on-failure` → fechado.

> - Til nos argumentos do lançador: `base/CHANGELOG.md:9 «Argumentos com `~` ou `$` são recusados…»` (confronto com os registos; o predicado mede que a citação continua no registo).

Um resolvido por confronto traz `<ficheiro>:<linha> «<citação>»` e a palavra «confronto»; sem citação não entra. Um resolvido sem prova ao lado não se escreve. O veredicto vale para o momento desta corrida.

## Só humanos

Cada item é nomeado e acompanha-o a pergunta que o fecharia, escrita de forma a poder responder-se numa frase.

> - Qual embedder fica como padrão? (decisão, sem rasto verificável)
> - O token que apareceu no histórico foi rodado no fornecedor? (estado fora da máquina)

Vão para aqui:

- Um item sem predicado. **Nunca** aparece em Resolvidos, salvo o resolvido por confronto com a citação de um registo (ver «Resolvidos»).
- Um `fechado` com `confiança` média ou baixa. Dar um `fechado` assim por resolvido é o erro que a fase existe para evitar; o relatório diz o que o predicado mediu e pergunta ao humano se isso fecha o pendente.

## Recall fraco: o que o detector não encontra pode existir

O detector foi calibrado contra um estilo de fecho de turno estável (listas de «o que fica em aberto» no fim das respostas). Noutro projecto o recall cai. Um zero confiante seria uma verificação a validar a condição errada: «nada pendente» quando o detector só não reconheceu a linguagem.

### Os três números e a sua fonte

- **K, blocos:** o número de linhas do stdout de `pendentes-scan.sh`. Na prática sai do `K=` que o bloco da `## Acção` do `SKILL.md` imprime, contado no ficheiro temporário do `tee` na mesma passagem que registou os blocos. **Nunca** o número que o `append` imprime: esse conta os itens *novos*, e numa segunda corrida é 0 num projecto saudável. **O que K quer dizer depende do `modo`** (ver «K depende do modo»).
- **M, mensagens:** o número de linhas de `pendentes-scan.sh --mensagens`.
- **N, sessões:** as sessões distintas dessas linhas (primeira coluna).

### Dois casos que não se confundem

| Caso | Como se reconhece | O relatório diz |
|---|---|---|
| a pasta de transcrições não existe | stdout vazio, exit 0, nota «nenhuma pasta de transcrições» em stderr | **Não houve varredura.** A nota de stderr chega ao relatório. Não é um resultado sobre pendentes, é ausência de dados: não se escrevem N, M, K nem «sem pendentes». |
| há sessões e poucos ou nenhuns blocos | N e M positivos | segue a regra abaixo |

Stdout vazio com exit 0 lê-se como «sem pendentes» e não é: ler sempre o stderr.

**`IGNORADOS=n` na linha da `## Acção` vai para o relatório, sempre.** São itens que o `read` saltou
por malformados — uma linha de metadados cortada, uma edição à mão que partiu o formato — e que por
isso **não entram no `ITENS`, nem nos dois instantâneos do delta, nem em balde nenhum**. Um item
malformado é um pendente que existe no ficheiro e desapareceu do relatório: nomeia-os pelo id e pela
linha que o stderr dá, logo a seguir à conclusão. Sem isso, o `ITENS` e os números do delta estão
certos sobre o que leram e calados sobre o que não leram.

### K depende do modo

A `## Acção` imprime `modo` e `ITENS` ao lado de K, e é o `modo` que diz de onde vem o denominador. **Lê o `modo` antes de usar K.**

| `modo` | o que K é | regra do recall fraco | denominador do relatório |
|---|---|---|---|
| `completa` | o inventário reconhecido nas N sessões | **aplica-se a K** | K |
| `incremental` | o que o scan emitiu **nesta** corrida | **não se aplica a K; aplica-se a `ITENS`**, com o mesmo limiar | `ITENS` |

Em `modo=incremental`, `K=0` quer dizer «nada de novo». Numa corrida completa K foi 107 com 12 sessões; a seguinte deu `K=0` e o ledger continuava com 107 itens. Ler esse 0 como «Sem blocos nestas 12 sessões» seria dizer a quem tem 107 itens por tratar que não há pendentes: o zero confiante que esta secção existe para impedir.

K em `modo=incremental` também **não é «o que há de novo» exacto**: uma sessão cujo hash, tamanho ou impressão do filtro não bate é reprocessada inteira, e o K inclui blocos antigos. A leitura segura é sempre `ITENS`. Os blocos novos, quando interessam, saem de `novos` em `pendentes-delta.sh`, que conta ids que não estavam no ledger.

### A regra

O recall fraco é uma propriedade do par detector-projecto, e esse par não muda entre corridas. Por isso a regra vale sempre, e o que muda com o `modo` é o número que entra: **`B` é K em `modo=completa` e `ITENS` em `modo=incremental`.** Sem isto o aviso desaparecia na segunda corrida (25 sessões, K=2 na primeira: avisa; na segunda `K=0`, `ITENS=2`: com `ITENS` avisa, sem ele nunca mais) com o detector igual ao que era. N sai sempre de `--mensagens`, que não usa o estado, por isso é o total de sessões.

Com N sessões e B blocos (B = K ou ITENS, conforme o `modo`):

- **N de 20 ou mais e B inferior a N/10:** recall fraco. O relatório não afirma que não há pendentes. Afirma que o detector não reconheceu o estilo do projecto, com N, M e B ao lado, e propõe uma acção que sobreviva às actualizações do plugin (ver o exemplo abaixo).
- **N = 0** (só existe a sessão viva, ou todas as sessões têm menos de duas mensagens): não houve o que varrer. O relatório diz isso, e não escreve «sem blocos nestas 0 sessões» nem «sem pendentes»: zero sessões não é um resultado sobre pendentes.
- **N entre 1 e 19 e B = 0:** «Sem blocos nestas N sessões», observação sobre o scan. Em `modo=incremental` B = 0 significa um ledger vazio, e só então.
- **Caso contrário:** relatório normal.

O limiar (20 e N/10) é uma ordem de grandeza, não calibrada com dados de vários projectos. Perante a dúvida, usa-se a formulação do recall fraco.

### A conclusão leva a ressalva com poucos blocos

Quando B é pequeno (recall fraco, ou N de 1 a 19 com B = 0; com N = 0 não há sessões a que a ressalva se refira), a **linha de conclusão** diz «dos K blocos reconhecidos em N sessões», não só uma nota depois. Em `modo=incremental` o mesmo pequeno B (os `ITENS`) pede «dos ITENS blocos no ledger, em N sessões», nunca K. Os blocos são o que o detector reconheceu, não o inventário do que ficou em aberto, e a conclusão não o pode omitir.

> O detector não reconheceu o estilo de escrita deste projecto: N sessões, M mensagens, K blocos. Isto não significa que não haja pendentes. Os padrões actuais foram calibrados noutro estilo. Próximo passo: ler o fecho da sessão mais recente e acrescentar ao ledger, à mão, o que ficou em aberto (o ledger vive fora do plugin e sobrevive às actualizações). Os padrões de detecção fazem parte do plugin: um fecho de turno real deste projecto, levado ao mantenedor, é o que permite alargá-los.

> 2 abertos, dos 3 blocos reconhecidos em 42 sessões. O pior: um ficheiro com credenciais ainda em disco.
