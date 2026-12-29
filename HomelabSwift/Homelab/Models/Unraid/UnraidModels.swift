import Foundation

// GraphQL BigInt values can arrive as strings or JSON numbers.
struct UnraidScalar: Decodable {
    let text: String

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let string = try? value.decode(String.self) {
            text = string
        } else {
            text = String(try value.decode(Int64.self))
        }
    }

    static func bytes(_ value: Double?) -> String {
        guard let value, value >= 0, value < Double(Int64.max) else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary)
    }

    var capacity: String { Self.bytes(Double(text).map { $0 * 1024 }) }
}

struct UnraidSnapshot: Decodable {
    struct Storage: Decodable {
        struct ParityCheck: Decodable {
            let status: String?
            let progress, errors: Int?
            let running, paused: Bool?

            var isPaused: Bool { paused == true || status == "PAUSED" }
            var isRunning: Bool { running == true || status == "RUNNING" }
        }
        let parityCheckStatus: ParityCheck?
        struct Capacity: Decodable {
            struct Kilobytes: Decodable {
                let free, used, total: UnraidScalar?
            }
            let kilobytes: Kilobytes?
        }
        let state: String?
        let capacity: Capacity?
        let parities, disks, caches: [Disk]?
    }

    struct Disk: Decodable {
        let name, device, status, type: String?
        let size, numErrors: UnraidScalar?
        let temp: Int?
    }

    struct Docker: Decodable {
        struct Container: Decodable {
            let id: String?
            let names: [String]?
            let image, state, status: String?
        }
        let containers: [Container]?
    }

    struct VMs: Decodable {
        struct Domain: Decodable {
            let id: String?
            let name, state: String?
        }
        let domains: [Domain]?
    }

    struct Info: Decodable {
        struct OS: Decodable { let hostname, platform, distro, release: String? }
        struct CPU: Decodable {
            let brand: String?
            let cores: Int?
        }
        struct Memory: Decodable {
            struct Module: Decodable { let size: UnraidScalar? }
            let layout: [Module]?

            var formatted: String {
                guard let layout, !layout.isEmpty else { return "—" }
                let sizes = layout.compactMap { $0.size.flatMap { Double($0.text) } }
                return sizes.count == layout.count ? UnraidScalar.bytes(sizes.reduce(0, +)) : "—"
            }
        }
        let os: OS?
        let cpu: CPU?
        let memory: Memory?
    }

    let array: Storage?
    let docker: Docker?
    let vms: VMs?
    let info: Info?

    var usage: String {
        let kb = array?.capacity?.kilobytes
        return (kb?.used?.capacity ?? "—") + " / " + (kb?.total?.capacity ?? "—")
    }

    var running: String {
        guard let containers = docker?.containers else { return "—" }
        return "\(containers.filter { $0.state == "RUNNING" }.count)/\(containers.count)"
    }
}
