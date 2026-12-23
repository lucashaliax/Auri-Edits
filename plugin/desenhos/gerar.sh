#!/bin/bash
# Gera as imagens da janela (plugin/AuriEdits.lrplugin/img). Rodar só quando mudar o desenho em telas.py.
set -e
cd "$(dirname "$0")"
IMG=../AuriEdits.lrplugin/img
mkdir -p .gerado; rm -rf "$IMG"; mkdir -p "$IMG"
python3 telas.py .gerado
sed -i '' 's#\.\./AuriEdits#../../AuriEdits#g' .gerado/_*.html
swiftc -swift-version 5 -o .gerado/gerar gerar.swift
.gerado/gerar "$PWD/.gerado" "$PWD/$IMG" | tee .gerado/medidas.txt
du -sh "$IMG"
