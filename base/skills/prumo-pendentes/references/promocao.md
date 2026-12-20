# Promoção de pendentes

Só corre com `/prumo-pendentes --promote`. É o único percurso da skill que escreve fora do ledger, num ficheiro do projecto de alguém. Um erro aqui não se vê na corrida seguinte: fica no registo, e quem o lê depois confia nele.

O pior modo de falha é **escrever no ficheiro errado**, ou escrever sem que quem aprovou tenha percebido o que ia acontecer. Tudo o que se segue serve uma das duas coisas.

## Regras que não se negoceiam

- **Um item de cada vez.** Nunca em lote, nunca «promove estes cinco». A unidade é o **assunto** (a cabeça do grupo e os seus membros, `pendentes-ledger.sh grupo`), não o bloco.
- **O texto final está à vista antes de escrever, e o sim é anterior à escrita.** Um silêncio não é um sim.
- **Um «não» deixa o item como está** e passa ao seguinte. Não marca nada, não grava razão, não o descarta.
- **Sem destino, pára e di-lo.** Não cria um `BACKLOG.md`, nem uma pasta de decisões, nem uma convenção nova no projecto de alguém.
- **Nunca o excerto.** O bloco da transcrição pode trazer um segredo que alguém colou no chat. O texto escreve-se de raiz.
- **O que se promove são os `aberto`.** Os `por-triar` ainda não foram triados; os `resolvido`, `descartado`, `caducado` e `promovido` já têm destino. Por isso uma segunda corrida não reoferece o que se promoveu.

## Ordem de oferta

Por consequência de ficar esquecido, não por antiguidade: risco nomeado sem dono, compromisso do assistente não cumprido, decisão do utilizador nunca respondida, trabalho adiado com data, achado lateral. Dentro de cada classe, o assunto com mais blocos primeiro. É uma ordem, não um filtro: o utilizador pode parar quando quiser.

## O percurso, por item

### 1. Descobrir o destino

```bash
IFS=$'\t' read -r TIPO ALVO RAIZ LINHA < <(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-destino.sh" --cwd "$CWD")
```

`nenhum` (`TIPO=nenhum`): parar, sem propor um sítio, e dizer a verdade que o **stderr** do script conta. O `nenhum` tem duas causas e o stderr distingue-as:

- **stderr vazio: ausência.** Dizer que este projecto não tem onde registar pendentes.
- **stderr com uma razão: recusa.** O projecto pode ter um registo à vista que o script não aceitou («destino que não serve», «mais de um repositório», «caminho absoluto»). Dizer a razão tal como veio e que **o script recusou o destino**, não que não há destino. Dizer «não tem onde registar» seria falso, e quem lê vai procurar o ficheiro que existe.

Para ver o stderr, correr o script sem `2>/dev/null`. Não é um erro em nenhum dos casos.

A raiz pode não ser o `$CWD`: o destino desce até aos repositórios imediatamente abaixo. Quem aprova tem de ver **em que repositório** vai escrever. Em `declarado`, a 4.ª coluna é a linha do `CLAUDE.md` que o justificou.

### 2. Confirmar se o destino está versionado

Num ficheiro versionado, um erro desfaz-se com `git checkout`. Num ficheiro fora do git, a escrita é irreversível. Não se recusa escrever num ficheiro não versionado (a decisão é de quem aprova); diz-se na pergunta, para não ser uma surpresa.

A confirmação faz-se **pelo lançador** (`git ls-files --error-unmatch` e `git diff --quiet` são dois dos quatro subcomandos da allowlist) e **a partir da raiz do destino**: o lançador corre o `git` no directório onde é chamado e o `--project-root` só vale para scripts `*.sh`. Por isso o `cd` à raiz e o caminho absoluto fazem parte do passo. Medido, com o caminho absoluto que o `pendentes-destino.sh` devolve sempre: sem o `cd`, a confirmação dá `indeterminado` (o `git` do cwd errado não vê o ficheiro), o passo lê `desconhecido` e pára sem saber; com o `cd`, dá o veredicto certo. A falha sem o `cd` é segura, e a razão de o manter é não parar o passo à toa. **Não tirar o `cd` do bloco por parecer supérfluo.** O `--project-root` não é remédio (com ele o mesmo caso dá `indeterminado`). Um caminho **relativo** lançado do cwd de outro repositório daria, esse sim, o veredicto desse repositório; o sistema real não o produz, mas é por isso que o bloco usa só caminhos absolutos.

