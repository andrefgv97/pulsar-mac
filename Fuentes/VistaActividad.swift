import SwiftUI
import AppKit
import Charts

struct VistaActividad: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad

    var body: some View {
        VStack(spacing: 12) {
            CabeceraActividad()
            Group {
                switch actividad.pestana {
                case .procesos: PestanaProcesos()
                case .rendimiento: PestanaRendimiento()
                case .red: PestanaRed()
                case .inicio: PestanaInicio()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear { actividad.encender() }
        .onDisappear { actividad.apagar() }
    }
}

private struct CabeceraActividad: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad

    var body: some View {
        let tema = ajustes.tema
        let s = actividad.sistema
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: Seccion.actividad.simbolo)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(tema.acento)
                    .shadow(color: tema.acento.opacity(0.5), radius: 6)
                Text(Seccion.actividad.titulo(ajustes.es))
                    .font(tema.titulo(24))
                    .foregroundStyle(tema.texto)
                Spacer()
                Picker("", selection: $actividad.pestana) {
                    ForEach(Actividad.Pestana.allCases) { p in Text(p.titulo(ajustes.es)).tag(p) }
                }
                .pickerStyle(.segmented)
                .frame(width: 400)
            }
            HStack(spacing: 10) {
                LecturaRapida(titulo: "CPU", valor: String(format: "%.0f %%", s.cpuTotal), fraccion: s.cpuTotal / 100)
                LecturaRapida(titulo: ajustes.t("Memoria", "Memory"),
                        valor: "\(Formato.bytes(Int64(s.memoriaUsada))) / \(Formato.bytes(Int64(s.memoriaTotal)))",
                        fraccion: Double(s.memoriaUsada) / Double(max(s.memoriaTotal, 1)),
                        color: s.presion >= 4 ? tema.peligro : (s.presion >= 2 ? Color.orange : nil))
                if let gpu = s.gpu {
                    LecturaRapida(titulo: "GPU", valor: String(format: "%.0f %%", gpu), fraccion: gpu / 100)
                }
                LecturaRapida(titulo: ajustes.t("Red", "Network"),
                        valor: "↓ \(Formato.velocidad(s.redEntrada))  ↑ \(Formato.velocidad(s.redSalida))", fraccion: nil)
                LecturaRapida(titulo: ajustes.t("Disco", "Disk"),
                        valor: "R \(Formato.velocidad(s.discoLectura))  W \(Formato.velocidad(s.discoEscritura))", fraccion: nil)
            }
        }
        .panelConsola()
    }
}

