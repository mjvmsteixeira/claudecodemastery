# Backlog — marketplace prumo

Trabalho identificado e **não feito**, com o contexto necessário para lhe pegar sem reconstruir a investigação. O que já foi feito vive no `CHANGELOG.md`; isto é o complemento.

**Regra deste ficheiro:** um item entra com o *porquê* e o *estado de verificação*, não só com o título. Um backlog de títulos obriga a redescobrir tudo, e é assim que os itens morrem.

Aberto a 2026-08-02.

---

## B7 · Passagem do friday-state para o mod

**Estado:** writer feito (`guard/hooks/friday.ts`) e desligado (`friday.enabled: false`). Falta verificar as linhas ao vivo contra as do `friday-state.sh` para o mesmo `session_id` e decidir com a FRIDAY. **Porquê:** enquanto as 12 entradas do `friday-state.sh` estiverem nos settings, as duas fontes escrevem no mesmo ficheiro. Diferença conhecida: `p` é `null` nas linhas `PreToolUse` do mod. Passos no `guard/README.md`.

## B8 · E2E da aprovação depois do push

**Estado:** não feito. **Porquê:** o diálogo só abre com o approval-gate 0.11.0 instalado (contrato `approval-id` + `approvals/<id>`); a cache local ainda pode ter versão anterior. Verificar depois do push e do `/plugin install`: um comando N2 bloqueado abre o painel, "Só esta" escreve o ficheiro e o comando passa uma vez.

## B9 · `vault-read.sh` continua a imprimir valores

**Estado:** em aberto. **Porquê:** o caminho seguro é o `run_with_secret`; o `vault-read.sh` põe o valor no contexto do modelo. Avaliar se o `secret-read` deve passar a bloquear o `vault-read.sh` quando o prumo-guard está ativo.

## B10 · Modo da máquina em `dev`

**Estado:** decisão do utilizador. **Porquê:** em `dev`, `pii-redact`, `vault-ttl`, `workspace` e `agent-readonly` só avisam; só em `prod` bloqueiam. O mod é independente do modo, mas estes hooks não.

## B11 · Hooks do prumo-guard que decidem e falham abertos

**Estado:** medido com `bash secops/lib/mod-audit.sh guard` (17 hooks sem `.catch`, 5 com). Dois dos 17 decidem: `prompt.submit` da redação (uma falha deixa o prompt seguir sem redação) e `agent.offer` (uma falha deixa o agente visível). Os restantes 15 só observam. O `classic.Stop` decide (o travão anula o re-prompt do ralph em pausa) e o `tool.call` do Bash da aprovação decide (apaga e recusa um ficheiro de aprovação forjado); ambos já têm `.catch`. **Porquê não está feito:** adicionar `.catch` muda o comportamento em falha (reter o prompt) e é decisão de produto.

## B12 · Aprovações por ficheiro: o que fica de fora do registo humano

