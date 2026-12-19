import QtQuick 2.0
import Amber.Mpris 1.0
import "."

// Exposes playback to the system (lock screen / headset buttons).
MprisPlayer {
    serviceName: "pod8020"
    identity: "Podcasts"
    canControl: true
    canPlay: Player.current !== null
    canPause: Player.current !== null
    canGoNext: Player.current !== null
    canGoPrevious: Player.current !== null
    canSeek: false
    playbackStatus: Player.playing ? Mpris.Playing : (Player.current ? Mpris.Paused : Mpris.Stopped)

    metaData {
        title: Player.current ? Player.current.title : ""
        contributingArtist: Player.current ? Player.current.podcastTitle : ""
        albumTitle: Player.current ? Player.current.podcastTitle : ""
    }

    // Headset next/previous skip within the episode, like most podcast apps.
    onPlayRequested: Player.resume()
    onPauseRequested: Player.pause()
    onPlayPauseRequested: Player.toggle()
    onStopRequested: Player.pause()
    onNextRequested: Player.skip(Store.settings.skipForward || 30)
    onPreviousRequested: Player.skip(-(Store.settings.skipBack || 10))
}
