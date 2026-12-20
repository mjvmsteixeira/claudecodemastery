#!/usr/bin/env bash
# pendentes-ledger.sh — o ledger de pendentes de um projecto: caminho e escrita idempotente.
#
# Uso:  pendentes-ledger.sh path   --cwd <dir>
#       pendentes-ledger.sh append --cwd <dir>   (TSV de pendentes-scan.sh no stdin)
#       pendentes-ledger.sh read   --cwd <dir>   (stdout: id · estado · classe · confiança · título)
#       pendentes-ledger.sh merge  --cwd <dir>   (stdin: TSV id · campo · valor; stdout: itens alterados)
#       pendentes-ledger.sh state  --cwd <dir>   (stdout: TSV sessao · n_mensagens · bytes · hash · filtro)
#       pendentes-ledger.sh state  --cwd <dir> --write   (stdin: o mesmo TSV; funde sobre o estado existente)
#       pendentes-ledger.sh grupo  --cwd <dir> --id <id> (stdout: um grupo de blocos, a cabeça primeiro)
# Ledger: ~/.prumo/pendentes/<basename>-<sha12>.md, sha12 = 12 primeiros hex do sha256 do caminho
#   absoluto do projecto. Identidade é o caminho, nunca o nome da pasta. Fora de qualquer repo.
# append: anexa os blocos cujo id (p- + 6 primeiros caracteres de bloco_chave, a função do scan)
#   ainda não está no ledger, como itens `por-triar` (bloco inteiro neutralizado, em citação `> `); imprime o número de itens novos.
#   Linha recusada (base64 inválido, bloco vazio, colisão de id) é nomeada em stderr e o exit é 1.
#   A linha de metadados leva `papel` (user|assistant) e `chave` (16 hex de bloco_chave, para distinguir colisão de repetição).
#   Os itens novos são anexados por ordem de data (o ficheiro continua append-only).
#   Só cria e anexa: nunca apaga nem reescreve o que já lá está, salvo a frase antiga do cabeçalho («Apagar um bloco faz o
#   item voltar…», falsa), que é substituída por inteiro se for uma linha exacta antes do primeiro item.
# read: um item malformado é avisado em stderr e saltado; os bons saem na mesma. Só lê o cabeçalho e a linha
#   de metadados; o corpo citado nunca é partido por separadores.
# merge: altera só os campos nomeados dos itens nomeados; o resto do ficheiro fica byte a byte igual.
#   Campos: estado classe confiança (na linha de metadados) e prova razão prazo porquê predicado destino assunto grupo
#   (linha `- campo: valor` própria; valor vazio apaga a linha). O `predicado` tem de ser `meaning=<open-on-success|open-on-failure>; cmd=<comando>`
#   e o `cmd=` não pode ter `; & | > < ` $` nem token a começar por `~` (as recusas do lançador): a skill manda corrê-lo na
#   linha de comando, e é o merge, não a prosa, que garante que o texto não é interpretado pelo shell. Estados: por-triar aberto resolvido descartado caducado promovido (`indeterminado` é do relatório,
#   não do ledger). `resolvido` exige `prova` e `descartado` exige `razão` e `caducado` exige `prazo` e `promovido` exige `destino` (para onde foi escrito), no item ou no mesmo lote.
#   Agrupamento: o `assunto` (uma frase) vive na cabeça do grupo; cada membro tem `grupo: <id da cabeça>`. A cabeça tem de existir,
#   não pode ser o próprio item nem membro de outro grupo (sem cadeias). A origem não se grava: lê-se das linhas `- origem:` dos membros.
#   Tudo é validado antes de escrever: uma recusa (exit 2) não toca no ficheiro. Antes de reescrever fica uma cópia em
#   <ledger>.anterior. resolvido/descartado/promovido -> aberto ganha `- reaberto: <data>`; a prova, razão ou destino passa a `-anterior` também a partir de caducado e por-triar (sem `reaberto`). Sem alterações: não reescreve.
# grupo: TSV id · papel (cabeça|membro) · estado · assunto · destino · origem; `—` onde não há valor. `--id` pode ser a cabeça
#   ou um membro; um item sem grupo é o seu próprio grupo. Id inexistente: exit 2. Sem ledger: exit 1.
# state: o estado da varredura incremental, num bloco `<!-- estado-varredura` ... `-->` no fim do ficheiro (fora
#   de qualquer item que o `read` ou o `merge` interpretem; o `merge` preserva-o por estar no intervalo do último item).
#   Uma linha por sessão: id · n mensagens processadas · bytes do prefixo processado · sha256 desse prefixo · impressão
#   do filtro do scan. Sem ledger, sem bloco, bloco partido ou duplicado: sai vazio = «nunca varri» (o scan processa tudo).
#   --write funde as linhas do stdin sobre as existentes (sessões que já não estão na pasta mantêm a sua entrada),
#   recoloca o bloco no fim e deixa o resto do ficheiro byte a byte igual. Sem cópia .anterior: o estado é derivado e
#   perdê-lo só custa uma varredura completa. Linha inválida: exit 2 e nada é escrito. Sem ledger: exit 1.
# Concorrência: append, merge e state --write escrevem, e duas sessões abertas ao mesmo tempo são o caso normal.
#   Os três tomam um trinco, o directório `<ledger>.trinco` (mkdir é atómico), com o pid do dono lá dentro; sem ele um append
#   concorrente com um os.replace escreve no inode velho e perde-se por inteiro, com os dois a reportar sucesso. read, path,
#   grupo e state sem --write não o tomam. Tomam-no sempre, mesmo sem ledger (que então é exit 1): verificar «há ledger?» antes do trinco é uma TOCTOU.
#   É exclusão entre PROCESSOS. O §8.5 do spec convida a editar este ficheiro à mão: um editor que grava o ficheiro inteiro enquanto um processo de fundo
#   (o hook de captura) lá escreve clobbera o append concorrente, e o trinco não o vê. Edita com a captura desligada (PRUMO_PENDENTES_HOOK=0) ou fora de uma sessão a abrir.
#   O trinco é removido em todas as saídas (recusas e SIGTERM/SIGINT/SIGHUP incluídos).
#   Um trinco cujo dono já morreu (SIGKILL), sem pid e com mais de 1 minuto, ou com mais de 10 minutos (pid reutilizado), é desfeito por quem o encontra.
#   Espera até PRUMO_PENDENTES_TRINCO_ESPERA segundos (30 por omissão). Desistir é exit 4, stdout vazio e uma linha em stderr:
#   nunca `0` itens, que quem chama leria como «não há pendentes».
set -uo pipefail

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/pendentes-scan.sh"

