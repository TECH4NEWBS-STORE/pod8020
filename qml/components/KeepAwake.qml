import QtQuick 2.0
import Nemo.KeepAlive 1.2
import "."

// Streaming needs the CPU and network awake. With the phone closed Sailfish
// suspends the device; a local file keeps playing from the audio buffer, but
// a stream runs dry after a few minutes and stalls. Hold the device awake
// (screen may stay off) only while a stream is playing or trying to.
KeepAlive {
    enabled: Player.current !== null && !Player.isLocal && (Player.playing || Player.buffering)
}
