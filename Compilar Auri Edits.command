#!/bin/bash
# Compila o Auri Edits completo: o app para Mac e o plugin do Lightroom (com o motor).
# Dê dois cliques neste arquivo no Mac que tem o Xcode instalado.
# O resultado fica na pasta "Compilado". Se der erro, mande um print desta janela
# (ou o arquivo compilacao.log que fica nesta pasta).
set -e
set -o pipefail
cd "$(dirname "$0")"
RAIZ="$(pwd)"
LOG="$RAIZ/compilacao.log"
: > "$LOG"

echo "== Auri Edits: compilando =="
echo
echo "1/3  Motor de análise"
cd "$RAIZ/engine"
if ! swift build -c release 2>&1 | tee -a "$LOG"; then
  echo; echo "Falhou a compilação do motor. Mande um print desta janela ou o arquivo compilacao.log."; exit 1
fi
MOTOR="$(swift build -c release --show-bin-path)/auri-engine"
VERSAO="$("$MOTOR" version | awk '{print $2}')"

echo
echo "2/3  App Auri Edits (a primeira vez leva alguns minutos)"
cd "$RAIZ/app"
if ! swift build -c release 2>&1 | tee -a "$LOG"; then
  echo; echo "Falhou a compilação do app. Mande um print desta janela ou o arquivo compilacao.log."; exit 1
fi
APPBIN="$(swift build -c release --show-bin-path)/AuriEditsApp"

echo
echo "3/3  Montando o app e o plugin"
OUT="$RAIZ/Compilado"
rm -rf "$OUT"
mkdir -p "$OUT"
APP="$OUT/Auri Edits.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp "$APPBIN" "$APP/Contents/MacOS/Auri Edits"
cp "$MOTOR" "$APP/Contents/Helpers/auri-engine"
sed "s/__VERSION__/$VERSAO/g" "$RAIZ/app/Packaging/Info.plist" > "$APP/Contents/Info.plist"
iconutil -c icns "$RAIZ/app/Packaging/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

# Plugin com o motor dentro (também atualiza a cópia na pasta plugin)
mkdir -p "$RAIZ/plugin/AuriEdits.lrplugin/bin"
cp "$MOTOR" "$RAIZ/plugin/AuriEdits.lrplugin/bin/auri-engine"
cp -R "$RAIZ/plugin/AuriEdits.lrplugin" "$OUT/"

codesign --force --sign - "$APP/Contents/Helpers/auri-engine" >/dev/null 2>&1 || true
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
codesign --force --sign - "$OUT/AuriEdits.lrplugin/bin/auri-engine" >/dev/null 2>&1 || true
codesign --force --sign - "$RAIZ/plugin/AuriEdits.lrplugin/bin/auri-engine" >/dev/null 2>&1 || true

echo
echo "Pronto: Auri Edits $VERSAO"
echo "  App:    $APP"
echo "  Plugin: $OUT/AuriEdits.lrplugin"
open "$OUT"
