#!/bin/bash
# Gera as imagens da janela (plugin/AuriEdits.lrplugin/img). Rodar só quando mudar o desenho em telas.py.
set -eo pipefail
cd "$(dirname "$0")"
IMG=../AuriEdits.lrplugin/img
mkdir -p .gerado; rm -rf "$IMG"; mkdir -p "$IMG"
rm -f .gerado/_*.html
python3 telas.py .gerado
swiftc -swift-version 5 -o .gerado/gerar gerar.swift
.gerado/gerar "$PWD/.gerado" "$PWD/$IMG" | tee .gerado/medidas.txt
du -sh "$IMG"
