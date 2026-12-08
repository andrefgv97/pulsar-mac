import SwiftUI

/// Números al azar repetibles: el mismo cielo cada vez que se abre la app.
struct Azar {
    private var estado: UInt64

    init(_ semilla: UInt64) {
        estado = semilla &* 0x9E3779B97F4A7C15 &+ 0x632BE59BD9B4E019
    }

    mutating func entero() -> UInt64 {
        estado &+= 0x9E3779B97F4A7C15
        var z = estado
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func real() -> Double {
        Double(entero() >> 11) * (1.0 / 9007199254740992.0)
    }

    mutating func real(_ desde: Double, _ hasta: Double) -> Double {
        desde + (hasta - desde) * real()
    }
}

private struct Estrella {
    let x: Double
    let y: Double
    let radio: Double
    let fase: Double
    let velocidad: Double
}

private let estrellas: [Estrella] = {
    var azar = Azar(23)
    return (0..<160).map { _ in
        Estrella(x: azar.real(), y: azar.real(), radio: azar.real(0.4, 1.5),
                 fase: azar.real(0, 6.28), velocidad: azar.real(0.4, 1.6))
    }
}()

/// El fondo: cielo con estrellas, una nebulosa tenue y un púlsar abajo a la derecha cuyos dos haces giran despacio.
/// Va detrás de todo; si el fondo animado está apagado, se queda quieto.
struct FondoAnimado: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        if ajustes.fondoAnimado && !ajustes.arranqueSeguro {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { contexto in
                lienzo(t: contexto.date.timeIntervalSinceReferenceDate)
            }
        } else {
            lienzo(t: 0)
        }
    }

    private func lienzo(t: Double) -> some View {
        let tema = ajustes.tema
        let paleta = tema.paleta
        return Canvas { ctx, tam in
            let w = tam.width
            let h = tam.height
            // Cielo con un poco de luz arriba.
            ctx.fill(Path(CGRect(origin: .zero, size: tam)), with: .linearGradient(
                Gradient(colors: [tema.fondo.opacity(0.96), tema.fondo]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            // Nebulosa.
            let nebulosa = CGRect(x: -w * 0.15, y: -h * 0.25, width: w * 0.8, height: h * 0.9)
            ctx.fill(Path(ellipseIn: nebulosa), with: .radialGradient(
                Gradient(colors: [paleta[1].opacity(tema.oscuro ? 0.14 : 0.10), .clear]),
                center: CGPoint(x: nebulosa.midX, y: nebulosa.midY), startRadius: 0, endRadius: nebulosa.width * 0.55))
            let nebulosa2 = CGRect(x: w * 0.45, y: h * 0.35, width: w * 0.7, height: h * 0.8)
            ctx.fill(Path(ellipseIn: nebulosa2), with: .radialGradient(
                Gradient(colors: [paleta[2].opacity(tema.oscuro ? 0.09 : 0.08), .clear]),
                center: CGPoint(x: nebulosa2.midX, y: nebulosa2.midY), startRadius: 0, endRadius: nebulosa2.width * 0.5))
            // Estrellas que titilan.
            let colorEstrella = tema.oscuro ? Color.white : tema.textoSuave
            for e in estrellas {
                let brillo = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * e.velocidad + e.fase))
                let r = e.radio
                ctx.fill(Path(ellipseIn: CGRect(x: e.x * w - r, y: e.y * h - r, width: r * 2, height: r * 2)),
                         with: .color(colorEstrella.opacity((tema.oscuro ? 0.75 : 0.35) * brillo)))
            }
            // El púlsar: dos haces opuestos que barren el cielo.
            let centro = CGPoint(x: w * 0.86, y: h * 0.84)
            let largo = max(w, h) * 0.9
            let angulo = t * 0.35
            for lado in [0.0, Double.pi] {
                let a = angulo + lado
                var haz = Path()
                haz.move(to: centro)
                haz.addLine(to: CGPoint(x: centro.x + cos(a - 0.05) * largo, y: centro.y + sin(a - 0.05) * largo))
                haz.addLine(to: CGPoint(x: centro.x + cos(a + 0.05) * largo, y: centro.y + sin(a + 0.05) * largo))
                haz.closeSubpath()
                ctx.fill(haz, with: .radialGradient(
                    Gradient(colors: [tema.acento.opacity(tema.oscuro ? 0.22 : 0.14), tema.acento.opacity(0)]),
                    center: centro, startRadius: 0, endRadius: largo))
            }
            let pulso = 0.85 + 0.15 * sin(t * 4)
            ctx.fill(Path(ellipseIn: CGRect(x: centro.x - 60, y: centro.y - 60, width: 120, height: 120)),
                     with: .radialGradient(Gradient(colors: [tema.acento.opacity(0.35 * pulso), .clear]),
                                           center: centro, startRadius: 0, endRadius: 60))
            ctx.fill(Path(ellipseIn: CGRect(x: centro.x - 5, y: centro.y - 5, width: 10, height: 10)),
                     with: .color(Color.white.opacity(tema.oscuro ? 0.95 : 0.8)))
        }
        .ignoresSafeArea()
        .overlay(TexturaGrano(opacidad: tema.oscuro ? 0.05 : 0.04).ignoresSafeArea())
        .allowsHitTesting(false)
    }
}

/// La marca de Púlsar: una estrella de neutrones con sus dos haces, dentro de un disco de cristal oscuro.
struct LogoPulsar: View {
    var body: some View {
        Canvas { ctx, tam in
            let s = min(tam.width, tam.height)
            let c = CGPoint(x: tam.width / 2, y: tam.height / 2)
            let disco = CGRect(x: c.x - s / 2, y: c.y - s / 2, width: s, height: s)
            ctx.fill(Path(ellipseIn: disco), with: .radialGradient(
                Gradient(colors: [Color(hex: 0x1B2B52), Color(hex: 0x070B18)]),
                center: CGPoint(x: c.x - s * 0.15, y: c.y - s * 0.2), startRadius: 0, endRadius: s * 0.7))
            for (a, color) in [(-0.62, Color(hex: 0x4FE3FF)), (Double.pi - 0.62, Color(hex: 0xFF6FD8))] {
                var haz = Path()
                haz.move(to: c)
                haz.addLine(to: CGPoint(x: c.x + cos(a - 0.22) * s * 0.5, y: c.y + sin(a - 0.22) * s * 0.5))
                haz.addLine(to: CGPoint(x: c.x + cos(a + 0.22) * s * 0.5, y: c.y + sin(a + 0.22) * s * 0.5))
                haz.closeSubpath()
                ctx.fill(haz, with: .radialGradient(Gradient(colors: [color.opacity(0.95), color.opacity(0.05)]),
                                                    center: c, startRadius: 0, endRadius: s * 0.5))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.16, y: c.y - s * 0.16, width: s * 0.32, height: s * 0.32)),
                     with: .radialGradient(Gradient(colors: [Color.white.opacity(0.9), Color(hex: 0x4FE3FF).opacity(0)]),
                                           center: c, startRadius: 0, endRadius: s * 0.16))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.06, y: c.y - s * 0.06, width: s * 0.12, height: s * 0.12)),
                     with: .color(.white))
            ctx.stroke(Path(ellipseIn: disco.insetBy(dx: 0.75, dy: 0.75)),
                       with: .linearGradient(Gradient(colors: [Color.white.opacity(0.5), Color.black.opacity(0.4)]),
                                             startPoint: CGPoint(x: disco.minX, y: disco.minY),
                                             endPoint: CGPoint(x: disco.maxX, y: disco.maxY)),
                       lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }
}
