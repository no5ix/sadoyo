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

    /// The queue the service answers on.
    ///
    /// Nothing on this queue blocks and nothing on it runs the muter: the three
    /// answers are collected as they arrive and the result is handed to the main
    /// thread. A queue that blocks while the service waits on it is a deadlock,
    /// and a queue that runs the state machine off-main races the poll that
    /// follows, which is how a read gets thrown away and the muter ends up
    /// seeing no track at all.
    private static let answers = DispatchQueue(label: "com.vorssaint.spotify-ad-muter.now-playing.answers")

    private static func function<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }

    /// The three answers of one read, and the once-only delivery.
    ///
    /// The service answers on `answers` and the timeout fires on the same
    /// queue, so the first of "all three answered" and "out of budget" wins and
    /// the other is ignored: `completion` runs exactly once, and a read that
    /// never answers cannot leave the muter waiting for it.
    private final class ReadState {
        private let lock = NSLock()
        private var info: [String: Any] = [:]
        private var pid: Int = 0
        private var isPlaying: Bool?
        private var delivered = false

        func noteInfo(_ reply: AnyObject?) {
            lock.withLock {
                if let dictionary = reply as? [String: Any] { info = dictionary }
            }
        }

        func notePID(_ reply: AnyObject?) {
            lock.withLock { pid = (reply as? NSNumber)?.intValue ?? 0 }
        }

        func noteIsPlaying(_ reply: AnyObject?) {
            lock.withLock { isPlaying = (reply as? NSNumber)?.boolValue }
        }

        /// True for the caller that wins the delivery, false for the one that
        /// arrives after it.
        func claim() -> Bool {
            lock.withLock {
                guard !delivered else { return false }
                delivered = true
                return true
            }
        }

        /// The three answers as one value, taken under the lock, so the fields
        /// written on the answers queue are read as they were at the delivery.
        func snapshot() -> (info: [String: Any], pid: Int, isPlaying: Bool?) {
            lock.withLock { (info, pid, isPlaying) }
        }
    }

    /// Reads the playing item. `completion` runs exactly once, on the main
    /// thread, within `timeout` of the call; a read that has not answered by
    /// then is reported as no player. A poll that never returns, and a slow
    /// answer thrown away, both leave a listener who never hears a mute.
    static func read(timeout: TimeInterval = SpotifyAdMuterSupport.readBudget,
                     completion: @escaping (Playing?) -> Void) {
        guard handle != nil else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let state = ReadState()
        let group = DispatchGroup()

        group.enter()
        if let getInfo = function("MRMediaRemoteGetNowPlayingInfo", as: InfoFunction.self) {
            getInfo(answers) { reply in
                state.noteInfo(reply)
                group.leave()
            }
        } else { group.leave() }

        group.enter()
        if let getPID = function("MRMediaRemoteGetNowPlayingApplicationPID", as: PIDFunction.self) {
            getPID(answers) { reply in
                state.notePID(reply)
                group.leave()
            }
        } else { group.leave() }

        group.enter()
        if let getPlaying = function("MRMediaRemoteGetNowPlayingApplicationIsPlaying",
                                     as: IsPlayingFunction.self) {
            getPlaying(answers) { reply in
                state.noteIsPlaying(reply)
                group.leave()
            }
        } else { group.leave() }

        func deliver() {
            guard state.claim() else { return }
            let snapshot = state.snapshot()
            DispatchQueue.main.async { completion(SpotifyNowPlayingReader.playing(from: snapshot)) }
        }

        // No queue is blocked for the answers: the group says when they are in,
        // the timer says when the budget is out, and the loser does nothing.
        group.notify(queue: answers) { deliver() }
        answers.asyncAfter(deadline: .now() + max(0, timeout)) { deliver() }
    }

    /// The answer the caller gets from what the service reported.
    ///
    /// A player that is not running is no player at all: the system keeps the
    /// last item of a quit application, and muting on a stale item silences the
    /// next song the user starts. No metadata at all is not a track either — a
    /// player opened with nothing loaded, a player mid-handshake, and a stream
    /// with no tags all land there — and the rules refuse an empty track.
    private static func playing(from snapshot: (info: [String: Any], pid: Int, isPlaying: Bool?))
        -> Playing? {
        guard snapshot.pid > 0,
              let application = NSRunningApplication(processIdentifier: pid_t(snapshot.pid)),
              !application.isTerminated else { return nil }
        let title = string(snapshot.info["kMRMediaRemoteNowPlayingInfoTitle"])
        let artist = string(snapshot.info["kMRMediaRemoteNowPlayingInfoArtist"])
        let album = string(snapshot.info["kMRMediaRemoteNowPlayingInfoAlbum"])
        guard title != nil || artist != nil || album != nil else { return nil }
        return Playing(
            name: title ?? "",
            artist: artist ?? "",
            album: album ?? "",
            playerBundleID: application.bundleIdentifier,
            isPlaying: snapshot.isPlaying
                ?? ((snapshot.info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double)
                    .map { $0 > 0 } ?? false))
    }

    /// Metadata is compared exactly, as the original compares it, so only
    /// whitespace-only values are dropped; a name with spaces inside is that
    /// name.
    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }
}