uso() { echo "uso: pendentes-ledger.sh {path|append|read|merge|state|grupo} --cwd <dir> [--write] [--id <id>]" >&2; exit 2; }
[ $# -ge 1 ] || uso
CMD="$1"; shift
CWD="" WRITE=0 ID=""
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) [ $# -ge 2 ] || uso; CWD="$2"; shift 2 ;;
    --write) WRITE=1; shift ;;
    --id) [ $# -ge 2 ] || uso; ID="$2"; shift 2 ;;
    *) uso ;;
  esac
done
case "$CMD" in path|append|read|merge|state|grupo) ;; *) uso ;; esac
[ -z "$ID" ] || [ "$CMD" = grupo ] || uso
[ "$CMD" != grupo ] || [ -n "$ID" ] || uso
[ "$WRITE" = 0 ] || [ "$CMD" = state ] || uso
[ -n "$CWD" ] || uso
command -v python3 >/dev/null 2>&1 || { echo "pendentes-ledger: python3 não encontrado no PATH" >&2; exit 3; }

if [ -d "$CWD" ]; then CWD="$(cd "$CWD" && pwd -P)"; fi
CWD="${CWD%/}"
NOME="$(basename "${CWD:-/}" | sed 's/[^A-Za-z0-9._-]/-/g')"
[ -n "$NOME" ] && [ "$NOME" != "/" ] || NOME="raiz"
SHA12="$(printf '%s' "$CWD" | shasum -a 256 | cut -c1-12)"
LEDGER="$HOME/.prumo/pendentes/$NOME-$SHA12.md"

if [ "$CMD" = path ]; then printf '%s\n' "$LEDGER"; exit 0; fi

