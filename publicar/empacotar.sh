#!/bin/bash
# Monta os dois arquivos de todo release, em Compilado/release:
#   Auri-Edits.zip        para quem vai usar: o instalador e as instruções
#   AuriEdits-plugin.zip  só o plugin, para quem instala à mão
# Os nomes nunca mudam: o Leia-me e o aviso de atualização apontam para releases/latest/download/<nome>.
# uso: publicar/empacotar.sh   (compila antes). Depois: gh release create vX.Y.Z com os dois arquivos.
set -eo pipefail
cd "$(dirname "$0")/.."
SEM_FINDER=1 "./Compilar Auri Edits.command" | tail -3
P=Compilado/AuriEdits.lrplugin; SAI="$PWD/Compilado/release"
V="$("$P/bin/auri-engine" version | awk '{print $2}')"
INFO="$(sed -nE 's/.*VERSION = \{ major = ([0-9]+), minor = ([0-9]+), revision = ([0-9]+).*/\1.\2.\3/p' "$P/Info.lua")"
[ "$V" = "$INFO" ] || { echo "Versões diferentes: motor $V, Info.lua $INFO"; exit 1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
rm -rf "$SAI"; mkdir -p "$SAI" "$T/raiz" "$T/Auri Edits"

ditto --norsrc --noextattr "$P" "$T/raiz/AuriEdits.lrplugin"
# O instalador põe o plugin na pasta que o Lightroom Classic lê sozinho ao abrir. Só para a pessoa logada, sem senha de administrador.
pkgbuild --quiet --root "$T/raiz" --identifier com.auri.edits.instalador --version "$V" --scripts publicar/scripts \
  --install-location "/Library/Application Support/Adobe/Lightroom/Modules" "$T/plugin.pkg"
sed "s/VERSAO/$V/g" publicar/instalador.xml > "$T/instalador.xml"
productbuild --quiet --distribution "$T/instalador.xml" --resources publicar/telas --package-path "$T" "$T/Auri Edits/Instalar Auri Edits.pkg"
cp publicar/COMO-INSTALAR.txt "$T/Auri Edits/COMO INSTALAR.txt"; cp publicar/HOW-TO-INSTALL.txt "$T/Auri Edits/HOW TO INSTALL.txt"
(cd "$T" && ditto -c -k --norsrc --noextattr --keepParent "Auri Edits" "$SAI/Auri-Edits.zip")
ditto -c -k --norsrc --noextattr --keepParent "$T/raiz/AuriEdits.lrplugin" "$SAI/AuriEdits-plugin.zip"
ls -lh "$SAI"; echo "Pronto: $V"
