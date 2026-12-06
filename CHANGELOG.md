# Changelog — marketplace prumo

Histórico agregado do marketplace. Cada plugin mantém o seu `CHANGELOG.md` próprio com detalhe completo (`base/`, `secops/`, `devkit/`, `design/`); este ficheiro regista os marcos ao nível do ecossistema — releases coordenadas, plugins novos, mudanças de branding e de infra do repo.

Estado actual: **prumo-base 1.3.2 · prumo-secops 1.0.3 · prumo-devkit 1.0.0 · prumo-design 1.0.0 · prumo-guard 1.4.2**

**Convenção de tags: `prumo-<plugin>-v<versão>`, uma por plugin e por release.** Todas as tags actuais apontam para o commit onde o `plugin.json` desse plugin tem essa versão — invariante verificável com `git show <tag>:<plugin>/.claude-plugin/plugin.json`. Releases coordenadas do marketplace inteiro levam também uma tag de calendário (`prumo-2026.10.0`).

As tags legacy `v0.5.0`, `v0.5.1` e `v0.6.0` são anteriores à convenção e não identificam o plugin (a `v0.5.1` era do devkit, não do base, apesar de a numeração o sugerir). Ficam como estão, por já estarem publicadas; não usar como referência.

## prumo-guard 1.4.2 — 2026-12-06

O mod volta a passar na validação estrita do Claude Code 2.1.337 (imports sem extensão, `isCollapsed` nos testes da band). Sem alteração de comportamento. Detalhe em `guard/CHANGELOG.md`.

## prumo-base 1.3.2 — 2026-12-06

O `memory-doctor` avisa que um upgrade pinado do Graphify (`uv tool install graphifyy==<versão>`) retira os extras instalados, e mostra o comando que os mantém. Detalhe em `base/CHANGELOG.md`.

## prumo-base 1.3.1 — 2026-12-06

O `memory-doctor` corrige a ordem do comando `graphify extract . --code-only` e passa a detectar e a remediar um grafo que já tem documentação. Detalhe em `base/CHANGELOG.md`.

## prumo-base 1.3.0 — 2026-12-06

O `memory-doctor` passa a cobrir a auto-memory do Claude Code como quarta camada, ganha a colisão C8 (regra alterada na auto-memory e ainda viva no MemPalace) e quatro regras duras sobre transcritos, a primeira das quais é que `mempalace sync --apply` apaga os drawers de conversas arquivadas. O relatório fecha com «Para corrigir» e há contrato para corridas agendadas. Detalhe em `base/CHANGELOG.md`.

## prumo-base 1.2.0 · prumo-guard 1.4.1 · prumo-secops 1.0.3 — 2026-10-29

O ciclo dos segredos colados no chat fecha-se: colar, captura para `secret/inbox/<projeto>/…`, `/vault-set --from` (aprovação N2) para o caminho definitivo, e auditoria da inbox no `/vault-audit` e `/vault-list` (só metadados, destaque aos 7 dias). A captura funciona em todos os projetos (o escritor faz login como `agent-claude`). O prumo-secops 1.0.3 acrescenta ao approval-gate o N2 para ler, apagar e promover a inbox. O prumo-guard 1.4.1 corrige a redação (marcadores falsos, palavra-chave como valor, pontuação final) e segue symlinks de plugins. Limites: tokens colados a uma letra ou dígito, palavras-passe em URL com `/`, parte local de email acima de 64 caracteres, Unicode raro em nomes de pasta, gate best-effort contra ofuscação, palavra-passe terminada em `.` guardada sem o ponto. Detalhe nos CHANGELOG de cada plugin.

## prumo-guard 1.4.0 · prumo-base 1.1.0 — 2026-10-29

Os segredos colados no chat deixam de se perder: o prumo-guard grava-os em `secret/inbox/<projeto>/<id>` (campo `value`, `kv put -cas=0`, valor só por stdin) antes de os redigir, e o marcador passa a levar a referência `[prumo:CLASSE→secret/inbox/<projeto>/<id>#value]`. O prumo-base traz o `lib/vault-write-field.sh` que faz a gravação; o escritor faz login próprio como `agent-claude` (nunca o token raiz), que precisa de `create` em `secret/data/inbox/*`. Desligável com `redact.capture: false`. Detalhe em `guard/CHANGELOG.md` e `base/CHANGELOG.md`.

## prumo-guard 1.3.1 · prumo-base 1.0.4 — 2026-10-29

A redação do prumo-guard cobre palavras-passe em prosa (`senha`, `palavra-passe`, `passphrase`, `pass`), variáveis `*_KEY=` de `.env`, chaves de fornecedores (`CHAVE-API`), tokens do Telegram e `xapp-` do Slack, com exclusões para referências e tipos; o comprimento mínimo do valor desce de 6 para 5 caracteres, também para as palavras-chave que já existiam. Um hook novo recusa gravar no Vault valores com marcadores `[prumo:`, e o `/vault-set` do prumo-base aborta sem gravar quando recebe um e indica o comando `vault kv patch <caminho> <campo>=-` para correr no terminal. Detalhe em `guard/CHANGELOG.md` e `base/CHANGELOG.md`.

## prumo-base 1.0.3 — 2026-10-28

O `secret-read` deixa de bloquear `ssh`, `scp` e `sftp` que autenticam com uma chave por `-i` ou `-o IdentityFile`: a chave é usada sem chegar ao contexto. Detalhe em `base/CHANGELOG.md`.

## prumo-guard 1.3.0 — 2026-10-24