**Estado:** em aberto, por desenho. Com o prumo-guard ativo, um `approvals/<id>` só serve com o registo que o diálogo gravou no átomo `approvals` da sessão (mesmo id e nível, por expirar e, em `once`, por usar); um ficheiro sem registo é apagado e o comando recusado, no hook do Bash e no `run_with_secret`. Reproduzido antes da correção: `cd ~ && ln -s .prumo y` seguido de `curl -s -o y/approvals/<id> file:///…/payload` fabricava uma aprovação que o gate e o `run_with_secret` aceitavam. **O que continua aberto:**
- Sem o prumo-guard instalado, o `approval-gate` sozinho confia no ficheiro (até 10 minutos de `expires`): o registo humano vive no mod, não no gate.
- O `self-guard` do base continua best effort no Bash: escritas por caminho relativo depois de um `cd` que não nomeia `~/.prumo` (`cd ~ && cd .prumo && …`), um link criado por outra via (glob, interpretador com caminho relativo, `os.symlink`, `p=.pru; ln -s ~/${p}mo lnk`) ou um script escrito antes não são apanhados. O `ln` com a literal `.prumo` num argumento passou a bloquear; um symlink sem essa literal continua a passar (só o prompt de permissão do Bash o trava, e a escrita via symlink por `Write` é bloqueada).
- **TOCTOU entre o mod e o gate (não "chamada concorrente" apenas).** A verificação do mod (hook `tool.call`) e a leitura do ficheiro pelo approval-gate são dois passos em processos diferentes, a dezenas de ms um do outro. Um processo de fundo que alterne criar/apagar `approvals/<id>` (lançado por um script com caminho calculado que o self-guard não apanha) pode fazer o mod ver "ausente" e o gate ver "presente", aceitando um ficheiro `level=N1..N3`, `scope=ttl`, `expires<=10 min` sem registo humano. Mitigado: o mod varre depois do `next` um ficheiro sem registo que tenha surgido, e a verificação de cada comando apaga um ficheiro sem registo, por isso um forjado **não persiste além de um comando**. **Fica aberto:** a janela de um único comando. Um fecho real (p. ex. autoridade do gate delegada no átomo do mod, que o agente não consegue forjar) precisa de garantias de ordenação `tool.call`/`PreToolUse`/`tool.check` que a API early-access não documenta de forma estável nem o kit de testes consegue exercitar — por isso a barreira efetiva para esse comando continua a ser o prompt de permissão do Bash (coerente com o modelo de confiança do `secops/CLAUDE.md`).
- Ids com um NUL ou um surrogate isolado divergem entre o gate e o mod (medido: gate `c6ff0ea5` vs mod `f1d7d20a` com NUL; o surrogate faz o jq do gate sair 0 sem classificar). Pré-existente e presumivelmente inexplorável — o argv do Bash não leva um NUL —, mas não confirmado no motor.
- NUL no comando: os ids do mod e do gate divergem; impraticável, porque um comando com NUL não chega a correr.
- `run_with_secret` é experimental e desligado por omissão (`secretExec.enabled`). O único controlo real é a aprovação humana por chamada (uso único, não forjável com o prumo-guard ativo). A lista de recusa do `argv` é defesa em profundidade e best effort; escapes conhecidos, encontrados em revisão e não fechados: psql `-o '|cmd'`/`--output='|cmd'`, opções longas abreviadas (`--fil`), `\g (opções) | cmd`; mysql `pager`/`tee`/`\P`/`\T`; gh `api -iq 'env…'`/`-pq` com jq que lê o ambiente, e subcomandos que correm git no `cwd` (`pr checkout`, `repo sync`, `pr create`) e leem o `.git/config`. Aprovar = confiar no comando com o segredo; manter desligado em loops sem supervisão.
- O registo é da sessão: uma aprovação dada noutra sessão do Claude Code para o mesmo comando não serve nesta, e o ficheiro é apagado.

## B13 · `secret-read`: falso positivo com `*` em texto livre

**Estado:** em aberto. Medido a 2026-10-15 com o base 1.0.0 instalado: um `python3 -I - <<'EOF'` cujo texto continha negrito Markdown (`**…**`) foi bloqueado com `o conteúdo de .** entraria no contexto`. O scan do comando inteiro trata qualquer palavra com `*` como glob e testa-a contra os nomes de segredos; `.**` casa com `.env`. Contorno: escrever o script num ficheiro (`Write`) e correr `python3 -I ficheiro.py`. Correção provável: não testar como glob as palavras de um heredoc (`<<'EOF'` … `EOF`) nem as que não começam por um caminho plausível, e fixar com um caso de corpus (heredoc com `**negrito**` → allow; `cat .env*` → block).

---

## B14 · `secret-read`: falso positivo com `.key` em filtros jq

**Estado:** em aberto. Medido a 2026-10-15 com o base 1.0.0 instalado, três vezes na mesma sessão (a terceira foi um `git commit -m` cuja mensagem só mencionava o `.key`): `jq -r '.plugins | to_entries[] | select(.key | …)' ~/.claude/plugins/installed_plugins.json` foi bloqueado com `o conteúdo de .key entraria no contexto`. O acesso a campo `.key` do jq (o par de `to_entries`) é lido como o ficheiro `.key`. Contorno: passar o filtro num ficheiro (`jq -f filtro.jq`). Correção provável: não tratar como caminho as palavras dentro do filtro entre aspas de `jq`/`yq`, e fixar com casos de corpus (`jq '.[] | .key' x.json` → allow; `cat .key` → block).

---

## B15 · Ofertas de regras: quebras de linha e caracteres de controlo

