// Solo para revisar el motor en Linux (herramientas/linux/revisar-motor.sh): imita lo que Plataforma.swift
// le pide a macOS. No forma parte de la app.
import Foundation

enum Plataforma {
    static func ultimoUso(_ url: URL) -> Date? { nil }
    static func fechaAgregada(_ url: URL) -> Date? { nil }
    static func identificadorContenido(_ url: URL) -> Int64? { nil }
    static func estaRegistrada(_ bundleID: String) -> Bool { false }
    static func huella(_ url: URL, parcial: Bool) -> String? {
        guard let datos = try? Data(contentsOf: url) else { return nil }
        let muestra = parcial ? datos.prefix(65_536) + datos.suffix(65_536) : datos
        var h: UInt64 = 1469598103934665603
        for b in muestra { h = (h ^ UInt64(b)) &* 1099511628211 }
        return String(h, radix: 16)
    }
}
