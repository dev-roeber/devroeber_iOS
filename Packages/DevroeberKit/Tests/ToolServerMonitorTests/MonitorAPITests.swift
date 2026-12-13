import Foundation
import Testing
@testable import ToolServerMonitor

@Suite struct MonitorAPITests {
    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    @Test func baseAndURLs() {
        let base = MonitorAPI.base(from: URL(string: "https://devroeber.tail71a8bc.ts.net:8452/server/")!)
        #expect(base.absoluteString == "https://devroeber.tail71a8bc.ts.net:8452/server/api/v1")
        #expect(MonitorAPI.url(base: base, path: "processes?limit=40&sort=cpu").absoluteString
                == "https://devroeber.tail71a8bc.ts.net:8452/server/api/v1/processes?limit=40&sort=cpu")
        #expect(MonitorAPI.cookieHeader(sessionID: "abc") == "ytdl_session=abc")
    }

    @Test func decodesSummary() throws {
        let json = #"{"host":"devroeber","platform":"Linux","kernel":"6.8","boot_time":1,"uptime_seconds":90061,"cpu":{"percent":12.5,"cores":8,"per_core":[10,15],"states":{"user":5.0},"frequency_mhz":3400,"temperature_c":48.0},"load":{"1m":0.5,"5m":0.4,"15m":0.3},"memory":{"total":34359738368,"available":1,"used":2,"free":3,"cached":0,"buffers":0,"percent":41.2,"swap_total":0,"swap_used":0},"network":{"rx_bytes":10,"tx_bytes":20,"rx_packets":1,"tx_packets":2},"disk_io":{"read_bytes":1,"write_bytes":2,"read_count":1,"write_count":1},"mounts":[{"mountpoint":"/","device":"/dev/nvme0n1p2","filesystem":"ext4","total":100,"used":40,"free":60,"percent":40.0}]}"#
        let summary = try decoder.decode(MonitorAPI.Summary.self, from: Data(json.utf8))
        #expect(summary.cpu.perCore?.count == 2)
        #expect(summary.load.fifteen == 0.3)
        #expect(summary.mounts?.first?.mountpoint == "/")
        #expect(summary.diskIo?.writeBytes == 2)
    }

    @Test func decodesPodmanContainers() throws {
        let json = #"{"containers":[{"Id":"abc123","Names":["caddy-pub"],"Image":"docker.io/caddy:2","State":"running","Status":"Up 3 days","Ports":null}]}"#
        let list = try decoder.decode(MonitorAPI.ContainersResponse.self, from: Data(json.utf8)).containers
        #expect(list.first?.name == "caddy-pub")
        #expect(list.first?.isRunning == true)
    }
}
