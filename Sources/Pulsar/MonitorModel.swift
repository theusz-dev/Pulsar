import Combine
import Foundation

enum MenuDisplay: String, CaseIterable, Identifiable {
    case temperature, cpu, memory, icon

    var id: Self { self }

    var title: String {
        switch self {
        case .temperature: "Temperatura"
        case .cpu: "Uso de CPU"
        case .memory: "Uso de RAM"
        case .icon: "Somente ícone"
        }
    }

    /// SF Symbol shown in the menu bar; `nil` shows the Pulsar pulse mark.
    var symbol: String? {
        switch self {
        case .temperature, .icon: nil
        case .cpu: "cpu"
        case .memory: "memorychip"
        }
    }

    func value(in snapshot: MonitorSnapshot?) -> String? {
        switch self {
        case .temperature:
            MonitorFormat.compactTemperature(snapshot?.temperature?.celsius)
        case .cpu:
            MonitorFormat.percent(snapshot?.system.cpuUsage, precision: 1)
        case .memory:
            MonitorFormat.percent(snapshot?.system.memoryUsage, precision: 1)
        case .icon:
            nil
        }
    }
}

struct MonitorSnapshot: Sendable {
    let date: Date
    let instant = ContinuousClock.now
    let temperature: TemperatureReading?
    let system: SystemReading
}

struct MonitorSample: Sendable {
    let date: Date
    let instant: ContinuousClock.Instant
    let temperature: TemperatureReading?
    let cpuUsage: Double?

    func seconds(since earlier: MonitorSample) -> TimeInterval {
        let duration = earlier.instant.duration(to: instant).components
        return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
    }

    func follows(_ earlier: MonitorSample) -> Bool {
        let gap = earlier.instant.duration(to: instant)
        return gap > .zero && gap <= SystemMetrics.maximumSamplingGap
    }

    func usesSameTemperatureSource(as earlier: MonitorSample) -> Bool {
        guard let temperature, let prior = earlier.temperature else { return false }
        return temperature.scope == prior.scope && temperature.backend == prior.backend
            && temperature.sensorCount == prior.sensorCount
    }
}

extension TemperatureReading {
    var title: String { scope == .cpu ? "Temperatura da CPU" : "Temperatura do chip" }

    private var channelCount: String { "\(sensorCount) \(sensorCount == 1 ? "sensor" : "sensores")" }

    var summary: String { "\(source) · \(channelCount)" }

    var explanation: String {
        "Maior leitura desta amostra, obtida de \(channelCount) internos. \(source)."
    }
}

extension SystemReading {
    var memoryUsage: Double? {
        guard let memoryUsed, memoryTotal > 0 else { return nil }
        return min(1, Double(memoryUsed) / Double(memoryTotal))
    }

    var diskUsage: Double? {
        guard let diskUsed, let diskTotal, diskTotal > 0 else { return nil }
        return min(1, Double(diskUsed) / Double(diskTotal))
    }
}

private actor MonitorSampler {
    private lazy var temperature = TemperatureSensors()
    private lazy var system = SystemMetrics()

    func read() -> MonitorSnapshot {
        let readings = system.read()
        return MonitorSnapshot(date: .now, temperature: temperature.read(), system: readings)
    }
}

@MainActor
final class MonitorModel: ObservableObject {
    @Published private(set) var snapshot: MonitorSnapshot?
    @Published private(set) var history: [MonitorSample] = []
    @Published var menuDisplay: MenuDisplay {
        didSet { defaults.set(menuDisplay.rawValue, forKey: Self.menuDisplayKey) }
    }

    let deviceName: String
    let chipName: String

    private static let menuDisplayKey = "menuDisplay"
    private let defaults: UserDefaults
    private let sampler = MonitorSampler()
    private var timerTask: Task<Void, Never>?
    private var readingTask: Task<Void, Never>?
    private var lastRead: ContinuousClock.Instant?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuDisplay = defaults.string(forKey: Self.menuDisplayKey)
            .flatMap(MenuDisplay.init(rawValue:)) ?? .temperature