/// Una lectura pequeña con su barra.
private struct LecturaRapida: View {
    @EnvironmentObject var ajustes: Ajustes
    let titulo: String
    let valor: String
    let fraccion: Double?
    var color: Color?

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 5) {
            Rotulo(texto: titulo, tamano: 9.5)
            Text(valor)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(tema.lectura)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let f = fraccion {
                BarraProporcion(fraccion: f, color: color, alto: 5)
            } else {
                Spacer().frame(height: 5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .notaConsola()
    }
}

// MARK: - Procesos

private struct PestanaProcesos: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad
    @State private var busqueda = ""
    @State private var filtro: Actividad.Filtro = .todos
    @State private var arbol = false
    @State private var orden = [KeyPathComparator(\Proceso.cpu, order: .reverse)]
    @State private var seleccion: Proceso.ID?

    var body: some View {
        let tema = ajustes.tema
        let filas = actividad.filas(filtro: filtro, busqueda: busqueda, arbol: arbol, orden: orden)
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(tema.textoSuave)
                    TextField(ajustes.t("Buscar por nombre, ruta o PID", "Search by name, path or PID"), text: $busqueda)
                        .textFieldStyle(.plain)
                }
                .notaConsola()
                .frame(maxWidth: 320)
                Picker("", selection: $filtro) {
                    Text(ajustes.t("Todos", "All")).tag(Actividad.Filtro.todos)
                    Text(ajustes.t("Míos", "Mine")).tag(Actividad.Filtro.mios)
                    Text(ajustes.t("Apps", "Apps")).tag(Actividad.Filtro.apps)
                    Text(ajustes.t("Sistema", "System")).tag(Actividad.Filtro.sistema)
                }
                .pickerStyle(.segmented)
                .frame(width: 280)
                Toggle(ajustes.t("Árbol", "Tree"), isOn: $arbol)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                Spacer()
                Text(ajustes.t("\(filas.count) procesos", "\(filas.count) processes"))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(tema.textoSuave)
            }
            Table(filas, selection: $seleccion, sortOrder: $orden) {
                // Las celdas de una tabla no reciben los objetos del entorno: todo se les pasa directo.
                TableColumn(ajustes.t("Nombre", "Name"), value: \Proceso.nombre) { p in
                    CeldaNombre(p: p, icono: actividad.iconos[p.pid], ajustes: ajustes)
                }
                .width(min: 180, ideal: 260)
                TableColumn("CPU", value: \Proceso.cpu) { p in
                    Text(String(format: "%.1f", p.cpu))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(p.cpu > 80 ? tema.peligro : tema.texto)
                }
                .width(min: 50, ideal: 60)
                TableColumn(ajustes.t("Memoria", "Memory"), value: \Proceso.memoria) { p in
                    Text(Formato.bytes(p.memoria)).font(.system(size: 12, design: .monospaced))
                }
                .width(min: 70, ideal: 86)
                TableColumn(ajustes.t("Hilos", "Threads"), value: \Proceso.hilos) { p in
                    Text(p.detallado ? "\(p.hilos)" : "—").font(.system(size: 12, design: .monospaced))
                }
                .width(min: 44, ideal: 54)
                TableColumn(ajustes.t("Disco", "Disk"), value: \Proceso.disco) { p in
                    Text(p.disco > 0 ? Formato.velocidad(p.disco) : "—").font(.system(size: 12, design: .monospaced))
                }
                .width(min: 60, ideal: 76)
                TableColumn(ajustes.t("Red", "Net"), value: \Proceso.red) { p in
                    Text(p.red > 0 ? Formato.velocidad(p.red) : "—").font(.system(size: 12, design: .monospaced))
                }
                .width(min: 60, ideal: 76)
                TableColumn(ajustes.t("Usuario", "User"), value: \Proceso.usuario) { p in
                    Text(p.usuario).font(.system(size: 12))
                }
                .width(min: 60, ideal: 80)
                TableColumn("PID", value: \Proceso.id) { p in
                    Text("\(p.pid)").font(.system(size: 12, design: .monospaced))
                }
                .width(min: 44, ideal: 56)
                TableColumn(ajustes.t("Firma", "Signature")) { p in
                    CeldaFirma(firma: actividad.firma(p.ruta), ajustes: ajustes)
                }
                .width(min: 80, ideal: 120)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
            .scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: Proceso.ID.self) { ids in
                if let id = ids.first, let p = actividad.procesos.first(where: { $0.id == id }) {
                    MenuProceso(p: p, ajustes: ajustes, actividad: actividad)
                }
            }
            .panelConsola(relleno: 8)
            if let id = seleccion, let p = actividad.procesos.first(where: { $0.id == id }) {
                DetalleProceso(p: p)
            }
        }
    }
}

private struct CeldaNombre: View {
    let p: Proceso
    let icono: NSImage?
    let ajustes: Ajustes

    var body: some View {
        HStack(spacing: 6) {
            if p.profundidad > 0 {
                Spacer().frame(width: CGFloat(p.profundidad) * 14)
            }
            Group {
                if let icono = icono {
                    Image(nsImage: icono).resizable()
                } else if !p.ruta.isEmpty {
                    Image(nsImage: Plataforma.icono(URL(fileURLWithPath: p.ruta))).resizable()
                } else {
                    Image(systemName: "gearshape").resizable().foregroundStyle(ajustes.tema.textoSuave)
                }
            }
            .frame(width: 16, height: 16)
            Text(p.nombre)
                .font(.system(size: 12, weight: p.esApp ? .semibold : .regular))
                .lineLimit(1)
            if p.suspendido {
                Text(ajustes.t("suspendido", "suspended"))
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color.orange)
            }
        }
        .help(p.ruta)
    }
}

