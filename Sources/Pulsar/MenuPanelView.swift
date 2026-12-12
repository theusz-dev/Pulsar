import SwiftUI

struct MenuPanelView: View {
    static let width: CGFloat = 356

    @ObservedObject var monitor: MonitorModel
    @ObservedObject var themes: ThemeStore
    let openDashboard: () -> Void
    let quit: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settingsHovered = false

    private var system: SystemReading? { monitor.snapshot?.system }
    private var thermalState: ProcessInfo.ThermalState? { system?.thermalState }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            temperatureBlock
            metrics
            if let system, system.batteryPercentage != nil { batteryRow(system) }
            footer
        }
        .padding(18)
        .frame(width: Self.width)
        .foregroundStyle(theme.text)
        .background { ThemeBackdrop() }
        .overlay {
            if theme.decoration == .hud {
                HUDCorners(color: theme.text).padding(6)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            PulsarMark(size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(theme.labelCase == .sentence ? "Pulsar" : "PULSAR")
                    .font(theme.font(theme.decoration == .hud ? 19 : 15, theme.decoration == .hud ? .bold : .semibold))
                    .tracking(theme.labelCase == .sentence ? 0 : theme.decoration == .rain ? 4 : 2.6)
                    .shadow(color: theme.glow ?? .clear, radius: theme.decoration == .rain ? 6 : 0)
                Text(monitor.deviceName + " · " + monitor.chipName)
                    .font(theme.labelFont(11, .regular))
                    .foregroundStyle(theme.decoration == .hud ? theme.accent : theme.secondary)
                    .textCase(theme.labelCase == .upper ? .uppercase : theme.labelCase == .lower ? .lowercase : nil)
            }
            Spacer(minLength: 0)
            if let thermalState {
                statusPill(thermalState)
            }
        }
    }

    private func statusPill(_ state: ProcessInfo.ThermalState) -> some View {
        let tint = theme.thermal(state)
        let title = MonitorFormat.thermal(state)
        return HStack(spacing: 5) {
            if !theme.bracketButtons && theme.decoration != .hud {
                Circle().fill(tint).frame(width: 5, height: 5)
            }
            Text(theme.decoration == .hud ? "[ \(title.uppercased()) ]" : theme.labelCase == .sentence ? title : title.uppercased())
                .font(theme.labelFont(10, .semibold))
                .tracking(theme.labelTracking)
                .fixedSize()
        }
        .padding(.horizontal, theme.decoration == .hud ? 0 : 9)
        .padding(.vertical, 5)
        .foregroundStyle(theme.decoration == .hud ? theme.accent : tint)
        .background {
            if theme.isNative {
                Capsule().themedSurface(theme)
            } else if theme.decoration != .hud {
                pillShape.fill(theme.surfaceStyle == .plain ? tint.opacity(0.1) : .clear)
                    .overlay(pillShape.stroke(theme.surfaceStyle == .plain ? .clear : tint.opacity(0.7), lineWidth: 1))
            }
        }
        .accessibilityLabel("Estado térmico: \(title)")
        .help("Estado térmico informado pelo macOS")
    }

    private var pillShape: some Shape {
        RoundedRectangle(cornerRadius: theme.radius == 0 ? 0 : 99)
    }

    private var temperatureBlock: some View {
        let reading = monitor.snapshot?.temperature
        let unit = monitor.temperatureUnit
        let card = theme.surfaceStyle != .plain
        return VStack(alignment: .leading, spacing: 6) {
            Text(theme.label(reading?.title ?? "Temperatura da CPU"))
                .font(theme.labelFont(11))
                .tracking(theme.labelTracking)
                .foregroundStyle(theme.secondary)

            HStack(alignment: .bottom, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(reading.map { MonitorFormat.decimal(unit.convert($0.celsius)) } ?? MonitorFormat.unavailable)
                        .font(theme.font(theme.decoration == .stars ? 58 : 50, theme.displayWeight))
                        .tracking(theme.typeface == .mono ? 0 : -1.5)
                        .monospacedDigit()
                        .foregroundStyle(theme.valueColor)
                        .shadow(color: theme.glow ?? .clear, radius: theme.glow == nil ? 0 : 8)
                        .contentTransition(.numericText())
                    if reading != nil {
                        Text(unit.symbol)
                            .font(theme.font(17, .medium))
                            .foregroundStyle(theme.isNative ? theme.secondary : theme.accent)
                    }
                }
                .animation(theme.isNative && !reduceMotion ? .smooth(duration: 0.5) : nil, value: reading?.celsius)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(MonitorFormat.temperature(reading?.celsius, unit: unit))
                .lineLimit(1)
                .fixedSize()

                Spacer(minLength: 0)

                if reading != nil {
                    MenuSparkline(samples: monitor.history)
                        .frame(height: 30)
                        .padding(.bottom, 7)
                        .accessibilityHidden(true)
                }
            }

            Text(reading?.summary ?? (monitor.snapshot == nil ? "Lendo sensores…" : "Sensor indisponível"))
                .font(theme.labelFont(10, .regular))
                .foregroundStyle(theme.secondary)
                .textCase(theme.labelCase == .upper ? .uppercase : theme.labelCase == .lower ? .lowercase : nil)
                .lineLimit(1)
                .padding(.top, 2)
                .help(reading?.explanation ?? "Leitura dos sensores internos")
        }
        .padding(card ? 14 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { theme.rounded(theme.radius).themedSurface(theme) }
    }

    @ViewBuilder
    private var metrics: some View {
        let values: [(String, String, Double?)] = [
            ("CPU", "cpu", system?.cpuUsage),
            ("RAM", "memorychip", system?.memoryUsage),
            ("SSD", "internaldrive", system?.diskUsage)
        ]
        if theme.surfaceStyle == .plain {
            HStack(spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, item in
                    if index > 0, theme.decoration == .stars {
                        Rectangle().fill(theme.line).frame(width: 1)
                    }
                    metric(title: item.0, value: item.2)
                        .padding(.leading, index == 0 || theme.decoration != .stars ? 0 : 12)
                        .padding(.trailing, index == values.count - 1 ? 0 : 12)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
        } else if theme.isNative {
            // One surface split by hairlines, like a grouped list in System Settings.
            HStack(spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, item in
                    if index > 0 {
                        Rectangle().fill(theme.line).frame(width: theme.borderWidth)
                    }
                    metric(title: item.0, value: item.2)
                        .padding(.horizontal, 12)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 12)
            .background { theme.rounded(theme.radius).themedSurface(theme) }
        } else {
            HStack(spacing: 8) {
                ForEach(values, id: \.0) { item in
                    metric(title: item.0, value: item.2)
                        .padding(10)
                        .background { RoundedRectangle(cornerRadius: max(theme.radius - 4, 0)).themedSurface(theme) }
                }
            }
        }
    }

    private func metric(title: String, value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(theme.labelCase == .lower ? title.lowercased() : title)
                .font(theme.labelFont(10, theme.decoration == .hud ? .bold : .medium))
                .tracking(theme.labelTracking)
                .foregroundStyle(theme.decoration == .hud ? theme.text : theme.secondary)
            Text(MonitorFormat.percent(value, precision: 1))
                .font(theme.font(19, theme.decoration == .stars ? .light : .semibold))
                .monospacedDigit()
                .foregroundStyle(theme.valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            ThemedMeter(fraction: value)
                .padding(.top, 4)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .help(title == "CPU" ? "Fração do tempo ocupado da CPU, somando todos os núcleos no intervalo da leitura" : title == "SSD" ? "Espaço ocupado no volume de inicialização" : "")
    }

    private func batteryRow(_ system: SystemReading) -> some View {
        let status = system.batteryIsCharging ? "carregando" : system.batteryOnAC ? "na tomada" : "na bateria"
        return HStack(spacing: 7) {
            Text(theme.label("Bateria") + " · " + status)
                .tracking(theme.labelTracking / 2)
            Spacer()
            if let celsius = system.batteryCelsius {
                Text(MonitorFormat.temperature(celsius, unit: monitor.temperatureUnit))
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(system.batteryIsWarm ? theme.warning : theme.valueColor)
                    .help(SystemReading.batteryTemperatureHelp(unit: monitor.temperatureUnit))
                Text("·")
            }
            Text(MonitorFormat.percent(system.batteryPercentage))
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundStyle(theme.valueColor)
        }
        .font(theme.labelFont(11, .regular))
        .foregroundStyle(theme.secondary)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button(action: openDashboard) {
                HStack(spacing: 7) {
                    Text(theme.button("Abrir painel"))
                        .tracking(theme.decoration == .hud ? 2 : 0)
                    if !theme.bracketButtons {
                        Spacer(minLength: 4)
                        Image(systemName: theme.decoration == .hud ? "play.fill" : "arrow.up.right")
                            .font(.system(size: theme.decoration == .hud ? 8 : 10, weight: .semibold))
                    }
                }
                .font(theme.font(12, theme.decoration == .hud ? .bold : .semibold))
                .textCase(theme.decoration == .hud ? .uppercase : nil)
                .frame(maxWidth: .infinity, alignment: theme.bracketButtons ? .center : .leading)
                .padding(.horizontal, 13)
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, primary: true))

            Menu {
                Picker("Tema", selection: $themes.themeID) {
                    ForEach(ThemeID.allCases) { Text($0.title).tag($0) }
                }
                Picker("Aparência", selection: $themes.appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .disabled(!themes.themeID.isAdaptive)
                Divider()
                ReadingSettings(monitor: monitor)
                Divider()
                Button("Encerrar Pulsar", action: quit)
                    .keyboardShortcut("q", modifiers: .command)
            } label: {
                Group {
                    if theme.bracketButtons {
                        Text("[ ajustes ]").font(theme.font(12)).padding(.horizontal, 10)
                    } else {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 32)
                    }
                }
                .foregroundStyle(theme.buttonBorder == .clear ? theme.text : theme.buttonText)
                .frame(height: 32)
                .background { ThemedButtonBackground(theme: theme, primary: false, pressed: false, hovered: settingsHovered) }
                .contentShape(Rectangle())
                .onHover { settingsHovered = $0 && theme.isNative }
                .animation(.easeOut(duration: 0.15), value: settingsHovered)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Ajustes do Pulsar")
            .help("Tema, aparência, unidade e barra de menus")
        }
    }
}

