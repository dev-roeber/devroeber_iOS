import Foundation
import Testing
@testable import ToolUpscaler

@Suite struct UpscalerAPITests {
    @Test func contentRangeHeader() {
        #expect(UpscalerAPI.contentRange(offset: 0, length: 10, total: 25) == "bytes 0-9/25")
        let endpoint = UpscalerAPI.chunk(uploadID: "abc", offset: 10, data: Data(count: 5), total: 15)
        #expect(endpoint.path == "/upscaler/api/uploads/abc/chunk")
        #expect(endpoint.headers["Content-Range"] == "bytes 10-14/15")
        #expect(endpoint.contentType == "application/octet-stream")
    }

    @Test func decodesJobListFromServer() throws {
        let json = #"{"ok":true,"jobs":[{"id":"20261212-120000-abcdef","filename":"bild.jpg","media_type":"photo","scale":4,"face_restore":false,"quality_mode":"quality","model":"general","output_format":"png","codec":"h264","target_width":null,"target_height":null,"status":"processing","progress":42.5,"error":null,"pause_pending":false,"created":1797000000.5,"updated":1797000010,"duration_seconds":null,"started_at":1797000001,"telemetry":{"phase":"upscaling","fps":3,"frames_done":10,"frames_total":100,"eta_seconds":30},"result_size_bytes":null,"downloadable":false,"result_expired":false,"preview_before":true,"preview_after":false}]}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(UpscalerAPI.JobsResponse.self, from: Data(json.utf8))
        let job = try #require(response.jobs.first)
        #expect(job.isActive)
        #expect(!job.canDownload)
        #expect(job.telemetry?.framesTotal == 100)
        #expect(job.previewBefore == true)
        #expect(job.statusLabel == "rechnet")
    }

    @Test func decodesGPUStatusTolerantly() throws {
        let json = #"{"pc_online":true,"gpu":{"name":"x"},"gpu_metrics":{"utilization_percent":87,"memory_used_mib":4096,"memory_total_mib":8192},"age_seconds":1.2,"stale":false,"available":true,"ok":true}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let status = try decoder.decode(UpscalerAPI.GPUStatus.self, from: Data(json.utf8))
        #expect(status.pcOnline)
        #expect(status.gpu == nil)
        #expect(status.gpuMetrics?.utilizationPercent == 87)
    }

    @Test func jobBodyAndMediaType() throws {
        var options = UpscalerAPI.Options()
        options.scale = 2
        let endpoint = try UpscalerAPI.createJob(uploadID: "u1", mediaType: .video, options: options)
        let body = try JSONSerialization.jsonObject(with: endpoint.body ?? Data()) as? [String: Any]
        #expect(body?["media_type"] as? String == "video")
        #expect(body?["scale"] as? Int == 2)
        #expect(UpscalerAPI.mediaType(forFilename: "IMG_1.JPG") == .photo)
        #expect(UpscalerAPI.mediaType(forFilename: "clip.mov") == .video)
        #expect(UpscalerAPI.mediaType(forFilename: "doc.pdf") == nil)
    }
}
