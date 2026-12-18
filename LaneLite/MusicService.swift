import Foundation

protocol MusicService {
    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void)
    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void)
}

final class UnconfiguredMusicService: MusicService {
    enum ServiceError: LocalizedError {
        case notConfigured
        var errorDescription: String? { return "Музыкальный сервис ещё не подключён." }
    }
    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.failure(ServiceError.notConfigured))
    }
    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.success([]))
    }
}

/// Combines Internet Archive recordings with iTunes metadata/previews.
/// Archive recordings are only included when their item metadata declares
/// a public-domain or permissive CC licence, and the selected file is in a
/// format supported by the app's AVPlayer-based playback path.
final class CombinedMusicService: MusicService {
    private let apple = ITunesMusicService()
    private let archive = InternetArchiveMusicService()

    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var appleTracks: [Track] = []
        var archiveTracks: [Track] = []
        var firstError: Error?

        group.enter()
        apple.searchTracks(query: query) { result in
            lock.lock()
            switch result {
            case .success(let tracks): appleTracks = tracks
            case .failure(let error): firstError = error
            }
            lock.unlock()
            group.leave()
        }

        group.enter()
        archive.searchTracks(query: query) { result in
            lock.lock()
            switch result {
            case .success(let tracks): archiveTracks = tracks
            case .failure(let error): if firstError == nil { firstError = error }
            }
            lock.unlock()
            group.leave()
        }

        group.notify(queue: .main) {
            let combined = archiveTracks + appleTracks
            if combined.isEmpty, let error = firstError {
                completion(.failure(error))
            } else {
                completion(.success(combined))
            }
        }
    }

    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.success([]))
    }
}

final class InternetArchiveMusicService: MusicService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    private struct SearchResponse: Decodable {
        struct Docs: Decodable {
            let identifier: String
            let title: String?
            let creator: String?
            let licenseurl: String?
        }
        struct Results: Decodable { let docs: [Docs] }
        let response: Results
    }

    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(string: "https://archive.org/advancedsearch.php") else {
            completion(.success([]))
            return
        }

        // Quote the phrase and escape Lucene special characters so user input
        // cannot accidentally change the structure of the advanced-search query.
        let safePhrase = trimmed
            .replacingOccurrences(of: "\\", with: " ")
            .replacingOccurrences(of: "\"", with: " ")
            .replacingOccurrences(of: ":", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
        let phrase = "\"\(safePhrase)\""
        components.queryItems = [
            URLQueryItem(name: "q", value: "(title:\(phrase) OR creator:\(phrase)) AND mediatype:audio"),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "licenseurl"),
            URLQueryItem(name: "rows", value: "15"),
            URLQueryItem(name: "output", value: "json")
        ]

        guard let url = components.url else {
            completion(.success([]))
            return
        }

        session.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self else { return }
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let decoded = try? JSONDecoder().decode(SearchResponse.self, from: data) else {
                DispatchQueue.main.async { completion(.success([])) }
                return
            }

            let eligible = decoded.response.docs.filter { self.isPermissiveLicence($0.licenseurl) }
            let group = DispatchGroup()
            let lock = NSLock()
            var tracks: [Track] = []

            for item in eligible {
                group.enter()
                self.loadPlayableFile(identifier: item.identifier) { streamURL in
                    if let streamURL = streamURL {
                        let artwork = URL(string: "https://archive.org/services/img/\(item.identifier)")
                        let track = Track(
                            id: "archive:\(item.identifier):\(streamURL.lastPathComponent)",
                            title: item.title ?? item.identifier,
                            artist: item.creator ?? "Internet Archive",
                            artworkURL: artwork,
                            streamURL: streamURL
                        )
                        lock.lock()
                        tracks.append(track)
                        lock.unlock()
                    }
                    group.leave()
                }
            }

            group.notify(queue: .main) {
                completion(.success(tracks.sorted {
                    $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }))
            }
        }.resume()
    }

    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.success([]))
    }

    /// Allow public-domain/CC0 and CC BY/CC BY-SA. Exclude NC and ND variants:
    /// their reuse conditions are not suitable to assume for an app's use.
    private func isPermissiveLicence(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty else { return false }

        if raw.contains("creativecommons.org/publicdomain/zero/") ||
            raw.contains("creativecommons.org/publicdomain/mark/") ||
            raw.contains("creativecommons.org/licenses/by/") ||
            raw.contains("creativecommons.org/licenses/by-sa/") {
            return true
        }
        return raw.contains("public domain")
    }

    private func loadPlayableFile(identifier: String, completion: @escaping (URL?) -> Void) {
        guard let safeIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let metadataURL = URL(string: "https://archive.org/metadata/\(safeIdentifier)") else {
            completion(nil)
            return
        }

        session.dataTask(with: metadataURL) { data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let files = root["files"] as? [[String: Any]] else {
                completion(nil)
                return
            }

            // AVPlayer on iOS 12 does not reliably support OGG or FLAC.
            // Restrict selection to common formats supported by Apple's media stack.
            let supportedExtensions = [".mp3", ".m4a", ".m4b", ".aac", ".wav"]
            let candidates: [(name: String, size: Int)] = files.compactMap { file in
                guard let name = file["name"] as? String else { return nil }
                let lower = name.lowercased()
                guard supportedExtensions.contains(where: { lower.hasSuffix($0) }),
                      file["source"] as? String != "metadata",
                      file["private"] as? String != "true" else { return nil }
                let size = Int(file["size"] as? String ?? "0") ?? 0
                guard size > 0 else { return nil }
                return (name, size)
            }.sorted { $0.size > $1.size }

            guard let chosen = candidates.first else {
                completion(nil)
                return
            }

            let pathAllowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")
            guard let encodedName = chosen.name.addingPercentEncoding(withAllowedCharacters: pathAllowed) else {
                completion(nil)
                return
            }
            var components = URLComponents()
            components.scheme = "https"
            components.host = "archive.org"
            components.percentEncodedPath = "/download/\(safeIdentifier)/\(encodedName)"
            completion(components.url)
        }.resume()
    }
}
