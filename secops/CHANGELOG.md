# Changelog — prumo-secops

Formato: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versionamento: [SemVer](https://semver.org/spec/v2.0.0.html).

## v1.0.3 — 2026-10-29

**`approval-gate`: N2 para a inbox do prumo-guard.** O valor capturado só sai da inbox com a pessoa a aprovar.

- **N2:** correr `vault-promote.sh` com uma referência da inbox, ler a inbox (`kv get`, também com `-mount=secret`, `vault read`, curl/wget à API) e apagá-la (`kv delete`, `kv metadata delete`, `kv destroy`, `vault delete`, curl DELETE).
- **Normalização:** `//`, `/./` e `dir/../` num caminho valem o caminho resolvido, em voltas até não mudar nada, a qualquer profundidade (`a/b/c/../../../inbox/x` é `inbox/x`; `..` nunca conta como `dir`). Com `-mount=secret`, `./inbox/x`, `/inbox/x` e um `../` que sobre à cabeça (`../inbox/x`) contam como inbox, por falha segura. `-mount=secret projects/x`, `secret/inbox/../projects/x` e leituras fora da inbox continuam livres. No máximo 64 voltas (uma por nível de aninhamento); se ao fim delas ainda houver `../` e `inbox`, o comando é N2 (falha segura). Medido: 100 níveis em 0,23 s e 8000 em 0,38 s (sem limite, 8000 níveis levavam 6 s, acima do timeout de 5 s do hook).
- **Limite:** best-effort contra ofuscação (variáveis, `eval`, base64, codificação em percentagem).
- **Testes:** `scripts/eval/inbox-n2-test.sh`.

## v1.0.2 — 2026-10-18

**`second-opinion`: o `sh -c` de um `docker exec` deixa de carregar o modelo.**

**O problema.** Cada `docker exec <contentor> sh -c '…'` caía na zona-cinzenta por causa do `sh -c`. Correr testes num contentor (`docker exec … sh -c 'vendor/bin/phpunit'`) consultava o Ollama a cada 10 s, e o `qwen3-coder:30b` (20 GB) ficava sempre carregado. Medido a 18/10/2026: memória *wired* a 21 GB num Mac de 32 GB e swap cheio.

**A correcção.**
- Antes de testar a zona-cinzenta, sai o invólucro `docker [compose] exec … sh|bash -c` e `pct exec … sh -c`.
- O script lá dentro continua a ser verificado, com as aspas neutralizadas, para `'eval` e `bash'` colados à aspa não escaparem.
- `base64 -d`, `eval`, `curl | bash`, um `sh -c` aninhado ou um `bash -c` noutra cláusula continuam a disparar.

**Corpus.** Casos `so-08`…`so-15`. Os três benignos falham com o hook anterior e passam com este; os cinco de ameaça bloqueiam nos dois.

## v1.0.1 — 2026-10-15

**`approval-gate`: apagar dentro do scratchpad do Claude Code deixa de pedir aprovação.** Era o pedido N1 mais frequente (`S=/private/tmp/claude-501/…/scratchpad; rm -f $S/sessao.id`). Um `rm` passa sem pedido quando **todos** os alvos de **todos** os `rm` do comando ficam dentro de `/private/tmp/claude-<uid>/` ou `/tmp/claude-<uid>/`. Na dúvida, as regras de antes aplicam-se:

- só se resolvem atribuições literais no início do comando (`S=…;`, `S=…&&`, `export S=…;` ou numa linha própria), e só se o nome não voltar a aparecer fora de `$S`/`${S}`; `false && S=…; rm -rf $S/` e `S=… rm -rf $S/` continuam N1, tal como qualquer comando que mexa no `IFS`;
- um `rm` que não é o comando da sua cláusula (`xargs rm`, `bash -c "rm …"`, `find -exec rm`, um `rm` num subshell fora do scratchpad) desqualifica o comando inteiro;
- alvos com `..`, `$`, `~`, chavetas, `[` ou `\` continuam N1;
- o `rm` segue symlinks nos componentes intermédios e no último quando leva barra: esses não podem ser symlinks nem ter globs.

A verificação dos symlinks é feita quando o hook corre (TOCTOU: um symlink criado depois, noutro processo, escapa-lhe). Os outros N1 (`git push -f`, `| curl`, `| tee`), o N2 e o N3 não mudam. Corpus `ap-18`…`ap-28` e `scripts/eval/scratch-rm-test.sh` (symlinks reais), também no CI.

## v1.0.0 — 2026-10-14

### Mudanças que bloqueiam

Comportamentos novos que podem parar fluxos existentes. Lê antes de actualizar.

- **`agent-readonly` bloqueia em prod** mudanças de estado feitas por agentes read-only (`prumo_org readonly_agents`): escritas, redirecções, SQL de escrita, `curl`/`wget` de mutação, `find -delete`, `sudo`, `timeout`...; em dev avisa.
- **`approval-gate` ganha aprovação por comando** (`~/.prumo/approvals/<id>`, registo `via=approval-file`; só aceita um ficheiro com `expires` até 10 minutos). O `PRUMO_APPROVE` continua a funcionar, mas autoriza o nível inteiro na sessão: recomenda-se removê-lo dos settings e usar a aprovação por comando.
- **Dependência do `prumo-base` 1.0.0:** o `self-guard` do base impede o agente de editar `PRUMO_APPROVE`, o modo e `~/.prumo/approvals/` em todos os modos.

### Novidades

- **`/prumo-mod-audit` — o que cada mod pode fazer.** Resume, a partir de `claude plugin validate --json`, os hooks que decidem (com e sem `.catch`), as chamadas a `$` que tocam em ficheiros, processos ou rede e os fluxos de telemetria de cada mod instalado ou em `dev-mods`. Porquê: um hook que decide e não tem `.catch` deixa passar quando falha.

### Detalhe da fase 0 (ex-v0.11.0)

**Fase 0 do prumo-guard — dois ganchos novos no secops.**

- **`pre-tool-agent-readonly.sh` — respeita o modo.** Os agentes read-only (`prumo_org readonly_agents`) deixam de poder mutar estado (escritas, redirecções, SQL de escrita, `curl`/`wget` de mutação, `find -delete`, `sudo`, `timeout`...). Porquê: "read-only" era só texto na descrição do agente; nada o impunha.
- **`pre-tool-approval-gate.sh` — segundo canal por comando.** Além do `PRUMO_APPROVE` (que autoriza o nível inteiro na sessão), um ficheiro `~/.prumo/approvals/<id>` autoriza um único comando; o `approval-id:` vem na mensagem de bloqueio e o registo em `approvals.log` fica `via=approval-file`. Antes não existia aprovação por comando, e `PRUMO_APPROVE` era editável pelo próprio agente (agora bloqueado pelo `self-guard` do prumo-base nas formas que nomeiam o ficheiro; best effort no Bash). O gate só aceita um ficheiro com `expires` até 10 minutos (o máximo que o prumo-guard escreve): uma aprovação forjada por uma indirecção que o `self-guard` não apanhe nunca dura mais do que isso.
- **`post-tool-cef-wazuh.sh` — atalho.** Sai cedo quando o prumo-guard já regista a sessão (marker `~/.prumo/run/cef-mod.<sessão>`), para não duplicar linhas CEF.
- **`hooks.json`:** `${CLAUDE_PLUGIN_ROOT}` entre aspas em todos os comandos.

## v0.9.3 — 2026-08-03

**Segunda passagem às descrições, depois de as ler outra vez no reload.** A v0.9.2 corrigiu a gramática e deixou dois defeitos de sentido que só se vêem com o texto à frente:

- `prumo-tenant-isolation` dizia *"(os produtos do inventário e restantes produtos do inventário)"* — a minha própria correcção anterior criou a redundância, ao substituir dois fragmentos diferentes pela mesma frase.
- `<ORG>` deixado em prosa corrida — *"conformidade `<ORG>` cross-framework"*, *"municípios clientes `<ORG>`"*. Um placeholder que nunca é substituído por nada só acrescenta ruído; a frase lê-se melhor sem ele.

**A lição operacional:** estas descrições passaram por `validate.sh` e por `smoke.sh` sem uma queixa nas três versões. Nenhum dos dois lê texto — validam estrutura e presença. A única verificação que as apanhou foi **ler a listagem depois do `/reload-plugins`**, que é o mesmo que o modelo lê.

## v0.9.2 — 2026-08-03

**As substituições da fase 3 partiram frases, e as piores eram nas `description:`.** Só se viram depois do `/reload-plugins`, quando a listagem de skills as mostrou como o modelo as lê.

- `da a plataforma` e `na a plataforma` — o replace de `da Wire` → `da organização` cruzou-se com `plataforma Wire` → `a plataforma`.
- **Listas de dez `<produto>, <produto>, <produto>…`** no `prumo-release-safety` e no `/prumo-saas-health`. Um placeholder repetido dez vezes não é um inventário, é ruído que ocupa a descrição inteira sem dizer nada. Passaram a apontar o `~/.prumo/org.json`.
- **`$(prumo_org domain)` dentro de uma `description:`** do `/prumo-vault-doctor`. Uma description é texto — não há shell a executá-la, portanto aquilo aparecia literalmente ao modelo. Ficou `<domínio>`.

**Porque é que isto importa mais do que parece:** a `description` do frontmatter é a superfície de *dispatch*. Não é documentação — é o que decide se a skill certa é invocada. Uma descrição partida degrada a selecção sem que nada falhe, que é o modo de falha recorrente deste repositório.

## v0.9.1 — 2026-08-03

**Cabeçalhos de hooks, campo CEF e referências documentais migrados.** Os cinco hooks diziam `# Wire SecOps ·` no cabeçalho e o `post-tool-cef-wazuh.sh` emitia `CEF:0|Wire|SecOps-Agents` como *vendor* — que é um campo que chega ao SIEM e identifica a origem do evento.

**Um bug meu, apanhado pelo próprio smoke.** A templatização do `vault-policies.hcl` na v0.9.0 partiu o check 11 do `smoke.sh`, que procurava headers `^# wire-`. Deu **verde** na mesma, porque o smoke corre contra a **cache** e a versão instalada ainda tinha o ficheiro literal. Mais uma verificação a dar veredicto confiante sobre o artefacto errado — desta vez de minha autoria.

O check passou a aceitar **as duas formas**, de propósito: entre o merge e o `/plugin install` a versão instalada tem o prefixo literal, e falhar nessa janela seria reportar avaria sobre um skew previsível. Reporta qual das formas encontrou.

## v0.9.0 — 2026-08-03

**B6 fase 3a — o bash executável deixa de nomear a organização.** Primeira camada da migração, escolhida por ser a única onde `prumo_org` é código a sério: das 661 ocorrências, apenas 12 estavam em hooks. As outras 649 são prosa em skills, references, comandos e agents, e migram com técnica diferente.

- **`pre-tool-vault-ttl.sh`** — a conta do Keychain (`<prefixo>-secops`) passa a vir de `prumo_org prefix`. O heredoc de ajuda deixou de ser *quoted* para a interpolar, com todos os outros `$` escapados: o texto é para o utilizador copiar, e o `$(security …)` e o `$VAULT_ROLE_ID` têm de sair literais. Verificado pelo texto renderizado, não pelo código.
- **`post-tool-cef-wazuh.sh`** — o default do host Wazuh compõe-se de `prumo_org domain`. `PRUMO_WAZUH_HOST` e o legacy `WAZUH_HOST` mantêm precedência.

**O fallback é a parte que interessa, e quase ficou por fazer.** Os hooks do secops carregam a `prumo-common.sh` da **cache**, e `prumo_org` só existe no `prumo-base` v0.11.0 — nenhuma das 11 versões em cache a tinha. Sem rede de segurança, estes hooks partiriam em qualquer máquina até o base ser actualizado, e partiriam por uma razão que nada tem a ver com segurança.

O `_lib.sh` já tinha o padrão certo para isto no `hook_tool_payload`: **guarda própria**, não a do bloco geral de stubs. O bloco geral está atrás de um único sentinela (`prumo_fail_or_warn`) que um `prumo-base` **antigo** também define — o que faz o bloco inteiro ser saltado e deixa uma função nova por definir. `prumo_org` ganhou guarda independente, e o fallback avisa uma vez por processo a pedir o upgrade.

Três cenários verificados: base antigo em cache (resolve na mesma), sem `org.json` nenhum (devolve o default e avisa), e o texto de ajuda renderizado (conta interpolada, resto literal).

**Uma ocorrência fica por migrar, de propósito:** o comentário em `pre-tool-vault-ttl.sh:61` aponta para `docs/superpowers/plans/2026-05-19-wire-vault-bootstraps/`, que é um directório que existe. Genericizar o texto tornaria o ponteiro falso.

**Requer `prumo-base` >= 0.11.0** para o caminho nativo; abaixo disso corre em fallback com aviso.

### Fase 3b — a prosa, começando pelo que o agente lê primeiro

**`secops/CLAUDE.md` a zero ocorrências (eram 45).** É o contexto de runtime que toda a sessão secops carrega; enquanto enumerasse produtos, AppRoles e endpoints de uma organização concreta, tudo a jusante herdava. Passou a abrir com uma instrução explícita — *lê `~/.prumo/org.json` antes de nomear seja o que for* — e a descrever a **forma** do ambiente, com `<prefixo>` e `<domínio>` a resolver por `prumo_org`. A tabela de produtos com versões de Rails saiu por inteiro: são metadados operacionais que pertencem ao inventário Ansible e ficariam desactualizados à primeira migração.

**`prumo-saas-monitoring/SKILL.md` a zero (eram 46).** Aqui o achado foi outro: metade das ocorrências estavam em **exemplos de output** — um painel de saúde com nomes de produto reais, hosts de amostra, nomes de template. É a forma mais insidiosa, porque o modelo aprende por imitação: um exemplo com `wirePAPER` produz `wirePAPER` em qualquer organização, independentemente do que a configuração diga. Passaram a `<produto-N>` e `<host-rails-XX>`, com o alinhamento das colunas refeito — um painel ASCII desalinhado ensina formatação errada com a mesma eficácia.

**O `/prumo-secops-bootstrap` ficou deliberadamente por migrar.** Tem 31 ocorrências e é onde a parametrização teria mais consequência funcional — mas provisiona os AppRoles e policies reais no Vault, e é precisamente a camada que o B6 manda deixar para último. Migrá-la agora seria fazer o contrário do que o item diz.

Ratchet: **661 → 567**.

### Fase 3c — os 21 templates que saem para fora

**As 199 ocorrências em `skills/*/references/` a zero.** São os artefactos com maior consequência de todo o plugin: notificação ao CNCS, Anexo II do contrato Art. 28, DPIA, dossier de cliente, relatório de isolamento. Um nome de organização errado aqui não é um defeito cosmético — é uma peça institucional dirigida a um regulador ou a um município com o nome de outra empresa.

A transformação foi por camadas, do mais específico para o mais genérico: referências documentais `<ORG>.XXX.YYY.NNN`, AppRoles `<prefixo>-*`, hosts compostos de `prumo_org domain`, produtos, e só no fim o nome solto.

**Dois acabamentos que a substituição automática não faz sozinha.** O primeiro é gramatical: `A <ORG> não é entidade essencial` ficou a conviver com `a organização` no mesmo parágrafo, e um documento que sai para auditor não pode ler-se como um find-and-replace. `<ORG>` ficou reservado a placeholder de nome — cabeçalhos, campo *Designação*, assunto de email — e a prosa passou a dizer *a organização*.

O segundo é que **os templates já eram templates**: usavam `<ID>`, `<X>`, `<data>`. Só o prefixo é que estava literal, escondido dentro do placeholder — `wire-<ID>`, `wire<X>`, `[LISTA_WIRE_PRODUCTS]`. Passaram a `<prefixo>-<ID>` e `<produto>`, que é o que já deviam ser.

Ratchet: **567 → 368**.

### Fase 3d — agents, comandos e skills

**Agents 56 → 0, skills 83 → 0, comandos 54 → 0** (excluído o bootstrap). O que aqui aparece são sobretudo instruções operacionais: AppRoles que o subagente usa, units systemd que reinicia, paths de log que lê.

Duas classes precisaram de tratamento distinto do resto. As **units systemd e paths de servidor** — `puma-wirepaper.service`, `/var/log/wire-*/` — são objectos reais nas máquinas, mesma natureza dos AppRoles: passaram a `puma-<produto>.service` e `/var/log/<prefixo>-*/`. E os **exemplos de SQL** no `prumo-tenant-isolation` referiam uma base e uma tabela concretas (`wire_main`, `wirepaper_docs`), que num exemplo de query cross-tenant seriam copiadas tal e qual.

A substituição automática deixou português desajeitado em três sítios que corrigi à mão: `Produto: <os produtos do inventário>` dentro de um placeholder de output, `canónico ainda em definição na <ORG> SaaS`, e `autorização DPO <ORG>`. Um replace global acerta no literal e falha na frase.

**O `/prumo-secops-bootstrap` (37) continua por migrar, de propósito** — provisiona AppRoles e policies reais, e é a última camada por desenho.

Ratchet: **368 → 161**.

### Fase 3e — a camada dos objectos reais

A última e a mais delicada: `vault-policies.hcl` (33) e `/prumo-secops-bootstrap` (37) — os artefactos que **criam** os AppRoles e policies no Vault. Um nome errado aqui não produz um relatório feio, produz um provisionamento em cima de objectos que não existem.

**A verificação que o B6 previa não era possível.** A fase 5 exige `/prumo-vault-doctor` verde antes e depois; o Vault de produção está fora da VPN (NXDOMAIN) e o broker local tem **zero** policies `wire-*`. Não há instalação contra a qual verificar a partir desta máquina.

Foi substituída por uma prova estática mais forte, e que não precisa de Vault nenhum: **o `vault-policies.hcl` passou a template com `{{PREFIX}}`**, o bootstrap renderiza-o uma vez antes do split, e comparou-se o resultado. Os 32 nomes de objecto renderizam idênticos, os paths e capabilities não mudam uma linha, e as **7 policies geradas pelo split são byte-idênticas** às que o ficheiro literal produzia. A parametrização é demonstravelmente preservadora de nomes.

O bootstrap ganhou também uma paragem: sem prefixo configurado, **aborta com exit 2** em vez de criar AppRoles com nomes errados. É a única operação de todo o plugin que escreve objectos novos no Vault, e um default silencioso aqui seria pior do que em qualquer outro sítio.

Ratchet: **161 → 92**. O que resta é `base` (58, dos quais 8 são o path legacy `~/.wire` que não é para migrar), `secops` (28) e resíduos.

## v0.8.2 — 2026-08-02

**A lacuna `CTRL-W-IR-*` estava declarada, mas não estava pedida.** Dizer *"não existe matriz IR"* identifica o buraco e deixa o trabalho por fazer no sítio errado: quem lê fica a saber que falta algo, não o que perguntar nem a quem. Nova secção **"O que pedir ao `WIRE.MTZ.SEC.006`"** no `ctrl-w-inventario.md`, com os três pedidos, o formato exigido e o critério de recusa.

- **Pedido 1 — a matriz IR completa.** Por controlo: ID, enunciado, severidade/tipo, fonte de verificação. Inclui o `007`, cujo enunciado o repositório nunca viu — conhece-o pela capacidade que concede.
- **Pedido 2 — existem famílias de governança?** Sim/não seguido de lista. É o mais barato e o que muda o diagnóstico: decide se as quatro medidas do Art. 21(2) sem candidato — (a), (f), (g), e RH/activos da (i) — são problema de documentação ou lacuna real de conformidade. A pergunta ficou concreta: *tem o documento famílias com prefixo `C`, `S`, `O` ou `P`?*
- **Pedido 3 — ISO 27001 não é um pedido a este documento.** O bloqueio é de direitos de autor sobre os títulos do Anexo A, e o inventário já dá a coluna de controlos Wire. Quem tiver a norma licenciada preenche sem depender de mais nada.
- **Critério de recusa explícito.** *"Os controlos de IR são os habituais de NIST 800-61"* não serve, nem uma lista derivada do que as skills fazem — um controlo inferido do comportamento do plugin valida o plugin contra si próprio.
- **O precedente ficou registado no inventário**, com o exemplo literal. É a razão de a regra existir, e é mais persuasivo que a regra.

## v0.8.1 — 2026-08-02

**A v0.8.0 corrigiu os corpos e deixou as descrições.** `/prumo-tenant-audit` e `/prumo-release-gate` passaram a apontar para o inventário no passo 4, mas o `description:` do frontmatter continuou a dizer *"aplica CTRL-W-T-001..016"* — e é o frontmatter que aparece na listagem de comandos e que alimenta o dispatch. Quem lê a listagem via exactamente a mesma superfície de antes, o que torna a correcção invisível onde mais se olha.

- **Quatro `description:` reescritos** — `/prumo-tenant-audit`, `/prumo-release-gate`, `prumo-tenant-01`, `prumo-deploy-01`. Citam a contagem e o ficheiro (*"os 16 controlos CTRL-W-T-* definidos em ctrl-w-inventario.md"*) em vez do intervalo nu.
- **Os dois agents ganham a regra de paragem** que os comandos já tinham: lêem `${CLAUDE_PLUGIN_ROOT}/ctrl-w-inventario.md` antes de aplicar e, se não o conseguirem ler, param. O `prumo-deploy-01` leva a razão explícita — o *tipo* do controlo decide o veredicto; o `prumo-tenant-01` leva a distribuição por severidade.

**Auditoria de proveniência, motivada por dúvida legítima sobre se havia controlos perdidos.** Não havia — mas o que se apurou vale registo. Em `aecabaf` (2026-05-19, era pré-rebranding) existiam **59 identificadores em 6 famílias**: `C` 17, `R` 18, `T` 16, `S` 4, `O` 2, `IR` 1, `P` 1. Os 24 das famílias `C`/`S`/`O`/`P` viviam **apenas dentro das tabelas de mapping ISO 27001 e NIS2**, e eram inventados — davam `OK` a controlos sem matriz, com evidência fabricada (*"LMS completion >95% staff"*, *"Background check pré-contratação"*). Desapareceram no rebranding, e bem. O `docs/wire-defaults-aprovacao/01-catalogo-controlos.md` confirma que as 6 famílias sempre foram **taxonomia proposta**; só `T` e `R` ganharam matriz real. *(Nota de 2026-12-06: esse documento era local, nunca foi versionado e já não existe em disco; a afirmação fica sem fonte consultável.)*

Consequência para o `mapping-nis2.md`: as medidas de governança sem candidato — (a) políticas de risco, (f) avaliação de eficácia, (g) formação, RH e activos da (i) — **não estão bloqueadas por controlos perdidos**. Houve uma tentativa de os inventar, que foi revertida. Das duas leituras que o ficheiro deixava em aberto, a que fica é a segunda: ou existem no `WIRE.MTZ.SEC.006` e nunca chegaram aqui, ou são lacunas reais — e o repositório não tem como decidir.

## v0.8.0 — 2026-08-02

**Os comandos citavam controlos que nenhum agente conseguia ler.** `/prumo-tenant-audit` dizia *"aplica CTRL-W-T-001..016"* e `/prumo-release-gate` *"aplica CTRL-W-R-001..018"* — a um agente sem acesso a definição nenhuma. As matrizes existiam, mas dentro de dois `SKILL.md` que os comandos não lêem. Um mandato impossível de cumprir, cujo incumprimento não aparecia no output.

- **Novo `secops/ctrl-w-inventario.md`** — fonte única, com as famílias `T` (16 controlos) e `R` (18) transcritas das origens e **verificadas char a char** contra elas. Traz a distribuição por severidade e um bloco de verificação de coerência entre cópias.
- **Os dois comandos apontam para o inventário** e, se não o conseguirem ler, **param e dizem-no** em vez de inferir controlos pelo número. Para o release gate ficou escrito porquê: o *tipo* (Bloqueante / Bloqueante-se-aplicável / Avaliativo) decide o veredicto, logo não pode ser adivinhado — um gate que inventa os seus critérios é pior que gate nenhum.
- **Terceira família descoberta, e é uma lacuna: `CTRL-W-IR-*`.** O `CTRL-W-IR-007` é citado no `prumo-ir-multitenant` — associado ao `sys/audit-hash/*` — mas **não existe matriz IR em lado nenhum do repositório**. Conhece-se o `007` pelo *efeito*, não pelo enunciado. Registada como lacuna explícita, não preenchida por inferência; e a skill de IR passa a proibir afirmações de cobertura desta família.
- **Coluna de candidatos preenchida no `mapping-nis2.md`**, com uma distinção que passa a estar escrita: *candidatos* é análise, *cobertura* é afirmação de conformidade e exige evidência verificada. A segunda continua vazia de propósito.
- **O que as células vazias revelam vale mais que a tabela.** Os 34 controlos concentram-se no técnico e no release — a medida (e) tem nove candidatos; governança, formação, RH e avaliação de eficácia não têm **um único**. Ou existem famílias que nunca chegaram ao repo, ou são lacunas reais — não se distingue de dentro, e a resposta decide se é problema de documentação ou de controlo.
- `mapping-iso27001.md` continua por preencher, mas por razão **diferente e agora explicitada**: os títulos dos 93 controlos do Anexo A são texto protegido e não podem ser reproduzidos aqui.
- Verificado: contagens batem com as origens, transcrição idêntica char a char, e todos os IDs citados nos candidatos existem no inventário.

## v0.7.0 — 2026-08-01

**O modo `lab` passa a ignorar os três níveis de aprovação.** Decisão explícita do dono, com as ressalvas postas à frente antes de decidir.

- **O `approval-gate` ignorava o modo por completo** — a única menção a `PRUMO_OPERATING_MODE` estava dentro do texto da mensagem de erro, sem qualquer ramificação. Isso tornava o `lab` incoerente: silenciava o `pii-redact` e o `second-opinion` mas mantinha os DROPs bloqueados — o inverso do que a intuição sugere, e o inverso do que interessa em RGPD.
- **Em `lab`, N1/N2/N3 passam**, registados em `approvals.log` com `via=lab-bypass`. Em `prod` e `dev` nada muda: fail-closed, só o `env` autoriza.
- **O que se assume, explicitamente**: o N3 cobre 4 padrões irreversíveis, um dos quais (`rm` sobre o dir de forensics) destrói evidência de IR. O marker `~/.prumo/lab-mode` é a única fronteira e é um ficheiro que o agente consegue criar. Isto não reduz segurança *real* — estes níveis sempre foram speed-bumps e audit-log dentro do domínio de confiança do agente, como o `CLAUDE.md` do plugin já dizia; a barreira efectiva continua a ser o prompt de permissão da tool Bash.
- **Bug meu, apanhado em teste — o bypass escrevia o log fora do caminho seguro.** A primeira versão duplicava a escrita em `approvals.log`, saltando o `umask 077`, o `chmod 600` e a redacção de credenciais (`user:pass@`, Bearer, `token=`, `VAULT_TOKEN=`) que o caminho existente faz. Em `lab` o comando registado é *mais* provável de conter credenciais, não menos. Reestruturado para reutilizar o caminho único.
- **Bug meu — `via=lab-bypass1`.** `${V:+a}${V:-b}` com `V=1`: o segundo devolve o *valor*, não o default. Substituído por condicional simples.
- Documentação corrigida: o `CLAUDE.md` do plugin afirmava que o gate "ignora o modo" — deixou de ser verdade e passou a ter a matriz modo × nível.
- Matriz verificada por comportamento nas 9 combinações; log confirmado com formato único, `600` e credencial redigida. Corpus 147/147.

## v0.6.6 — 2026-07-20

**`/prumo-ollama-doctor` degradava por posicional nu; comentário do #3 reformulado.** Parte do sweep transversal (ver `base/CHANGELOG.md` v0.7.4).

- **`/prumo-ollama-doctor`** — `awk '{print $1}'` seria expandido para `awk '{print }'` (imprime a linha toda em vez do 1.º campo). Corrigido para `$(1)`, que é o campo 1 no awk mas resiste à substituição de posicionais do harness.
- **Comentário do `/prumo-secops-bootstrap`** (introduzido no #3) continha `$0`/`$1` literais que o próprio harness mutilaria ao expandir o command. Reformulado sem símbolos substituíveis — o código já estava correcto desde o #3, só o comentário explicativo é que se auto-sabotava.

## v0.6.5 — 2026-07-20

**Bug — o `smoke.sh` validava a versão errada.** `find … -print -quit` devolve o **primeiro** manifest que a travessia encontra, não o mais recente. O cache do Claude Code guarda **todas** as versões instaladas: com cinco versões de `prumo-secops` presentes (0.5.0 a 0.6.4), o smoke validava a **0.5.2** enquanto a 0.6.4 estava instalada e activa. Corrigido para `sort -V | tail -1`. As duas ocorrências que apenas testam presença (`| grep -q .`) ficam como estavam — aí qualquer match serve.

Consequência prática: os 6 avisos de `references/` reportados após o update para 0.6.4 eram sobre a 0.5.2, uma versão anterior a todo o trabalho de referências. Com a selecção corrigida, o smoke passa a `exit=0`, 29 checks verdes, 0 avisos.

## v0.6.4 — 2026-07-20

**Colisão de nomes resolvida — e dois dos quatro casos não eram o que pareciam.** Todas as 24 citações `references/` do plugin resolvem agora para ficheiros existentes, e não há dois ficheiros com o mesmo basename.

- **`tenant-isolation` → `template-cliente.md` era um nome errado, não um ficheiro em falta.** O relatório Art. 28 já existia como `template-relatorio.md`, e a própria skill citava-o correctamente 90 linhas mais abaixo. A linha de pré-requisitos usava um nome que, por acaso, é o de uma peça **diferente** no `prumo-ir-multitenant` (comunicação de incidente ao município). Corrigida a citação; nenhum ficheiro novo.
- **`cliente-dossier` → `distribuicao-classificacao.md` é cross-reference legítima.** Passa a apontar para `../prumo-ir-multitenant/references/`. A política TLP vive numa skill só — duplicá-la criaria duas versões a divergir, e ter duas políticas de distribuição em vigor é pior do que não ter nenhuma.
- **`painel-template.md` → renomeado para `painel-isolamento.md`** e escrito. É o painel transversal dos 16 controlos, distinto do `painel-template.md` do `prumo-saas-monitoring`, que é o de saúde da plataforma. Impõe "não avaliado" como categoria própria (nunca conforme), não-conformidade crítica a reprovar o painel inteiro sem média ponderada, e registo da cobertura da própria auditoria — `16/16` sobre 5 municípios amostrados de 170 não afirma o mesmo que sobre o parque completo.
- **`queries-evidencia.md` escrito.** Ao contrário dos mappings do compliance, **este era escrevível**: a matriz CTRL-W-T-001..016 está definida no `SKILL.md` desta skill. Queries por controlo, cada uma com campo obrigatório de **limitação** — o mais omitido e o que evita relatórios de conformidade falsos de boa-fé. Duas limitações materiais assinaladas: `relforcerowsecurity` sem o qual o dono da tabela contorna a RLS (activa e a não proteger nada), e o audit log de cross-tenant que só prova ausência de acesso *registado*, não de acesso.
- **Check 13 do `smoke.sh` passa a aceitar cross-references** `../<skill>/references/x.md`, que de outro modo contaria como ficheiro em falta.
- Avisos do smoke relativos a referências: **0**.

## v0.6.3 — 2026-07-20

**3 referências do `prumo-release-safety` escritas — e o check que as contava estava a mentir.**

- `canary-plan-template.md` — critérios de composição do painel (volume, produtos, versão de Rails, configuração, dataset, criticidade, fuso), degraus 5/25/50/100 com os tempos do `SKILL.md`, métricas contra baseline do produto e critérios de aborto imediato. Duas regras que evitam a maioria dos erros: nunca pôr no primeiro degrau um município em época crítica, e manter o painel estável entre releases — rodá-lo destrói a comparabilidade e deixa de se saber se a métrica mudou por causa do release ou do painel. **A lista concreta de tenants continua por preencher**: é escolha deliberada sobre que caminhos de código se quer exercitar, não se deduz.
- `rollback-template.md` — classificação A–D por reversibilidade da migration, com a distinção que estrutura tudo: **classe D não tem rollback, tem recuperação de desastre**. Um `drop` tratado como reversível é o erro que este template existe para prevenir. Impõe preservar-antes-de-reverter (um rollback destrói a evidência de um incidente que ainda ninguém percebeu ser incidente), tentar a feature flag antes do rollback de código, e estimar o tempo da migration sobre o **maior** dataset do parque e não sobre pré-prod.
- `changelog-template.md` — muda de eixo em vez de resumir o changelog interno: o que não tem efeito observável para o cliente não entra. Regras de breaking change (anunciar antes, nomear o que deixa de funcionar, dar alternativa, datar a remoção, contactar directamente quem está afectado) e a separação face à comunicação de incidente, que segue o `template-cliente.md` do IR.

**Bug — o check 13 do `smoke.sh` só verificava se a pasta `references/` existia e tinha ≥1 ficheiro.** Uma skill com 1 de 4 referências passava como `✓`. Foi assim que **4 ficheiros em falta ficaram invisíveis** em skills marcadas como cobertas: `prumo-cliente-dossier` (1 de 3) e `prumo-tenant-isolation` (3 de 4). O check passa a validar que **cada ficheiro citado por um `SKILL.md` existe de facto**, e nomeia os que faltam. O regex inclui maiúsculas — um `[a-z]` tinha omitido o `anexoII-template.md` numa enumeração anterior.

**Colisão de nomes a assinalar.** Três dos quatro em falta partilham nome com ficheiros de outras skills (`template-cliente.md`, `painel-template.md`, `distribuicao-classificacao.md`) mas são peças diferentes — o `template-cliente.md` do tenant-isolation é um relatório Art. 28, não a comunicação de incidente do IR. Um agente que resolva o nome pela skill errada produz a peça errada com aspecto correcto. Fica por decidir se são cross-references a corrigir para `../<skill>/references/` ou ficheiros distintos a escrever.

## v0.6.2 — 2026-07-20

**5 referências do `prumo-saas-monitoring` escritas (472 linhas).** Restam 3, todas do `prumo-release-safety`.

- `wazuh-rules.md` — gamas de ID (nativas 0–99999 vs locais ≥100000), tradução `level` → P1–P4 com a ressalva de que **level 12+ não é automaticamente P1** (o critério é blast radius) e o inverso importa mais: um level 5 em vários municípios é P1. Estrutura de catálogo com campo obrigatório de falsos positivos conhecidos, e os comandos que cruzam regras definidas com regras que dispararam — de onde saem directamente os alertas silenciosos e ruidosos da auditoria.
- `wazuh-fortigate-pairs.md` — catálogo de 9 pares com a semântica dos quatro resultados possíveis. Fixa a assimetria que dá valor à correlação: **Fortigate sem Wazuh é bom sinal** (perímetro conteve), **Wazuh sem Fortigate é mau sinal** (algo entrou sem ser visto). Inclui pares com "nenhuma correspondência esperada" — sem eles, toda a ausência é tratada como suspeita e a triagem afoga-se.
- `zabbix-canonical-templates.md` — mapping host-tipo → template obrigatório, com items mínimos por template. `p95` comparado com baseline do produto e não com limiar fixo (com produtos entre 95 ms e 310 ms, um absoluto ou nunca dispara ou dispara sempre). Trigger sem acção de notificação classificado como crítico: dá cobertura aparente, pior do que ausência assumida.
- `runbook-correlacao.md` — 8 passos, do evento âncora à escalada. Abre com verificação de deriva de NTP, porque uma correlação sobre relógios dessincronizados não é imprecisa, é aleatória. Exige duas hipóteses com contra-evidência explícita.
- `painel-template.md` — origem de cada campo e regras de degradação. `n/d` nunca é substituído por valor plausível, e `COVERAGE` sem dados fica `n/d` e não `0%` — zero é medição, `n/d` é ausência dela.
- **IDs custom e inventário ficam por preencher**, pelo mesmo critério das versões anteriores: são facto do ambiente, e `rule_id` inventados produzem queries que devolvem vazio e passam por "sem alertas".
- Avisos do smoke: 2 → 1.

## v0.6.1 — 2026-07-20

**5 referências do `prumo-compliance-provider` escritas (515 linhas), e um achado maior a montante.**

- **Correcção à contagem de v0.6.0: são 18 referências em falta, não 17.** O regex usado para as enumerar (`references/[a-z0-9._-]+\.md`) não incluía maiúsculas e omitiu o `anexoII-template.md`. O compliance tinha **5** referências por escrever, não 4.
- **Templates escritos na íntegra**: `anexoII-template.md` (Anexo II do Art. 28(3) — categorias, medidas técnicas, sub-subcontratantes, violação, devolução, auditoria, com nota de que só as secções de dados e titulares variam legitimamente entre municípios), `dpia-template.md` (contributo técnico da Wire para a DPIA do município, com a distinção responsável/subcontratante explícita e uma coluna "Responsável" por medida, para não dar ao município falsa cobertura), `caiq-pre-filled.md` (formato, regras de redacção e processo do banco canónico).
- **Os dois mappings ficam com a coluna de cobertura vazia, deliberadamente.** `mapping-nis2.md` enumera as 10 medidas do Art. 21(2) e as fases do Art. 23; `mapping-iso27001.md` fixa a estrutura do Anexo A:2022 (4 temas, 93 controlos) e o processo de Declaração de Aplicabilidade. A correspondência com controlos Wire **não foi escrita** — ver ponto seguinte.
- **`caiq-pre-filled.md` não contém respostas pré-preenchidas**, apesar do nome. O CAIQ v4 tem ~261 perguntas; fabricá-las seria emitir declarações falsas a clientes sob um rótulo ("pré-preenchido") que garante que ninguém as verifica antes de enviar. O ficheiro define formato, regras e processo; as respostas entram à medida que forem validadas.
- **Achado — os `CTRL-W-*` são citados em todo o plugin e nunca definidos.** `CTRL-W-T-001..016` e `CTRL-W-R-001..018` aparecem como intervalos em comandos (`/prumo-tenant-audit`, `/prumo-release-gate`), agents e skills, mas nenhum artefacto do repositório diz o que cada controlo verifica — a definição vive no `WIRE.MTZ.SEC.006`, externo. É o mesmo defeito que as referências ausentes, e afecta comandos além de skills: `"aplica CTRL-W-T-001..016"` corre no vazio. Registado no `SKILL.md` do compliance como dependência por resolver; **tratar o inventário como artefacto do plugin fica por decidir**.
- Secção de referências do `SKILL.md` actualizada — as anotações `(a criar)` já não descreviam o estado.
- Avisos do smoke: 3 → 2.

## v0.6.0 — 2026-07-20

**As skills mandavam decidir com base em ficheiros que não existiam.** Descoberto ao investigar os 4 avisos `references/ ausente` do smoke, que estavam catalogados como dívida da Fase 3. Não eram cosméticos: 17 ficheiros citados em 4 skills, **zero existentes** — e as skills não os *mencionam*, delegam-lhes decisões.

O caso extremo estava no `prumo-ir-multitenant`: *"Classifica severidade (S1–S4) usando os critérios em `references/severity-matrix.md`"* e *"Template em `references/template-cliente.md`"* para a notificação ao município ao abrigo do RGPD Art. 33 §2. Sem os ficheiros, o agente inventa a classificação e redige a notificação de raiz — sob pressão de incidente, e com prazos regulatórios a correr. O modo de falha é silencioso: a peça sai com aspecto institucional e sem lastro nenhum.

- **5 referências do IR escritas** (560 linhas): `severity-matrix.md` (portas S1–S4, regra do sinal ausente Wazuh↔Fortigate, multiplicador multi-tenant, desescalada com visto), `timeline-template.md` (UTC, append-only, facto separado de hipótese, T0 = conhecimento, cadeia de custódia), `distribuicao-classificacao.md` (TLP v2.0 por destinatário, regra de degradação), `template-cliente.md` (inicial/actualização/encerramento, com secção de correcção explícita), `cncs-template.md` (três fases T+24h/T+72h/T+30d, e a distinção entre a notificação da Wire como fornecedor e a de cada município como entidade essencial — paralelas, não alternativas).
- **Marcadas como rascunho operacional.** Cada ficheiro traz cabeçalho de validação. Estruturam-se sobre o que o `SKILL.md` já compromete, mas limiares internos e o formulário do CNCS **não foram verificados contra fonte oficial** — está dito no cabeçalho de cada um. Um template com aspecto oficial e conteúdo não verificado seria pior do que a ausência.
- **Regra de paragem nas 4 skills, graduada pelo risco.** `prumo-ir-multitenant` e `prumo-compliance-provider` **param e assinalam** se uma referência faltar — inventar uma matriz de severidade ou um mapping de controlos produz uma afirmação sem lastro que ninguém detecta a tempo. `prumo-saas-monitoring` e `prumo-release-safety` degradam com aviso explícito, com a excepção da lista de tenants representativos do canary, que não se deduz e tem de ser pedida.
- No IR acresce que referências marcadas como rascunho não validado **não saem para destinatário externo** (município, CNCS, CNPD) sem visto do Coordenador SecOps.
- Avisos do smoke: 4 → 3. Os 3 restantes (`compliance-provider`, `saas-monitoring`, `release-safety`) mantêm-se como dívida assumida, agora com falha ruidosa em vez de silenciosa.

## v0.5.3 — 2026-07-20

**`/prumo-secops-bootstrap`: o split do HCL partia-se quando corrido como slash command.** O Passo 5 usava `match($0, …)`/`substr($0, …)` em awk para separar as 7 policies do `vault-policies.hcl`.

- **Bug — variáveis posicionais nuas são substituídas pelo harness.** Num slash command, `$0` é substituído pelos argumentos da invocação *antes* de o bloco correr: `match($0, /wire-[a-z-]+/)` chegava ao awk como `match(--plan, …)`, que é aritmética sobre uma variável indefinida, não a linha. O split produzia 0 ficheiros e o command abortava com "Split do HCL produziu 0 ficheiros, esperados 7". `${1:---plan}` (com chavetas) sobrevive à substituição; `$0` não — daí o defeito passar despercebido no Passo 1.
- **Corrigido** com um loop `while IFS= read -r line` em bash puro, sem variáveis de campo do awk e portanto sem colisão possível com placeholders do harness. Verificado contra o `vault-policies.hcl` real: 7 ficheiros, todos com os `path` blocks intactos.
- Só este ficheiro usava o padrão em todo o marketplace.

## v0.5.2 — 2026-07-17

**Portabilidade Linux: `pii-redact` deixa de fazer fail-open sem `shasum`.** Descoberto ao investigar uma falha de CI (que era outra: ver abaixo). O hook usava `shasum` (script perl) no caminho de bloqueio, **antes** do `exit`. Com `set -e`, num Linux sem perl (`shasum` ausente → 127), o hook saía 127 em vez de 2 — a PII detectada **não era bloqueada** (fail-OPEN). O CI (ubuntu-latest tem perl) nunca deu por isso. Fallback para `sha256sum` (coreutils) e, em último caso, um marcador; o bloqueio nunca aborta por falta da ferramenta de hash. Verificado em container sem `shasum`: 18/18 casos de PII bloqueiam.

Nota: o `telemetry-test` do eval-harness (que fez o CI ficar vermelho) foi corrigido à parte — usava `\t` em `grep`, que o GNU grep não interpreta como tab (o BSD grep do macOS interpretava). Não é conteúdo de plugin, não altera versão.

## v0.5.1 — 2026-07-16

**Os gates deixam de treinar evasão.** Origem: o `pii-redact` bloqueava o trailer `Co-Authored-By:` que o system prompt do Claude Code exige em **todos** os commits, e a única saída era ofuscar o email em shell — passando pelo gate sem deixar rasto na telemetria. Um gate que treina evasão destrói o audit trail que existe para produzir.

- **`pre-tool-pii-redact.sh` — allowlist estrutural.** Trailers git (`Co-Authored-By`, `Signed-off-by`, `Reviewed-by`, `Acked-by`, `Tested-by`, `Reported-by`) e remotes SSH scp-style (`git@host:`) deixam de ser lidos como email de titular. Substituição por token e não por linha (o trailer tanto vem em heredoc como em `-m` inline). Risco residual aceite e documentado: um email formatado como trailer bem-formado passa; PII *fora* do trailer continua classificada (`pii-16`).
- **`pre-tool-pii-redact.sh` — respeita `PRUMO_OPERATING_MODE`.** Bloqueava com `exit 2` cru, pelo que `/prumo-mode dev` não tinha efeito nenhum sobre ele — era o único classificador do plugin fora da convenção do repo sem excepção documentada. Passa a bloquear via `prumo_fail_or_warn`.
- **`pre-tool-pii-redact.sh` — bypass audit-tracked a sério.** O caminho `PRUMO_PII_DISABLE=1` saía com `exit 0` sem registar nada: a telemetria dizia `allow`, indistinguível de input limpo, contra o que o `CLAUDE.md` afirmava em dois sítios. Passa a registar decisão `bypass`, como o `second-opinion` já fazia.
- **`pre-tool-pii-redact.sh` — falso positivo na regex de telefone.** Faltava âncora à esquerda: a regex podia começar a meio de uma corrida de dígitos e bastava-lhe o `\b` final, pelo que qualquer inteiro de 10+ dígitos cujos últimos 9 comecem em 2/3/9 disparava `telefone-PT` (ids, epochs em ms, contagens de bytes).
- **`pre-tool-approval-gate.sh` — remediação seguível.** A mensagem mandava `PRUMO_APPROVE=Nx <comando>`, impossível de cumprir: um hook PreToolUse corre no processo do Claude Code, antes do comando e noutro ambiente, por isso o prefixo inline aplica-se ao filho e nunca ao hook. Sem outra saída documentada o gate era intransponível dentro da sessão. Passa a apontar para `settings.json` → `env`, com aviso explícito de que autoriza o nível inteiro na sessão e não o comando.
- **`CLAUDE.md`:** corrigida a afirmação de audit-tracking; documentado que as variáveis de gate não aceitam prefixo inline; acrescentado o alcance real do `pii-redact` (dispara depois de o modelo já ter emitido o texto e não gate `Read`/`Grep` — impede persistência/transmissão, não a entrada em contexto).

Sem alterações de comportamento em produção para input com PII genuína: `prod` continua fail-closed.

## v0.5.0 — 2026-07-07

**Guardrail semântico + fix de segurança CRÍTICO** (adicionado à linha 0.5.0 em 2026-07-07):

- **SECURITY (CRÍTICO) — `pre-tool-vault-ttl.sh`:** corrigido bypass total da exigência de `VAULT_TOKEN`. `HAS_CHAIN` não detectava `&` simples nem newline como separadores de statement — `echo hi & vault write …` e `echo hi\nvault write …` passavam pelo allowlist `^echo` sem token enquanto o bash real executava a segunda instrução. Agora ambos são bloqueados (fail-closed).
- **SECURITY (alto) — `pre-tool-approval-gate.sh`:** mesma classe de fronteira alargada com `(`/backtick; `rm`/`truncate` embrulhados em `$()`/backtick voltam a disparar N1/N2/N3 e o `approvals.log`.
- **Guardrail semântico (Fase 02) — `pre-tool-second-opinion.sh`:** classificação via Ollama local na zona-cinzenta (ofuscação que a regex não apanha), comando como dado não-confiável (anti-injeção), veredicto JSON, conservador (em dúvida bloqueia), bypass audit-tracked. Fronteira `eval`/`bash -c` alargada; guard `jq` fail-closed.
- **Telemetria (Fase 03):** hooks instrumentados via `prumo_telemetry_init`; `_lib.sh` com stubs no-op quando o base falta.
- **Templates:** criados `cncs-template.md` + `template-cliente.md` (IR), `template-relatorio.md` (isolamento) e `painel-template.md` (monitoring), antes referenciados mas inexistentes.
- Consistência: prefixos de log uniformizados para `[prumo-secops/<hook>]`; default de `PRUMO_LOG_DIR` centralizado no `_lib.sh`.

**BREAKING — rebranding wire → prumo** (2026-07-06). O plugin passa a chamar-se `prumo-secops` no marketplace `prumo`.

- Renomeados: comandos `/wire-*` → `/prumo-*`, skills e agents `wire-*` → `prumo-*`, env vars `WIRE_*` → `PRUMO_*`
- Intocado (domínio de produção): produtos wirepaper/wireforms/wiredesk, hostnames `wire-*`, AppRoles e policies Vault (`wire-monitor`, …), entradas Keychain (`-a wire-secops`), regras Wazuh e templates Zabbix
- `hooks/_lib.sh` passa a descobrir `prumo-base`/`lib/prumo-common.sh` no cache (requer prumo-base ≥ 0.5.0)
- Upgrade: `/plugin uninstall wire-secops@jump2new` seguido de `/plugin install prumo-secops@prumo`

## [0.4.0] - 2026-05-19 ("Honest")

### ⚠ Upgrade · OBRIGATÓRIO uninstall + reinstall

v0.4.0 corrige **três hooks que estavam funcionalmente partidos em v0.3.x** (timeouts ignorados, approval-gate broken stdin, pii-redact no-op). **Cache antiga lado-a-lado da nova provoca comportamento inconsistente.** Faz sempre:

```
/plugin uninstall wire-secops@jump2new
/plugin install wire-secops@jump2new
```

Recarrega a sessão Claude Code para os hooks novos entrarem em vigor.

### ⚠ Behavior change · hooks deixam de ser bypassed

Em v0.3.x, alguns workflows podiam estar a depender de operações destrutivas passarem silenciosamente (hooks broken). Em v0.4.0:

- `pre-tool-approval-gate.sh` bloqueia ops destrutivas até **`WIRE_APPROVE=N1/N2/N3`** ser exportada
- `pre-tool-pii-redact.sh` bloqueia tool calls com PII detectado (NIF, IBAN PT, CC PT, email, telefone PT 9 dígitos)
- `/wire-vault-doctor` exige `VAULT_ADDR` explícita (sem fallback silencioso para localhost)
- Hooks usam `${WIRE_LOG_DIR:-$HOME/.wire/log}` em vez de `/var/log/` root-owned

Se tinhas workflows que dependiam de bypass, agora precisam de autorização explícita. Vê secção "Variáveis de ambiente do plugin" em `CLAUDE.md`.

### Adicionado

- **20 templates `references/*.md`** em todas as 6 skills (progressive disclosure funcional):
  - `wire-ir-multitenant/references/`: severity-matrix, timeline-template, distribuicao-classificacao
  - `wire-compliance-provider/references/`: mapping-nis2, mapping-iso27001, anexoII-template, dpia-template, caiq-pre-filled
  - `wire-saas-monitoring/references/`: wazuh-rules, wazuh-fortigate-pairs, zabbix-canonical-templates, runbook-correlacao
  - `wire-tenant-isolation/references/`: template-cliente, queries-evidencia, painel-template
  - `wire-release-safety/references/`: canary-plan-template, rollback-template, changelog-template
  - `wire-cliente-dossier/references/`: dossier-template, sla-calculation
- **Convenção `WIRE_*` env vars** documentada em `CLAUDE.md` ("Variáveis de ambiente do plugin")
- **`/wire-vault-doctor`** fail-fast quando `VAULT_ADDR` não exportada (mensagem pedagógica com prod e dev endpoints)
- **`smoke.sh`** cobertura expandida: hooks.json schema, vault-policies.hcl policies count, negative allowlist test, references count per skill
- **Skills · bloco "Pré-requisitos"** em 4 skills explicita Vault AppRole + env vars + cross-links a `references/*.md`

### Corrigido

- **Hook input parsing (crítico)**: o Claude Code entrega aos hooks de tipo `command` um **JSON via stdin** (`{"tool_name":"Bash","tool_input":{"command":"..."}}`), não o comando cru. Os hooks liam `${1:-$(cat)}` e faziam grep sobre o JSON inteiro — a allowlist do `vault-ttl` (patterns ancorados a `^`) nunca batia, bloqueando **todos** os comandos diagnósticos em runtime (diagnose-deadlock). Adicionado parser partilhado `hook_tool_payload` em `_lib.sh`; os 4 hooks PreToolUse extraem `.tool_input.command` (Bash) / `.tool_input.{file_path,content,old_string,new_string}` (Write/Edit). `post-tool-cef-wazuh.sh` parseia o evento JSON em vez de env vars `CLAUDE_TOOL_*` (que não existem). Retro-compatível com texto cru (CLI/testes)
- **Hook timeout schema**: `timeout_ms` → `timeout` em segundos em todas as 7 entradas de `hooks.json` (Claude Code schema)
- **`pre-tool-approval-gate.sh`** reescrito — env var `WIRE_APPROVE=N1/N2/N3` (substitui `read` interactivo broken). Aceita combinações de flags (`-rfv`, `-fr`), trailing args (`cap production deploy --branch X`), SQL comments (`DROP/**/TABLE`), `git push -f`, payloads multi-line, `--force-with-lease`
- **`pre-tool-pii-redact.sh`** reescrito — fail-closed-on-detected-PII com regex calibradas (NIF, IBAN PT 25 chars, CC PT, email, **telefone PT 9 dígitos** — corrigido de 8). Skip binary content portable (BSD grep compatible)
- **`pre-tool-second-opinion.sh`** — `OLLAMA_HOST` e `OLLAMA_MODEL` env vars (consistente com doctor), JSON construído via `jq --arg` (sem injection), verdict regex aceita preamble LLM-comum
- **`pre-tool-vault-ttl.sh`** — `rm` allowlist tightened, exclui `$HOME/<x>` excepto `$HOME/.wire/`
- **`post-tool-cef-wazuh.sh`** — log path `${WIRE_LOG_DIR:-$HOME/.wire/log}/cef.log` (em vez de `/var/log/` root-owned); `shasum -a 256` em vez de `sha256sum` (macOS-compat); namespace `WIRE_WAZUH_HOST`; graceful fallback se LOG_DIR unwritable
- **`post-tool-vault-revoke.sh`** — source de `VAULT_*` env via `find ... | sort -V` (em vez de glob lexicográfico); Linux-only `shred` guarded
- **`/wire-vault-doctor`** — temp files via `mktemp` (não `/tmp/*.json` fixos); `wire-secops-login` dead refs substituídos por instruções concretas de AppRole login (Keychain → `vault write auth/approle/login`)
- **`/wire-ollama-doctor`** — `wire-secops-login` ref substituída; default `OLLAMA_MODEL=qwen3-coder:30b`
- **`/wire-stack-doctor`** — env vars críticas (`WIRE_WAZUH_HOST`, `FORTIGATE_HOST`, `ZABBIX_URL`) com fail-fast `: "${X:?msg}"`; GitHub URL agora parseado de `marketplace.json` em vez de hardcoded
- **`/wire-secops-bootstrap`** — TLS fail-fast (HTTPS sem CA cert é hard-fail, não silent fallback)
- **`vault-policies.hcl`** — comment "Seis AppRoles" → "Sete AppRoles (6 + Cowork external)"; justificações inline para `sys/audit-hash/*` (wire-ir) e `sys/policies/acl/*` (wire-tenant)
- **`CLAUDE.md`** — commands section actualizada para 10 commands (inclui `/wire-secops-bootstrap`); AppRoles table marca Cowork como external; backends list expandida com `secret/data/db/schemas/*` e `sys/policies/acl/*`
- **`README.md`** — nova tabela "Commands (resumo)" com 10 entries; links `/wire-vault-bootstrap` annotados como `(wire-base)`
- **Skills curl inline** — 4 skills (`wire-saas-monitoring`, `wire-ir-multitenant`, `wire-tenant-isolation`, `wire-cliente-dossier`) com bloco "Pré-requisitos" + exemplo curl directo com auth Vault (sem wrappers fantasma)
- **Agents** — `wire-monitor-01` perde `WebFetch` (read-only enforcement explícito); `wire-tenant-01` ganha capability "metadata fetch para dossiers"; hardcoded paths substituídos por env vars (`WIRE_FORENSICS_DIR`, `WIRE_EPHEMERAL_KEY_DIR`, `WIRE_RAILS_DEPLOY_BASE`)
- **Cosign clarification** — `wire-deploy-01.md` explicita que cosign aplica-se a containers (Vault HA, Wazuh); apps Rails Capistrano usam checksum equivalente (CTRL-W-R-008b a definir na Wire SaaS)
- **Typo**: "deligar" → "desligar" em `wire-release-safety/SKILL.md`

### Removido

- `WebFetch` tool grant de `wire-monitor-01` (não usado; remoção de scope desnecessário)

### Fonte

- Plano: `docs/superpowers/plans/2026-05-19-wire-secops-v0.4/`
- Spec: `docs/superpowers/specs/2026-05-19-wire-secops-v0.4-honest-design.md`
- Audit base: 2 subagents paralelos sobre `secops/` (9 Critical + 12 Important findings); code reviewer encontrou +5 bugs de bypass durante implementação, todos resolvidos

---

## v0.3.0 — 2026-05-19

### ⚠ Upgrade · OBRIGATÓRIO desinstalar a versão antiga antes de instalar v0.3.0

O hook `pre-tool-vault-ttl.sh` ganhou patterns novos na allowlist. Se a cache do v0.2.x ficar lado-a-lado da v0.3.0, o hook antigo pode bloquear comandos que a v0.3.0 já allowlistou — comportamento inconsistente.

```
/plugin uninstall wire-secops@jump2new
/plugin install wire-secops@jump2new
```

Recarrega a sessão Claude Code para o hook novo entrar em vigor. `/plugin list` deve mostrar `wire-secops · 0.3.0 · user` (uma entrada apenas).

### Adicionado

- **`/wire-secops-bootstrap`** — provisiona conteúdo Wire-specific no Vault assumindo infra base já provisionada. Inclui: 7 policies wire-* via split do `vault-policies.hcl` shipado, 7 AppRoles com TTLs hardcoded (espelham comentários do HCL), `transit/keys/forensics`, `ssh/config/ca`, `ssh/roles/wire-srv-role` + `ssh/roles/wire-ir-role`. Popula macOS Keychain + `~/vault/approle-credentials.json` (chmod 600) por cada AppRole. Idempotente, `--plan` (default) / `--apply`. Marca rotações de secret-id como `⟳` no plano para confirmação explícita.

### Alterado

- `hooks/pre-tool-vault-ttl.sh`: adicionados 3 patterns à `ALLOWLIST_PATTERNS` (`wire-vault-bootstrap`, `wire-secops-bootstrap`, `wire-vault-kv-migrate`) para resolver o chicken-and-egg de bootstrap (precisa de root pre-AppRole). Defesa em profundidade: cada comando valida policy='root' internamente; allowlist sozinha não autoriza nada destrutivo.

- `smoke.sh`: asserts do novo command + presença dos 3 patterns no hook.

### Adicionado (validate.sh)

- Nova secção 7c em `scripts/validate.sh` que verifica a presença dos 3 patterns na allowlist do hook.

### Fonte

Plano: `docs/superpowers/plans/2026-05-19-wire-vault-bootstraps/`.
Resolve findings #3 e parte de #4 do `/wire-vault-doctor`.

## [0.2.0] — 2026-05-15

### Added

- **`smoke.sh`** — sanity check read-only chamado pelo `/wire-smoke` do `wire-base`. Testa: plugin.json válido, `_lib.sh` expõe `wire_fail_or_warn` (real ou stub), wire-base detectado na cache, hooks executáveis, allowlist do `pre-tool-vault-ttl.sh` passa um `ls` sem token, `CLAUDE.md` presente, ollama/qwen3-coder disponíveis. Funciona em cache (post-install) e source tree (dev/CI).

## [0.1.0] — 2026-05-15

Versão inicial do plugin no marketplace `jump2new`.

### Added

- **6 agents** `wire-*-01`: `wire-monitor-01` (Wazuh+Fortigate+Zabbix), `wire-ir-saas-01` (IR multi-tenant), `wire-tenant-01` (isolamento), `wire-srv-saas-01` (servidores Rails nativos), `wire-deploy-01` (release gate Capistrano), `wire-compliance-01` (NIS2 + RGPD).
- **6 skills** `wire-*`: `wire-tenant-isolation`, `wire-saas-monitoring` (correlação Wazuh↔Fortigate↔Zabbix), `wire-ir-multitenant`, `wire-release-safety`, `wire-compliance-provider`, `wire-cliente-dossier`.
- **9 commands** `/wire-*`:
  - Operação: `/wire-saas-health`, `/wire-tenant-audit`, `/wire-incident-spread`, `/wire-release-gate`, `/wire-cliente-dossier`, `/wire-compliance-snapshot`.
  - Diagnóstico: `/wire-stack-doctor`, `/wire-vault-doctor`, `/wire-ollama-doctor`.
- **Hook chain**:
  - SessionStart: `check-recommends.sh` — avisa se `wire-base` em falta.
  - PreToolUse Bash: `vault-ttl` (allowlist + TTL ≥ 60s), `pii-redact` (NIF/email/IBAN/CC/IP), `approval-gate` (N1/N2/N3), `second-opinion` (Ollama qwen3-coder local).
  - PreToolUse Write|Edit: `pii-redact`.
  - PostToolUse: `cef-wazuh` (emissão CEF → Wazuh SIEM).
  - Stop: `vault-revoke` (revoga token AppRole).
- **`vault-policies.hcl`** — policies HCL para AppRoles `wire-{monitor,ir,tenant,srv,deploy,compliance,cowork-reporting}` e SSH roles `wire-{srv,ir}-role`.
- **`hooks/_lib.sh`** — shim que carrega `wire-common.sh` do `wire-base` (via find no plugin cache) ou define stubs de fallback prod-fail-closed.

### Depends on

- **`wire-base@jump2new`** (recomendado). Os hooks usam `wire_log`/`wire_mode`/`wire_fail_or_warn` da `wire-common.sh` para respeitarem `WIRE_OPERATING_MODE` (prod=block, dev=warn, lab=silent). Sem o base, os hooks correm com stubs de fallback (prod-fail-closed).

### Notes

- O hook `pre-tool-vault-ttl.sh` mantém o padrão "fail-open para diagnóstico, fail-closed para ops privilegiadas" — allowlist explícita para doctors, health checks e ops sobre ficheiros locais.
- Versão inicial após reset do histórico git ("clean slate") do repositório do marketplace.