**Estado:** em aberto. A band de arranque e o painel mostram o comando numa linha, mas trocam `\n` por espaço: `git status\nrm -rf x` aparece como `git status rm -rf x`. Também não neutralizam ESC/ANSI, `\b`, `\v` nem U+2028. Uma oferta forjada coerente, que passa a verificação do sha256, pode assim parecer mais inócua do que é. Correção provável: mostrar `⏎` no lugar das quebras e escapar os caracteres de controlo no `describe`, e aplicar o mesmo à band e ao painel de aprovação.

---

## B16 · Escritas concorrentes de regras na mesma sessão

**Estado:** em aberto. Duas revogações, ou uma criação e uma revogação, em paralelo podem perder uma atualização. Neste caso, uma regra revogada continua no ficheiro e volta como oferta inativa no arranque seguinte. A regra ativa da sessão fica correta. Este problema já existia antes do ramo. Correção provável: serializar `addRule` e `revokeRule` numa cadeia de promises do módulo.

---

## B1 · Identidade do embedder do MemPalace — **FECHADO** (2026-08-03)

**Resolvido com `mempalace palace set-embedder --model minilm`.** Identidade gravada em `palace/mempalace_embedder.json` (`minilm`, dim 384), coerente com o `embedding_model` do `config.json`. Verificado pelo comportamento: a operação que antes emitia o `EmbedderIdentityUnknownWarning` para as duas colecções — `repair --dry-run` — deixou de emitir qualquer aviso.

**A premissa abaixo estava errada e é o que vale a pena reter.** O item dizia *"fixar é fácil de fazer e difícil de desfazer"* e tratava fixar e migrar como caminhos exclusivos. Não são: o `--help` do `set-embedder` é explícito em que **regista identidade, não converte vectores** (*"Records identity on the palace only; does not change the configured model"*). Registar é etiquetagem — não fecha a porta a migrar para `embeddinggemma`, porque o custo da migração é o re-embed, igual com ou sem etiqueta. A decisão cara continua disponível; o que se fechou por custo zero foi o risco de um upgrade trocar o modelo em silêncio.

Lição: **ler o `--help` antes de classificar uma acção como irreversível.** Um item ficou meses em "decisão pendente" por uma premissa que um comando de dez segundos desmentia.

### Contexto original (mantido para referência)

**Estado:** decisão do utilizador, não tarefa. Bloqueado por escolha, não por esforço.

O `repair rebuild-index` de 2026-08-01 apagou a identidade registada do embedder. O palácio **assume** `minilm` sem o registar, e emite `EmbedderIdentityUnknownWarning`. Consequência: um upgrade futuro pode trocar o modelo em silêncio — espaços vectoriais incompatíveis, pesquisa a degradar sem erro visível.

Dois caminhos, ambos legítimos:

| | Fixar `minilm` | Migrar para `embeddinggemma` |
|---|---|---|
| Esforço | um comando | re-embed do palácio inteiro |
| Custo | zero | 50 min a 3 h (depende de recalcular ou reinserir — **por medir**) |
| Ganho | fecha o risco de troca silenciosa | margem de discriminação em PT: 0.148 → 0.299 |
| Custo de errar | cristaliza a escolha pior para corpus misto PT/EN | indisponibilidade durante a migração |

**Antes de decidir vale a pena:** re-medir a margem com pares reais do corpus actual (~30 min). Os 0.148/0.299 vêm de medições anteriores ao rebuild. Transforma um argumento num número próprio.

**Não avançar sem decisão explícita.** Fixar é fácil de fazer e difícil de desfazer.

---

## B2 · A fila do daemon falha ~79 jobs por dia — causa, não recuperação

**Reescrito a 2026-08-03. A versão anterior descrevia um incidente que não existe.**

Dizia *"após o daemon ficar encravado, ~694 jobs ficaram em `failed`"* — como se fosse um lote congelado de um evento único, e a tarefa fosse recuperá-lo. Medido contra a queue real (`~/.mempalace/daemon/<id>/queue.sqlite3`), são **710 falhados contra 55 bem-sucedidos**, distribuídos por **9 dias consecutivos**, de 26/07 a 03/08. Não é um lote: é uma sangria, e continua a correr.

**Falhas por dia:** 46 · 104 · 89 · 86 · 179 · 50 · 59 · 61 · 30. Nenhum dia a zero.

### As três causas, medidas

