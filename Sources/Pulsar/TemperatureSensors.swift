import Darwin
import Foundation
import IOKit
import IOKit.hidsystem

enum TemperatureScope: Equatable, Sendable {
    case cpu, chip
}

enum TemperatureBackend: Equatable, Sendable {
    case smc, hid
}

struct TemperatureReading: Sendable {
    let celsius: Double
    let scope: TemperatureScope
    let source: String
    let sensorCount: Int
    let backend: TemperatureBackend
}

/// Owned by the sampling queue. Report the warmest readable sensor at each sample.
final class TemperatureSensors {
    private let smc = SMCTemperatureReader()
    private lazy var hid = HIDTemperatureReader()

    func read() -> TemperatureReading? {
        smc?.read() ?? hid?.read()
    }
}

/// Owned by the sampling queue. Report the warmest of the battery's gas gauge sensors at each sample.
/// macOS no longer publishes a temperature in AppleSmartBattery, so this reads the HID sensors.
final class BatteryTemperatureSensor {
    private let hid = HIDTemperatureReader()

    func read() -> Double? {
        hid?.readings { $0.hasPrefix("gas gauge battery") }.map(\.celsius).max()
    }
}

private final class SMCTemperatureReader {
    private struct Sensor {
        let name: String
        let key: UInt32
        let dataSize: UInt32
        let dataType: UInt32
    }

    // Offsets in the 80-byte AppleSMC key request sent to user client selector 2.
    private enum Wire {
        static let size = 80
        static let selector: UInt32 = 2
        static let key = 0
        static let dataSize = 28
        static let dataType = 32
        static let result = 40
        static let command = 42
        static let payload = 48
        static let readValue: UInt8 = 5
        static let readMetadata: UInt8 = 9
    }

    private let connection: io_connect_t
    private let sensors: [Sensor]

    init?() {
        let names = Self.cpuKeys
        guard !names.isEmpty else { return nil }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }

