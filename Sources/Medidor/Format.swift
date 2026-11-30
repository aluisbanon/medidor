import Foundation

enum Fmt {
    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    static func num(_ v: Double, _ decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f", locale: Locale.current, v)
    }

    /// Velocidad compacta en base 1000: "820 KB/s", "1,2 MB/s".
    static func rate(_ bytesPerSec: Double, compact: Bool = false) -> String {
        let units = compact ? ["B", "K", "M", "G"] : ["B/s", "KB/s", "MB/s", "GB/s"]
        var v = max(0, bytesPerSec), i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        let n = (i == 0 || v >= 100) ? num(v, 0) : num(v, 1)
        return "\(n) \(units[i])"
    }

    /// Tamaño en base 1024 para memoria.
    static func mem(_ bytes: Double) -> String {
        let gb = bytes / 1_073_741_824
        return gb >= 1 ? "\(num(gb)) GB" : "\(num(bytes / 1_048_576, 0)) MB"
    }

    /// Tamaño en base 1000 para disco y tráfico (como Finder).
    static func size(_ bytes: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var v = max(0, bytes), i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        return "\(i == 0 ? num(v, 0) : num(v, 1)) \(units[i])"
    }

    static func duration(minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    static func uptime(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d) d \(h) h" }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }
}
