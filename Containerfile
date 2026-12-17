FROM registry.fedoraproject.org/fedora:40
RUN dnf -y install rpm-build python3-pillow && dnf clean all
