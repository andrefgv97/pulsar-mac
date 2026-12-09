import Foundation

/// Un juego de reglas YARA que usa el antivirus.
struct FuenteReglas: Identifiable, Hashable {
    /// Espacio de nombres dentro de YARA: xprotect, elastic o pulsar.
    let id: String
    let nombre: String
    let version: String
    let archivos: [URL]
    var reglas: Int
    var cargada = true
}

/// Un archivo que coincidió con una regla.
struct Amenaza: Identifiable, Hashable {
    let url: URL
    let regla: String
    let fuente: String
    var tamano: Int64

    var id: String { url.path + "|" + fuente + ":" + regla }

    /// «Adload», «Atomic»…: el nombre de la familia, más legible que la regla.
    var familia: String {
        var nombre = regla
        for prefijo in ["XProtect_MACOS_", "XProtect_", "MacOS_", "Macos_", "macos_", "Pulsar_"] where nombre.hasPrefix(prefijo) {
            nombre = String(nombre.dropFirst(prefijo.count))
        }
        // Las de Elastic terminan con un identificador hexadecimal: _6cab0ec0.
        if let ultimo = nombre.split(separator: "_").last, ultimo.count == 8, ultimo.allSatisfy({ $0.isHexDigit }) {
            nombre = String(nombre.dropLast(9))
        }
        return nombre.replacingOccurrences(of: "_", with: " ")
    }

    /// EICAR y los archivos de prueba de Púlsar: inofensivos (Apple también tiene una regla para EICAR).
    var esPrueba: Bool { regla.hasPrefix("Pulsar_Prueba") || regla.uppercased().contains("EICAR") }

    /// Si la amenaza está dentro de una app, la unidad que se aísla es la app completa.
    var unidad: URL {
        let partes = url.pathComponents
        if let i = partes.firstIndex(where: { $0.lowercased().hasSuffix(".app") }) {
            return URL(fileURLWithPath: NSString.path(withComponents: Array(partes[0...i])), isDirectory: true)
        }
        return url
    }
}

/// Algo que no es un virus conocido, pero se ve raro y conviene revisar.
struct Sospecha: Identifiable, Hashable {
    enum Motivo: Hashable { case sinFirma, firmaAlterada, oculto, descargaYEjecuta, firmaLocalEnCarpetaDeUsuario }
    let url: URL
    let motivo: Motivo
    /// Qué lo arranca o dónde se vio (etiqueta del agente, nombre del proceso…).
    let origen: String
    let plist: URL?

    var id: String { url.path + "|" + origen }

    func texto(_ es: Bool) -> String {
        switch motivo {
        case .sinFirma: return es ? "Arranca solo y no tiene firma." : "Starts by itself and is unsigned."
        case .firmaAlterada: return es ? "Su firma no coincide con el contenido: lo cambiaron después de firmarlo." : "Its signature doesn't match: it was changed after signing."
        case .oculto: return es ? "Arranca solo desde una carpeta oculta." : "Starts by itself from a hidden folder."
        case .descargaYEjecuta: return es ? "Al arrancar descarga algo de internet y lo ejecuta." : "On startup it downloads something and runs it."
        case .firmaLocalEnCarpetaDeUsuario: return es ? "Arranca solo, con firma local, desde tu carpeta personal." : "Starts by itself, ad-hoc signed, from your home folder."
        }
    }
}

/// Algo que Púlsar aisló: está fuera de su lugar y sin permiso de ejecutarse.
struct Cuarentenado: Identifiable, Codable, Hashable {
    let id: String
    let rutaOriginal: String
    let nombre: String
    let regla: String
    let fecha: Date
    let tamano: Int64
    /// Permisos originales de los archivos que se podían ejecutar (ruta relativa → permisos).
    let permisos: [String: Int]
}

/// El antivirus: reglas YARA de Apple (XProtect, ya en tu Mac), de Elastic y de Púlsar, con el programa yara que va
/// dentro de la app. Nada se descarga ni se envía: las reglas de Apple las actualiza macOS; las demás, cada versión
/// de Púlsar.
enum MotorAntivirus {
    // MARK: - Reglas