TRINCO="$LEDGER.trinco"; TENHO_TRINCO=0
# Só remove o trinco se ainda for o nosso (o pid lá dentro é o deste processo): um trinco quebrado por engano e recriado
# por outro processo não pode ser apagado por nós à saída.
liberta_trinco() {
  if [ "$TENHO_TRINCO" = 1 ]; then
    TENHO_TRINCO=0
    [ "$(cat "$TRINCO/pid" 2>/dev/null)" != "$$" ] || rm -rf "$TRINCO"
  fi
}
# Quebrar um trinco lê o dono SEM lhe tocar; só se o dono morreu (ou o trinco é velho demais para ser verdade) é que se
# move para um nome único (mv sobre um nome que já não existe: só um dos concorrentes o apanha) e se apaga. Nunca se
# devolve: devolver sobre um `$TRINCO` entretanto recriado aninhava-se lá dentro e deixava dois donos. Duas TOCTOU
# aceites: o dono morrer entre a leitura e o mv move o trinco de um morto (o objectivo); se, nesse intervalo, outro processo
# ganhar a quebra e o mkdir, o mv atrasado leva o trinco desse novo dono, que NÃO desiste nem dá por isso: perde a exclusão
# sem o saber, e um terceiro pode tomar o trinco (dois donos). A janela é de microssegundos; o dano fica contido porque
# o liberta_trinco só apaga o trinco se o pid lá dentro for o nosso.
desfaz_trinco_velho() {
  local velho="$TRINCO.velho.$$"
  mv "$TRINCO" "$velho" 2>/dev/null && rm -rf "$velho"
}
pede_trinco() {
  local espera="${PRUMO_PENDENTES_TRINCO_ESPERA:-30}" n=0 dono v
  case "$espera" in ''|*[!0-9]*) espera=30 ;; esac
  trap liberta_trinco EXIT
  trap 'exit 143' TERM; trap 'exit 130' INT; trap 'exit 129' HUP
  while :; do
    if mkdir "$TRINCO" 2>/dev/null; then
      TENHO_TRINCO=1; printf '%s\n' "$$" > "$TRINCO/pid"
      for v in "$TRINCO".velho.*; do [ ! -e "$v" ] || rm -rf "$v"; done
      return 0
    fi
    dono="$(cat "$TRINCO/pid" 2>/dev/null)"
    if [ -n "$dono" ]; then
      # Dono morto: quebra. Dono vivo: respeita-se, salvo se o trinco tem mais de 10 minutos (pid reutilizado por um
      # processo alheio; sem este limite a captura pararia, em silêncio, enquanto esse processo vivesse). Um append
      # legítimo que dure mais de 10 minutos perderia o trinco: está muito acima dos ~11 s medidos em 107 ids.
      if ! kill -0 "$dono" 2>/dev/null || [ -n "$(find "$TRINCO" -maxdepth 0 -mmin +10 2>/dev/null)" ]; then
        desfaz_trinco_velho
      fi
    elif [ -n "$(find "$TRINCO" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
      desfaz_trinco_velho
    fi
    n=$((n+1))
    if [ "$n" -ge $((espera * 10)) ]; then
      echo "pendentes-ledger: outro processo tem o trinco $TRINCO; nada foi escrito (exit 4)" >&2; exit 4
    fi
    sleep 0.1
  done
}
# Os três tomam o trinco sempre, antes de qualquer `[ -f "$LEDGER" ]`: decidir «há ledger?» fora do trinco deixava um
# append concorrente criá-lo entre essa verificação e a da linha `if [ ! -f ... ]` abaixo, e o merge/state --write
# reescrevia sem exclusão. Sem ledger continua a ser exit 1 (sem concorrência o trinco é instantâneo).
if [ "$CMD" = append ] || [ "$CMD" = merge ] || { [ "$CMD" = state ] && [ "$WRITE" = 1 ]; }; then
  mkdir -p "$(dirname "$LEDGER")"; pede_trinco
fi

# read e merge: o ficheiro é tratado como bytes separados por \n e só as linhas de cabeçalho/metadados de um item
# são decodificadas; o resto atravessa intacto.
IFS= read -r -d '' PY_LEDGER <<'PYEOF'
import sys, re, os, shutil, unicodedata, datetime
modo, ledger = sys.argv[1], os.path.realpath(sys.argv[2])
ESTADOS = ("por-triar", "aberto", "resolvido", "descartado", "caducado", "promovido")
INLINE = ("estado", "classe", "confiança")
EXTRA = ("prova", "razão", "prazo", "porquê", "predicado", "prova-anterior", "razão-anterior", "destino", "destino-anterior", "assunto", "grupo")
CONF = ("alta", "média", "baixa", "—")
CAB = re.compile(rb"^### (p-[0-9a-f]{6}) \xc2\xb7 ")
INI = re.compile(rb"^### p-[0-9a-f]{6}(?: |$)")

def dec(b): return b.decode("utf-8", "surrogateescape")
def enc(t): return t.encode("utf-8", "surrogateescape")

