#!/bin/sh
# Builds the noarch RPM. Run on the host: ./build.sh  (uses podman)
set -e
cd "$(dirname "$0")"
if [ -z "$IN_BUILD" ]; then
  podman image exists pod8020-build || podman build -t pod8020-build -f Containerfile .
  exec podman run --rm -e IN_BUILD=1 -v "$PWD":/src:Z pod8020-build sh /src/build.sh
fi
V=0.1.10
W=/tmp/rpmbuild
rm -rf $W /tmp/harbour-pod8020-$V
mkdir -p $W/SOURCES /tmp/harbour-pod8020-$V
python3 /src/tools/make_icon.py /tmp/harbour-pod8020-$V >/dev/null
cp -r /src/qml /src/python /src/harbour-pod8020.desktop /tmp/harbour-pod8020-$V/
find /tmp/harbour-pod8020-$V -name '__pycache__' -prune -exec rm -rf {} +
rm -rf /tmp/harbour-pod8020-$V/logo-preview.png /tmp/harbour-pod8020-$V/qml/images
tar -C /tmp -czf $W/SOURCES/harbour-pod8020-$V.tar.gz harbour-pod8020-$V
rpmbuild --define "_topdir $W" -bb /src/rpm/harbour-pod8020.spec
mkdir -p /src/dist
cp $W/RPMS/noarch/*.rpm /src/dist/
echo "built: $(ls /src/dist)"
