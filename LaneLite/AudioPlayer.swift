import Foundation
import AVFoundation
import MediaPlayer

final class AudioPlayer {
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var nowTitle = ""
    private var nowArtist = ""

    private(set) var currentURL: URL?
    private(set) var isPlaying = false
    var currentTime: Double {
        let value = player?.currentTime().seconds ?? 0
        return value.isFinite ? value : 0
    }
    var duration: Double {
        let value = player?.currentItem?.duration.seconds ?? 0
        return value.isFinite ? value : 0
    }

    var onPlaybackChanged: ((Bool) -> Void)?
    var onError: ((String) -> Void)?
    /// (текущее время, длительность) в секундах
    var onProgress: ((Double, Double) -> Void)?
    var onFinished: (() -> Void)?
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?

    init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(itemFailed(_:)),
            name: .AVPlayerItemFailedToPlayToEndTime, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(itemEnded(_:)),
            name: .AVPlayerItemDidPlayToEndTime, object: nil)
        setupRemoteCommands()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func play(url: URL, title: String = "", artist: String = "") {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            onError?("Не удалось настроить аудио: \(error.localizedDescription)")
            return
        }

        nowTitle = title
        nowArtist = artist

        if currentURL != url || player == nil {
            let item = AVPlayerItem(url: url)
            if let player = player {
                player.replaceCurrentItem(with: item)
            } else {
                let newPlayer = AVPlayer(playerItem: item)
                player = newPlayer
                installTimeObserver(on: newPlayer)
            }
            currentURL = url
        }

        player?.play()
        isPlaying = true
        onPlaybackChanged?(true)
    }

    func toggle(url: URL) {
        guard currentURL == url, player != nil else {
            play(url: url)
            return
        }
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        onPlaybackChanged?(false)
    }

    func resume() {
        guard player != nil else { return }
        player?.play()
        isPlaying = true
        onPlaybackChanged?(true)
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    func stop() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        currentURL = nil
        isPlaying = false
        onPlaybackChanged?(false)
    }

    private func installTimeObserver(on player: AVPlayer) {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            let current = time.seconds
            var duration = self.player?.currentItem?.duration.seconds ?? 0
            if !duration.isFinite { duration = 0 }
            self.onProgress?(current.isFinite ? current : 0, duration)
            self.updateNowPlaying(current: current, duration: duration)
        }
    }

    private func updateNowPlaying(current rawCurrent: Double, duration rawDuration: Double) {
        let current = rawCurrent.isFinite ? rawCurrent : 0
        let duration = rawDuration.isFinite ? rawDuration : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: nowTitle,
            MPMediaItemPropertyArtist: nowArtist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: current,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.resume()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.onNext?()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.onPrevious?()
            return .success
        }
    }

    @objc private func itemEnded(_ notification: Notification) {
        guard let item = notification.object as? AVPlayerItem, item === player?.currentItem else { return }
        player?.seek(to: CMTime.zero)
        isPlaying = false
        onPlaybackChanged?(false)
        onFinished?()
    }

    @objc private func itemFailed(_ notification: Notification) {
        guard let item = notification.object as? AVPlayerItem, item === player?.currentItem else { return }
        let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
        isPlaying = false
        onPlaybackChanged?(false)
        onError?(error?.localizedDescription ?? "Не удалось воспроизвести аудио.")
    }
}
