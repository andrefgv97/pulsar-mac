import Foundation

/// Las secciones de la app, en el orden de la barra lateral.
enum Seccion: String, CaseIterable, Identifiable {
    case resumen, mapa, basura, desinstalar, restos, grandes, duplicados, dormidas, antivirus, actividad

    var id: String { rawValue }

    func titulo(_ es: Bool) -> String {
        switch self {
        case .resumen: return es ? "Resumen" : "Overview"
        case .mapa: return es ? "Mapa del disco" : "Disk map"
        case .basura: return es ? "Basura" : "Junk"
        case .desinstalar: return es ? "Desinstalador" : "Uninstaller"
        case .restos: return es ? "Restos de apps" : "App leftovers"
        case .grandes: return es ? "Grandes y viejos" : "Large & old"
        case .duplicados: return es ? "Duplicados" : "Duplicates"
        case .dormidas: return es ? "Apps dormidas" : "Sleeping apps"
        case .antivirus: return "Antivirus"
        case .actividad: return es ? "Administrador de tareas" : "Task manager"
        }
    }

    /// Las que escanean y limpian; las otras dos son herramientas en vivo.
    var esDeLimpieza: Bool { self != .antivirus && self != .actividad && self != .resumen }

    var simbolo: String {
        switch self {
        case .resumen: return "circle.hexagongrid.circle"
        case .mapa: return "square.grid.3x3.square"
        case .basura: return "sparkles"
        case .desinstalar: return "xmark.app"
        case .restos: return "puzzlepiece.extension"
        case .grandes: return "archivebox"
        case .duplicados: return "plus.square.on.square"
        case .dormidas: return "moon.zzz"
        case .antivirus: return "shield.lefthalf.filled"
        case .actividad: return "waveform.path.ecg.rectangle"
        }
    }
}

/// Qué pasa con un elemento al limpiarlo. Casi todo va a la Papelera, para poder recuperarlo.
enum Accion: Hashable {
    case papelera
    /// Un simulador de Xcode que ya no sirve: se borra con `xcrun simctl delete <udid>`.
    case simulador(String)
}

/// Avisos que acompañan a un elemento en la lista.
enum Nota: Hashable {
    case enUso              // la app dueña está abierta
    case mismoFabricante    // otra app instalada es del mismo fabricante
    case necesitaAdmin      // está en /Library: macOS pedirá tu contraseña
    case clon               // clon APFS del original: borrarlo no libera espacio
    case original           // la copia que se conserva
    case seVuelveADescargar // se vuelve a bajar cuando haga falta (símbolos, modelos)
    case guardar            // conviene revisarlo antes (archivos de Xcode, respaldos)
    case agenteSinPrograma  // agente de inicio cuyo programa ya no existe
    case grande
    case viejo
}

/// Un archivo o carpeta que se puede mandar a la Papelera.
struct Elemento: Identifiable, Hashable {
    let id: String
    let url: URL
    var nombre: String
    var tamano: Int64
    var fecha: Date?
    var notas: [Nota] = []
    var marcadoPorOmision: Bool = true
    var accion: Accion = .papelera

    init(url: URL, nombre: String? = nil, tamano: Int64, fecha: Date? = nil, notas: [Nota] = [],
         marcado: Bool = true, accion: Accion = .papelera) {
        if case .simulador(let udid) = accion {
            id = "sim:" + udid
        } else {
            id = url.path
        }
        self.url = url
        self.nombre = nombre ?? url.lastPathComponent
        self.tamano = tamano
        self.fecha = fecha
        self.notas = notas
        self.marcadoPorOmision = marcado
        self.accion = accion
    }

    /// La ruta corta, con ~ en lugar de la carpeta personal.
    var rutaCorta: String {
        let inicio = Rutas.inicio.path
        let ruta = url.path
        if ruta.hasPrefix(inicio) {
            return "~" + ruta.dropFirst(inicio.count)
        }
        return ruta
    }
}

/// Las familias de basura que encuentra Púlsar.
enum CategoriaBasura: String, CaseIterable, Identifiable {
    case caches, registros, xcode, desarrollo, navegadores, instaladores, respaldos

    var id: String { rawValue }

    func titulo(_ es: Bool) -> String {
        switch self {
        case .caches: return es ? "Cachés de apps" : "App caches"
        case .registros: return es ? "Registros" : "Logs"
        case .xcode: return "Xcode"
        case .desarrollo: return es ? "Herramientas de programación" : "Developer tools"
        case .navegadores: return es ? "Navegadores" : "Browsers"
        case .instaladores: return es ? "Instaladores descargados" : "Downloaded installers"
        case .respaldos: return es ? "Respaldos y actualizaciones de iPhone" : "iPhone backups & updates"
        }
    }