def limpa(t):
    t = "".join(" " if unicodedata.category(c) in ("Zl", "Zp") or c == "\t" else c
                for c in t if unicodedata.category(c) not in ("Cc", "Cf") or c == "\t")
    return " ".join(t.split())

def itens(linhas):
    """[(inicio, fim)] de cada item `### p-…`; o item acaba na linha antes do próximo `### ` ou no fim."""
    r, i = [], 0
    while i < len(linhas):
        if INI.match(linhas[i]):
            j = i + 1
            while j < len(linhas) and not linhas[j].startswith(b"### "):
                j += 1
            r.append((i, j)); i = j
        else:
            i += 1
    return r

def meta(linhas, i, j):
    """índice da linha `- estado:` antes de `- bloco:` (o corpo é sempre `> `), ou None."""
    for k in range(i + 1, j):
        if linhas[k].startswith(b"- estado: "): return k
        if linhas[k].startswith(b"- bloco:"): return None
    return None

def campos(texto):
    d = {}
    for seg in texto[2:].split(" · "):
        if ": " in seg:
            k, v = seg.split(": ", 1); d.setdefault(k, v)
    return d

dados = open(ledger, "rb").read()
linhas = dados.split(b"\n")

# ---- state
BLOCO_INI, BLOCO_FIM = b"<!-- estado-varredura", b"-->"

def blocos(linhas):
    """([(inicio, fim_exclusivo)], bem_formado): blocos `<!-- estado-varredura` ... `-->`; um sem fecho torna tudo mal formado."""
    r, i = [], 0
    while i < len(linhas):
        if linhas[i] == BLOCO_INI:
            j = i + 1
            while j < len(linhas) and linhas[j] != BLOCO_FIM: j += 1
            if j >= len(linhas): return r, False
            r.append((i, j + 1)); i = j + 1
        else:
            i += 1
    return r, True

HEX = re.compile(r"[0-9a-f]+")
def linha_estado(t):
    p = t.split("\t")
    if len(p) != 5: return None
    sid, n, b, h, f = p
    if not re.fullmatch(r"[A-Za-z0-9._-]+", sid): return None
    if not (re.fullmatch(r"[0-9]+", n) and re.fullmatch(r"[0-9]+", b)): return None
    if not (HEX.fullmatch(h) and HEX.fullmatch(f)): return None
    return sid, p

def estado_actual(linhas):
    bl, bem = blocos(linhas)
    if not bem or len(bl) != 1:
        if bl or not bem:
            print("pendentes-ledger: bloco de estado partido ou duplicado: ignorado (a próxima varredura é completa)", file=sys.stderr)
        return {}, bem, bl
    d = {}
    for l in linhas[bl[0][0] + 1:bl[0][1] - 1]:
        r = linha_estado(dec(l))
        if r is None: continue
        if r[0] in d: return {}, bem, bl
        d[r[0]] = r[1]
    return d, bem, bl

if modo in ("state", "state-write"):
    d, bem, bl = estado_actual(linhas)
    if modo == "state":
        for sid in d: print("\t".join(d[sid]))
        sys.exit(0)
    if not bem:
        print("pendentes-ledger: state recusado: bloco de estado sem fecho `-->` (nada foi escrito)", file=sys.stderr); sys.exit(2)
    novo = {}
    for n, l in enumerate(sys.stdin.read().split("\n"), 1):
        if not l.strip(): continue
        r = linha_estado(l)
        if r is None:
            print("pendentes-ledger: state recusado: linha %d não é sessao·n·bytes·hash·filtro (nada foi escrito)" % n, file=sys.stderr); sys.exit(2)
        novo[r[0]] = r[1]
    if not novo: sys.exit(0)
    d.update(novo)
    corpo = list(linhas)
    if corpo and corpo[-1] == b"": corpo.pop()
    for i, j in reversed(bl): del corpo[i:j]
    corpo += [BLOCO_INI] + [enc("\t".join(v)) for v in d.values()] + [BLOCO_FIM]
    tmp = ledger + ".novo"
    with open(tmp, "wb") as fh: fh.write(b"\n".join(corpo) + b"\n")
    shutil.copymode(ledger, tmp)
    os.replace(tmp, ledger)
    sys.exit(0)

