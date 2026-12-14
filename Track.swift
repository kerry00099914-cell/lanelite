import Foundation

struct Track: Codable, Equatable {
    let id: String
    let title: String
    let artist: String
    let artworkURL: URL?
    let streamURL: URL?

    init(id: String, title: String, artist: String,
         artworkURL: URL? = nil, streamURL: URL? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artworkURL = artworkURL
        self.streamURL = streamURL
    }
}
