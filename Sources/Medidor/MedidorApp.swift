import SwiftUI

@main
enum Entrada {
    static func main() {
        // Medidor --sensors → lista de sensores en la terminal, sin abrir la app
        if CommandLine.arguments.contains("--sensors") {
            SensorDump.run()
            return
        }
        MedidorApp.main()
    }
}

struct MedidorApp: App {
    @StateObject private var monitor = Monitor.shared

    init() {
        // Medidor --snapshot ruta.png  → guarda una imagen del panel y se cierra (para pruebas)
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let path = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                MainActor.assumeIsolated { Snapshot.save(to: path) }
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(monitor)
        } label: {
            Image(nsImage: monitor.statusImage)
        }
        .menuBarExtraStyle(.window)
    }
}

enum Snapshot {
    @MainActor static func save(to path: String) {
        let m = Monitor.shared
        m.processes = topProcesses()
        let view = PanelView().environmentObject(m)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let cg = renderer.cgImage {
            let rep = NSBitmapImageRep(cgImage: cg)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
        NSApp.terminate(nil)
    }
}