if modo == "read":
    for i, j in itens(linhas):
        m = CAB.match(linhas[i]); k = meta(linhas, i, j)
        if not m or k is None:
            print("pendentes-ledger: item malformado na linha %d (%s): ignorado" % (i + 1, dec(linhas[i])[:60]), file=sys.stderr)
            continue
        f = campos(dec(linhas[k]))
        titulo = dec(linhas[i][m.end():]).replace("\t", " ")
        print("\t".join([dec(m.group(1)), f.get("estado", "—"), f.get("classe", "—"), f.get("confiança", "—"), titulo]))
    for n, l in enumerate(linhas):
        if l.startswith(b"### ") and not INI.match(l):
            print("pendentes-ledger: cabeçalho que não é item na linha %d: ignorado" % (n + 1), file=sys.stderr)
    sys.exit(0)

def extra_de(item, k, campo):
    """valor da linha `- campo: valor` entre os metadados e `- bloco:`, ou None."""
    rot = enc("- %s: " % campo)
    for x in range(k + 1, len(item)):
        if item[x].startswith(b"- bloco:"): break
        if item[x].startswith(rot): return dec(item[x][len(rot):])
    return None

if modo == "grupo":
    alvo = sys.argv[3]
    todos = {}
    for i, j in itens(linhas):
        m = CAB.match(linhas[i]); k = meta(linhas, i, j)
        if not m or k is None: continue
        todos.setdefault(dec(m.group(1)), []).append(linhas[i:j])
    if alvo not in todos or len(todos[alvo]) != 1:
        print("pendentes-ledger: grupo: id %s não existe (ou aparece mais de uma vez) no ledger" % alvo, file=sys.stderr); sys.exit(2)
    def cada(id_):
        item = todos[id_][0]; k = meta(item, 0, len(item))
        return item, k
    item, k = cada(alvo)
    cabeca = extra_de(item, k, "grupo") or alvo
    if cabeca not in todos or len(todos[cabeca]) != 1:
        print("pendentes-ledger: grupo: a cabeça %s de %s não existe no ledger" % (cabeca, alvo), file=sys.stderr); sys.exit(2)
    membros = [cabeca]
    for id_ in todos:
        if id_ == cabeca or len(todos[id_]) != 1: continue
        it, kk = cada(id_)
        if extra_de(it, kk, "grupo") == cabeca: membros.append(id_)
    for id_ in membros:
        it, kk = cada(id_)
        f = campos(dec(it[kk]))
        v = lambda c: (extra_de(it, kk, c) or "").replace("\t", " ") or "—"
        print("\t".join([id_, "cabeça" if id_ == cabeca else "membro", f.get("estado", "—"), v("assunto"), v("destino"), v("origem")]))
    sys.exit(0)

# ---- merge
def recusa(msg):
    print("pendentes-ledger: merge recusado: " + msg + " (nada foi escrito)", file=sys.stderr); sys.exit(2)

pedido = {}   # id -> {campo: valor}, ordem de chegada
for n, l in enumerate(sys.stdin.read().split("\n"), 1):
    if not l.strip(): continue
    p = l.split("\t", 2)
    if len(p) != 3: recusa("linha %d não é id<TAB>campo<TAB>valor" % n)
    id_, campo, valor = p[0].strip(), p[1].strip(), limpa(p[2])
    if not re.fullmatch(r"p-[0-9a-f]{6}", id_): recusa("linha %d: id inválido '%s'" % (n, id_))
    if campo not in INLINE + EXTRA: recusa("linha %d: campo desconhecido ou não alterável '%s'" % (n, campo))
    if campo in INLINE:
        if not valor: recusa("linha %d: %s vazio (%s)" % (n, campo, id_))
        if " · " in valor: recusa("linha %d: %s contém o separador" % (n, campo))
    if campo == "estado":
        if valor == "indeterminado": recusa("%s: `indeterminado` é resultado de uma corrida, não estado do ledger" % id_)
        if valor not in ESTADOS: recusa("%s: estado inválido '%s'" % (id_, valor))
    if campo == "confiança" and valor not in CONF: recusa("%s: confiança inválida '%s'" % (id_, valor))
    if campo == "grupo" and valor and not re.fullmatch(r"p-[0-9a-f]{6}", valor):
        recusa("linha %d: grupo de %s tem de ser o id `p-xxxxxx` da cabeça do grupo (ou vazio para sair do grupo)" % (n, id_))
    if campo == "predicado" and valor:
        m = re.fullmatch(r"meaning=(?:open-on-success|open-on-failure); cmd=(\S.*)", valor)
        if not m: recusa("linha %d: predicado de %s não tem a forma `meaning=<open-on-success|open-on-failure>; cmd=<comando>`" % (n, id_))
        cmd = m.group(1)
        mc = next((x for x in (";", "&", "|", ">", "<", "`", "$", "\n", "\r") if x in cmd), None)
        if mc is None: mc = next((t for t in cmd.split() if t.startswith("~")), None)
        if mc is not None: recusa("linha %d: predicado de %s com metacarácter de shell (%r) em cmd=: o texto é corrido na linha de comando, e `; & | > < ` $ ~` não são argumentos" % (n, id_, mc))
    pedido.setdefault(id_, {})[campo] = valor