**Uma sonda directa, e porquê.** Fora de um repositório o `git` sai com 128, e o lançador trata qualquer código acima de 1 como `indeterminado`: «não há repositório» e «o git não respondeu» chegam-lhe iguais (medido: `git rev-parse --is-inside-work-tree` fora de um repositório dá `indeterminado`, não `aberto`). Só a mensagem do git os separa, por isso, e só no ramo `indeterminado`, o bloco corre `git rev-parse --is-inside-work-tree` directamente, com `LC_ALL=C`, e procura «not a git repository». É read-only e não toca em nada que venha de uma transcrição. Qualquer outra falha (propriedade duvidosa, git em falta, tempo esgotado) fica `desconhecido`.

Um **directório de decisões** é um destino de tipo `decisoes` ou qualquer outro cujo caminho seja um directório (um `declarado` que aponta para `docs/decisions`): é a única noção deste documento, e o bloco, a pergunta do passo 3 e o escape usam-na. Num directório de decisões o que se escreve é uma entrada nova mais uma linha no índice: confirma-se o índice (`<directório>/README.md`). Sem índice, não há convenção a seguir: parar, como em `nenhum`.

```bash
# --- versionado
ALVO_G="$ALVO"; { [ "$TIPO" = decisoes ] || [ -d "$ALVO" ]; } && ALVO_G="$ALVO/README.md"
GIT_ESTADO="$(cd "$RAIZ" 2>/dev/null && {
  V="$(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-predicate.sh" --meaning open-on-failure -- git ls-files --error-unmatch "$ALVO_G")"
  case "$V" in
    (fechado)
      M="$(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-predicate.sh" --meaning open-on-failure -- git diff --quiet HEAD -- "$ALVO_G")"
      case "$M" in (fechado) echo versionado ;; (aberto) echo modificado ;; (*) echo desconhecido ;; esac ;;
    (aberto) echo nao-versionado ;;
    (*) # o lançador junta «não há repositório» e «o git não respondeu» em `indeterminado`; só a mensagem do git os separa
      if LC_ALL=C git rev-parse --is-inside-work-tree 2>&1 | grep -q 'not a git repository'; then echo sem-git
      else echo desconhecido; fi ;;
  esac
})"
[ -n "$GIT_ESTADO" ] || GIT_ESTADO=desconhecido
```

| `GIT_ESTADO` | O que a pergunta diz |
|---|---|
| `versionado` | «versionado e sem alterações: um erro desfaz-se com `git checkout -- <ficheiro>`». |
| `modificado` | «versionado, **com alterações por commitar**: `git checkout` desfaria também as tuas». Dizer que as alterações já lá estão antes de escrever. |
| `nao-versionado` | «**não está versionado: a escrita não se desfaz**». |
| `sem-git` | como `nao-versionado`: **pergunta, não pára**. Dizer «**o destino está fora de um repositório git: a escrita não se desfaz**». Foi confirmado (não há repositório), e o risco é o mesmo de um ficheiro não versionado. |
| `desconhecido` | **o passo pára, não pergunta «escrevo?»**. O git existe e não respondeu (sem commits, sem permissão, tempo esgotado, git em falta). Dizer ao utilizador: «não consegui confirmar se o destino está versionado (o git não respondeu); não escrevo sem isso». Só se retoma depois de o estado se confirmar. |

`desconhecido` nunca se lê como `versionado`, e `sem-git` nunca se lê como `desconhecido`: o primeiro foi confirmado, o segundo não. O lançador devolve `indeterminado` ou recusa por qualquer falha, e o que não se sabe diz-se.

### 3. Perguntas prévias

- **Directório de decisões: «isto é mesmo uma decisão?»** Vale para um directório de decisões (definido acima: o tipo `decisoes` ou qualquer destino que seja um directório; um `declarado` que aponta para `docs/decisions`, por exemplo, que é o caso deste repositório: o `--todos` deduplica caminhos e a linha `decisoes` não aparece). Um pendente («falta fazer X») não é uma decisão, e o registo de decisões é o registo de facto do projecto: escrever lá um pedido por cumprir estraga-o para quem o consulta depois. Só segue se o assunto **foi decidido** e o que falta é registá-lo, e só com aprovação explícita. Se não, o destino certo é outro: **correr o passo 1 com `--todos`** (`pendentes-destino.sh --cwd "$CWD" --todos`, uma fonte por linha, pela mesma precedência e com as mesmas colunas) e usar a fonte seguinte à do directório de decisões, qualquer que seja o tipo com que chegou, repetindo os passos 2 e 3 para ela (versionado, e a pergunta própria do seu tipo). O `--todos` lista, não escolhe: quem escolhe é este passo, e propõe a fonte seguinte ao utilizador com a raiz e o caminho à vista. Se a lista não tem outra linha, aí sim parar, e dizê-lo: «este assunto não é uma decisão e o único registo do projecto é o das decisões».
- **`declarado`: ler a linha.** O `grep` recusa alvos perigosos por forma (`.md` ou directório; nunca `.git/*`, `.env*`, o `CLAUDE.md` nem um hardlink seu), mas não lê prosa: «o backlog é X» e «sem backlog, ver X» passam as duas. Quem aprova vê a linha, e a skill lê-a primeiro e diz se a lê como uma declaração de destino.