private struct CeldaFirma: View {
    let firma: EstadoFirma?
    let ajustes: Ajustes

    var body: some View {
        let tema = ajustes.tema
        if let firma = firma {
            let color: Color = {
                switch firma {
                case .apple, .desarrollador: return tema.exito
                case .adHoc: return tema.textoSuave
                case .sinFirma, .invalida: return Color.orange
                case .desconocida: return tema.textoSuave
                }
            }()
            Text(firma.texto(ajustes.es))
                .font(.system(size: 11))
                .foregroundStyle(color)
                .lineLimit(1)
        } else {
            Text("…").foregroundStyle(tema.textoSuave)
        }
    }
}

/// Acciones sobre un proceso: en el menú contextual y en el panel de abajo.
private struct MenuProceso: View {
    let p: Proceso
    let ajustes: Ajustes
    let actividad: Actividad

    var body: some View {
        Button(ajustes.t("Cerrar", "Quit")) { actividad.hacer(.terminar, p) }
        Button(ajustes.t("Forzar cierre", "Force quit")) { actividad.hacer(.forzar, p) }
        if p.suspendido {
            Button(ajustes.t("Reanudar", "Resume")) { actividad.hacer(.reanudar, p) }
        } else {
            Button(ajustes.t("Suspender", "Suspend")) { actividad.hacer(.suspender, p) }
        }
        Menu(ajustes.t("Prioridad", "Priority")) {
            Button(ajustes.t("Baja (en segundo plano)", "Low (background)")) { actividad.cambiarPrioridad(p, 10) }
            Button(ajustes.t("Normal", "Normal")) { actividad.cambiarPrioridad(p, 0) }
            Button(ajustes.t("Alta (pide contraseña)", "High (asks for password)")) { actividad.cambiarPrioridad(p, -10) }
        }
        Divider()
        if !p.ruta.isEmpty {
            Button(ajustes.t("Mostrar en el Finder", "Show in Finder")) { Plataforma.mostrarEnFinder([URL(fileURLWithPath: p.ruta)]) }
            Button(ajustes.t("Analizar con el antivirus", "Scan with antivirus")) {
                Antivirus.compartido.analizar(.carpeta(URL(fileURLWithPath: p.ruta)))
                Centro.compartido.seccion = .antivirus
            }
        }
        Button(ajustes.t("Copiar PID", "Copy PID")) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("\(p.pid)", forType: .string)
        }
    }
}