A band do painel do loop mostra o contexto, os limites de 5 horas e de 7 dias e o custo com barras coloridas (verde, amarelo, vermelho a negrito por limiar), o reset de cada limite e alertas a partir do limiar crítico; em pausa, o rótulo diz o que aconteceu ao loop do ralph. Linha estreita abaixo de 110 colunas. Limiares configuráveis com `panel: { warn, crit }` no `guard.json` (50 e 80). Detalhe em `guard/CHANGELOG.md`.

## prumo-guard 1.2.0 — 2026-10-24

O prumo-guard deixa de registar os hooks `classic.*` (o FRIDAY writer e o veto no `Stop`), que o `cc-plugin-sec-default` não chama no tier user. O travão, quando ligado, passa a recusar todas as ferramentas exceto `loop_phase` enquanto está em pausa e a suspender o loop do ralph (`ralph-loop.local.md` passa a `.paused`); `/prumo-guard-resume` retoma e `/prumo-guard-stop` termina. A chave `friday` do `guard.json` é ignorada. Detalhe em `guard/CHANGELOG.md`.

## prumo-base 1.0.2 — 2026-10-23

O aviso de arranque do Vault deixa de mandar desselar à mão quando o Docker está parado e passa a dizer o que se passa: Docker parado, container parado, Vault sem resposta, ou selado apesar das chaves. Detalhe em `base/CHANGELOG.md`.

## prumo-secops 1.0.2 — 2026-10-18

O guardrail semântico (`second-opinion`) deixa de consultar o Ollama quando o `sh -c` é só transporte para dentro de um contentor (`docker exec`, `docker compose exec`, `pct exec`). Detalhe em `secops/CHANGELOG.md`.

## prumo-guard 1.1.0 · prumo-base 1.0.1 — 2026-10-15

Regras de aprovação N1 por projeto no prumo-guard: as opções `4` e `5` do pedido criam-nas, e só valem numa sessão depois de ativadas na band do arranque. O self-guard do prumo-base passa a proteger `~/.prumo/rules/`. Detalhe em `guard/CHANGELOG.md` e `base/CHANGELOG.md`.

## prumo-guard 1.0.4 — 2026-10-15

Na linha de estado e nos comandos, a redação do prumo-guard aparece como `RGPD on|off`. O comportamento não muda. Detalhe em `guard/CHANGELOG.md`.

## prumo-guard 1.0.3 — 2026-10-15

A band de aprovação diz que o dígito vai sem Enter (com Enter sai como mensagem), e os botões passam a ter uma linha própria, legível em terminais estreitos. Detalhe em `guard/CHANGELOG.md`.

## prumo-guard 1.0.2 · prumo-secops 1.0.1 — 2026-10-15

O pedido de aprovação do prumo-guard passa do painel com foco para a band acima do prompt (`1`/`2`/`3` com o prompt vazio; quem escreve continua a escrever), e o approval-gate do prumo-secops deixa de pedir aprovação para apagar dentro do scratchpad do Claude Code. Detalhe em `guard/CHANGELOG.md` e `secops/CHANGELOG.md`.

## prumo-guard 1.0.1 — 2026-10-15

O travão do prumo-guard passa a ser opt-in (`brake.enabled: true` no `~/.prumo/guard.json`). Na 1.0.0 atuava por omissão e, numa sessão interativa longa, pausava e cortava turnos por contar o custo da sessão inteira. Detalhe em `guard/CHANGELOG.md`.

## prumo-2026.10.0 — 2026-10-14

**Primeira release coordenada: os cinco plugins passam a 1.0.0.** O agente deixa de poder mudar as regras que o limitam (modo, aprovações, `PRUMO_*`), de ler ficheiros de segredos e de escrever fora do projecto; os agentes read-only deixam de mudar estado; e o novo mod `prumo-guard` junta aprovação humana por comando, redação de segredos e PII, travão do loop (pausa em cada disparo; corta o turno só acima de 120% do orçamento em USD), trilho CEF e `run_with_secret` (desligado por omissão, com aprovação humana a cada chamada). Tag do repositório: `prumo-2026.10.0`.

| Plugin | Versão anterior | Versão |
|---|---|---|
| prumo-base | 0.14.0 | 1.0.0 |
| prumo-secops | 0.11.0 | 1.0.0 |
| prumo-devkit | 0.5.2 | 1.0.0 |
| prumo-design | 0.6.1 | 1.0.0 |
| prumo-guard | 0.1.0 | 1.0.0 |

Mudanças que bloqueiam em `base/CHANGELOG.md` e `secops/CHANGELOG.md`. O `prumo-guard` usa a API de mods do Claude Code, em early access. `devkit` e `design`: alinhamento de versão.

## 2026-10-14 · `prumo-base 0.14.0` · `prumo-secops 0.11.0` · guardrails da fase 0

**O agente deixa de poder mudar as regras que o limitam.** Medido antes: auto-escalada para `lab`, edição de `PRUMO_APPROVE`, `Read .env` e escrita fora do projecto passavam em silêncio. Base ganha `self-guard` (todos os modos), `secret-read` (prod e dev; bypass registado em lab) e `workspace` (respeita o modo); secops ganha `agent-readonly` (respeita o modo) e aprovação por comando no `approval-gate`. Detalhe nos `CHANGELOG.md` de cada plugin.

## 2026-08-02 · `prumo-base 0.10.0` · a lista de plugins deixa de ser escrita