pos = {}
for i, j in itens(linhas):
    m = CAB.match(linhas[i])
    if m: pos.setdefault(dec(m.group(1)), []).append((i, j))
hoje = datetime.date.today().isoformat()
# grupo: a cabeça existe, não é o próprio item e não é, ela mesma, membro de outro grupo (sem cadeias).
grupo_final = {}
for id_, ps in pos.items():
    if len(ps) != 1: continue
    i, j = ps[0]; k = meta(linhas, i, j)
    if k is None: continue
    g = extra_de(linhas[i:j], k - i, "grupo")
    if g: grupo_final[id_] = g
for id_, ch in pedido.items():
    if "grupo" in ch:
        if ch["grupo"]: grupo_final[id_] = ch["grupo"]
        else: grupo_final.pop(id_, None)
for id_, ch in pedido.items():
    g = ch.get("grupo")
    if not g: continue
    if g == id_: recusa("%s: grupo aponta para o próprio item" % id_)
    if g not in pos: recusa("%s: a cabeça do grupo %s não existe no ledger" % (id_, g))
for id_, g in grupo_final.items():
    if g in grupo_final and (id_ in pedido or g in pedido): recusa("%s: a cabeça %s é membro do grupo %s; os grupos não encadeiam" % (id_, g, grupo_final[g]))
subst = {}    # inicio -> (fim, novas linhas)
for id_, ch in pedido.items():
    if id_ not in pos: recusa("id %s não existe no ledger" % id_)
    if len(pos[id_]) != 1: recusa("id %s aparece em %d itens" % (id_, len(pos[id_])))
    i, j = pos[id_][0]; k = meta(linhas, i, j)
    if k is None: recusa("item %s sem linha de metadados" % id_)
    item = linhas[i:j]; k -= i
    f = campos(dec(item[k])); antes = f.get("estado")
    segs = dec(item[k]).split(" · ")
    for campo in INLINE:
        if campo not in ch: continue
        rot = "- estado: " if campo == "estado" else campo + ": "
        for s in range(len(segs)):
            if segs[s].startswith(rot):
                if segs[s] != rot + ch[campo]: segs[s] = rot + ch[campo]
                break
        else:
            segs.append(campo + ": " + ch[campo])
    item[k] = enc(" · ".join(segs))
    extra = dict((c, v) for c, v in ch.items() if c in EXTRA)
    reabre = ch.get("estado") == "aberto" and antes in ("resolvido", "descartado", "promovido")
    if reabre:
        extra["reaberto"] = hoje
    b = next((x for x in range(k + 1, len(item)) if item[x].startswith(b"- bloco:")), k + 1)
    if reabre or (ch.get("estado") == "aberto" and antes in ("caducado", "por-triar")):
        for velho, novo in (("prova", "prova-anterior"), ("razão", "razão-anterior"), ("destino", "destino-anterior")):
            rv, rn = enc("- %s: " % velho), enc("- %s: " % novo)
            if any(item[x].startswith(rv) for x in range(k + 1, b)):
                for x in range(b - 1, k, -1):
                    if item[x].startswith(rn): del item[x]; b -= 1
                for x in range(k + 1, b):
                    if item[x].startswith(rv): item[x] = rn + item[x][len(rv):]
    for campo, valor in extra.items():
        rot = enc("- %s: " % campo)
        for x in range(k + 1, b):
            if item[x].startswith(rot):
                if valor: item[x] = rot + enc(valor)
                else: del item[x]; b -= 1
                break
        else:
            if valor: item.insert(b, rot + enc(valor)); b += 1
    f = campos(dec(item[k]))
    tem = lambda c: any(l.startswith(enc("- %s: " % c)) and l[len(c) + 4:].strip() for l in item[k + 1:b])
    if f.get("estado") == "resolvido" and not tem("prova"): recusa("%s: `resolvido` sem `prova` registada; escreve-a numa linha `- prova: <texto>` no item, ou envia-a no mesmo lote (id<TAB>prova<TAB>texto)" % id_)
    if f.get("estado") == "descartado" and not tem("razão"): recusa("%s: `descartado` sem `razão` registada; escreve-a numa linha `- razão: <texto>` no item (prosa solta não conta), ou envia-a no mesmo lote (id<TAB>razão<TAB>texto)" % id_)
    if f.get("estado") == "caducado" and not tem("prazo"): recusa("%s: `caducado` sem `prazo` registado; escreve-o numa linha `- prazo: <data>` no item (prosa solta não conta), ou envia-o no mesmo lote (id<TAB>prazo<TAB>data)" % id_)
    if f.get("estado") == "promovido" and not tem("destino"): recusa("%s: `promovido` sem `destino` registado; escreve-o numa linha `- destino: <ficheiro e entrada>` no item (prosa solta não conta), ou envia-o no mesmo lote (id<TAB>destino<TAB>texto)" % id_)
    if item != linhas[i:j]: subst[i] = (j, item)

