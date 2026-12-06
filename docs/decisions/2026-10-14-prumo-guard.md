# 2026-10-14 · prumo-guard e guardrails do loop autónomo

- **Estado:** em vigor, com as alterações listadas no fim.
- **Origem:** desenho do prumo-guard, decisões D1 a D15, fechadas a 2026-10-14. O texto abaixo é o da especificação, sem edição.
- **Onde se cita:** os planos e o código referem estas decisões pelo id (`D2`, `D6`, …). O id não muda.

## Decisões

**D1 · Duas exceções ao "respeita o modo".** O `pre-tool-self-guard.sh` (prumo-base) bloqueia em todos os modos, incluindo `lab`: protege os ficheiros que definem o modo, e um guard que dependesse do modo que protege seria contornável por ele. O `pre-tool-secret-read.sh` bloqueia em `prod` e `dev` e faz bypass registado em `lab`, como o approval-gate. Os outros hooks novos (`pre-tool-workspace.sh`, `pre-tool-agent-readonly.sh`) respeitam o modo via `prumo_fail_or_warn`. Ambas as exceções entram no `FAILCLOSED_EXEMPT` do `validate.sh`.

**D2 · O modo e as aprovações mudam só por ação humana.** Protegidos contra escrita por tools do agente: `~/.prumo/{mode,lab-mode,audit-active,org.json,guard.json,redact.json,secret-exec.json}`, o diretório `~/.prumo/approvals/`, e as chaves `PRUMO_*` em `~/.claude/settings.json` e `settings.local.json`. O humano muda o modo no seu terminal (`echo dev > ~/.prumo/mode`) ou com `/prumo-guard-mode` (comando do mod, aceite só com `origin.kind === 'composer'`). O `/prumo-mode` passa a mostrar estes dois caminhos em vez de escrever.

**D3 · Aprovação por chamada com um só classificador.** O approval-gate (bash) continua a ser a única fonte da classificação N1/N2/N3. Ganha um segundo canal de autorização: o ficheiro `~/.prumo/approvals/<id>`, onde `<id>` é o sha256 do comando normalizado (newlines e tabs → espaço), com o conteúdo `level=<N1|N2|N3>`, `expires=<epoch>`, `scope=<once|ttl>`. O gate imprime `approval-id: <id>` na mensagem de bloqueio. Com `scope=once`, o gate apaga o ficheiro ao usá-lo. O mod lê o `approval-id` do texto do bloqueio, abre o diálogo e escreve o ficheiro com `$.fs.write` (que não é uma tool call). Depois anexa uma linha de utilizador oculta (`$.session.append`) a dizer ao modelo que pode repetir. O `PRUMO_APPROVE` continua a ser lido por compatibilidade, mas sai do settings.json.

**D4 · Redação em dois pontos.** `session.append` reescreve o texto das linhas com `door` em `tool-result`, `tool-message`, `attachment`, `hook-context` e `delivery`. `prompt.submit` reescreve o prompt da pessoa (não os slash commands). As classes incluídas por omissão são NIF (com dígito de controlo mod 11), CC (com verificação), IBAN (mod 97), email, telefone PT (só com `+351` ou em grupos 3-3-3), JWT, Bearer, tokens Vault (`hvs.`, `hvb.`, `hvr.`), AWS (`AKIA…`), GitHub (`ghp_`, `gho_`, `ghs_`, `github_pat_`), Slack (`xox[abprs]-`), blocos `PRIVATE KEY` e `password|secret|token|api_key=valor`. A redação de IPs internos é opt-in (`internalIps: true`), porque redigir 192.168.x impede o modelo de usar hosts que descobre. Os padrões da organização vêm de `~/.prumo/redact.json`. O humano liga e desliga com `/prumo-guard-redact on|off`.

**D5 · Painel.** Uma banda acima do prompt e uma entrada de status. Mostram a iteração do ralph (`.claude/ralph-loop.local.md`), a fase (declarada pelo modelo através da tool `mcp__prumo-guard__loop_phase`), o contexto, o custo e as janelas de rate limit (`session.measure`), os subagentes ativos (`agent.spawn` e `turn.complete`), o último resultado de testes (resumo de rspec, pytest, jest/vitest, go test, cargo test e rails test) e o estado do guard (modo, aprovações pendentes, redação).

**D6 · Travão.** Configurado em `~/.prumo/guard.json` → `brake: { usdBudget: 20, tokenBudget: 0, repeatLimit: 4 }` (`tokenBudget: 0` = desligado). O loop começa quando aparece o ficheiro de estado do ralph, ou no início da sessão. Há três sinais de repetição: o mesmo comando de teste a falhar com a mesma assinatura N vezes seguidas; a mesma tool call (tool e input) com o mesmo resultado N vezes seguidas; edições que se desfazem (o `new_string` de uma edição igual ao `old_string` de uma anterior no mesmo ficheiro, 3 vezes). Em pausa, o `classic.Stop` corre o `next(e)` (todos os hooks Stop correm, incluindo o vault-revoke e o MemPalace) e remove o `block` do resultado, o que anula o re-prompt do ralph. Acima de 120% do orçamento corta o turno com `$.turn.abort`. Os comandos são `/prumo-guard-resume` e `/prumo-guard-stop` (este apaga o ficheiro de estado do ralph).