| Falhas | % | Causa | Leitura |
|---|---|---|---|
| **542** | 76% | `palace is held by PID <n> (mempalace-mcp)` | **uma sessão Claude aberta bloqueia a escrita do daemon** |
| 85 | 12% | `Failed to apply logs to the hnsw segment writer` · compaction | a divergência do índice, do lado da escrita |
| 83 | 12% | `MaxAttemptsExceeded` | consequência das duas acima, não causa própria |

Por tipo: **620 `diary_write`** e 90 `mine`. Os `diary_write` são conteúdo único por sessão que ninguém re-submete; um `mine` perdido recupera-se na corrida seguinte.

### O que isto significa

**Três quartos das falhas são o desenho a colidir com o padrão de uso.** O daemon precisa do palace sem holders; o servidor MCP de cada sessão Claude aberta é um holder. Com sessões abertas quase todo o dia, a fila falha quase todo o dia. É a mesma guarda que bloqueou a consolidação dos wings e o `repair` a 02/08 — e a guarda está certa; o que falta é o daemon saber esperar em vez de falhar.

**Recuperar os payloads trata o sintoma.** Mesmo que se re-enfileirassem os 710, amanhã há mais ~79. A tarefa útil é a causa, não a recuperação.

### O que fazer, por ordem

1. **Apurar se o `held by PID` devia ser falha ou espera.** Um job que falha porque o recurso está ocupado devia voltar à fila, não morrer — provavelmente é comportamento a reportar upstream, não a corrigir aqui. Confirmar contra o changelog da versão instalada (3.6.0) antes de assumir que é bug.
2. **Reduzir a janela de bloqueio** — sessões Claude fechadas quando não estão em uso, ou o daemon a correr em janela onde não há sessões.
3. **A divergência do HNSW** (12%) resolve-se com o `repair` já documentado; ver [[hnsw-diverge-com-mining-normal]] na memória — recorre com mining activo e o threshold de 4 é apertado de mais.
4. **Só então** decidir se vale re-enfileirar os `diary_write` históricos. Continua sem verbo de CLI (`mempalace daemon` tem apenas `jobs|start|status|stop|wait`) e o `UNIQUE INDEX ... WHERE state IN ('queued', …)` pode colidir com o dedupe. Escrever na queue interna continua a ser o item de maior risco deste backlog.

### Verificado e ainda válido

- `payload_json` **íntegro e legível** — nada se perdeu, os dados estão lá
- não existe verbo de recuperação na CLI
- **alternativa mais barata**, se se decidir não mexer na fila: exportar os payloads e arquivá-los fora. Perde-se a pesquisa sobre eles; ganha-se não escrever na base de dados interna.

---

## B3 · Inventário `CTRL-W-*` — as 4 fases feitas do lado do repositório; falta a resposta externa

**Estado a 2026-08-02: fases 1–4 concluídas na parte executável aqui.** A fase 4 era *identificar* o que falta face ao `WIRE.MTZ.SEC.006` — está escrito, com formato e critério de aceitação, na secção **"O que pedir ao `WIRE.MTZ.SEC.006`"** do `secops/ctrl-w-inventario.md`. O que resta é obter a resposta, e essa não se produz aqui.

**Acção pendente do utilizador:** levar os três pedidos a quem detém o documento. O nº 2 é o mais barato — sim/não seguido de lista — e é o que decide se as lacunas de governança são problema de documentação ou de conformidade.

**Depende do B6.** O `WIRE.MTZ.SEC.006` e o prefixo `CTRL-W-` são identidade de uma organização concreta. Se o B6 parametrizar a organização, este item deixa de ser *"obter o documento da Wire"* e passa a ser *"cada instalação declara o seu registo de controlos"* — a lacuna `IR` continua a existir nesta instalação, mas deixa de ser um defeito do plugin e passa a ser configuração por preencher. **Fazer o B6 primeiro**, ou transcreve-se uma matriz para um sítio que vai mudar de forma.

Feito:
- **Fase 1** — `secops/ctrl-w-inventario.md`, com as famílias `T` (16) e `R` (18) transcritas das origens e verificadas char a char
- **Fase 2** — `/prumo-tenant-audit` e `/prumo-release-gate` apontam para o inventário; ambos param se não o conseguirem ler, em vez de inferir controlos pelo número
- **Fase 3** — coluna de **candidatos** preenchida no `mapping-nis2.md`. A coluna de **cobertura** fica vazia de propósito: é afirmação de conformidade e exige evidência verificada, não mapeamento

**O que falta, e só o utilizador pode dar:**

