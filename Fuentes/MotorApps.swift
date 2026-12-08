import Foundation

/// Apps instaladas, lo que dejan regado en ~/Library y los restos de apps que ya se borraron.
enum MotorApps {
    /// Dónde dejan sus cosas las apps, en tu carpeta y en la del sistema.
    static let carpetasUsuario = [
        "Application Support", "Caches", "Preferences", "Preferences/ByHost", "Containers", "Group Containers",
        "Saved Application State", "Logs", "HTTPStorages", "WebKit", "Cookies", "LaunchAgents", "Application Scripts",
    ]
    static let carpetasSistema = [
        "/Library/Application Support", "/Library/Caches", "/Library/Preferences", "/Library/LaunchAgents",
        "/Library/LaunchDaemons", "/Library/PrivilegedHelperTools", "/Library/Logs",
    ]

    // MARK: - Apps instaladas

    /// Las apps de /Applications y ~/Applications (también dentro de subcarpetas), sin las de Apple.
    static func listar(progreso: Progreso) -> [AppInstalada] {
        var vistas = Set<String>()
        var apps: [AppInstalada] = []
        for raiz in [URL(fileURLWithPath: "/Applications", isDirectory: true), Rutas.enInicio("Applications")] {
            for url in buscarApps(en: raiz, profundidad: 2) {
                if progreso.cancelado { return apps }
                progreso.avanzar(ruta: url.path)
                guard let info = leerInfo(url), !vistas.contains(url.path) else { continue }
                vistas.insert(url.path)
                let id = info.bundleID.lowercased()
                if id.hasPrefix("com.apple.") || id.hasPrefix("com.andromedaphantom.pulsar") { continue }
                let deTienda = Rutas.existe(url.appendingPathComponent("Contents/_MASReceipt/receipt"))
                apps.append(AppInstalada(url: url, nombre: info.nombre, bundleID: info.bundleID, version: info.version,
                                         tamano: nil, ultimoUso: Plataforma.ultimoUso(url),
                                         agregada: Plataforma.fechaAgregada(url), deTienda: deTienda))
            }
        }
        return apps.sorted { $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending }
    }

    static func buscarApps(en carpeta: URL, profundidad: Int) -> [URL] {
        var resultado: [URL] = []
        for url in Rutas.contenido(carpeta, ocultos: false) {
            if url.pathExtension.lowercased() == "app" {
                resultado.append(url)
            } else if profundidad > 1, Medidor.valores(url)?.isDirectory == true, Medidor.valores(url)?.isSymbolicLink != true {
                resultado += buscarApps(en: url, profundidad: profundidad - 1)
            }
        }
        return resultado
    }

