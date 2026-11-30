// Dibuja el icono de Medidor (un velocímetro) con los colores de la marca y lo convierte a AppIcon.icns.
// Uso: swift tools/icono.swift   → Resources/AppIcon.icns (se regenera solo si cambias el dibujo)
import SwiftUI
import AppKit

let amarillo = Color(red: 0xF5 / 255, green: 0xC5 / 255, blue: 0x42 / 255)
let crema = Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xEA / 255)
let oscuro = Color(red: 0x2A / 255, green: 0x2A / 255, blue: 0x2A / 255)
let negro = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)

func punto(_ c: CGPoint, _ r: CGFloat, _ grados: Double) -> CGPoint {
    let a = grados * .pi / 180
    return CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
}

func arco(_ c: CGPoint, _ r: CGFloat, desde: Double, hasta: Double) -> Path {
    var p = Path()
    let pasos = 120
    for i in 0...pasos {
        let g = desde + (hasta - desde) * Double(i) / Double(pasos)
        i == 0 ? p.move(to: punto(c, r, g)) : p.addLine(to: punto(c, r, g))
    }
    return p
}

func linea(_ a: CGPoint, _ b: CGPoint) -> Path {
    var p = Path(); p.move(to: a); p.addLine(to: b); return p
}

/// Fondo con la forma de los iconos de macOS (824×824 dentro de 1024, esquinas continuas).
struct Fondo<Contenido: View>: View {
    let color: Color
    @ViewBuilder var contenido: Contenido
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(color)
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.25), radius: 14, y: 10)
            contenido.frame(width: 1024, height: 1024)
        }
        .frame(width: 1024, height: 1024)
    }
}

// A · Velocímetro
struct Velocimetro: View {
    var body: some View {
        Fondo(color: amarillo) {
            Canvas { ctx, _ in
                let c = CGPoint(x: 512, y: 560)
                ctx.stroke(arco(c, 250, desde: 135, hasta: 405), with: .color(oscuro),
                           style: StrokeStyle(lineWidth: 64, lineCap: .round))
                for i in 0...8 {
                    let g = 135 + Double(i) * 270 / 8
                    ctx.stroke(linea(punto(c, 160, g), punto(c, 195, g)), with: .color(oscuro),
                               style: StrokeStyle(lineWidth: 18, lineCap: .round))
                }
                ctx.stroke(linea(c, punto(c, 205, 320)), with: .color(negro),
                           style: StrokeStyle(lineWidth: 34, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 46, y: c.y - 46, width: 92, height: 92)), with: .color(negro))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30)), with: .color(crema))
            }
        }
    }
}

@MainActor func guardar<V: View>(_ v: V, _ ruta: String, escala: CGFloat = 1) {
    let r = ImageRenderer(content: v)
    r.scale = escala
    guard let cg = r.cgImage else { print("✘ no se pudo dibujar \(ruta)"); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ruta))
}

MainActor.assumeIsolated {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("medidor-icono.iconset")
    try? FileManager.default.removeItem(at: temp)
    try! FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    // Tamaños que pide macOS: 16, 32, 128, 256 y 512 puntos, cada uno a 1x y 2x.
    for puntos in [16, 32, 128, 256, 512] {
        for escala in [1, 2] {
            let px = CGFloat(puntos * escala)
            let nombre = escala == 1 ? "icon_\(puntos)x\(puntos).png" : "icon_\(puntos)x\(puntos)@2x.png"
            guardar(Velocimetro().scaleEffect(px / 1024).frame(width: px, height: px),
                    temp.appendingPathComponent(nombre).path)
        }
    }
    try! FileManager.default.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    p.arguments = ["-c", "icns", temp.path, "-o", "Resources/AppIcon.icns"]
    try! p.run(); p.waitUntilExit()
    print(p.terminationStatus == 0 ? "✔ Resources/AppIcon.icns" : "✘ iconutil falló")
}