**D7 · friday-state.** Writer no mod com formato de linha idêntico, atrás de `friday.enabled` (default `false`). `$.fs.write` não faz append: escreve-se em lote com um processo `sh -c 'cat >> "$1"'` por flush. A passagem (remover os 12 hooks do settings.json) só se faz depois de verificar ao vivo que as linhas são iguais; sem essa verificação, fica desligado e documentado.

**D8 · Idade no MemPalace.** `session.append` na linha de resultado de `mcp__plugin_mempalace_mempalace__mempalace_search` acrescenta um bloco de texto com a idade de cada drawer (`created_at`) e marca os que passam de `staleDays` (default 90). O modelo também passa a ver a idade.

**D9 · Segredo por referência.** A tool `mcp__prumo-guard__run_with_secret({ argv, secrets, cwd? })` tem `secrets` no formato `{ ENV_NAME: "caminho#campo" }`. A allowlist de `argv[0]` vem de `~/.prumo/secret-exec.json`, com default `psql`, `mysql`, `curl`, `gh`, `git`, `docker`, `kubectl`, `redis-cli`, `mongosh`. Shells e interpretadores são sempre recusados. Antes de executar, corre o approval-gate instalado com um payload Bash sintético; um bloqueio devolve a mesma mensagem com `approval-id`, e por isso o diálogo de aprovação funciona igual. O segredo é lido por `base/lib/vault-read-field.sh`, que prefere o token AppRole em cache. O valor é mascarado no stdout e no stderr como `[SEGREDO:<ENV>]`.

**D10 · Trilho CEF com veredicto.** O mod regista o veredicto de cada tool call (`allow`, `deny` com o hook que bloqueou, `withheld`), o agente e a iteração. Grava em lote, a cada 5 s, um processo de append no `cef.log` e, com colector nomeado, um `nc -u`. Escreve o marker `~/.prumo/run/cef-mod.<session_id>`; o `post-tool-cef-wazuh.sh` sai cedo quando existe o marker da sua sessão.

**D11 · agent.offer.** `guard.json` → `agents.hidden` (default `[]`). Esconder agentes por omissão partiria o `/prumo-incident-spread` e o `/prumo-release-gate`: um agente com `isOffered: false` deixa de poder ser lançado pelo modelo, mesmo quando um comando o pede.

**D12 · Instalação gerida.** Documento em `guard/docs/instalacao-gerida.md` com as chaves de managed settings confirmadas na documentação oficial; nada se instala nesta máquina.

**D13 · /prumo-mod-audit.** Comando do secops que corre `claude plugin validate --json` sobre cada plugin com `hooks.json` → `modules`, na cache e em `~/.claude/dev-mods/`. Resume os gating hooks com e sem `.catch`, as chamadas a `$.fs`, `$.process`, `$.http` e `$.network`, e as streams de telemetria.

**D14 · Pacote.** O mod vive no repo em `guard/` como plugin `prumo-guard` 0.1.0, listado no `marketplace.json`. Desenvolve-se através de um symlink `~/.claude/dev-mods/<sessão>/prumo-guard → plugins/guard` (hot reload). O estado do mod fica em `$.state` sob `prumo-guard`, e a configuração em `~/.prumo/guard.json`.

**D15 · Entrega.** Tudo num ramo `feat/prumo-guard` do repo `plugins`, com commits locais e sem push. Os hooks bash só ficam ativos depois do push e do `/plugin update`; o mod fica ativo nesta sessão através do hot reload.

## Alterações posteriores

Tomadas durante a execução e a revisão final da release `prumo-2026.10.0`. Onde divergem do texto acima, valem estas.

- **D6 (travão):** pausa em cada disparo; o turno só é abortado acima de 120% do orçamento em USD. O plano abortava em todos os disparos e foi corrigido para seguir o texto da decisão.
- **D9 (segredo por referência):** `run_with_secret` fica desligado por omissão (`secretExec.enabled` no `guard.json`, activado por acção humana). Cada chamada exige aprovação humana própria, de uso único. A allowlist por omissão reduz-se a `psql`, `mysql`, `curl` e `gh`. O controlo é a aprovação humana; a lista de argumentos recusados é best-effort.
- **D14 (pacote):** o prumo-guard saiu na versão 1.0.0, tal como os outros quatro plugins, por decisão do utilizador. O README mantém o aviso de API em early access.
- **D15 (entrega):** publicado por PR, merge, tag `prumo-2026.10.0` e GitHub Release, por decisão do utilizador.
