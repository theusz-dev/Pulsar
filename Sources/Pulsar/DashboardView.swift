import SwiftUI

@MainActor
struct DashboardView: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    @ObservedObject var monitor: MonitorModel
    @State private var series: HistorySeries = .temperature
    @State private var historyRange: HistoryRange = .fiveMinutes
    @State private var settingsHovered = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header

                HStack(spacing: 12) {
                    TemperatureCard(
                        reading: monitor.snapshot?.temperature,
                        thermalState: monitor.snapshot?.system.thermalState,
                        unit: monitor.temperatureUnit
                    )
                    .frame(width: 224)

                    HistoryCard(
                        samples: monitor.history,
                        unit: monitor.temperatureUnit,
                        series: $series,
                        range: $historyRange
                    )
                    .frame(maxWidth: .infinity)
                }

                HStack(spacing: 12) {
                    cpuCard
                        .help("Fração do tempo ocupado da CPU, somando todos os núcleos no intervalo da leitura")
                    memoryCard
                    storageCard
                        .help("Volume de inicialização. O espaço livre é o que pode ser usado imediatamente")
                }

                HStack(alignment: .top, spacing: 12) {
                    CoreCard(reading: monitor.snapshot?.system)
                    SystemActivityCard(reading: monitor.snapshot?.system, unit: monitor.temperatureUnit)
                }
            }
            .frame(maxWidth: 1_080)
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
        }
        .background { ThemeBackdrop(behindWindow: true).ignoresSafeArea() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            PulseShape()
                .stroke(palette.heat, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(width: 24, height: 24)
                .frame(width: 42, height: 42)
                .background {
                    if theme.isNative {
                        theme.rounded(12).themedSurface(theme)
                    } else {
                        RoundedRectangle(cornerRadius: 12).fill(palette.heat.opacity(0.10))
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(palette.heat.opacity(0.19)) }
                    }
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(theme.decoration == .hud ? "PULSAR" : "Pulsar")
                    .font(theme.font(24, theme.decoration == .hud ? .bold : .semibold))
                    .tracking(-0.8)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)

                Text([monitor.deviceName, monitor.chipName].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondary)
            }

            Spacer()

            if let date = monitor.snapshot?.date {
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.green)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    Text("Atualizado às \(date.formatted(.dateTime.hour().minute().second().locale(DashboardPalette.locale)))")
                        .monospacedDigit()
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.secondary)
            }

            settingsMenu
        }
        .padding(.bottom, 3)
    }

    private var settingsMenu: some View {
        Menu {
            ReadingSettings(monitor: monitor)
        } label: {
            if theme.isNative {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 30, height: 30)
                    .background { ThemedButtonBackground(theme: theme, primary: false, pressed: false, hovered: settingsHovered) }
                    .contentShape(Circle())
                    .onHover { settingsHovered = $0 }
                    .animation(.easeOut(duration: 0.15), value: settingsHovered)
            } else {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 28)
                    .background(palette.well, in: RoundedRectangle(cornerRadius: min(7, theme.radius)))
                    .overlay {
                        RoundedRectangle(cornerRadius: min(7, theme.radius)).strokeBorder(palette.line)
                    }
                    .contentShape(Rectangle())
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Ajustes de leitura")
        .help("Unidade de temperatura e barra de menus")
    }

    private var cpuCard: UsageCard {
        let reading = monitor.snapshot?.system
        let subtitle = reading.map {
            $0.processorCount == 1 ? "1 núcleo lógico" : "\($0.processorCount) núcleos lógicos"
        }
        return UsageCard(
            title: "CPU",
            icon: "cpu",
            tint: palette.cpu,
            value: MonitorFormat.percent(reading?.cpuUsage, precision: 1),
            detail: subtitle ?? "Uso do processador",
            fraction: reading?.cpuUsage
        )
    }

    private var memoryCard: UsageCard {
        let reading = monitor.snapshot?.system
        let used = reading?.memoryUsed
        let total = reading.map(\.memoryTotal)
        return UsageCard(
            title: "Memória RAM",
            icon: "memorychip",
            tint: palette.green,
            value: MonitorFormat.memory(used),
            detail: total.map { "de \(MonitorFormat.memory($0))" } ?? "Memória em uso",
            fraction: reading?.memoryUsage
        )
    }

    private var storageCard: UsageCard {
        let reading = monitor.snapshot?.system
        let free = reading?.diskFree
        return UsageCard(
            title: "SSD de inicialização",
            icon: "internaldrive",
            tint: palette.blue,
            value: MonitorFormat.size(reading?.diskUsed),
            detail: free.map { "usados · \(MonitorFormat.size($0)) livres" } ?? "Espaço em uso",
            fraction: reading?.diskUsage
        )
    }
}