        let model = Self.systemString("hw.model")
        deviceName = Self.deviceName(for: model)
        chipName = Self.systemString("machdep.cpu.brand_string")
            ?? (model == "Mac17,3" || model == "Mac17,4" ? "Apple M5" : "macOS")
    }

    deinit {
        timerTask?.cancel()
        readingTask?.cancel()
    }

    func start() {
        guard timerTask == nil else { return }

        refresh()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(2), tolerance: .milliseconds(250))
                } catch {
                    return
                }
                self?.refresh()
            }
        }
    }

    func refresh() {
        let now = ContinuousClock.now
        guard readingTask == nil, lastRead.map({ now - $0 >= .seconds(1) }) ?? true else { return }
        lastRead = now

        readingTask = Task { [weak self, sampler] in
            let reading = await sampler.read()
            guard let self, !Task.isCancelled else { return }

            let sample = MonitorSample(
                date: reading.date,
                instant: reading.instant,
                temperature: reading.temperature,
                cpuUsage: reading.system.cpuUsage
            )
            let cutoff = reading.instant - .seconds(15 * 60)
            let olderSamples = history.prefix { $0.instant < cutoff }.count
            if olderSamples > 0 { history.removeFirst(olderSamples) }
            history.append(sample)
            snapshot = reading
            readingTask = nil
        }
    }

    private static func systemString(_ key: String) -> String? {
        var length = 0
        guard sysctlbyname(key, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: length)
        let status = bytes.withUnsafeMutableBytes { sysctlbyname(key, $0.baseAddress, &length, nil, 0) }
        guard status == 0 else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }

    private static func deviceName(for model: String?) -> String {
        switch model {
        case "Mac17,3", "Mac17,4", "Mac16,12", "Mac16,13", "Mac15,12", "Mac15,13", "Mac14,2", "Mac14,15":
            return "MacBook Air"
        default:
            guard let model else { return "Mac" }
            return model.hasPrefix("MacBookAir") ? "MacBook Air" : "Mac"
        }
    }
}

enum MonitorFormat {
    static let unavailable = "—"
    private static let locale = Locale(identifier: "pt_BR")

    static func decimal(_ value: Double, precision: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(precision)).locale(locale))
    }

    static func temperature(_ value: Double?) -> String {
        guard let value else { return unavailable }
        return "\(decimal(value)) °C"
    }

    /// Menu bar form without the unit letter, to keep the status item narrow.
    static func compactTemperature(_ value: Double?) -> String {
        guard let value else { return unavailable }
        return "\(decimal(value))°"
    }

    static func percent(_ fraction: Double?, precision: Int = 0) -> String {
        guard let fraction else { return unavailable }
        return fraction.formatted(.percent.precision(.fractionLength(precision)).locale(locale))
    }

    static func size(_ bytes: UInt64?) -> String {
        guard let bytes else { return unavailable }
        return formattedBytes(Double(bytes))
    }

    static func memory(_ bytes: UInt64?) -> String {
        guard let bytes else { return unavailable }
        return formattedBytes(Double(bytes), base: 1_024, units: ["B", "KiB", "MiB", "GiB", "TiB", "PiB"])
    }

    static func rate(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond else { return unavailable }
        if bytesPerSecond < 1_000 {
            let value = bytesPerSecond.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            return "\(value) B/s"
        }
        return "\(formattedBytes(bytesPerSecond))/s"
    }

    private static func formattedBytes(
        _ bytes: Double,
        base: Double = 1_000,
        units: [String] = ["B", "KB", "MB", "GB", "TB", "PB"]
    ) -> String {
        var unit = 0
        var value = bytes
        while value >= base, unit < units.count - 1 {
            value /= base
            unit += 1
        }
        return "\(decimal(value, precision: unit == 0 ? 0 : 1)) \(units[unit])"
    }

    static func uptime(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(seconds) / 60)
        let days = minutes / (24 * 60)
        let hours = minutes / 60 % 24
        let remainder = minutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(remainder)min" }
        return "\(remainder) min"
    }

    static func thermal(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "Normal"
        case .fair: "Levemente elevado"
        case .serious: "Elevado"
        case .critical: "Crítico"
        @unknown default: "Indisponível"
        }
    }
}