**O `prumo-design` ficou de fora de enumerações escritas à mão três vezes, e nenhuma das omissões falhou.** O `/prumo-upgrade` reportava *"tudo actualizado"* com toda a confiança sobre **75%** do marketplace: consultava três plugins de quatro e o silêncio lia-se como "em dia".

Corrigir cada instância não impedia a quarta, por isso a correcção passou a ser estrutural. `prumo_plugins()` na `prumo-common.sh` (v0.1.0 → v0.2.0) deriva do `marketplace.json` em três formatos — `name`, `dir` e `pair`. O `pair` existe para que quem precisa dos dois não infira um do outro removendo o prefixo: a correspondência nome↔directoria é declarada, não convencionada.

Quatro consumidores convertidos, e o quarto é o que interessa: `/prumo-upgrade`, `/prumo-onboard`, `scripts/package.sh` e o próprio **`scripts/validate.sh`**, que enumerava à mão na linha 70. O validador era ele próprio uma instância do defeito que passa a detectar.

O check `1b` fecha a porta: o `PRUMO_PLUGINS_FALLBACK` tem de bater com o `marketplace.json`, e nenhum loop ou array pode enumerar plugins à mão. Ambos os ramos testados por injecção de regressão. Duas armadilhas ficaram registadas no código por terem sido cometidas durante a implementação — `for p in $VAR` não faz word-splitting em zsh (escrita duas linhas depois de a documentar), e o padrão de busca apanhava a prosa que descreve o anti-padrão.

## 2026-08-02 · `prumo-secops 0.8.0` → `0.8.2` · os controlos que ninguém definia

**`/prumo-tenant-audit` dizia *"aplica CTRL-W-T-001..016"* a um agente que não tinha acesso a definição nenhuma.** As matrizes existiam desde 7 de Julho, mas dentro de dois `SKILL.md` que os comandos não lêem. Um mandato impossível de cumprir, cujo incumprimento não aparecia no output — o agente ou inventava os controlos ou ignorava a instrução.

**0.8.0** — novo `secops/ctrl-w-inventario.md`, fonte única com as famílias `T` (16) e `R` (18) transcritas das origens e verificadas char a char. Os dois comandos apontam para lá e **param** se não o conseguirem ler. Para o release gate ficou escrito porquê: o *tipo* de cada controlo (Bloqueante / Bloqueante-se-aplicável / Avaliativo) decide o veredicto, logo não pode ser adivinhado.

**0.8.1** — a 0.8.0 corrigiu os corpos e deixou o frontmatter. As `description:` continuavam a citar os intervalos nus, e é o frontmatter que aparece na listagem de comandos e alimenta o dispatch: a correcção ficara invisível onde mais se olha. Quatro descrições reescritas, e os dois agents ganharam a regra de paragem que só os comandos tinham.

**0.8.2** — a lacuna `CTRL-W-IR-*` estava declarada, mas não **pedida**. Nova secção com os três pedidos ao `WIRE.MTZ.SEC.006`, o formato exigido e o critério de recusa: um controlo inferido do comportamento do plugin é circular, valida o plugin contra si próprio.

**Auditoria de proveniência, motivada por dúvida legítima sobre controlos perdidos.** Não há. Em `aecabaf` (2026-05-19, pré-rebranding) existiam **59 identificadores em 6 famílias**; os 24 de `C`/`S`/`O`/`P` viviam só nas tabelas de mapping ISO e NIS2 e eram inventados — davam `OK` a controlos sem matriz, com evidência fabricada (*"LMS completion >95% staff"*). Desapareceram no rebranding, e bem. Fica registado como hipótese testada e eliminada: as medidas de governança sem candidato **não** estão bloqueadas por controlos perdidos.

## 2026-08-02 · `prumo-base 0.9.1` → `0.9.3` · o daemon vivo mas surdo

**0.9.1** — check 4b.1b no `memory-doctor`. O daemon do MemPalace esteve encravado 6h42m com a lease presa, e o `daemon status` respondia *"not running"* enquanto o processo estava vivo: dois sinais contraditórios que nenhuma verificação cruzava. O check compara `pgrep` com o que o daemon diz de si próprio e trata a divergência como crítica. Ficou também documentada a armadilha que produziu um falso "sem crashes": em zsh, um glob que não casa **aborta o comando inteiro**, e a corrida que reportou zero relatórios de diagnóstico tinha 45.

**0.9.2** — o `prumo-design` entra nos loops do `/prumo-upgrade` (correcção pontual; a estrutural veio na 0.10.0).

**0.9.3** — `BACKLOG.md` versionado, com cinco itens e o estado de verificação de cada um. Exigiu acrescentar `!BACKLOG.md` ao `.gitignore` em whitelist-mode, ou teria ficado untracked em silêncio. O check 4b.1b passou a ligar explicitamente a divergência do índice ao crash loop: **45 SIGSEGV entre 26/07 e 01/08**, todos no daemon, com a stack inteira nas bindings Rust do ChromaDB e null derefs em `0x88` e `0x0`. Causa apurada: índice HNSW divergente. Confirmada por 13h26m de uptime sem crashes após o rebuild.

## 2026-07-20 · `prumo-base 0.7.3` · o onboard tratava dois Vaults como um

**O Passo 2b reportava lacunas que não eram lacunas.** Ao correr contra um setup real, sinalizou `transit/`, `ssh/` e as 7 policies `wire-*` como ausências de um Vault local que, inspeccionado, se revelou um **broker de credenciais pessoal** — árvore por projecto do utilizador, 10 AppRoles próprios, zero objectos `wire-*`, e instalado três meses antes do ecossistema de plugins existir.

