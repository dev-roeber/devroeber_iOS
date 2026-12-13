import Foundation
import Testing
@testable import ToolServerMonitor

@Suite struct MonitorHistoryTests {
    @Test func path() {
        #expect(MonitorHistory.path(.cpu, range: .hour) == "charts/cpu?after=-3600&points=120")
        #expect(MonitorHistory.path(.network, range: .day) == "charts/network?after=-86400&points=288")
    }

    @Test func netdataCPUSumsStatesAndUsesMilliseconds() throws {
        let json = #"{"source":"netdata","context":"cpu","data":{"result":{"labels":["time","user","system","iowait"],"data":[[1765620060000,[2.5,0,0],[1.5,0,0],[0.5,0,0]],[1765620000000,[10,0,0],[5,0,0],null]]}}}"#
        let table = try #require(MonitorHistory.parse(Data(json.utf8)))
        #expect(table.labels == ["user", "system", "iowait"])
        let cpu = MonitorHistory.cpuPercent(table)
        #expect(cpu.map(\.value) == [15, 4.5])
        #expect(cpu.first?.time == Date(timeIntervalSince1970: 1_765_620_000))
    }

    @Test func netdataMemoryAndNetwork() throws {
        let ram = #"{"source":"netdata","data":{"result":{"labels":["time","free","used","cached","buffers"],"data":[[1765620000000,[500,0,0],[250,0,0],[200,0,0],[50,0,0]]]}}}"#
        let memory = MonitorHistory.memoryPercent(try #require(MonitorHistory.parse(Data(ram.utf8))))
        #expect(memory.map(\.value) == [25])

        let net = #"{"source":"netdata","data":{"result":{"labels":["time","received","sent"],"data":[[1765620000000,[800,0,0],[-80,0,0]]]}}}"#
        let rates = MonitorHistory.network(try #require(MonitorHistory.parse(Data(net.utf8))))
        #expect(rates.rx.map(\.value) == [100_000])
        #expect(rates.tx.map(\.value) == [10_000])
    }

    @Test func liveBufferFallback() throws {
        let json = #"{"source":"live","context":"cpu","data":[{"time":1000,"cpu":10,"memory":40,"load":0.5,"rx":1000,"tx":500},{"time":1010,"cpu":20,"memory":41,"load":0.6,"rx":3000,"tx":600},{"time":1020,"cpu":30,"memory":42,"load":0.7,"rx":100,"tx":700}]}"#
        let table = try #require(MonitorHistory.parse(Data(json.utf8)))
        #expect(MonitorHistory.cpuPercent(table).map(\.value) == [10, 20, 30])
        #expect(MonitorHistory.memoryPercent(table).map(\.value) == [40, 41, 42])
        let net = MonitorHistory.network(table)
        #expect(net.rx.map(\.value) == [200])          // Zählersprung nach unten verworfen
        #expect(net.tx.map(\.value) == [10, 10])
        #expect(MonitorHistory.load(table).count == 3)
    }

    @Test func rejectsUnknownShapes() {
        #expect(MonitorHistory.parse(Data("[]".utf8)) == nil)
        #expect(MonitorHistory.parse(Data(#"{"data":{"result":{"labels":["x"],"data":[]}}}"#.utf8)) == nil)
    }

    @MainActor @Test func appendingTrimsToRange() {
        let now = Date(timeIntervalSince1970: 10_000)
        let old = MonitorHistory.Point(time: now.addingTimeInterval(-4000), value: 1)
        let recent = MonitorHistory.Point(time: now.addingTimeInterval(-60), value: 2)
        let result = MonitorModel.appending(.init(time: now, value: 3), to: [old, recent], range: .hour)
        #expect(result.map(\.value) == [2, 3])
    }
}
