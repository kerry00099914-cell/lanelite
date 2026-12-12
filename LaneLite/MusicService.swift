import Foundation

/// Contract for a future integration using an authorized, documented service.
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
        completion(.failure(ServiceError.notConfigured))
    }
}
