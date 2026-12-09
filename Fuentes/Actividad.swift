import SwiftUI
import AppKit

/// Un punto de las gráficas de rendimiento.
struct PuntoHistorial: Identifiable {
    let id: Int
    let cpu: Double
    let memoria: Double
    let gpu: Double
    let redEntrada: Double
    let redSalida: Double
    let discoLectura: Double
    let discoEscritura: Double
}

/// El administrador de tareas: toma una muestra cada 2 segundos mientras su pantalla está abierta.
final class Actividad: ObservableObject {
    static let compartido = Actividad()

    enum Pestana: String, CaseIterable, Identifiable {
        case procesos, rendimiento, red, inicio
        var id: String { rawValue }

        func titulo(_ es: Bool) -> String {
            switch self {
            case .procesos: return es ? "Procesos" : "Processes"
            case .rendimiento: return es ? "Rendimiento" : "Performance"
            case .red: return es ? "Red" : "Network"
            case .inicio: return es ? "Inicio" : "Startup"
            }
        }
    }

    @Published var pestana: Pestana = .procesos {
        didSet { if pestana == .inicio && inicio.isEmpty { cargarInicio() } }
    }
    @Published private(set) var procesos: [Proceso] = []
    @Published private(set) var sistema = EstadoSistema()
    @Published private(set) var historial: [PuntoHistorial] = []
    @Published private(set) var conexiones: [Conexion] = []
    @Published private(set) var inicio: [ElementoInicio] = []
    @Published private(set) var cargandoInicio = false
    @Published private(set) var firmas: [String: EstadoFirma] = [:]
    @Published private(set) var iconos: [Int32: NSImage] = [:]

    private let cola = DispatchQueue(label: "com.andromedaphantom.pulsar.actividad")
    private let muestreador = MuestreadorProcesos()
    private let muestreadorSistema = MuestreadorSistema()
    private var reloj: Timer?
    private var ciclo = 0
    private var ocupado = false
    private var a: Ajustes { Ajustes.compartidos }

    var encendida: Bool { reloj != nil }