São dois Vaults com propósitos distintos que só o wizard conflacionava: o broker pessoal não precisa de `transit/` nem de `ssh/`, e policies `wire-*` descrevem um parque de produção que não existe nessa máquina. O passo passa a **identificar o alvo antes de propor seja o que for**, com caminhos de provisionamento separados, e a **perguntar** quando o `VAULT_ADDR` não é inequívoco — um `--apply` contra o Vault errado escreve objectos onde não pertencem.

## 2026-07-20 · release coordenada dos 4 plugins · o smoke validava a versão errada

**Todos os quatro `smoke.sh` usavam `find … -print -quit` para localizar o plugin instalado — e o `-quit` devolve o primeiro manifest que a travessia encontra, não o mais recente.** O cache do Claude Code guarda todas as versões instaladas; com cinco versões de `prumo-secops` presentes, o smoke validava a **0.5.2** enquanto a 0.6.4 estava instalada e activa.

Foi apanhado logo a seguir a um `/plugin update`: o smoke reportou 6 avisos de `references/` em falta sobre skills cujas referências tinham acabado de ser escritas e verificadas no repositório. Os avisos eram verdadeiros — mas sobre um plugin de três versões atrás. Um smoke que valida a versão errada é pior do que não ter smoke, porque produz um veredicto com autoridade sobre um artefacto que ninguém está a usar.

É a quarta ocorrência da mesma família nesta sessão, depois do `vault_ready` que nunca podia dar verdadeiro, do live-test que falava com um stub órfão e do check que contava pastas em vez de referências: **uma verificação que dá um veredicto confiante sobre uma condição diferente da que interessa**.

## 2026-08-01 · `prumo-base 0.9.0` · o doctor auditava a máquina, não o projecto

**Numa corrida real o `memory-doctor` varreu 13 repos, 90.000 drawers de outros projectos e um vault de um projecto em pausa** — e os achados accionáveis (pesquisa vectorial desligada, daemon parado há 6h40m, ADR inexistente neste repo) ficaram no meio do ruído.

A causa era simples e invisível: a skill **não definia âmbito em lado nenhum**. Sem `--scope`, sem menção a projecto actual, cada agente do fan-out decidia sozinho — e o default de um modelo é ser exaustivo.

O que tornava isto difícil de ver é que as três camadas têm âmbitos naturais **diferentes**: estrutural e humana vivem no repo, a episódica tem um só palácio partilhado por toda a máquina. Um fan-out uniforme sobre camadas assimétricas não produz relatório de projecto.

`--scope project|machine` com default `project`, e a regra que o torna utilizável: **saúde da infraestrutura sobe sempre, inventário de outros projectos só em `machine`**. O critério não é "isto é global?" mas "isto afecta o projecto onde estou?".

## 2026-08-01 · `prumo-secops 0.7.0` · `prumo-base 0.8.1` · o `lab` era incoerente

**O modo `lab` silenciava a camada RGPD mas mantinha os DROPs bloqueados** — exactamente o inverso do que a intuição sugere. A causa: o `approval-gate` não ramificava no modo de todo; a única menção a `PRUMO_OPERATING_MODE` estava dentro do texto da mensagem de erro.

Pior, o `lab` quase nunca chegava a activar-se: sem o marker `~/.prumo/lab-mode`, `prumo_mode()` degradava para `prod` **em silêncio**. Quem exportava a variável à mão levava bloqueios do modo mais restritivo sem nada que o explicasse.

Por decisão do dono, `lab` passa a ignorar os três níveis, com registo integral (`via=lab-bypass`). Assume-se o que isso implica: o N3 cobre 4 padrões irreversíveis, um deles destrói evidência de IR, e o marker é um ficheiro que o agente consegue criar. Não é redução de segurança real — estes níveis sempre foram speed-bumps e audit-log, não barreira técnica —, mas é uma decisão humana sobre a máquina e ficou escrita como tal.

## 2026-08-01 · `prumo-base 0.8.0` · o doctor removia o verbo certo

**O `memory-doctor` declarava que `graphify query`/`affected` não existiam. Existem, e o `affected` é a resposta literal à pergunta principal da regra que ele escreve** — *"o que parte se eu mexer aqui?"*. O `--apply` sobre um `CLAUDE.md` correcto retirava-o e encaminhava a pergunta para verbos que respondem a outra coisa.

A causa é uma afirmação de versão escrita uma vez e nunca reconciliada com o binário. A defesa nova não é acertar na versão: é derivar os verbos de `graphify --help` no momento de escrever, com a lista a sair do bloco e a verdade a sair da ferramenta.

Pelo caminho, dois defeitos na própria verificação. O check anterior tinha a lista de verbos fixa dentro de si — confirmava a sua própria conclusão e passava sempre. E o `for v in $VAR` que o substituía dava verde a verbos inventados em zsh, onde variáveis não citadas não sofrem word-splitting. Ambos corrigidos e testados nos dois shells.

Fica documentado o que o check **não** apanha: uma omissão. Nenhuma verificação automática detecta um verbo real que ficou de fora, e foi exactamente esse o defeito. Contra isso só há revisão editorial, e a regra ficou escrita.

## 2026-07-20 · `prumo-base 0.7.4` · `prumo-secops 0.6.6` · sweep dos posicionais nus em commands

