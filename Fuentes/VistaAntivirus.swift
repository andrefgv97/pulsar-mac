import SwiftUI
import AppKit

struct VistaAntivirus: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus

    var body: some View {
        VStack(spacing: 12) {
            EstadoAntivirus()
            ScrollView {
                VStack(spacing: 12) {
                    if !antivirus.amenazas.isEmpty {
                        PanelAmenazas()
                    }
                    if !antivirus.sospechas.isEmpty {
                        PanelSospechas()
                    }
                    if antivirus.amenazas.isEmpty && antivirus.sospechas.isEmpty && antivirus.analizando == nil {
                        if antivirus.ultimoAnalisis != nil {
                            EstadoVacio(simbolo: "checkmark.shield",
                                        titulo: ajustes.t("Sin amenazas", "No threats"),
                                        texto: ajustes.t("El último análisis no encontró nada conocido ni sospechoso.",
                                                         "The last scan found nothing known or suspicious."))
                                .frame(height: 220)
                                .panelConsola()
                        } else {
                            EstadoVacio(simbolo: "shield.lefthalf.filled",
                                        titulo: ajustes.t("Aún no analizas tu Mac", "You haven't scanned your Mac yet"),
                                        texto: ajustes.t("El análisis rápido revisa Descargas, Escritorio, lo que arranca solo, tus apps y lo que está corriendo. Tarda pocos minutos.",
                                                         "The quick scan checks Downloads, Desktop, startup items, your apps and what's running. It takes a few minutes."))
                                .frame(height: 220)
                                .panelConsola()
                        }
                    }
                    if !antivirus.cuarentena.isEmpty {
                        PanelCuarentena()
                    }
                    PanelFirmasAntivirus()
                }
                .padding(.bottom, 8)
            }
        }
    }
}

/// Escudo grande con el estado, botones de análisis y la vigilancia.
private struct EstadoAntivirus: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus

    var body: some View {
        let tema = ajustes.tema
        let resumen = antivirus.resumen(ajustes.es)
        let color = !antivirus.amenazas.isEmpty ? tema.peligro : (resumen.alerta ? Color.orange : tema.exito)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 18) {
                Escudo(color: color, simbolo: !antivirus.amenazas.isEmpty ? "exclamationmark.shield.fill"
                       : (resumen.alerta ? "shield.lefthalf.filled" : "checkmark.shield.fill"),
                       latiendo: antivirus.analizando != nil)
                    .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 5) {
                    Text(ajustes.t("Antivirus", "Antivirus"))
                        .font(tema.titulo(24))
                        .foregroundStyle(tema.texto)
                    Text(resumen.texto)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(color)
                    Text(lineaDetalle)
                        .font(.system(size: 12))
                        .foregroundStyle(tema.textoSuave)
                    Toggle(isOn: $antivirus.vigilancia) {
                        Text(ajustes.t("Vigilancia en tiempo real (Descargas, Escritorio y lo que arranca solo)",
                                       "Real-time protection (Downloads, Desktop and startup items)"))
                            .font(.system(size: 12))
                            .foregroundStyle(tema.texto)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(!antivirus.listo)
                }
                Spacer(minLength: 10)
                VStack(alignment: .trailing, spacing: 8) {
                    if let tipo = antivirus.analizando, tipo != .archivos {
                        Button(ajustes.t("Detener", "Stop")) { antivirus.cancelar() }
                            .buttonStyle(BotonPulsar())
                    } else {
                        Button {
                            antivirus.analizar(.rapido)
                        } label: {
                            Label(ajustes.t("Análisis rápido", "Quick scan"), systemImage: "bolt.shield")
                        }
                        .buttonStyle(BotonPulsar(tipo: .principal))
                        .disabled(!antivirus.listo)
                        HStack(spacing: 8) {
                            Button(ajustes.t("Completo", "Full")) { antivirus.analizar(.completo) }
                                .buttonStyle(BotonPulsar(compacto: true))
                            Button(ajustes.t("Carpeta…", "Folder…")) { antivirus.elegirCarpeta() }
                                .buttonStyle(BotonPulsar(compacto: true))
                        }
                        .disabled(!antivirus.listo)
                    }
                }
            }
            if let tipo = antivirus.analizando, tipo != .archivos {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(tipo.titulo(ajustes.es) + " · " + ajustes.t("\(Formato.numero(antivirus.avance.contados)) archivos revisados",
                                                                    "\(Formato.numero(antivirus.avance.contados)) files checked"))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(tema.lectura)
                    Text(antivirus.avance.ruta.replacingOccurrences(of: Rutas.inicio.path, with: "~"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(tema.textoSuave)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .notaConsola()
            }
            if antivirus.errorReglas == "sin-motor" {
                Text(ajustes.t("Esta copia de Púlsar no trae el motor YARA. Compílala con ./construir.sh o descarga la versión de Releases.",
                               "This copy of Pulsar doesn't include the YARA engine. Build it with ./construir.sh or download it from Releases."))
                    .font(.system(size: 12))
                    .foregroundStyle(tema.peligro)
            }
        }
        .panelConsola()
    }

    private var lineaDetalle: String {
        var partes: [String] = []
        if antivirus.reglasCargadas > 0 {
            partes.append(ajustes.t("\(Formato.numero(antivirus.reglasCargadas)) firmas", "\(Formato.numero(antivirus.reglasCargadas)) signatures"))
        }
        if let fecha = antivirus.ultimoAnalisis {
            partes.append(ajustes.t("último análisis ", "last scan ") + Formato.hace(fecha, es: ajustes.es))
        }
        if antivirus.revisados > 0 {
            partes.append(ajustes.t("\(Formato.numero(antivirus.revisados)) archivos", "\(Formato.numero(antivirus.revisados)) files"))
        }
        return partes.joined(separator: " · ")
    }
}

