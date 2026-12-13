import Foundation
import Testing
@testable import ToolFilesharing

@Suite struct FilesharingAPITests {
    let chunk = 8 * 1024 * 1024

    @Test func chunkCountMatchesServer() {
        #expect(FilesharingAPI.chunkCount(size: 0, chunkSize: chunk) == 0)
        #expect(FilesharingAPI.chunkCount(size: 1, chunkSize: chunk) == 1)
        #expect(FilesharingAPI.chunkCount(size: Int64(chunk), chunkSize: chunk) == 1)
        #expect(FilesharingAPI.chunkCount(size: Int64(chunk) + 1, chunkSize: chunk) == 2)
    }

    @Test func quotaDecodesServerFields() throws {
        // Feldnamen wie filesharing/server.py `_quota_snapshot` (2026-12-13).
        let json = #"{"ok":true,"used_bytes":158888379,"reserved_bytes":0,"limit_bytes":53687091200,"max_file_bytes":10737418240,"disk_free_bytes":181686898688}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let quota = try decoder.decode(FilesharingAPI.Quota.self, from: Data(json.utf8))
        #expect(quota.limitBytes == 53_687_091_200)
        #expect(quota.fraction > 0.002 && quota.fraction < 0.004)
        #expect(FilesharingAPI.quota().path == "/filesharing/api/quota")
    }

    @Test func lastChunkIsRemainder() {
        let size = Int64(chunk) * 2 + 5
        #expect(FilesharingAPI.chunkRange(index: 2, size: size, chunkSize: chunk).count == 5)
        #expect(FilesharingAPI.chunkRange(index: 0, size: size, chunkSize: chunk).count == chunk)
    }

    @Test func decodesServerRows() throws {
        // Felder wie _send_link_row / _inbox_row im Dienst.
        let json = #"{"ok":true,"links":[{"id":3,"token":"abc","filename":"a.pdf","size_bytes":1200,"created_by":"sebastian","created_at":1797000000.5,"expires_at":-1,"max_downloads":0,"download_count":2,"url":"https://devroeber.de/filesharing/d/abc","expired":false,"own":true}]}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(FilesharingAPI.SendLinksResponse.self, from: Data(json.utf8))
        #expect(response.links.first?.sizeBytes == 1200)
        #expect(response.links.first?.expiresAt == -1)

        let inbox = #"{"ok":true,"files":[{"id":1,"filename":"b.jpg","size_bytes":10,"uploaded_at":1797000000,"receive_link_id":4,"label":null,"expires_at":1797600000,"expired":false,"own":false}]}"#
        let files = try decoder.decode(FilesharingAPI.InboxResponse.self, from: Data(inbox.utf8))
        #expect(files.files.first?.receiveLinkId == 4)
    }

    @Test func chunkEndpointUsesQueryAndBinary() {
        let endpoint = FilesharingAPI.chunk(uploadID: "u1", index: 2, data: Data([1, 2]))
        #expect(endpoint.path == "/filesharing/api/send/upload/u1/chunk?index=2")
        #expect(endpoint.contentType == "application/octet-stream")
    }
}
