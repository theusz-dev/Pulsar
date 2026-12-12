import Darwin
import Foundation
import IOKit.ps
import SystemConfiguration
import os

enum MemoryPressure: Sendable {
    case normal, warning, critical
}

struct SystemReading: Sendable {
    let cpuUsage: Double?
    let cpuCoreUsage: [Double]
    let memoryUsed: UInt64?
    let memoryTotal: UInt64
    let memoryCompressed: UInt64?
    let memoryPressure: MemoryPressure?
    let diskFree: UInt64?
    let diskUsed: UInt64?
    let diskTotal: UInt64?
    let networkDownload: Double?
    let networkUpload: Double?
    let batteryPercentage: Double?
    let batteryIsCharging: Bool
    let batteryOnAC: Bool
    let batteryCelsius: Double?
    let processorCount: Int
    let superCoreCount: Int?
    let performanceCoreCount: Int?
    let efficiencyCoreCount: Int?
    let uptime: TimeInterval
    let thermalState: ProcessInfo.ThermalState
}

// Keep each instance on one sampling queue so successive counters have a stable order.
final class SystemMetrics {
    static let maximumSamplingGap: Duration = .seconds(5)

    private let process = ProcessInfo.processInfo
    private let host = mach_host_self()
    private let pressureSource = DispatchSource.makeMemoryPressureSource(
        eventMask: [.normal, .warning, .critical],
        queue: .global(qos: .utility)
    )
    private let lastPressure = OSAllocatedUnfairLock<MemoryPressure?>(initialState: nil)
    private let coreCounts = SystemMetrics.readCoreCounts()
    private let pageSize: UInt64
    private let startupVolume = FileManager.default.fileExists(atPath: "/System/Volumes/Data")
        ? "/System/Volumes/Data"
        : "/"

    private lazy var batteryTemperature = BatteryTemperatureSensor()
    private var previousCPU: (time: ContinuousClock.Instant, ticks: [UInt32])?
    private var previousNetwork: NetworkSnapshot?

    init() {
        var kernelPageSize: vm_size_t = 0
        if host_page_size(host, &kernelPageSize) == KERN_SUCCESS, kernelPageSize > 0 {
            pageSize = UInt64(kernelPageSize)
        } else {
            pageSize = UInt64(getpagesize())
        }
        pressureSource.setEventHandler { [weak pressureSource, lastPressure] in
            guard let events = pressureSource?.data else { return }
            let pressure: MemoryPressure
            if events.contains(.critical) {
                pressure = .critical
            } else if events.contains(.warning) {
                pressure = .warning
            } else if events.contains(.normal) {
                pressure = .normal
            } else {
                return
            }
            lastPressure.withLock { $0 = pressure }
        }
        pressureSource.activate()
    }

    deinit {
        pressureSource.cancel()
        mach_port_deallocate(mach_task_self_, host)
    }

    func read() -> SystemReading {
        let cpu = readCPU()
        let memory = readMemory()
        let disk = readDisk()
        let network = readNetwork()
        let battery = Self.readBattery()

        return SystemReading(
            cpuUsage: cpu.total,
            cpuCoreUsage: cpu.cores,
            memoryUsed: memory?.used,
            memoryTotal: process.physicalMemory,
            memoryCompressed: memory?.compressed,
            memoryPressure: readMemoryPressure(),
            diskFree: disk?.free,
            diskUsed: disk?.used,
            diskTotal: disk?.total,
            networkDownload: network?.download,
            networkUpload: network?.upload,
            batteryPercentage: battery.percentage,
            batteryIsCharging: battery.charging,
            batteryOnAC: battery.onAC,
            // Desktop Macs have no battery, so skip the sensor query there.
            batteryCelsius: battery.percentage == nil ? nil : batteryTemperature.read(),
            processorCount: process.processorCount,
            superCoreCount: coreCounts.superCores,
            performanceCoreCount: coreCounts.performance,
            efficiencyCoreCount: coreCounts.efficiency,
            uptime: Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000,
            thermalState: process.thermalState
        )
    }

