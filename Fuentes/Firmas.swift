import Foundation
import Security

/// Quién firmó un programa, según macOS.
enum EstadoFirma: Hashable {
    case apple
    /// Developer ID o App Store; el texto es el identificador del equipo del desarrollador.
    case desarrollador(String)
    /// Firma local, sin certificado (como la de Púlsar o la de Homebrew).
    case adHoc
    case sinFirma
    /// La firma no corresponde al contenido: alguien cambió el programa después de firmarlo.
    case invalida
    case desconocida

    var esConfiable: Bool {
        switch self {
        case .apple, .desarrollador: return true
        default: return false
        }
    }

    func texto(_ es: Bool) -> String {
        switch self {
        case .apple: return "Apple"
        case .desarrollador(let equipo): return es ? "Desarrollador (\(equipo))" : "Developer (\(equipo))"
        case .adHoc: return es ? "Firma local" : "Ad-hoc"
        case .sinFirma: return es ? "Sin firma" : "Unsigned"
        case .invalida: return es ? "Firma alterada" : "Broken signature"
        case .desconocida: return "—"
        }
    }
}

/// Revisa la firma de código con Security.framework (sin conectarse a nada). Guarda lo ya revisado.
enum Firmas {
    private static let candado = NSLock()
    private static var memoria: [String: EstadoFirma] = [:]

    private static let sinRecursos = SecCSFlags(rawValue: 1 << 2)      // kSecCSDoNotValidateResources
    private static let informacion = SecCSFlags(rawValue: 1 << 1)      // kSecCSSigningInformation
    private static let banderaAdHoc: UInt32 = 0x0002                   // kSecCodeSignatureAdhoc

    static func guardada(_ ruta: String) -> EstadoFirma? {
        candado.lock()
        defer { candado.unlock() }
        return memoria[ruta]
    }

    static func revisar(_ url: URL) -> EstadoFirma {
        let ruta = url.path
        if let ya = guardada(ruta) { return ya }
        let estado = calcular(url)
        candado.lock()
        memoria[ruta] = estado
        candado.unlock()
        return estado
    }

    private static func calcular(_ url: URL) -> EstadoFirma {
        var codigo: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, SecCSFlags(), &codigo) == errSecSuccess, let c = codigo else {
            return .desconocida
        }
        let validez = SecStaticCodeCheckValidity(c, sinRecursos, nil)
        if validez == errSecCSUnsigned { return .sinFirma }
        guard validez == errSecSuccess else { return .invalida }
        if cumple(c, "anchor apple") { return .apple }
        var info: CFDictionary?
        SecCodeCopySigningInformation(c, informacion, &info)
        let datos = (info as? [String: Any]) ?? [:]
        let banderas = (datos[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        if banderas & banderaAdHoc != 0 { return .adHoc }
        if cumple(c, "anchor apple generic") {
            return .desarrollador((datos[kSecCodeInfoTeamIdentifier as String] as? String) ?? "?")
        }
        // Firmada con un certificado propio, que macOS no reconoce.
        return .adHoc
    }

    private static func cumple(_ codigo: SecStaticCode, _ requisito: String) -> Bool {
        var req: SecRequirement?
        guard SecRequirementCreateWithString(requisito as CFString, SecCSFlags(), &req) == errSecSuccess, let r = req else {
            return false
        }
        return SecStaticCodeCheckValidity(codigo, sinRecursos, r) == errSecSuccess
    }
}
