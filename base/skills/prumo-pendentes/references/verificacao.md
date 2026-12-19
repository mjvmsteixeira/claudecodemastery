# Verificação de pendentes

Como um item agrupado ganha um predicado, e o que o lançador `lib/pendentes-predicate.sh` aceita. Os padrões de detecção vivem só em `deteccao.md`.

## Regra que evita o pior erro

Na dúvida entre `fechado` e `só-humano`, escolhe-se `só-humano`. Um item que volta a aparecer custa uma leitura. Um item dado por resolvido sem o estar desaparece para sempre.

Consequências práticas:

- Um predicado mede o **desfecho**, não um sintoma. «O ficheiro existe» prova que o ficheiro existe, não que a decisão foi tomada.
- Sem desfecho mensurável por comando, o item é `só-humano`. É um resultado legítimo, não uma falha da triagem.
- `indeterminado` conta como aberto, com a razão. Nunca como resolvido.

## Três famílias

| Família | Quando | Exemplo |
|---|---|---|
| por comando | o desfecho deixa rasto no sistema de ficheiros ou num serviço | `test -e <caminho>` |
| por registo | o desfecho deixa rasto no código versionado | `git grep -q <termo> HEAD` |
| só-humano | decisão, validação, estado fora da máquina | «token exposto no histórico», «validação humana dos references» |

## Predicados que o lançador aceita

O `meaning` diz qual código de saída significa «ainda aberto». Só 0 e 1 são respostas; qualquer outro código é `indeterminado`.

Cada linha assume o caso que o leitor mais vai encontrar. Nos predicados git é «falta fazer aparecer isto». No `test -e` é o contrário: «isto não devia estar aí» (um segredo em claro, um ficheiro de estado antigo, um token em disco), porque é o pendente mais comum sobre ficheiros. **Se o pendente for o inverso do caso da linha (num `git grep`, «remover X»; num `test -e`, «criar Y»), o `meaning` troca**: `open-on-failure` passa a `open-on-success` e vice-versa. Copiar a linha sem ler o pendente dá `fechado` com o termo ainda lá. Escolher o `meaning` é ler o pendente, não o comando.

| Pergunta | Predicado | `meaning` (caso comum da linha) | Se o pendente for o inverso |
|---|---|---|---|
| este ficheiro ainda existe (devia ter sido removido)? | `test -e <caminho absoluto>` | `open-on-success` | `open-on-failure` |
| isto aparece no código versionado? | `git grep -q <termo> HEAD -- <caminho>` | `open-on-failure` | `open-on-success` |
| há alterações por commitar? | `git diff --quiet HEAD` | `open-on-failure` | não se aplica |
| este ref existe? | `git rev-parse --verify -q refs/tags/<nome>` | `open-on-failure` | `open-on-success` |
| este ficheiro está versionado? | `git ls-files --error-unmatch <caminho>` | `open-on-failure` | `open-on-success` |
| o serviço responde? | `curl -sf -m 3 <url>` | `open-on-failure` | `só-humano` (ver `curl`) |
| a validação passa? | `./scripts/validate.sh` | `open-on-failure` | não se aplica |

Exemplos: «apagar o token que ficou em disco» usa `test -e /caminho/absoluto/token` com `open-on-success` (enquanto existir, está aberto). «Falta gerar o ficheiro de configuração» usa o mesmo predicado com `open-on-failure` (enquanto não existir, está aberto). Um pendente sobre um segredo em disco que saia `fechado` com o ficheiro presente é o erro a evitar: confirmar o `meaning` antes de correr.

**Caminhos absolutos, sem `~` e sem variáveis.** O comando corre sem shell, por isso `~` e `$VAR` chegam literais e `test -e ~/x` olharia para um ficheiro chamado `~/x` e daria `fechado` com o ficheiro em disco. O lançador recusa qualquer argumento que comece por `~` ou contenha `$`: o que se vê é uma recusa (exit 2), não um veredicto errado. Resolver o caminho antes de escrever o predicado.

**Artefactos não versionados dependem do directório de onde o predicado corre.** Um ficheiro gitignored (um `graphify-out/`, uma cópia de segurança) existe no checkout principal e não existe num worktree, por isso o mesmo `test -e` dá veredictos opostos conforme o `cwd`. Um predicado que parece certo e responde sobre outro directório é o mesmo erro do til. Escrever o caminho absoluto para onde o artefacto realmente vive, nunca confiar no `cwd`, e nunca ler a ausência num worktree como prova de remoção.