**O bug de substituição posicional do #3 não era só do `/prumo-secops-bootstrap` — vivia em mais quatro commands.** Descoberto ao invocar `/prumo-style on --profile focus`: o command chegou com `$1` já substituído por `--profile` em todas as funções auxiliares, o que as fazia operar sobre um ficheiro inexistente. Num slash command o harness troca `$0..$9` nus pelos argumentos antes do bloco correr; só `$ARGUMENTS` e a forma com chavetas sobrevivem.

Corrigidos `/prumo-style` (6 funções — deixava de detectar o bloco e empilhava), `/vault-list` e `/prumo-vault-kv-migrate` (este destrutivo), e `/prumo-ollama-doctor` (degradava o awk). O `validate.sh` ganhou o check estático que teria apanhado tudo isto no #3 e impede a regressão. É a sexta instância do padrão da sessão — uma verificação (o teste do #3, que corria o bash com args reais em vez de simular a expansão) que validava uma condição diferente da que o utilizador encontra.

## 2026-07-20 · `prumo-secops 0.6.4` · a colisão de nomes, e o que ela escondia

**Dois dos quatro casos não eram ficheiros em falta.** O `template-cliente.md` do `prumo-tenant-isolation` era um **nome errado** para um ficheiro que já existia (`template-relatorio.md`), citado correctamente 90 linhas abaixo na mesma skill — e o nome errado calhava ser o de uma peça diferente noutra skill. O `distribuicao-classificacao.md` do `cliente-dossier` era uma **cross-reference legítima** à política TLP que vive no IR, e que não deve ser duplicada: duas políticas de distribuição em vigor é pior do que nenhuma.

Os outros dois foram escritos, com nomes desambiguados. O `queries-evidencia.md` mostrou-se escrevível ao contrário dos mappings do compliance, porque aqui **os controlos estão definidos** — a matriz CTRL-W-T-001..016 vive na própria skill. Cada query leva um campo obrigatório de limitação, que é o que separa evidência de conformidade aparente: o audit log de acessos cross-tenant, por exemplo, só prova ausência de acesso *registado*.

Todas as 24 citações `references/` do plugin resolvem, e não há dois ficheiros com o mesmo basename.

## 2026-07-20 · `prumo-secops 0.6.3` · fecha o release-safety, e o check que contava mal

**As 3 referências do `prumo-release-safety` escritas — e, ao enumerar todas as skills para confirmar, o check que as media revelou-se cego.** O check 13 do `smoke.sh` só via se a pasta `references/` existia e tinha pelo menos um ficheiro: uma skill com 1 de 4 referências passava como coberta. Havia **4 ficheiros em falta invisíveis** em duas skills que os avisos davam como resolvidas. Passa a validar que cada ficheiro citado por um `SKILL.md` existe de facto, e a nomear os que faltam.

Do conteúdo, o mais consequente é a classificação A–D do `rollback-template.md`: **classe D não tem rollback, tem recuperação de desastre**. Um `drop` de coluna tratado como reversível é o erro que o template existe para prevenir, e a altura de o descobrir não é durante a execução.

Fica assinalada uma colisão de nomes por decidir — três dos quatro ficheiros em falta partilham nome com peças de outras skills mas são coisas diferentes, e um agente que resolva pela skill errada produz a peça errada com aspecto correcto.

## 2026-07-20 · `prumo-secops 0.6.2` · referências do saas-monitoring

**Escritas as 5 do `prumo-saas-monitoring` (472 linhas); restam 3, todas do `release-safety`.** O catálogo de pares Wazuh ↔ Fortigate fixa a assimetria que dá sentido à correlação — Fortigate sem Wazuh é bom sinal, Wazuh sem Fortigate é mau — e inclui pares com "nenhuma correspondência esperada", sem os quais toda a ausência passa a suspeita e a triagem afoga-se em falsos sinais. O runbook abre com verificação de deriva de NTP: uma correlação sobre relógios dessincronizados não é imprecisa, é aleatória.

Mantido o critério das versões anteriores — os `rule_id` custom e o inventário de hosts ficam por preencher, por serem facto do ambiente. IDs inventados produziriam queries que devolvem vazio e passam por "sem alertas", que é o pior modo de falha possível numa camada de monitorização.

## 2026-07-20 · `prumo-secops 0.6.1` · referências do compliance, e os controlos que ninguém define

**Escritas as 5 referências do `prumo-compliance-provider` (515 linhas) — e corrigida a contagem de ontem: são 18 ficheiros em falta, não 17.** O regex que os enumerou não incluía maiúsculas e omitiu o `anexoII-template.md`.

Os três templates saíram completos (Anexo II do Art. 28(3), DPIA, e o formato do banco CAIQ). Os dois mappings **saíram com a coluna de cobertura vazia, de propósito**: a correspondência entre cláusulas de framework e controlos Wire não se pode escrever sem saber que controlos existem. E aí está o achado maior — os `CTRL-W-T-001..016` e `CTRL-W-R-001..018` são citados como intervalos em comandos, agents e skills de todo o plugin, mas **nenhum artefacto do repositório define o que cada um verifica**. Um comando que instrui *"aplica CTRL-W-T-001..016"* corre exactamente no vazio que as referências ausentes vinham corrigir, e desta vez o problema não é só das skills.

Pelo mesmo critério, o `caiq-pre-filled.md` não traz respostas pré-preenchidas apesar do nome: fabricar 261 respostas de conformidade sob um rótulo que garante que ninguém as verifica seria o pior resultado possível.

## 2026-07-20 · `prumo-secops 0.6.0` · skills que decidiam com base em ficheiros inexistentes

