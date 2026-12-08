import SwiftUI
import AppKit

/// Grano fino para que ninguna superficie se vea plana.
enum Textura {
    static let grano: CGImage? = {
        let lado = 160
        var bytes = [UInt8](repeating: 0, count: lado * lado * 4)
        var azar = Azar(97)
        for i in 0..<(lado * lado) {
            let valor = UInt8(truncatingIfNeeded: azar.entero() % 256)
            bytes[i * 4] = valor
            bytes[i * 4 + 1] = valor
            bytes[i * 4 + 2] = valor
            bytes[i * 4 + 3] = 255
        }
        guard let proveedor = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: lado, height: lado, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: lado * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: proveedor, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()
}

struct TexturaGrano: View {
    var opacidad: Double

    var body: some View {
        if let imagen = Textura.grano {
            Image(decorative: imagen, scale: 1)
                .resizable(resizingMode: .tile)
                .opacity(opacidad)
                .blendMode(.overlay)
                .allowsHitTesting(false)
        }
    }
}

/// Panel de consola: lámina pintada con grano, bisel y tornillos en los temas de metal.
struct PanelConsola: ViewModifier {
    @EnvironmentObject var ajustes: Ajustes
    var radio: CGFloat = 14
    var relleno: CGFloat = 16

    func body(content: Content) -> some View {
        let tema = ajustes.tema
        let forma = RoundedRectangle(cornerRadius: radio, style: .continuous)
        let opacidad = ajustes.opacidadPaneles
        return content
            .padding(relleno)
            .background {
                ZStack {
                    if opacidad < 0.98 {
                        forma.fill(.ultraThinMaterial)
                    }
                    forma.fill(tema.panel.opacity(opacidad))
                    forma.fill(LinearGradient(
                        colors: [Color.white.opacity(tema.oscuro ? 0.07 : 0.35), Color.black.opacity(tema.oscuro ? 0.18 : 0.04)],
                        startPoint: .top, endPoint: .bottom))
                    TexturaGrano(opacidad: tema.oscuro ? 0.10 : 0.06)
                        .clipShape(forma)
                    forma.strokeBorder(LinearGradient(
                        colors: [Color.white.opacity(tema.oscuro ? 0.28 : 0.9), Color.black.opacity(tema.oscuro ? 0.45 : 0.12)],
                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                    if tema.metal {
                        Tornillos(radio: radio)
                    }
                }
            }
            .shadow(color: Color.black.opacity(tema.oscuro ? 0.45 : 0.12), radius: 10, x: 0, y: 6)
    }
}

extension View {
    func panelConsola(radio: CGFloat = 14, relleno: CGFloat = 16) -> some View {
        modifier(PanelConsola(radio: radio, relleno: relleno))
    }

    /// Un recuadro hundido para notas dentro de un panel (ver NotaConsola).
    func notaConsola() -> some View {
        modifier(NotaConsola())
    }
}

/// Recuadro hundido para notas dentro de un panel: oscuro en los temas oscuros y claro en los claros, para que el
/// texto se lea en los dos, con grano y un filo grabado (sombra arriba, luz abajo) para que no se vea plano.
struct NotaConsola: ViewModifier {
    @EnvironmentObject var ajustes: Ajustes

    func body(content: Content) -> some View {
        let tema = ajustes.tema
        let forma = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return content
            .padding(12)
            .background(
                ZStack {
                    forma.fill(tema.oscuro ? Color.black.opacity(0.24) : Color.white.opacity(0.55))
                    TexturaGrano(opacidad: tema.oscuro ? 0.08 : 0.05)
                        .clipShape(forma)
                    forma.strokeBorder(LinearGradient(
                        colors: [Color.black.opacity(tema.oscuro ? 0.40 : 0.12), Color.white.opacity(tema.oscuro ? 0.08 : 0.75)],
                        startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            )
    }
}

struct Tornillos: View {
    var radio: CGFloat

    var body: some View {
        GeometryReader { geo in
            let margen = max(9, radio * 0.6)
            let puntos = [
                CGPoint(x: margen, y: margen),
                CGPoint(x: geo.size.width - margen, y: margen),
                CGPoint(x: margen, y: geo.size.height - margen),
                CGPoint(x: geo.size.width - margen, y: geo.size.height - margen)
            ]
            ForEach(0..<4, id: \.self) { i in
                Tornillo(angulo: Double(i) * 47 + 12)
                    .frame(width: 9, height: 9)
                    .position(puntos[i])
            }
        }
        .allowsHitTesting(false)
    }
}

struct Tornillo: View {
    var angulo: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xE6E9EB), Color(hex: 0x868D91), Color(hex: 0x4F565A)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 6))
            Circle()
                .strokeBorder(Color.black.opacity(0.5), lineWidth: 0.8)
            Capsule()
                .fill(Color.black.opacity(0.6))
                .frame(width: 6.5, height: 1.4)
                .rotationEffect(.degrees(angulo))
        }
        .shadow(color: Color.black.opacity(0.5), radius: 0.8, x: 0, y: 0.6)
    }
}

/// Rótulo grabado, como las etiquetas de una consola.
struct Rotulo: View {
    @EnvironmentObject var ajustes: Ajustes
    let texto: String
    var tamano: CGFloat = 11

