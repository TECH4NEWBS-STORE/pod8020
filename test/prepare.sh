#!/bin/sh
# Copies the app into test/app and swaps Silica-only bits for stub-friendly values.
set -e
cd "$(dirname "$0")"
rm -rf app && mkdir app && cp -r ../qml/. app/ && 
find app -name '*.qml' | while read f; do
  sed -i -e 's/PageStatus\.Active/2/g' -e 's/Orientation\.Portrait/1/g' \
         -e 's/TruncationMode\.Fade/1/g' -e 's/BusyIndicatorSize\.[A-Za-z]*/0/g' \
         -e '/EnterKey\./d' -e 's/FadeAnimation {}/NumberAnimation { duration: 150 }/g' "$f"
done
# PyBridge imports python from ../../python relative to components/
mkdir -p python && cp ../python/*.py python/