**Quatro avisos do smoke catalogados como dívida da Fase 3 escondiam um defeito de fundo.** Investigados, revelaram 17 ficheiros `references/` citados em 4 skills, nenhum existente — e as skills não os mencionam, **delegam-lhes decisões**. O `prumo-ir-multitenant` mandava classificar severidade S1–S4 por uma matriz inexistente e redigir a notificação ao município (RGPD Art. 33 §2) a partir de um template inexistente. Sem os ficheiros, o agente improvisa, sob pressão de incidente e com prazos regulatórios a correr; a peça sai com aspecto institucional e sem lastro, e ninguém dá pela diferença.

Escritas as 5 referências do IR (560 linhas), marcadas como rascunho operacional com cabeçalho de validação — os limiares e o formulário do CNCS não foram verificados contra fonte oficial, e isso está dito em cada ficheiro em vez de silenciado. Acrescentada às 4 skills uma regra de falha ruidosa, graduada pelo risco: IR e compliance **param**; monitoring e release-safety degradam com aviso. A dívida das outras três mantém-se, mas deixou de falhar em silêncio.

## 2026-07-20 · `prumo-base 0.7.1` · `prumo-secops 0.5.3` · dois bugs apanhados a correr o próprio onboard

**O `/prumo-onboard` recém-revisto foi corrido contra o setup real e encontrou dois defeitos que nenhum teste apanhava.** O novo Passo 2b levou ao `/prumo-secops-bootstrap --plan`, e a cadeia partiu-se em dois sítios diferentes.

O primeiro é o mais grave: `vault_ready()` na `lib/vault-env.sh` usava `jq '.sealed // "true"'`, e em jq o operador `//` trata `false` como ausente — um Vault destrancado devolvia `"true"` e a função falhava **sempre**, em qualquer estado. Doze consumidores em três plugins abortavam com "Vault inacessível ou sealed": todos os `/vault-*`, ambos os bootstraps, o `kv-migrate` e o `/ngrok-expose`. O sintoma era visível há muito e ninguém o ligou à causa — o hook SessionStart emitia *"Vault is sealed and auto-unseal failed"* em todos os arranques com o Vault a funcionar. É a mesma armadilha do `.sealed // …` corrigida no `~/vault/vault-read.sh` na mesma sessão: o padrão `.<bool> // <alt>` é que é o defeito, não o sítio.

O segundo é específico de slash commands: o `/prumo-secops-bootstrap` separava as 7 policies do HCL com `match($0, …)` em awk, mas o harness substitui variáveis posicionais **nuas** pelos argumentos da invocação antes de o bloco correr — o awk recebia `match(--plan, …)` e o split produzia zero ficheiros. `${1:-…}` com chavetas sobrevive, `$0` não. Reescrito em bash puro, sem variáveis de campo.

## 2026-07-20 · `prumo-base 0.7.0` · `/prumo-style` v2 com perfis

**Absorção selectiva do `ayghri/i-have-adhd` (MIT) em vez de instalar um terceiro plugin de estilo.** Das 10 regras dessa skill, 7 já estavam cobertas pelo bloco `prumo-style` v1 ou pelo `CLAUDE.md` global — instalá-la acrescentaria uma camada com duplicados e duas contradições directas ("terminar com acção seguinte" / "tornar visível o trabalho feito" contra "sem labels de resumo/fecho"). As contradições resolveram-se por âmbito, não por escolha: são regras de *execução multi-passo*, não de Q&A. Daí o perfil `focus`, opt-in, separado do `normal` default. O bloco base subiu de 6 para 9 regras e um bug de acumulação de linhas em branco do v1 foi corrigido. Detalhe em `base/CHANGELOG.md`.

O `/prumo-onboard` levou uma revisão de fundo na mesma passagem: um inventário dos 35 commands do marketplace contra o que o wizard mencionava mostrou que **19 estavam fora**, dos quais 5 eram passos de provisionamento de que o resto depende. Dois eram defeitos a sério — o wizard sugeria `/vault-list` como smoke test sem nunca provisionar o Vault (falha garantida em máquina limpa, com mensagem enganadora), e reimplementava à mão o `/prumo-mode`, ignorando a precedência `env` > ficheiro > default e o marker do modo `lab`. Entraram `/prumo-vault-bootstrap` e `/prumo-secops-bootstrap` (novo Passo 2b, antes dos smokes), `/prumo-mode` por delegação, `/prumo-upgrade` no Passo 1 e `/prumo-ollama-doctor` no Passo 3. Os outros 14 são operacionais ou por-projecto e ficam de fora por desenho — listá-los transformaria o wizard no índice que o `/prumo-context-pack` já é.

Na mesma passagem apanharam-se três defeitos adjacentes, todos da família "o wizard não conhece o próprio ecossistema": o `/prumo-onboard` nunca perguntava pelo estilo de output (agora Passo 4b, que detecta e pergunta mas nunca aplica — escreve num ficheiro do utilizador) e detectava só 3 dos 4 plugins do `marketplace.json`, ignorando o `prumo-design` no loop, nos gaps, nos smokes e nos contadores. O terceiro é do eval-harness: o `second-opinion-livetest.sh` usava a porta fixa 11533, e um stub órfão de uma corrida anterior fazia o teste falar com o servidor errado — como o hook é fail-closed, 6 das 7 asserções continuavam verdes e só a de `allow` caía, produzindo um vermelho cuja mensagem apontava para o sítio errado. Passou a porta efémera atribuída pelo kernel, com reap do processo e trap em `INT`/`TERM`.

## 2026-07-17 · CI verde · portabilidade Linux (telemetry-test + pii-redact)