    var body: some View {
        let tema = ajustes.tema
        Text(texto)
            .textCase(.uppercase)
            .font(tema.rotulo(tamano))
            .tracking(1.6)
            .foregroundStyle(tema.grabado.opacity(0.9))
            .shadow(color: Color.black.opacity(tema.oscuro ? 0.55 : 0.12), radius: 0, x: 0, y: 1)
    }
}

/// Lectura de telemetría: número de fósforo sobre vidrio oscuro.
struct Lectura: View {
    @EnvironmentObject var ajustes: Ajustes
    let etiqueta: String
    let valor: String

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 4) {
            Rotulo(texto: etiqueta)
            Text(valor)
                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                .foregroundStyle(tema.lectura)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .shadow(color: tema.lectura.opacity(0.45), radius: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}

// MARK: - Piezas de Púlsar

/// Botón con relieve: placa con grano, brillo arriba y sombra. `peligro` para lo que manda cosas a la Papelera.
struct BotonPulsar: ButtonStyle {
    enum Tipo { case principal, peligro, normal }
    var tipo: Tipo = .normal
    var compacto = false

    func makeBody(configuration: Configuration) -> some View {
        BotonPulsarCuerpo(configuration: configuration, tipo: tipo, compacto: compacto)
    }
}

private struct BotonPulsarCuerpo: View {
    @EnvironmentObject var ajustes: Ajustes
    @Environment(\.isEnabled) private var activo
    let configuration: ButtonStyleConfiguration
    let tipo: BotonPulsar.Tipo
    let compacto: Bool

    var body: some View {
        let tema = ajustes.tema
        let base: Color = {
            switch tipo {
            case .principal: return tema.acento
            case .peligro: return tema.peligro
            case .normal: return tema.oscuro ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
            }
        }()
        let textoColor: Color = tipo == .normal ? tema.texto : (tipo == .principal ? tema.textoSobreAcento : .white)
        let forma = RoundedRectangle(cornerRadius: compacto ? 8 : 11, style: .continuous)
        configuration.label
            .font(.system(size: compacto ? 12 : 13.5, weight: .semibold))
            .foregroundStyle(textoColor)
            .padding(.horizontal, compacto ? 10 : 16)
            .padding(.vertical, compacto ? 5 : 9)
            .background {
                ZStack {
                    forma.fill(base)
                    forma.fill(LinearGradient(colors: [Color.white.opacity(0.28), Color.black.opacity(0.18)],
                                              startPoint: .top, endPoint: .bottom))
                    TexturaGrano(opacidad: 0.10).clipShape(forma)
                    forma.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.45), Color.black.opacity(0.35)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .shadow(color: (tipo == .normal ? Color.black : base).opacity(configuration.isPressed ? 0.15 : 0.35),
                    radius: configuration.isPressed ? 2 : 6, x: 0, y: configuration.isPressed ? 1 : 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(activo ? 1 : 0.45)
            .contentShape(forma)
    }
}

/// Casilla de marcar, con tres estados (vacía, a medias y llena).
struct Casilla: View {
    @EnvironmentObject var ajustes: Ajustes
    enum Estado { case vacia, media, llena }
    let estado: Estado
    let accion: () -> Void

    var body: some View {
        let tema = ajustes.tema
        Button(action: accion) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(estado == .vacia ? (tema.oscuro ? Color.black.opacity(0.35) : Color.white.opacity(0.8)) : tema.acento)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(estado == .vacia ? tema.textoSuave.opacity(0.6) : Color.white.opacity(0.35), lineWidth: 1)
                if estado == .llena {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(tema.textoSobreAcento)
                } else if estado == .media {
                    Image(systemName: "minus").font(.system(size: 10, weight: .heavy)).foregroundStyle(tema.textoSobreAcento)
                }
            }
            .frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
    }
}

/// Etiqueta corta junto a un elemento (en uso, clon, necesita contraseña…).
struct Insignia: View {
    @EnvironmentObject var ajustes: Ajustes
    let nota: Nota

    var body: some View {
        let d = datos(ajustes.tema)
        Text(d.texto)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(d.color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(d.color.opacity(0.14)))
            .overlay(Capsule().strokeBorder(d.color.opacity(0.35), lineWidth: 0.8))
            .help(d.ayuda)
    }

    private func datos(_ tema: Tema) -> (texto: String, color: Color, ayuda: String) {
        let a = ajustes
        switch nota {
        case .enUso:
            return (a.t("abierta", "open"), tema.peligro,
                    a.t("La app está abierta: ciérrala antes de limpiar su caché.", "The app is open: quit it before cleaning its cache."))
        case .mismoFabricante:
            return (a.t("revisar", "check"), Color.orange,
                    a.t("Otra app instalada es del mismo fabricante y podría usarlo.", "Another installed app from the same maker might use it."))
        case .necesitaAdmin:
            return (a.t("contraseña", "password"), tema.textoSuave,
                    a.t("Está en la carpeta del sistema: macOS te pedirá tu contraseña.", "It's in the system folder: macOS will ask for your password."))
        case .clon:
            return (a.t("clon", "clone"), tema.textoSuave,
                    a.t("Es un clon APFS del original: comparten el espacio, así que borrarlo no libera nada.",
                        "It's an APFS clone of the original: they share space, so deleting it frees nothing."))
        case .original:
            return (a.t("original", "original"), tema.exito,
                    a.t("La copia más antigua: se conserva.", "The oldest copy: it's kept."))
        case .seVuelveADescargar:
            return (a.t("se vuelve a bajar", "re-downloads"), tema.textoSuave,
                    a.t("Si lo borras, se vuelve a descargar cuando haga falta.", "If you delete it, it downloads again when needed."))
        case .guardar:
            return (a.t("revísalo", "review"), Color.orange,
                    a.t("Puede ser valioso: revísalo antes de borrarlo.", "It may be valuable: check it before deleting."))
        case .agenteSinPrograma:
            return (a.t("sin programa", "no program"), tema.exito,
                    a.t("Agente de inicio cuyo programa ya no existe.", "Login agent whose program no longer exists."))
        case .grande:
            return (a.t("grande", "large"), tema.acento, a.t("Pesa más que tu límite de archivos grandes.", "Bigger than your large-file limit."))
        case .viejo:
            return (a.t("viejo", "old"), tema.textoSuave, a.t("No lo abres desde hace mucho.", "You haven't opened it in a long time."))
        }
    }
}

/// Barra horizontal hundida con la parte que ocupa algo.
struct BarraProporcion: View {
    @EnvironmentObject var ajustes: Ajustes
    let fraccion: Double
    var color: Color?
    var alto: CGFloat = 6

    var body: some View {
        let tema = ajustes.tema
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(tema.oscuro ? Color.black.opacity(0.4) : Color.black.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [(color ?? tema.acento).opacity(0.75), color ?? tema.acento],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(alto, geo.size.width * min(1, max(0, fraccion))))
                    .shadow(color: (color ?? tema.acento).opacity(0.5), radius: 3)
            }
        }
        .frame(height: alto)
    }
}

/// El ícono de un archivo o app, como lo muestra el Finder.
struct IconoArchivo: View {
    let url: URL
    var lado: CGFloat = 20

