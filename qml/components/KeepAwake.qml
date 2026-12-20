import QtQuick 2.0
import Nemo.KeepAlive 1.2
import "."

// Sailfish keeps the phone awake while sound plays, but not while a stream is
// loading or waiting to reconnect. Closed, it would fall asleep there and never
// come back, so hold it awake (screen may stay off) for those moments too.
KeepAlive {
    enabled: Player.current !== null && !Player.isLocal && (Player.playing || Player.buffering || Player.reconnecting)
}
