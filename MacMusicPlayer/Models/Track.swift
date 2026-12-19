import Foundation

struct Track: Identifiable {
    let id: UUID
    let title: String
    let artist: String
    let url: URL
    let fileName: String
}