    var body: some View {
        Image(nsImage: Plataforma.icono(url))
            .resizable()
            .interpolation(.high)
            .frame(width: lado, height: lado)
    }
}

/// Encabezado de cada sección: título, explicación, botón de escanear y el avance.
struct CabeceraSeccion<Extra: View>: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let seccion: Seccion
    let descripcion: String
    let extra: Extra

    init(seccion: Seccion, descripcion: String, @ViewBuilder extra: () -> Extra) {
        self.seccion = seccion
        self.descripcion = descripcion
        self.extra = extra()
    }

    var body: some View {
        let tema = ajustes.tema
        let estado = centro.estado(seccion)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: seccion.simbolo)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(tema.acento)
                    .shadow(color: tema.acento.opacity(0.5), radius: 6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(seccion.titulo(ajustes.es))
                        .font(tema.titulo(24))
                        .foregroundStyle(tema.texto)
                    Text(descripcion)
                        .font(.system(size: 12.5))
                        .foregroundStyle(tema.textoSuave)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                extra
                if estado == .escaneando {
                    Button(ajustes.t("Detener", "Stop")) { centro.cancelar(seccion) }
                        .buttonStyle(BotonPulsar())
                } else {
                    Button {
                        centro.escanear(seccion)
                    } label: {
                        Label(estado.yaCorrio ? ajustes.t("Volver a escanear", "Scan again") : ajustes.t("Escanear", "Scan"),
                              systemImage: "dot.radiowaves.left.and.right")
                    }
                    .buttonStyle(BotonPulsar(tipo: .principal))
                }
            }
            if estado == .escaneando {
                LineaAvance(seccion: seccion)
            }
        }
        .panelConsola()
    }
}