private struct DetalleProceso: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad
    let p: Proceso
    @State private var argumentos: [String] = []
    @State private var archivos: [String]?

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(p.nombre)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tema.texto)
                Text("PID \(p.pid) · PPID \(p.ppid) · \(p.usuario)")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(tema.textoSuave)
                Spacer()
                Button(ajustes.t("Cerrar", "Quit")) { actividad.hacer(.terminar, p) }
                    .buttonStyle(BotonPulsar(compacto: true))
                Button(ajustes.t("Forzar", "Force")) { actividad.hacer(.forzar, p) }
                    .buttonStyle(BotonPulsar(tipo: .peligro, compacto: true))
                Button(p.suspendido ? ajustes.t("Reanudar", "Resume") : ajustes.t("Suspender", "Suspend")) {
                    actividad.hacer(p.suspendido ? .reanudar : .suspender, p)
                }
                .buttonStyle(BotonPulsar(compacto: true))
                Button(ajustes.t("Archivos abiertos", "Open files")) {
                    let pid = p.pid
                    DispatchQueue.global(qos: .userInitiated).async {
                        let lista = MotorActividad.archivosAbiertos(pid)
                        DispatchQueue.main.async { archivos = lista }
                    }
                }
                .buttonStyle(BotonPulsar(compacto: true))
                Menu {
                    MenuProceso(p: p, ajustes: ajustes, actividad: actividad)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            Text(p.ruta.isEmpty ? ajustes.t("(ruta no disponible)", "(path unavailable)") : p.ruta)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(tema.textoSuave)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            if argumentos.count > 1 {
                Text(argumentos.dropFirst().joined(separator: " "))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(tema.textoSuave)
                    .textSelection(.enabled)
                    .lineLimit(2)
            }
            HStack(spacing: 16) {
                dato(ajustes.t("Inició", "Started"), Formato.hace(p.inicio, es: ajustes.es))
                dato("CPU", String(format: "%.1f %%", p.cpu))
                dato(ajustes.t("Memoria", "Memory"), Formato.bytes(p.memoria))
                dato(ajustes.t("Despertares/s", "Wakeups/s"), p.detallado ? String(format: "%.0f", p.despertares) : "—")
                dato(ajustes.t("Disco", "Disk"), "R \(Formato.velocidad(p.discoLectura)) · W \(Formato.velocidad(p.discoEscritura))")
                dato(ajustes.t("Red", "Net"), "↓ \(Formato.velocidad(p.redEntrada)) · ↑ \(Formato.velocidad(p.redSalida))")
                dato(ajustes.t("Firma", "Signature"), actividad.firma(p.ruta)?.texto(ajustes.es) ?? "…")
            }
        }
        .panelConsola(relleno: 14)
        .task(id: p.pid) {
            let pid = p.pid
            argumentos = await Task.detached { MotorActividad.argumentos(pid) }.value
        }
        .sheet(isPresented: Binding(get: { archivos != nil }, set: { if !$0 { archivos = nil } })) {
            ArchivosAbiertos(nombre: p.nombre, archivos: archivos ?? []) { archivos = nil }
                .environmentObject(ajustes)
        }
    }

    private func dato(_ etiqueta: String, _ valor: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Rotulo(texto: etiqueta, tamano: 9)
            Text(valor)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(ajustes.tema.texto)
                .lineLimit(1)
        }
    }
}

private struct ArchivosAbiertos: View {
    @EnvironmentObject var ajustes: Ajustes
    let nombre: String
    let archivos: [String]
    let cerrar: () -> Void

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ajustes.t("Archivos abiertos por \(nombre)", "Files open by \(nombre)"))
                    .font(tema.titulo(18))
                    .foregroundStyle(tema.texto)
                Spacer()
                Button(ajustes.t("Listo", "Done"), action: cerrar)
                    .buttonStyle(BotonPulsar(tipo: .principal, compacto: true))
                    .keyboardShortcut(.defaultAction)
            }
            if archivos.isEmpty {
                Text(ajustes.t("No hay archivos abiertos, o macOS no deja verlos (procesos de otros usuarios).",
                               "No open files, or macOS doesn't allow seeing them (other users' processes)."))
                    .font(.system(size: 12.5))
                    .foregroundStyle(tema.textoSuave)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(archivos, id: \.self) { ruta in
                        Text(ruta)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(tema.texto)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 640, height: 460)
        .background(ZStack { tema.fondo; TexturaGrano(opacidad: 0.06) })
    }
}

// MARK: - Rendimiento

/// Un valor de una serie de las gráficas.
private struct Valor: Identifiable {
    let id: String
    let x: Int
    let y: Double
    let serie: String
}