/// Unit and menu bar choices, shared by the popover and dashboard settings menus.
struct ReadingSettings: View {
    @ObservedObject var monitor: MonitorModel

    var body: some View {
        Picker("Unidade de temperatura", selection: $monitor.temperatureUnit) {
            ForEach(TemperatureUnit.allCases) { Text($0.title).tag($0) }
        }
        Toggle("Mostrar valor na barra", isOn: $monitor.showsMenuValue)
        Picker("Valor na barra", selection: $monitor.menuDisplay) {
            ForEach(MenuDisplay.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.inline)
        .disabled(!monitor.showsMenuValue)
    }
}

struct PulsarMark: View {
    let size: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        switch theme.decoration {
        case .stars:
            Circle()
                .strokeBorder(theme.text.opacity(0.35))
                .frame(width: size, height: size)
                .overlay {
                    Circle().fill(.white).frame(width: 7, height: 7)
                        .shadow(color: .white.opacity(0.6), radius: 5)
                }
                .accessibilityHidden(true)
        case .hud:
            ZStack {
                Hexagon().stroke(theme.text, lineWidth: 1.5)
                Circle().fill(theme.accent).frame(width: size * 0.22, height: size * 0.22)
            }
            .frame(width: size * 0.94, height: size)
            .accessibilityHidden(true)
        case .rain:
            Text(">_")
                .font(.system(size: size * 0.42, weight: .bold, design: .monospaced))
                .foregroundStyle(theme.text)
                .shadow(color: theme.glow ?? .clear, radius: 5)
                .frame(width: size, height: size)
                .overlay(Rectangle().stroke(theme.surfaceBorder, lineWidth: 1))
                .accessibilityHidden(true)
        case .none, .ambient:
            PulseShape()
                .stroke(theme.accent, style: StrokeStyle(lineWidth: size * 0.065, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.56, height: size * 0.56)
                .frame(width: size, height: size)
                .background { theme.rounded(size * 0.3).themedSurface(theme) }
                .background {
                    if theme.surfaceStyle == .plain {
                        RoundedRectangle(cornerRadius: size * 0.3).fill(theme.accent.opacity(0.1))
                    }
                }
                .accessibilityHidden(true)
        }
    }
}

private struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            let w = rect.width, h = rect.height
            path.move(to: CGPoint(x: w / 2, y: 0))
            path.addLine(to: CGPoint(x: w, y: h * 0.25))
            path.addLine(to: CGPoint(x: w, y: h * 0.75))
            path.addLine(to: CGPoint(x: w / 2, y: h))
            path.addLine(to: CGPoint(x: 0, y: h * 0.75))
            path.addLine(to: CGPoint(x: 0, y: h * 0.25))
            path.closeSubpath()
        }
    }
}

