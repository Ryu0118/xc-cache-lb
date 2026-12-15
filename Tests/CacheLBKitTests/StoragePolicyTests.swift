@testable import CacheLBKit
import Testing

@Suite("The floor of free disk space the storage policy asks for")
struct StoragePolicyTests {
    private static let gib: Int64 = 1 << 30
    private static let tib: Int64 = 1 << 40

    @Test("No floor is configured unless one is asked for: nil means the default, not zero")
    func floorIsUnsetByDefault() {
        #expect(StoragePolicy().minFreeBytes == nil)
    }

    // kills: treating 0 as unset, maxing an explicit value with the default, and taking the default's volume rule for an explicit value
    @Test("An explicit floor is returned as it is, whatever the volume size, and 0 is a floor of nothing", arguments: [
        FloorCase(minFree: 0, volume: 1 << 40, expected: 0),
        FloorCase(minFree: 0, volume: nil, expected: 0),
        FloorCase(minFree: 7 << 30, volume: 1 << 40, expected: 7 << 30),
        FloorCase(minFree: 100 << 30, volume: nil, expected: 100 << 30),
        FloorCase(minFree: 1, volume: 500 << 30, expected: 1),
    ])
    func explicitFloor(_ scenario: FloorCase) {
        #expect(StoragePolicy(minFreeBytes: scenario.minFree).minimumFreeBytes(volumeBytes: scenario.volume) == scenario.expected)
    }

    // kills: min instead of max, a divisor other than 10, an off-by-one at the 500 GiB crossover, and a crash or zero for an unknown volume
    @Test("By default the floor is the larger of 50 GiB and a tenth of the volume, and 50 GiB when the volume is unknown", arguments: [
        FloorCase(minFree: nil, volume: nil, expected: 50 << 30),
        FloorCase(minFree: nil, volume: 0, expected: 50 << 30),
        FloorCase(minFree: nil, volume: 100 << 30, expected: 50 << 30),
        FloorCase(minFree: nil, volume: (500 << 30) - 10, expected: 50 << 30),
        FloorCase(minFree: nil, volume: 500 << 30, expected: 50 << 30),
        FloorCase(minFree: nil, volume: (500 << 30) + 10, expected: (50 << 30) + 1),
        FloorCase(minFree: nil, volume: 1 << 40, expected: (1 << 40) / 10),
        FloorCase(minFree: nil, volume: 2 << 40, expected: (2 << 40) / 10),
    ])
    func defaultFloor(_ scenario: FloorCase) {
        #expect(StoragePolicy().minimumFreeBytes(volumeBytes: scenario.volume) == scenario.expected)
    }

    struct FloorCase: CustomTestStringConvertible, Sendable {
        let minFree: Int64?
        let volume: Int64?
        let expected: Int64
        var testDescription: String {
            "minFree \(minFree.map(String.init) ?? "nil"), volume \(volume.map(String.init) ?? "nil") -> \(expected)"
        }
    }
}