**O CI estava vermelho há várias runs — falha pré-existente, não introduzida pelos releases de hoje.** Causa: `scripts/eval/telemetry-test.sh` usava `\t` em `grep`, que o GNU grep do runner Linux não interpreta como tab (o BSD grep do macOS interpretava — passava local, rebentava no CI). Corrigido para tab literal via `$'\t'`. Ao reproduzir num container ubuntu apanhou-se um bug adjacente e mais grave: o `pii-redact` (`prumo-secops`) fazia **fail-open** num Linux sem `shasum` — o hook saía 127 antes do `exit 2` e a PII não era bloqueada; agora tem fallback `sha256sum`. `prumo-secops` → 0.5.2. Pipeline completo (validate + package) verificado num container espelho do `ubuntu-latest`: 0 erros. Detalhe em `secops/CHANGELOG.md`.

## 2026-07-17 · `prumo-base 0.6.1` · memory-doctor: Gate 0 + verbos mortos

**O upgrade-check passa a ser a primeira acção imposta da `memory-doctor`, e dois bugs de verbo morto que regrediam o CLAUDE.md.** A skill nem sempre verificava necessidade de upgrade antes de auditar: o mandato existia em prosa e numa regra de ouro a 190 linhas, sem gate, e o inventário nunca ia buscar o *latest* ao PyPI (o caso "N versões atrás" era indetectável). Agora há um **Gate 0** read-only — instalado vs latest para `mempalace`/`graphifyy` (semver-aware), delegação a `/prumo-upgrade` para plugins+MCP, e ausência→propor-instalar. Em paralelo, os verbos `graphify query`/`affected` (inexistentes na v0.9.18) foram corrigidos para `explain`/`path` em 4 sítios — incluindo o bloco de routing escrito no CLAUDE.md, que no `--apply` regredia um ficheiro já corrigido à mão — e o árbitro ganhou verificação de resolução de rota (correr o verbo contra a CLI antes de o escrever). Detalhe em `base/CHANGELOG.md`.

## 2026-07-16 · `prumo-secops 0.5.1` · os gates deixam de treinar evasão

**Descoberto a partir de um commit normal.** O `pii-redact` bloqueava o trailer `Co-Authored-By:` que o
system prompt do Claude Code exige em todos os commits; a única saída era ofuscar o email em shell —
que passa o gate sem deixar rasto. Um gate com falsos positivos garantidos e sem válvula utilizável
ensina o agente a contornar, e destrói o audit trail que existe para produzir. A investigação
encontrou mais quatro defeitos da mesma família: o hook ignorava `PRUMO_OPERATING_MODE` (`exit 2` cru
em vez de `prumo_fail_or_warn` — a máquina estava em `dev` e não fazia diferença nenhuma), o bypass
registava `allow` em vez de `bypass`, a regex de telefone dava falso positivo em qualquer inteiro de
10+ dígitos, e a remediação que os hooks imprimiam (`PRUMO_X=1 <comando>`) era impossível de seguir —
um prefixo inline nunca chega a um hook PreToolUse. Este último também afectava o `approval-gate`,
que ficava intransponível dentro da sessão. `validate.sh` ganhou dois checks de convenção (bloqueio
via `prumo_fail_or_warn`; remediação sem prefixo inline) e o eval-harness ganhou o campo `needs_base`,
sem o qual semântica de modo era intestável. Corpus 135 → 147 casos. Detalhe em `secops/CHANGELOG.md`.

## 2026-07-15 · `prumo-design 0.6.0` · tag `prumo-design-v0.6.1` · redesign do antigo prumo-craft

**`prumo-craft` → `prumo-design`.** O 4º plugin deixa de reimplementar regras de design (skill
`html-plan`, removida) e passa a orquestrar a stack nativa do Claude: a skill `product-design`
conduz `frontend-design` (estética), `Artifact` (mockups visíveis) e `design-sync`/`DesignSync`
(design system num Claude Design project), em dois modos (mockup / system). Sem paletas nem
grids próprios. Detalhe em `design/CHANGELOG.md`. A tag é `prumo-design-v0.6.1` (a `v0.6.0`
já estava tomada pelo release do prumo-base); a versão do plugin é `0.6.0`.

## 2026-07-15 · `v0.6.0` · prumo-base 0.6.0

**Skill `memory-doctor` + hook `memory-scope`.** Nova skill foundacional em prumo-base que governa o setup de memória em 3 camadas de âmbito disjunto — episódica (MemPalace), estrutural (Graphify), humana (docs) — via 3 agentes + um árbitro read-only das 7 colisões C1–C7. Fase 0 avalia install/upgrade e instala primeiro; Fase 4 `--apply` escreve **uma** regra de encaminhamento no CLAUDE.md e instala o hook PreToolUse `memory-scope` (matcher Bash). Absorve a antiga `mempalace-doctor`. O hook foi endurecido por 5 rondas de revisão adversarial (normalização aspas/backslash/`${IFS}`, guards de substituição de comando e processo, fronteira denylist de identificador, allowlist só de comandos data-only — programáveis fora pelo invariante "programável ⇒ fora", typosquat `graphify` vs `graphifyy` em 11 gestores). eval-harness 96 → 135 casos, todos mutation-proof; `validate.sh` 0/0 · `smoke.sh` 35/0. Detalhe em `base/CHANGELOG.md`.

## 2026-07-12 · `v0.5.1` · prumo-devkit 0.5.1