        let sensors: [Sensor] = names.compactMap { name in
            let key = Self.fourCC(name)
            guard let reply = Self.request(connection, key: key, command: Wire.readMetadata) else { return nil }
            let dataSize = Self.uint32(reply, at: Wire.dataSize)
            let dataType = Self.uint32(reply, at: Wire.dataType)
            guard (dataSize == 4 && dataType == Self.floatType)
                || (dataSize == 2 && dataType == Self.fixedPointType) else { return nil }
            return Sensor(name: name, key: key, dataSize: dataSize, dataType: dataType)
        }
        guard !sensors.isEmpty else {
            IOServiceClose(connection)
            return nil
        }
        self.connection = connection
        self.sensors = sensors
    }

    deinit {
        IOServiceClose(connection)
    }

    func read() -> TemperatureReading? {
        let readings = sensors.compactMap { sensor -> (celsius: Double, name: String)? in
            guard let reply = Self.request(connection, key: sensor.key, command: Wire.readValue,
                                           dataSize: sensor.dataSize) else { return nil }
            let celsius: Double
            if sensor.dataType == Self.floatType {
                celsius = Double(Float(bitPattern: Self.uint32(reply, at: Wire.payload)))
            } else {
                let bits = UInt16(reply[Wire.payload]) << 8 | UInt16(reply[Wire.payload + 1])
                celsius = Double(Int16(bitPattern: bits)) / 256
            }
            guard celsius > 0, celsius < 150 else { return nil }
            return (celsius, sensor.name)
        }
        guard let hottest = readings.max(by: { $0.celsius < $1.celsius }) else { return nil }
        return TemperatureReading(celsius: hottest.celsius, scope: .cpu, source: "CPU · SMC \(hottest.name)",
                                  sensorCount: readings.count, backend: .smc)
    }

    private static let floatType = fourCC("flt ")
    private static let fixedPointType = fourCC("sp78")

    private static var cpuKeys: [String] {
        // CPU assignments vary by SoC. These are the known temperature keys for each family.
        // Map: https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift
        let chip = sysctlString("machdep.cpu.brand_string") ?? ""
        if chip == "Apple M5" || ["Mac17,3", "Mac17,4"].contains(sysctlString("hw.model") ?? "") {
            // All 18 CPU channels verified on Mac17,3. The base M5 and M5 Pro/Max have different maps.
            // https://github.com/dkorunic/iSMC/blob/master/smc/sensors.go#L1277-L1294
            return ["Tp00", "Tp04", "Tp0C", "Tp0G", "Te04", "Te08", "Te0C", "Te0R", "Tp0O",
                    "Tp0R", "Tp0X", "Tp0a", "Tp0p", "Tp0u", "Tp0y", "Tp12", "Tp16", "Tp1E"]
        }
        if chip.hasPrefix("Apple M5 ") {
            return ["Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U", "Tp0X",
                    "Tp0a", "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0p", "Tp0u", "Tp0y"]
        }
        if chip.hasPrefix("Apple M4") {
            return ["Te05", "Te09", "Te0H", "Te0S", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b", "Tp0e"]
        }
        if chip.hasPrefix("Apple M3") {
            return ["Te05", "Te0L", "Te0P", "Te0S", "Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E",
                    "Tf44", "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E"]
        }
        if chip.hasPrefix("Apple M2") {
            return ["Tp1h", "Tp1l", "Tp1p", "Tp1t", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j"]
        }
        if chip.hasPrefix("Apple M1") {
            return ["Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"]
        }
        #if arch(x86_64)
        return ["TC0D", "TCAD", "TCAC", "TCBC"]
        #else
        return []
        #endif
    }

    private static func request(_ connection: io_connect_t, key: UInt32, command: UInt8,
                                dataSize: UInt32 = 0) -> [UInt8]? {
        var request = [UInt8](repeating: 0, count: Wire.size)
        request.withUnsafeMutableBytes { bytes in
            bytes.storeBytes(of: key, toByteOffset: Wire.key, as: UInt32.self)
            bytes.storeBytes(of: dataSize, toByteOffset: Wire.dataSize, as: UInt32.self)
            bytes[Wire.command] = command
        }
        var reply = [UInt8](repeating: 0, count: Wire.size)
        var replySize = Wire.size
        let status = request.withUnsafeBytes { input in
            reply.withUnsafeMutableBytes { output in
                IOConnectCallStructMethod(connection, Wire.selector, input.baseAddress, input.count,
                                          output.baseAddress, &replySize)
            }
        }
        guard status == KERN_SUCCESS, replySize == Wire.size, reply[Wire.result] == 0 else { return nil }
        return reply
    }

    private static func uint32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    private static func fourCC(_ name: String) -> UInt32 {
        name.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private static func sysctlString(_ key: String) -> String? {
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        let result = bytes.withUnsafeMutableBytes { sysctlbyname(key, $0.baseAddress, &size, nil, 0) }
        guard result == 0 else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}

private final class HIDTemperatureReader {
    private typealias CreateClient = @convention(c) (CFAllocator?) -> Unmanaged<IOHIDEventSystemClient>?
    private typealias SetMatching = @convention(c) (IOHIDEventSystemClient, CFDictionary) -> Int32
    private typealias CopyEvent = @convention(c) (IOHIDServiceClient, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias EventFloat = @convention(c) (CFTypeRef, Int32) -> Double

    private enum HID {
        static let appleVendorPage = 0xff00
        static let temperatureUsage = 5
        static let temperatureEvent: Int64 = 15
        static let temperatureField = Int32(temperatureEvent) << 16
    }

    private let library: UnsafeMutableRawPointer
    private let client: IOHIDEventSystemClient
    private let copyEvent: CopyEvent
    private let eventFloat: EventFloat

    init?() {
        // Discover private symbols at runtime so changes in macOS can leave the
        // temperature unavailable without preventing the rest of the app from opening.
        guard let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY) else { return nil }
        guard let create = dlsym(library, "IOHIDEventSystemClientCreate"),
              let match = dlsym(library, "IOHIDEventSystemClientSetMatching"),
              let copy = dlsym(library, "IOHIDServiceClientCopyEvent"),
              let read = dlsym(library, "IOHIDEventGetFloatValue"),
              let client = unsafeBitCast(create, to: CreateClient.self)(kCFAllocatorDefault)?.takeRetainedValue() else {
            dlclose(library)
            return nil
        }
        let filter = ["PrimaryUsagePage": HID.appleVendorPage, "PrimaryUsage": HID.temperatureUsage]
        _ = unsafeBitCast(match, to: SetMatching.self)(client, filter as CFDictionary)
        self.library = library
        self.client = client
        self.copyEvent = unsafeBitCast(copy, to: CopyEvent.self)
        self.eventFloat = unsafeBitCast(read, to: EventFloat.self)
    }

    deinit {
        dlclose(library)
    }

    func read() -> TemperatureReading? {
        let isCPU = { (name: String) in name.hasPrefix("pACC MTR Temp") || name.hasPrefix("eACC MTR Temp") }
        let all = readings { isCPU($0) || $0.hasPrefix("PMU tdie") }
        let cpu = all.filter { isCPU($0.name) }
        let used = cpu.isEmpty ? all : cpu
        guard let hottest = used.max(by: { $0.celsius < $1.celsius }) else { return nil }
        let scope: TemperatureScope = cpu.isEmpty ? .chip : .cpu
        let label = cpu.isEmpty ? "Chip" : "CPU"
        return TemperatureReading(celsius: hottest.celsius, scope: scope, source: "\(label) · HID \(hottest.name)",
                                  sensorCount: used.count, backend: .hid)
    }

    /// Plausible readings from the sensors whose product name passes `matches`.
    func readings(where matches: (String) -> Bool) -> [(celsius: Double, name: String)] {
        guard let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else { return [] }
        return services.compactMap { service in
            guard let name = IOHIDServiceClientCopyProperty(service, "Product" as CFString) as? String,
                  matches(name),
                  let event = copyEvent(service, HID.temperatureEvent, 0, 0)?.takeRetainedValue() else { return nil }
            let celsius = eventFloat(event, HID.temperatureField)
            guard celsius > 0, celsius < 150 else { return nil }
            return (celsius, name)
        }
    }
}
