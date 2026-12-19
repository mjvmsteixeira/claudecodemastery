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

| Pergunta | Predicado | `meaning` |
|---|---|---|
| este ficheiro existe? | `test -e <caminho>` | `open-on-success` |
| isto aparece no código versionado? | `git grep -q <termo> HEAD` | `open-on-failure` |
| há alterações por commitar? | `git diff --quiet` | `open-on-failure` |
| este ref existe? | `git rev-parse --verify -q refs/tags/<nome>` | `open-on-failure` |
| este ficheiro está versionado? | `git ls-files --error-unmatch <caminho>` | `open-on-failure` |
| o serviço responde? | `curl -sf -m 3 <url>` | `open-on-failure` |
| a validação passa? | `./scripts/validate.sh` | `open-on-failure` |

Lê-se assim: `test -e` com `open-on-success` quer dizer «o pendente era a remoção do ficheiro; enquanto existir, está aberto». Para um pendente do tipo «falta criar o ficheiro», o `meaning` inverte-se para `open-on-failure`. Escolher o `meaning` é ler o pendente, não o comando.

Verbos permitidos no total: `test`, `[`, `ls`, `stat`, `cat`, `head`, `tail`, `wc`, `grep`, `rg`, `find`, `jq`, `git`, `curl`, `true`, `false` e scripts `*.sh` dentro do projecto. O `git` só aceita `grep`, `diff`, `ls-files` e `rev-parse`.

## O que o lançador recusa

Exit 2, com a razão em stderr. Quem escrever predicados bate nestas paredes:

- **Alternação em `grep`.** `|` é recusado em qualquer argumento, logo `grep -E 'a|b'` não passa. Usa `grep -q -e a -e b <ficheiro>`.
- **Metacaracteres de shell** (`;` `&` `|` `>` `<` crase, `$(`, `${`, nova linha) e mais de 12 elementos no comando. O comando executa-se sem shell.
- **Subcomandos git fora dos quatro:** `log`, `show`, `tag`, `branch`, `status` e `remote`. Não respondem por código de saída (`git status --porcelain` e `git tag` saem sempre 0) e o config do repositório varrido pode mandá-los executar programas.
- **Flags fora da lista do verbo**, em especial no `git` e no `curl`.

Tradução de pendentes que sugerem um subcomando recusado:

| O texto sugere | Predicado |
|---|---|
| «a tag X saiu?» | `git rev-parse --verify -q refs/tags/X` |
| «há coisas por commitar?» | `git diff --quiet` |
| «o commit que mexeu em Y existe?» | `git grep -q <termo de Y> HEAD` |

## Armadilha: `git log -S`

`git log --oneline -S<termo>` devolve exit 0 tanto quando o termo existe como quando não existe: não distingue achou de não-achou pelo código de saída. Com `open-on-failure` daria sempre `fechado`, e um pendente cujo termo nunca esteve no histórico seria dado por resolvido. Além disso demorou 126 s a frio. O lançador recusa-o; a alternativa que distingue (`git grep -q <termo> <ref>`: 0 achou, 1 não achou) demorou 45 ms.

## Particularidades de cada predicado

- **`curl`:** com `-f`, um servidor em baixo sai 7 e uma resposta 404 sai 22, e ambos são `indeterminado`. O predicado só consegue confirmar que o serviço responde (`fechado`); nunca confirma que está em baixo. Serve para «falta pôr o serviço a responder»; para o inverso, é `só-humano`.
- **`git diff --quiet`:** alterações dentro de submódulos não contam para o veredicto.
- **Partial clone:** um objecto ainda não descarregado dá `indeterminado`; o lançador não vai à rede.
- **Cache fria:** um predicado que toque em muitos objectos do git pode esgotar o prazo (por omissão, 10 s) na primeira corrida do dia e dar veredicto na segunda. O mesmo item sai `indeterminado` e depois resolve-se sem nada ter mudado: é cache, não defeito.
- **`*.sh`:** o lançador garante onde o script vive (dentro do projecto, não symlink, regular, executável) e o prazo, não o que ele faz. Ver a secção `Fronteira` do `SKILL.md`.

## Exemplos de `só-humano`

- Decisões: «qual embedder usar», «adoptar ou não o formato X».
- Estado fora da máquina: «token exposto no histórico», «renovar o certificado do fornecedor».
- Validação por pessoa: «validação humana dos references».
- Qualquer item em que o desfecho só se demonstra por uma ausência que o comando não consegue distinguir de um erro.
