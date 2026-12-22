#!/bin/bash
# Roda a janela num Lightroom de mentira (precisa da pasta testes/, que fica fora do Git: tem dados de clientes). Depois: python3 reg.py compara o motor-antigo com o compilado agora.
cd "$(dirname "$0")"; export PWD; cc -o luarun luarun.c || exit 1; cp ~/Library/Fonts/Jost.ttf . 2>/dev/null
for c in c1 c2 c3 c4 c5; do python3 prep.py >/dev/null; AURI_SUPPORT_DIR="$PWD/sup" ./luarun "$PWD/$c.lua" >$c.log 2>&1; echo "$c: $(tail -1 $c.log)"; grep FALHOU $c.log; done
echo "Telas: abrir c1.html e c2.html"
