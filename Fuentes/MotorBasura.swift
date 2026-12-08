import Foundation

/// Encuentra la basura que se puede borrar sin perder nada tuyo: cachés, registros, restos de Xcode y de las
/// herramientas de programación, instaladores ya usados y actualizaciones de iPhone descargadas.
enum MotorBasura {
    /// Lo que pesa menos que esto no se enlista (no cambia nada y llena la lista).
    static let minimo: Int64 = 64 * 1024

    /// Carpetas de ~/Library/Caches que van a otra familia.
    static let cachesDeDesarrollo: Set<String> = [
        "homebrew", "yarn", "pip", "cocoapods", "pnpm", "ms-playwright", "node-gyp", "go-build", "jetbrains",
        "typescript", "deno", "electron", "electron-builder", "cypress", "org.carthage.carthagekit", "bazel",
        "org.swift.swiftpm", "pypoetry", "uv", "bazelisk", "carthage", "composer", "gradle", "maven",
        "huggingface-cli", "rubygems", "sourcekit-lsp", "clangd", "ccache", "sccache",
    ]
    /// Carpeta de caché del navegador → identificador de la app (para saber si está abierto).
    static let cachesDeNavegadores: [String: String] = [
        "google": "com.google.chrome",
        "firefox": "org.mozilla.firefox",
        "bravesoftware": "com.brave.browser",
        "com.microsoft.edgemac": "com.microsoft.edgemac",
        "com.operasoftware.opera": "com.operasoftware.opera",
        "com.vivaldi.vivaldi": "com.vivaldi.vivaldi",
        "company.thebrowser.browser": "company.thebrowser.browser",
        "com.duckduckgo.macos.browser": "com.duckduckgo.macos.browser",
    ]
    /// Cachés de macOS cuyo nombre no empieza con com.apple.
    static let deMacOS: Set<String> = [
        "cloudkit", "familycircle", "metadata", "storedownload", "geoservices", "passkit", "animoji", "askpermissiond",
        "softwareupdate", "nsservicescache", "siritts", "sirittsservice", "biomeagent", "appstoreagent", "akd",
        "assistant_service", "callhistorydb", "colorsync", "coreaudio", "familycontrols", "findmy", "gamekit",
        "icloudmailagent", "ids", "imagecapture", "keychain", "locationd", "mobilesync", "parsecd", "photos",
        "quicklook", "safaribookmarksync", "screentime", "sharingd", "spotlight", "suggestions", "tipsd", "trustd",
        "voicememos", "weather", "applespell", "diagnostics", "homekit", "maps", "news", "stocks", "podcasts",
    ]

    /// Cachés que no se tocan: los de macOS y el de la propia app.
    static func protegida(_ nombre: String) -> Bool {
        let n = nombre.lowercased()
        return n.hasPrefix("com.apple.") || n.contains(".com.apple.") || n.hasPrefix("group.com.apple")
            || n.hasPrefix("com.andromedaphantom.pulsar") || deMacOS.contains(n)
    }

