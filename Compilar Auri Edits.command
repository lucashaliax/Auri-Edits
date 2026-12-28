#!/bin/bash
# Compila o Auri Edits: o motor e o plugin do Lightroom (com o motor dentro).
# Dê dois cliques neste arquivo no Mac que tem o Xcode instalado.
# O resultado fica na pasta "Compilado". Se der erro, mande um print desta janela
# (ou o arquivo compilacao.log que fica nesta pasta).
set -e
set -o pipefail
cd "$(dirname "$0")"
RAIZ="$(pwd)"
LOG="$RAIZ/compilacao.log"
: > "$LOG"
# Arquivos temporários da compilação ficam fora do iCloud (são muitos e grandes).
CACHE="$HOME/Library/Caches/Auri Edits Build"
mkdir -p "$CACHE"

echo "== Auri Edits: compilando =="
echo
echo "1/2  Motor de análise"
cd "$RAIZ/engine"
if ! swift build -c release --scratch-path "$CACHE/engine" 2>&1 | tee -a "$LOG"; then
  echo; echo "Falhou a compilação do motor. Mande um print desta janela ou o arquivo compilacao.log."; exit 1
fi
MOTOR="$(swift build -c release --scratch-path "$CACHE/engine" --show-bin-path)/auri-engine"
VERSAO="$("$MOTOR" version | awk '{print $2}')"

echo
echo "2/2  Montando o plugin"
OUT="$RAIZ/Compilado"
rm -rf "$OUT/AuriEdits.lrplugin"
mkdir -p "$OUT"
mkdir -p "$RAIZ/plugin/AuriEdits.lrplugin/bin"
cp "$MOTOR" "$RAIZ/plugin/AuriEdits.lrplugin/bin/auri-engine"
cp -R "$RAIZ/plugin/AuriEdits.lrplugin" "$OUT/"; find "$OUT" -name .DS_Store -delete
codesign --force --sign - "$OUT/AuriEdits.lrplugin/bin/auri-engine" >/dev/null 2>&1 || true
codesign --force --sign - "$RAIZ/plugin/AuriEdits.lrplugin/bin/auri-engine" >/dev/null 2>&1 || true

echo
echo "Pronto: Auri Edits $VERSAO"
echo "  Plugin: $OUT/AuriEdits.lrplugin"
[ -n "$SEM_FINDER" ] || open "$OUT"