    static func leerInfo(_ app: URL) -> (nombre: String, bundleID: String, version: String)? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let datos = try? Data(contentsOf: plist),
              let lista = try? PropertyListSerialization.propertyList(from: datos, options: [], format: nil) as? [String: Any],
              let id = lista["CFBundleIdentifier"] as? String, !id.isEmpty else { return nil }
        let nombre = FileManager.default.displayName(atPath: app.path)
            .replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
        let version = (lista["CFBundleShortVersionString"] as? String) ?? (lista["CFBundleVersion"] as? String) ?? ""
        return (nombre, id, version)
    }

    // MARK: - Restos de una app instalada

    /// Lo que la app dejó en las carpetas de Library. Lo que coincide con su identificador va marcado;
    /// lo que solo coincide con el nombre, también, pero con su nombre a la vista para revisarlo.
    static func restos(de app: AppInstalada) -> [Elemento] {
        let id = app.bundleID.lowercased()
        let nombre = app.nombre.lowercased()
        var resultado: [Elemento] = []
        var vistos = Set<String>()
        let raices = carpetasUsuario.map { Rutas.biblioteca($0) } + carpetasSistema.map { URL(fileURLWithPath: $0, isDirectory: true) }
        for raiz in raices {
            let delSistema = !raiz.path.hasPrefix(Rutas.inicio.path)
            for url in Rutas.contenido(raiz) {
                let n = nombreLimpio(url).lowercased()
                let porID = coincideID(n, id)
                let porNombre = nombre.count >= 4 && n == nombre
                guard porID || porNombre, !vistos.contains(url.path) else { continue }
                vistos.insert(url.path)
                let bytes = Medidor.tamano(url)
                let fecha = Medidor.valores(url).flatMap { Medidor.ultimaActividad($0) }
                resultado.append(Elemento(url: url, tamano: bytes, fecha: fecha,
                                          notas: delSistema ? [.necesitaAdmin] : []))
            }
        }
        return resultado.sorted { $0.tamano > $1.tamano }
    }

    /// El nombre sin las extensiones que ponen las apps (.plist, .savedState, .binarycookies…)
    /// ni el prefijo de equipo de los Group Containers (ABCDE12345.com.empresa.app).
    static func nombreLimpio(_ url: URL) -> String {
        var n = url.lastPathComponent
        for ext in [".plist", ".savedState", ".binarycookies", ".log"] where n.lowercased().hasSuffix(ext.lowercased()) {
            n = String(n.dropLast(ext.count))
        }
        let partes = n.split(separator: ".", maxSplits: 1).map(String.init)
        if partes.count == 2, partes[0].count == 10, partes[0].allSatisfy({ $0.isUppercase || $0.isNumber }) {
            n = partes[1]
        }
        for prefijo in ["group.", "groups."] where n.lowercased().hasPrefix(prefijo) {
            n = String(n.dropFirst(prefijo.count))
        }
        return n
    }

    private static func coincideID(_ nombre: String, _ id: String) -> Bool {
        nombre == id || nombre.hasPrefix(id + ".") || nombre.hasSuffix("." + id)
    }

    // MARK: - Restos de apps que ya no están

    /// Identificadores de todas las apps que hay en la Mac (las que encuentra Spotlight y las de las carpetas de apps).
    static func identificadoresInstalados() -> Set<String> {
        var ids = Set<String>()
        var rutas = Set<String>()
        let spotlight = Comando.correr("/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"])
        for linea in spotlight.texto.split(separator: "\n") {
            rutas.insert(String(linea))
        }
        let carpetas = ["/Applications", "/System/Applications", "/System/Library/CoreServices",
                        Rutas.enInicio("Applications").path, "/Library/Application Support"]
        for carpeta in carpetas {
            for url in buscarApps(en: URL(fileURLWithPath: carpeta, isDirectory: true), profundidad: 3) {
                rutas.insert(url.path)
            }
        }
        for ruta in rutas {
            if let info = leerInfo(URL(fileURLWithPath: ruta, isDirectory: true)) {
                ids.insert(info.bundleID.lowercased())
            }
        }
        return ids
    }

    /// ¿El nombre parece un identificador de app (com.empresa.app)?
    static func pareceIdentificador(_ n: String) -> Bool {
        let partes = n.split(separator: ".", omittingEmptySubsequences: false)
        guard partes.count >= 3, partes.allSatisfy({ !$0.isEmpty }) else { return false }
        let permitido = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return n.unicodeScalars.allSatisfy { permitido.contains($0) || $0 == "." }
            && partes[0].count <= 8 && !partes[0].allSatisfy({ $0.isNumber })
    }

    /// Lo de Apple (incluida Atajos, que viene de Workflow: is.workflow.*) y lo de la propia app no se toca.
    static func esDeApple(_ id: String) -> Bool {
        id.hasPrefix("com.apple.") || id.contains(".com.apple.") || id.hasPrefix("apple.") || id.hasPrefix("is.workflow.")
            || id.hasPrefix("systemgroup.") || id.hasPrefix("group.com.apple") || id.hasPrefix("com.andromedaphantom.pulsar")
    }

    /// Carpetas y preferencias en ~/Library de apps que ya no están en la Mac, y agentes de inicio sin programa.
    static func huerfanos(progreso: Progreso) -> [Elemento] {
        progreso.fase("apps")
        let instalados = identificadoresInstalados()
        let fabricantes = Set(instalados.map { fabricante($0) })
        func instalada(_ id: String) -> Bool {
            if instalados.contains(id) { return true }
            for otro in instalados where id.hasPrefix(otro + ".") || otro.hasPrefix(id + ".") {
                return true
            }
            return Plataforma.estaRegistrada(id)
        }
        var resultado: [Elemento] = []
        var vistos = Set<String>()
        progreso.fase("restos")
        for carpeta in carpetasUsuario where carpeta != "LaunchAgents" {
            for url in Rutas.contenido(Rutas.biblioteca(carpeta)) {
                if progreso.cancelado { return resultado }
                progreso.avanzar(ruta: url.path)
                let id = nombreLimpio(url).lowercased()
                guard pareceIdentificador(id), !esDeApple(id), !instalada(id), !vistos.contains(url.path) else { continue }
                vistos.insert(url.path)
                let bytes = Medidor.tamano(url)
                let fecha = Medidor.valores(url).flatMap { Medidor.ultimaActividad($0) }
                let compartido = fabricantes.contains(fabricante(id))
                resultado.append(Elemento(url: url, tamano: bytes, fecha: fecha,
                                          notas: compartido ? [.mismoFabricante] : [], marcado: !compartido))
            }
        }
        // Agentes de inicio cuyo programa ya no existe: se cargan en cada arranque para nada.
        for url in Rutas.contenido(Rutas.biblioteca("LaunchAgents")) where url.pathExtension == "plist" {
            let id = nombreLimpio(url).lowercased()
            if esDeApple(id) { continue }
            guard let programa = programaDeAgente(url), !Rutas.existe(URL(fileURLWithPath: programa)) else { continue }
            let bytes = Medidor.tamano(url)
            resultado.append(Elemento(url: url, tamano: bytes, fecha: Medidor.valores(url).flatMap { Medidor.ultimaActividad($0) },
                                      notas: [.agenteSinPrograma]))
        }
        return resultado.sorted { $0.tamano > $1.tamano }
    }

    /// «com.empresa» de «com.empresa.app».
    static func fabricante(_ id: String) -> String {
        id.split(separator: ".").prefix(2).joined(separator: ".")
    }

    private static func programaDeAgente(_ url: URL) -> String? {
        guard let datos = try? Data(contentsOf: url),
              let lista = try? PropertyListSerialization.propertyList(from: datos, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        let programa = (lista["Program"] as? String) ?? (lista["ProgramArguments"] as? [String])?.first
        guard let ruta = programa, ruta.hasPrefix("/") else { return nil }
        // Los que usan programas del sistema (/bin/sh, /usr/bin/open…) no se revisan.
        if ruta.hasPrefix("/bin/") || ruta.hasPrefix("/usr/bin/") || ruta.hasPrefix("/usr/sbin/") || ruta.hasPrefix("/sbin/") {
            return nil
        }
        return ruta
    }
}