**Um `fechado` obtido por exit 1 só prova resolução se o alvo do predicado estiver confirmado.** Num predicado `open-on-success`, o exit 1 diz duas coisas ao mesmo tempo: «o pendente está resolvido» e «apontei para o sítio errado». O lançador não as distingue. Provado:

```
git grep -q TERMO HEAD -- src-errado   open-on-success → fechado  (o termo continua em HEAD:src/a.c)
git grep -q TERMO HEAD -- src          open-on-success → aberto
test -e <caminho com uma letra trocada> open-on-success → fechado
```

O til e o artefacto não versionado (acima) são duas origens. As outras duas: um **caminho ou pathspec inventado** (nome de ficheiro ou directório que nunca existiu, ou com um erro de escrita) e um **directório pai ilegível** (`test -e` sobre um filho dá exit 1 sem poder ver o filho). Sem o alvo confirmado, um `fechado` por exit 1 é indistinguível de um engano de escrita.

Antes de aceitar esse `fechado`, confirmar o alvo pela positiva com um segundo predicado cujo resultado esperado já se conhece: `git ls-files --error-unmatch <caminho ou pathspec>` (0 = existe e está versionado), ou `test -d <directório pai>` e `ls <directório pai>` (0 = o pai existe e lê-se). Inverter o `meaning` do mesmo predicado **não** serve de confirmação: o exit 1 é o mesmo e o veredicto vira por construção. O que resolve a ambiguidade do exit 1 é o segundo predicado, de natureza diferente, que confirma o alvo pela positiva (`git ls-files --error-unmatch`, `test -d` do pai); o lançador, por si só, não a resolve e não tem de a resolver.

**Quatro limites a conhecer:**

- **`git grep` sem pathspec apanha a documentação do próprio pendente.** Um termo que só existe num plano ou backlog dá `fechado` sobre `HEAD` inteiro e `aberto` com `-- src`. Delimitar sempre por pathspec (`-- <caminho>` do código), ou escolher um termo que só exista com o trabalho feito. Esta regra vale para predicados que medem **código**. O confronto com os registos (secção abaixo) usa o pathspec ao contrário, de propósito, e não toma o veredicto por prova.
- **`git diff --quiet` sem `HEAD` não vê trabalho em staging:** com a alteração já em `git add`, dá `fechado`. Usar `git diff --quiet HEAD`.
- **Ficheiros não rastreados não são apanhados por nenhum predicado permitido** (`git ls-files --others` sai sempre 0). «Há ficheiros novos por adicionar?» é `só-humano`.
- **Git LFS:** o lançador neutraliza os filtros do repositório, por isso `git diff --quiet HEAD` compara o ponteiro LFS com o blob e pode dar `aberto` a mais. O erro cai do lado seguro (nunca dá um falso resolvido), mas um `aberto` sobre um repositório com LFS pode ser só isto.

**Padrões de `grep` são literais:** sem alternação (`|` é recusado), sem âncoras (`$` é recusado, logo `'x$'` não passa). Para alternar, `-e a -e b`.

Verbos permitidos no total: `test`, `[`, `ls`, `stat`, `cat`, `head`, `tail`, `wc`, `grep`, `rg`, `find`, `jq`, `git`, `curl`, `true`, `false` e scripts `*.sh` dentro do projecto. O `git` só aceita `grep`, `diff`, `ls-files` e `rev-parse`.

## O que o lançador recusa

Exit 2, com a razão em stderr. Quem escrever predicados bate nestas paredes:

- **Alternação e âncoras em `grep`.** `|` e `$` são recusados em qualquer argumento, logo `grep -E 'a|b'` e `grep 'x$'` não passam. Usa `grep -q -e a -e b <ficheiro>`.
- **`~` e `$`** em qualquer argumento (ver acima).
- **Metacaracteres de shell** (`;` `&` `|` `>` `<` crase, `$(`, `${`, nova linha) e mais de 12 elementos no comando. O comando executa-se sem shell.
- **Subcomandos git fora dos quatro:** `log`, `show`, `tag`, `branch`, `status` e `remote`. Não respondem por código de saída (`git status --porcelain` e `git tag` saem sempre 0) e o config do repositório varrido pode mandá-los executar programas.
- **Flags fora da lista do verbo**, em especial no `git` e no `curl`.

Tradução de pendentes que sugerem um subcomando recusado:

