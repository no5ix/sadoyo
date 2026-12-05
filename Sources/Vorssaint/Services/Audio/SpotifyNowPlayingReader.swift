// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// What the system's Now Playing service reports about the item that is
/// playing, and which application is playing it.
///
/// The original asked Spotify itself, with a blocking AppleScript call every
/// 0.8 s: a Spotify that is busy, showing a dialog, or not responding holds
/// that call open, and the whole spoon stops with it. This reads the same facts
/// from the system's own Now Playing service (MediaRemote), which answers out
/// of process and asynchronously and never touches Spotify: a Spotify that is
/// not running, not playing, or wedged is answered in the same frame, and
/// nothing is launched in order to look at it.
enum SpotifyNowPlayingReader {
    struct Playing: Equatable {
        var name: String
        var artist: String
        var album: String
        /// The playing application's bundle identifier, from the system's own
        /// answer. `nil` means the system reports no player.
        var playerBundleID: String?
        var isPlaying: Bool

        /// The three metadata fields as the rule layer wants them. The reader
        /// carries the player identity and the play state too, because the
        /// question "is this Spotify, playing?" is answered here; the rules
        /// match on text alone, so they take a smaller value.
        var track: SpotifyAdRecord.Playing {
            SpotifyAdRecord.Playing(name: name, artist: artist, album: album)
        }
    }

    private typealias InfoFunction = @convention(c) (DispatchQueue,
                                                     @escaping @convention(block) (AnyObject?) -> Void) -> Void
    private typealias PIDFunction = @convention(c) (DispatchQueue,
                                                    @escaping @convention(block) (AnyObject?) -> Void) -> Void
    private typealias IsPlayingFunction = @convention(c) (DispatchQueue,
                                                          @escaping @convention(block) (AnyObject?) -> Void) -> Void

    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)

    /// The queue the service answers on, and the queue the poll is assembled
    /// on. Two queues on purpose: assembling waits for the three answers, and
    /// a service that answers on the queue that is waiting for it is a
    /// deadlock, not a slow read.
    private static let answers = DispatchQueue(label: "com.vorssaint.spotify-ad-muter.now-playing.answers")
    private static let assembly = DispatchQueue(label: "com.vorssaint.spotify-ad-muter.now-playing.assembly")

    private static func function<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }

    /// Reads the playing item. `completion` runs exactly once, on
    /// `SpotifyNowPlayingReader.answers`, within `timeout`; no answer inside
    /// the timeout is reported as no player. A poll that never returns would
    /// freeze the muter, and silence is not worth that risk.
    static func read(timeout: TimeInterval = 0.5, completion: @escaping (Playing?) -> Void) {
        guard handle != nil else {
            answers.async { completion(nil) }
            return
        }
        let group = DispatchGroup()
        var info: [String: Any] = [:]
        var pid: Int = 0
        var isPlaying: Bool?

        group.enter()
        if let getInfo = function("MRMediaRemoteGetNowPlayingInfo", as: InfoFunction.self) {
            getInfo(answers) { reply in
                if let dictionary = reply as? [String: Any] { info = dictionary }
                group.leave()
            }
        } else { group.leave() }

        group.enter()
        if let getPID = function("MRMediaRemoteGetNowPlayingApplicationPID", as: PIDFunction.self) {
            getPID(answers) { reply in
                pid = (reply as? NSNumber)?.intValue ?? 0
                group.leave()
            }
        } else { group.leave() }

        group.enter()
        if let getPlaying = function("MRMediaRemoteGetNowPlayingApplicationIsPlaying",
                                     as: IsPlayingFunction.self) {
            getPlaying(answers) { reply in
                isPlaying = (reply as? NSNumber)?.boolValue
                group.leave()
            }
        } else { group.leave() }

        assembly.async {
            let answered = group.wait(timeout: .now() + max(0, timeout)) == .success
            answers.async {
                guard answered else { completion(nil); return }
                // A player that is not running is no player at all: the system
                // keeps the last item of a quit application, and muting on a
                // stale item silences the next song the user starts.
                guard pid > 0,
                      let application = NSRunningApplication(processIdentifier: pid_t(pid)),
                      !application.isTerminated else { completion(nil); return }
                let title = string(info["kMRMediaRemoteNowPlayingInfoTitle"])
                let artist = string(info["kMRMediaRemoteNowPlayingInfoArtist"])
                let album = string(info["kMRMediaRemoteNowPlayingInfoAlbum"])
                // No metadata at all is not a track: a player opened with
                // nothing loaded, a player mid-handshake, and a stream with no
                // tags all land here.
                guard title != nil || artist != nil || album != nil else { completion(nil); return }
                completion(Playing(
                    name: title ?? "",
                    artist: artist ?? "",
                    album: album ?? "",
                    playerBundleID: application.bundleIdentifier,
                    isPlaying: isPlaying
                        ?? ((info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double).map { $0 > 0 } ?? false)))
            }
        }
    }

    /// Metadata is compared exactly, as the original compares it, so only
    /// whitespace-only values are dropped; a name with spaces inside is that
    /// name.
    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }
}
