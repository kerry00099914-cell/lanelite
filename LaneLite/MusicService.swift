import Foundation

protocol MusicService {
    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void)
    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void)
}

final class UnconfiguredMusicService: MusicService {
    enum ServiceError: LocalizedError {
        case notConfigured

        var errorDescription: String? {
            return "Музыкальный сервис ещё не подключён."
        }
    }

    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.failure(ServiceError.notConfigured))
    }

    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.success([]))
    }
}

// MARK: - Combined service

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
            case .success(let tracks):
                appleTracks = tracks
            case .failure(let error):
                if firstError == nil {
                    firstError = error
                }
            }

            lock.unlock()
            group.leave()
        }

        group.enter()
        archive.searchTracks(query: query) { result in
            lock.lock()

            switch result {
            case .success(let tracks):
                archiveTracks = tracks
            case .failure(let error):
                if firstError == nil {
                    firstError = error
                }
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

// MARK: - Internet Archive

final class InternetArchiveMusicService: MusicService {

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    enum ArchiveError: LocalizedError {
        case invalidURL
        case network(Error)
        case invalidResponse
        case httpStatus(Int)
        case decoding(Error)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Не удалось сформировать ссылку Internet Archive."

            case .network(let error):
                return "Ошибка соединения с Internet Archive: \(error.localizedDescription)"

            case .invalidResponse:
                return "Internet Archive вернул некорректный ответ."

            case .httpStatus(let code):
                return "Internet Archive вернул ошибку сервера: \(code)."

            case .decoding(let error):
                return "Не удалось обработать результаты поиска: \(error.localizedDescription)"
            }
        }
    }

    private struct SearchResponse: Decodable {
        struct Docs: Decodable {
            let identifier: String
            let title: String?
            let creator: String?
            let licenseurl: String?
        }

        struct Results: Decodable {
            let docs: [Docs]
        }

        let response: Results
    }

    func searchTracks(
        query: String,
        completion: @escaping (Result<[Track], Error>) -> Void
    ) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            completion(.success([]))
            return
        }

        guard var components = URLComponents(
            string: "https://archive.org/advancedsearch.php"
        ) else {
            completion(.failure(ArchiveError.invalidURL))
            return
        }

        let safePhrase = trimmed
            .replacingOccurrences(of: "\\", with: " ")
            .replacingOccurrences(of: "\"", with: " ")
            .replacingOccurrences(of: ":", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
            .replacingOccurrences(of: "[", with: " ")
            .replacingOccurrences(of: "]", with: " ")
            .replacingOccurrences(of: "{", with: " ")
            .replacingOccurrences(of: "}", with: " ")

        let phrase = "\"\(safePhrase)\""

        components.queryItems = [
            URLQueryItem(
                name: "q",
                value: "(title:\(phrase) OR creator:\(phrase)) AND mediatype:audio"
            ),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "licenseurl"),
            URLQueryItem(name: "rows", value: "15"),
            URLQueryItem(name: "output", value: "json")
        ]

        guard let url = components.url else {
            completion(.failure(ArchiveError.invalidURL))
            return
        }

        session.dataTask(with: url) { data, response, error in

            if let error = error {
                DispatchQueue.main.async {
                    completion(.failure(ArchiveError.network(error)))
                }
                return
            }

            guard let http = response as? HTTPURLResponse else {
                DispatchQueue.main.async {
                    completion(.failure(ArchiveError.invalidResponse))
                }
                return
            }

            guard (200...299).contains(http.statusCode) else {
                DispatchQueue.main.async {
                    completion(.failure(ArchiveError.httpStatus(http.statusCode)))
                }
                return
            }

            guard let data = data else {
                DispatchQueue.main.async {
                    completion(.failure(ArchiveError.invalidResponse))
                }
                return
            }

            let decoded: SearchResponse

            do {
                decoded = try JSONDecoder().decode(SearchResponse.self, from: data)
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(ArchiveError.decoding(error)))
                }
                return
            }

            let eligible = decoded.response.docs.filter {
                self.isPermissiveLicence($0.licenseurl)
            }

            let group = DispatchGroup()
            let lock = NSLock()

            var tracks: [Track] = []

            for item in eligible {
                group.enter()

                self.loadPlayableFile(identifier: item.identifier) { streamURL in

                    if let streamURL = streamURL {
                        let artwork = self.artworkURL(
                            identifier: item.identifier
                        )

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
                let sorted = tracks.sorted {
                    $0.title.localizedCaseInsensitiveCompare($1.title)
                        == .orderedAscending
                }

                completion(.success(sorted))
            }

        }.resume()
    }

    func loadLibrary(
        completion: @escaping (Result<[Track], Error>) -> Void
    ) {
        completion(.success([]))
    }

    // MARK: Licence validation

    private func isPermissiveLicence(_ value: String?) -> Bool {
        guard let raw = value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !raw.isEmpty else {
            return false
        }

        let allowedLicences = [
            "creativecommons.org/publicdomain/zero/",
            "creativecommons.org/publicdomain/mark/",
            "creativecommons.org/licenses/by/",
            "creativecommons.org/licenses/by-sa/"
        ]

        for licence in allowedLicences {
            if raw.contains(licence) {
                return true
            }
        }

        return raw == "public domain"
    }

    // MARK: Artwork URL

    private func artworkURL(identifier: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "archive.org"

        guard let encodedIdentifier = encodePathSegment(identifier) else {
            return nil
        }

        components.percentEncodedPath =
            "/services/img/\(encodedIdentifier)"

        return components.url
    }

    // MARK: Audio file selection

    private func loadPlayableFile(
        identifier: String,
        completion: @escaping (URL?) -> Void
    ) {
        guard let safeIdentifier = encodePathSegment(identifier) else {
            completion(nil)
            return
        }

        var metadataComponents = URLComponents()
        metadataComponents.scheme = "https"
        metadataComponents.host = "archive.org"
        metadataComponents.percentEncodedPath =
            "/metadata/\(safeIdentifier)"

        guard let metadataURL = metadataComponents.url else {
            completion(nil)
            return
        }

        session.dataTask(with: metadataURL) { data, response, error in

            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let root = try? JSONSerialization.jsonObject(with: data)
                    as? [String: Any],
                  let files = root["files"] as? [[String: Any]] else {
                completion(nil)
                return
            }

            let candidates: [(name: String, size: Int, priority: Int)] =
                files.compactMap { file in

                    guard let name = file["name"] as? String else {
                        return nil
                    }

                    let lower = name.lowercased()

                    let formats: [(String, Int)] = [
                        (".mp3", 0),
                        (".m4a", 1),
                        (".m4b", 2),
                        (".aac", 3),
                        (".wav", 4)
                    ]

                    guard let format = formats.first(where: {
                        lower.hasSuffix($0.0)
                    }) else {
                        return nil
                    }

                    if file["source"] as? String == "metadata" {
                        return nil
                    }

                    if self.isPrivateFile(file["private"]) {
                        return nil
                    }

                    let sizeValue = file["size"]

                    let size: Int

                    if let stringSize = sizeValue as? String {
                        size = Int(stringSize) ?? 0
                    } else if let numberSize = sizeValue as? NSNumber {
                        size = numberSize.intValue
                    } else {
                        size = 0
                    }

                    guard size > 0 else {
                        return nil
                    }

                    return (
                        name: name,
                        size: size,
                        priority: format.1
                    )
                }

            let sortedCandidates = candidates.sorted {
                if $0.priority != $1.priority {
                    return $0.priority < $1.priority
                }

                return $0.size > $1.size
            }

            guard let chosen = sortedCandidates.first,
                  let encodedName = self.encodePath(chosen.name) else {
                completion(nil)
                return
            }

            var downloadComponents = URLComponents()
            downloadComponents.scheme = "https"
            downloadComponents.host = "archive.org"
            downloadComponents.percentEncodedPath =
                "/download/\(safeIdentifier)/\(encodedName)"

            completion(downloadComponents.url)

        }.resume()
    }

    // MARK: File helpers

    private func isPrivateFile(_ value: Any?) -> Bool {
        if let string = value as? String {
            return string.lowercased() == "true"
        }

        if let number = value as? NSNumber {
            return number.boolValue
        }

        return false
    }

    private func encodePathSegment(_ value: String) -> String? {
        let allowed = CharacterSet(
            charactersIn:
                "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
        )

        return value.addingPercentEncoding(
            withAllowedCharacters: allowed
        )
    }

    private func encodePath(_ path: String) -> String? {
        let segments = path.split(
            separator: "/",
            omittingEmptySubsequences: false
        )

        let encodedSegments = segments.map {
            encodePathSegment(String($0))
        }

        guard encodedSegments.allSatisfy({ $0 != nil }) else {
            return nil
        }

        return encodedSegments.compactMap { $0 }.joined(separator: "/")
    }
}