if not subst:
    print(0); sys.exit(0)
saida = []; i = 0
while i < len(linhas):
    if i in subst:
        j, novo = subst[i]; saida.extend(novo); i = j
    else:
        saida.append(linhas[i]); i += 1
shutil.copy2(ledger, ledger + ".anterior")
tmp = ledger + ".novo"
with open(tmp, "wb") as fh: fh.write(b"\n".join(saida))
shutil.copymode(ledger, tmp)
os.replace(tmp, ledger)
print(len(subst))
PYEOF

if [ "$CMD" = read ] || [ "$CMD" = merge ] || [ "$CMD" = state ] || [ "$CMD" = grupo ]; then
  MODO="$CMD"; [ "$WRITE" = 1 ] && MODO=state-write
  if [ ! -f "$LEDGER" ]; then
    if [ "$CMD" = read ] || [ "$MODO" = state ]; then echo "pendentes-ledger: sem ledger em $LEDGER" >&2; exit 0; fi
    echo "pendentes-ledger: sem ledger em $LEDGER" >&2; exit 1
  fi
  python3 -I -c "$PY_LEDGER" "$MODO" "$LEDGER" "$ID"
  exit $?
fi

# Uma linha por segmento do bloco (separador " ⏎ "), sem Cc nem Cf (RLO, espaço de largura zero, ...) e com
# separadores tratados como espaço: o ledger é lido por pessoas.
IFS= read -r -d '' PY_LIMPA <<'PYEOF'
import sys, unicodedata
def limpa(t):
    t = "".join(" " if unicodedata.category(c) in ("Zl", "Zp") or c == "\t" else c
                for c in t if unicodedata.category(c) not in ("Cc", "Cf") or c == "\t")
    return " ".join(t.split())
t = sys.stdin.read().replace("\n", " ⏎ ")
sys.stdout.write("\n".join(limpa(x) for x in t.split(" ⏎ ")) + "\n")
PYEOF

mkdir -p "$(dirname "$LEDGER")"
if [ ! -e "$LEDGER" ]; then
  {
    printf '# Pendentes — %s\n\n' "$CWD"
    printf '> Mudar o campo `estado` à mão é respeitado (incluindo `descartado`, com a razão numa linha `- razão: <texto>` no item; a prova de `resolvido` vai em `- prova: <texto>`; o destino de `promovido` vai em `- destino: <texto>`).\n'
    printf '> Apagar um bloco não o recupera: a varredura incremental já viu essa sessão. Para forçar nova varredura, apaga o bloco `<!-- estado-varredura -->` no fim do ficheiro.\n\n'
  } > "$LEDGER"
fi
[ -z "$(tail -c1 "$LEDGER")" ] || printf '\n' >> "$LEDGER"

# Cabeçalho de um ledger já existente: a frase antiga («Apagar um bloco faz o item voltar…») era falsa e é
# substituída, só essa linha e só no cabeçalho (antes do primeiro `### `); o resto do ficheiro fica byte a byte igual.
python3 -I - "$LEDGER" <<'PYEOF'
import sys, os
p = sys.argv[1]
velha = "> Apagar um bloco faz o item voltar na corrida seguinte, como novo: o ledger é a memória.".encode()
nova = "> Apagar um bloco não o recupera: a varredura incremental já viu essa sessão. Para forçar nova varredura, apaga o bloco `<!-- estado-varredura -->` no fim do ficheiro.".encode()
b = open(p, "rb").read()
L = b.split(b"\n")
fim = next((i for i, l in enumerate(L) if l.startswith(b"### ")), len(L))
alvo = [i for i in range(fim) if L[i] == velha]
if alvo:
    for i in alvo: L[i] = nova
    tmp = p + ".novo"
    open(tmp, "wb").write(b"\n".join(L))
    os.chmod(tmp, os.stat(p).st_mode & 0o7777)
    os.replace(tmp, p)