    private func readCPU() -> (total: Double?, cores: [Double]) {
        var processors: natural_t = 0
        var info: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        let result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &processors, &info, &count)
        guard result == KERN_SUCCESS, let info else {
            return (nil, [])
        }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(count) * MemoryLayout<integer_t>.stride))
        }

        let states = Int(CPU_STATE_MAX)
        guard processors > 0, Int(count) == Int(processors) * states else {
            return (nil, [])
        }
        let current = UnsafeBufferPointer(start: info, count: Int(count)).map(UInt32.init(bitPattern:))
        let time = ContinuousClock.now
        let baseline = previousCPU
        previousCPU = (time, current)
        guard let baseline, baseline.ticks.count == current.count,
              baseline.time.duration(to: time) <= Self.maximumSamplingGap else {
            return (nil, [])
        }
        let previous = baseline.ticks

        var totalBusy: UInt64 = 0
        var totalTicks: UInt64 = 0
        var cores: [Double] = []
        cores.reserveCapacity(Int(processors))
        for core in 0..<Int(processors) {
            let offset = core * states
            let user = offset + Int(CPU_STATE_USER)
            let system = offset + Int(CPU_STATE_SYSTEM)
            let nice = offset + Int(CPU_STATE_NICE)
            let idle = offset + Int(CPU_STATE_IDLE)
            let busyTicks = UInt64(current[user] &- previous[user])
                + UInt64(current[system] &- previous[system])
                + UInt64(current[nice] &- previous[nice])
            let ticks = busyTicks + UInt64(current[idle] &- previous[idle])
            totalBusy += busyTicks
            totalTicks += ticks
            cores.append(ticks > 0 ? Double(busyTicks) / Double(ticks) : 0)
        }

        guard totalTicks > 0 else { return (nil, []) }
        return (Double(totalBusy) / Double(totalTicks), cores)
    }

    private func readMemory() -> (used: UInt64, compressed: UInt64)? {
        var stats = vm_statistics64()
        let capacity = MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        // Match the Activity Monitor categories: app, wired, and physically compressed memory.
        let appPages = UInt64(max(Int64(stats.internal_page_count) - Int64(stats.purgeable_count), 0))
        let compressedPages = UInt64(stats.compressor_page_count)
        let usedPages = appPages + UInt64(stats.wire_count) + compressedPages
        return (min(usedPages * pageSize, process.physicalMemory), compressedPages * pageSize)
    }

    private func readMemoryPressure() -> MemoryPressure? {
        switch Self.readInteger("kern.memorystatus_vm_pressure_level") {
        case Int(DispatchSource.MemoryPressureEvent.normal.rawValue): return .normal
        case Int(DispatchSource.MemoryPressureEvent.warning.rawValue): return .warning
        case Int(DispatchSource.MemoryPressureEvent.critical.rawValue): return .critical
        default: return lastPressure.withLock { $0 }
        }
    }

    private func readDisk() -> (free: UInt64, used: UInt64, total: UInt64)? {
        var stats = statfs()
        guard statfs(startupVolume, &stats) == 0, stats.f_blocks > 0, stats.f_bsize > 0 else { return nil }

        let blockSize = UInt64(stats.f_bsize)
        let freeBlocks = min(stats.f_bfree, stats.f_blocks)
        let availableBlocks = min(stats.f_bavail, freeBlocks)
        return (
            free: availableBlocks * blockSize,
            used: (stats.f_blocks - freeBlocks) * blockSize,
            total: stats.f_blocks * blockSize
        )
    }

    private struct NetworkSnapshot {
        struct Interface: Hashable {
            let name: String
            let index: Int32
        }

        struct Counters {
            let download: UInt64
            let upload: UInt64
        }

        let time: ContinuousClock.Instant
        let interfaces: [Interface: Counters]
    }

    private func readNetwork() -> (download: Double, upload: Double)? {
        let previous = previousNetwork
        let current = Self.readNetworkSnapshot()
        previousNetwork = current
        guard let previous, let current, current.time > previous.time,
              current.interfaces.count == previous.interfaces.count else { return nil }
        let elapsed = previous.time.duration(to: current.time)
        guard elapsed <= Self.maximumSamplingGap else { return nil }

        var download: Double = 0
        var upload: Double = 0
        for (interface, counter) in current.interfaces {
            guard let baseline = previous.interfaces[interface],
                  counter.download >= baseline.download,
                  counter.upload >= baseline.upload else { return nil }
            download += Double(counter.download - baseline.download)
            upload += Double(counter.upload - baseline.upload)
        }

        let duration = elapsed / .seconds(1)
        return (download / duration, upload / duration)
    }

    private static func readNetworkSnapshot() -> NetworkSnapshot? {
        guard let hardware = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return nil }

        let start = ContinuousClock.now
        var counters: [NetworkSnapshot.Interface: NetworkSnapshot.Counters] = [:]
        for adapter in hardware {
            guard let type = SCNetworkInterfaceGetInterfaceType(adapter),
                  type == kSCNetworkInterfaceTypeEthernet || type == kSCNetworkInterfaceTypeIEEE80211,
                  let bsdName = SCNetworkInterfaceGetBSDName(adapter) else { continue }

            let name = bsdName as String
            guard let index = Int32(exactly: if_nametoindex(name)), index > 0 else { continue }

            // This MIB returns full-width byte counts. The routing-table API can round and truncate them.
            var mib = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, index, IFDATA_GENERAL]
            var data = ifmibdata()
            var size = MemoryLayout<ifmibdata>.size
            guard sysctl(&mib, u_int(mib.count), &data, &size, nil, 0) == 0 else {
                if errno == ENOENT || errno == ENXIO { continue }
                return nil
            }
            guard size == MemoryLayout<ifmibdata>.size else { return nil }

            let interface = NetworkSnapshot.Interface(name: name, index: index)
            counters[interface] = NetworkSnapshot.Counters(
                download: data.ifmd_data.ifi_ibytes,
                upload: data.ifmd_data.ifi_obytes
            )
        }

        let elapsed = start.duration(to: .now)
        return NetworkSnapshot(time: start.advanced(by: elapsed / 2), interfaces: counters)
    }

    private static func readBattery() -> (percentage: Double?, charging: Bool, onAC: Bool) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return (nil, false, false)
        }
        let source = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() as String?
        let onAC = source == kIOPSACPowerValue
        let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as [AnyObject]? ?? []

        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue()
                as? [String: Any],
                values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                values[kIOPSIsPresentKey] as? Bool != false else {
                continue
            }
            let charging = values[kIOPSIsChargingKey] as? Bool ?? false
            guard let current = values[kIOPSCurrentCapacityKey] as? Double,
                  let maximum = values[kIOPSMaxCapacityKey] as? Double,
                  current >= 0, maximum > 0 else {
                return (nil, charging, onAC)
            }
            return (min(current / maximum, 1), charging, onAC)
        }

        return (nil, false, onAC)
    }

    private static func readCoreCounts() -> (superCores: Int?, performance: Int?, efficiency: Int?) {
        var superCores: Int?
        var performance: Int?
        var efficiency: Int?
        guard let levels = readInteger("hw.nperflevels"), levels > 1 else { return (nil, nil, nil) }
        for level in 0..<levels {
            let prefix = "hw.perflevel\(level)"
            guard let name = readString("\(prefix).name"),
                  let count = readInteger("\(prefix).physicalcpu"), count > 0 else { continue }
            switch name {
            case "Super": superCores = (superCores ?? 0) + count
            case "Performance": performance = (performance ?? 0) + count
            case "Efficiency": efficiency = (efficiency ?? 0) + count
            default: continue
            }
        }
        return (superCores, performance, efficiency)
    }

    private static func readInteger(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0,
              size == MemoryLayout<Int32>.size else { return nil }
        return Int(value)
    }

    private static func readString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
        return String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
}
