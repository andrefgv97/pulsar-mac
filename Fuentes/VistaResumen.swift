import SwiftUI

struct VistaResumen: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    private let columnas = [GridItem(.adaptive(minimum: 250, maximum: 400), spacing: 14)]

    var body: some View {
        let tema = ajustes.tema
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !ajustes.guiaVista {
                    Guia()
                }
                HStack(alignment: .center, spacing: 26) {
                    AnilloDisco(disco: centro.disco)
                        .frame(width: 190, height: 190)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(ajustes.t("Tu disco", "Your disk"))
                            .font(tema.titulo(30))
                            .foregroundStyle(tema.texto)
                        Text(ajustes.t("Libres: \(Formato.bytes(centro.disco.disponible)) de \(Formato.bytes(centro.disco.total))",
                                       "Free: \(Formato.bytes(centro.disco.disponible)) of \(Formato.bytes(centro.disco.total))"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(tema.texto)
                        if centro.disco.purgable > 512 * 1_048_576 {
                            Text(ajustes.t("Incluye \(Formato.bytes(centro.disco.purgable)) que macOS puede liberar solo cuando haga falta.",
                                           "Includes \(Formato.bytes(centro.disco.purgable)) that macOS can free by itself when needed."))
                                .font(.system(size: 12))
                                .foregroundStyle(tema.textoSuave)
                        }
                        Text(ajustes.t("Púlsar nunca borra nada sin preguntarte: todo va primero a la Papelera.",
                                       "Pulsar never deletes anything without asking: everything goes to the Trash first."))
                            .font(.system(size: 12))
                            .foregroundStyle(tema.textoSuave)
                        HStack(spacing: 10) {
                            if centro.escaneandoAlgo {
                                Button(ajustes.t("Detener", "Stop")) { centro.cancelar(.resumen) }
                                    .buttonStyle(BotonPulsar())
                                ProgressView().controlSize(.small)
                            } else {
                                Button {
                                    centro.escanearTodo()
                                } label: {
                                    Label(ajustes.t("Escanear todo", "Scan everything"), systemImage: "dot.radiowaves.left.and.right")
                                }
                                .buttonStyle(BotonPulsar(tipo: .principal))
                            }
                        }
                        .padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                }
                .panelConsola(relleno: 22)

                if centro.accesoTotal == false {
                    HStack(spacing: 12) {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.orange)
                        Text(ajustes.t("Sin «Acceso total al disco», Púlsar no ve algunas carpetas (Safari, Mail, respaldos de iPhone). Es opcional.",
                                       "Without “Full Disk Access”, Pulsar can't see some folders (Safari, Mail, iPhone backups). It's optional."))
                            .font(.system(size: 12.5))
                            .foregroundStyle(tema.texto)
                        Spacer()
                        Button(ajustes.t("Abrir Ajustes del Sistema", "Open System Settings")) { Plataforma.abrirAccesoTotal() }
                            .buttonStyle(BotonPulsar(compacto: true))
                    }
                    .panelConsola(relleno: 14)
                }

                LazyVGrid(columns: columnas, spacing: 14) {
                    ForEach(Seccion.allCases.filter { $0 != .resumen }) { s in
                        TarjetaSeccion(seccion: s)
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .scrollIndicators(.never)
    }
}

/// El anillo del disco: lo usado brilla como el haz del púlsar; en medio, lo libre.
struct AnilloDisco: View {
    @EnvironmentObject var ajustes: Ajustes
    let disco: InfoDisco

    var body: some View {
        let tema = ajustes.tema
        let usado = disco.fraccionUsada
        let color = usado > 0.9 ? tema.peligro : tema.acento
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [tema.panel.opacity(0.9), Color.black.opacity(tema.oscuro ? 0.6 : 0.15)],
                                     center: .center, startRadius: 0, endRadius: 100))
                .overlay(TexturaGrano(opacidad: 0.1).clipShape(Circle()))
            Circle()
                .stroke(tema.oscuro ? Color.black.opacity(0.45) : Color.black.opacity(0.08), lineWidth: 18)
                .padding(14)
            Circle()
                .trim(from: 0, to: usado)
                .stroke(AngularGradient(colors: [color.opacity(0.55), color], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * max(usado, 0.01))),
                        style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(14)
                .shadow(color: color.opacity(0.6), radius: 8)
            VStack(spacing: 2) {
                Text(Formato.bytes(disco.disponible))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(tema.texto)
                    .minimumScaleFactor(0.6)
                Rotulo(texto: ajustes.t("libres", "free"), tamano: 10)
            }
            .padding(30)
            Circle()
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.black.opacity(0.3)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
        }
    }
}