/// Dashboard colors derived from the selected theme.
private struct DashboardPalette {
    static let locale = Locale(identifier: "pt_BR")

    let theme: Theme

    var card: Color { theme.surface }
    var line: Color { theme.line }
    var ink: Color { theme.text }
    var secondary: Color { theme.secondary }
    var heat: Color { theme.accent }
    var cpu: Color { theme.cpuColor }
    var green: Color { theme.memoryColor }
    var blue: Color { theme.diskColor }
    var network: Color { theme.networkColor }
    var red: Color { theme.critical }
    /// Native themes raise the selected segment the way a macOS segmented control does.
    var selection: Color {
        if theme.isNative { return theme.isDark ? Color.white.opacity(0.14) : .white }
        return theme.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.07)
    }
    var well: Color { theme.isDark ? Color.white.opacity(0.033) : Color.black.opacity(0.035) }

    func color(for state: ProcessInfo.ThermalState?) -> Color { theme.thermal(state) }
}

private struct DashboardCard<Content: View>: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    var tint: Color? = nil
    @ViewBuilder var content: Content

    var body: some View {
        let shape = theme.rounded(theme.radius == 0 ? 0 : 16)
        // Native themes draw their own lit border and leave cards untinted.
        let ownsBorder = theme.surfaceStyle == .glass || theme.isNative
        content
            .background {
                if ownsBorder {
                    shape.themedSurface(theme)
                } else {
                    shape.fill(palette.card)
                }
            }
            .overlay {
                if let tint, !ownsBorder {
                    shape
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.10), tint.opacity(0.01), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if !ownsBorder {
                    shape
                        .strokeBorder(theme.surfaceBorder)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if theme.decoration == .hud {
                    HUDCorners(color: theme.text, length: 12)
                }
            }
    }
}

private struct DashboardHeading: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let text: String
    let icon: String
    let tint: Color

    var body: some View {
        Label {
            Text(theme.labelCase == .sentence ? text : theme.label(text))
                .font(theme.labelFont(12, .semibold))
                .tracking(theme.labelTracking)
                .foregroundStyle(palette.ink)
        } icon: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.isNative ? palette.secondary : tint)
                .frame(width: 17)
                .accessibilityHidden(true)
        }
    }
}

private struct TemperatureCard: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let reading: TemperatureReading?
    let thermalState: ProcessInfo.ThermalState?
    let unit: TemperatureUnit

    var body: some View {
        DashboardCard(tint: palette.heat) {
            VStack(alignment: .leading, spacing: 0) {
                DashboardHeading(
                    text: reading?.title ?? "Temperatura da CPU",
                    icon: "thermometer.medium",
                    tint: palette.heat
                )

                Spacer(minLength: 10)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(reading.map { MonitorFormat.decimal(unit.convert($0.celsius)) } ?? MonitorFormat.unavailable)
                    .font(theme.font(50, theme.displayWeight))
                    .tracking(theme.typeface == .mono ? -2 : -1.5)
                    .monospacedDigit()
                    .shadow(color: theme.glow ?? .clear, radius: theme.glow == nil ? 0 : 8)
                    .contentTransition(.numericText())

                    if reading != nil {
                        Text(unit.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(theme.isNative ? palette.secondary : palette.heat)
                    }
                }
                .animation(theme.isNative && !reduceMotion ? .smooth(duration: 0.5) : nil, value: reading?.celsius)
                .foregroundStyle(theme.valueColor)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(MonitorFormat.temperature(reading?.celsius, unit: unit))

                if let thermalState {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(palette.color(for: thermalState))
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(MonitorFormat.thermal(thermalState))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(palette.color(for: thermalState))
                    .padding(.top, 7)
                    .accessibilityLabel("Estado térmico: \(MonitorFormat.thermal(thermalState))")
                }

                Spacer(minLength: 14)

                Text(reading?.summary ?? "Sensor indisponível")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(2)
                    .help(reading?.explanation ?? "Leitura dos sensores internos")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 209)
        }
    }
}