/// Escudo con relieve, brillo y grano; late mientras analiza.
struct Escudo: View {
    @EnvironmentObject var ajustes: Ajustes
    let color: Color
    let simbolo: String
    var latiendo = false
    @State private var pulso = false

    var body: some View {
        let tema = ajustes.tema
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.35), tema.panel.opacity(0.9), Color.black.opacity(tema.oscuro ? 0.5 : 0.1)],
                                     center: .center, startRadius: 0, endRadius: 55))
                .overlay(TexturaGrano(opacidad: 0.12).clipShape(Circle()))
            Circle()
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.45), Color.black.opacity(0.35)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            if latiendo {
                Circle()
                    .stroke(color.opacity(pulso ? 0 : 0.6), lineWidth: 3)
                    .scaleEffect(pulso ? 1.3 : 0.9)
                    .animation(.easeOut(duration: 1.4).repeatForever(autoreverses: false), value: pulso)
                    .onAppear { pulso = true }
                    .onDisappear { pulso = false }
            }
            Image(systemName: simbolo)
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                .shadow(color: color.opacity(0.6), radius: 10)
        }
    }
}

private struct PanelAmenazas: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(tema.peligro)
                Text(ajustes.t("Amenazas conocidas", "Known threats"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tema.texto)
                Spacer()
                if antivirus.amenazas.count > 1 {
                    Button(ajustes.t("Aislar todas", "Quarantine all")) {
                        for a in antivirus.amenazas { antivirus.aislar(a, preguntar: false) }
                    }
                    .buttonStyle(BotonPulsar(tipo: .peligro, compacto: true))
                }
            }
            Text(ajustes.t("Coinciden con firmas de malware. Aislarlas las saca de su lugar y les quita el permiso de ejecutarse.",
                           "They match malware signatures. Quarantining moves them away and removes their permission to run."))
                .font(.system(size: 12))
                .foregroundStyle(tema.textoSuave)
            VStack(spacing: 0) {
                ForEach(antivirus.amenazas) { a in
                    FilaAmenaza(amenaza: a)
                    if a.id != antivirus.amenazas.last?.id { Divider().opacity(0.35).padding(.leading, 44) }
                }
            }
            .notaConsola()
        }
        .panelConsola()
    }
}