private struct TarjetaSeccion: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @EnvironmentObject var antivirus: Antivirus
    @EnvironmentObject var actividad: Actividad
    let seccion: Seccion

    var body: some View {
        let tema = ajustes.tema
        let estado = centro.estado(seccion)
        Button {
            centro.seccion = seccion
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: seccion.simbolo)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tema.acento)
                    Text(seccion.titulo(ajustes.es))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(tema.texto)
                    Spacer()
                    if estado == .escaneando {
                        ProgressView().controlSize(.small)
                    }
                }
                Text(resultado)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(colorResultado)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(explicacion)
                    .font(.system(size: 12))
                    .foregroundStyle(tema.textoSuave)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelConsola()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var colorResultado: Color {
        let tema = ajustes.tema
        if seccion == .antivirus {
            let r = antivirus.resumen(ajustes.es)
            return !antivirus.amenazas.isEmpty ? tema.peligro : (r.alerta ? Color.orange : tema.exito)
        }
        if seccion == .actividad { return tema.lectura }
        return centro.estado(seccion).yaCorrio ? tema.lectura : tema.textoSuave
    }

    private var resultado: String {
        if seccion == .antivirus {
            if let tipo = antivirus.analizando, tipo != .archivos { return ajustes.t("Analizando…", "Scanning…") }
            return antivirus.resumen(ajustes.es).texto
        }
        if seccion == .actividad {
            guard !actividad.procesos.isEmpty else { return ajustes.t("En vivo", "Live") }
            let s = actividad.sistema
            return String(format: "CPU %.0f%% · ", s.cpuTotal) + Formato.bytes(Int64(s.memoriaUsada))
        }
        let estado = centro.estado(seccion)
        if estado == .escaneando { return ajustes.t("Escaneando…", "Scanning…") }
        guard estado.yaCorrio else { return ajustes.t("Sin escanear", "Not scanned") }
        let bytes = centro.encontrado(seccion) ?? 0
        switch seccion {
        case .desinstalar:
            return ajustes.t("\(centro.apps.count) apps · \(Formato.bytes(bytes))", "\(centro.apps.count) apps · \(Formato.bytes(bytes))")
        case .dormidas:
            return ajustes.t("\(centro.appsDormidas.count) apps · \(Formato.bytes(bytes))", "\(centro.appsDormidas.count) apps · \(Formato.bytes(bytes))")
        case .mapa:
            return Formato.bytes(bytes)
        default:
            return bytes > 0 ? Formato.bytes(bytes) : ajustes.t("Todo limpio", "All clean")
        }
    }

    private var explicacion: String {
        switch seccion {
        case .mapa: return ajustes.t("Qué carpetas y archivos ocupan más.", "Which folders and files take the most space.")
        case .basura: return ajustes.t("Cachés, registros, Xcode, Homebrew, npm y navegadores.", "Caches, logs, Xcode, Homebrew, npm and browsers.")
        case .desinstalar: return ajustes.t("Borra una app junto con lo que dejó escondido.", "Remove an app along with what it left hidden.")
        case .restos: return ajustes.t("Lo que dejaron apps que ya borraste.", "What apps you already deleted left behind.")
        case .grandes: return ajustes.t("Archivos pesados o que no abres hace mucho.", "Heavy files or ones you haven't opened in ages.")
        case .duplicados: return ajustes.t("Copias exactas del mismo archivo.", "Exact copies of the same file.")
        case .dormidas: return ajustes.t("Apps que no abres hace más de \(ajustes.diasDormida) días.", "Apps you haven't opened in over \(ajustes.diasDormida) days.")
        case .antivirus: return ajustes.t("Firmas de Apple y Elastic, sin enviar nada a nadie.", "Apple and Elastic signatures, sending nothing to anyone.")
        case .actividad: return ajustes.t("Procesos, rendimiento, red y lo que arranca solo.", "Processes, performance, network and startup items.")
        case .resumen: return ""
        }
    }
}

/// Bienvenida en tres pasos; se cierra para siempre.
private struct Guia: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ajustes.t("Cómo funciona", "How it works"))
                    .font(tema.titulo(18))
                    .foregroundStyle(tema.texto)
                Spacer()
                Button(ajustes.t("Entendido", "Got it")) { ajustes.guiaVista = true }
                    .buttonStyle(BotonPulsar(compacto: true))
            }
            HStack(alignment: .top, spacing: 14) {
                paso(1, "dot.radiowaves.left.and.right",
                     ajustes.t("Escanea", "Scan"),
                     ajustes.t("«Escanear todo» revisa basura, apps, restos, archivos grandes, duplicados y virus. Solo mira; no borra nada.",
                               "“Scan everything” checks junk, apps, leftovers, large files, duplicates and malware. It only looks; it deletes nothing."))
                paso(2, "checkmark.square",
                     ajustes.t("Revisa", "Review"),
                     ajustes.t("Cada sección te enseña lo que encontró. Lo seguro ya viene marcado; lo tuyo (archivos grandes) no.",
                               "Each section shows what it found. Safe things come checked; your own files (large ones) don't."))
                paso(3, "trash",
                     ajustes.t("Limpia", "Clean"),
                     ajustes.t("Lo marcado va a la Papelera. Cuando estés seguro, vacíala para recuperar el espacio.",
                               "What's checked goes to the Trash. When you're sure, empty it to get the space back."))
            }
        }
        .panelConsola()
    }

    private func paso(_ n: Int, _ simbolo: String, _ titulo: String, _ texto: String) -> some View {
        let tema = ajustes.tema
        return HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle().fill(tema.acento)
                Text("\(n)").font(.system(size: 13, weight: .heavy)).foregroundStyle(tema.textoSobreAcento)
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 4) {
                Label(titulo, systemImage: simbolo)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(tema.texto)
                Text(texto)
                    .font(.system(size: 12))
                    .foregroundStyle(tema.textoSuave)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .notaConsola()
    }
}
