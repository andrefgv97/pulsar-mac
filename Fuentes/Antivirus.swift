import SwiftUI
import AppKit
import UserNotifications

/// El estado del antivirus para la interfaz: reglas cargadas, análisis, amenazas, sospechas, cuarentena y vigilancia.
final class Antivirus: ObservableObject {
    static let compartido = Antivirus()

    enum Tipo: Equatable {
        case rapido, completo, carpeta(URL), archivos

        func titulo(_ es: Bool) -> String {
            switch self {
            case .rapido: return es ? "Análisis rápido" : "Quick scan"
            case .completo: return es ? "Análisis completo" : "Full scan"
            case .carpeta(let url): return (es ? "Análisis de " : "Scan of ") + url.lastPathComponent
            case .archivos: return es ? "Vigilancia" : "Real-time"
            }
        }
    }

    @Published private(set) var fuentes: [FuenteReglas] = []
    @Published private(set) var preparando = true
    @Published private(set) var errorReglas: String?
    @Published private(set) var analizando: Tipo?
    @Published private(set) var avance = Avance()
    @Published private(set) var amenazas: [Amenaza] = []
    @Published private(set) var sospechas: [Sospecha] = []
    @Published private(set) var cuarentena: [Cuarentenado] = []
    @Published private(set) var ultimoAnalisis: Date?
    @Published private(set) var revisados = 0
    @Published var vigilancia: Bool {
        didSet {
            UserDefaults.standard.set(vigilancia, forKey: "vigilancia")
            aplicarVigilancia()
        }
    }

    private var reglas: URL?
    private var progreso: Progreso?
    private var reloj: Timer?
    private var ignoradas: Set<String>
    private var a: Ajustes { Ajustes.compartidos }

    private init() {
        let d = UserDefaults.standard
        ignoradas = Set((d.array(forKey: "amenazasIgnoradas") as? [String]) ?? [])
        _vigilancia = Published(initialValue: (d.object(forKey: "vigilancia") as? Bool) ?? true)
        _ultimoAnalisis = Published(initialValue: d.object(forKey: "ultimoAnalisis") as? Date)
    }

    var reglasCargadas: Int { fuentes.filter { $0.cargada }.reduce(0) { $0 + $1.reglas } }
    var listo: Bool { reglas != nil }

    /// Al abrir la app: lee y compila las reglas y enciende la vigilancia.
    func preparar() {
        preparando = true
        DispatchQueue.global(qos: .utility).async {
            let encontradas = MotorAntivirus.fuentes()
            let compilado = MotorAntivirus.compilar(encontradas)
            let aislados = MotorAntivirus.cuarentena()
            DispatchQueue.main.async {
                self.fuentes = compilado.fuentes
                self.reglas = compilado.archivo
                self.errorReglas = compilado.error
                self.cuarentena = aislados
                self.preparando = false
                self.aplicarVigilancia()
            }
        }
    }

    // MARK: - Analizar

    func analizar(_ tipo: Tipo, archivos: [URL] = []) {
        guard let reglas = reglas else { return }
        if tipo != .archivos && analizando != nil { return }
        if tipo == .archivos && analizando != nil && analizando != .archivos {
            // Un análisis grande ya está corriendo; lo nuevo se revisa solo.
            revisarSolos(archivos, reglas: reglas)
            return
        }
        let progreso = Progreso()
        self.progreso = progreso
        analizando = tipo
        avance = Avance()
        revisados = 0
        encenderReloj()
        let rutasProcesos = MotorActividad.rutasEnEjecucion()
        DispatchQueue.global(qos: .userInitiated).async {
            let objetivos: [URL]
            switch tipo {
            case .rapido: objetivos = MotorAntivirus.objetivosRapidos(procesos: Array(rutasProcesos.keys))
            case .completo: objetivos = MotorAntivirus.objetivosCompletos()
            case .carpeta(let url): objetivos = [url]
            case .archivos: objetivos = archivos
            }
            let encontradas = MotorAntivirus.analizar(objetivos, reglas: reglas, progreso: progreso)
            var halladas: [Sospecha]?
            if tipo == .rapido || tipo == .completo {
                progreso.fase("inicio")
                let inicio = MotorInicio.listar(procesos: rutasProcesos)
                var nombres: [String: String] = [:]
                for (ruta, _) in rutasProcesos { nombres[ruta] = URL(fileURLWithPath: ruta).lastPathComponent }
                let lista = MotorAntivirus.revisarInicio(inicio) + MotorAntivirus.revisarProcesos(nombres)
                var vistas = Set<String>()
                halladas = lista.filter { vistas.insert($0.url.path).inserted }
            }
            let sospechas = halladas
            let total = progreso.leer().contados
            DispatchQueue.main.async {
                self.progreso = nil
                self.analizando = nil
                self.revisados = total
                if progreso.cancelado { return }
                self.recibir(encontradas, reemplazar: tipo != .archivos)
                if let s = sospechas { self.sospechas = s }
                if tipo != .archivos {
                    self.ultimoAnalisis = Date()
                    UserDefaults.standard.set(self.ultimoAnalisis, forKey: "ultimoAnalisis")
                }
            }
        }
    }

