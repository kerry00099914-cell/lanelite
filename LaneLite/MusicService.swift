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

    /// Collections that Internet Archive itself offers for free streaming.
    private let openCollections: Set<String> = [
        "etree", "gratefuldead", "netlabels", "78rpm", "opensource_audio"
    ]

    private struct SearchResponse: Decodable {
        struct Doc: Decodable {
            let identifier: String
            let title: String?
            let creator: String?
            let licenseurl: String?
            let collections: [String]

            private enum Keys: String, CodingKey {
                case identifier, title, creator, licenseurl, collection
            }

            // Archive returns some fields either as a string or as an array of strings.
            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: Keys.self)
                identifier = try container.decode(String.self, forKey: .identifier)
                title = Doc.strings(container, .title).first
                creator = Doc.strings(container, .creator).first
                licenseurl = Doc.strings(container, .licenseurl).first
                collections = Doc.strings(container, .collection)
            }

            private static func strings(_ container: KeyedDecodingContainer<Keys>, _ key: Keys) -> [String] {
                if let one = try? container.decode(String.self, forKey: key) { return [one] }
                if let many = try? container.decode([String].self, forKey: key) { return many }
                return []
            }
        }
        struct Results: Decodable { let docs: [Doc] }
        let response: Results
    }

    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // Keep only letters and digits so user input cannot change the structure of the query.
        let words = trimmed
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map { $0.lowercased() }
        guard !words.isEmpty,
              var components = URLComponents(string: "https://archive.org/advancedsearch.php") else {
            completion(.success([]))
            return
        }

        let terms = words.prefix(6).joined(separator: " AND ")
        components.queryItems = [
            URLQueryItem(name: "q", value: "(title:(\(terms)) OR creator:(\(terms))) AND mediatype:audio"),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "licenseurl"),
            URLQueryItem(name: "fl[]", value: "collection"),
            URLQueryItem(name: "sort[]", value: "downloads desc"),
            URLQueryItem(name: "rows", value: "40"),
            URLQueryItem(name: "output", value: "json")
        ]

        guard let url = components.url else {
            completion(.success([]))
            return
        }

        let request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 15)
        session.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let decoded = try? JSONDecoder().decode(SearchResponse.self, from: data) else {
                DispatchQueue.main.async { completion(.success([])) }
                return
            }

            let eligible = decoded.response.docs.filter { self.isAllowed($0) }
            if eligible.isEmpty {
                DispatchQueue.main.async { completion(.success([])) }
                return
            }

            let group = DispatchGroup()
            let lock = NSLock()
            var ordered: [(Int, [Track])] = []

            for (index, item) in eligible.enumerated() {
                group.enter()
                self.loadPlayableTracks(identifier: item.identifier,
                                        itemTitle: item.title,
                                        itemCreator: item.creator) { found in
                    lock.lock()
                    ordered.append((index, found))
                    lock.unlock()
                    group.leave()
                }
            }

            group.notify(queue: .main) {
                let tracks = ordered.sorted { $0.0 < $1.0 }.flatMap { $0.1 }
                completion(.success(Array(tracks.prefix(80))))
            }
        }.resume()
    }

    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.success([]))
    }

    /// Allowed: items under a public-domain / CC0 / CC BY / CC BY-SA licence,
    /// and items in collections that Internet Archive itself provides for streaming.
    private func isAllowed(_ doc: SearchResponse.Doc) -> Bool {
        if isPermissiveLicence(doc.licenseurl) { return true }
        return doc.collections.contains { openCollections.contains($0.lowercased()) }
    }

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

    private func loadPlayableTracks(identifier: String,
                                    itemTitle: String?,
                                    itemCreator: String?,
                                    completion: @escaping ([Track]) -> Void) {
        guard let safeIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let metadataURL = URL(string: "https://archive.org/metadata/\(safeIdentifier)") else {
            completion([])
            return
        }

        let request = URLRequest(url: metadataURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 15)
        session.dataTask(with: request) { data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let files = root["files"] as? [[String: Any]] else {
                completion([])
                return
            }

            // AVPlayer on iOS 12 does not reliably support OGG or FLAC.
            let preferred = [".mp3", ".m4a", ".aac", ".m4b", ".wav"]
            var best: [String: (name: String, rank: Int, file: [String: Any])] = [:]

            for file in files {
                guard let name = file["name"] as? String else { continue }
                let lower = name.lowercased()
                guard let rank = preferred.firstIndex(where: { lower.hasSuffix($0) }) else { continue }
                if (file["source"] as? String) == "metadata" { continue }
                if (file["private"] as? String) == "true" { continue }

                var size = 0
                if let text = file["size"] as? String { size = Int(text) ?? 0 }
                else if let number = file["size"] as? Int { size = number }
                guard size > 0 else { continue }

                let base = (lower as NSString).deletingPathExtension
                if let existing = best[base], existing.rank <= rank { continue }
                best[base] = (name, rank, file)
            }

            let chosen = best.values.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }.prefix(12)

            let artwork = URL(string: "https://archive.org/services/img/\(safeIdentifier)")
            let pathAllowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")
            let single = chosen.count == 1
            var tracks: [Track] = []

            for entry in chosen {
                guard let encodedName = entry.name.addingPercentEncoding(withAllowedCharacters: pathAllowed) else { continue }
                var components = URLComponents()
                components.scheme = "https"
                components.host = "archive.org"
                components.percentEncodedPath = "/download/\(safeIdentifier)/\(encodedName)"
                guard let streamURL = components.url else { continue }

                let fileTitle = (entry.file["title"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let nameTitle = ((entry.name as NSString).lastPathComponent as NSString)
                    .deletingPathExtension
                    .replacingOccurrences(of: "_", with: " ")
                let title: String
                if let fileTitle = fileTitle, !fileTitle.isEmpty {
                    title = fileTitle
                } else if single, let itemTitle = itemTitle, !itemTitle.isEmpty {
                    title = itemTitle
                } else {
                    title = nameTitle
                }
                let fileCreator = (entry.file["creator"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let artist = (fileCreator?.isEmpty == false ? fileCreator : nil)
                    ?? itemCreator ?? "Internet Archive"

                tracks.append(Track(
                    id: "archive:\(identifier):\(entry.name)",
                    title: title,
                    artist: artist,
                    artworkURL: artwork,
                    streamURL: streamURL
                ))
            }
            completion(tracks)
        }.resume()
    }
}
