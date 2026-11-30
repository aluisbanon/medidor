import Foundation
import Darwin
import IOKit
import IOKit.ps

// MARK: - CPU

struct CPUSample {
    var total: Double = 0
    var user: Double = 0
    var system: Double = 0
    var cores: [Double] = []
}

final class CPUSampler {
    private typealias Ticks = (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)
    private var prev: [Ticks] = []

    func sample() -> CPUSample? {
        var numCPU: natural_t = 0
        var infoPtr: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPU, &infoPtr, &count) == KERN_SUCCESS,
              let info = infoPtr else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(count) * MemoryLayout<integer_t>.stride))
        }

        let stride = Int(CPU_STATE_MAX)
        var current: [Ticks] = []
        for i in 0..<Int(numCPU) {
            let base = i * stride
            current.append((UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                            UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                            UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                            UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])))
        }
        defer { prev = current }
        guard prev.count == current.count else { return nil }

        var out = CPUSample()
        var sumUser = 0.0, sumSys = 0.0, sumAll = 0.0
        for (p, c) in zip(prev, current) {
            let u = Double(c.user &- p.user) + Double(c.nice &- p.nice)
            let s = Double(c.system &- p.system)
            let idle = Double(c.idle &- p.idle)
            let all = u + s + idle
            out.cores.append(all > 0 ? (u + s) / all : 0)
            sumUser += u; sumSys += s; sumAll += all
        }
        if sumAll > 0 {
            out.user = sumUser / sumAll
            out.system = sumSys / sumAll
            out.total = out.user + out.system
        }
        return out
    }
}

// MARK: - Memoria

struct MemorySample {
    var total: Double = 0
    var app: Double = 0
    var wired: Double = 0
    var compressed: Double = 0
    var cached: Double = 0
    var swapUsed: Double = 0
    var swapTotal: Double = 0
    /// 1 normal, 2 aviso, 4 crítica
    var pressure: Int = 1
    var used: Double { app + wired + compressed }
    var fraction: Double { total > 0 ? used / total : 0 }
}

func sampleMemory() -> MemorySample? {
    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
    let kr = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
        }
    }
    guard kr == KERN_SUCCESS else { return nil }

    var pageSize: vm_size_t = 0
    host_page_size(mach_host_self(), &pageSize)
    let p = Double(pageSize)

    var m = MemorySample()
    m.total = Double(ProcessInfo.processInfo.physicalMemory)
    m.app = max(0, Double(stats.internal_page_count) - Double(stats.purgeable_count)) * p
    m.wired = Double(stats.wire_count) * p
    m.compressed = Double(stats.compressor_page_count) * p
    m.cached = (Double(stats.external_page_count) + Double(stats.purgeable_count)) * p

    var swap = xsw_usage()
    var size = MemoryLayout<xsw_usage>.size
    if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 {
        m.swapUsed = Double(swap.xsu_used)
        m.swapTotal = Double(swap.xsu_total)
    }
    var level: Int32 = 1
    size = MemoryLayout<Int32>.size
    if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
        m.pressure = Int(level)
    }
    return m
}

// MARK: - Red

final class NetworkSampler {
    private var prev: [String: (rx: UInt32, tx: UInt32)] = [:]
    private var prevTime: TimeInterval = 0

    /// Bytes por segundo (bajada, subida) sumando las interfaces físicas en*.
    func sample() -> (down: Double, up: Double)? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        var current: [String: (rx: UInt32, tx: UInt32)] = [:]
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK), let data = ifa.ifa_data {
                let name = String(cString: ifa.ifa_name)
                if name.hasPrefix("en") {
                    let d = data.assumingMemoryBound(to: if_data.self).pointee
                    current[name] = (d.ifi_ibytes, d.ifi_obytes)
                }
            }
            ptr = ifa.ifa_next
        }

        let now = ProcessInfo.processInfo.systemUptime
        defer { prev = current; prevTime = now }
        guard prevTime > 0, now > prevTime else { return nil }

        var rx = 0.0, tx = 0.0
        for (name, c) in current {
            guard let p = prev[name] else { continue }
            rx += Double(c.rx &- p.rx)   // contadores de 32 bits: la resta con desbordamiento cubre la vuelta
            tx += Double(c.tx &- p.tx)
        }
        let dt = now - prevTime
        return (rx / dt, tx / dt)
    }
}

