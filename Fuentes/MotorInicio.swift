import Foundation

/// Un programa que macOS arranca solo (agente o servicio de launchd).
struct ElementoInicio: Identifiable, Hashable {
    enum Ambito: String { case usuario, todos, sistema }

    let plist: URL
    let etiqueta: String
    let ambito: Ambito
    let programa: String?
    let argumentos: [String]
    let alArrancar: Bool
    let siempreVivo: Bool
    var desactivado: Bool
    var pid: Int32?
    var firma: EstadoFirma?

    var id: String { plist.path }
    var enEjecucion: Bool { pid != nil }
    var programaExiste: Bool { programa.map { FileManager.default.fileExists(atPath: $0) } ?? false }

    /// El comando completo, como lo ejecutaría launchd.
    var comando: String {
        ([programa ?? ""] + argumentos.dropFirst(programa == argumentos.first ? 1 : 0)).joined(separator: " ")
    }
}

/// Agentes y servicios de inicio: ~/Library/LaunchAgents, /Library/LaunchAgents y /Library/LaunchDaemons.
enum MotorInicio {
    static var uid: uid_t { getuid() }

    static func listar(procesos: [String: Int32] = [:]) -> [ElementoInicio] {
        let carpetas: [(URL, ElementoInicio.Ambito)] = [
            (Rutas.biblioteca("LaunchAgents"), .usuario),
            (URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true), .todos),
            (URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true), .sistema),
        ]
        let enUsuario = cargadosEnUsuario()
        let desactivadosUsuario = desactivados(dominio: "gui/\(uid)")
        let desactivadosSistema = desactivados(dominio: "system")
        var resultado: [ElementoInicio] = []
        for (carpeta, ambito) in carpetas {
            for url in Rutas.contenido(carpeta) where url.pathExtension == "plist" {
                guard let datos = try? Data(contentsOf: url),
                      let lista = try? PropertyListSerialization.propertyList(from: datos, options: [], format: nil) as? [String: Any] else {
                    continue
                }
                let etiqueta = (lista["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
                let argumentos = (lista["ProgramArguments"] as? [String]) ?? []
                let programa = (lista["Program"] as? String) ?? argumentos.first
                let desactivadoPlist = (lista["Disabled"] as? Bool) ?? false
                let desactivado = desactivadoPlist
                    || (ambito == .sistema ? desactivadosSistema.contains(etiqueta) : desactivadosUsuario.contains(etiqueta))
                var pid = enUsuario[etiqueta] ?? nil
                // Por la ruta solo se reconoce un programa propio; /bin/bash o /usr/bin/python3 los usa todo el mundo.
                let compartido = ["/bin/", "/usr/bin/", "/usr/sbin/", "/sbin/", "/System/"].contains { programa?.hasPrefix($0) ?? false }
                if pid == nil, !compartido, let p = programa { pid = procesos[p] }
                let mantener: Bool = {
                    if let b = lista["KeepAlive"] as? Bool { return b }
                    return lista["KeepAlive"] is [String: Any]
                }()
                resultado.append(ElementoInicio(plist: url, etiqueta: etiqueta, ambito: ambito, programa: programa,
                                                argumentos: argumentos, alArrancar: (lista["RunAtLoad"] as? Bool) ?? false,
                                                siempreVivo: mantener, desactivado: desactivado, pid: pid, firma: nil))
            }
        }
        return resultado.sorted { ($0.ambito.rawValue, $0.etiqueta.lowercased()) < ($1.ambito.rawValue, $1.etiqueta.lowercased()) }
    }

    /// Etiqueta → PID (o nil si está cargado pero sin correr) de lo que tiene cargado launchd para este usuario.
    private static func cargadosEnUsuario() -> [String: Int32?] {
        let salida = Comando.correr("/bin/launchctl", ["list"]).texto
        var resultado: [String: Int32?] = [:]
        for linea in salida.split(separator: "\n").dropFirst() {
            let partes = linea.split(separator: "\t", omittingEmptySubsequences: false)
            guard partes.count >= 3 else { continue }
            resultado[String(partes[2])] = Int32(partes[0])
        }
        return resultado
    }

    /// Etiquetas que launchd tiene desactivadas en un dominio («launchctl print-disabled»).
    private static func desactivados(dominio: String) -> Set<String> {
        let salida = Comando.correr("/bin/launchctl", ["print-disabled", dominio]).texto
        var resultado = Set<String>()
        for linea in salida.split(separator: "\n") {
            let texto = linea.trimmingCharacters(in: .whitespaces)
            guard texto.hasPrefix("\""), let fin = texto.dropFirst().firstIndex(of: "\"") else { continue }
            let etiqueta = String(texto[texto.index(after: texto.startIndex)..<fin])
            if texto.hasSuffix("disabled") || texto.hasSuffix("true") {
                resultado.insert(etiqueta)
            }
        }
        return resultado
    }

    /// Comandos para desactivar (o volver a activar) un elemento. Los del sistema necesitan contraseña.
    static func comandos(_ e: ElementoInicio, activar: Bool) -> (programa: String, argumentos: [String], admin: Bool) {
        let dominio = e.ambito == .sistema ? "system" : "gui/\(uid)"
        let servicio = "\(dominio)/\(e.etiqueta)"
        if activar {
            let guion = "launchctl enable \(servicio); launchctl bootstrap \(dominio) '\(e.plist.path)' 2>/dev/null; true"
            return ("/bin/sh", ["-c", guion], e.ambito == .sistema)
        }
        let guion = "launchctl bootout \(servicio) 2>/dev/null; launchctl disable \(servicio)"
        return ("/bin/sh", ["-c", guion], e.ambito == .sistema)
    }
}
