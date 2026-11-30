import Foundation
import CSensors

// Temperaturas y ventiladores en Mac con Apple Silicon (M1 a M6 y sus Pro / Max / Ultra).
//
// Apple no documenta los sensores y cambia sus nombres en cada generación de chip. Por eso:
//   1. Tabla propia por generación (ChipCatalog), recopilada de varias fuentes públicas.
//   2. Cada clave se comprueba en el Mac en el que corre: solo se usan las que existen y dan
//      un valor razonable. Así una clave equivocada no estropea la media.
//   3. Si el chip no está en la tabla o casi nada responde, se descubren los sensores solos
//      por su prefijo (Tp/Te = CPU, Tg = GPU).
//   4. Si tampoco hay suerte, la CPU sale de los sensores genéricos del chip (HID "PMU tdie").
// `Medidor --sensors` enseña qué ha elegido y la lista completa, para adaptarlo a otro chip.

struct Fan {
    var rpm: Double
    var min: Double
    var max: Double
    var fraction: Double { max > min ? Swift.max(0, Swift.min(1, (rpm - min) / (max - min))) : 0 }
}

struct ThermalSample {
    var cpu: Double?        // media de los sensores de CPU
    var cpuMax: Double?     // el más caliente
    var gpu: Double?
    var ssd: Double?
    var battery: Double?
    var fans: [Fan] = []
}

/// De dónde salen las temperaturas de CPU y GPU en este Mac.
enum SensorSource: CustomStringConvertible {
    case table(Int)      // tabla de la generación N
    case discovered      // descubiertos por prefijo
    case generic         // sensores HID del chip
    case none

    var description: String {
        switch self {
        case .table(let g): "tabla M\(g)"
        case .discovered: "detectados automáticamente"
        case .generic: "sensores genéricos del chip"
        case .none: "sin sensores"
        }
    }
}

enum ChipCatalog {
    struct Keys {
        let cpu: [String]
        let gpu: [String]
    }

    /// "Apple M3 Pro" → 3. Nil en Intel o si no se reconoce.
    static func generation(of brand: String) -> Int? {
        guard let r = brand.range(of: #"Apple M(\d+)"#, options: .regularExpression) else { return nil }
        return Int(brand[r].dropFirst("Apple M".count))
    }

    static var brand: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        return String(cString: buf)
    }

    /// Candidatas por generación. Si una generación tiene varios esquemas de nombres
    /// (el M1 normal no se parece al M1 Pro/Max), se prueban todos y gana el que más responde.
    /// En cada trío de claves de un mismo núcleo se usa la del medio, que es la más estable.
    static func keys(for generation: Int) -> [Keys] {
        switch generation {
        case 1:
            return [
                // M1 Pro, M1 Max y M1 Ultra (comprobado en un M1 Max)
                Keys(cpu: ["Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b",   // rendimiento
                           "Tp09", "Tp0T"],                                                  // eficiencia
                     gpu: ["Tg05", "Tg0D", "Tg0L", "Tg0T", "Tg0b", "Tg0j", "Tg0r", "Tg0z"]),
                // M1 normal (comprobado en un MacBook Air M1): grupos de 4 claves a/b/x/z;
                // la «a» es la que coincide con los sensores del chip.
                Keys(cpu: ["Tp2a", "Tp3a", "Tp4a", "Tp5a", "Tp7a", "Tp8a", "Tp9a",
                           "Te0a", "Te3a"],
                     gpu: ["Th1a", "Ts1a"]),
            ]
        case 2:
            return [Keys(
                cpu: ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j",
                      "Te05"],
                gpu: ["Tg0f", "Tg0j", "Tg0n", "Tg0r", "Tg1h", "Tg1l"])]
        case 3:
            return [Keys(
                cpu: ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0T", "Tp0X", "Tp0b",
                      "Tp0f", "Tp0j", "Tp0n", "Tp0r", "Tp0v", "Tp0z",
                      "Tp0S", "Tp0V", "Tp0h", "Tp17", "Tp1F", "Tp1J", "Tp1R",
                      "Te05", "Te0H", "Te0L", "Te0S"],
                gpu: ["Tg05", "Tg0D", "Tg0L", "Tg0P", "Tg0X", "Tg0b", "Tg0j", "Tg01", "Tg0V", "Tg0v",
                      "Tg0z", "Tg13", "Tg17", "Tg1B", "Tg1F", "Tg1l", "Tg1t", "Tg1y"])]
        case 4:
            return [Keys(
                cpu: ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0T", "Tp0V", "Tp0X",
                      "Tp0Y", "Tp0b", "Tp0e", "Tp0i", "Tp1B", "Tp1F", "Tp1R", "Tp2J", "Tp2M",
                      "Te05", "Te09", "Te0H", "Te0S"],
                gpu: ["Tg05", "Tg0D", "Tg0H", "Tg0L", "Tg0P", "Tg0S", "Tg0V", "Tg0Y", "Tg0e", "Tg0k",
                      "Tg0n", "Tg0z", "Tg1F", "Tg1V", "Tg1d", "Tg1l"])]
        case 5:
            return [Keys(
                cpu: ["Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U", "Tp0X",
                      "Tp0a", "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0p", "Tp0u", "Tp0y",
                      "Te04", "Te08", "Te0C", "Te0R"],
                gpu: ["Tg0U", "Tg0X", "Tg0d", "Tg0g", "Tg0j", "Tg1Y", "Tg1c", "Tg1g"])]
        default:
            return []    // M6 y posteriores: se descubren solos
        }
    }
}