1. **A matriz `CTRL-W-IR-*`.** Sabe-se que existe — o `CTRL-W-IR-007` é citado no `prumo-ir-multitenant` — mas nenhuma definição está no repo. Bloqueia a medida (b) do NIS2, tratamento de incidentes.
2. **Resposta a uma pergunta que muda o diagnóstico:** os 34 controlos conhecidos cobrem o técnico e o release, mas **nenhum** endereça governança, formação, RH ou avaliação de eficácia. Ou existem famílias `CTRL-W-*` de governança que nunca chegaram aqui, **ou** são lacunas reais de conformidade. Não se distingue de dentro do repositório, e a resposta decide se é problema de documentação ou de controlo.
3. **ISO 27001** — o mapping continua por preencher, mas por razão **diferente**: os títulos dos 93 controlos do Anexo A são texto protegido e não podem ser reproduzidos aqui. Quem tiver a norma licenciada preenche sem depender de mais nada.

### Contexto original (mantido para referência)

**Estado inicial:** parcialmente resolúvel com o que já existe no repo.

Os identificadores `CTRL-W-T-001..016` e `CTRL-W-R-001..018` são citados como intervalos em comandos, agents e skills do `prumo-secops`, mas **nenhum artefacto acessível define o que cada controlo verifica** — a definição vive no `WIRE.MTZ.SEC.006`, externo.

Consequências actuais:
- `/prumo-tenant-audit` e `/prumo-release-gate` instruem *"aplica CTRL-W-…"* a um agente sem acesso às definições
- os dois mappings do `prumo-compliance-provider` ficaram com a coluna de cobertura **deliberadamente vazia** (ver `secops/CHANGELOG.md` v0.6.1) — preenchê-la sem os controlos seria inventar conformidade

**A pista que poupa a maior parte do trabalho:** as matrizes já existem dentro do repo. Verificado a 2026-08-02: **18 linhas** `CTRL-W-T-*` no `SKILL.md` do `prumo-tenant-isolation` e **20 linhas** `CTRL-W-R-*` no do `prumo-release-safety`. São os *comandos* que não lhes chegam.

Fases:

1. Extrair as duas matrizes para uma reference partilhada
2. Apontar os dois comandos para ela — deixam de correr no vazio
3. Preencher a coluna de cobertura dos dois mappings do compliance
4. Identificar o que falta face ao documento externo ← **feito**: pedido escrito no inventário, com formato exigido e o que não aceitar como resposta. Fechar depende da resposta externa.

---

## B4 · Vigilância contínua do daemon (fora do âmbito do `memory-doctor`)

**Estado:** desenho decidido, implementação não feita.

O check 4b.1b (v0.9.1) detecta o daemon **vivo mas surdo** — mas o `memory-doctor` corre **a pedido**. Entre corridas, uma paragem passa despercebida, exactamente como passou durante 6h42m a 2026-08-01.

Verificado que os jobs de manutenção existentes **não tapam o buraco**:
- `mempalace-health` corre às 09:00 diárias → não apanharia uma paragem das 14:36
- `mempalace-fts5-canary` corre de 15 em 15 min → mas vigia o FTS5, não o daemon

O que falta é um plist que compare `pgrep` com `daemon status` e faça `launchctl kickstart -k` quando divergirem. Fica fora do plugin por decisão — é configuração da máquina, não conteúdo de marketplace.

---

## B5 · Derivar listas em vez de as escrever — **FECHADO** (`base` v0.10.0)

**Estado a 2026-08-02: resolvido, com as duas abordagens em vez de uma.** `prumo_plugins()` na `prumo-common.sh` deriva do `marketplace.json` (formatos `name`/`dir`/`pair`, fallback ruidoso), e os quatro consumidores passaram a usá-la — `/prumo-upgrade`, `/prumo-onboard`, `package.sh` e o próprio `validate.sh`, que enumerava à mão. O check `1b` do `validate.sh` garante que o fallback não diverge e que nenhum loop volta a enumerar à mão; ambos os ramos testados por injecção.

### Contexto original

O `prumo-design` ficou de fora de enumerações escritas à mão em **três** ocasiões: `/prumo-onboard` (corrigido em `base` v0.7.3), os contadores `X/3` (idem), e os loops do `/prumo-upgrade` (corrigido em v0.9.2).

