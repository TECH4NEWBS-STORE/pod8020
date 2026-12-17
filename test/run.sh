#!/bin/sh
# Headless UI test in a Qt 5.6 + PyOtherSide container (same Qt as Sailfish OS).
# Screenshots land in test/out/, the log in test/out/log.txt.
cd "$(dirname "$0")"
./prepare.sh
[ -f ca.pem ] || cp /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem ca.pem
mkdir -p out && rm -f out/*.png out/log.txt
podman run --rm -v "$PWD":/t:Z -v "$PWD/out":/out:Z -w /t \
  -e LANG=C.UTF-8 -e SSL_CERT_FILE=/t/ca.pem -e POD8020_DATA=/tmp/d -e POD8020_CACHE=/tmp/c -e POD8020_MUSIC=/tmp/m \
  localhost/pod8020-qt56 sh -c "dbus-uuidgen > /etc/machine-id; timeout ${T:-600} xvfb-run -a -s \"-screen 0 1024x768x24 +extension GLX +render\" stdbuf -oL -eL /usr/lib64/qt5/bin/qmltestrunner -import /t/stubs -input run.qml > /out/log.txt 2>&1; echo EXIT \$?"
