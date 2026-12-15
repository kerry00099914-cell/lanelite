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

    func searchTracks(
        query: String,
        completion: @escaping (Result<[Track], Error>) -> Void
    ) {
        completion(.failure(ServiceError.notConfigured))
    }

    func loadLibrary(
        completion: @escaping (Result<[Track], Error>) -> Void
    ) {
        completion(.success([]))
    }
}

// MARK: - Combined Music Service

final class CombinedMusicService: MusicService {

    private let apple = ITunesMusicService()

    func searchTracks(
        query: String,
        completion: @escaping (Result<[Track], Error>) -> Void
    ) {
        // TEMPORARY TEST:
        // Internet Archive is disabled.
        // Only iTunes is used.

        apple.searchTracks(
            query: query,
            completion: completion
        )
    }

    func loadLibrary(
        completion: @escaping (Result<[Track], Error>) -> Void
    ) {
        completion(.success([]))
    }
}