private struct PestanaRendimiento: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad

    var body: some View {
        let tema = ajustes.tema
        let s = actividad.sistema
        let h = actividad.historial
        ScrollView {
            VStack(spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    TarjetaGrafica(titulo: "CPU", valor: String(format: "%.0f %%", s.cpuTotal),
                                   valores: h.map { Valor(id: "c\($0.id)", x: $0.id, y: $0.cpu, serie: "CPU") },
                                   maximo: 100, formato: { String(format: "%.0f%%", $0) }) {
                        Nucleos(valores: s.cpuNucleos)
                    }
                    TarjetaGrafica(titulo: ajustes.t("Memoria", "Memory"),
                                   valor: "\(Formato.bytes(Int64(s.memoriaUsada))) / \(Formato.bytes(Int64(s.memoriaTotal)))",
                                   valores: h.map { Valor(id: "m\($0.id)", x: $0.id, y: $0.memoria, serie: "Mem") },
                                   maximo: 100, formato: { String(format: "%.0f%%", $0) }) {
                        DesgloseMemoria(s: s)
                    }
                }
                HStack(alignment: .top, spacing: 12) {
                    TarjetaGrafica(titulo: ajustes.t("Red", "Network"),
                                   valor: "↓ \(Formato.velocidad(s.redEntrada))  ↑ \(Formato.velocidad(s.redSalida))",
                                   valores: h.flatMap { [Valor(id: "re\($0.id)", x: $0.id, y: $0.redEntrada, serie: ajustes.t("Entrada", "In")),
                                                         Valor(id: "rs\($0.id)", x: $0.id, y: $0.redSalida, serie: ajustes.t("Salida", "Out"))] },
                                   maximo: nil, formato: { Formato.velocidad($0) }) { EmptyView() }
                    TarjetaGrafica(titulo: ajustes.t("Disco", "Disk"),
                                   valor: "R \(Formato.velocidad(s.discoLectura))  W \(Formato.velocidad(s.discoEscritura))",
                                   valores: h.flatMap { [Valor(id: "dl\($0.id)", x: $0.id, y: $0.discoLectura, serie: ajustes.t("Lectura", "Read")),
                                                         Valor(id: "de\($0.id)", x: $0.id, y: $0.discoEscritura, serie: ajustes.t("Escritura", "Write"))] },
                                   maximo: nil, formato: { Formato.velocidad($0) }) { EmptyView() }
                }
                HStack(alignment: .top, spacing: 12) {
                    if s.gpu != nil {
                        TarjetaGrafica(titulo: "GPU", valor: String(format: "%.0f %%", s.gpu ?? 0),
                                       valores: h.map { Valor(id: "g\($0.id)", x: $0.id, y: $0.gpu, serie: "GPU") },
                                       maximo: 100, formato: { String(format: "%.0f%%", $0) }) { EmptyView() }
                    }
                    DatosSistema(s: s)
                }
            }
            .padding(.bottom, 8)
        }
    }
}

private struct TarjetaGrafica<Extra: View>: View {
    @EnvironmentObject var ajustes: Ajustes
    let titulo: String
    let valor: String
    let valores: [Valor]
    let maximo: Double?
    let formato: (Double) -> String
    @ViewBuilder let extra: () -> Extra

    var body: some View {
        let tema = ajustes.tema
        let paleta = tema.paleta
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Rotulo(texto: titulo)
                Spacer()
                Text(valor)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(tema.lectura)
            }
            let series = Array(Set(valores.map { $0.serie })).sorted()
            let colores = [tema.acento, paleta[2 % paleta.count]]
            Chart(valores) { v in
                if series.count == 1 {
                    AreaMark(x: .value("t", v.x), y: .value("v", v.y))
                        .foregroundStyle(LinearGradient(colors: [tema.acento.opacity(0.35), tema.acento.opacity(0.02)],
                                                        startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("t", v.x), y: .value("v", v.y))
                        .foregroundStyle(tema.acento)
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                } else {
                    LineMark(x: .value("t", v.x), y: .value("v", v.y), series: .value("serie", v.serie))
                        .foregroundStyle(colores[(series.firstIndex(of: v.serie) ?? 0) % colores.count])
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine().foregroundStyle(tema.textoSuave.opacity(0.2))
                    AxisValueLabel {
                        if let d = v.as(Double.self) {
                            Text(formato(d)).font(.system(size: 9, design: .monospaced)).foregroundStyle(tema.textoSuave)
                        }
                    }
                }
            }
            .chartYScale(domain: 0...(maximo ?? max(1024, (valores.map { $0.y }.max() ?? 0) * 1.2)))
            .frame(height: 150)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(tema.oscuro ? 0.3 : 0.05)))
            if series.count > 1 {
                HStack(spacing: 14) {
                    ForEach(Array(series.enumerated()), id: \.offset) { i, nombre in
                        HStack(spacing: 5) {
                            Circle().fill(colores[i % colores.count]).frame(width: 8, height: 8)
                            Text(nombre).font(.system(size: 11)).foregroundStyle(tema.textoSuave)
                        }
                    }
                }
            }
            extra()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelConsola()
    }
}

