import Foundation

/// Поиск через открытый iTunes Search API (без ключей).
/// API отдаёт 30-секундные превью, а не полные треки.
final class ITunesMusicService: MusicService {
    enum ServiceError: LocalizedError {
        case badRequest
        case badResponse

        var errorDescription: String? {
            switch self {
            case .badRequest: return "Не удалось составить запрос."
            case .badResponse: return "Сервис вернул неожиданный ответ."
            }
        }
    }

    private struct Response: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let artworkUrl100: String?
        let previewUrl: String?
    }

    private let session: URLSession
    private var currentTask: URLSessionDataTask?

    init(session: URLSession = .shared) {
        self.session = session
    }

    func searchTracks(query: String, completion: @escaping (Result<[Track], Error>) -> Void) {
        guard var components = URLComponents(string: "https://itunes.apple.com/search") else {
            completion(.failure(ServiceError.badRequest))
            return
        }
        components.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "50"),
            URLQueryItem(name: "country", value: Locale.current.regionCode ?? "US")
        ]
        guard let url = components.url else {
            completion(.failure(ServiceError.badRequest))
            return
        }

        currentTask?.cancel()
        let task = session.dataTask(with: url) { data, _, error in
            if let nsError = error as NSError?, nsError.code == NSURLErrorCancelled {
                completion(.success([]))
                return
            }
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data,
                  let response = try? JSONDecoder().decode(Response.self, from: data) else {
                completion(.failure(ServiceError.badResponse))
                return
            }

            let tracks: [Track] = response.results.compactMap { item in
                guard let id = item.trackId,
                      let title = item.trackName,
                      let artist = item.artistName,
                      let preview = item.previewUrl,
                      let streamURL = URL(string: preview) else { return nil }
                let art = item.artworkUrl100
                    .map { $0.replacingOccurrences(of: "100x100", with: "300x300") }
                    .flatMap { URL(string: $0) }
                return Track(id: "itunes:\(id)", title: title, artist: artist,
                             artworkURL: art, streamURL: streamURL)
            }
            completion(.success(tracks))
        }
        currentTask = task
        task.resume()
    }

    func loadLibrary(completion: @escaping (Result<[Track], Error>) -> Void) {
        completion(.success([]))
    }
}
