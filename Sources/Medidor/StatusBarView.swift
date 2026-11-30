import SwiftUI

/// Lo que se dibuja en la barra de menús. Se renderiza a imagen plantilla (monocroma).
struct StatusBarView: View {
    let m: Monitor

    var body: some View {
        HStack(spacing: 9) {
            if Pref.on(Pref.barCPU) {
                HStack(spacing: 3) {
                    Sparkline(values: Array(m.cpuHistory.suffix(14)), slots: 14)
                        .frame(width: 22, height: 15)
                    TwoLine(label: "CPU", value: Fmt.pct(m.cpu.total))
                }
            }
            if Pref.on(Pref.barGPU) {
                HStack(spacing: 3) {
                    Sparkline(values: Array(m.gpuHistory.suffix(14)), slots: 14)
                        .frame(width: 22, height: 15)
                    TwoLine(label: "GPU", value: m.gpu.map(Fmt.pct) ?? "–")
                }
            }
            if Pref.on(Pref.barMem) {
                HStack(spacing: 3) {
                    VBar(value: m.memory.fraction).frame(width: 5, height: 15)
                    TwoLine(label: "MEM", value: Fmt.pct(m.memory.fraction))
                }
            }
            if Pref.on(Pref.barTemp) {
                TwoLine(label: "TEMP", value: m.thermals.cpu.map { "\(Int($0.rounded()))°" } ?? "–", width: 25)
            }
            if Pref.on(Pref.barFan) {
                TwoLine(label: "FAN", value: m.thermals.fans.map(\.rpm).max().map { "\(Int($0))" } ?? "–", width: 27)
            }
            if Pref.on(Pref.barDisk) {
                VStack(alignment: .trailing, spacing: -2) {
                    Text("R \(Fmt.rate(m.diskRead, compact: true))")
                    Text("W \(Fmt.rate(m.diskWrite, compact: true))")
                }
                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                .frame(width: 44, alignment: .trailing)
            }
            if Pref.on(Pref.barNet) {
                VStack(alignment: .trailing, spacing: -2) {
                    Text("\(Fmt.rate(m.up)) ↑")
                    Text("\(Fmt.rate(m.down)) ↓")
                }
                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                .frame(width: 62, alignment: .trailing)
            }
            if !Pref.on(Pref.barCPU) && !Pref.on(Pref.barGPU) && !Pref.on(Pref.barMem)
                && !Pref.on(Pref.barNet) && !Pref.on(Pref.barDisk)
                && !Pref.on(Pref.barTemp) && !Pref.on(Pref.barFan) {
                Image(systemName: "gauge.with.dots.needle.50percent").font(.system(size: 14))
            }
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 1)
        .frame(height: 22)
    }
}

struct TwoLine: View {
    let label: String
    let value: String
    var width: CGFloat = 27
    var body: some View {
        VStack(alignment: .leading, spacing: -2) {
            Text(label).font(.system(size: 7.5, weight: .bold))
            Text(value).font(.system(size: 10, weight: .semibold).monospacedDigit())
        }
        .frame(width: width, alignment: .leading)
    }
}

/// Barras de historial, con el fondo tenue (en la plantilla la opacidad se respeta).
struct Sparkline: View {
    let values: [Double]
    let slots: Int
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 2), with: .color(.black.opacity(0.18)))
            let w = size.width / CGFloat(slots)
            let offset = slots - values.count
            for (i, v) in values.enumerated() {
                let h = max(0.5, CGFloat(min(1, v)) * size.height)
                let rect = CGRect(x: CGFloat(i + offset) * w, y: size.height - h, width: max(1, w - 0.4), height: h)
                ctx.fill(Path(rect), with: .color(.black))
            }
        }
    }
}

struct VBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 1.5).fill(.black.opacity(0.18))
                RoundedRectangle(cornerRadius: 1.5).fill(.black)
                    .frame(height: g.size.height * CGFloat(min(1, max(0, value))))
            }
        }
    }
}
