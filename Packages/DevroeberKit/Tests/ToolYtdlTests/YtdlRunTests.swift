import Foundation
import Testing
@testable import ToolYtdl

@Suite struct YtdlRunTests {
    @Test func parsesRunList() {
        let json = #"[{"run_id":"20261212-1","url":"https://youtu.be/x","mode":"mp3","updated":1797.5,"jobs":{"abc":{"id":"abc","title":"Lied","status":"running","percent":42.5,"speed":"1.2MiB/s","eta":"00:10"},"def":{"title":"Fertig","status":"completed"}}},{"run_id":"r2","mode":"video","finished":1797,"jobs_summarized":true,"job_counts":{"completed":250,"failed":3},"jobs":{}}]"#
        let runs = YtdlRun.list(from: Data(json.utf8))
        #expect(runs.count == 2)
        #expect(runs[0].isActive)
        #expect(runs[0].doneCount == 1)
        let running = runs[0].jobs.first { $0.id == "abc" }
        #expect(running?.percent == 42.5)
        #expect(runs[0].jobs.first { $0.id == "def" }?.canDownload == true)
        #expect(!runs[1].isActive)
        #expect(runs[1].totalCount == 253)
    }

    @Test func jobBodyAndDownloadPath() throws {
        let endpoint = try YtdlAPI.startJob(url: "https://a.b/c", mode: .video, quality: "720", playlist: false)
        #expect(endpoint.path == "/ytdl/api/jobs")
        let body = try JSONSerialization.jsonObject(with: endpoint.body ?? Data()) as? [String: Any]
        #expect(body?["mode"] as? String == "video")
        #expect(body?["quality"] as? String == "720")
        #expect(YtdlAPI.downloadPath(runID: "r1", jobID: "a b") == "/ytdl/api/jobs/r1/download?job_id=a%20b")
    }

    @Test func percentAsString() {
        #expect(YtdlRun.number("12.5%") == 12.5)
    }
}
