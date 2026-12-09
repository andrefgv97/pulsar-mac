import SwiftUI
import AppKit

struct Avance: Equatable {
    var contados = 0
    var ruta = ""
    var fase = ""
}

enum EstadoEscaneo: Equatable {
    case nunca, escaneando, listo(Date), cancelado

    var yaCorrio: Bool {
        if case .listo = self { return true }
        return false
    }
}

struct Aviso: Identifiable, Equatable {
    let id = UUID()
    let texto: String
    var error = false
    var ofrecerVaciar = false
}

/// El estado de toda la app: lo que encontró cada escaneo, lo marcado y las acciones de limpiar.
/// Se usa desde el hilo principal; los escaneos corren en otro hilo y entregan aquí su resultado.
final class Centro: ObservableObject {
    static let compartido = Centro()

    @Published var seccion: Seccion = .resumen
    @Published var mostrarAjustes = false
    @Published private(set) var estados: [Seccion: EstadoEscaneo] = [:]
    @Published private(set) var avances: [Seccion: Avance] = [:]
    @Published private(set) var disco = InfoDisco.leer()
    /// Lo que ocupa la Papelera; nil si macOS no deja medirla.
    @Published private(set) var papelera: Int64?
    @Published private(set) var accesoTotal: Bool?
    @Published var aviso: Aviso? {
        didSet {
            // Los avisos de éxito se van solos; los de error se quedan hasta cerrarlos.
            guard let nuevo = aviso, !nuevo.error, !ModoPrueba.activo else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [weak self] in
                if self?.aviso?.id == nuevo.id { self?.aviso = nil }
            }
        }
    }
    @Published var trabajando: String?

    // Resultados.
    @Published private(set) var raizMapa: Nodo?
    @Published var rutaMapa: [Nodo] = []
    @Published var carpetaMapa: URL = Rutas.inicio
    @Published private(set) var basura: [GrupoBasura] = []
    @Published private(set) var apps: [AppInstalada] = []
    @Published private(set) var midiendoApps = false
    @Published private(set) var restosApp: [String: [Elemento]] = [:]
    @Published var appElegida: String?
    @Published private(set) var restos: [Elemento] = []
    @Published private(set) var grandes: [Elemento] = []
    @Published private(set) var duplicados: [GrupoDuplicados] = []
    @Published var carpetaArchivos: URL = Rutas.inicio
    @Published var seleccion: [Seccion: Set<String>] = [:]

    private var progresos: [Seccion: Progreso] = [:]
    private var reloj: Timer?
    private var relojDisco: Timer?
    private var a: Ajustes { Ajustes.compartidos }

    private init() {}

    /// Al abrir la app: espacio del disco, Papelera y permiso de acceso total.
    func arrancar() {
        actualizarDisco()
        relojDisco = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.actualizarDisco()
        }
    }

    func actualizarDisco() {
        disco = InfoDisco.leer()
        accesoTotal = Plataforma.tieneAccesoTotal()
        medirPapelera()
    }

    private func medirPapelera() {
        let carpeta = Plataforma.papelera
        DispatchQueue.global(qos: .utility).async {
            let bytes: Int64? = Rutas.sinPermiso(carpeta) ? nil : Medidor.tamano(carpeta)
            DispatchQueue.main.async { self.papelera = bytes }
        }
    }

    // MARK: - Escanear

    func estado(_ s: Seccion) -> EstadoEscaneo {
        if s == .antivirus {
            let av = Antivirus.compartido
            if let tipo = av.analizando, tipo != .archivos { return .escaneando }
            return av.ultimoAnalisis.map { .listo($0) } ?? .nunca
        }
        // Las apps dormidas salen del mismo escaneo que el desinstalador.
        return estados[s == .dormidas ? .desinstalar : s] ?? .nunca
    }

    func escanear(_ s: Seccion) {
        switch s {
        case .resumen:
            escanearTodo()
        case .antivirus:
            Antivirus.compartido.analizar(.rapido)
        case .actividad:
            break
        case .mapa:
            let carpeta = carpetaMapa
            correr(.mapa, { MotorMapa.escanear(carpeta, progreso: $0) }) { nodo in
                self.raizMapa = nodo
                self.rutaMapa = [nodo]
            }
        case .basura:
            let abiertas = Plataforma.appsAbiertas()
            correr(.basura, { MotorBasura.escanear(progreso: $0, appsAbiertas: abiertas) }) { grupos in
                self.basura = grupos
                self.seleccion[.basura] = Set(grupos.flatMap { $0.elementos }.filter { $0.marcadoPorOmision }.map { $0.id })
            }
        case .desinstalar, .dormidas:
            correr(.desinstalar, { MotorApps.listar(progreso: $0) }) { lista in
                self.apps = lista
                self.restosApp = [:]
                self.seleccion[.dormidas] = []
                if let elegida = self.appElegida, !lista.contains(where: { $0.id == elegida }) {
                    self.appElegida = nil
                }
                self.medirApps()
            }
        case .restos:
            correr(.restos, { MotorApps.huerfanos(progreso: $0) }) { lista in
                self.restos = lista
                self.seleccion[.restos] = Set(lista.filter { $0.marcadoPorOmision }.map { $0.id })
            }
        case .grandes:
            let opciones = MotorArchivos.Opciones(raiz: carpetaArchivos,
                                                  umbralGrande: Int64(a.umbralGrandeMB) * 1_048_576,
                                                  diasViejo: a.diasViejo)
            correr(.grandes, { MotorArchivos.grandesYViejos(opciones, progreso: $0) }) { lista in
                self.grandes = lista
                self.seleccion[.grandes] = []
            }
        case .duplicados:
            let carpeta = carpetaArchivos
            correr(.duplicados, { MotorArchivos.duplicados(raiz: carpeta, progreso: $0) }) { grupos in
                self.duplicados = grupos
                self.seleccion[.duplicados] = Set(grupos.flatMap { $0.archivos }.filter { $0.marcadoPorOmision }.map { $0.id })
            }
        }
    }

    func escanearTodo() {
        for s in [Seccion.basura, .desinstalar, .restos, .grandes, .duplicados] where estado(s) != .escaneando {
            escanear(s)
        }
        if Antivirus.compartido.analizando == nil {
            Antivirus.compartido.analizar(.rapido)
        }
    }

    var escaneandoAlgo: Bool {
        if let tipo = Antivirus.compartido.analizando, tipo != .archivos { return true }
        return !progresos.isEmpty || midiendoApps
    }

    func cancelar(_ s: Seccion) {
        if s == .resumen || s == .antivirus {
            Antivirus.compartido.cancelar()
        }
        if s == .resumen {
            progresos.values.forEach { $0.cancelar() }
        } else {
            progresos[s == .dormidas ? .desinstalar : s]?.cancelar()
        }
    }

    private func correr<T>(_ s: Seccion, _ trabajo: @escaping (Progreso) -> T, listo: @escaping (T) -> Void) {
        guard progresos[s] == nil else { return }
        let progreso = Progreso()
        progresos[s] = progreso
        estados[s] = .escaneando
        avances[s] = Avance()
        encenderReloj()
        DispatchQueue.global(qos: .userInitiated).async {
            let resultado = trabajo(progreso)
            DispatchQueue.main.async {
                self.progresos[s] = nil
                self.avances[s] = nil
                if progreso.cancelado {
                    self.estados[s] = .cancelado
                } else {
                    listo(resultado)
                    self.estados[s] = .listo(Date())
                }
            }
        }
    }

    private func encenderReloj() {
        guard reloj == nil else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            for (s, p) in self.progresos {
                let l = p.leer()
                let nuevo = Avance(contados: l.contados, ruta: l.ruta, fase: l.fase)
                if self.avances[s] != nuevo { self.avances[s] = nuevo }
            }
            if self.progresos.isEmpty {
                self.reloj?.invalidate()
                self.reloj = nil
            }
        }
    }

    /// Mide cada app en otro hilo y va anotando su tamaño.
    private func medirApps() {
        let lista = apps
        guard !lista.isEmpty else { return }
        midiendoApps = true
        DispatchQueue.global(qos: .utility).async {
            for app in lista {
                let bytes = Medidor.tamano(app.url)
                DispatchQueue.main.async {
                    if let i = self.apps.firstIndex(where: { $0.id == app.id }) {
                        self.apps[i].tamano = bytes
                    }
                }
            }
            DispatchQueue.main.async { self.midiendoApps = false }
        }
    }

    // MARK: - Apps

    var appsDormidas: [AppInstalada] {
        apps.filter { ($0.diasSinUso() ?? 0) >= a.diasDormida }
            .sorted { ($0.tamano ?? 0) > ($1.tamano ?? 0) }
    }

    func elegirApp(_ app: AppInstalada) {
        appElegida = app.id
        if restosApp[app.id] == nil {
            buscarRestos(de: [app]) { _ in }
        } else {
            seleccion[.desinstalar] = Set((restosApp[app.id] ?? []).filter { $0.marcadoPorOmision }.map { $0.id })
        }
    }

    /// Busca lo que dejó cada app (en otro hilo) y lo deja anotado.
    private func buscarRestos(de lista: [AppInstalada], listo: @escaping ([String: [Elemento]]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var hallados: [String: [Elemento]] = [:]
            for app in lista {
                hallados[app.id] = MotorApps.restos(de: app)
            }
            let encontrados = hallados
            DispatchQueue.main.async {
                for (id, restos) in encontrados {
                    self.restosApp[id] = restos
                }
                if let elegida = self.appElegida, let restos = encontrados[elegida] {
                    self.seleccion[.desinstalar] = Set(restos.filter { $0.marcadoPorOmision }.map { $0.id })
                }
                listo(encontrados)
            }
        }
    }

    /// Manda a la Papelera las apps y sus restos marcados. Si alguna está abierta, pregunta antes de cerrarla.
    func desinstalar(_ lista: [AppInstalada]) {
        guard !lista.isEmpty else { return }
        let abiertas = lista.filter { Plataforma.estaAbierta($0.bundleID) }
        if !abiertas.isEmpty && !ModoPrueba.activo {
            let nombres = abiertas.map { $0.nombre }.joined(separator: ", ")
            let alerta = NSAlert()
            alerta.messageText = a.t("Primero hay que cerrar: \(nombres)", "These need to quit first: \(nombres)")
            alerta.informativeText = a.t("Púlsar puede cerrarlas por ti. Guarda antes lo que tengas abierto en ellas.",
                                         "Pulsar can quit them for you. Save your work in them first.")
            alerta.addButton(withTitle: a.t("Cerrar y seguir", "Quit and continue"))
            alerta.addButton(withTitle: a.t("Cancelar", "Cancel"))
            guard alerta.runModal() == .alertFirstButtonReturn else { return }
            abiertas.forEach { Plataforma.cerrar($0.bundleID) }
            trabajando = a.t("Cerrando apps…", "Quitting apps…")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                self.trabajando = nil
                self.desinstalar(lista)
            }
            return
        }
        let faltan = lista.filter { restosApp[$0.id] == nil }
        if !faltan.isEmpty {
            trabajando = a.t("Buscando lo que dejaron…", "Looking for what they left…")
            buscarRestos(de: faltan) { _ in
                self.trabajando = nil
                self.desinstalar(lista)
            }
            return
        }
        var elementos: [Elemento] = []
        for app in lista {
            elementos.append(Elemento(url: app.url, nombre: app.nombre, tamano: app.tamano ?? 0))
            let marcados = lista.count == 1 && appElegida == app.id
                ? (restosApp[app.id] ?? []).filter { (seleccion[.desinstalar] ?? []).contains($0.id) }
                : (restosApp[app.id] ?? []).filter { $0.marcadoPorOmision }
            elementos += marcados
        }
        let total = elementos.reduce(0) { $0 + $1.tamano }
        let titulo = lista.count == 1
            ? a.t("¿Desinstalar \(lista[0].nombre)?", "Uninstall \(lista[0].nombre)?")
            : a.t("¿Desinstalar \(lista.count) apps?", "Uninstall \(lista.count) apps?")
        let restosCuenta = elementos.count - lista.count
        let texto = a.t("Irán a la Papelera la app y \(restosCuenta) restos (\(Formato.bytes(total))). Puedes sacarlos de ahí mientras no la vacíes.",
                        "The app and \(restosCuenta) leftovers (\(Formato.bytes(total))) will go to the Trash. You can take them back until you empty it.")
        guard confirmar(titulo, texto, boton: a.t("Desinstalar", "Uninstall")) else { return }
        ejecutar(elementos)
    }

    // MARK: - Marcar

    func marcados(_ s: Seccion) -> Set<String> { seleccion[s] ?? [] }

    func estaMarcado(_ s: Seccion, _ id: String) -> Bool { marcados(s).contains(id) }

    func alternar(_ s: Seccion, _ id: String) {
        var actual = marcados(s)
        if actual.contains(id) { actual.remove(id) } else { actual.insert(id) }
        seleccion[s] = actual
    }

    func marcar(_ s: Seccion, _ ids: [String], _ valor: Bool) {
        var actual = marcados(s)
        if valor { actual.formUnion(ids) } else { actual.subtract(ids) }
        seleccion[s] = actual
    }

    /// Todos los elementos de una sección, en una sola lista.
    func elementos(_ s: Seccion) -> [Elemento] {
        switch s {
        case .basura: return basura.flatMap { $0.elementos }
        case .restos: return restos
        case .grandes: return grandes
        case .duplicados: return duplicados.flatMap { $0.archivos }
        case .desinstalar: return appElegida.flatMap { restosApp[$0] } ?? []
        default: return []
        }
    }

    func totalMarcado(_ s: Seccion) -> Int64 {
        let ids = marcados(s)
        if s == .dormidas {
            return apps.filter { ids.contains($0.id) }.reduce(0) { $0 + ($1.tamano ?? 0) }
        }
        return elementos(s).filter { ids.contains($0.id) && !$0.notas.contains(.clon) }.reduce(0) { $0 + $1.tamano }
    }

    /// Lo que encontró cada sección, para el resumen y la barra lateral.
    func encontrado(_ s: Seccion) -> Int64? {
        guard estado(s).yaCorrio else { return nil }
        switch s {
        case .basura: return basura.reduce(0) { $0 + $1.total }
        case .restos: return restos.reduce(0) { $0 + $1.tamano }
        case .grandes: return grandes.reduce(0) { $0 + $1.tamano }
        case .duplicados: return duplicados.reduce(0) { $0 + $1.recuperable }
        case .desinstalar: return apps.reduce(0) { $0 + ($1.tamano ?? 0) }
        case .dormidas: return appsDormidas.reduce(0) { $0 + ($1.tamano ?? 0) }
        case .mapa: return raizMapa?.tamano
        case .resumen, .antivirus, .actividad: return nil
        }
    }

    // MARK: - Limpiar

    /// Pregunta y manda a la Papelera lo marcado de una sección.
    func limpiar(_ s: Seccion) {
        let ids = marcados(s)
        let lista = elementos(s).filter { ids.contains($0.id) }
        guard !lista.isEmpty else { return }
        let total = lista.reduce(0) { $0 + $1.tamano }
        let titulo = a.t("¿Mover \(lista.count) elementos a la Papelera?", "Move \(lista.count) items to the Trash?")
        var texto = a.t("Liberarás hasta \(Formato.bytes(total)) cuando vacíes la Papelera. Mientras tanto puedes recuperarlos.",
                        "You'll free up to \(Formato.bytes(total)) when you empty the Trash. Until then you can get them back.")
        if lista.contains(where: { $0.notas.contains(.necesitaAdmin) }) {
            texto += a.t(" Algunos están en la carpeta del sistema: macOS te pedirá tu contraseña.",
                         " Some are in the system folder: macOS will ask for your password.")
        }
        if lista.contains(where: { if case .simulador = $0.accion { return true }; return false }) {
            texto += a.t(" Los simuladores que ya no sirven se borran directamente con Xcode.",
                         " Simulators that no longer work are deleted directly with Xcode.")
        }
        guard confirmar(titulo, texto, boton: a.t("Mover a la Papelera", "Move to Trash")) else { return }
        ejecutar(lista)
    }

    /// Manda a la Papelera un archivo o carpeta del mapa.
    func papeleraDesdeMapa(_ nodo: Nodo) {
        guard nodo.tipo != .sueltos, nodo.padre != nil else { return }
        let titulo = a.t("¿Mover «\(nodo.nombre)» a la Papelera?", "Move “\(nodo.nombre)” to the Trash?")
        let texto = a.t("Ocupa \(Formato.bytes(nodo.tamano)). Puedes recuperarlo mientras no vacíes la Papelera.",
                        "It takes \(Formato.bytes(nodo.tamano)). You can get it back until you empty the Trash.")
        guard confirmar(titulo, texto, boton: a.t("Mover a la Papelera", "Move to Trash")) else { return }
        ejecutar([Elemento(url: nodo.url, nombre: nodo.nombre, tamano: nodo.tamano)]) { hechos in
            if hechos.contains(nodo.url.path) {
                MotorMapa.quitar(nodo)
                self.objectWillChange.send()
            }
        }
    }

    private func confirmar(_ titulo: String, _ texto: String, boton: String) -> Bool {
        if ModoPrueba.activo { return true }
        let alerta = NSAlert()
        alerta.alertStyle = .warning
        alerta.messageText = titulo
        alerta.informativeText = texto
        alerta.addButton(withTitle: boton)
        alerta.addButton(withTitle: a.t("Cancelar", "Cancel"))
        return alerta.runModal() == .alertFirstButtonReturn
    }

    /// Lo hace de verdad: simuladores con Xcode, todo lo demás a la Papelera. Después quita de las listas lo que se fue.
    func ejecutar(_ pedidos: [Elemento], despues: ((Set<String>) -> Void)? = nil) {
        // En la prueba automática solo se tocan los archivos de muestra.
        let lista = ModoPrueba.activo ? pedidos.filter { ModoPrueba.esDeMuestra($0.url) } : pedidos
        trabajando = a.t("Moviendo a la Papelera…", "Moving to the Trash…")
        let simuladores = lista.compactMap { e -> (String, String)? in
            if case .simulador(let udid) = e.accion { return (e.id, udid) }
            return nil
        }
        let normales = lista.filter { $0.accion == .papelera }
        DispatchQueue.global(qos: .userInitiated).async {
            var borrados = Set<String>()
            for (id, udid) in simuladores where Plataforma.borrarSimulador(udid) {
                borrados.insert(id)
            }
            let simuladoresBorrados = borrados
            DispatchQueue.main.async {
                var hechos = simuladoresBorrados
                Plataforma.aLaPapelera(normales.map { $0.url }) { movidos, error in
                    let porRuta = Dictionary(normales.map { ($0.url.standardizedFileURL.path, $0.id) }, uniquingKeysWith: { x, _ in x })
                    for ruta in movidos {
                        if let id = porRuta[URL(fileURLWithPath: ruta).standardizedFileURL.path] { hechos.insert(id) }
                    }
                    self.quitar(hechos)
                    self.trabajando = nil
                    let liberado = lista.filter { hechos.contains($0.id) }.reduce(0) { $0 + $1.tamano }
                    let fallaron = lista.count - hechos.count
                    if hechos.isEmpty {
                        self.aviso = Aviso(texto: self.a.t("No pude mover nada a la Papelera.", "Couldn't move anything to the Trash.")
                                           + (error.map { " " + $0.localizedDescription } ?? ""), error: true)
                    } else if fallaron > 0 {
                        self.aviso = Aviso(texto: self.a.t("Moví \(hechos.count) elementos (\(Formato.bytes(liberado))) a la Papelera; \(fallaron) no se pudieron mover.",
                                                           "Moved \(hechos.count) items (\(Formato.bytes(liberado))) to the Trash; \(fallaron) couldn't be moved.")
                                           + (error.map { " " + $0.localizedDescription } ?? ""), error: true, ofrecerVaciar: true)
                    } else {
                        self.aviso = Aviso(texto: self.a.t("Listo: \(Formato.bytes(liberado)) en la Papelera. Vacíala para liberar el espacio.",
                                                           "Done: \(Formato.bytes(liberado)) in the Trash. Empty it to free the space."),
                                           ofrecerVaciar: true)
                    }
                    self.actualizarDisco()
                    despues?(hechos)
                }
            }
        }
    }

    /// Quita de todas las listas lo que ya se fue.
    private func quitar(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        basura = basura.compactMap { g in
            var g = g
            g.elementos.removeAll { ids.contains($0.id) }
            return g.elementos.isEmpty ? nil : g
        }
        restos.removeAll { ids.contains($0.id) }
        grandes.removeAll { ids.contains($0.id) }
        duplicados = duplicados.compactMap { g in
            var g = g
            g.archivos.removeAll { ids.contains($0.id) }
            // Si solo quedan el original y sus clones, ya no hay nada que liberar en ese grupo.
            let quedanCopias = g.archivos.contains { !$0.notas.contains(.original) && !$0.notas.contains(.clon) }
            return g.archivos.count > 1 && quedanCopias ? g : nil
        }
        for (app, lista) in restosApp {
            restosApp[app] = lista.filter { !ids.contains($0.id) }
        }
        apps.removeAll { ids.contains($0.id) }
        if let elegida = appElegida, ids.contains(elegida) { appElegida = nil }
        for s in Seccion.allCases {
            if var marcados = seleccion[s] {
                marcados.subtract(ids)
                seleccion[s] = marcados
            }
        }
    }

    func vaciarPapelera() {
        let titulo = a.t("¿Vaciar la Papelera?", "Empty the Trash?")
        let texto = a.t("Lo que hay en ella (\(papelera.map { Formato.bytes($0) } ?? "?")) se borrará para siempre.",
                        "What's in it (\(papelera.map { Formato.bytes($0) } ?? "?")) will be deleted forever.")
        guard confirmar(titulo, texto, boton: a.t("Vaciar", "Empty")) else { return }
        aviso = nil
        trabajando = a.t("Vaciando la Papelera…", "Emptying the Trash…")
        let antes = disco.disponible
        Plataforma.vaciarPapelera { ok in
            self.trabajando = nil
            self.actualizarDisco()
            if ok {
                let ganado = max(0, self.disco.disponible - antes)
                self.aviso = Aviso(texto: self.a.t("Papelera vacía. Recuperaste \(Formato.bytes(ganado)).",
                                                   "Trash emptied. You got back \(Formato.bytes(ganado))."))
            } else {
                self.aviso = Aviso(texto: self.a.t("No pude vaciarla. Si macOS preguntó si Púlsar puede controlar el Finder, responde que sí (Ajustes del Sistema → Privacidad y seguridad → Automatización).",
                                                   "Couldn't empty it. If macOS asked whether Pulsar can control Finder, allow it (System Settings → Privacy & Security → Automation)."),
                                   error: true)
            }
        }
    }

    // MARK: - Carpetas

    /// Ventana para elegir la carpeta del mapa o de la búsqueda de archivos.
    func elegirCarpeta(paraMapa: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = paraMapa ? carpetaMapa : carpetaArchivos
        panel.prompt = a.t("Elegir", "Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        usarCarpeta(url, paraMapa: paraMapa)
    }

    func usarCarpeta(_ url: URL, paraMapa: Bool) {
        if paraMapa {
            carpetaMapa = url
            escanear(.mapa)
        } else {
            carpetaArchivos = url
        }
    }

    // MARK: - Mapa

    func entrar(_ nodo: Nodo) {
        guard nodo.esNavegable else { return }
        rutaMapa.append(nodo)
    }

    func subir(a indice: Int) {
        guard indice < rutaMapa.count else { return }
        rutaMapa = Array(rutaMapa.prefix(indice + 1))
    }
}