/// Temperaturas y ventiladores. Lee el SMC y, si hace falta, los sensores HID.
final class SensorReader {
    let brand = ChipCatalog.brand
    private(set) var source: SensorSource = .none
    private(set) var cpuKeys: [String] = []
    private(set) var gpuKeys: [String] = []
    private let smcAvailable: Bool
    private var type = [CChar](repeating: 0, count: 5)
    private var resolved = false

    init() { smcAvailable = smc_open() == 0 }
    deinit { smc_close() }

    private static func plausible(_ t: Double) -> Bool { t >= 10 && t <= 120 }

    private func smc(_ key: String) -> Double? {
        guard smcAvailable else { return nil }
        var v = 0.0
        return smc_read(key, &v, &type) == 0 ? v : nil
    }

    private func valid(_ keys: [String]) -> [String] {
        keys.filter { smc($0).map(Self.plausible) ?? false }
    }

    /// Decide una vez qué claves usar en este Mac.
    private func resolve() {
        resolved = true
        // Para pruebas: MEDIDOR_SENSORES=auto (saltar la tabla) o =generico (solo HID).
        let force = ProcessInfo.processInfo.environment["MEDIDOR_SENSORES"]
        if force == "generico" { source = .generic; return }
        if force != "auto", let gen = ChipCatalog.generation(of: brand) {
            // Gana el esquema que más claves válidas tiene en proporción.
            let best = ChipCatalog.keys(for: gen)
                .map { (table: $0, cpu: valid($0.cpu)) }
                .max { Double($0.cpu.count) / Double($0.table.cpu.count) < Double($1.cpu.count) / Double($1.table.cpu.count) }
            // Si responde menos de un tercio de la tabla, probablemente no es la buena.
            if let best, best.cpu.count >= 2, Double(best.cpu.count) >= Double(best.table.cpu.count) / 3 {
                cpuKeys = best.cpu
                gpuKeys = valid(best.table.gpu)
                source = .table(gen)
                return
            }
        }
        if smcAvailable {
            var cpu: [String] = [], gpu: [String] = []
            var key = [CChar](repeating: 0, count: 5)
            for i in 0..<smc_key_count() {
                guard smc_key_at(i, &key) == 0 else { continue }
                let k = String(cString: key)
                guard k.hasPrefix("Tp") || k.hasPrefix("Te") || k.hasPrefix("Tg"),
                      let v = smc(k), Self.plausible(v) else { continue }
                if k.hasPrefix("Tg") { gpu.append(k) } else { cpu.append(k) }
            }
            // Algunos chips dan cada sensor en 4 claves (…a, …b, …x, …z) y las tres últimas marcan
            // de más. Si existe la «a», se descartan sus hermanas.
            func trim(_ keys: [String]) -> [String] {
                let set = Set(keys)
                return keys.filter { k in
                    guard let last = k.last, "bxz".contains(last) else { return true }
                    return !set.contains(String(k.dropLast()) + "a")
                }
            }
            cpu = trim(cpu); gpu = trim(gpu)
            if cpu.count >= 2 {
                cpuKeys = cpu
                gpuKeys = gpu
                source = .discovered
                return
            }
        }
        source = .generic
    }

