import Foundation
import Testing
@testable import ToolDiktat

@Suite struct DiktatAPITests {
    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    @Test func decodesJobsFromServer() throws {
        let json = #"{"jobs":[{"id":"abc123def456","filename":"memo.m4a","status":"processing","phase":"Abschnitt 2/5","progress":40.0,"chunks_done":2,"chunks_total":5,"backend":"pc","error":null,"dictation_id":null,"created":1797000000.1,"phases_json":"{}","speakers":null,"live":false,"resumable":false}]}"#
        let jobs = try decoder.decode(DiktatAPI.JobsResponse.self, from: Data(json.utf8)).jobs
        #expect(jobs.first?.isActive == true)
        #expect(jobs.first?.chunksTotal == 5)
        #expect(jobs.first?.statusLabel == "Abschnitt 2/5")
    }

    @Test func decodesDictationWithSpeakers() throws {
        let json = #"{"id":"d1","owner":"sebastian","title":"Notiz","created":1797000000,"updated":null,"source":"live","duration_s":62.5,"backend":"pc","text_raw":"A: Hallo","text_clean":null,"clean_style":null,"vault_path":null,"segments_json":"[]","speakers_json":"{\"0\":\"A\",\"1\":\"B\"}"}"#
        let dictation = try decoder.decode(DiktatAPI.Dictation.self, from: Data(json.utf8))
        #expect(dictation.durationS == 62.5)
        #expect(dictation.speakers == ["0": "A", "1": "B"])
    }

    @Test func multipartBody() {
        let body = DiktatAPI.multipart(boundary: "XX", fields: ["speakers": "off", "language": "de"],
                                       file: (field: "file", filename: "a.m4a", data: Data("123".utf8)))
        let text = String(decoding: body, as: UTF8.self)
        #expect(text.hasPrefix("--XX\r\nContent-Disposition: form-data; name=\"language\"\r\n\r\nde\r\n"))
        #expect(text.contains("name=\"file\"; filename=\"a.m4a\"\r\nContent-Type: application/octet-stream\r\n\r\n123\r\n--XX--\r\n"))
    }

    @Test func paths() {
        #expect(DiktatAPI.dictations(query: "a&b").path == "/diktat/api/dictations?q=a%26b")
        #expect(DiktatAPI.dictations(query: " ").path == "/diktat/api/dictations")
        #expect(DiktatAPI.exportPath("d1", markdown: true, clean: false) == "/diktat/api/dictations/d1/export?fmt=md&version=raw")
    }
}
