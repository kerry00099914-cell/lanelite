import Foundation

/// Small on-device collection for saved tracks.
/// Сохраняет метаданные и ссылку на аудио (у iTunes-превью она постоянная).
final class LibraryStore {
    private let key = "LaneLite.savedTracks.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func allTracks() -> [Track] {
        guard let data = defaults.data(forKey: key),
              let tracks = try? JSONDecoder().decode([StoredTrack].self, from: data) else {
            return []
        }
        return tracks.map { $0.makeTrack() }
    }

    func contains(_ track: Track) -> Bool {
        return allTracks().contains { $0.id == track.id }
    }

    func toggle(_ track: Track) {
        var tracks = allTracks()
        if let index = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks.remove(at: index)
        } else {
            tracks.insert(track, at: 0)
        }
        let stored = tracks.map(StoredTrack.init)
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: key)
        }
    }

    private struct StoredTrack: Codable {
        let id: String
        let title: String
        let artist: String
        let artworkURL: URL?
        let streamURL: URL?

        init(_ track: Track) {
            id = track.id
            title = track.title
            artist = track.artist
            artworkURL = track.artworkURL
            streamURL = track.streamURL
        }

        func makeTrack() -> Track {
            return Track(id: id, title: title, artist: artist,
                         artworkURL: artworkURL, streamURL: streamURL)
        }
    }
}
