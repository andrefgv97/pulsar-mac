import SwiftUI
import AppKit

struct VistaDesinstalador: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @State private var busqueda = ""
    @State private var orden = 0

    var body: some View {
        let tema = ajustes.tema
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .desinstalar,
                            descripcion: ajustes.t("Elige una app: Púlsar busca lo que dejó en Library y lo manda a la Papelera junto con ella.",
                                                   "Pick an app: Pulsar finds what it left in Library and moves it to the Trash along with it.")) {
                EmptyView()
            }
            if centro.apps.isEmpty {
                EstadoVacio(simbolo: "xmark.app",
                            titulo: centro.estado(.desinstalar) == .escaneando ? ajustes.t("Buscando apps…", "Looking for apps…")
                                                                             : ajustes.t("Pulsa «Escanear»", "Press “Scan”"),
                            texto: ajustes.t("Se enlistan las apps de Aplicaciones (las de Apple no).", "Apps in Applications are listed (Apple's aren't)."))
                    .panelConsola()
            } else {
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(tema.textoSuave)
                            TextField(ajustes.t("Buscar", "Search"), text: $busqueda)
                                .textFieldStyle(.plain)
                                .foregroundStyle(tema.texto)
                        }
                        .notaConsola()
                        Picker("", selection: $orden) {
                            Text(ajustes.t("Tamaño", "Size")).tag(0)
                            Text(ajustes.t("Nombre", "Name")).tag(1)
                            Text(ajustes.t("Último uso", "Last used")).tag(2)
                        }
                        .pickerStyle(.segmented)
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(lista) { app in
                                    FilaApp(app: app, elegida: centro.appElegida == app.id)
                                        .onTapGesture { centro.elegirApp(app) }
                                }
                            }
                        }
                    }
                    .frame(width: 330)
                    .panelConsola(relleno: 12)

                    DetalleApp()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
        }
    }

    private var lista: [AppInstalada] {
        let filtradas = busqueda.isEmpty ? centro.apps
            : centro.apps.filter { $0.nombre.localizedCaseInsensitiveContains(busqueda) || $0.bundleID.localizedCaseInsensitiveContains(busqueda) }
        switch orden {
        case 0: return filtradas.sorted { ($0.tamano ?? 0) > ($1.tamano ?? 0) }
        case 2: return filtradas.sorted { ($0.ultimoUso ?? .distantPast) < ($1.ultimoUso ?? .distantPast) }
        default: return filtradas
        }
    }
}

struct FilaApp: View {
    @EnvironmentObject var ajustes: Ajustes
    let app: AppInstalada
    let elegida: Bool

    var body: some View {
        let tema = ajustes.tema
        HStack(spacing: 10) {
            IconoArchivo(url: app.url, lado: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.nombre)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(elegida ? tema.textoSobreAcento : tema.texto)
                    .lineLimit(1)
                Text(ajustes.t("Último uso: ", "Last used: ") + Formato.hace(app.ultimoUso, es: ajustes.es))
                    .font(.system(size: 10.5))
                    .foregroundStyle(elegida ? tema.textoSobreAcento.opacity(0.75) : tema.textoSuave)
            }
            Spacer(minLength: 4)
            if let bytes = app.tamano {
                Text(Formato.bytes(bytes))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(elegida ? tema.textoSobreAcento : tema.textoSuave)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(elegida ? tema.acento : Color.clear))
        .contentShape(Rectangle())
    }
}

private struct DetalleApp: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    var body: some View {
        let tema = ajustes.tema
        if let id = centro.appElegida, let app = centro.apps.first(where: { $0.id == id }) {
            let restos = centro.restosApp[id]
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 16) {
                    IconoArchivo(url: app.url, lado: 84)
                        .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(app.nombre)
                            .font(tema.titulo(26))
                            .foregroundStyle(tema.texto)
                        Text("\(app.version) · \(app.bundleID)")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(tema.textoSuave)
                            .textSelection(.enabled)
                        HStack(spacing: 8) {
                            dato(ajustes.t("Tamaño", "Size"), app.tamano.map { Formato.bytes($0) } ?? "…")
                            dato(ajustes.t("Último uso", "Last used"), Formato.hace(app.ultimoUso, es: ajustes.es))
                            dato(ajustes.t("Instalada", "Installed"), Formato.fecha(app.agregada, es: ajustes.es))
                            if app.deTienda { dato(ajustes.t("Origen", "Source"), "App Store") }
                        }
                    }
                }
                .panelConsola()

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Rotulo(texto: ajustes.t("Lo que dejó en tu Mac", "What it left on your Mac"))
                        Spacer()
                        if restos == nil { ProgressView().controlSize(.small) }
                    }
                    if let restos = restos {
                        if restos.isEmpty {
                            Text(ajustes.t("No encontré nada más: solo se irá la app.", "Nothing else found: only the app will go."))
                                .font(.system(size: 12.5))
                                .foregroundStyle(tema.textoSuave)
                                .notaConsola()
                        } else {
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(restos) { e in
                                        FilaElemento(seccion: .desinstalar, elemento: e)
                                    }
                                }
                                .notaConsola()
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .panelConsola()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ajustes.t("Se irá a la Papelera", "Goes to the Trash"))
                            .font(.system(size: 12))
                            .foregroundStyle(tema.textoSuave)
                        Text(Formato.bytes((app.tamano ?? 0) + centro.totalMarcado(.desinstalar)))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(tema.lectura)
                    }
                    Spacer()
                    Button(ajustes.t("Mostrar en el Finder", "Show in Finder")) { Plataforma.mostrarEnFinder([app.url]) }
                        .buttonStyle(BotonPulsar(compacto: true))
                    Button {
                        centro.desinstalar([app])
                    } label: {
                        Label(ajustes.t("Desinstalar", "Uninstall"), systemImage: "trash")
                    }
                    .buttonStyle(BotonPulsar(tipo: .peligro))
                    .disabled(restos == nil)
                }
                .panelConsola(relleno: 14)
            }
        } else {
            EstadoVacio(simbolo: "hand.point.left",
                        titulo: ajustes.t("Elige una app", "Pick an app"),
                        texto: ajustes.t("Verás su tamaño, cuándo la usaste y lo que dejó en Library.",
                                         "You'll see its size, when you used it and what it left in Library."))
                .panelConsola()
        }
    }

    private func dato(_ etiqueta: String, _ valor: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Rotulo(texto: etiqueta, tamano: 9)
            Text(valor)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(ajustes.tema.texto)
        }
        .notaConsola()
    }
}

