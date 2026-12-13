import Foundation
import Testing
@testable import ToolYtdl

@Suite struct YtdlFilesAPITests {
    @Test func listingPathEncodesQuery() {
        let endpoint = YtdlFilesAPI.list(root: "storagebox", path: "2026-12/Mein Ordner&x")
        #expect(endpoint.path == "/ytdl/api/files?root_id=storagebox&path=2026-12/Mein%20Ordner%26x&sort=modified&order=desc&page_size=200")
    }

    @Test func decodesListing() throws {
        let json = """
        {"ok":true,"root_id":"downloads","label":"Downloads","path":"","items":[
          {"id":"Vortrag.mp4","name":"Vortrag.mp4","kind":"file","size":1600000000,"modified":1765600000.5,"mime":"video/mp4","hidden":false,"writable":true},
          {"id":"2026-12","name":"2026-12","kind":"dir","size":null,"modified":1765600000,"mime":"inode/directory","hidden":false,"writable":true}],
         "page":1,"page_size":200,"total":2,"free":412000000000,"used":1,"capacity":2}
        """
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let listing = try decoder.decode(YtdlFilesAPI.Listing.self, from: Data(json.utf8))
        #expect(listing.items.count == 2)
        #expect(listing.items[1].isFolder)
        #expect(listing.free == 412000000000)
    }

    @Test func cookieExpiry() {
        let now = ISO8601DateFormatter().date(from: "2026-12-13T05:00:00Z")!
        #expect(YtdlFilesAPI.isExpired("2026-12-01", now: now) == true)
        #expect(YtdlFilesAPI.isExpired("2027-01-10", now: now) == false)
        #expect(YtdlFilesAPI.isExpired(nil, now: now) == nil)
    }

    @Test func decodesCookieStatus() throws {
        let json = #"{"ok":true,"platforms":{"youtube":{"source":"firefox_profile","expires_on":"2027-06-01"}}}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let status = try decoder.decode(YtdlFilesAPI.CookieStatus.self, from: Data(json.utf8))
        #expect(status.platforms["youtube"]?.expiresOn == "2027-06-01")
    }
}