private struct UsageCard: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let title: String
    let icon: String
    let tint: Color
    let value: String
    let detail: String
    let fraction: Double?

    var body: some View {
        DashboardCard {
            VStack(alignment: .leading, spacing: 0) {
                DashboardHeading(text: title, icon: icon, tint: tint)

                Text(value)
                    .font(theme.font(26, theme.decoration == .stars ? .light : .semibold))
                    .monospacedDigit()
                    .tracking(-0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(theme.valueColor)
                    .padding(.top, 8)

                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                    .padding(.top, 2)

                MeterTrack(fraction: fraction, tint: tint)
                    .frame(height: 4)
                    .padding(.top, 11)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct MeterTrack: View {
    let fraction: Double?
    let tint: Color

    var body: some View {
        ThemedMeter(fraction: fraction, tint: tint)
    }
}

private enum HistorySeries: String, CaseIterable, Identifiable {
    case temperature = "Temperatura"
    case cpu = "CPU"

    var id: Self { self }

    func tint(_ palette: DashboardPalette) -> Color {
        switch self {
        case .temperature: palette.heat
        case .cpu: palette.cpu
        }
    }

    /// Temperatures come back already converted to `unit`.
    func value(in sample: MonitorSample, unit: TemperatureUnit) -> Double? {
        switch self {
        case .temperature: sample.temperature.map { unit.convert($0.celsius) }
        case .cpu: sample.cpuUsage
        }
    }

    func label(for value: Double, unit: TemperatureUnit) -> String {
        switch self {
        case .temperature: "\(MonitorFormat.decimal(value)) \(unit.symbol)"
        case .cpu: MonitorFormat.percent(value, precision: 1)
        }
    }

    func tick(for value: Double, unit: TemperatureUnit) -> String {
        switch self {
        case .temperature: "\(Int(value))\(unit.compactSymbol)"
        case .cpu: "\(Int((value * 100).rounded()))%"
        }
    }

    func scale(for values: [Double], unit: TemperatureUnit) -> ClosedRange<Double> {
        switch self {
        case .temperature:
            guard let low = values.min(), let high = values.max() else { return unit.convert(30)...unit.convert(70) }
            let steps: [Double] = [5, 10, 20, 40]
            let step = steps.first { step in
                let upperTick = ((high + 2) / step).rounded(.up)
                let lowerTick = ((low - 2) / step).rounded(.down)
                return upperTick - lowerTick <= 4
            } ?? 80
            let bottom = ((low - 2) / step).rounded(.down) * step
            return bottom...(bottom + 4 * step)
        case .cpu:
            return 0...1
        }
    }
}

private enum HistoryRange: Int, CaseIterable, Identifiable {
    case oneMinute = 1
    case fiveMinutes = 5
    case fifteenMinutes = 15

    var id: Self { self }
    var duration: TimeInterval { TimeInterval(rawValue * 60) }
    var title: String { "\(rawValue) min" }
}

private struct HistoryPoint {
    let date: Date
    let age: TimeInterval
    let value: Double
}

private struct HistoryCard: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let samples: [MonitorSample]
    let unit: TemperatureUnit
    @Binding var series: HistorySeries
    @Binding var range: HistoryRange
    @State private var cursor: Double?

    var body: some View {
        let historyDuration = samples.first.map { samples.last?.seconds(since: $0) ?? 0 } ?? 0
        let span = min(range.duration, max(20, historyDuration))
        let segments = segments(within: span)
        let points = segments.flatMap { $0 }
        let selected = cursor.flatMap { position in
            let age = (1 - position) * span
            return points.min { abs($0.age - age) < abs($1.age - age) }
                .flatMap { abs($0.age - age) <= 5 ? $0 : nil }
        }

        DashboardCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) {
                    DashboardHeading(text: "Histórico", icon: "chart.xyaxis.line", tint: palette.secondary)
                    Spacer(minLength: 4)
                    rangePicker
                }

                HStack(spacing: 9) {
                    seriesPicker
                    Spacer(minLength: 4)
                    if let selected {
                        Text(series.label(for: selected.value, unit: unit))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(series.tint(palette))
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 7)

                HistoryPlot(
                    segments: segments,
                    span: span,
                    series: series,
                    unit: unit,
                    bounds: series.scale(for: points.map(\.value), unit: unit),
                    selected: selected,
                    cursor: $cursor
                )

                HStack {
                    Text(relativeLabel(span))
                    Spacer()
                    if let selected {
                        Text(selected.date.formatted(.dateTime.hour().minute().second().locale(DashboardPalette.locale)))
                    } else {
                        Text(relativeLabel(span / 2))
                    }
                    Spacer()
                    Text("Agora")
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.secondary)
                .padding(.trailing, HistoryPlot.axisWidth)
                .padding(.top, 2)
                .accessibilityHidden(true)
            }
            .padding(14)
            .frame(height: 209)
        }
    }

    private var rangePicker: some View {
        HStack(spacing: 2) {
            ForEach(HistoryRange.allCases) { option in
                Button {
                    range = option
                    cursor = nil
                } label: {
                    Text(option.title)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(option == range ? palette.ink : palette.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background {
                            if option == range {
                                segmentShape(4)
                                    .fill(palette.selection)
                                    .shadow(color: theme.isNative && !theme.isDark ? .black.opacity(0.1) : .clear, radius: 1, y: 0.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == range ? .isSelected : [])
            }
        }
        .padding(2)
        .background(palette.well, in: segmentShape(6))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Janela de tempo")
        .animation(theme.isNative ? .snappy(duration: 0.25) : nil, value: range)
    }

    /// Native themes use capsules, like the segmented controls of macOS.
    private func segmentShape(_ radius: CGFloat) -> AnyShape {
        theme.isNative ? AnyShape(Capsule()) : AnyShape(RoundedRectangle(cornerRadius: radius))
    }

    private var seriesPicker: some View {
        HStack(spacing: 4) {
            ForEach(HistorySeries.allCases) { option in
                Button {
                    series = option
                    cursor = nil
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(option.tint(palette).opacity(option == series ? 1 : 0.48))
                            .frame(width: 5, height: 5)
                        Text(option.rawValue)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(option == series ? palette.ink : palette.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(option == series ? option.tint(palette).opacity(0.10) : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == series ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Métrica do gráfico")
    }

    private func segments(within span: TimeInterval) -> [[HistoryPoint]] {
        guard let last = samples.last else { return [] }
        var segments: [[HistoryPoint]] = []
        var current: [HistoryPoint] = []
        var previous: MonitorSample?
        for sample in samples {
            let age = last.seconds(since: sample)
            guard age <= span else { continue }

            let value = series.value(in: sample, unit: unit)
            let continuous = previous.map {
                sample.follows($0) && (series != .temperature || sample.usesSameTemperatureSource(as: $0))
            } ?? false
            if !current.isEmpty, !continuous || value == nil {
                segments.append(current)
                current = []
            }
            if let value {
                current.append(HistoryPoint(date: sample.date, age: age, value: value))
            }
            previous = sample
        }
        if !current.isEmpty {
            segments.append(current)
        }
        return segments
    }

    private func relativeLabel(_ duration: TimeInterval) -> String {
        let seconds = Int(duration.rounded())
        let minutes = seconds / 60
        let remainder = seconds % 60
        if minutes == 0 { return "−\(seconds) s" }
        if remainder == 0 { return "−\(minutes) min" }
        return "−\(minutes) min \(remainder) s"
    }
}

private struct HistoryPlot: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    static let axisWidth: CGFloat = 33

    let segments: [[HistoryPoint]]
    let span: TimeInterval
    let series: HistorySeries
    let unit: TemperatureUnit
    let bounds: ClosedRange<Double>
    let selected: HistoryPoint?
    @Binding var cursor: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width - Self.axisWidth, 1)
            let height = max(proxy.size.height - 14, 1)
            Canvas { context, size in
                let top: CGFloat = 7
                let bottom = top + height
                for row in 0...4 {
                    let fraction = Double(row) / 4
                    let y = top + fraction * height
                    let value = bounds.upperBound - fraction * (bounds.upperBound - bounds.lowerBound)
                    let line = Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: width, y: y))
                    }
                    let grid = theme.isNative ? StrokeStyle(lineWidth: theme.borderWidth) : StrokeStyle(lineWidth: 1, dash: [2, 3])
                    context.stroke(line, with: .color(palette.line), style: grid)
                    context.draw(
                        Text(series.tick(for: value, unit: unit))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(palette.secondary),
                        at: CGPoint(x: size.width, y: y),
                        anchor: .trailing
                    )
                }

                for segment in segments {
                    let positions = segment.map { position($0, width: width, height: height, top: top) }
                    guard let first = positions.first, let last = positions.last else { continue }
                    guard positions.count > 1 else {
                        drawPoint(first, in: context)
                        continue
                    }
                    let stroke = Path { path in
                        path.move(to: first)
                        path.addLines(positions)
                    }
                    let area = Path { path in
                        path.addPath(stroke)
                        path.addLine(to: CGPoint(x: last.x, y: bottom))
                        path.addLine(to: CGPoint(x: first.x, y: bottom))
                        path.closeSubpath()
                    }
                    context.fill(
                        area,
                        with: .linearGradient(
                            Gradient(colors: [series.tint(palette).opacity(0.26), series.tint(palette).opacity(0.02)]),
                            startPoint: CGPoint(x: 0, y: top),
                            endPoint: CGPoint(x: 0, y: bottom)
                        )
                    )
                    context.stroke(stroke, with: .color(series.tint(palette)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                }

                if let point = selected ?? segments.last?.last {
                    let point = position(point, width: width, height: height, top: top)
                    if selected != nil {
                        let line = Path { path in
                            path.move(to: CGPoint(x: point.x, y: top))
                            path.addLine(to: CGPoint(x: point.x, y: bottom))
                        }
                        context.stroke(line, with: .color(series.tint(palette).opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                    drawPoint(point, in: context)
                }
            }
            .overlay {
                if segments.isEmpty {
                    Text("Aguardando leituras")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.secondary)
                        .padding(.trailing, Self.axisWidth)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let position):
                    cursor = position.x <= width ? max(0, position.x / width) : nil
                case .ended:
                    cursor = nil
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Histórico de \(series.rawValue)")
        .accessibilityValue(segments.last?.last.map { series.label(for: $0.value, unit: unit) } ?? "Aguardando leituras")
    }

    private func position(_ point: HistoryPoint, width: CGFloat, height: CGFloat, top: CGFloat) -> CGPoint {
        let time = 1 - point.age / span
        let level = (point.value - bounds.lowerBound) / (bounds.upperBound - bounds.lowerBound)
        return CGPoint(x: width * time, y: top + (1 - level) * height)
    }

    private func drawPoint(_ point: CGPoint, in context: GraphicsContext) {
        let dot = Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6))
        context.fill(dot, with: .color(series.tint(palette)))
        context.stroke(dot, with: .color(palette.card), lineWidth: 1)
    }
}

private struct CoreCard: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let reading: SystemReading?

    var body: some View {
        DashboardCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    DashboardHeading(text: "Uso por núcleo", icon: "square.grid.2x2", tint: palette.cpu)
                    Spacer(minLength: 3)
                    if let count = reading?.processorCount {
                        Text("\(count) \(count == 1 ? "núcleo" : "núcleos")")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.secondary)
                    }
                }

                if let reading, reading.processorCount > 0 {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: min(reading.processorCount, 5))
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(0..<reading.processorCount, id: \.self) { index in
                            let fraction = reading.cpuCoreUsage.indices.contains(index) ? reading.cpuCoreUsage[index] : nil
                            CoreCell(index: index + 1, fraction: fraction)
                        }
                    }
                } else {
                    Text("Aguardando leituras")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.secondary)
                }

                if let reading {
                    let groups = [
                        reading.superCoreCount.map { "\($0) Super" },
                        reading.performanceCoreCount.map { "\($0) de desempenho" },
                        reading.efficiencyCoreCount.map { "\($0) de eficiência" }
                    ].compactMap { $0 }
                    if !groups.isEmpty {
                        Text(groups.joined(separator: " · "))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.secondary)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 166, alignment: .topLeading)
        }
    }
}

