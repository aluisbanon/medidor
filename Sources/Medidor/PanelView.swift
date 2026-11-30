import SwiftUI
import Charts
import ServiceManagement

/// El panel que se abre al pulsar en la barra de menús.
struct PanelView: View {
    @EnvironmentObject var m: Monitor
    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            cpuCard
            HStack(spacing: 8) {
                gpuCard
                batteryCard
            }
            temperatureCard
            memoryCard
            networkCard
            diskCard
            processCard
            footer
        }
        .padding(12)
        .frame(width: 360)
        .onAppear { m.refreshProcesses() }
    }

    // MARK: Cabecera

    private var header: some View {
        HStack {
            Text("Medidor").font(.headline)
            Spacer()
            Label(thermalText, systemImage: "flame")
                .foregroundStyle(thermalColor)
            Text("·").foregroundStyle(.tertiary)
            Text("encendido \(Fmt.uptime(ProcessInfo.processInfo.systemUptime))")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var thermalText: String {
        switch m.thermal {
        case .nominal: "Sin limitar"
        case .fair: "Algo cargado"
        case .serious: "Limitando por calor"
        case .critical: "Calor crítico"
        @unknown default: "—"
        }
    }

    private var thermalColor: Color {
        switch m.thermal {
        case .nominal: .secondary
        case .fair: .yellow
        default: .red
        }
    }

    // MARK: CPU

    private var cpuCard: some View {
        Card(title: "CPU", icon: "cpu", value: Fmt.pct(m.cpu.total), tint: .blue) {
            HistoryChart(series: [("cpu", m.cpuHistory, .blue)], domain: 0...1)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(m.cpu.cores.enumerated()), id: \.offset) { _, v in
                    MeterBar(value: v, color: .blue).frame(height: 22)
                }
            }
            HStack {
                Legend(color: .blue, text: "Usuario \(Fmt.pct(m.cpu.user))")
                Legend(color: .cyan, text: "Sistema \(Fmt.pct(m.cpu.system))")
                Spacer()
                Text("Carga \(m.load.map { Fmt.num($0, 2) }.joined(separator: "  "))")
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: GPU y batería

    private var gpuCard: some View {
        Card(title: "GPU", icon: "square.stack.3d.up", value: m.gpu.map(Fmt.pct) ?? "–", tint: .purple) {
            HistoryChart(series: [("gpu", m.gpuHistory, .purple)], domain: 0...1, height: 30)
        }
    }

    @ViewBuilder private var batteryCard: some View {
        if let b = m.battery {
            Card(title: "Batería", icon: batteryIcon(b), value: Fmt.pct(b.percent), tint: b.percent < 0.2 ? .red : .green) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(batteryState(b))
                    if let mins = b.minutesLeft {
                        Text(b.charging ? "llena en \(Fmt.duration(minutes: mins))" : "quedan \(Fmt.duration(minutes: mins))")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
            }
        }
    }

    private func batteryState(_ b: BatterySample) -> String {
        if b.charging { return "Cargando" }
        if b.charged || b.onAC { return "Enchufado" }
        return "Con batería"
    }

    private func batteryIcon(_ b: BatterySample) -> String {
        if b.charging { return "battery.100.bolt" }
        switch b.percent {
        case ..<0.13: return "battery.0"
        case ..<0.38: return "battery.25"
        case ..<0.63: return "battery.50"
        case ..<0.88: return "battery.75"
        default: return "battery.100"
        }
    }

    // MARK: Temperatura

    private func tempColor(_ t: Double?) -> Color {
        guard let t else { return .secondary }
        if t >= 90 { return .red }
        if t >= 75 { return .orange }
        return .green
    }

    private func deg(_ t: Double?) -> String { t.map { "\(Fmt.num($0, 0)) °C" } ?? "–" }

    private var temperatureCard: some View {
        let t = m.thermals
        return Card(title: "Temperatura", icon: "thermometer.medium", value: deg(t.cpu), tint: tempColor(t.cpu)) {
            HistoryChart(series: [("cpu", m.tempHistory, tempColor(t.cpu))], domain: 25...105, height: 32)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                GridRow {
                    TempItem(name: "CPU", value: deg(t.cpu), detail: t.cpuMax.map { "máx \(Fmt.num($0, 0))°" }, color: tempColor(t.cpu))
                    TempItem(name: "GPU", value: deg(t.gpu), detail: nil, color: tempColor(t.gpu))
                }
                GridRow {
                    TempItem(name: "SSD", value: deg(t.ssd), detail: nil, color: tempColor(t.ssd))
                    TempItem(name: "Batería", value: deg(t.battery), detail: nil, color: (t.battery ?? 0) >= 40 ? .orange : .green)
                }
            }
            switch m.sensorSource {
            case .discovered:
                Text("Tu chip no está en la tabla: sensores detectados solos. La media es fiable; el máximo puede salir algo alto.")
                    .font(.caption2).foregroundStyle(.secondary)
            case .generic, .none:
                Text("Solo hay sensores genéricos: la CPU puede marcar unos grados menos de lo real y la GPU no sale.")
                    .font(.caption2).foregroundStyle(.secondary)
            case .table:
                EmptyView()
            }
            ForEach(Array(t.fans.enumerated()), id: \.offset) { i, fan in
                HStack(spacing: 8) {
                    Image(systemName: "fanblades").foregroundStyle(.secondary)
                    Text(t.fans.count > 1 ? (i == 0 ? "Ventilador izq." : "Ventilador der.") : "Ventilador")
                        .frame(width: 96, alignment: .leading)
                    StackedBar(parts: [(fan.fraction, .cyan)]).frame(height: 6)
                    Text(fan.rpm < 1 ? "parado" : "\(Int(fan.rpm)) rpm")
                        .monospacedDigit().frame(width: 66, alignment: .trailing)
                }
                .font(.caption)
            }
        }
    }

    // MARK: Memoria

    private var pressureColor: Color {
        switch m.memory.pressure {
        case 4: .red
        case 2: .yellow
        default: .green
        }
    }

    private var memoryCard: some View {
        let mem = m.memory
        return Card(title: "Memoria", icon: "memorychip", value: Fmt.pct(mem.fraction), tint: pressureColor) {
            StackedBar(parts: [
                (mem.app / max(1, mem.total), .green),
                (mem.wired / max(1, mem.total), .orange),
                (mem.compressed / max(1, mem.total), .pink),
            ])
            .frame(height: 8)
            HStack {
                Legend(color: .green, text: "Apps \(Fmt.mem(mem.app))")
                Legend(color: .orange, text: "Fija \(Fmt.mem(mem.wired))")
                Legend(color: .pink, text: "Compr. \(Fmt.mem(mem.compressed))")
            }
            .font(.caption2).foregroundStyle(.secondary)
            HStack {
                Text("\(Fmt.mem(mem.used)) de \(Fmt.mem(mem.total))")
                Text("·").foregroundStyle(.tertiary)
                Text("Presión \(mem.pressure == 4 ? "crítica" : mem.pressure == 2 ? "alta" : "normal")")
                    .foregroundStyle(pressureColor)
                Spacer()
                Text("Swap \(Fmt.mem(mem.swapUsed))")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Red

    private var networkCard: some View {
        Card(title: "Red", icon: "network", value: "", tint: .primary) {
            HistoryChart(series: [("Bajada", m.downHistory, .blue), ("Subida", m.upHistory, .orange)], domain: nil)
            HStack {
                Legend(color: .blue, text: "↓ \(Fmt.rate(m.down))")
                Legend(color: .orange, text: "↑ \(Fmt.rate(m.up))")
                Spacer()
                Text("Total ↓ \(Fmt.size(m.totalDown))  ↑ \(Fmt.size(m.totalUp))")
                    .help("Tráfico desde que se abrió Medidor")
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Disco

    private var diskCard: some View {
        let used = m.diskSpace.map { ($0.total - $0.free) / max(1, $0.total) } ?? 0
        return Card(title: "Disco", icon: "internaldrive", value: Fmt.pct(used), tint: used > 0.9 ? .red : .teal) {
            StackedBar(parts: [(used, .teal)]).frame(height: 8)
            HStack {
                if let s = m.diskSpace {
                    Text("\(Fmt.size(s.free)) libres de \(Fmt.size(s.total))")
                }
                Spacer()
                Text("Lee \(Fmt.rate(m.diskRead))  ·  Escribe \(Fmt.rate(m.diskWrite))")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Procesos

    private var processCard: some View {
        Card(title: "Procesos que más gastan", icon: "list.bullet", value: "", tint: .primary) {
            VStack(spacing: 3) {
                ForEach(m.processes) { p in
                    HStack {
                        Text(p.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(Fmt.mem(p.memory)).foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
                        Text("\(Fmt.num(p.cpu))%").frame(width: 48, alignment: .trailing)
                    }
                    .font(.caption.monospacedDigit())
                }
                if m.processes.isEmpty {
                    Text("Cargando…").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Pie y ajustes

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button {
                    withAnimation(.snappy) { showSettings.toggle() }
                } label: {
                    Label("Ajustes", systemImage: showSettings ? "chevron.down" : "chevron.right")
                }
                Spacer()
                Button("Monitor de Actividad") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                }
                Button("Salir") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.caption)
            if showSettings { SettingsView() }
        }
    }
}

struct SettingsView: View {
    @AppStorage(Pref.barCPU) private var cpu = true
    @AppStorage(Pref.barGPU) private var gpu = false
    @AppStorage(Pref.barMem) private var mem = true
    @AppStorage(Pref.barNet) private var net = true
    @AppStorage(Pref.barDisk) private var disk = false
    @AppStorage(Pref.barTemp) private var temp = true
    @AppStorage(Pref.barFan) private var fan = false
    @AppStorage(Pref.interval) private var interval = 2.0
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("En la barra de menús").font(.caption).foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                GridRow {
                    Toggle("CPU", isOn: $cpu)
                    Toggle("GPU", isOn: $gpu)
                    Toggle("Memoria", isOn: $mem)
                    Toggle("Temperatura", isOn: $temp)
                }
                GridRow {
                    Toggle("Red", isOn: $net)
                    Toggle("Disco", isOn: $disk)
                    Toggle("Ventiladores", isOn: $fan)
                }
            }
            .toggleStyle(.checkbox)
            Picker("Actualizar cada", selection: $interval) {
                Text("1 s").tag(1.0)
                Text("2 s").tag(2.0)
                Text("5 s").tag(5.0)
            }
            .pickerStyle(.segmented)
            Toggle("Abrir al iniciar sesión", isOn: $launchAtLogin)
                .toggleStyle(.checkbox)
                .onChange(of: launchAtLogin) { _, on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        loginError = nil
                    } catch {
                        loginError = error.localizedDescription
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            if let loginError { Text(loginError).font(.caption2).foregroundStyle(.red) }
        }
        .font(.caption)
        .padding(10)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Piezas

struct Card<Content: View>: View {
    let title: String
    let icon: String
    let value: String
    let tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label(title, systemImage: icon).font(.subheadline.weight(.semibold))
                Spacer()
                Text(value)
                    .font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
                    .foregroundStyle(tint)
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct HistoryChart: View {
    let series: [(name: String, values: [Double], color: Color)]
    let domain: ClosedRange<Double>?
    var height: CGFloat = 40

    private struct Point: Identifiable {
        let id: String
        let series: String
        let x: Int
        let y: Double
    }

    private var points: [Point] {
        series.flatMap { s in
            let offset = Monitor.historyLength - s.values.count
            return s.values.enumerated().map { i, v in
                Point(id: "\(s.name)-\(i)", series: s.name, x: i + offset, y: v)
            }
        }
    }

    var body: some View {
        let chart = Chart(points) { p in
            // El relleno empieza en el suelo de la escala (25 °C en la de temperatura), no en 0:
            // si no, se sale por debajo de la gráfica y tapa lo que hay debajo.
            AreaMark(x: .value("t", p.x), yStart: .value("base", domain?.lowerBound ?? 0), yEnd: .value("v", p.y))
                .foregroundStyle(by: .value("serie", p.series))
                .opacity(0.35)
                .interpolationMethod(.monotone)
            LineMark(x: .value("t", p.x), y: .value("v", p.y))
                .foregroundStyle(by: .value("serie", p.series))
                .lineStyle(StrokeStyle(lineWidth: 1.2))
                .interpolationMethod(.monotone)
        }
        .chartForegroundStyleScale(domain: series.map(\.name), range: series.map(\.color))
        .chartLegend(.hidden)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...(Monitor.historyLength - 1))
        .frame(height: height)

        Group {
            if let domain {
                chart.chartYScale(domain: domain)
            } else {
                chart
            }
        }
        .clipped()   // nada de la gráfica puede salirse de su recuadro
    }
}

struct MeterBar: View {
    let value: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2).fill(.quaternary)
                RoundedRectangle(cornerRadius: 2).fill(color.gradient)
                    .frame(height: g.size.height * CGFloat(min(1, max(0, value))))
            }
        }
    }
}

struct StackedBar: View {
    let parts: [(fraction: Double, color: Color)]
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                HStack(spacing: 0) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                        Rectangle().fill(p.color).frame(width: g.size.width * CGFloat(min(1, max(0, p.fraction))))
                    }
                }
                .clipShape(Capsule())
            }
        }
    }
}

struct TempItem: View {
    let name: String
    let value: String
    let detail: String?
    let color: Color
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(name).foregroundStyle(.secondary).frame(width: 48, alignment: .leading)
            Text(value).monospacedDigit()
            if let detail { Text(detail).foregroundStyle(.tertiary).monospacedDigit() }
        }
        .font(.caption)
    }
}

struct Legend: View {
    let color: Color
    let text: String
    var body: some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).monospacedDigit()
        }
    }
}
