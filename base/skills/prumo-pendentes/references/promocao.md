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

`nenhum` (`TIPO=nenhum`): dizer que este projecto não tem onde registar pendentes, e parar. Não é um erro, e não se propõe um sítio.

A raiz pode não ser o `$CWD`: o destino desce até aos repositórios imediatamente abaixo. Quem aprova tem de ver **em que repositório** vai escrever. Em `declarado`, a 4.ª coluna é a linha do `CLAUDE.md` que o justificou.

### 2. Confirmar se o destino está versionado

Num ficheiro versionado, um erro desfaz-se com `git checkout`. Num ficheiro fora do git, a escrita é irreversível. Não se recusa escrever num ficheiro não versionado (a decisão é de quem aprova); diz-se na pergunta, para não ser uma surpresa.

A confirmação faz-se **pelo lançador** (`git ls-files --error-unmatch` e `git diff --quiet` são dois dos quatro subcomandos da allowlist) e **a partir da raiz do destino**: o lançador corre o `git` no directório onde é chamado e o `--project-root` só vale para scripts `*.sh`. Medido: de outro repositório, um caminho relativo igual dá o veredicto desse repositório. Por isso o `cd` à raiz e o caminho absoluto fazem parte do passo. **Não tirar o `cd` do bloco por parecer supérfluo:** sem ele a confirmação mede o repositório de quem chama e responde «versionado» sobre um ficheiro de outro repositório (medido: um `BACKLOG.md` não versionado em B deu `fechado` lançado do cwd de A, e `indeterminado` com `--project-root B`). O `--project-root` não é remédio.

Em `decisoes` o destino é um directório e o que se escreve é uma entrada nova mais uma linha no índice: confirma-se o índice (`<directório>/README.md`). Sem índice, não há convenção a seguir: parar, como em `nenhum`.

```bash
# --- versionado
ALVO_G="$ALVO"; [ "$TIPO" = decisoes ] && ALVO_G="$ALVO/README.md"
GIT_ESTADO="$(cd "$RAIZ" 2>/dev/null && {
  V="$(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-predicate.sh" --meaning open-on-failure -- git ls-files --error-unmatch "$ALVO_G")"
  case "$V" in
    fechado)
      M="$(bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-predicate.sh" --meaning open-on-failure -- git diff --quiet HEAD -- "$ALVO_G")"
      case "$M" in fechado) echo versionado ;; aberto) echo modificado ;; *) echo desconhecido ;; esac ;;
    aberto) echo nao-versionado ;;
    *) echo desconhecido ;;
  esac
})"
[ -n "$GIT_ESTADO" ] || GIT_ESTADO=desconhecido
```

| `GIT_ESTADO` | O que a pergunta diz |
|---|---|
| `versionado` | «versionado e sem alterações: um erro desfaz-se com `git checkout -- <ficheiro>`». |
| `modificado` | «versionado, **com alterações por commitar**: `git checkout` desfaria também as tuas». Dizer que as alterações já lá estão antes de escrever. |
| `nao-versionado` | «**não está versionado: a escrita não se desfaz**». |
| `desconhecido` | «não consegui confirmar se está versionado (fora de um repositório git, ou o git não respondeu): trata-o como irreversível». |

`desconhecido` nunca se lê como `versionado`. O lançador devolve `indeterminado` ou recusa por qualquer falha, e o que não se sabe diz-se.

### 3. Perguntas prévias

- **`decisoes`: «isto é mesmo uma decisão?»** Um pendente («falta fazer X») não é uma decisão, e o registo de decisões é o registo de facto do projecto: escrever lá um pedido por cumprir estraga-o para quem o consulta depois. Só segue se o assunto **foi decidido** e o que falta é registá-lo, e só com aprovação explícita. Se não, o destino certo é outro; sem outro, pára.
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

1. o assunto e quantos blocos (e sessões) reúne;
2. **a raiz** e o caminho do destino, e a linha do `CLAUDE.md` em `declarado`;
3. o `GIT_ESTADO`, na frase da tabela acima;
4. o **texto final**, tal como vai ficar escrito, e onde entra;
5. a pergunta: «escrevo?».

Os limites conhecidos do destino cobrem-se por esta leitura e não pelo código: um `declarado` aceita qualquer directório do projecto (incluindo `.ssh` ou `.github`) com «registo de decisões»; uma linha indentada com quatro espaços conta como declaração; bytes C1 e caracteres bidi passam na 4.ª coluna. Se a linha ou o caminho destoa de um registo (uma pasta que não é de registos, uma linha que parece código), dizê-lo na pergunta.

Só o sim escreve. «Não», silêncio ou uma alteração ao texto voltam ao ponto 6 (com o texto novo) ou saem do item; nunca se escreve a versão anterior.

### 7. Escrever e marcar

1. Escrever com as ferramentas de edição, só no que o texto aprovado diz. Num ficheiro existente, **anexar**: não reescrever nem reordenar o que lá está. Em `decisoes`, a entrada nova e a linha do índice; o que a regra do índice disser sobre «Alterações posteriores» fica como está.
2. Ler o ficheiro outra vez e confirmar que a entrada lá está e que nada mais mudou. Se a escrita falhou ou mudou mais do que devia, **não marcar** e dizê-lo.
3. Marcar `promovido` **em todos os blocos do assunto**, num só `merge`, com o destino:

```bash
for ID in <os ids do grupo>; do
  printf '%s\testado\tpromovido\n%s\tdestino\t%s\n' "$ID" "$ID" "<ficheiro relativo à raiz> · <entrada>"
done | bash "${CLAUDE_PLUGIN_ROOT}/lib/pendentes-ledger.sh" merge --cwd "$CWD"
```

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
