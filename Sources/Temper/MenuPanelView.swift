import SwiftUI

struct MenuPanelView: View {
    static let width: CGFloat = 356

    @ObservedObject var monitor: MonitorModel
    let openDashboard: () -> Void
    let quit: () -> Void

    private var system: SystemReading? { monitor.snapshot?.system }
    private var thermalState: ProcessInfo.ThermalState? { system?.thermalState }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            temperatureCard
            HStack(spacing: 8) {
                gauge(title: "CPU", icon: "cpu", value: system?.cpuUsage, tint: MenuPalette.cpu)
                    .help("Fração do tempo ocupado da CPU, somando todos os núcleos no intervalo da leitura")
                gauge(title: "RAM", icon: "memorychip", value: system?.memoryUsage, tint: MenuPalette.memory)
                gauge(title: "SSD", icon: "internaldrive", value: system?.diskUsage, tint: MenuPalette.disk)
                    .help("Espaço ocupado no volume de inicialização")
            }
            if let system, system.batteryPercentage != nil { batteryRow(system) }
            Rectangle().fill(MenuPalette.border).frame(height: 1)
            footer
        }
        .padding(17)
        .frame(width: Self.width)
        .foregroundStyle(MenuPalette.text)
        .background(MenuPalette.background)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 11) {
            TemperMark(size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("Temper")
                    .font(.system(size: 15, weight: .semibold))
                Text(monitor.deviceName + " · " + monitor.chipName)
                    .font(.system(size: 11))
                    .foregroundStyle(MenuPalette.secondary)
            }
            Spacer(minLength: 0)
            if let thermalState {
                HStack(spacing: 5) {
                    Circle().fill(thermalTint(thermalState)).frame(width: 5, height: 5)
                    Text(MonitorFormat.thermal(thermalState))
                        .font(.system(size: 10, weight: .medium))
                        .fixedSize()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .foregroundStyle(thermalTint(thermalState))
                .background(thermalTint(thermalState).opacity(0.11), in: Capsule())
                .accessibilityLabel("Estado térmico: \(MonitorFormat.thermal(thermalState))")
                .help("Estado térmico informado pelo macOS")
            }
        }
    }

    private var temperatureCard: some View {
        let reading = monitor.snapshot?.temperature
        return VStack(alignment: .leading, spacing: 7) {
            Label(reading?.title ?? "Temperatura da CPU", systemImage: "thermometer.medium")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(MenuPalette.warmText)

            HStack(alignment: .bottom, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(reading.map { MonitorFormat.decimal($0.celsius) } ?? MonitorFormat.unavailable)
                        .font(.system(size: 39, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    if reading != nil {
                        Text("°C")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(MenuPalette.warmText)
                    }
                }
                .accessibilityLabel(MonitorFormat.temperature(reading?.celsius))
                .lineLimit(1)
                .fixedSize()

                Spacer(minLength: 0)

                if reading != nil {
                    MenuSparkline(samples: monitor.history)
                        .frame(height: 31)
                        .padding(.bottom, 5)
                        .accessibilityHidden(true)
                }
            }

            Text(reading?.summary ?? (monitor.snapshot == nil ? "Lendo sensores…" : "Sensor indisponível"))
                .font(.system(size: 10))
                .foregroundStyle(MenuPalette.warmText)
                .lineLimit(1)
                .help(reading?.explanation ?? "Leitura dos sensores internos")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 13)
                .fill(LinearGradient(
                    colors: [Color(red: 0.17, green: 0.13, blue: 0.12), MenuPalette.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(MenuPalette.accent.opacity(0.18))
        }
    }

    private func gauge(title: String, icon: String, value: Double?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: icon)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(MenuPalette.secondary)
                .labelStyle(CompactMetricLabelStyle(tint: tint))
            Text(MonitorFormat.percent(value, precision: 1))
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            GeometryReader { geometry in
                Capsule().fill(MenuPalette.border)
                    .overlay(alignment: .leading) {
                        Capsule().fill(tint).frame(width: geometry.size.width * (value ?? 0))
                    }
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MenuPalette.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(MenuPalette.border) }
        .accessibilityElement(children: .combine)
    }

    private func batteryRow(_ system: SystemReading) -> some View {
        HStack(spacing: 7) {
            Image(systemName: system.batteryIsCharging ? "battery.100percent.bolt" : "battery.75percent")
                .font(.system(size: 12, weight: .medium))
            Text("Bateria")
            Spacer()
            if system.batteryIsCharging {
                Text("Carregando")
            } else if system.batteryOnAC {
                Text("Na tomada")
            }
            Text(MonitorFormat.percent(system.batteryPercentage))
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundStyle(MenuPalette.text)
        }
        .font(.system(size: 11))
        .foregroundStyle(MenuPalette.secondary)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button(action: openDashboard) {
                HStack(spacing: 7) {
                    Image(systemName: "waveform.path")
                    Text("Abrir painel")
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MenuPalette.text)
                .padding(.horizontal, 10)
                .frame(height: 29)
                .contentShape(Rectangle())
            }
            .buttonStyle(MenuActionStyle())

            Menu {
                Picker("Mostrar na barra", selection: $monitor.menuDisplay) {
                    ForEach(MenuDisplay.allCases) { display in
                        Text(display.title).tag(display)
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Button("Encerrar Temper", action: quit)
                    .keyboardShortcut("q", modifiers: .command)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 26, height: 24)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Ajustes do Temper")
            .help("Ajustes do Temper")
        }
    }

    private func thermalTint(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal: MenuPalette.normal
        case .fair: MenuPalette.accent
        case .serious: Color(red: 1, green: 0.60, blue: 0.43)
        case .critical: Color(red: 1, green: 0.48, blue: 0.48)
        @unknown default: MenuPalette.secondary
        }
    }
}

struct TemperMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "thermometer.medium")
            .font(.system(size: size * 0.47, weight: .semibold))
            .foregroundStyle(MenuPalette.accent)
            .frame(width: size, height: size)
            .background(MenuPalette.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.29))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.29)
                    .strokeBorder(MenuPalette.accent.opacity(0.24))
            }
            .accessibilityHidden(true)
    }
}