| O texto sugere | Predicado |
|---|---|
| «a tag X saiu?» | `git rev-parse --verify -q refs/tags/X` |
| «há coisas por commitar?» | `git diff --quiet HEAD` |
| «o commit que mexeu em Y existe?» | `git grep -q <termo de Y> HEAD -- <caminho>`, com `confiança` baixa: diz que o código existe, não que o commit existe |

## Armadilha: `git log -S`

`git log --oneline -S<termo>` devolve exit 0 tanto quando o termo existe como quando não existe: não distingue achou de não-achou pelo código de saída. Com `open-on-failure` daria sempre `fechado`, e um pendente cujo termo nunca esteve no histórico seria dado por resolvido. Além disso demorou 126 s a frio. O lançador recusa-o; a alternativa que distingue (`git grep -q <termo> <ref>`: 0 achou, 1 não achou) demorou 45 ms.

## Particularidades de cada predicado

- **`curl`:** com `-f`, um servidor em baixo sai 7 e uma resposta 404 sai 22, e ambos são `indeterminado`. O predicado só consegue confirmar que o serviço responde (`fechado`); nunca confirma que está em baixo. Serve para «falta pôr o serviço a responder»; para o inverso, é `só-humano`.
- **`git diff --quiet HEAD`:** alterações dentro de submódulos não contam para o veredicto.
- **Partial clone:** um objecto ainda não descarregado dá `indeterminado`; o lançador não vai à rede.
- **Cache fria:** um predicado que toque em muitos objectos do git pode esgotar o prazo (por omissão, 10 s) na primeira corrida do dia e dar veredicto na segunda. O mesmo item sai `indeterminado` e depois resolve-se sem nada ter mudado: é cache, não defeito.
- **`*.sh`:** o lançador garante onde o script vive (dentro do projecto, não symlink, regular, executável) e o prazo, não o que ele faz. Ver a secção `Fronteira` do `SKILL.md`.

## Confronto com os registos do projecto

Um pendente pode já estar resolvido e isso estar escrito num registo do projecto. O confronto procura-o. É **leitura assistida**, não um predicado: o mesmo comando sobre os mesmos ficheiros tem leituras opostas conforme o que o texto encontrado faz, e um código de saída não vê isso.

Medido neste repositório, com o lançador, sobre `base/CHANGELOG.md`:

```
git grep -q 'Argumentos com'              HEAD -- base/CHANGELOG.md   →  fechado   (linha 9: regista o til que passou a ser recusado)
git grep -q 'confronto com os registos'   HEAD -- base/CHANGELOG.md   →  fechado   (linha 15: diz que o confronto «não entrou»)
```

Os dois dão `fechado`, com `-q` e com `-n`. O primeiro texto fecha um pendente; o segundo é o texto que **descreve** o pendente. Um predicado por exit code leria a linha 15 como prova de que o confronto está resolvido. O exit code não discrimina, e o lançador descarta a saída dos comandos por desenho (`>/dev/null 2>&1`), pelo que também não devolve as linhas. Nenhuma flag, pathspec ou regex mais fina corrige isto: o que distingue os casos é a função do texto.

### Os quatro tempos

1. **Localizar, um registo de cada vez, num ciclo.** O lançador responde sim ou não sobre o pathspec inteiro e não diz qual ficheiro bateu, por isso a chamada é **por registo**: `git grep -q <termo> HEAD -- <um registo>`, com `open-on-failure`. Treze registos por cem itens abertos são cerca de 1300 chamadas; separadas, são inviáveis, e as chamadas por registo fazem-se **num ciclo dentro de uma só invocação do `bash`** (medido: 13 registos, 0,32 s):

   ```bash
   find . -path ./.git -prune -o \( -iname 'CHANGELOG*' -o -iname 'BACKLOG*' -o -path '*/docs/*.md' \) -type f -print \
     | sed 's|^\./||' | while IFS= read -r REG; do
       V=$(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-predicate.sh" --meaning open-on-failure \
             --project-root "$CWD" -- git grep -q "$TERMO" HEAD -- "$REG")
       [ "$V" = fechado ] && echo "$REG"
     done
   ```

   `fechado` quer dizer que esse registo tem candidatos, `aberto` que não menciona o termo; nenhum é veredicto sobre o pendente. Acrescenta-se o registo de decisões do projecto (`design-review/00-registo.md` ou o que o `CLAUDE.md` do projecto indicar). **Todo o pathspec sem `*` inicial é cego a subdirectórios**, sem aviso: `'CHANGELOG*'` só casa com o da raiz e `docs/` só com o `docs/` da raiz. Num pathspec colectivo, usa-se `'*CHANGELOG*'`, `'*BACKLOG*'`, `'*docs/*'`. Medido aqui, o mesmo termo sobre o mesmo repositório:

   ```
   git grep -q 'Argumentos com'            HEAD -- 'CHANGELOG*'  '*BACKLOG*' docs/   →  aberto
   git grep -q 'Argumentos com'            HEAD -- '*CHANGELOG*' '*BACKLOG*' docs/   →  fechado
   git grep -q 'confronto com os registos' HEAD -- 'CHANGELOG*'  '*BACKLOG*' docs/   →  aberto
   git grep -q 'confronto com os registos' HEAD -- '*CHANGELOG*' '*BACKLOG*' docs/   →  fechado
   git grep -q 'instalar'                  HEAD -- docs/                             →  aberto
   git grep -q 'instalar'                  HEAD -- '*docs/*'                         →  fechado  (guard/docs/instalacao-gerida.md)
   ```

   Um `aberto` só vale como «nada a olhar» se o pathspec for conhecido por apanhar o registo. Escolher um termo do **assunto** do pendente, não da forma como a transcrição o dizia.