// MARK: - GPU

/// Uso de GPU (0...1) leído de IOAccelerator; no necesita permisos.
func sampleGPU() -> Double? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
    else { return nil }
    defer { IOObjectRelease(iterator) }

    var result: Double?
    var service = IOIteratorNext(iterator)
    while service != 0 {
        if let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [String: Any],
           let util = stats["Device Utilization %"] as? NSNumber {
            result = max(result ?? 0, util.doubleValue / 100)
        }
        IOObjectRelease(service)
        service = IOIteratorNext(iterator)
    }
    return result
}

// MARK: - Disco

final class DiskIOSampler {
    private var prev: (read: UInt64, write: UInt64, time: TimeInterval)?

    /// Bytes por segundo (lectura, escritura) de todos los discos.
    func sample() -> (read: Double, write: Double)? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }

        var read: UInt64 = 0, write: UInt64 = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            if let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any] {
                read &+= (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                write &+= (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }

        let now = ProcessInfo.processInfo.systemUptime
        defer { prev = (read, write, now) }
        guard let p = prev, now > p.time, read >= p.read, write >= p.write else { return nil }
        let dt = now - p.time
        return (Double(read - p.read) / dt, Double(write - p.write) / dt)
    }
}

func sampleDiskSpace() -> (free: Double, total: Double)? {
    let url = URL(fileURLWithPath: "/")
    guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
          let total = v.volumeTotalCapacity,
          let free = v.volumeAvailableCapacityForImportantUsage else { return nil }
    return (Double(free), Double(total))
}

// MARK: - Batería

struct BatterySample {
    var percent: Double
    var charging: Bool
    var onAC: Bool
    var charged: Bool
    var minutesLeft: Int?
}

func sampleBattery() -> BatterySample? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for source in list {
        guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
              (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
        let current = d[kIOPSCurrentCapacityKey] as? Int ?? 0
        let maximum = max(1, d[kIOPSMaxCapacityKey] as? Int ?? 100)
        let charging = d[kIOPSIsChargingKey] as? Bool ?? false
        let minutes = d[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
        return BatterySample(
            percent: Double(current) / Double(maximum),
            charging: charging,
            onAC: (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue,
            charged: d[kIOPSIsChargedKey] as? Bool ?? false,
            minutesLeft: (minutes ?? -1) > 0 ? minutes : nil
        )
    }
    return nil
}

// MARK: - Procesos

struct ProcInfo: Identifiable {
    let id: Int
    let name: String
    let cpu: Double      // % de un núcleo, como en Monitor de Actividad
    let memory: Double   // bytes
}

/// Los procesos que más CPU usan, vía /bin/ps (viene con macOS).
func topProcesses(limit: Int = 6) -> [ProcInfo] {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/ps")
    task.arguments = ["-Aceo", "pid=,pcpu=,rss=,comm=", "-r"]
    task.environment = ["LC_ALL": "C"]
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = FileHandle.nullDevice
    guard (try? task.run()) != nil else { return [] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()

    let me = ProcessInfo.processInfo.processIdentifier
    var out: [ProcInfo] = []
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
        let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
        guard parts.count == 4, let pid = Int(parts[0]), let cpu = Double(parts[1]), let rss = Double(parts[2]) else { continue }
        if pid == me { continue }
        out.append(ProcInfo(id: pid, name: String(parts[3]), cpu: cpu, memory: rss * 1024))
        if out.count == limit { break }
    }
    return out
}