struct VistaDormidas: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    var body: some View {
        let tema = ajustes.tema
        let dormidas = centro.appsDormidas
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .dormidas,
                            descripcion: ajustes.t("Apps que no abres desde hace más de \(ajustes.diasDormida) días, según Spotlight. Sugerencias: tú decides.",
                                                   "Apps you haven't opened in over \(ajustes.diasDormida) days, according to Spotlight. Suggestions: you decide.")) {
                Picker(ajustes.t("Sin usar", "Unused"), selection: $ajustes.diasDormida) {
                    ForEach([30, 60, 100, 180, 365], id: \.self) { d in
                        Text(ajustes.t("\(d) días", "\(d) days")).tag(d)
                    }
                }
                .frame(width: 190)
            }
            if dormidas.isEmpty {
                Group {
                    if centro.estado(.dormidas).yaCorrio {
                        EstadoVacio(simbolo: "sun.max", titulo: ajustes.t("Ninguna app dormida", "No sleeping apps"),
                                    texto: ajustes.t("Usas todas tus apps. ¡Bien!", "You use all your apps. Nice!"))
                    } else {
                        EstadoVacio(simbolo: "moon.zzz", titulo: ajustes.t("Pulsa «Escanear»", "Press “Scan”"),
                                    texto: ajustes.t("Púlsar revisa cuándo abriste cada app por última vez.", "Pulsar checks when you last opened each app."))
                    }
                }
                .panelConsola()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(dormidas) { app in
                            FilaDormida(app: app)
                            if app.id != dormidas.last?.id { Divider().opacity(0.35).padding(.leading, 60) }
                        }
                    }
                    .panelConsola(relleno: 12)
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ajustes.t("\(centro.marcados(.dormidas).count) marcadas (más sus restos)", "\(centro.marcados(.dormidas).count) checked (plus leftovers)"))
                            .font(.system(size: 12))
                            .foregroundStyle(tema.textoSuave)
                        Text(Formato.bytes(centro.totalMarcado(.dormidas)))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(tema.lectura)
                    }
                    Spacer()
                    Button(ajustes.t("Nada", "None")) { centro.marcar(.dormidas, dormidas.map { $0.id }, false) }
                        .buttonStyle(BotonPulsar(compacto: true))
                    Button {
                        let ids = centro.marcados(.dormidas)
                        centro.desinstalar(dormidas.filter { ids.contains($0.id) })
                    } label: {
                        Label(ajustes.t("Desinstalar las marcadas", "Uninstall checked"), systemImage: "trash")
                    }
                    .buttonStyle(BotonPulsar(tipo: .peligro))
                    .disabled(centro.marcados(.dormidas).isEmpty)
                }
                .panelConsola(relleno: 14)
            }
        }
    }
}

private struct FilaDormida: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let app: AppInstalada

    var body: some View {
        let tema = ajustes.tema
        let marcada = centro.estaMarcado(.dormidas, app.id)
        HStack(spacing: 12) {
            Casilla(estado: marcada ? .llena : .vacia) { centro.alternar(.dormidas, app.id) }
            IconoArchivo(url: app.url, lado: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.nombre)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(tema.texto)
                Text(app.ultimoUso == nil
                     ? ajustes.t("Nunca abierta desde que llegó (\(Formato.hace(app.agregada, es: true)))",
                                 "Never opened since it arrived (\(Formato.hace(app.agregada, es: false)))")
                     : ajustes.t("Abierta por última vez \(Formato.hace(app.ultimoUso, es: true))",
                                 "Last opened \(Formato.hace(app.ultimoUso, es: false))"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(tema.textoSuave)
            }
            Spacer()
            Button(ajustes.t("Ver", "View")) {
                centro.elegirApp(app)
                centro.seccion = .desinstalar
            }
            .buttonStyle(BotonPulsar(compacto: true))
            Text(app.tamano.map { Formato.bytes($0) } ?? "…")
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(tema.texto)
                .frame(width: 86, alignment: .trailing)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onTapGesture { centro.alternar(.dormidas, app.id) }
    }
}