2. **Ler a secção, não a linha.** Dos registos que responderam `fechado`, o modelo lê directamente, com a ferramenta de leitura e fora do lançador, a **secção inteira** de cada ocorrência (num CHANGELOG, do `## ` da versão ao seguinte), com número de linha: o cabeçalho traz a data e o `Unreleased`, que a linha sozinha não traz. Um registo pequeno lê-se inteiro; o `base/CHANGELOG.md` tem mais de 400 linhas e lê-se por secções. É um ficheiro versionado do próprio projecto, o mesmo género de leitura que a skill faz aos seus references.

**A auto-memory tem localização própria, fora do passo 1.** Vive em `~/.claude/projects/<cwd-codificado>/memory/` (o `cwd` com cada `/` e `.` trocado por `-`; num worktree, o directório do worktree e o do checkout principal podem ser diferentes, ver os dois). Não é versionada, por isso o `git grep HEAD` nunca a vê, e não precisa dele: o modelo lista os `.md` da pasta (`MEMORY.md` é o índice) e lê-os directamente, sem lançador. Medido neste projecto: `git grep -q 'Vault local é broker pessoal' HEAD -- '*CHANGELOG*' '*BACKLOG*' docs/` dá `aberto` (com o pathspec que apanha os CHANGELOG de subdirectório, o termo não está em nenhum registo versionado) e a pasta tem 11 ficheiros, entre eles `vault-local-e-broker-pessoal.md`. Lê-se com a mesma tabela e as mesmas três perguntas; a terceira pesa mais aqui, porque uma memória antiga sobre o mesmo tema é comum. A prova é `<caminho do ficheiro>:<linha> «<citação>»`; um ficheiro de memória que registe uma preferência ou um rumo não fecha um pendente de trabalho, só um que diga que o desfecho aconteceu.

**Mensagens de commit não são fonte.** O lançador não localiza commits: recusa `git log` (a fase 2 cortou-o com medição: devolve exit 0 ache ou não ache, e por ele entravam vias de execução pelo `.git/config`), e não se contorna com `git log` fora do lançador. Os registos são ficheiros versionados (CHANGELOG, decisões, `docs/`); uma correcção que importa deixa rasto num deles.
3. **Decidir.** Classificar cada trecho pela tabela abaixo.
4. **Provar.** A prova é `ficheiro:linha` e a citação do texto. Nunca o veredicto do comando.

### Como se lê um acerto

| O texto encontrado | Leitura | O pendente |
|---|---|---|
| nomeia o problema: o que falta, o que se decidiu adiar, o que o desenho prevê, o que «não entrou» | falso positivo | continua aberto |
| regista a resolução: o que foi feito, corrigido, aceite, entregue | verdadeiro positivo | fechou |
| **contorna** sem corrigir: um sintoma mitigado com a causa por tratar («passa a ser opt-in», uma remediação) | falso positivo | continua aberto: o desfecho pedido (tratar a causa) não aconteceu |

O discriminante é a **função do texto e o seu tempo verbal**, nunca o ficheiro. Um `CHANGELOG.md` tem uma secção «Unreleased» que nomeia o que falta; um plano pode ter uma nota final «feito em abc123». Para um caso que a tabela não traz, três perguntas, por esta ordem:

1. **O texto afirma que aconteceu, ou diz que falta?** Pretérito perfeito, particípio **e presente do indicativo** sobre o desfecho afirmam («passou a recusar», «corrigido», «aceite», «entrou», «passa a ser», «são recusados», «fica desligado», «bloqueia»): o presente é o tempo dominante de um CHANGELOG, e a linha 9 deste repositório está nele. Futuro, infinitivo, «por fazer», «fica para», «ainda não», «não entrou», «falta», «resta», «continua», «mantém-se», «permanece», «TODO», lista de intenções, descrevem a lacuna. Um texto que **nega** o desfecho («a promoção não entrou») nomeia o problema, por muito que esteja num registo de entregas.
2. **Fala do desfecho que este pendente pede, ou só partilha o termo?** «Recusar `~`» não fecha «recusar `$`». Resolver uma parte (o til, mas não as variáveis) deixa o pendente aberto, com a parte resolvida citada.
3. **O registo é estritamente posterior ao pendente?** Compara a data do registo com a linha `- origem:` do item. Uma entrada de antes de o pendente existir não o pode ter resolvido. **Mesmo dia, ou registo sem data no próprio texto** (um item de BACKLOG sem data), não decide: o item fica como estava. Na auto-memory, o corpo do ficheiro é que data: «a 14 de Agosto passou a X» é datável e conta; «X está feito», sem data no corpo, deixa o item como estava. Não se data de fora: o `mtime` muda com qualquer edição e daria uma data recente a um conteúdo antigo. Há várias releases por dia neste repositório, e um texto do mesmo dia pode ser anterior ao pendente.

Decisões e adiamentos: uma decisão aceite fecha um pendente do tipo «decidir X»; «decidimos adiar X» regista que X continua por fazer, não que fechou.

Mais três regras:

- **Dois registos que discordam** (um diz «por fazer», outro «FECHADO»): o item fica como estava. Medido aqui: `base/CHANGELOG.md:149` e `BACKLOG.md:213`, do mesmo dia, dizem coisas opostas.
- **Uma etiqueta de estado** («FECHADO», «Estado: em vigor») **não é tempo verbal** e não decide sozinha: lê-se o texto que a acompanha.
- **Um ADR prescritivo** («deve-se», «a regra é») fecha um pendente de *decidir*, não um de *fazer*.

Falhou qualquer das três perguntas, ou há dúvida: o pendente fica como estava. Segue a regra de topo deste ficheiro: um falso aberto custa uma leitura, um falso resolvido apaga o item.

### O que o confronto grava

Um pendente fechado pelo confronto é `resolvido` (**a única excepção** à regra de que um item cuja prova não é um comando medido nunca é resolvido: ver `SKILL.md`, «Só-humano nunca é resolvido», e `relatorio.md`, «Resolvidos») com `confiança` alta e a `prova` no formato `<ficheiro>:<linha> «<citação>»`, mais o nome do registo (CHANGELOG, ADR, auto-memory).

Leva `predicado`, e é **o da presença da citação**: `meaning=open-on-failure; cmd=git grep -q <troço da citação sem espaços> HEAD -- <registo>`. Não há comando que meça a semântica («o CHANGELOG diz que isto foi corrigido»), mas há um que mede o que um revert ou uma reescrita apaga: a citação continuar lá. Medido sobre `base/CHANGELOG.md`:

```
git grep -q '<citação que existe>'        HEAD -- base/CHANGELOG.md   →  fechado
git grep -q '<citação que já não existe>' HEAD -- base/CHANGELOG.md   →  aberto
```

Com `open-on-failure`, o item reabre quando a citação desaparece. Sem o predicado, o confronto criava a única classe de item que fica `resolvido` para sempre, e o pior erro do sistema é dar por resolvido o que não está. O custo é uma reabertura ruidosa quando alguém reformula a frase, que é o lado seguro. A auto-memory não é versionada: o `git grep HEAD` não a vê, por isso um item resolvido por uma memória fica sem `predicado` e não se remede. O `predicado` só admite um troço sem `; & | > < ` $` nem `~` inicial (o `merge` recusa o resto); a citação inteira fica na `prova`.

## Exemplos de `só-humano`

- Decisões: «qual embedder usar», «adoptar ou não o formato X».
- Estado fora da máquina: «token exposto no histórico», «renovar o certificado do fornecedor».
- Validação por pessoa: «validação humana dos references».
- Qualquer item em que o desfecho só se demonstra por uma ausência que o comando não consegue distinguir de um erro.
