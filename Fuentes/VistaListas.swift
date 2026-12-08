import SwiftUI
import AppKit

/// Un grupo de elementos en una lista (una familia de basura, un grupo de duplicados…).
struct GrupoVista: Identifiable {
    let id: String
    let titulo: String
    let subtitulo: String
    let simbolo: String
    let elementos: [Elemento]
}

/// Lista con casillas, agrupada, con la barra de «Mover a la Papelera» abajo.
struct ListaElementos: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let seccion: Seccion
    let grupos: [GrupoVista]
    let vacioTitulo: String
    let vacioTexto: String

    var body: some View {
        let estado = centro.estado(seccion)
        VStack(spacing: 12) {
            if grupos.isEmpty {
                Group {
                    if estado == .escaneando {
                        EstadoVacio(simbolo: "dot.radiowaves.left.and.right",
                                    titulo: ajustes.t("Escaneando…", "Scanning…"),
                                    texto: ajustes.t("Solo estoy mirando: no se borra nada hasta que tú lo decidas.",
                                                     "I'm only looking: nothing is deleted until you decide."))
                    } else if estado.yaCorrio {
                        EstadoVacio(simbolo: "checkmark.seal", titulo: vacioTitulo, texto: vacioTexto)
                    } else {
                        EstadoVacio(simbolo: seccion.simbolo,
                                    titulo: ajustes.t("Aún no escaneas esta sección", "You haven't scanned this section yet"),
                                    texto: ajustes.t("Pulsa «Escanear». Púlsar solo mira; no borra nada sin preguntarte.",
                                                     "Press “Scan”. Pulsar only looks; it deletes nothing without asking."))
                    }
                }
                .panelConsola()
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(grupos) { grupo in
                            PanelGrupo(seccion: seccion, grupo: grupo)
                        }
                    }
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.automatic)
                BarraAccion(seccion: seccion, todos: grupos.flatMap { $0.elementos })
            }
        }
    }
}

private struct PanelGrupo: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let seccion: Seccion
    let grupo: GrupoVista
    @State private var abierto = true

    var body: some View {
        let tema = ajustes.tema
        let ids = grupo.elementos.map { $0.id }
        let marcados = ids.filter { centro.estaMarcado(seccion, $0) }.count
        let total = grupo.elementos.reduce(0) { $0 + $1.tamano }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Casilla(estado: marcados == 0 ? .vacia : (marcados == ids.count ? .llena : .media)) {
                    centro.marcar(seccion, ids, marcados < ids.count)
                }
                Image(systemName: grupo.simbolo)
                    .foregroundStyle(tema.acento)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(grupo.titulo)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(tema.texto)
                        .lineLimit(1)
                    if !grupo.subtitulo.isEmpty {
                        Text(grupo.subtitulo)
                            .font(.system(size: 11.5))
                            .foregroundStyle(tema.textoSuave)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Text(Formato.bytes(total))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(tema.lectura)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { abierto.toggle() }
                } label: {
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(abierto ? 0 : -90))
                        .foregroundStyle(tema.textoSuave)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if abierto {
                VStack(spacing: 0) {
                    ForEach(grupo.elementos) { e in
                        FilaElemento(seccion: seccion, elemento: e)
                        if e.id != grupo.elementos.last?.id {
                            Divider().opacity(0.35).padding(.leading, 58)
                        }
                    }
                }
                .notaConsola()
            }
        }
        .panelConsola(relleno: 14)
    }
}

struct FilaElemento: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let seccion: Seccion
    let elemento: Elemento
    @State private var encima = false

    var body: some View {
        let tema = ajustes.tema
        let marcado = centro.estaMarcado(seccion, elemento.id)
        HStack(spacing: 10) {
            Casilla(estado: marcado ? .llena : .vacia) { centro.alternar(seccion, elemento.id) }
            IconoArchivo(url: elemento.url, lado: 22)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(elemento.nombre)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(tema.texto)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    ForEach(elemento.notas, id: \.self) { Insignia(nota: $0) }
                }
                Text(elemento.rutaCorta)
                    .font(.system(size: 10.5))
                    .foregroundStyle(tema.textoSuave)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let fecha = elemento.fecha {
                Text(Formato.hace(fecha, es: ajustes.es))
                    .font(.system(size: 11))
                    .foregroundStyle(tema.textoSuave)
                    .frame(width: 104, alignment: .trailing)
            }
            Text(Formato.bytes(elemento.tamano))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(tema.texto)
                .frame(width: 86, alignment: .trailing)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(encima ? tema.acento.opacity(0.08) : .clear))
        .contentShape(Rectangle())
        .onTapGesture { centro.alternar(seccion, elemento.id) }
        .onHover { encima = $0 }
        .contextMenu {
            Button(ajustes.t("Mostrar en el Finder", "Show in Finder")) { Plataforma.mostrarEnFinder([elemento.url]) }
            Button(ajustes.t("Copiar la ruta", "Copy path")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(elemento.url.path, forType: .string)
            }
        }
        .help(elemento.url.path)
    }
}