/// Una barra por núcleo.
private struct Nucleos: View {
    @EnvironmentObject var ajustes: Ajustes
    let valores: [Double]

    var body: some View {
        let tema = ajustes.tema
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(valores.enumerated()), id: \.offset) { _, v in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(tema.oscuro ? 0.35 : 0.08))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [tema.acento, tema.acento.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                        .frame(height: max(2, 34 * CGFloat(min(100, v) / 100)))
                }
                .frame(height: 34)
            }
        }
        .help(ajustes.t("Uso de cada núcleo", "Usage per core"))
    }
}

private struct DesgloseMemoria: View {
    @EnvironmentObject var ajustes: Ajustes
    let s: EstadoSistema

    var body: some View {
        let tema = ajustes.tema
        let presion: (String, Color) = s.presion >= 4 ? (ajustes.t("crítica", "critical"), tema.peligro)
            : (s.presion >= 2 ? (ajustes.t("alta", "high"), Color.orange) : (ajustes.t("normal", "normal"), tema.exito))
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
            GridRow {
                fila(ajustes.t("Apps", "Apps"), Int64(s.memoriaApps))
                fila(ajustes.t("Fija", "Wired"), Int64(s.memoriaFija))
                fila(ajustes.t("Comprimida", "Compressed"), Int64(s.memoriaComprimida))
            }
            GridRow {
                fila(ajustes.t("Caché", "Cached"), Int64(s.memoriaCache))
                fila("Swap", Int64(s.swapUsado))
                VStack(alignment: .leading, spacing: 2) {
                    Rotulo(texto: ajustes.t("Presión", "Pressure"), tamano: 9)
                    Text(presion.0).font(.system(size: 12, weight: .bold)).foregroundStyle(presion.1)
                }
            }
        }
    }

    private func fila(_ t: String, _ v: Int64) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Rotulo(texto: t, tamano: 9)
            Text(Formato.bytes(v)).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(ajustes.tema.texto)
        }
    }
}

