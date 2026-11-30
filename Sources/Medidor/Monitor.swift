import AppKit
import SwiftUI

enum Pref {
    static let barCPU = "bar.cpu"
    static let barGPU = "bar.gpu"
    static let barMem = "bar.mem"
    static let barNet = "bar.net"
    static let barDisk = "bar.disk"
    static let barTemp = "bar.temp"
    static let barFan = "bar.fan"
    static let interval = "interval"

    static func register() {
        UserDefaults.standard.register(defaults: [
            barCPU: true, barGPU: false, barMem: true, barNet: true, barDisk: false, barTemp: true, barFan: false, interval: 2.0,
        ])
    }
    static func on(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
}

@MainActor
final class Monitor: ObservableObject {
    static let shared = Monitor()
    static let historyLength = 60

    @Published var cpu = CPUSample()
    @Published var cpuHistory: [Double] = []
    @Published var gpu: Double?
    @Published var gpuHistory: [Double] = []
    @Published var memory = MemorySample()
    @Published var memHistory: [Double] = []
    @Published var down: Double = 0
    @Published var up: Double = 0
    @Published var downHistory: [Double] = []
    @Published var upHistory: [Double] = []
    @Published var totalDown: Double = 0
    @Published var totalUp: Double = 0
    @Published var diskSpace: (free: Double, total: Double)?
    @Published var diskRead: Double = 0
    @Published var diskWrite: Double = 0
    @Published var battery: BatterySample?
    @Published var thermal: ProcessInfo.ThermalState = .nominal
    @Published var load: [Double] = [0, 0, 0]
    @Published var processes: [ProcInfo] = []
    @Published var thermals = ThermalSample()
    @Published var tempHistory: [Double] = []
    var sensorSource: SensorSource { sensors.source }
    @Published var statusImage = NSImage(size: NSSize(width: 40, height: 18))

    private let cpuSampler = CPUSampler()
    private let netSampler = NetworkSampler()
    private let diskSampler = DiskIOSampler()
    private let sensors = SensorReader()
    private var timer: Timer?
    private var tickCount = 0
    private var loadingProcesses = false

    init() {
        Pref.register()
        tick()
        restartTimer()
        // SwiftUI escribe en UserDefaults mientras dibuja; redibujar la barra ahí mismo anida
        // dos renders y bloquea. Por eso se aplaza al siguiente ciclo y se agrupan los avisos.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.scheduleSettingsRefresh() } }
        }
    }

    private var settingsRefreshPending = false
    private func scheduleSettingsRefresh() {
        guard !settingsRefreshPending else { return }
        settingsRefreshPending = true
        DispatchQueue.main.async { MainActor.assumeIsolated {
            self.settingsRefreshPending = false
            self.renderStatus()
            if self.timer?.timeInterval != self.interval { self.restartTimer() }
        } }
    }

    var interval: TimeInterval { max(1, UserDefaults.standard.double(forKey: Pref.interval)) }

    private func restartTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func push(_ value: Double, into history: inout [Double]) {
        history.append(value)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }

    func tick() {
        tickCount += 1

        if let c = cpuSampler.sample() { cpu = c; push(c.total, into: &cpuHistory) }
        if let g = sampleGPU() { gpu = g; push(g, into: &gpuHistory) }
        if let m = sampleMemory() { memory = m; push(m.fraction, into: &memHistory) }
        if let n = netSampler.sample() {
            down = n.down; up = n.up
            totalDown += n.down * interval; totalUp += n.up * interval
            push(n.down, into: &downHistory); push(n.up, into: &upHistory)
        }
        if let d = diskSampler.sample() { diskRead = d.read; diskWrite = d.write }
        if tickCount % 5 == 1 {   // lo que cambia despacio
            diskSpace = sampleDiskSpace()
            battery = sampleBattery()
        }
        thermal = ProcessInfo.processInfo.thermalState
        thermals = sensors.sample()
        if let c = thermals.cpu { push(c, into: &tempHistory) }
        var l = [Double](repeating: 0, count: 3)
        if getloadavg(&l, 3) == 3 { load = l }

        if panelIsOpen { refreshProcesses() }
        renderStatus()
    }

    /// El panel desplegable es una ventana visible distinta del propio icono de la barra.
    private var panelIsOpen: Bool {
        NSApp.windows.contains { $0.isVisible && !$0.className.contains("StatusBar") }
    }

    func refreshProcesses() {
        guard !loadingProcesses else { return }
        loadingProcesses = true
        DispatchQueue.global(qos: .utility).async {
            let list = topProcesses()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.processes = list
                    self.loadingProcesses = false
                }
            }
        }
    }

    func renderStatus() {
        let renderer = ImageRenderer(content: StatusBarView(m: self))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        if let image = renderer.nsImage {
            image.isTemplate = true   // se adapta sola a barra clara u oscura
            statusImage = image
        }
    }
}
