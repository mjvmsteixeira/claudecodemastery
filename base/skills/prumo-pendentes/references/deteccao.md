# Detecção de blocos de pendência

Fonte única dos padrões. `base/lib/pendentes-scan.sh` lê os blocos de código `padroes` e `ruido`
deste ficheiro; alterar um padrão aqui altera o scan. A skill e o script não têm cópias.

## Unidade de extracção: o bloco

A marca de pendência está no cabeçalho; o item está nas linhas seguintes (G1). A unidade é o
**bloco**, nunca a frase: a **janela de 12 linhas não vazias** a começar na primeira linha que
casa com um padrão. Um bloco por mensagem: o primeiro que casar. Mensagem sem casamento não
produz bloco.

## Padrões

Expressões regulares Python (`re`), aplicadas linha a linha, sem distinção de maiúsculas.
Uma por linha; linhas vazias e iniciadas por `#` são ignoradas.
Recall alto, precisão pela triagem (§8.3 do spec): um falso positivo custa uma linha
descartada; apertar o detector perde o que só aparece como nota lateral.

```padroes
# fica/ficou + estado ("ficou em aberto", "fica por decidir", "fica para depois"); "por baixo/cima/trás/dentro/fora" é uso espacial
\b(?:fica|ficou|ficam|ficaram)\s+(?:em aberto|por\s+(?!baixo\b|cima\b|trás\b|dentro\b|fora\b)\w+|para\s+(?:depois|mais tarde|a fase|uma sessão|a próxima|amanhã))
# "o que fica/falta" (a pergunta "o que falta?" ou "status? o que falta" no fim da linha não conta; "o que ficou feito/resolvido/fechado/entregue/implementado/concluído/pronto" é lista do que está PRONTO)
\bo que (?:fica|ficou|falta)\b(?!\s*(?:\?|$|(?:feito|resolvido|fechado|entregue|implementado|concluído|pronto)\b))
# "fica pendente" só no início de frase; a meio é descrição técnica ("o pedido fica pendente na fila")
(?:^|[.:;!?]\s+)[#*>\s-]*(?:ficam?|ficou|ficaram)\s+pendentes?\b
# "em aberto"
\bem aberto\b
# "falta decidir/fazer/..."
\bfaltam?\s+(?:decidir|fazer|validar|confirmar|só|ainda)\b
# compromisso não cumprido ("não fiz" sozinho dá ruído a mais; a oferta não cumprida apanha-se por "ofereci-te")
\bn[ãa]o (?:lhe |o |a |os |as )?(?:mexi|toquei)\b
\bofereci-te\b
# inglês
\b(?:left open|still open|remains? (?:open|pending|to be done)|to be decided|pending decision)\b
\bnot yet (?:done|decided|addressed)\b
\bwhat(?:'s| is) left\b
```

## Ruído de harness

Texto que o harness injecta e que o utilizador não escreveu. Formato: `tag: <nome>` remove o
elemento `<nome>…</nome>` da mensagem; `inicio: <texto>` descarta a mensagem inteira se
começar por esse texto.

```ruido
tag: task-notification
tag: local-command-stdout
tag: system-reminder
inicio: This session is being continued
inicio: Caveat: The messages below
```

## Neutralização

Antes de partir em linhas: `\r\n`, `\r`, U+2028, U+2029 e U+0085 viram quebra de linha; a
tabulação vira espaço; os restantes caracteres de controlo (ESC, `\b`…) são retirados. No bloco final as
quebras de linha são ` ⏎ `.

## Chave de bloco e dedupe

`bloco_chave` = sha256 dos primeiros 200 caracteres do bloco depois de retirados os
não-alfanuméricos (Unicode). Definida uma só vez, em `pendentes-scan.sh`; o id do item no
ledger usa a mesma função (`source` do script só define funções). Dois blocos com a mesma
chave dão uma linha: fica o primeiro.

## Classes (§8.3)

1. Decisão tua nunca respondida
2. Compromisso meu não cumprido
3. Trabalho adiado com data
4. Risco nomeado sem dono
5. Achado lateral não tratado

Fora: pergunta minha sem resposta antes do fecho.

## Saída

TSV de quatro colunas: `sessao` · `data_iso` (`AAAA-MM-DD`; `0000-00-00` se o timestamp
faltar) · `papel` (`user`/`assistant`) · `bloco_base64`.