    private func revisarSolos(_ archivos: [URL], reglas: URL) {
        DispatchQueue.global(qos: .utility).async {
            let encontradas = MotorAntivirus.analizar(archivos, reglas: reglas, progreso: Progreso())
            DispatchQueue.main.async { self.recibir(encontradas, reemplazar: false) }
        }
    }

    private func recibir(_ encontradas: [Amenaza], reemplazar: Bool) {
        let nuevas = encontradas.filter { !ignoradas.contains($0.id) }
        let antes = Set(amenazas.map { $0.id })
        if reemplazar {
            amenazas = nuevas
        } else {
            amenazas += nuevas.filter { !antes.contains($0.id) }
        }
        let recientes = nuevas.filter { !antes.contains($0.id) }
        guard !recientes.isEmpty else { return }
        let texto = recientes.count == 1
            ? a.t("Encontré «\(recientes[0].familia)» en \(recientes[0].url.lastPathComponent).",
                  "Found “\(recientes[0].familia)” in \(recientes[0].url.lastPathComponent).")
            : a.t("Encontré \(recientes.count) amenazas.", "Found \(recientes.count) threats.")
        Centro.compartido.aviso = Aviso(texto: texto, error: true)
        Plataforma.notificar(titulo: a.t("Púlsar: amenaza encontrada", "Pulsar: threat found"), texto: texto)
    }

    func cancelar() {
        progreso?.cancelar()
    }