/// Lo marcado y el botón que lo manda a la Papelera.
struct BarraAccion: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let seccion: Seccion
    let todos: [Elemento]

    var body: some View {
        let tema = ajustes.tema
        let cuantos = todos.filter { centro.estaMarcado(seccion, $0.id) }.count
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ajustes.t("\(cuantos) de \(todos.count) marcados", "\(cuantos) of \(todos.count) checked"))
                    .font(.system(size: 12))
                    .foregroundStyle(tema.textoSuave)
                Text(Formato.bytes(centro.totalMarcado(seccion)))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(tema.lectura)
            }
            Spacer()
            Button(ajustes.t("Marcar todo", "Check all")) { centro.marcar(seccion, todos.map { $0.id }, true) }
                .buttonStyle(BotonPulsar(compacto: true))
            Button(ajustes.t("Nada", "None")) { centro.marcar(seccion, todos.map { $0.id }, false) }
                .buttonStyle(BotonPulsar(compacto: true))
            Button {
                centro.limpiar(seccion)
            } label: {
                Label(ajustes.t("Mover a la Papelera", "Move to Trash"), systemImage: "trash")
            }
            .buttonStyle(BotonPulsar(tipo: .peligro))
            .disabled(cuantos == 0)
        }
        .panelConsola(relleno: 14)
    }
}

/// Selector de la carpeta donde buscar (grandes, duplicados).
struct SelectorCarpeta: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let paraMapa: Bool

    var body: some View {
        let actual = paraMapa ? centro.carpetaMapa : centro.carpetaArchivos
        Menu {
            Button(ajustes.t("Carpeta personal", "Home folder")) { centro.usarCarpeta(Rutas.inicio, paraMapa: paraMapa) }
            Button(ajustes.t("Descargas", "Downloads")) { centro.usarCarpeta(Rutas.enInicio("Downloads"), paraMapa: paraMapa) }
            Button(ajustes.t("Documentos", "Documents")) { centro.usarCarpeta(Rutas.enInicio("Documents"), paraMapa: paraMapa) }
            Button(ajustes.t("Escritorio", "Desktop")) { centro.usarCarpeta(Rutas.enInicio("Desktop"), paraMapa: paraMapa) }
            if paraMapa {
                Button(ajustes.t("Biblioteca (~/Library)", "Library (~/Library)")) { centro.usarCarpeta(Rutas.enInicio("Library"), paraMapa: true) }
                Button(ajustes.t("Aplicaciones", "Applications")) {
                    centro.usarCarpeta(URL(fileURLWithPath: "/Applications", isDirectory: true), paraMapa: true)
                }
            }
            Divider()
            Button(ajustes.t("Elegir otra carpeta…", "Choose another folder…")) { centro.elegirCarpeta(paraMapa: paraMapa) }
        } label: {
            Label(FileManager.default.displayName(atPath: actual.path), systemImage: "folder")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(ajustes.tema.oscuro ? Color.black.opacity(0.3) : Color.white.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.15), lineWidth: 1))
        .help(actual.path)
    }
}

// MARK: - Secciones

struct VistaBasura: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    var body: some View {
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .basura,
                            descripcion: ajustes.t("Cosas que las apps vuelven a crear solas. Lo que pertenece a una app abierta va sin marcar.",
                                                   "Things apps recreate by themselves. Anything belonging to an open app comes unchecked.")) {
                EmptyView()
            }
            ListaElementos(seccion: .basura,
                           grupos: centro.basura.map { g in
                               GrupoVista(id: g.id, titulo: g.categoria.titulo(ajustes.es),
                                          subtitulo: g.categoria.descripcion(ajustes.es),
                                          simbolo: g.categoria.simbolo, elementos: g.elementos)
                           },
                           vacioTitulo: ajustes.t("No hay basura", "No junk"),
                           vacioTexto: ajustes.t("Tu Mac está limpia por ahora.", "Your Mac is clean for now."))
        }
    }
}