PYEOF

IFS= read -r -d '' PY_DECODE <<'PYEOF'
import sys, base64
sys.stdout.buffer.write(base64.b64decode(sys.stdin.read(), validate=True))
PYEOF

# Título: primeira linha, cortada às 80 letras numa fronteira de palavra, com reticências.
IFS= read -r -d '' PY_TITULO <<'PYEOF'
import sys
t = sys.stdin.read().split("\n", 1)[0]
if len(t) > 80:
    corte = t[:80]
    if t[80] != " " and " " in corte:
        corte = corte.rsplit(" ", 1)[0]
    t = corte.rstrip(" ,;:.-") + "…"
sys.stdout.write(t)
PYEOF

# id -> chave completa, lida da linha de metadados; itens antigos sem `chave:` ficam com chave vazia.
EXISTENTES="$(awk '/^### p-[0-9a-f]{6}/ { id=substr($2,1,8); if (id ~ /^p-[0-9a-f]{6}$/) { cur=id; print id " " } next }
  /^- estado:/ && cur != "" { if (match($0, /chave: [0-9a-f]+/)) print cur " " substr($0, RSTART+7, RLENGTH-7); cur="" }' "$LEDGER")"
N=0 RECUSADAS=0
TAB="$(printf '\t')"
ENTRADA="$(sort -s -t "$TAB" -k2,2)"
while IFS="$TAB" read -r sessao data papel b64; do
  [ -n "${sessao}${data}${papel}${b64}" ] || continue
  if [ -z "${b64:-}" ]; then
    echo "pendentes-ledger: linha recusada (sessão '$sessao'): sem bloco" >&2; RECUSADAS=$((RECUSADAS+1)); continue
  fi
  if ! bloco="$(printf '%s' "$b64" | python3 -I -c "$PY_DECODE" 2>/dev/null)" || [ -z "$bloco" ]; then
    echo "pendentes-ledger: linha recusada (sessão '$sessao'): base64 inválido ou bloco vazio" >&2; RECUSADAS=$((RECUSADAS+1)); continue
  fi
  chave="$(printf '%s' "$bloco" | bloco_chave)"
  id="p-${chave:0:6}"
  if grep -q "^$id " <<<"$EXISTENTES"; then
    antiga="$(grep "^$id ." <<<"$EXISTENTES" | head -1 | cut -d' ' -f2)"
    if [ -n "$antiga" ] && [ "$antiga" != "${chave:0:16}" ]; then
      echo "pendentes-ledger: colisão de id $id (sessão '$sessao'): outro bloco já usa este id; pendência NÃO registada" >&2
      RECUSADAS=$((RECUSADAS+1))
    fi
    continue
  fi
  limpo="$(printf '%s' "$bloco" | python3 -I -c "$PY_LIMPA")"
  titulo="$(printf '%s\n' "$limpo" | python3 -I -c "$PY_TITULO")"
  sessao_l="$(printf '%s' "$sessao" | tr -cd 'A-Za-z0-9._-')"
  data_l="$(printf '%s' "$data" | tr -cd '0-9-')"
  papel_l="$(printf '%s' "$papel" | tr -cd '[:lower:]')"
  {
    printf '### %s · %s\n' "$id" "$titulo"
    printf -- '- estado: por-triar · classe: — · confiança: — · papel: %s · chave: %s\n' "${papel_l:-—}" "${chave:0:16}"
    printf -- '- origem: %s (%s) — 1 menção\n' "$sessao_l" "$data_l"
    printf -- '- bloco:\n'
    printf '%s\n' "$limpo" | sed 's/^/> /'
    printf '\n'
  } >> "$LEDGER"
  EXISTENTES="$EXISTENTES
$id ${chave:0:16}"
  N=$((N+1))
done <<LINHAS
$ENTRADA
LINHAS
printf '%s\n' "$N"
if [ "$RECUSADAS" != 0 ]; then
  echo "pendentes-ledger: $RECUSADAS linha(s) recusada(s); ver acima" >&2
  exit 1
fi