    static var yara: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/yara") }
    static var yarac: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/yarac") }
    static var carpetaReglas: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Reglas", isDirectory: true) }
    static var carpetaDatos: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? Rutas.biblioteca("Application Support")
        return base.appendingPathComponent("Púlsar", isDirectory: true)
    }

    static var motorDisponible: Bool {
        FileManager.default.isExecutableFile(atPath: yara.path) && FileManager.default.isExecutableFile(atPath: yarac.path)
    }

    /// Dónde guarda macOS las reglas de XProtect (la primera es la que usa macOS 15 o más nuevo, si se puede leer).
    static let rutasXProtect = [
        "/private/var/protected/xprotect/XProtect.bundle",
        "/Library/Apple/System/Library/CoreServices/XProtect.bundle",
    ]

    static func fuentes() -> [FuenteReglas] {
        var lista: [FuenteReglas] = []
        // XProtect de Apple: la copia legible con la versión más alta.
        var mejor: (URL, String)?
        for ruta in rutasXProtect {
            let reglas = URL(fileURLWithPath: ruta).appendingPathComponent("Contents/Resources/XProtect.yara")
            guard FileManager.default.isReadableFile(atPath: reglas.path) else { continue }
            let version = versionDe(URL(fileURLWithPath: ruta).appendingPathComponent("Contents/Info.plist"))
            if mejor == nil || version.compare(mejor!.1, options: .numeric) == .orderedDescending {
                mejor = (reglas, version)
            }
        }
        if let elegida = mejor {
            let (reglas, version) = elegida
            lista.append(FuenteReglas(id: "xprotect", nombre: "Apple XProtect", version: version, archivos: [reglas],
                                      reglas: contarReglas([reglas])))
        }
        let elastic = Rutas.contenido(carpetaReglas.appendingPathComponent("elastic", isDirectory: true))
            .filter { $0.pathExtension == "yar" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if !elastic.isEmpty {
            lista.append(FuenteReglas(id: "elastic", nombre: "Elastic", version: "8 dic 2026", archivos: elastic,
                                      reglas: contarReglas(elastic)))
        }
        let propias = carpetaReglas.appendingPathComponent("pulsar.yar")
        if Rutas.existe(propias) {
            lista.append(FuenteReglas(id: "pulsar", nombre: "Púlsar", version: Actualizador.versionActual, archivos: [propias],
                                      reglas: contarReglas([propias])))
        }
        return lista
    }

    private static func versionDe(_ plist: URL) -> String {
        guard let datos = try? Data(contentsOf: plist),
              let lista = try? PropertyListSerialization.propertyList(from: datos, options: [], format: nil) as? [String: Any] else {
            return "?"
        }
        return (lista["CFBundleShortVersionString"] as? String) ?? (lista["CFBundleVersion"] as? String) ?? "?"
    }

    static func contarReglas(_ archivos: [URL]) -> Int {
        var total = 0
        for archivo in archivos {
            guard let texto = try? String(contentsOf: archivo, encoding: .utf8) else { continue }
            for linea in texto.split(separator: "\n") {
                let palabras = linea.split(whereSeparator: { $0 == " " || $0 == "\t" })
                guard let i = palabras.firstIndex(of: "rule") else { continue }
                // «rule Nombre», «private rule Nombre» o «global rule Nombre» al inicio de la línea.
                if palabras[..<i].allSatisfy({ $0 == "private" || $0 == "global" }) && i + 1 < palabras.count {
                    total += 1
                }
            }
        }
        return total
    }

    /// Compila todas las reglas en un solo archivo. Si las de XProtect no compilan (Apple usa algo que este YARA no
    /// conoce), sigue sin ellas y lo avisa.
    static func compilar(_ fuentes: [FuenteReglas]) -> (archivo: URL?, fuentes: [FuenteReglas], error: String?) {
        guard motorDisponible else { return (nil, fuentes.map { var f = $0; f.cargada = false; return f }, "sin-motor") }
        try? FileManager.default.createDirectory(at: carpetaDatos, withIntermediateDirectories: true)
        let firma = fuentes.map { "\($0.id)-\($0.version)-\($0.reglas)" }.joined(separator: "_")
        let destino = carpetaDatos.appendingPathComponent("reglas-\(Formato.huella(firma))-\(Actualizador.versionActual).yarc")
        // Se borran las compilaciones viejas.
        for viejo in Rutas.contenido(carpetaDatos) where viejo.pathExtension == "yarc" && viejo != destino {
            try? FileManager.default.removeItem(at: viejo)
        }
        var usadas = fuentes
        var error: String?
        for intento in 0..<2 {
            let argumentos = ["--no-warnings"] + usadas.filter { $0.cargada }.flatMap { f in f.archivos.map { "\(f.id):\($0.path)" } } + [destino.path]
            let resultado = Comando.correrConError(yarac.path, argumentos)
            if resultado.codigo == 0 {
                return (destino, usadas, error)
            }
            error = resultado.error.split(separator: "\n").first.map(String.init) ?? "yarac \(resultado.codigo)"
            if intento == 0, let i = usadas.firstIndex(where: { $0.id == "xprotect" }) {
                usadas[i].cargada = false
            } else {
                break
            }
        }
        return (nil, usadas.map { var f = $0; f.cargada = false; return f }, error)
    }

    // MARK: - Qué revisar

    /// Extensiones que no llevan código ejecutable: no vale la pena pasarlas por las reglas.
    static let extensionesInertes: Set<String> = [
        "jpg", "jpeg", "png", "gif", "heic", "heif", "tiff", "tif", "bmp", "webp", "raw", "cr2", "nef", "arw", "dng", "psd",
        "mov", "mp4", "m4v", "avi", "mkv", "webm", "mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "ogg", "caf",
        "ttf", "otf", "woff", "woff2", "car", "nib", "strings", "lproj", "icns", "svg", "pdf", "txt", "md", "csv",
        "logicx", "band", "exs", "sf2", "nki", "ncw",
    ]
    static let tamanoMaximo: Int64 = 150 * 1_048_576

    /// Lugares donde suele esconderse el malware de Mac: descargas, escritorio, carpetas compartidas y temporales,
    /// programas que arrancan solos, apps instaladas y lo que está corriendo.
    static func objetivosRapidos(procesos: [String]) -> [URL] {
        var lista: [URL] = [
            Rutas.enInicio("Downloads"), Rutas.enInicio("Desktop"),
            URL(fileURLWithPath: "/Users/Shared", isDirectory: true), URL(fileURLWithPath: "/private/tmp", isDirectory: true),
            Rutas.biblioteca("LaunchAgents"), URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true),
            URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true),
        ]
        for e in MotorInicio.listar() {
            if let p = e.programa, p.hasPrefix("/") { lista.append(URL(fileURLWithPath: p)) }
        }
        // El ejecutable principal de cada app (no toda la app: eso lo hace el análisis completo).
        for carpeta in [URL(fileURLWithPath: "/Applications", isDirectory: true), Rutas.enInicio("Applications")] {
            for app in MotorApps.buscarApps(en: carpeta, profundidad: 2) {
                lista += Rutas.contenido(app.appendingPathComponent("Contents/MacOS", isDirectory: true))
            }
        }
        lista += procesos.filter { $0.hasPrefix("/") && !$0.hasPrefix("/System/") && !$0.hasPrefix("/usr/") }.map { URL(fileURLWithPath: $0) }
        return lista
    }

    static func objetivosCompletos() -> [URL] {
        [Rutas.inicio, URL(fileURLWithPath: "/Applications", isDirectory: true),
         URL(fileURLWithPath: "/Library/Application Support", isDirectory: true),
         URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true), URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true),
         URL(fileURLWithPath: "/Users/Shared", isDirectory: true), URL(fileURLWithPath: "/private/tmp", isDirectory: true)]
    }

    /// Convierte carpetas y archivos en la lista de archivos a revisar.
    static func archivos(de objetivos: [URL], progreso: Progreso, cuerpo: (URL) -> Void) {
        let omitir: [String] = [Rutas.biblioteca("CloudStorage").path, Rutas.biblioteca("Mobile Documents").path,
                                carpetaDatos.path, Rutas.enInicio(".Trash").path, Rutas.biblioteca("Caches").path]
        var vistos = Set<String>()
        for objetivo in objetivos {
            if progreso.cancelado { return }
            guard let v = Medidor.valores(objetivo), v.isSymbolicLink != true else { continue }
            if v.isDirectory != true {
                if vistos.insert(objetivo.path).inserted, revisable(objetivo, v) { cuerpo(objetivo) }
                continue
            }
            guard let recorrido = FileManager.default.enumerator(at: objetivo, includingPropertiesForKeys: Medidor.claves,
                                                                 options: [], errorHandler: { _, _ in true }) else { continue }
            for case let url as URL in recorrido {
                if progreso.cancelado { return }
                guard let hv = Medidor.valores(url) else { continue }
                if hv.isSymbolicLink == true { continue }
                if hv.isDirectory == true {
                    let ruta = url.path
                    if omitir.contains(where: { ruta == $0 }) || MotorArchivos.bibliotecasProtegidas.contains(url.pathExtension.lowercased())
                        || hv.isVolume == true || url.lastPathComponent == "node_modules" {
                        recorrido.skipDescendants()
                    }
                    continue
                }
                if vistos.insert(url.path).inserted, revisable(url, hv) { cuerpo(url) }
            }
        }
    }

    private static func revisable(_ url: URL, _ v: URLResourceValues) -> Bool {
        if extensionesInertes.contains(url.pathExtension.lowercased()) { return false }
        let bytes = Int64(v.fileSize ?? 0)
        if bytes == 0 || bytes > tamanoMaximo { return false }
        // Archivos de la nube que no están descargados: leerlos los bajaría.
        var info = stat()
        if lstat(url.path, &info) == 0, info.st_flags & 0x4000_0000 != 0 { return false }  // SF_DATALESS
        return true
    }

    // MARK: - Analizar

    /// Pasa los archivos por las reglas en tandas de 300, con varios hilos.
    static func analizar(_ objetivos: [URL], reglas: URL, progreso: Progreso) -> [Amenaza] {
        var amenazas: [Amenaza] = []
        var tanda: [URL] = []
        let lista = FileManager.default.temporaryDirectory.appendingPathComponent("pulsar-lista-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: lista) }
        let hilos = max(2, ProcessInfo.processInfo.activeProcessorCount)
        func revisarTanda() {
            guard !tanda.isEmpty else { return }
            try? tanda.map { $0.path }.joined(separator: "\n").write(to: lista, atomically: true, encoding: .utf8)
            let salida = Comando.correr(yara.path, ["--compiled-rules", "--print-namespace", "--no-warnings", "--no-follow-symlinks",
                                                    "--fast-scan", "--threads=\(hilos)", "--timeout=20",
                                                    "--skip-larger=\(tamanoMaximo)", "--scan-list", reglas.path, lista.path])
            amenazas += leerCoincidencias(salida.texto)
            progreso.avanzar(tanda.count, ruta: tanda.last?.deletingLastPathComponent().path)
            tanda.removeAll(keepingCapacity: true)
        }
        archivos(de: objetivos, progreso: progreso) { url in
            tanda.append(url)
            if tanda.count >= 300 { revisarTanda() }
        }
        if !progreso.cancelado { revisarTanda() }
        var vistas = Set<String>()
        return amenazas.filter { vistas.insert($0.id).inserted }
    }

    /// «espacio:Regla /ruta/al/archivo» por cada coincidencia.
    static func leerCoincidencias(_ texto: String) -> [Amenaza] {
        var resultado: [Amenaza] = []
        for linea in texto.split(separator: "\n") {
            guard let espacio = linea.firstIndex(of: " ") else { continue }
            let nombre = linea[..<espacio]
            let ruta = String(linea[linea.index(after: espacio)...])
            guard ruta.hasPrefix("/") else { continue }
            let partes = nombre.split(separator: ":", maxSplits: 1)
            let fuente = partes.count == 2 ? String(partes[0]) : "?"
            let regla = String(partes.last ?? nombre)
            let url = URL(fileURLWithPath: ruta)
            resultado.append(Amenaza(url: url, regla: regla, fuente: fuente, tamano: Medidor.tamano(url)))
        }
        return resultado
    }

    // MARK: - Revisión de lo que arranca solo y de lo que está corriendo

    static let carpetasDeHomebrew = ["/opt/homebrew/", "/usr/local/Cellar/", "/usr/local/opt/", "/usr/local/bin/", "/usr/local/Homebrew/"]

    static func revisarInicio(_ elementos: [ElementoInicio]) -> [Sospecha] {
        var resultado: [Sospecha] = []
        for e in elementos {
            let comando = e.argumentos.joined(separator: " ").lowercased()
            let descarga = (comando.contains("curl ") || comando.contains("wget ")) &&
                (comando.contains("| sh") || comando.contains("|sh") || comando.contains("| bash") || comando.contains("base64") || comando.contains("chmod +x"))
            if descarga, let p = e.programa {
                resultado.append(Sospecha(url: URL(fileURLWithPath: p), motivo: .descargaYEjecuta, origen: e.etiqueta, plist: e.plist))
                continue
            }
            guard let programa = e.programa, programa.hasPrefix("/"), FileManager.default.fileExists(atPath: programa) else { continue }
            if let s = evaluar(URL(fileURLWithPath: programa), origen: e.etiqueta, plist: e.plist) {
                resultado.append(s)
            }
        }
        return resultado
    }

    /// Lo que corre desde carpetas temporales o de usuario sin una firma confiable.
    static func revisarProcesos(_ rutas: [String: String]) -> [Sospecha] {
        var resultado: [Sospecha] = []
        let lugares = [Rutas.inicio.path + "/", "/Users/Shared/", "/private/tmp/", "/tmp/", "/private/var/folders/"]
        for (ruta, nombre) in rutas where lugares.contains(where: { ruta.hasPrefix($0) }) {
            // Las apps de ~/Applications con firma de desarrollador están bien; solo se evalúa lo dudoso.
            if let s = evaluar(URL(fileURLWithPath: ruta), origen: nombre, plist: nil, soloGraves: true) {
                resultado.append(s)
            }
        }
        return resultado
    }

    private static func evaluar(_ url: URL, origen: String, plist: URL?, soloGraves: Bool = false) -> Sospecha? {
        let ruta = url.path
        if carpetasDeHomebrew.contains(where: { ruta.hasPrefix($0) }) || ruta.hasPrefix(Bundle.main.bundlePath) { return nil }
        let enUsuario = ruta.hasPrefix(Rutas.inicio.path + "/") || ruta.hasPrefix("/Users/Shared/") || ruta.hasPrefix("/private/tmp/")
            || ruta.hasPrefix("/tmp/") || ruta.hasPrefix("/private/var/folders/")
        let oculto = url.pathComponents.dropLast().contains { $0.hasPrefix(".") && $0 != "." } || url.lastPathComponent.hasPrefix(".")
        let firma = Firmas.revisar(url)
        switch firma {
        case .invalida:
            return Sospecha(url: url, motivo: .firmaAlterada, origen: origen, plist: plist)
        case .sinFirma where enUsuario || !soloGraves:
            // Los guiones (sh, python…) no se firman: solo cuentan si están en carpetas de usuario.
            if !enUsuario && esGuion(url) { return nil }
            return Sospecha(url: url, motivo: oculto ? .oculto : .sinFirma, origen: origen, plist: plist)
        case .adHoc where enUsuario:
            return Sospecha(url: url, motivo: oculto ? .oculto : .firmaLocalEnCarpetaDeUsuario, origen: origen, plist: plist)
        default:
            if oculto && enUsuario && !firma.esConfiable {
                return Sospecha(url: url, motivo: .oculto, origen: origen, plist: plist)
            }
            return nil
        }
    }

    private static func esGuion(_ url: URL) -> Bool {
        guard let archivo = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? archivo.close() }
        let inicio = (try? archivo.read(upToCount: 2)) ?? Data()
        return inicio == Data("#!".utf8)
    }

    // MARK: - Cuarentena

    static var carpetaCuarentena: URL { carpetaDatos.appendingPathComponent("Cuarentena", isDirectory: true) }

    static func cuarentena() -> [Cuarentenado] {
        Rutas.contenido(carpetaCuarentena).compactMap { carpeta in
            guard let datos = try? Data(contentsOf: carpeta.appendingPathComponent("info.json")) else { return nil }
            return try? decodificador.decode(Cuarentenado.self, from: datos)
        }
        .sorted { $0.fecha > $1.fecha }
    }

    private static let decodificador: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private static let codificador: JSONEncoder = {
        let c = JSONEncoder()
        c.dateEncodingStrategy = .iso8601
        c.outputFormatting = [.prettyPrinted, .sortedKeys]
        return c
    }()

    /// Mueve la amenaza (o la app que la contiene) a la cuarentena y le quita el permiso de ejecutarse.
    static func aislar(_ amenaza: Amenaza) throws -> Cuarentenado {
        let origen = amenaza.unidad
        let id = UUID().uuidString
        let carpeta = carpetaCuarentena.appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let destino = carpeta.appendingPathComponent(origen.lastPathComponent)
        let tamano = Medidor.tamano(origen)
        do {
            try FileManager.default.moveItem(at: origen, to: destino)
        } catch {
            try? FileManager.default.removeItem(at: carpeta)
            throw error
        }
        var permisos: [String: Int] = [:]
        quitarEjecucion(destino, base: destino, guardando: &permisos)
        let registro = Cuarentenado(id: id, rutaOriginal: origen.path, nombre: origen.lastPathComponent,
                                    regla: amenaza.fuente + ":" + amenaza.regla, fecha: Date(), tamano: tamano, permisos: permisos)
        try codificador.encode(registro).write(to: carpeta.appendingPathComponent("info.json"))
        return registro
    }

    private static func quitarEjecucion(_ url: URL, base: URL, guardando permisos: inout [String: Int]) {
        let fm = FileManager.default
        var esCarpeta: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &esCarpeta) else { return }
        if esCarpeta.boolValue {
            for hijo in (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [] {
                quitarEjecucion(hijo, base: base, guardando: &permisos)
            }
            return
        }
        guard let actuales = (try? fm.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int, actuales & 0o111 != 0 else { return }
        let relativa = String(url.path.dropFirst(base.path.count))
        permisos[relativa] = actuales
        try? fm.setAttributes([.posixPermissions: actuales & ~0o111], ofItemAtPath: url.path)
    }

    /// Lo regresa a su lugar con sus permisos de antes.
    static func restaurar(_ c: Cuarentenado) throws {
        let carpeta = carpetaCuarentena.appendingPathComponent(c.id, isDirectory: true)
        let guardado = carpeta.appendingPathComponent(c.nombre)
        let original = URL(fileURLWithPath: c.rutaOriginal)
        if Rutas.existe(original) {
            throw NSError(domain: "Pulsar", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ya existe un archivo en \(c.rutaOriginal)."])
        }
        try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        for (relativa, permisos) in c.permisos {
            try? FileManager.default.setAttributes([.posixPermissions: permisos], ofItemAtPath: guardado.path + relativa)
        }
        try FileManager.default.moveItem(at: guardado, to: original)
        try? FileManager.default.removeItem(at: carpeta)
    }

    /// Lo borra para siempre.
    static func eliminar(_ c: Cuarentenado) throws {
        try FileManager.default.removeItem(at: carpetaCuarentena.appendingPathComponent(c.id, isDirectory: true))
    }
}