/// A usage bar drawn in the theme's meter style.
struct ThemedMeter: View {
    let fraction: Double?
    var tint: Color? = nil
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fill = tint ?? theme.meterFill
        let amount = max(0, min(fraction ?? 0, 1))
        GeometryReader { proxy in
            let width = proxy.size.width
            switch theme.meter {
            case .capsule:
                Capsule().fill(theme.meterTrack)
                    .overlay(alignment: .leading) {
                        Capsule().fill(fill).frame(width: width * amount)
                    }
            case .hairline:
                Rectangle().fill(theme.meterTrack).frame(height: 1)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(fill).frame(width: width * amount, height: 1)
                    }
                    .frame(maxHeight: .infinity)
            case .segmented:
                Canvas { context, size in
                    var x: CGFloat = 0
                    while x < size.width {
                        let lit = x < size.width * amount
                        context.fill(Path(CGRect(x: x, y: 0, width: 4, height: size.height)), with: .color(lit ? fill : theme.meterTrack))
                        x += 6
                    }
                }
            case .bracket:
                ZStack(alignment: .leading) {
                    Rectangle().fill(theme.meterTrack).frame(height: 1)
                    Rectangle().fill(fill).frame(width: width * amount)
                }
                .overlay(alignment: .leading) { Rectangle().fill(fill).frame(width: 1) }
                .overlay(alignment: .trailing) { Rectangle().fill(fill).frame(width: 1) }
            }
        }
        .frame(height: theme.meter == .hairline ? 3 : theme.meter == .capsule ? 4 : 6)
        // Native themes let the bar glide to each new reading instead of jumping.
        .animation(theme.isNative && !reduceMotion ? .smooth(duration: 0.6) : nil, value: amount)
    }
}

