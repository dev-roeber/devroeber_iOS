import Foundation
import Testing
@testable import Core

@Suite struct JobsSummaryTests {
    @Test func countsActiveYtdlJobs() {
        let json = #"[{"run_id":"a","finished":null,"jobs":{"1":{"status":"running"},"2":{"status":"completed"},"3":{"status":"queued"}}},{"run_id":"b","finished":1700000000,"jobs":{"1":{"status":"running"}}},{"run_id":"c","jobs_summarized":true,"job_counts":{"queued":4,"completed":10}}]"#
        #expect(JobsSummary.countYtdl(Data(json.utf8)) == 6)
    }

    @Test func countsDiktatAndUpscaler() {
        let json = #"{"jobs":[{"status":"processing"},{"status":"done"},{"status":"waiting_for_pc"}]}"#
        #expect(JobsSummary.countJobs(Data(json.utf8), active: JobsSummary.diktatActive) == 1)
        #expect(JobsSummary.countJobs(Data(json.utf8), active: JobsSummary.upscalerActive) == 2)
        #expect(JobsSummary.countJobs(Data("[]".utf8), active: JobsSummary.diktatActive) == nil)
    }

    @Test func totalAndBreakdown() {
        let summary = JobsSummary(ytdl: 2, diktat: 1, upscaler: nil)
        #expect(summary.total == 3)
        #expect(summary.breakdown == "ytdl 2 · Diktat 1")
        #expect(JobsSummary().total == nil)
    }
}
