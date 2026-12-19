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

Antes de aceitar esse `fechado`, confirmar o alvo pela positiva com um segundo predicado cujo resultado esperado já se conhece: `git ls-files --error-unmatch <caminho ou pathspec>` (0 = existe e está versionado), ou `test -d <directório pai>` e `ls <directório pai>` (0 = o pai existe e lê-se). Inverter o `meaning` do mesmo predicado **não** serve de confirmação: o exit 1 é o mesmo e o veredicto vira por construção. A correcção estrutural fica para a fase 3.

**Quatro limites a conhecer:**

- **`git grep` sem pathspec apanha a documentação do próprio pendente.** Um termo que só existe num plano ou backlog dá `fechado` sobre `HEAD` inteiro e `aberto` com `-- src`. Delimitar sempre por pathspec (`-- <caminho>` do código), ou escolher um termo que só exista com o trabalho feito.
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

## Exemplos de `só-humano`

- Decisões: «qual embedder usar», «adoptar ou não o formato X».
- Estado fora da máquina: «token exposto no histórico», «renovar o certificado do fornecedor».
- Validação por pessoa: «validação humana dos references».
- Qualquer item em que o desfecho só se demonstra por uma ausência que o comando não consegue distinguir de um erro.