Nenhuma dessas omissões falhou ruidosamente — o `/prumo-upgrade` reportava *"tudo actualizado"* com toda a confiança sobre 75% do marketplace.

A correcção real é **derivar a lista do `.claude-plugin/marketplace.json`** em vez de a escrever em cada sítio, tal como se fez com os verbos do Graphify (`base` v0.8.0). Alternativa mais barata: um check no `validate.sh` que compare qualquer enumeração de plugins com o `marketplace.json`.

---

## Itens fechados hoje, para referência

Não repetir a investigação — está toda no `CHANGELOG.md`:

- Daemon encravado e crash loop de 45 SIGSEGV → causa apurada (índice HNSW divergente → null deref nas bindings Rust do ChromaDB), resolvido pelo rebuild
- `--scope` do `memory-doctor` (`base` v0.9.0)
- Check 4b.1b, daemon vivo mas surdo (`base` v0.9.1)
- `prumo-design` no `/prumo-upgrade` (`base` v0.9.2)

---

## B6 · Genericizar o `prumo-secops` — **FECHADO** (`base` 0.12.0 · `secops` 0.9.1)

**Estado a 2026-08-03: 661 → 12 ocorrências, e as 12 não migram.** A identidade da organização é configuração (`~/.prumo/org.json`, acesso por `prumo_org`), com fallback no `_lib.sh` para instalações com `prumo-base` anterior à 0.11.0, e ratchet no `validate.sh` que impede regressão.

O que resta são três categorias com razão escrita: marcadores `wire-style` que o `/prumo-style` migra (removê-los deixaria blocos órfãos no `CLAUDE.md` do utilizador — porta de sentido único), paths de directorias de docs que existem, e `// Wire format` no `cdp.mjs`, que é protocolo de rede e homónimo puro.

**A verificação da fase 5 não foi possível e foi substituída.** Exigia `/prumo-vault-doctor` verde antes e depois; o Vault de produção está fora da VPN e o broker local não tem policies `wire-*`. Em vez disso, provou-se que as **7 policies geradas pelo split são byte-idênticas** às que o ficheiro literal produzia — parametrização demonstravelmente preservadora de nomes, sem precisar de Vault nenhum.

### Contexto original

O plugin foi escrito contra uma organização concreta e ficou com o nome dela na estrutura, não só nos exemplos. Isso impede aplicá-lo a outro cliente sem um find-and-replace, que é exactamente a operação que não se deve fazer a olho num plugin com hooks fail-closed.

### Âmbito medido

**876 ocorrências de `wire` em 70 ficheiros.** Não são todas a mesma coisa, e a distinção decide o desenho:

| Ocorrências | O que é | Tratamento |
|---|---|---|
| 217 | AppRoles e policies `wire-*` | **parametrizar, nunca renomear** — ver a nota abaixo |
| 222 | prefixo `CTRL-W-` nos identificadores de controlo | parametrizar o prefixo |
| 119 | nomes de produto (`wirePAPER`, `wireDESK`, …) | inventário por configuração |
| 32 | referências documentais `WIRE.XXX.YYY.NNN` | ponteiro configurável para o registo da organização |
| 18 | hosts `*.wire.internal` | já há precedente: `PRUMO_WAZUH_HOST` |

Distribuição: `secops` 715 · `base` 127 · `devkit` 26 · `design` 6 · `scripts` 2.

### A distinção que não se pode perder

**Os `wire-*` no Vault são objectos reais de produção.** Renomeá-los no plugin sem os renomear no Vault parte o deployment em silêncio: o hook pede um AppRole que não existe, e em `prod` isso é fail-closed. O objectivo não é apagar o nome — é **deixar de o ter escrito**.

O desenho que satisfaz as duas coisas é parametrização, não substituição: um `PRUMO_ORG_PREFIX` (valor `wire` nesta instalação) e um inventário de produtos em configuração. O plugin fica genérico, a instalação actual continua a apontar para os mesmos objectos, e ninguém tem de tocar no Vault.

Há precedente no próprio plugin: `PRUMO_RAILS_DEPLOY_BASE`, `PRUMO_WAZUH_HOST` e `FORTIGATE_HOST` já são infra parametrizada. Isto é estender o padrão à identidade da organização.

### Conflito a resolver antes de começar

O `CLAUDE.md` deste repositório diz hoje, na secção "Dois CLAUDE.md de runtime":