### 4. Ler o ficheiro antes de escrever

Com a ferramenta de leitura, fora do lançador. Para saber o formato que ele já usa, a regra que ele próprio declara no topo (um ficheiro que exija porquê e estado de verificação, ou que proíba nomes de uma organização, manda mais do que esta referência), e se o assunto **já lá está**. Um assunto já registado não se duplica: dizê-lo e perguntar se se marca `promovido` apontando para a entrada existente.

### 5. Escrever o texto, de raiz

Três partes, por esta ordem: **título** (o que falta, numa linha), **porquê** (a consequência de ficar por fazer, em duas frases no máximo) e **estado de verificação** (o que foi medido e quando, ou «não verificável por comando»).

O que não entra:

- o excerto da transcrição, ou frases dele com pequenas alterações;
- caminhos de credenciais, valores, tokens, chaves, hosts ou nomes de contas: diz-se **o que falta fazer** («rodar a credencial de arranque do Vault»), nunca onde ela está;
- o id do bloco, o id da sessão ou o caminho da transcrição;
- o nome da pessoa que o disse.

**Não há redactor**, de propósito, e por três razões. O `base` não pode depender do `secops` nem do mod, onde os redactores vivem. Um terceiro redactor duplicaria os padrões em três sítios, e três listas divergem. E um redactor fraco é pior do que nenhum: dá confiança falsa a quem já não está a ler. A defesa é estrutural: o texto não parte do excerto, por isso não há excerto para redigir.

### 6. Mostrar e esperar

Numa só mensagem, por esta ordem, para o sim se dar sabendo:

1. o assunto, quantos blocos (e sessões) reúne e quantos se marcam (os `aberto`; os já resolvidos, descartados ou caducados ficam como estão);
2. **a raiz** e o caminho do destino, e a linha do `CLAUDE.md` em `declarado`;
3. o `GIT_ESTADO`, na frase da tabela acima;
4. o **texto final**, tal como vai ficar escrito, e onde entra;
5. a pergunta: «escrevo?».

Os limites conhecidos do destino cobrem-se por esta leitura e não pelo código: um `declarado` aceita qualquer directório do projecto (incluindo `.ssh` ou `.github`) com «registo de decisões»; uma linha indentada com quatro espaços conta como declaração; bytes C1 e caracteres bidi passam na 4.ª coluna. Se a linha ou o caminho destoa de um registo (uma pasta que não é de registos, uma linha que parece código), dizê-lo na pergunta.

O sim vale **para aquele texto, naquele destino**, e para esse assunto. Um «sim a todos», ou um sim dado a outro item, não promove o resto: cada assunto volta ao ponto 1. Só o sim escreve. «Não», silêncio ou uma alteração ao texto voltam ao ponto 6 (com o texto novo) ou saem do item; nunca se escreve a versão anterior.

### 7. Escrever e marcar

1. Escrever com as ferramentas de edição (`Edit`, `Write`), só no que o texto aprovado diz. **Nunca pelo `Bash`** (`>>`, `tee`, `sed -i`, `cat >`, um `python` que abra o ficheiro): o `Bash` está pré-aprovado no command, por isso uma escrita por aí não pede permissão nenhuma e contornava a segunda confirmação. Num ficheiro existente, **anexar**: não reescrever nem reordenar o que lá está. Em `decisoes`, a entrada nova e a linha do índice, por esta ordem; o que a regra do índice disser sobre «Alterações posteriores» fica como está. **Antes de criar a entrada, confirmar que `AAAA-MM-DD-<assunto>.md` não existe** (ler a pasta): se existir, não se sobrescreve nem se acrescenta lá; dizê-lo e pedir outro nome ao utilizador. Se a entrada foi escrita e a linha do índice falhou, **não marcar `promovido`**: dizer exactamente o que ficou (a entrada existe, o índice não a lista), e repetir só a linha do índice depois do sim, sem recriar a entrada.
2. Ler o ficheiro outra vez e confirmar que a entrada lá está e que nada mais mudou. Se a escrita falhou ou mudou mais do que devia, **não marcar** e dizê-lo.
3. Marcar `promovido` **nos blocos do assunto que estão `aberto`**, num só `merge`, com o destino. O estado de cada membro vem da coluna 3 de `grupo`:

```bash
# --- marcar
ID_ASSUNTO="<id de um bloco do assunto>"
DESTINO="<ficheiro relativo à raiz> · <entrada>"
GRUPO="$(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-ledger.sh" grupo --cwd "$CWD" --id "$ID_ASSUNTO")" \
  || { echo "o grupo falhou: nada foi marcado" >&2; exit 1; }
ABERTOS="$(printf '%s\n' "$GRUPO" | awk -F'\t' '$3 == "aberto" { print $1 }')"
[ -n "$ABERTOS" ] || { echo "o grupo não tem nenhum membro aberto: nada a marcar" >&2; exit 1; }
ESPERADOS="$(printf '%s\n' "$ABERTOS" | wc -l | tr -d ' ')"
MARCADOS="$(printf '%s\n' "$ABERTOS" | while IFS= read -r ID; do
    printf '%s\testado\tpromovido\n%s\tdestino\t%s\n' "$ID" "$ID" "$DESTINO"
  done | bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-ledger.sh" merge --cwd "$CWD")" \
  || { echo "o merge falhou: o texto está escrito e o item continua aberto" >&2; exit 1; }
[ "$MARCADOS" = "$ESPERADOS" ] \
  || { echo "o merge alterou $MARCADOS itens e eram esperados $ESPERADOS" >&2; exit 1; }
echo "marcados: $MARCADOS"
```

O número que o `merge` imprime é o dos itens que alterou: tem de ser igual ao dos membros `aberto` contados. Um `0`, ou uma divergência, não é sucesso (um `grupo` que falha deixava o `merge` sem entrada, a imprimir `0` com exit 0), e **não se reporta ter marcado sem confirmar este número**.

**Só os `aberto`.** Um membro `resolvido` (com `prova`), `descartado` (com `razão`) ou `caducado` (com `prazo`) já tem veredicto: pô-lo a `promovido` apagava-o e deixava o item com a `prova` e o `destino` ao mesmo tempo. Esses ficam como estão, e a pergunta do ponto 6 di-lo («2 dos 4 blocos não se marcam: já estão resolvidos»). Um membro `por-triar` também fica: ainda não foi triado.

O destino é o ficheiro **relativo à raiz** e a entrada (`BACKLOG.md · B14`, `docs/decisions/2026-12-19-x.md`), nunca o texto escrito. O `merge` recusa `promovido` sem destino, como recusa `resolvido` sem prova.

Se o `merge` falhar **depois** de a escrita ter acontecido: o texto está no ficheiro e o item continua `aberto`. Dizê-lo, com o destino, e não repetir a escrita: uma segunda corrida reofereceria o item e duplicaria a entrada.

Um `promovido` reabre-se com `estado aberto` (o destino passa a `destino-anterior` e um novo `promovido` volta a exigir destino novo). A entrada que escreveu não se apaga: essa decisão é de quem mantém o ficheiro.

## Formato por tipo de destino

| Tipo | O que se escreve |
|---|---|
| `backlog` | `## B<n> · <título>`, com `**Estado:**` e `**Porquê:**`, como manda a regra do próprio ficheiro. `<n>` é o seguinte ao maior que o ficheiro já tem. |
| `decisoes` | Só com o sim à pergunta «é mesmo uma decisão?»: entrada nova `AAAA-MM-DD-<assunto>.md` e a linha no índice, no formato que o índice já usa. |
| `design-review` | Uma linha na tabela do `00-registo.md`, com as colunas que a tabela já tem. |
| `declarado` | O formato que o ficheiro já usa, lido antes de escrever. Se o ficheiro não tem formato reconhecível, parar e perguntar. |

## O agrupamento

O assunto está gravado no ledger: a cabeça tem `- assunto: <frase>` e cada membro `- grupo: <id da cabeça>`. A origem não se grava, porque se lê das linhas `- origem:` dos membros e uma cópia podia divergir.

`pendentes-ledger.sh grupo --cwd "$CWD" --id <id>` devolve uma linha por bloco (`id`, `papel`, `estado`, `assunto`, `destino`, `origem`), a cabeça primeiro; o `--id` pode ser qualquer membro. Sem agrupamento gravado (um ledger anterior a esta fase, ou um bloco que a triagem não agrupou), cada bloco é o seu próprio assunto, e promovê-lo promove só esse. Dizê-lo, em vez de supor que o assunto são os 14 blocos que o relatório mostrou.

## Limites conhecidos, não corrigidos

- Se `CLAUDE_PLUGIN_ROOT` estiver mal definido, o `read` do destino não recebe nada e `TIPO` fica vazio: tratar como `nenhum` e dizê-lo, sem escrever.
- Um `declarado` que aponta para um directório sem índice dá um destino sem convenção a seguir: como em `decisoes` sem índice, pára.
