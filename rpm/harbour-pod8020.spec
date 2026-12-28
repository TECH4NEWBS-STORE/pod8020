Name:       harbour-pod8020
Summary:    Podcast player for keypad Sailfish phones (Commodore Callback 8020)
Version:    0.1.11
Release:    1
License:    MIT
BuildArch:  noarch
URL:        https://github.com/TECH4NEWBS-STORE/pod8020
Source0:    %{name}-%{version}.tar.gz
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   libsailfishapp-launcher
Requires:   pyotherside-qml-plugin-python3-qt5
Requires:   qt5-qtdeclarative-import-multimedia
Requires:   libkeepalive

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
* Mon Dec 28 2026 Pod8020 - 0.1.11-1
- Up Next plays on: when an episode ends, the next queued episode starts

* Sat Dec 19 2026 Pod8020 - 0.1.10-1
- Streams start faster: the redirects in podcast links are followed ahead of time
- A streaming episode is saved in the background and carries on from that copy, so
  a cut or slow connection no longer stops it
- An episode that won't stream (some hosts that insert ads) is fetched whole first,
  then played
- The phone stays awake while a stream reconnects
- Settings: stream log

* Sat Dec 19 2026 Pod8020 - 0.1.6-1
- Back on the main screen closes the app

* Sat Dec 19 2026 Pod8020 - 0.1.5-1
- Fix install: the keep-awake module is in the package libkeepalive

* Sat Dec 19 2026 Pod8020 - 0.1.4-1
- Shorter name on the phone: "Podcasts" in the launcher, on the cover and in the app

* Thu Dec 17 2026 Pod8020 - 0.1.3-1
- Streams keep playing with the phone closed (device kept awake while streaming)
- Streams recover by themselves when the connection drops mid-episode
- Resuming a paused stream reopens the connection

* Wed Dec 16 2026 Pod8020 - 0.1.2-1
- Now Playing: bigger artwork, layout centred on screen
- New Sailfish-style launcher icon (microphone)

* Wed Dec 16 2026 Pod8020 - 0.1.1-1
- Search starts with the D-pad centre key and also runs as you type
- Standard Sailfish look inside the app (retro style kept for the icon)

* Wed Dec 16 2026 Pod8020 - 0.1.0-1
- First test build for the Commodore Callback 8020