struct ThemedButtonStyle: ButtonStyle {
    let theme: Theme
    var primary = true

    func makeBody(configuration: Configuration) -> some View {
        ThemedButton(configuration: configuration, theme: theme, primary: primary)
    }

    /// Native themes light the button on hover and press it in a little, as in the Meridian.
    private struct ThemedButton: View {
        let configuration: Configuration
        let theme: Theme
        let primary: Bool
        @State private var hovered = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .foregroundStyle(primary ? theme.buttonText : theme.text)
                .background { ThemedButtonBackground(theme: theme, primary: primary, pressed: pressed, hovered: hovered) }
                .scaleEffect(theme.isNative && pressed && !reduceMotion ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: pressed)
                .animation(.easeOut(duration: 0.15), value: hovered)
                .onHover { hovered = $0 && theme.isNative }
        }
    }
}

struct ThemedButtonBackground: View {
    let theme: Theme
    let primary: Bool
    let pressed: Bool
    var hovered = false

    var body: some View {
        let shape = theme.buttonRadius.map { AnyShape(theme.rounded($0)) } ?? AnyShape(Capsule())
        let border = theme.buttonBorder == .clear ? Color.clear : primary ? theme.buttonBorder : theme.buttonBorder.opacity(0.55)
        ZStack {
            if primary {
                // A light overlay vanishes on an ice-white button, so hover brightens the fill itself.
                shape.fill(theme.buttonFill)
                    .brightness(hovered ? (theme.isDark ? 0.05 : 0.14) : 0)
            } else if theme.surfaceStyle == .glass || theme.isNative {
                shape.themedSurface(theme)
            } else if theme.buttonBorder == .clear {
                shape.fill(theme.surface == .clear ? theme.line : theme.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
            } else {
                shape.fill(theme.buttonFill == .clear ? .clear : theme.background)
            }
            shape.fill(Color.primary.opacity(pressed ? 0.12 : hovered && !primary ? 0.06 : 0))
            shape.stroke(border, lineWidth: 1)
        }
    }
}

private struct MenuSparkline: View {
    let samples: [MonitorSample]
    @Environment(\.theme) private var theme

    var body: some View {
        let color = theme.decoration == .hud ? theme.accent : theme.decoration == .stars ? theme.text : theme.accent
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

            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: theme.decoration == .stars ? 1.1 : 1.6, lineCap: .round, lineJoin: .round))
            if let end {
                context.fill(Path(ellipseIn: CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)), with: .color(theme.decoration == .rain ? theme.valueColor : color))
            }
        }
    }
}
