#!/bin/bash
# Gera as 4 imagens do Leia-me (divulgacao/*.png) com as telas de verdade do plugin. Precisa do simulador (pasta testes/) e do plugin em Compilado.
set -eo pipefail
cd "$(dirname "$0")"
../simulador/rodar.sh vitrine >/dev/null; grep -q 'ERROS	0' ../simulador/vitrine.log || { tail ../simulador/vitrine.log; exit 1; }
swiftc -swift-version 5 -suppress-warnings -o .foto foto.swift
python3 paginas.py
for n in 1 2 3 4; do ./.foto "$PWD/.pagina-$n.html" "$(cd .. && pwd)" 1600 1000 "$PWD/$n.png" 1; done
rm -f .pagina-*.html .foto; ls -lh *.png