private struct CoreCell: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let index: Int
    let fraction: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    number
                    Spacer(minLength: 1)
                    value
                }
                VStack(alignment: .leading, spacing: 2) {
                    number
                    value
                }
            }
            MeterTrack(fraction: fraction, tint: palette.cpu)
                .frame(height: 3)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.well, in: theme.rounded(min(theme.isNative ? 8 : 6, theme.radius)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Núcleo \(index)")
        .accessibilityValue(MonitorFormat.percent(fraction))
    }

    private var number: some View {
        Text("\(index)")
            .font(.system(size: 8, weight: .medium, design: .monospaced))
            .foregroundStyle(palette.secondary)
            .lineLimit(1)
    }

    private var value: some View {
        Text(MonitorFormat.percent(fraction))
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
    }
}

private struct SystemActivityCard: View {
    @Environment(\.theme) private var theme
    private var palette: DashboardPalette { DashboardPalette(theme: theme) }

    let reading: SystemReading?
    let unit: TemperatureUnit

    var body: some View {
        DashboardCard {
            VStack(alignment: .leading, spacing: 10) {
                DashboardHeading(text: "Sistema", icon: "waveform.path", tint: palette.secondary)

                VStack(spacing: 7) {
                    row("Bateria", icon: "battery.75percent") {
                        if let reading, reading.batteryPercentage != nil {
                            let status = reading.batteryIsCharging ? "Carregando" : reading.batteryOnAC ? "Na tomada" : "Na bateria"
                            let summary = Text("\(MonitorFormat.percent(reading.batteryPercentage)) · \(status)")
                            if let celsius = reading.batteryCelsius {
                                (summary + Text(" · ") + Text(MonitorFormat.temperature(celsius, unit: unit))
                                    .foregroundStyle(reading.batteryIsWarm ? palette.color(for: .fair) : palette.ink))
                                    .help(SystemReading.batteryTemperatureHelp(unit: unit))
                            } else {
                                summary
                            }
                        } else {
                            Text("—")
                        }
                    }
                    row("Wi-Fi / Ethernet", icon: "network") {
                        HStack(spacing: 8) {
                            networkRate("Recebimento", icon: "arrow.down", value: reading?.networkDownload)
                            networkRate("Envio", icon: "arrow.up", value: reading?.networkUpload)
                        }
                    }
                    .help("Taxa de dados nas interfaces Wi-Fi e Ethernet. Tráfego de VPN é contado na interface física")
                    row("Pressão da memória", icon: "gauge.with.dots.needle.50percent") {
                        memoryPressure
                    }
                    row("Ligado há", icon: "clock") {
                        Text(reading.map { MonitorFormat.uptime($0.uptime) } ?? "—")
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 166, alignment: .topLeading)
        }
    }

    private var memoryPressure: some View {
        let state = reading?.memoryPressure
        let detail: (String, Color) = switch state {
        case .normal: ("Normal", palette.green)
        case .warning: ("Elevada", palette.heat)
        case .critical: ("Crítica", palette.red)
        default: ("—", palette.secondary)
        }

        return HStack(spacing: 6) {
            if let compressed = reading?.memoryCompressed, compressed > 0 {
                Text("\(MonitorFormat.memory(compressed)) compr.")
                    .foregroundStyle(palette.secondary)
                    .help("Memória comprimida")
                    .accessibilityLabel("Memória comprimida: \(MonitorFormat.memory(compressed))")
            }
            Text(detail.0)
                .foregroundStyle(detail.1)
        }
    }

    private func row<Value: View>(_ label: String, icon: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .frame(width: 15)
                .foregroundStyle(palette.secondary)
                .accessibilityHidden(true)

            Text(label)
                .foregroundStyle(palette.secondary)
                .lineLimit(1)

            Spacer(minLength: 2)

            value()
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
        }
        .font(.system(size: 10))
        .accessibilityElement(children: .combine)
    }

    private func networkRate(_ label: String, icon: String, value: Double?) -> some View {
        Label {
            Text(MonitorFormat.rate(value))
        } icon: {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(palette.network)
        }
        .accessibilityLabel(label)
        .accessibilityValue(MonitorFormat.rate(value))
    }
}