private struct FilaAmenaza: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus
    let amenaza: Amenaza

    var body: some View {
        let tema = ajustes.tema
        HStack(spacing: 10) {
            IconoArchivo(url: amenaza.unidad, lado: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(amenaza.familia)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(amenaza.esPrueba ? tema.texto : tema.peligro)
                    EtiquetaFuente(fuente: amenaza.fuente)
                    if amenaza.esPrueba {
                        Text(ajustes.t("prueba inofensiva", "harmless test"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(tema.textoSuave)
                    }
                }
                Text(amenaza.url.path.replacingOccurrences(of: Rutas.inicio.path, with: "~"))
                    .font(.system(size: 11))
                    .foregroundStyle(tema.textoSuave)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(amenaza.url.path)
            }
            Spacer(minLength: 8)
            Text(Formato.bytes(amenaza.tamano))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(tema.textoSuave)
            Button(ajustes.t("Aislar", "Quarantine")) { antivirus.aislar(amenaza) }
                .buttonStyle(BotonPulsar(tipo: .peligro, compacto: true))
            Menu {
                Button(ajustes.t("Mandar a la Papelera", "Move to Trash")) { antivirus.papelera(amenaza) }
                Button(ajustes.t("Mostrar en el Finder", "Show in Finder")) { Plataforma.mostrarEnFinder([amenaza.url]) }
                Divider()
                Button(ajustes.t("Es un falso positivo: ignorar", "It's a false positive: ignore")) { antivirus.ignorar(amenaza) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
    }
}

/// «Apple», «Elastic» o «Púlsar»: de dónde viene la firma.
struct EtiquetaFuente: View {
    @EnvironmentObject var ajustes: Ajustes
    let fuente: String

    var body: some View {
        let tema = ajustes.tema
        let texto: String = {
            switch fuente {
            case "xprotect": return "Apple XProtect"
            case "elastic": return "Elastic"
            case "pulsar": return "Púlsar"
            default: return fuente
            }
        }()
        Text(texto)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tema.acento)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(tema.acento.opacity(0.14)))
    }
}

private struct PanelSospechas: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "eye.trianglebadge.exclamationmark").foregroundStyle(Color.orange)
                Text(ajustes.t("Para revisar", "To review"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tema.texto)
            }
            Text(ajustes.t("No son malware conocido, pero se comportan como suele hacerlo: arrancan solos sin una firma confiable o descargan cosas al iniciar. Si no los reconoces, desactívalos.",
                           "Not known malware, but they behave like it often does: they start by themselves without a trusted signature or download things at startup. If you don't recognize them, disable them."))
                .font(.system(size: 12))
                .foregroundStyle(tema.textoSuave)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(antivirus.sospechas) { s in
                    HStack(spacing: 10) {
                        IconoArchivo(url: s.url, lado: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.origen)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(tema.texto)
                                .lineLimit(1)
                            Text(s.texto(ajustes.es))
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color.orange)
                            Text(s.url.path.replacingOccurrences(of: Rutas.inicio.path, with: "~"))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(tema.textoSuave)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                        if s.plist != nil {
                            Button(ajustes.t("Desactivar", "Disable")) { antivirus.desactivarInicio(s) }
                                .buttonStyle(BotonPulsar(tipo: .peligro, compacto: true))
                        }
                        Menu {
                            Button(ajustes.t("Mostrar en el Finder", "Show in Finder")) { Plataforma.mostrarEnFinder([s.plist ?? s.url]) }
                            Button(ajustes.t("Analizar con el antivirus", "Scan with antivirus")) { antivirus.analizar(.carpeta(s.url)) }
                            Divider()
                            Button(ajustes.t("Lo conozco: está bien", "I know it: it's fine")) { antivirus.descartar(s) }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    if s.id != antivirus.sospechas.last?.id { Divider().opacity(0.35).padding(.leading, 40) }
                }
            }
            .notaConsola()
        }
        .panelConsola()
    }
}

