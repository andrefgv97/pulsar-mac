import Foundation

/// Archivos grandes, archivos que no abres desde hace mucho y archivos repetidos, en tu carpeta personal.
enum MotorArchivos {
    /// Paquetes que son bibliotecas de apps de Apple: nunca se ofrecen para borrar.
    static let bibliotecasProtegidas: Set<String> = ["photoslibrary", "musiclibrary", "tvlibrary", "photolibrary"]
    /// Carpetas donde no tiene sentido buscar (las cosas de los proyectos de programación).
    static let carpetasIgnoradas: Set<String> = ["node_modules", "Pods", "DerivedData", ".build"]

    struct Opciones {
        var raiz: URL
        var umbralGrande: Int64
        var diasViejo: Int
        /// Un archivo viejo solo se enlista si pesa al menos esto.
        var minimoViejo: Int64 = 50 * 1_048_576
    }

    /// Recorre la carpeta sin entrar en ~/Library, en carpetas ocultas ni dentro de paquetes.
    /// `cuerpo` recibe cada archivo normal y cada paquete (como una sola pieza).
    static func recorrer(_ raiz: URL, progreso: Progreso, cuerpo: (URL, URLResourceValues) -> Void) {
        let biblioteca = Rutas.enInicio("Library").standardizedFileURL.path
        let papelera = Rutas.enInicio(".Trash").standardizedFileURL.path
        guard let recorrido = FileManager.default.enumerator(
            at: raiz, includingPropertiesForKeys: Medidor.claves,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }) else { return }
        var cuenta = 0
        for case let url as URL in recorrido {
            cuenta += 1
            if cuenta % 500 == 0 {
                progreso.avanzar(500, ruta: url.deletingLastPathComponent().path)
                if progreso.cancelado { return }
            }
            guard let v = Medidor.valores(url) else { continue }
            if v.isSymbolicLink == true { continue }
            if v.isDirectory == true {
                let ruta = url.standardizedFileURL.path
                if ruta == biblioteca || ruta == papelera || carpetasIgnoradas.contains(url.lastPathComponent) || v.isVolume == true {
                    recorrido.skipDescendants()
                    continue
                }
                if v.isPackage == true {
                    cuerpo(url, v)
                }
                continue
            }
            cuerpo(url, v)
        }
        progreso.avanzar(cuenta % 500)
    }

    // MARK: - Grandes y viejos

    static func grandesYViejos(_ o: Opciones, progreso: Progreso) -> [Elemento] {
        let limiteViejo = Date().addingTimeInterval(-Double(o.diasViejo) * 86_400)
        var resultado: [Elemento] = []
        recorrer(o.raiz, progreso: progreso) { url, v in
            let ext = url.pathExtension.lowercased()
            if ext == "app" || bibliotecasProtegidas.contains(ext) { return }
            let bytes = v.isDirectory == true ? Medidor.tamano(url, progreso: progreso) : Medidor.bytes(v)
            let esGrande = bytes >= o.umbralGrande
            guard esGrande || bytes >= o.minimoViejo else { return }
            let ultimo = Plataforma.ultimoUso(url) ?? Medidor.ultimaActividad(v)
            let esViejo = (ultimo ?? Date()) < limiteViejo
            guard esGrande || esViejo else { return }
            var notas: [Nota] = []
            if esGrande { notas.append(.grande) }
            if esViejo { notas.append(.viejo) }
            resultado.append(Elemento(url: url, tamano: bytes, fecha: ultimo, notas: notas, marcado: false))
        }
        return resultado.sorted { $0.tamano > $1.tamano }
    }

    // MARK: - Duplicados

    private struct Candidato {
        let url: URL
        let tamano: Int64
        let fecha: Date?
        let inodo: UInt64
        let contenido: Int64?
    }

    static func duplicados(raiz: URL, minimo: Int64 = 1_048_576, progreso: Progreso) -> [GrupoDuplicados] {
        progreso.fase("buscar")
        // 1. Archivos del mismo tamaño exacto.
        var porTamano: [Int64: [URL]] = [:]
        recorrer(raiz, progreso: progreso) { url, v in
            guard v.isDirectory != true, let tamano = v.fileSize, Int64(tamano) >= minimo else { return }
            porTamano[Int64(tamano), default: []].append(url)
        }
        let conPareja = porTamano.filter { $0.value.count > 1 }
        // 2. Mismo inicio y final, y después el contenido completo.
        progreso.fase("comparar")
        var grupos: [GrupoDuplicados] = []
        for (tamano, urls) in conPareja.sorted(by: { $0.key > $1.key }) {
            if progreso.cancelado { break }
            var candidatos = urls.compactMap { candidato($0, tamano: tamano) }
            // Los enlaces duros son el mismo archivo con dos nombres: se cuentan una sola vez.
            var inodos = Set<UInt64>()
            candidatos = candidatos.filter { inodos.insert($0.inodo).inserted }
            guard candidatos.count > 1 else { continue }
            var porMuestra: [String: [Candidato]] = [:]
            for c in candidatos {
                progreso.avanzar(ruta: c.url.path)
                if let huella = Plataforma.huella(c.url, parcial: true) {
                    porMuestra[huella, default: []].append(c)
                }
            }
            for (muestra, parecidos) in porMuestra where parecidos.count > 1 {
                var porHuella: [String: [Candidato]] = [:]
                if tamano <= 2 * 65_536 {
                    // Archivos tan chicos que la muestra ya es el archivo entero.
                    porHuella[muestra] = parecidos
                } else {
                    for c in parecidos {
                        if progreso.cancelado { break }
                        if let huella = Plataforma.huella(c.url, parcial: false) {
                            porHuella[huella, default: []].append(c)
                        }
                    }
                }
                for (huella, iguales) in porHuella where iguales.count > 1 {
                    grupos.append(armarGrupo(iguales, tamano: tamano, huella: huella))
                }
            }
        }
        return grupos.sorted { $0.recuperable > $1.recuperable }
    }

    private static func candidato(_ url: URL, tamano: Int64) -> Candidato? {
        guard let atributos = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        let inodo = (atributos[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        let fecha = (atributos[.creationDate] as? Date) ?? (atributos[.modificationDate] as? Date)
        return Candidato(url: url, tamano: tamano, fecha: fecha, inodo: inodo, contenido: Plataforma.identificadorContenido(url))
    }

    /// Se conserva la copia más antigua; las demás van marcadas, salvo los clones APFS del original
    /// (comparten el espacio en el disco: borrarlos no libera nada).
    private static func armarGrupo(_ iguales: [Candidato], tamano: Int64, huella: String) -> GrupoDuplicados {
        let ordenados = iguales.sorted { ($0.fecha ?? .distantFuture) < ($1.fecha ?? .distantFuture) }
        let original = ordenados[0]
        var archivos: [Elemento] = []
        for (i, c) in ordenados.enumerated() {
            if i == 0 {
                archivos.append(Elemento(url: c.url, tamano: tamano, fecha: c.fecha, notas: [.original], marcado: false))
            } else if let a = original.contenido, let b = c.contenido, a == b {
                archivos.append(Elemento(url: c.url, tamano: tamano, fecha: c.fecha, notas: [.clon], marcado: false))
            } else {
                archivos.append(Elemento(url: c.url, tamano: tamano, fecha: c.fecha, marcado: true))
            }
        }
        return GrupoDuplicados(id: huella + "-\(tamano)", tamano: tamano, archivos: archivos)
    }
}