private struct DatosSistema: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad
    let s: EstadoSistema

    var body: some View {
        let tema = ajustes.tema
        let termico: (String, Color) = {
            switch s.termico {
            case 0: return (ajustes.t("Normal", "Nominal"), tema.exito)
            case 1: return (ajustes.t("Tibia", "Fair"), tema.texto)
            case 2: return (ajustes.t("Caliente", "Serious"), Color.orange)
            default: return (ajustes.t("Muy caliente", "Critical"), tema.peligro)
            }
        }()
        VStack(alignment: .leading, spacing: 10) {
            Rotulo(texto: ajustes.t("Sistema", "System"))
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                GridRow {
                    etiqueta(ajustes.t("Carga (1, 5, 15 min)", "Load (1, 5, 15 min)"))
                    valor(s.carga.map { String(format: "%.2f", $0) }.joined(separator: "  "))
                }
                GridRow {
                    etiqueta(ajustes.t("Encendida desde", "Up since"))
                    valor(Formato.hace(s.encendidoDesde, es: ajustes.es))
                }
                GridRow {
                    etiqueta(ajustes.t("Temperatura", "Thermal state"))
                    Text(termico.0).font(.system(size: 12.5, weight: .bold)).foregroundStyle(termico.1)
                }
                GridRow {
                    etiqueta(ajustes.t("Procesos", "Processes"))
                    valor("\(actividad.procesos.count)")
                }
                GridRow {
                    etiqueta(ajustes.t("Hilos", "Threads"))
                    valor(Formato.numero(actividad.procesos.reduce(0) { $0 + $1.hilos }))
                }
                GridRow {
                    etiqueta(ajustes.t("Núcleos", "Cores"))
                    valor("\(ProcessInfo.processInfo.activeProcessorCount)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelConsola()
    }

    private func etiqueta(_ t: String) -> some View {
        Text(t).font(.system(size: 12.5)).foregroundStyle(ajustes.tema.textoSuave)
    }

    private func valor(_ t: String) -> some View {
        Text(t).font(.system(size: 12.5, weight: .semibold, design: .monospaced)).foregroundStyle(ajustes.tema.texto)
    }
}

// MARK: - Red

private struct PestanaRed: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad
    @State private var soloActivas = true
    @State private var orden = [KeyPathComparator(\Conexion.proceso)]

    var body: some View {
        let tema = ajustes.tema
        let filas = actividad.conexiones.filter { !soloActivas || !$0.escuchando }.sorted(using: orden)
        VStack(spacing: 10) {
            HStack {
                Toggle(ajustes.t("Ocultar las que solo esperan conexiones", "Hide listening sockets"), isOn: $soloActivas)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                Spacer()
                Text(ajustes.t("Solo se ven las de tus procesos (las del sistema piden contraseña).",
                               "Only your processes are shown (system ones need a password)."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(tema.textoSuave)
            }
            Table(filas, sortOrder: $orden) {
                TableColumn(ajustes.t("Proceso", "Process"), value: \Conexion.proceso) { c in
                    Text(c.proceso).font(.system(size: 12, weight: .semibold))
                }
                .width(min: 120, ideal: 170)
                TableColumn("PID", value: \Conexion.pid) { c in Text("\(c.pid)").font(.system(size: 12, design: .monospaced)) }
                    .width(min: 44, ideal: 56)
                TableColumn(ajustes.t("Protocolo", "Protocol"), value: \Conexion.protocolo) { c in Text(c.protocolo).font(.system(size: 12)) }
                    .width(min: 50, ideal: 64)
                TableColumn(ajustes.t("Local", "Local"), value: \Conexion.local) { c in
                    Text(c.local).font(.system(size: 11.5, design: .monospaced)).lineLimit(1)
                }
                TableColumn(ajustes.t("Remota", "Remote"), value: \Conexion.remoto) { c in
                    Text(c.remoto.isEmpty ? "—" : c.remoto).font(.system(size: 11.5, design: .monospaced)).lineLimit(1)
                }
                TableColumn(ajustes.t("Estado", "State"), value: \Conexion.estado) { c in
                    Text(c.estado.isEmpty ? "—" : c.estado).font(.system(size: 11.5))
                }
                .width(min: 70, ideal: 100)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
            .scrollContentBackground(.hidden)
            .panelConsola(relleno: 8)
            .overlay {
                if actividad.conexiones.isEmpty {
                    ProgressView(ajustes.t("Leyendo conexiones…", "Reading connections…"))
                }
            }
        }
    }
}

// MARK: - Inicio

private struct PestanaInicio: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad

    var body: some View {
        let tema = ajustes.tema
        VStack(spacing: 10) {
            HStack {
                Text(ajustes.t("Programas que macOS arranca solo (agentes y servicios de launchd). Desactivar uno lo detiene y evita que vuelva a arrancar.",
                               "Programs macOS starts by itself (launchd agents and daemons). Disabling one stops it and keeps it from starting again."))
                    .font(.system(size: 12))
                    .foregroundStyle(tema.textoSuave)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(ajustes.t("Ítems de inicio de sesión…", "Login items…")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(BotonPulsar(compacto: true))
                Button(ajustes.t("Actualizar", "Refresh")) { actividad.cargarInicio() }
                    .buttonStyle(BotonPulsar(compacto: true))
            }
            if actividad.cargandoInicio && actividad.inicio.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach([ElementoInicio.Ambito.usuario, .todos, .sistema], id: \.self) { ambito in
                            let lista = actividad.inicio.filter { $0.ambito == ambito }
                            if !lista.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Rotulo(texto: titulo(ambito))
                                    VStack(spacing: 0) {
                                        ForEach(lista) { e in
                                            FilaInicio(e: e)
                                            if e.id != lista.last?.id { Divider().opacity(0.35).padding(.leading, 40) }
                                        }
                                    }
                                    .notaConsola()
                                }
                                .panelConsola()
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .onAppear { if actividad.inicio.isEmpty { actividad.cargarInicio() } }
    }

    private func titulo(_ a: ElementoInicio.Ambito) -> String {
        switch a {
        case .usuario: return ajustes.t("Solo tu usuario (~/Library/LaunchAgents)", "Just you (~/Library/LaunchAgents)")
        case .todos: return ajustes.t("Todos los usuarios (/Library/LaunchAgents)", "All users (/Library/LaunchAgents)")
        case .sistema: return ajustes.t("Servicios del sistema (/Library/LaunchDaemons · piden contraseña)", "System services (/Library/LaunchDaemons · need password)")
        }
    }
}

private struct FilaInicio: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var actividad: Actividad
    let e: ElementoInicio

    var body: some View {
        let tema = ajustes.tema
        HStack(spacing: 10) {
            Group {
                if let p = e.programa, e.programaExiste {
                    IconoArchivo(url: URL(fileURLWithPath: p), lado: 24)
                } else {
                    Image(systemName: "questionmark.square.dashed").font(.system(size: 20)).foregroundStyle(tema.textoSuave)
                }
            }
            .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(e.etiqueta)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(e.desactivado ? tema.textoSuave : tema.texto)
                        .lineLimit(1)
                    if let firma = e.firma {
                        Text(firma.texto(ajustes.es))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(firma.esConfiable ? tema.exito : Color.orange)
                    }
                    if !e.programaExiste {
                        Text(ajustes.t("programa no encontrado", "program missing"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(tema.textoSuave)
                    }
                }
                Text(e.comando)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(tema.textoSuave)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(e.comando)
            }
            Spacer(minLength: 8)
            Text(estado)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(e.enEjecucion ? tema.exito : tema.textoSuave)
            Toggle("", isOn: Binding(get: { !e.desactivado }, set: { actividad.cambiarInicio(e, activar: $0) }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .help(e.desactivado ? ajustes.t("Activar", "Enable") : ajustes.t("Desactivar", "Disable"))
            Menu {
                Button(ajustes.t("Mostrar el plist en el Finder", "Show plist in Finder")) { Plataforma.mostrarEnFinder([e.plist]) }
                if let p = e.programa, e.programaExiste {
                    Button(ajustes.t("Mostrar el programa en el Finder", "Show program in Finder")) { Plataforma.mostrarEnFinder([URL(fileURLWithPath: p)]) }
                    Button(ajustes.t("Analizar con el antivirus", "Scan with antivirus")) {
                        Antivirus.compartido.analizar(.carpeta(URL(fileURLWithPath: p)))
                        Centro.compartido.seccion = .antivirus
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
    }

    private var estado: String {
        if e.desactivado { return ajustes.t("Desactivado", "Disabled") }
        if let pid = e.pid { return ajustes.t("Corriendo · \(pid)", "Running · \(pid)") }
        return e.alArrancar || e.siempreVivo ? ajustes.t("Al arrancar", "At startup") : ajustes.t("A pedido", "On demand")
    }
}