/// «12 345 elementos revisados · ~/Library/Caches/…» mientras se escanea.
struct LineaAvance: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let seccion: Seccion

    var body: some View {
        let tema = ajustes.tema
        let avance = centro.avances[seccion] ?? Avance()
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(ajustes.t("\(Formato.numero(avance.contados)) elementos revisados", "\(Formato.numero(avance.contados)) items checked"))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(tema.lectura)
            Text(avance.ruta.replacingOccurrences(of: Rutas.inicio.path, with: "~"))
                .font(.system(size: 11.5))
                .foregroundStyle(tema.textoSuave)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .notaConsola()
    }
}

/// Lo que se ve antes del primer escaneo o cuando no hay nada.
struct EstadoVacio: View {
    @EnvironmentObject var ajustes: Ajustes
    let simbolo: String
    let titulo: String
    let texto: String

    var body: some View {
        let tema = ajustes.tema
        VStack(spacing: 12) {
            Image(systemName: simbolo)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(tema.acento.opacity(0.85))
                .shadow(color: tema.acento.opacity(0.45), radius: 10)
            Text(titulo)
                .font(tema.titulo(19))
                .foregroundStyle(tema.texto)
            Text(texto)
                .font(.system(size: 13))
                .foregroundStyle(tema.textoSuave)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Aviso abajo de la ventana después de limpiar.
struct BannerAviso: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let aviso: Aviso

    var body: some View {
        let tema = ajustes.tema
        HStack(spacing: 12) {
            Image(systemName: aviso.error ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                .font(.system(size: 20))
                .foregroundStyle(aviso.error ? tema.peligro : tema.exito)
            Text(aviso.texto)
                .font(.system(size: 13))
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            if aviso.ofrecerVaciar {
                Button(ajustes.t("Vaciar la Papelera", "Empty Trash")) { centro.vaciarPapelera() }
                    .buttonStyle(BotonPulsar(tipo: .principal, compacto: true))
            }
            Button {
                centro.aviso = nil
            } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            }
            .buttonStyle(BotonPulsar(compacto: true))
        }
        .panelConsola(relleno: 14)
        .frame(maxWidth: 720)
    }
}

struct AvisoTrabajando: View {
    @EnvironmentObject var ajustes: Ajustes
    let mensaje: String

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)
            Text(mensaje)
                .font(.system(size: 14))
                .foregroundStyle(ajustes.tema.texto)
        }
        .panelConsola(relleno: 14)
    }
}