private enum MenuPalette {
    static let background = Color(red: 20 / 255, green: 20 / 255, blue: 23 / 255)
    static let surface = Color(red: 0.113, green: 0.113, blue: 0.133)
    static let border = Color.white.opacity(0.10)
    static let text = Color(red: 0.96, green: 0.95, blue: 0.97)
    static let secondary = Color(red: 0.67, green: 0.66, blue: 0.71)
    static let accent = Color(red: 245 / 255, green: 166 / 255, blue: 106 / 255)
    static let warmText = Color(red: 0.79, green: 0.65, blue: 0.58)
    static let cpu = Color(red: 0.741, green: 0.659, blue: 0.961)
    static let memory = Color(red: 0.510, green: 0.804, blue: 0.675)
    static let disk = Color(red: 0.518, green: 0.733, blue: 0.943)
    static let normal = Color(red: 0.59, green: 0.83, blue: 0.69)
}

private struct CompactMetricLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(tint)
            configuration.title
        }
    }
}

private struct MenuActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white.opacity(configuration.isPressed ? 0.13 : 0.065), in: RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(MenuPalette.border) }
    }
}

private struct MenuSparkline: View {
    let samples: [MonitorSample]

    var body: some View {
        Canvas { context, size in
            guard let last = samples.last else { return }
            let span: TimeInterval = 120
            let recent = samples.drop(while: { last.seconds(since: $0) > span })
            let values = recent.compactMap { $0.temperature?.celsius }
            guard let low = values.min(), let high = values.max() else { return }
            let middle = (high + low) / 2
            let range = max(8, high - low)
            let inset: CGFloat = 3

            var line = Path()
            var previous: MonitorSample?
            var end: CGPoint?
            for sample in recent {
                guard let temperature = sample.temperature?.celsius else {
                    previous = nil
                    continue
                }
                let point = CGPoint(
                    x: inset + (size.width - inset * 2) * (1 - last.seconds(since: sample) / span),
                    y: size.height / 2 - (size.height - inset * 2) * (temperature - middle) / range
                )
                if let previous, sample.follows(previous), sample.usesSameTemperatureSource(as: previous) {
                    line.addLine(to: point)
                } else {
                    line.move(to: point)
                }
                previous = sample
                end = point
            }

            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: size.height - 1))
            baseline.addLine(to: CGPoint(x: size.width, y: size.height - 1))
            context.stroke(baseline, with: .color(MenuPalette.accent.opacity(0.14)), lineWidth: 1)
            context.stroke(line, with: .color(MenuPalette.accent), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            if let end {
                context.fill(Path(ellipseIn: CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)), with: .color(MenuPalette.accent))
            }
        }
    }
}