private struct PanelCuarentena: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "lock.square.stack").foregroundStyle(tema.acento)
                Text(ajustes.t("Cuarentena", "Quarantine"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tema.texto)
                Spacer()
                Text(ajustes.t("Aislado, sin permiso de ejecutarse", "Isolated, unable to run"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(tema.textoSuave)
            }
            VStack(spacing: 0) {
                ForEach(antivirus.cuarentena) { c in
                    HStack(spacing: 10) {
                        Image(systemName: "lock.doc")
                            .font(.system(size: 18))
                            .foregroundStyle(tema.textoSuave)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.nombre)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(tema.texto)
                            Text("\(c.regla.split(separator: ":").last.map(String.init) ?? c.regla) · \(Formato.hace(c.fecha, es: ajustes.es))")
                                .font(.system(size: 11))
                                .foregroundStyle(tema.textoSuave)
                            Text(c.rutaOriginal.replacingOccurrences(of: Rutas.inicio.path, with: "~"))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(tema.textoSuave)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                        Text(Formato.bytes(c.tamano))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(tema.textoSuave)
                        Button(ajustes.t("Restaurar", "Restore")) { antivirus.restaurar(c) }
                            .buttonStyle(BotonPulsar(compacto: true))
                        Button(ajustes.t("Borrar", "Delete")) { antivirus.eliminar(c) }
                            .buttonStyle(BotonPulsar(tipo: .peligro, compacto: true))
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                }
            }
            .notaConsola()
        }
        .panelConsola()
    }
}

/// De dónde vienen las firmas y la promesa de privacidad.
private struct PanelFirmasAntivirus: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var antivirus: Antivirus

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 10) {
            Rotulo(texto: ajustes.t("Firmas", "Signatures"))
            if antivirus.preparando {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(ajustes.t("Cargando firmas…", "Loading signatures…")).font(.system(size: 12)).foregroundStyle(tema.textoSuave)
                }
            }
            ForEach(antivirus.fuentes) { f in
                HStack(spacing: 10) {
                    Image(systemName: f.cargada ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundStyle(f.cargada ? tema.exito : tema.peligro)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.nombre)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(tema.texto)
                        Text(explicacion(f))
                            .font(.system(size: 11.5))
                            .foregroundStyle(tema.textoSuave)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Text(ajustes.t("\(f.reglas) reglas · v\(f.version)", "\(f.reglas) rules · v\(f.version)"))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(tema.textoSuave)
                }
                .notaConsola()
            }
            if let error = antivirus.errorReglas, error != "sin-motor" {
                Text(ajustes.t("Aviso al cargar las firmas: ", "Warning while loading signatures: ") + error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.orange)
            }
            Text(ajustes.t("Motor YARA \(MotorAntivirus.motorDisponible ? "4.5.5" : "—") dentro de Púlsar. Nada se sube a internet: ni tus archivos, ni sus huellas, ni lo que se encuentra.",
                           "YARA \(MotorAntivirus.motorDisponible ? "4.5.5" : "—") engine inside Pulsar. Nothing is uploaded: not your files, their hashes or what's found."))
                .font(.system(size: 11.5))
                .foregroundStyle(tema.textoSuave)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelConsola()
    }

    private func explicacion(_ f: FuenteReglas) -> String {
        switch f.id {
        case "xprotect":
            return ajustes.t("Las reglas del antivirus de macOS, que Apple actualiza en tu Mac. Púlsar las lee de ahí; no las descarga.",
                             "macOS's own antivirus rules, which Apple keeps updated on your Mac. Pulsar reads them there; it doesn't download them.")
        case "elastic":
            return ajustes.t("Reglas abiertas de Elastic Security para malware de Mac (ladrones de contraseñas, puertas traseras, mineros). Vienen dentro de Púlsar.",
                             "Open Elastic Security rules for Mac malware (password stealers, backdoors, miners). They ship inside Pulsar.")
        default:
            return ajustes.t("Las de prueba de Púlsar (incluye EICAR, el archivo de prueba estándar).",
                             "Pulsar's test rules (including EICAR, the standard test file).")
        }
    }
}