    private func temps(_ keys: [String]) -> [Double] {
        keys.compactMap(smc).filter(Self.plausible)
    }

    func sample() -> ThermalSample {
        if !resolved { resolve() }
        var t = ThermalSample()
        let hid = Self.hidTemperatures()

        var cpu = temps(cpuKeys)
        if cpu.isEmpty {
            // Sensores genéricos: los de los grupos de núcleos si existen; si no, los del chip.
            cpu = hid.filter { $0.name.contains("ACC MTR Temp") }.map(\.value)
            if cpu.isEmpty { cpu = hid.filter { $0.name.hasPrefix("PMU tdie") }.map(\.value) }
        }
        if !cpu.isEmpty {
            t.cpu = cpu.reduce(0, +) / Double(cpu.count)
            t.cpuMax = cpu.max()
        }
        let gpu = temps(gpuKeys)
        if !gpu.isEmpty { t.gpu = gpu.reduce(0, +) / Double(gpu.count) }

        let battery = temps(["TB0T", "TB1T", "TB2T"])
        t.battery = battery.max() ?? hid.filter { $0.name == "gas gauge battery" }.map(\.value).max()
        t.ssd = hid.filter { $0.name.hasPrefix("NAND") }.map(\.value).max()

        // Los ventiladores usan las mismas claves en todos los Mac. Los Air no tienen.
        let fanCount = Int(smc("FNum") ?? 0)
        for i in 0..<min(fanCount, 4) {
            if let rpm = smc("F\(i)Ac") {
                t.fans.append(Fan(rpm: max(0, rpm), min: smc("F\(i)Mn") ?? 0, max: smc("F\(i)Mx") ?? 6000))
            }
        }
        return t
    }

    static func hidTemperatures() -> [(name: String, value: Double)] {
        let max = 160, len = 64
        let names = UnsafeMutablePointer<CChar>.allocate(capacity: max * len)
        names.initialize(repeating: 0, count: max * len)
        defer { names.deallocate() }
        var values = [Double](repeating: 0, count: max)
        let n = Int(hid_temperatures(names, Int32(len), &values, Int32(max)))
        return (0..<n).compactMap { i in
            let v = values[i]
            // Lectura acotada a los 64 bytes de cada nombre, aunque faltara el cero final.
            let bytes = UnsafeBufferPointer(start: UnsafeRawPointer(names + i * len).assumingMemoryBound(to: UInt8.self), count: len)
            let name = String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            return plausible(v) ? (name, v) : nil
        }
    }
}

/// `Medidor --sensors`: qué ha elegido la app en este Mac y la lista completa de sensores.
enum SensorDump {
    static func run() {
        let reader = SensorReader()
        let s = reader.sample()
        func f(_ v: Double?) -> String { v.map { String(format: "%.1f °C", $0) } ?? "–" }

        print("== Medidor en este Mac ==")
        print("Chip:", reader.brand)
        print("Fuente:", reader.source)
        print("CPU:", f(s.cpu), "(máx \(f(s.cpuMax)))", "con", reader.cpuKeys.count, "sensores:", reader.cpuKeys.joined(separator: " "))
        print("GPU:", f(s.gpu), "con", reader.gpuKeys.count, "sensores:", reader.gpuKeys.joined(separator: " "))
        print("SSD:", f(s.ssd), " Batería:", f(s.battery))
        for (i, fan) in s.fans.enumerated() { print("Ventilador \(i):", Int(fan.rpm), "rpm (\(Int(fan.min))–\(Int(fan.max)))") }
        if s.fans.isEmpty { print("Ventiladores: ninguno") }

        print("\n== Sensores HID ==")
        for t in SensorReader.hidTemperatures() { print(t.name, String(format: "%.1f", t.value)) }

        print("\n== SMC (temperaturas y ventiladores) ==")
        guard smc_open() == 0 else { print("no se pudo abrir el SMC"); return }
        var key = [CChar](repeating: 0, count: 5)
        var type = [CChar](repeating: 0, count: 5)
        for i in 0..<smc_key_count() {
            guard smc_key_at(i, &key) == 0 else { continue }
            let k = String(cString: key)
            guard k.hasPrefix("T") || k.hasPrefix("F") else { continue }
            var v = 0.0
            if smc_read(k, &v, &type) == 0 { print(k, String(cString: type), String(format: "%.2f", v)) }
        }
    }
}