    func descripcion(_ es: Bool) -> String {
        switch self {
        case .caches:
            return es ? "Copias temporales que cada app vuelve a crear cuando las necesita."
                      : "Temporary copies each app rebuilds when it needs them."
        case .registros:
            return es ? "Bitácoras de apps e informes de fallos viejos."
                      : "App logs and old crash reports."
        case .xcode:
            return es ? "DerivedData, símbolos de dispositivos, cachés y simuladores que ya no sirven."
                      : "DerivedData, device symbols, caches and simulators that no longer work."
        case .desarrollo:
            return es ? "Cachés de Homebrew, npm, pip, Gradle, Cargo y similares."
                      : "Homebrew, npm, pip, Gradle, Cargo and similar caches."
        case .navegadores:
            return es ? "Caché de Chrome, Firefox, Brave, Edge y otros. Ciérralos antes de limpiar."
                      : "Chrome, Firefox, Brave, Edge and other caches. Quit them before cleaning."
        case .instaladores:
            return es ? "Archivos .dmg, .pkg y .xip en Descargas con más de 3 días."
                      : ".dmg, .pkg and .xip files in Downloads older than 3 days."
        case .respaldos:
            return es ? "Actualizaciones de iOS ya descargadas y respaldos locales (revísalos antes)."
                      : "Downloaded iOS updates and local backups (check them first)."
        }
    }

    var simbolo: String {
        switch self {
        case .caches: return "tray.full"
        case .registros: return "doc.text"
        case .xcode: return "hammer"
        case .desarrollo: return "terminal"
        case .navegadores: return "globe"
        case .instaladores: return "shippingbox"
        case .respaldos: return "iphone"
        }
    }
}

struct GrupoBasura: Identifiable {
    let categoria: CategoriaBasura
    var elementos: [Elemento]

    var id: String { categoria.rawValue }
    var total: Int64 { elementos.reduce(0) { $0 + $1.tamano } }
}

/// Una app instalada.
struct AppInstalada: Identifiable, Hashable {
    let url: URL
    let nombre: String
    let bundleID: String
    let version: String
    var tamano: Int64?
    var ultimoUso: Date?
    var agregada: Date?
    var deTienda: Bool

    var id: String { url.path }

    /// Días desde que se usó por última vez; si nunca se abrió, desde que llegó a la Mac.
    func diasSinUso(_ ahora: Date = Date()) -> Int? {
        guard let referencia = ultimoUso ?? agregada else { return nil }
        return max(0, Int(ahora.timeIntervalSince(referencia) / 86_400))
    }
}

/// Un grupo de archivos con el mismo contenido.
struct GrupoDuplicados: Identifiable {
    let id: String
    let tamano: Int64
    var archivos: [Elemento]

    /// Lo que se libera si se borran todas las copias menos el original (los clones no cuentan).
    var recuperable: Int64 {
        archivos.filter { !$0.notas.contains(.original) && !$0.notas.contains(.clon) }
            .reduce(0) { $0 + $1.tamano }
    }
}

/// Una carpeta o archivo del mapa del disco.
final class Nodo: Identifiable {
    enum Tipo { case carpeta, archivo, paquete, sueltos }

    let url: URL
    let nombre: String
    let tipo: Tipo
    var tamano: Int64 = 0
    var hijos: [Nodo] = []
    var sinAcceso = false
    var cantidadSueltos = 0
    weak var padre: Nodo?

    var id: String { tipo == .sueltos ? url.path + "/·sueltos" : url.path }
    var esNavegable: Bool { tipo == .carpeta && !hijos.isEmpty }

    init(url: URL, nombre: String, tipo: Tipo) {
        self.url = url
        self.nombre = nombre
        self.tipo = tipo
    }
}

/// Espacio del disco de arranque.
struct InfoDisco: Equatable {
    var total: Int64 = 0
    /// Lo que macOS considera disponible (incluye lo que puede purgar solo).
    var disponible: Int64 = 0
    /// Libre de verdad, sin contar lo purgable.
    var libre: Int64 = 0

    var usado: Int64 { max(0, total - disponible) }
    var purgable: Int64 { max(0, disponible - libre) }
    var fraccionUsada: Double { total > 0 ? Double(usado) / Double(total) : 0 }

    static func leer() -> InfoDisco {
        let raiz = URL(fileURLWithPath: "/")
        var info = InfoDisco()
        #if os(macOS)
        if let valores = try? raiz.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                            .volumeAvailableCapacityForImportantUsageKey,
                                                            .volumeAvailableCapacityKey]) {
            info.total = Int64(valores.volumeTotalCapacity ?? 0)
            info.libre = Int64(valores.volumeAvailableCapacity ?? 0)
            info.disponible = valores.volumeAvailableCapacityForImportantUsage ?? info.libre
        }
        #else
        if let valores = try? raiz.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]) {
            info.total = Int64(valores.volumeTotalCapacity ?? 0)
            info.libre = Int64(valores.volumeAvailableCapacity ?? 0)
            info.disponible = info.libre
        }
        #endif
        return info
    }
}