    private func encenderReloj() {
        guard reloj == nil else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if let p = self.progreso {
                let l = p.leer()
                let nuevo = Avance(contados: l.contados, ruta: l.ruta, fase: l.fase)
                if nuevo != self.avance { self.avance = nuevo }
            } else {
                self.reloj?.invalidate()
                self.reloj = nil
            }
        }
    }

    func elegirCarpeta() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = a.t("Analizar", "Scan")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        analizar(.carpeta(url))
    }

    // MARK: - Vigilancia

    static var carpetasVigiladas: [URL] {
        [Rutas.enInicio("Downloads"), Rutas.enInicio("Desktop"), Rutas.biblioteca("LaunchAgents")]
    }

    private func aplicarVigilancia() {
        guard !preparando else { return }
        if vigilancia && reglas != nil {
            Vigilante.compartido.alCambiar = { [weak self] urls in self?.cambiosEnVigiladas(urls) }
            Vigilante.compartido.encender(ModoPrueba.carpetaMuestra.map { [$0] } ?? Antivirus.carpetasVigiladas)
            Plataforma.pedirNotificaciones()
        } else {
            Vigilante.compartido.apagar()
        }
    }

    private func cambiosEnVigiladas(_ urls: [URL]) {
        analizar(.archivos, archivos: urls)
        // Algo nuevo que arranca solo: se revisa su programa.
        let agentes = urls.filter { $0.path.hasPrefix(Rutas.biblioteca("LaunchAgents").path) && $0.pathExtension == "plist" }
        guard !agentes.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async {
            let elementos = MotorInicio.listar().filter { e in agentes.contains { $0.path == e.plist.path } }
            let nuevas = MotorAntivirus.revisarInicio(elementos)
            DispatchQueue.main.async {
                let antes = Set(self.sospechas.map { $0.id })
                let recientes = nuevas.filter { !antes.contains($0.id) }
                guard !recientes.isEmpty else { return }
                self.sospechas += recientes
                let texto = self.a.t("Algo nuevo se agregó al inicio: \(recientes[0].origen). Revísalo en Antivirus.",
                                     "Something new was added to startup: \(recientes[0].origen). Check it in Antivirus.")
                Centro.compartido.aviso = Aviso(texto: texto, error: true)
                Plataforma.notificar(titulo: self.a.t("Púlsar: nuevo elemento de inicio", "Pulsar: new startup item"), texto: texto)
            }
        }
    }

    // MARK: - Acciones

    /// Aísla la amenaza. Si su programa está corriendo, primero lo cierra.
    func aislar(_ amenaza: Amenaza, preguntar: Bool = true) {
        let unidad = amenaza.unidad
        if preguntar && !ModoPrueba.activo {
            let alerta = NSAlert()
            alerta.alertStyle = .warning
            alerta.messageText = a.t("¿Aislar «\(unidad.lastPathComponent)»?", "Quarantine “\(unidad.lastPathComponent)”?")
            alerta.informativeText = a.t("Se mueve a la cuarentena de Púlsar y pierde el permiso de ejecutarse. Puedes regresarlo si fue un error.",
                                         "It moves to Pulsar's quarantine and loses permission to run. You can restore it if it was a mistake.")
            alerta.addButton(withTitle: a.t("Aislar", "Quarantine"))
            alerta.addButton(withTitle: a.t("Cancelar", "Cancel"))
            guard alerta.runModal() == .alertFirstButtonReturn else { return }
        }
        // Lo que esté corriendo desde ahí se cierra primero.
        for (ruta, pid) in MotorActividad.rutasEnEjecucion() where ruta.hasPrefix(unidad.path) {
            _ = MotorActividad.senal(pid, SIGKILL)
        }
        do {
            _ = try MotorAntivirus.aislar(amenaza)
            amenazas.removeAll { $0.unidad.path == unidad.path }
            cuarentena = MotorAntivirus.cuarentena()
            Centro.compartido.aviso = Aviso(texto: a.t("«\(unidad.lastPathComponent)» quedó aislado.", "“\(unidad.lastPathComponent)” was quarantined."))
        } catch {
            ofrecerPapelera(amenaza, error: error)
        }
    }

    private func ofrecerPapelera(_ amenaza: Amenaza, error: Error) {
        if ModoPrueba.activo {
            Centro.compartido.aviso = Aviso(texto: error.localizedDescription, error: true)
            return
        }
        let alerta = NSAlert()
        alerta.messageText = a.t("No pude aislarlo", "Couldn't quarantine it")
        alerta.informativeText = a.t("\(error.localizedDescription)\n\nPuedes mandarlo a la Papelera; si está en una carpeta del sistema, macOS te pedirá tu contraseña.",
                                     "\(error.localizedDescription)\n\nYou can move it to the Trash; if it's in a system folder, macOS will ask for your password.")
        alerta.addButton(withTitle: a.t("Mandar a la Papelera", "Move to Trash"))
        alerta.addButton(withTitle: a.t("Cancelar", "Cancel"))
        guard alerta.runModal() == .alertFirstButtonReturn else { return }
        papelera(amenaza)
    }

    func papelera(_ amenaza: Amenaza) {
        let unidad = amenaza.unidad
        Plataforma.aLaPapelera([unidad]) { movidos, error in
            if movidos.isEmpty {
                Centro.compartido.aviso = Aviso(texto: error?.localizedDescription ?? "?", error: true)
            } else {
                self.amenazas.removeAll { $0.unidad.path == unidad.path }
                Centro.compartido.aviso = Aviso(texto: self.a.t("Se fue a la Papelera. Vacíala para borrarlo del todo.",
                                                                "It's in the Trash. Empty it to delete it for good."), ofrecerVaciar: true)
            }
        }
    }

    /// Falso positivo: no se vuelve a avisar de este archivo con esta regla.
    func ignorar(_ amenaza: Amenaza) {
        ignoradas.insert(amenaza.id)
        UserDefaults.standard.set(Array(ignoradas), forKey: "amenazasIgnoradas")
        amenazas.removeAll { $0.id == amenaza.id }
    }

    func restaurar(_ c: Cuarentenado) {
        do {
            try MotorAntivirus.restaurar(c)
        } catch {
            Centro.compartido.aviso = Aviso(texto: error.localizedDescription, error: true)
        }
        cuarentena = MotorAntivirus.cuarentena()
    }

    func eliminar(_ c: Cuarentenado) {
        if !ModoPrueba.activo {
            let alerta = NSAlert()
            alerta.alertStyle = .warning
            alerta.messageText = a.t("¿Borrar «\(c.nombre)» para siempre?", "Delete “\(c.nombre)” forever?")
            alerta.informativeText = a.t("No pasa por la Papelera.", "It doesn't go through the Trash.")
            alerta.addButton(withTitle: a.t("Borrar", "Delete"))
            alerta.addButton(withTitle: a.t("Cancelar", "Cancel"))
            guard alerta.runModal() == .alertFirstButtonReturn else { return }
        }
        try? MotorAntivirus.eliminar(c)
        cuarentena = MotorAntivirus.cuarentena()
    }

    /// Desactiva el agente que arranca la sospecha (con contraseña si es del sistema).
    func desactivarInicio(_ s: Sospecha) {
        guard let plist = s.plist,
              let elemento = MotorInicio.listar().first(where: { $0.plist.path == plist.path }) else { return }
        if Actividad.compartido.cambiarInicio(elemento, activar: false) {
            sospechas.removeAll { $0.id == s.id }
        }
    }

    func descartar(_ s: Sospecha) {
        sospechas.removeAll { $0.id == s.id }
    }

    /// Para la tarjeta del resumen y la barra lateral.
    func resumen(_ es: Bool) -> (texto: String, alerta: Bool) {
        if preparando { return (es ? "Cargando firmas…" : "Loading signatures…", false) }
        if !listo { return (es ? "Sin motor" : "No engine", true) }
        if !amenazas.isEmpty { return (es ? "\(amenazas.count) amenazas" : "\(amenazas.count) threats", true) }
        if !sospechas.isEmpty { return (es ? "\(sospechas.count) por revisar" : "\(sospechas.count) to review", true) }
        return (es ? "Protegido" : "Protected", false)
    }
}
