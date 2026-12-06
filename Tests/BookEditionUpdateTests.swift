import Testing
import Foundation

// `PUT /api/v1/book/{id}` overwrites every field of a submitted edition, so selecting one
// must send back the edition exactly as `GET /api/v1/edition` returned it, with only
// `monitored` changed. Anything dropped here is erased on the server.
struct BookEditionUpdateTests {
    private let edition = """
    {
      "id": 64,
      "bookId": 21,
      "foreignEditionId": "hc:edition:31965390-audiobook",
      "title": "Blackflame",
      "language": "eng",
      "format": "audiobook",
      "isEbook": false,
      "publisher": "Audible Studios",
      "pageCount": 0,
      "releaseDate": "2019-09-25T00:00:00Z",
      "asins": ["B07XLNN7BT"],
      "images": [{ "coverType": "cover", "url": "https://example.com/cover.jpg" }],
      "ratings": { "votes": 185, "value": 4.71 },
      "monitored": false,
      "manualAdd": false,
      "goodreadsEditionId": 9007199254740991,
      "disambiguation": null,
      "narrator": "Travis Baldree",
      "durationSeconds": 40200
    }
    """

    private func decodedEdition() throws -> BookEditionDetails {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return try decoder.decode(BookEditionDetails.self, from: Data(edition.utf8))
    }

    private func encoded(_ update: BookEditionUpdate) throws -> [String: Any] {
        let data = try JSONEncoder().encode(update)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func sendsTheFullEditionWithOnlyMonitoredChanged() throws {
        let body = try encoded(BookEditionUpdate(bookId: 21, monitored: true, edition: try decodedEdition()))

        var expected = try #require(try JSONSerialization.jsonObject(with: Data(edition.utf8)) as? [String: Any])
        expected["monitored"] = true

        let editions = try #require(body["editions"] as? [[String: Any]])
        #expect(editions.count == 1)
        #expect(NSDictionary(dictionary: editions[0]).isEqual(to: expected))
        #expect(body["anyEditionOk"] as? Bool == false)
    }

    @Test func anyEditionSendsNoEditions() throws {
        let body = try encoded(BookEditionUpdate(bookId: 21, monitored: true, edition: nil))

        #expect(body["anyEditionOk"] as? Bool == true)
        #expect((body["editions"] as? [Any])?.isEmpty == true)
    }

    // Chaptarr applies `monitored` to the book on every update, so it must carry the current state.
    @Test func keepsTheBookMonitoredState() throws {
        let body = try encoded(BookEditionUpdate(bookId: 21, monitored: false, edition: try decodedEdition()))

        #expect(body["id"] as? Int == 21)
        #expect(body["monitored"] as? Bool == false)
    }

    @Test func decodesDisplayFields() throws {
        let edition = try decodedEdition()

        #expect(edition.id == 64)
        #expect(edition.narrator == "Travis Baldree")
        #expect(edition.monitored == false)
        #expect(edition.detailsLabel.hasPrefix("Audible Studios · 2019 · ENG"))
    }
}
