Name:       harbour-pod8020
Summary:    Podcast player for keypad Sailfish phones (Commodore Callback 8020)
Version:    0.1.2
Release:    1
License:    MIT
BuildArch:  noarch
URL:        https://github.com/TECH4NEWBS-STORE/pod8020
Source0:    %{name}-%{version}.tar.gz
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   libsailfishapp-launcher
Requires:   pyotherside-qml-plugin-python3-qt5
Requires:   qt5-qtdeclarative-import-multimedia

# Keep the package readable by Sailfish's older rpm.
%define _binary_payload w9.gzdio
%define _source_payload w9.gzdio
%define _build_id_links none
%global debug_package %{nil}
%global __brp_mangle_shebangs %{nil}
%global __python %{nil}
%global __os_install_post %{nil}

%description
Pod8020 finds, subscribes to, streams and downloads podcasts. Built for the
Commodore Callback 8020: 480x640 portrait screen, D-pad navigation, number-key
shortcuts, resume positions, Up Next queue, speed and sleep timer.

%prep
%setup -q

%build

%install
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -r qml python %{buildroot}%{_datadir}/%{name}/
install -D -m 644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
for s in 86 108 128 172 256; do
  install -D -m 644 icons/$s.png %{buildroot}%{_datadir}/icons/hicolor/${s}x${s}/apps/%{name}.png
done

%files
%defattr(-,root,root,-)
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png

%changelog
* Wed Dec 16 2026 Pod8020 - 0.1.2-1
- Now Playing: bigger artwork, layout centred on screen
- New Sailfish-style launcher icon (microphone)

* Wed Dec 16 2026 Pod8020 - 0.1.1-1
- Search starts with the D-pad centre key and also runs as you type
- Standard Sailfish look inside the app (retro style kept for the icon)

* Wed Dec 16 2026 Pod8020 - 0.1.0-1
- First test build for the Commodore Callback 8020
