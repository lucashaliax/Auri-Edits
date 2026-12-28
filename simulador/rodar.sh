#!/bin/bash
# Roda a janela num Lightroom de mentira (precisa da pasta testes/, que fica fora do Git: tem dados de clientes).
# Cada teste corre na própria pasta (.rodadas/c1…), todos ao mesmo tempo. Depois: python3 reg.py compara o motor-antigo com o compilado agora.
# uso: ./rodar.sh          todos
#      ./rodar.sh c1 c6    só estes
cd "$(dirname "$0")"; AQUI="$PWD"; cc -o luarun luarun.c || exit 1
python3 textos.py | tail -1
um() {
  D="$AQUI/.rodadas/$1"; rm -rf "$D"; mkdir -p "$D"; cp *.lua prep.py luarun "$D/"; [ -f render.jpg ] && cp render.jpg "$D/"
  cd "$D"; export PWD; python3 prep.py >/dev/null; AURI_SUPPORT_DIR="$D/sup" ./luarun "$D/$1.lua" >"$AQUI/$1.log" 2>&1
  echo "$1: $(tail -1 "$AQUI/$1.log")"; grep FALHOU "$AQUI/$1.log"
}
for c in ${@:-c1 c2 c3 c4 c5 c6}; do um $c & done; wait
echo "Telas: abrir .rodadas/c1/c1.html, c2 e c6"