struct VistaRestos: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    var body: some View {
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .restos,
                            descripcion: ajustes.t("Carpetas y preferencias de apps que ya no están en tu Mac. Lo que comparte fabricante con una app instalada va sin marcar.",
                                                   "Folders and preferences of apps no longer on your Mac. Anything sharing a maker with an installed app comes unchecked.")) {
                EmptyView()
            }
            ListaElementos(seccion: .restos, grupos: grupos,
                           vacioTitulo: ajustes.t("Sin restos", "No leftovers"),
                           vacioTexto: ajustes.t("No encontré nada de apps que ya borraste.", "I found nothing from apps you already deleted."))
        }
    }

    /// Agrupados por la carpeta de Library donde están.
    private var grupos: [GrupoVista] {
        var porCarpeta: [String: [Elemento]] = [:]
        for e in centro.restos {
            porCarpeta[e.url.deletingLastPathComponent().lastPathComponent, default: []].append(e)
        }
        return porCarpeta.keys.sorted().map { carpeta in
            let lista = porCarpeta[carpeta] ?? []
            return GrupoVista(id: carpeta, titulo: carpeta, subtitulo: "~/Library/\(carpeta)",
                              simbolo: carpeta == "LaunchAgents" ? "power" : "folder", elementos: lista)
        }
        .sorted { $0.elementos.reduce(0) { $0 + $1.tamano } > $1.elementos.reduce(0) { $0 + $1.tamano } }
    }
}

struct VistaGrandes: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @State private var filtro = 0

    var body: some View {
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .grandes,
                            descripcion: ajustes.t("Grandes: más de \(ajustes.umbralGrandeMB) MB. Viejos: sin abrir en \(ajustes.diasViejo) días. Son tus archivos: nada viene marcado.",
                                                   "Large: over \(ajustes.umbralGrandeMB) MB. Old: not opened in \(ajustes.diasViejo) days. They're your files: nothing comes checked.")) {
                SelectorCarpeta(paraMapa: false)
            }
            Picker("", selection: $filtro) {
                Text(ajustes.t("Todos", "All")).tag(0)
                Text(ajustes.t("Grandes", "Large")).tag(1)
                Text(ajustes.t("Viejos", "Old")).tag(2)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)
            .frame(maxWidth: .infinity, alignment: .leading)
            ListaElementos(seccion: .grandes,
                           grupos: filtrados.isEmpty ? [] : [GrupoVista(id: "grandes", titulo: ajustes.t("Archivos", "Files"),
                                                                        subtitulo: ajustes.t("Del más pesado al más ligero.", "Heaviest first."),
                                                                        simbolo: "doc", elementos: filtrados)],
                           vacioTitulo: ajustes.t("Nada grande ni viejo", "Nothing large or old"),
                           vacioTexto: ajustes.t("Puedes bajar el límite de archivos grandes en Ajustes.", "You can lower the large-file limit in Settings."))
        }
    }

    private var filtrados: [Elemento] {
        switch filtro {
        case 1: return centro.grandes.filter { $0.notas.contains(.grande) }
        case 2: return centro.grandes.filter { $0.notas.contains(.viejo) }
        default: return centro.grandes
        }
    }
}

struct VistaDuplicados: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    var body: some View {
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .duplicados,
                            descripcion: ajustes.t("Archivos de 1 MB o más con el mismo contenido exacto. Se conserva la copia más antigua.",
                                                   "Files of 1 MB or more with exactly the same content. The oldest copy is kept.")) {
                SelectorCarpeta(paraMapa: false)
            }
            ListaElementos(seccion: .duplicados,
                           grupos: centro.duplicados.map { g in
                               GrupoVista(id: g.id, titulo: g.archivos.first?.nombre ?? "",
                                          subtitulo: ajustes.t("\(g.archivos.count) copias de \(Formato.bytes(g.tamano)) · liberas \(Formato.bytes(g.recuperable))",
                                                               "\(g.archivos.count) copies of \(Formato.bytes(g.tamano)) · frees \(Formato.bytes(g.recuperable))"),
                                          simbolo: "plus.square.on.square", elementos: g.archivos)
                           },
                           vacioTitulo: ajustes.t("Sin duplicados", "No duplicates"),
                           vacioTexto: ajustes.t("No hay copias repetidas en esta carpeta.", "There are no repeated copies in this folder."))
        }
    }
}