    static func escanear(progreso: Progreso, appsAbiertas: Set<String>) -> [GrupoBasura] {
        var grupos: [CategoriaBasura: [Elemento]] = [:]
        func agregar(_ categoria: CategoriaBasura, _ elemento: Elemento?) {
            guard let e = elemento, e.tamano >= minimo else { return }
            grupos[categoria, default: []].append(e)
        }
        func medir(_ url: URL, nombre: String? = nil, notas: [Nota] = [], marcado: Bool = true) -> Elemento? {
            if progreso.cancelado { return nil }
            progreso.avanzar(ruta: url.path)
            let bytes = Medidor.tamano(url, progreso: progreso)
            let fecha = Medidor.valores(url).flatMap { Medidor.ultimaActividad($0) }
            return Elemento(url: url, nombre: nombre, tamano: bytes, fecha: fecha, notas: notas, marcado: marcado)
        }

        // 1. ~/Library/Caches, repartido por familias.
        progreso.fase("caches")
        for url in Rutas.contenido(Rutas.biblioteca("Caches")) {
            let nombre = url.lastPathComponent
            let n = nombre.lowercased()
            if n == "com.apple.dt.xcode" {
                agregar(.xcode, medir(url, nombre: "Xcode (caché)"))
                continue
            }
            if protegida(nombre) { continue }
            if cachesDeDesarrollo.contains(n) {
                agregar(.desarrollo, medir(url))
            } else if let dueno = cachesDeNavegadores[n] {
                let abierto = appsAbiertas.contains(dueno)
                agregar(.navegadores, medir(url, notas: abierto ? [.enUso] : [], marcado: !abierto))
            } else {
                let abierta = appsAbiertas.contains(n)
                agregar(.caches, medir(url, notas: abierta ? [.enUso] : [], marcado: !abierta))
            }
        }

        // 2. Registros.
        progreso.fase("registros")
        for url in Rutas.contenido(Rutas.biblioteca("Logs")) where !protegida(url.lastPathComponent) {
            agregar(.registros, medir(url))
        }

        // 3. Xcode.
        progreso.fase("xcode")
        for url in Rutas.contenido(Rutas.biblioteca("Developer/Xcode/DerivedData")) {
            agregar(.xcode, medir(url, nombre: "DerivedData · " + url.lastPathComponent))
        }
        for plataforma in ["iOS", "watchOS", "tvOS", "visionOS", "xrOS"] {
            for url in Rutas.contenido(Rutas.biblioteca("Developer/Xcode/\(plataforma) DeviceSupport")) {
                agregar(.xcode, medir(url, nombre: "\(plataforma) DeviceSupport · " + url.lastPathComponent,
                                      notas: [.seVuelveADescargar]))
            }
        }
        let cachesSimulador = Rutas.biblioteca("Developer/CoreSimulator/Caches")
        if Rutas.existe(cachesSimulador) {
            agregar(.xcode, medir(cachesSimulador, nombre: "CoreSimulator · Caches"))
        }
        for url in Rutas.contenido(Rutas.biblioteca("Developer/Xcode/Archives")) {
            agregar(.xcode, medir(url, nombre: "Archives · " + url.lastPathComponent, notas: [.guardar], marcado: false))
        }
        for simulador in simuladoresQueNoSirven(progreso: progreso) {
            agregar(.xcode, simulador)
        }

        // 4. Herramientas de programación fuera de ~/Library/Caches.
        progreso.fase("desarrollo")
        let rutasDesarrollo = [
            ".npm/_cacache", ".gradle/caches", ".cargo/registry/cache", ".bun/install/cache",
            "go/pkg/mod/cache/download", "Library/pnpm/store", ".cocoapods/repos",
        ]
        for ruta in rutasDesarrollo {
            let url = Rutas.enInicio(ruta)
            if Rutas.existe(url) {
                agregar(.desarrollo, medir(url, nombre: "~/" + ruta))
            }
        }
        // ~/.cache: casi todo se vuelve a crear solo; los modelos de IA se vuelven a bajar, así que van sin marcar.
        let modelos: Set<String> = ["huggingface", "torch", "lm-studio", "whisper", "ollama"]
        for url in Rutas.contenido(Rutas.enInicio(".cache")) {
            let nombre = url.lastPathComponent
            let esModelo = modelos.contains(nombre.lowercased())
            agregar(.desarrollo, medir(url, nombre: "~/.cache/" + nombre,
                                        notas: esModelo ? [.seVuelveADescargar] : [], marcado: !esModelo))
        }

        // 5. Instaladores en Descargas con más de 3 días.
        progreso.fase("instaladores")
        let tresDias = Date().addingTimeInterval(-3 * 86_400)
        let extensiones: Set<String> = ["dmg", "pkg", "mpkg", "xip"]
        for url in Rutas.contenido(Rutas.enInicio("Downloads"), ocultos: false)
        where extensiones.contains(url.pathExtension.lowercased()) {
            guard let e = medir(url) else { continue }
            if let fecha = e.fecha, fecha > tresDias { continue }
            agregar(.instaladores, e)
        }

        // 6. Actualizaciones de iOS descargadas y respaldos locales.
        progreso.fase("respaldos")
        for carpeta in ["iTunes/iPhone Software Updates", "iTunes/iPad Software Updates", "iTunes/iPod Software Updates"] {
            for url in Rutas.contenido(Rutas.biblioteca(carpeta)) where url.pathExtension.lowercased() == "ipsw" {
                agregar(.respaldos, medir(url))
            }
        }
        for url in Rutas.contenido(Rutas.biblioteca("Application Support/MobileSync/Backup")) {
            let nombre = nombreDeRespaldo(url) ?? url.lastPathComponent
            agregar(.respaldos, medir(url, nombre: nombre, notas: [.guardar], marcado: false))
        }

        return CategoriaBasura.allCases.compactMap { categoria in
            guard let elementos = grupos[categoria], !elementos.isEmpty else { return nil }
            return GrupoBasura(categoria: categoria, elementos: elementos.sorted { $0.tamano > $1.tamano })
        }
    }

    /// El nombre del iPhone de un respaldo, si se puede leer.
    private static func nombreDeRespaldo(_ url: URL) -> String? {
        let info = url.appendingPathComponent("Info.plist")
        guard let datos = try? Data(contentsOf: info),
              let lista = try? PropertyListSerialization.propertyList(from: datos, options: [], format: nil) as? [String: Any],
              let nombre = lista["Device Name"] as? String else { return nil }
        if let fecha = lista["Last Backup Date"] as? Date {
            return "\(nombre) · \(Formato.fecha(fecha, es: true))"
        }
        return nombre
    }

    /// Simuladores de Xcode cuyo sistema ya no está instalado: `xcrun simctl delete unavailable` los quitaría.
    /// Solo se pregunta si Xcode o sus herramientas existen, para que macOS no ofrezca instalarlas.
    private static func simuladoresQueNoSirven(progreso: Progreso) -> [Elemento] {
        let dispositivos = Rutas.biblioteca("Developer/CoreSimulator/Devices")
        guard Rutas.existe(dispositivos), Comando.correr("/usr/bin/xcode-select", ["-p"], salida: false).codigo == 0 else {
            return []
        }
        let salida = Comando.correr("/usr/bin/xcrun", ["simctl", "list", "devices", "--json"])
        guard salida.codigo == 0,
              let json = try? JSONSerialization.jsonObject(with: Data(salida.texto.utf8)) as? [String: Any],
              let porSistema = json["devices"] as? [String: [[String: Any]]] else { return [] }
        var resultado: [Elemento] = []
        for (sistema, lista) in porSistema {
            for disp in lista {
                guard let udid = disp["udid"] as? String,
                      (disp["isAvailable"] as? Bool) == false else { continue }
                let nombre = (disp["name"] as? String) ?? udid
                let carpeta = dispositivos.appendingPathComponent(udid, isDirectory: true)
                let bytes = Medidor.tamano(carpeta, progreso: progreso)
                let version = sistema.components(separatedBy: ".").last ?? sistema
                resultado.append(Elemento(url: carpeta, nombre: "Simulador · \(nombre) (\(version))", tamano: bytes,
                                          accion: .simulador(udid)))
            }
        }
        return resultado
    }
}
