<p align="center"><img src="logo-preview.png" width="128" alt="Pod8020 logo"></p>

<h1 align="center">Pod8020</h1>

Podcast app for Sailfish OS, tuned for the Commodore Callback 8020 (480x640 screen, D-pad, keypad).
Search (Apple Podcasts directory or any RSS link), Top charts, subscribe, stream, download,
resume, Up Next queue, speed, sleep timer. Pure QML + Python (PyOtherSide), so the RPM is `noarch`.

<p>
  <img src="screenshots/home.png" width="200">
  <img src="screenshots/search.png" width="200">
  <img src="screenshots/podcast.png" width="200">
  <img src="screenshots/episode.png" width="200">
</p>

## Install on the phone
On the phone the app is called **Podcasts**; the package is `harbour-pod8020`.

1. Settings → Untrusted software → allow.
2. Download `harbour-pod8020-0.1.10-1.noarch.rpm` from [Releases](https://github.com/TECH4NEWBS-STORE/pod8020/releases), copy it to the phone and tap it, or in a terminal:
   `devel-su pkcon install-local harbour-pod8020-0.1.10-1.noarch.rpm`
   (pulls in `pyotherside-qml-plugin-python3-qt5` from the Jolla repo if missing)

## Keys
Lists: Up/Down move · OK or Right open · Left back · * / # page · 1 top · 0 Now Playing · 2–9 letter jump (subscriptions)
Episodes: OK details · 5 play/pause · 3 download/cancel · 6 add to Up Next · 9 played/unplayed · 7 delete download
Player: OK/5 play/pause · Left/Right skip back/forward (hold = scrub) · 4/6 ±1 min · 1 start · 3 next in Up Next ·
7 speed · 9 sleep timer · 8 episode details · Down/2 Up Next · # key help · Up back
Up Next: 2/8 move · 7 remove · 5 play. If a key does nothing, Settings → Key tester shows its code.

Downloads go to `~/Music/Pod8020/<Podcast>/` (or `Podcasts/` on the SD card, chosen in Settings).

## Build / test
    ./build.sh          # podman → dist/*.rpm (icon drawn by tools/make_icon.py)
    test/run.sh         # headless Qt 5.6 + PyOtherSide UI flow, screenshots in test/out/
    python3 test/test_stream.py   # saving a stream from hosts that cut, stall or lack Range

## License
MIT, see [LICENSE](LICENSE).