> os tokens `wire*` aí são domínio real, **nunca** renomear para prumo

Essa regra existe para impedir um rename cego — e continua certa nesse sentido. Mas como está escrita, proíbe também a parametrização. **Tem de ser reescrita como parte deste item**, para distinguir "não renomear objectos reais" de "não deixar o nome hardcoded". Enquanto não for, qualquer sessão futura vai ler a regra e travar o trabalho.

### Fases propostas

1. **Decidir o mecanismo** — variáveis de ambiente, um ficheiro `org.json` no plugin, ou ambos. Decide tudo o resto.
2. **Reescrever a regra no `CLAUDE.md`** antes de mexer em código, ou o trabalho é revertido por quem o ler.
3. **Parametrizar por camada**, do menos arriscado ao mais: docs → nomes de produto → prefixo `CTRL-W-` → hosts → **AppRoles e policies por último**, porque é onde um erro é fail-closed em produção.
4. **Check no `validate.sh`** que impeça regressão — nenhum `wire` literal em conteúdo de plugin fora do ficheiro de configuração. Mesmo padrão do check `1b` do B5.
5. **Verificar contra a instalação real** — os hooks têm de continuar a resolver os mesmos AppRoles depois da parametrização. Um `/prumo-vault-doctor` verde antes e depois.

**Risco:** médio-alto e concentrado na fase 3. O `secops` tem 8 hooks, e os de Vault falham fechados: uma variável mal resolvida não degrada, bloqueia. Fazer com o modo em `dev` e só depois validar em `prod`.

**Não fazer com sed sobre o repositório inteiro.** 876 ocorrências em 70 ficheiros, com quatro naturezas diferentes misturadas — um replace global acerta nos exemplos e parte os objectos reais.

---

## B17 · Varredura de pendentes: gravar o progresso por sessão, não por corrida

**Estado:** em aberto. Medido a 2026-12-20 no corpus real deste projecto (10 transcrições, 320 MB): a varredura completa demora 11,91 s de trabalho de fundo, e o `--state-out` do `pendentes-scan.sh` só é escrito no fim, tudo ou nada. **Porquê:** um corte a meio não deixa nada gravado. O corte vem do orçamento do hook (`PRUMO_PENDENTES_HOOK_ORCAMENTO`) ou do teardown do `claude -p`, que termina qualquer hook assíncrono ainda a correr (documentado: o hook é finalizado com o resultado `cancelled`). Cada invocação headless que acabe antes dos 11,91 s recomeça a varredura completa e nunca grava estado: cerca de 12 s de CPU por invocação, indefinidamente, até uma sessão interactiva chegar ao fim. Cada corrida cortada deixa também um `mktemp -d` órfão, porque o `trap … EXIT` não corre num sinal não apanhado.

**O que resolve:** gravar o estado da varredura **por sessão**, com checkpoint à medida que cada `.jsonl` é processado, e não por corrida. O corte de orçamento e o teardown deixam de desperdiçar o trabalho já feito, e «desistir» deixa de significar «recomeçar do zero»: a corrida seguinte retoma na primeira transcrição sem estado. Tem de ir com um trap que limpe o directório temporário também em SIGTERM.

**Porque não está feito:** mexe no `pendentes-scan.sh`, código das fases 1 a 4, e abri-lo numa vaga de correcção sem revisão de task própria é pior do que a dívida. **Contorno até lá:** `PRUMO_PENDENTES_HOOK=0` em uso headless (documentado no `base/README.md`, secção «Uso headless»).

**Vai junto, e pela mesma razão:** o `append` do `pendentes-ledger.sh` escreve em lugar (`>> "$LEDGER"`, cinco `printf` por item) e é isso que torna um corte permanente. Um item truncado deixa a linha `### p-…` sozinha no ficheiro; como é dela que o `append` seguinte deriva os ids que já existem, o item passa a «já registado» e o bloco nunca mais é anexado — `stdout "0"`, `rc 0`, stderr vazio. Medido a 2026-12-20. A fase 5 fechou o caso de **orçamento já esgotado** (o comando que escreve não arranca), mas com um segundo ou mais por gastar o `append` ainda arranca e pode ser cortado. **O que resolve:** escrever para um temporário e fazer `mv` para o lugar, em vez de anexar em lugar — o corte passa a deitar fora a corrida inteira em vez de metade de um item, e deixa de depender de quanto orçamento sobrou.
