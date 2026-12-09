import Foundation

enum Rutas {
    static let inicio: URL = FileManager.default.homeDirectoryForCurrentUser

    /// Una carpeta dentro de ~/Library.
    static func biblioteca(_ ruta: String) -> URL {
        inicio.appendingPathComponent("Library", isDirectory: true).appendingPathComponent(ruta, isDirectory: true)
    }

    static func enInicio(_ ruta: String) -> URL {
        inicio.appendingPathComponent(ruta, isDirectory: true)
    }

    static func existe(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Lo que hay dentro de una carpeta, sin seguir enlaces. Vacío si no existe o no hay permiso.
    static func contenido(_ url: URL, ocultos: Bool = true) -> [URL] {
        let opciones: FileManager.DirectoryEnumerationOptions = ocultos ? [] : [.skipsHiddenFiles]
        return (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Medidor.claves,
                                                             options: opciones)) ?? []
    }

    /// Si la carpeta existe pero macOS no deja leerla (falta el acceso total al disco).
    static func sinPermiso(_ url: URL) -> Bool {
        guard existe(url) else { return false }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: url.path)
            return false
        } catch {
            return true
        }
    }
}

/// Avance de un escaneo, compartido entre el hilo que trabaja y la interfaz.
final class Progreso {
    private let candado = NSLock()
    private var _contados = 0
    private var _ruta = ""
    private var _fase = ""
    private var _cancelado = false

    func avanzar(_ cuantos: Int = 1, ruta: String? = nil) {
        candado.lock()
        _contados += cuantos
        if let ruta = ruta { _ruta = ruta }
        candado.unlock()
    }

    func fase(_ texto: String) {
        candado.lock()
        _fase = texto
        candado.unlock()
    }

    func cancelar() {
        candado.lock()
        _cancelado = true
        candado.unlock()
    }

    var cancelado: Bool {
        candado.lock()
        defer { candado.unlock() }
        return _cancelado
    }

    func leer() -> (contados: Int, ruta: String, fase: String) {
        candado.lock()
        defer { candado.unlock() }
        return (_contados, _ruta, _fase)
    }
}

/// Mide lo que ocupa en el disco un archivo o una carpeta entera.
enum Medidor {
    static let claves: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .isRegularFileKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey,
        .contentModificationDateKey, .contentAccessDateKey, .creationDateKey, .isVolumeKey,
    ]

    static func valores(_ url: URL) -> URLResourceValues? {
        try? url.resourceValues(forKeys: Set(claves))
    }

    /// Bytes que el archivo ocupa de verdad en el disco.
    static func bytes(_ v: URLResourceValues) -> Int64 {
        Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
    }

    /// Lo que ocupa una ruta: si es carpeta (o paquete), suma todo lo que tiene dentro.
    static func tamano(_ url: URL, progreso: Progreso? = nil) -> Int64 {
        guard let v = valores(url) else { return 0 }
        if v.isSymbolicLink == true { return 0 }
        if v.isDirectory != true { return bytes(v) }
        var total: Int64 = 0
        let fm = FileManager.default
        guard let recorrido = fm.enumerator(at: url, includingPropertiesForKeys: claves, options: [],
                                            errorHandler: { _, _ in true }) else { return 0 }
        var cuenta = 0
        for case let hijo as URL in recorrido {
            cuenta += 1
            if cuenta % 2000 == 0 {
                progreso?.avanzar(2000)
                if progreso?.cancelado == true { break }
            }
            guard let hv = try? hijo.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey,
                                                               .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
                                                               .fileSizeKey]) else { continue }
            if hv.isSymbolicLink == true || hv.isDirectory == true { continue }
            total += bytes(hv)
        }
        progreso?.avanzar(cuenta % 2000)
        return total
    }

    /// La fecha más reciente en que se abrió o cambió un archivo.
    static func ultimaActividad(_ v: URLResourceValues) -> Date? {
        [v.contentAccessDate, v.contentModificationDate].compactMap { $0 }.max()
    }
}

enum Formato {
    private static let formatoBytes: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        return f
    }()

    static func bytes(_ n: Int64) -> String {
        formatoBytes.string(fromByteCount: n)
    }

    /// Bytes por segundo: «1.2 MB/s».
    static func velocidad(_ porSegundo: Double) -> String {
        guard porSegundo >= 1 else { return "0 KB/s" }
        return formatoBytes.string(fromByteCount: Int64(porSegundo)) + "/s"
    }

    static func numero(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    static func fecha(_ d: Date?, es: Bool) -> String {
        guard let d = d else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: es ? "es_MX" : "en_US")
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: d)
    }

    /// Una huella corta y estable de un texto (FNV-1a), para nombres de archivo.
    static func huella(_ texto: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in texto.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3 }
        return String(h, radix: 16)
    }

    /// «Hace 3 días», «hace 2 años»…
    static func hace(_ d: Date?, es: Bool) -> String {
        guard let d = d else { return es ? "nunca" : "never" }
        let dias = Int(Date().timeIntervalSince(d) / 86_400)
        if dias < 1 { return es ? "hoy" : "today" }
        if dias == 1 { return es ? "ayer" : "yesterday" }
        if dias < 60 { return es ? "hace \(dias) días" : "\(dias) days ago" }
        if dias < 730 { return es ? "hace \(dias / 30) meses" : "\(dias / 30) months ago" }
        return es ? "hace \(dias / 365) años" : "\(dias / 365) years ago"
    }
}

/// Corre un programa del sistema y devuelve su salida.
enum Comando {
    /// Como `correr`, pero también devuelve lo que el programa escribió como error.
    static func correrConError(_ programa: String, _ argumentos: [String]) -> (codigo: Int32, texto: String, error: String) {
        let proceso = Process()
        proceso.executableURL = URL(fileURLWithPath: programa)
        proceso.arguments = argumentos
        proceso.standardInput = FileHandle.nullDevice
        let salida = Pipe()
        let errores = Pipe()
        proceso.standardOutput = salida
        proceso.standardError = errores
        do {
            try proceso.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }
        // Se leen los dos a la vez para que ninguno se llene y detenga al programa.
        final class Caja { var datos = Data() }
        let caja = Caja()
        let grupo = DispatchGroup()
        grupo.enter()
        DispatchQueue.global(qos: .utility).async {
            caja.datos = errores.fileHandleForReading.readDataToEndOfFile()
            grupo.leave()
        }
        let datos = salida.fileHandleForReading.readDataToEndOfFile()
        grupo.wait()
        proceso.waitUntilExit()
        return (proceso.terminationStatus, String(decoding: datos, as: UTF8.self), String(decoding: caja.datos, as: UTF8.self))
    }

    @discardableResult
    static func correr(_ programa: String, _ argumentos: [String], salida: Bool = true) -> (codigo: Int32, texto: String) {
        let proceso = Process()
        proceso.executableURL = URL(fileURLWithPath: programa)
        proceso.arguments = argumentos
        proceso.standardInput = FileHandle.nullDevice
        let tubo = Pipe()
        proceso.standardOutput = salida ? tubo : FileHandle.nullDevice
        proceso.standardError = FileHandle.nullDevice
        do {
            try proceso.run()
        } catch {
            return (-1, "")
        }
        var datos = Data()
        if salida {
            datos = tubo.fileHandleForReading.readDataToEndOfFile()
        }
        proceso.waitUntilExit()
        return (proceso.terminationStatus, String(decoding: datos, as: UTF8.self))
    }
}
