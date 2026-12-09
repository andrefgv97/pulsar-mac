import Foundation
import AppKit
import CryptoKit
import CoreServices
import UserNotifications

/// Lo que se le pide a macOS: Spotlight, la Papelera, el Finder y las apps abiertas.
enum Plataforma {
    // MARK: - Spotlight y archivos

    /// La última vez que se abrió, según Spotlight.
    static func ultimoUso(_ url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    /// Cuándo llegó a su carpeta (por ejemplo, cuándo se instaló una app).
    static func fechaAgregada(_ url: URL) -> Date? {
        if let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL),
           let fecha = MDItemCopyAttribute(item, kMDItemDateAdded) as? Date {
            return fecha
        }
        return (try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate
    }

    /// Identificador del contenido en APFS: dos archivos con el mismo número son clones y comparten el espacio.
    static func identificadorContenido(_ url: URL) -> Int64? {
        (try? url.resourceValues(forKeys: [.fileContentIdentifierKey]))?.fileContentIdentifier
    }

    /// Huella SHA-256 del archivo completo o, con `parcial`, de sus primeros y últimos 64 KB.
    static func huella(_ url: URL, parcial: Bool) -> String? {
        guard let archivo = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? archivo.close() }
        var hasher = SHA256()
        let bloque = 65_536
        do {
            if parcial {
                if let inicio = try archivo.read(upToCount: bloque) { hasher.update(data: inicio) }
                let fin = try archivo.seekToEnd()
                if fin > UInt64(2 * bloque) {
                    try archivo.seek(toOffset: fin - UInt64(bloque))
                    if let final = try archivo.read(upToCount: bloque) { hasher.update(data: final) }
                }
            } else {
                while true {
                    let seguir: Bool = try autoreleasepool {
                        guard let datos = try archivo.read(upToCount: 1 << 20), !datos.isEmpty else { return false }
                        hasher.update(data: datos)
                        return true
                    }
                    if !seguir { break }
                }
            }
        } catch {
            return nil
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Apps

    /// Identificadores (en minúsculas) de las apps abiertas ahora.
    static func appsAbiertas() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
    }

    /// macOS conoce una app con ese identificador (en cualquier disco).
    static func estaRegistrada(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    static func estaAbierta(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    static func cerrar(_ bundleID: String) {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
            app.terminate()
        }
    }

    // MARK: - Papelera y Finder

    /// Manda a la Papelera (se puede recuperar). Si algo está en /Library, macOS pide la contraseña.
    /// `listo` recibe, en el hilo principal, lo que sí se movió y el error, si hubo.
    static func aLaPapelera(_ urls: [URL], listo: @escaping (Set<String>, Error?) -> Void) {
        guard !urls.isEmpty else {
            listo([], nil)
            return
        }
        NSWorkspace.shared.recycle(urls) { movidos, error in
            let rutas = Set(movidos.keys.map { $0.path })
            DispatchQueue.main.async { listo(rutas, error) }
        }
    }

    static func borrarSimulador(_ udid: String) -> Bool {
        Comando.correr("/usr/bin/xcrun", ["simctl", "delete", udid], salida: false).codigo == 0
    }

    static var papelera: URL { Rutas.enInicio(".Trash") }

    /// Vacía la Papelera con el Finder (la primera vez macOS pregunta si Púlsar puede controlar el Finder).
    static func vaciarPapelera(listo: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let resultado = Comando.correr("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"], salida: false)
            DispatchQueue.main.async { listo(resultado.codigo == 0) }
        }
    }

    static func mostrarEnFinder(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    static func icono(_ url: URL) -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }

    // MARK: - Notificaciones (locales: no pasan por internet)

    static func pedirNotificaciones() {
        guard !ModoPrueba.activo else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func notificar(titulo: String, texto: String) {
        guard !ModoPrueba.activo else { return }
        let contenido = UNMutableNotificationContent()
        contenido.title = titulo
        contenido.body = texto
        contenido.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: contenido, trigger: nil))
    }

    // MARK: - Con contraseña

    /// Corre un guion de shell como administrador: macOS muestra su propia ventana para la contraseña.
    /// Devuelve false si se canceló o falló.
    static func correrComoAdmin(_ guion: String, motivo: String) -> Bool {
        func citar(_ texto: String) -> String {
            "\"" + texto.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let applescript = "do shell script \(citar(guion)) with administrator privileges with prompt \(citar(motivo))"
        return Comando.correr("/usr/bin/osascript", ["-e", applescript], salida: false).codigo == 0
    }

    // MARK: - Acceso total al disco

    /// true si macOS ya dio el acceso total al disco; false si no; nil si no se puede saber.
    static func tieneAccesoTotal() -> Bool? {
        let pruebas = ["Safari", "Mail", "Messages", "Containers/com.apple.Safari"].map { Rutas.biblioteca($0) }
        var supo: Bool?
        for url in pruebas where Rutas.existe(url) {
            if Rutas.sinPermiso(url) { return false }
            supo = true
        }
        return supo
    }

    static func abrirAccesoTotal() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