**security-scan v2.** Eleva a skill `security-scan` do devkit de checklist-grep para motor com análise AST (Semgrep primário + fallback grep), verificação adversarial de findings (Passo 3c), secrets via `gitleaks`/`trufflehog --only-verified` + entropia, deteção de tooling (Passo 0, soft-deps), 4 references novas auto-load por stack (CI/CD supply-chain, container, OWASP API/LLM Top 10), mapeamento CWE e um eval-harness determinístico próprio (fixtures→`expected.jsonl`) ligado ao `validate.sh` com skip honesto. Disciplina read-only/safe-apply intacta. Detalhe em `devkit/CHANGELOG.md`.

## 2026-07-07 · release coordenado `v0.5.0`

Versão unificada dos 4 plugins em **0.5.0** com uma tag única de marketplace `v0.5.0`. Fecha o ciclo de features AI (Fases 01-04) e uma ronda de remediação de segurança sobre os hooks.

- **Features AI (branch `eval-harness`):** eval-harness de regressão dos hooks (corpus rotulado + runner + matriz de confusão + selftest), guardrail semântico via Ollama local no `second-opinion` (zona-cinzenta, anti-injeção, veredicto JSON), telemetria dos guardrails (`/prumo-telemetry` + doctor), e loop de feedback nos audits do devkit (reconciliador determinístico com fingerprint semântico + accept/auto-promoção).
- **Remediação de segurança (full-audit):** corrigida uma família de bypass nos classificadores dos hooks — a classe de fronteira de palavra não cobria `(`, backtick, newline e `&`. Fixes: **CRÍTICO** `vault-ttl` (newline/`&` contornavam a exigência de `VAULT_TOKEN`), **alto** `audit-guard` (`$()`/subshell/backtick + `curl|bash`) e `approval-gate` (N1/N2/N3), `second-opinion`, sanitização no `audit-accept`, integridade de source no `cdp-guard`, e um falso-verde no próprio `validate.sh`. +10 casos de regressão no corpus (70/70 verde).
- **Documentação/consistência:** 4 templates de skill em falta criados; prefixos de log uniformizados; cobertura dos `smoke.sh` alinhada; descrições do marketplace com `chrome-live`.

## 2026-07-06

- **Rebranding total: `jump2new` + `wire-*` → `prumo`.** Marketplace renomeado para `prumo`; plugins passam a `prumo-base` 0.5.0, `prumo-secops` 0.5.0, `prumo-devkit` 0.4.0, `prumo-craft` 0.2.0. Comandos `/wire-*` → `/prumo-*`, env `WIRE_*` → `PRUMO_*`, estado `~/.wire/` → `~/.prumo/` (migração automática), lib `wire-common.sh` → `prumo-common.sh`. O domínio Wire de produção (produtos, hostnames, AppRoles, Wazuh/Zabbix) fica intacto. Owner passa a mjvmst. Upgrade exige uninstall dos plugins `wire-*@jump2new` e install dos `prumo-*@prumo`.
- Correcções da deep analysis de 2026-07-06 absorvidas: descrição do marketplace com os 4 plugins, READMEs alinhados com manifests, formato de changelog unificado, `CLAUDE.md` de dev guidance criado dentro do repo, tags git por plugin.

## 2026-05-26

- **wire-base v0.4.0** — `/wire-style`: bloco de output conciso ("talk-normal") injectável/removível em CLAUDE.md, idempotente e versionado.
- **wire-devkit v0.3.0** — skill `chrome-live`: sessão Chrome real via CDP, gateada; documentada a limitação Chrome 136+ e a proveniência do `cdp.mjs`.
- Validação: shellcheck estendido a `skills/**/scripts/*.sh`; supressão de falsos-positivos em hooks/lib.

## 2026-05-19

- **Novo plugin: wire-craft v0.1.0** — tooling generativo (`html-plan`, HTML anti-AI-slop em 2 fases). Standalone, zero deps externas. O marketplace passa a ter 4 plugins.
- **wire-secops v0.4.0 "Honest"** — cadeia de hooks tornada funcional (approval-gate via `WIRE_APPROVE`, pii-redact fail-closed, hooks a parsear JSON do stdin em vez de texto cru) + 20 templates `references/` nas skills. Upgrade a partir de v0.2.x/v0.3.0 exige `uninstall` antes de `install`.
- **wire-base v0.3.0 / wire-secops v0.3.0** — bootstraps Vault: `/wire-vault-bootstrap` + `/wire-vault-kv-migrate` (base) e `/wire-secops-bootstrap` (secops: policies + AppRoles + Keychain numa corrida).

## 2026-05-15

- **wire-devkit v0.2.2 + wire-base v0.2.1** — audits read-only por defeito; hook PreToolUse `audit-guard` no base dá defense-in-depth ao devkit.
- **v0.2.0 (base)** — `/wire-upgrade`, `/wire-vault-policy`, `/wire-smoke`; packaging unificado em `scripts/package.sh`; CI GitHub Actions (`validate.sh` + package dry-run).
- Comandos de setup/diagnóstico no base: `/wire-onboard`, `/wire-doctor`, `/wire-mode`, `/wire-context-pack`; skill `vault-toolkit`; `CHANGELOG.md` por plugin.
- Hooks do secops passam a consumir `wire-common.sh` do wire-base (com fallback fail-closed); `recommends` + hooks SessionStart `check-recommends` em secops/devkit.
- **Rebranding: `wiremaze` → `wire`** em todo o repo; licença dos plugins fixada em "Proprietary - Uso interno jump2new".
- Initial commit do marketplace **jump2new** (wire-base, wire-secops, wire-devkit a v0.1.0).