    func encender() {
        guard reloj == nil else { return }
        tomarMuestra()
        reloj = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tomarMuestra() }
    }

    func apagar() {
        reloj?.invalidate()
        reloj = nil
    }

    private func tomarMuestra() {
        guard !ocupado else { return }
        ocupado = true
        ciclo += 1
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let pidsApps = Set(apps.map { $0.processIdentifier })
        var nuevosIconos: [Int32: NSImage] = [:]
        for app in apps where iconos[app.processIdentifier] == nil {
            if let icono = app.icon { nuevosIconos[app.processIdentifier] = icono }
        }
        let leerRed = (pestana == .procesos || pestana == .red) && ciclo % 2 == 1
        let leerConexiones = pestana == .red && ciclo % 3 == 1
        let numero = ciclo
        let iconosNuevos = nuevosIconos
        cola.async {
            if leerRed { self.muestreador.leerRed() }
            let lista = self.muestreador.muestrear(apps: pidsApps)
            let estado = self.muestreadorSistema.muestrear()
            let conexiones = leerConexiones ? MotorActividad.conexiones() : nil
            // Las firmas se revisan poco a poco: unas 25 rutas nuevas por muestra.
            var firmasNuevas: [String: EstadoFirma] = [:]
            for ruta in Set(lista.map { $0.ruta }) where !ruta.isEmpty && Firmas.guardada(ruta) == nil {
                firmasNuevas[ruta] = Firmas.revisar(URL(fileURLWithPath: ruta))
                if firmasNuevas.count >= 25 { break }
            }
            let listas = firmasNuevas
            DispatchQueue.main.async {
                self.ocupado = false
                self.procesos = lista
                self.sistema = estado
                if let c = conexiones { self.conexiones = c }
                if !listas.isEmpty { self.firmas.merge(listas) { _, b in b } }
                if !iconosNuevos.isEmpty { self.iconos.merge(iconosNuevos) { _, b in b } }
                let total = Double(max(estado.memoriaTotal, 1))
                self.historial.append(PuntoHistorial(id: numero, cpu: estado.cpuTotal, memoria: Double(estado.memoriaUsada) / total * 100,
                                                     gpu: estado.gpu ?? 0, redEntrada: estado.redEntrada, redSalida: estado.redSalida,
                                                     discoLectura: estado.discoLectura, discoEscritura: estado.discoEscritura))
                if self.historial.count > 90 { self.historial.removeFirst(self.historial.count - 90) }
            }
        }
    }

    func firma(_ ruta: String) -> EstadoFirma? {
        firmas[ruta] ?? Firmas.guardada(ruta)
    }

    // MARK: - Filas para la tabla

    enum Filtro: String, CaseIterable, Identifiable {
        case todos, mios, apps, sistema
        var id: String { rawValue }
    }

    /// Los procesos filtrados; en árbol, cada hijo va debajo de su padre con su nivel.
    func filas(filtro: Filtro, busqueda: String, arbol: Bool, orden: [KeyPathComparator<Proceso>]) -> [Proceso] {
        let miUID = getuid()
        var lista = procesos.filter { p in
            switch filtro {
            case .todos: return true
            case .mios: return p.uid == miUID
            case .apps: return p.esApp
            case .sistema: return p.esDelSistema
            }
        }
        if !busqueda.isEmpty {
            lista = lista.filter { $0.nombre.localizedCaseInsensitiveContains(busqueda) || $0.ruta.localizedCaseInsensitiveContains(busqueda)
                || String($0.pid) == busqueda }
        }
        let ordenados = lista.sorted(using: orden)
        guard arbol else { return ordenados }
        let presentes = Set(ordenados.map { $0.pid })
        var hijos: [Int32: [Proceso]] = [:]
        var raices: [Proceso] = []
        for p in ordenados {
            if p.ppid != p.pid && presentes.contains(p.ppid) {
                hijos[p.ppid, default: []].append(p)
            } else {
                raices.append(p)
            }
        }
        var resultado: [Proceso] = []
        func agregar(_ p: Proceso, nivel: Int) {
            var copia = p
            copia.profundidad = nivel
            resultado.append(copia)
            if nivel < 30 {
                for h in hijos[p.pid] ?? [] { agregar(h, nivel: nivel + 1) }
            }
        }
        raices.forEach { agregar($0, nivel: 0) }
        return resultado
    }

    // MARK: - Acciones sobre procesos

    enum AccionProceso { case terminar, forzar, suspender, reanudar }

    func hacer(_ accion: AccionProceso, _ p: Proceso) {
        if p.pid <= 1 || p.pid == ProcessInfo.processInfo.processIdentifier { return }
        let senal: Int32
        switch accion {
        case .terminar: senal = SIGTERM
        case .forzar: senal = SIGKILL
        case .suspender: senal = SIGSTOP
        case .reanudar: senal = SIGCONT
        }
        let delicado = ["WindowServer", "loginwindow", "kernel_task", "launchd", "Finder", "Dock", "SystemUIServer"].contains(p.nombre)
        if (accion == .terminar || accion == .forzar || accion == .suspender) && !ModoPrueba.activo {
            let alerta = NSAlert()
            alerta.alertStyle = delicado || p.esDelSistema ? .critical : .warning
            let verbo: String
            switch accion {
            case .terminar: verbo = a.t("Cerrar", "Quit")
            case .forzar: verbo = a.t("Forzar el cierre de", "Force quit")
            default: verbo = a.t("Suspender", "Suspend")
            }
            alerta.messageText = "\(verbo) «\(p.nombre)» (PID \(p.pid))?"
            alerta.informativeText = delicado
                ? a.t("Es una pieza de macOS: si la cierras, la pantalla puede parpadear o tu sesión puede cerrarse.",
                      "It's part of macOS: quitting it may make the screen flicker or log you out.")
                : (accion == .forzar ? a.t("Se pierde lo que no se haya guardado.", "Unsaved work will be lost.")
                                     : a.t("Puedes reanudarlo después.", "You can resume it later."))
            if accion == .terminar { alerta.informativeText = a.t("La app recibe la orden de cerrarse y puede guardar antes.", "The app is asked to quit and can save first.") }
            alerta.addButton(withTitle: verbo)
            alerta.addButton(withTitle: a.t("Cancelar", "Cancel"))
            guard alerta.runModal() == .alertFirstButtonReturn else { return }
        }
        let error = MotorActividad.senal(p.pid, senal)
        if error == EPERM {
            let guion = "kill -\(senal) \(p.pid)"
            if !Plataforma.correrComoAdmin(guion, motivo: a.t("Púlsar necesita tu contraseña para actuar sobre «\(p.nombre)».",
                                                              "Pulsar needs your password to act on “\(p.nombre)”.")) {
                return
            }
        } else if error != 0 {
            Centro.compartido.aviso = Aviso(texto: String(cString: strerror(error)), error: true)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.tomarMuestra() }
    }

    /// Prioridad: 10 = baja (en segundo plano), 0 = normal, -10 = alta (alta siempre pide contraseña).
    func cambiarPrioridad(_ p: Proceso, _ valor: Int32) {
        if MotorActividad.cambiarPrioridad(p.pid, valor) { return }
        _ = Plataforma.correrComoAdmin("renice \(valor) -p \(p.pid)",
                                      motivo: a.t("Púlsar necesita tu contraseña para cambiar la prioridad de «\(p.nombre)».",
                                                  "Pulsar needs your password to change the priority of “\(p.nombre)”."))
    }

    // MARK: - Inicio

    func cargarInicio() {
        cargandoInicio = true
        let enEjecucion = Dictionary(procesos.map { ($0.ruta, $0.pid) }, uniquingKeysWith: { a, _ in a })
        DispatchQueue.global(qos: .userInitiated).async {
            var lista = MotorInicio.listar(procesos: enEjecucion.isEmpty ? MotorActividad.rutasEnEjecucion() : enEjecucion)
            for i in lista.indices {
                if let p = lista[i].programa, p.hasPrefix("/"), FileManager.default.fileExists(atPath: p) {
                    lista[i].firma = Firmas.revisar(URL(fileURLWithPath: p))
                }
            }
            let listos = lista
            DispatchQueue.main.async {
                self.inicio = listos
                self.cargandoInicio = false
            }
        }
    }

    /// Desactiva o activa un agente; los del sistema piden contraseña. Devuelve si se hizo.
    @discardableResult
    func cambiarInicio(_ e: ElementoInicio, activar: Bool) -> Bool {
        let orden = MotorInicio.comandos(e, activar: activar)
        let hecho: Bool
        if orden.admin {
            let guion = orden.argumentos.last ?? ""
            hecho = Plataforma.correrComoAdmin(guion, motivo: a.t("Púlsar necesita tu contraseña para cambiar «\(e.etiqueta)».",
                                                                  "Pulsar needs your password to change “\(e.etiqueta)”."))
        } else {
            hecho = Comando.correr(orden.programa, orden.argumentos, salida: false).codigo == 0
        }
        cargarInicio()
        return hecho
    }
}
