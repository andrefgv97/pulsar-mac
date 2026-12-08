import SwiftUI
import AppKit

/// Modo de prueba para la compilación automática. Con PULSAR_PRUEBA=<carpeta de marcas> y
/// PULSAR_PRUEBA_MUESTRA=<carpeta con archivos de muestra>, la app escanea de verdad (el mapa, los archivos
/// grandes y los duplicados, solo en la carpeta de muestra), recorre todas las pantallas y temas dejando una marca
/// por pantalla para que herramientas/prueba.sh tome una captura, manda a la Papelera los duplicados de muestra
/// y se cierra. Solo puede mandar a la Papelera archivos de la carpeta de muestra. Sin esas variables no hace nada.
enum ModoPrueba {
    static let carpeta: URL? = {
        guard let ruta = ProcessInfo.processInfo.environment["PULSAR_PRUEBA"], !ruta.isEmpty else { return nil }
        return URL(fileURLWithPath: ruta, isDirectory: true)
    }()

    static let carpetaMuestra: URL? = {
        guard let ruta = ProcessInfo.processInfo.environment["PULSAR_PRUEBA_MUESTRA"], !ruta.isEmpty else { return nil }
        return URL(fileURLWithPath: ruta, isDirectory: true).standardizedFileURL
    }()

    static var activo: Bool { carpeta != nil }

    /// ¿La ruta está dentro de la carpeta de muestra? (/tmp y /private/tmp son la misma carpeta.)
    static func esDeMuestra(_ url: URL) -> Bool {
        guard let muestra = carpetaMuestra else { return false }
        func sinPrivate(_ ruta: String) -> String { ruta.hasPrefix("/private/") ? String(ruta.dropFirst(8)) : ruta }
        return sinPrivate(url.standardizedFileURL.path).hasPrefix(sinPrivate(muestra.path) + "/")
    }

    private enum Paso {
        case tema(TemaID)
        case esperar(Double)
        /// Espera a que terminen todos los escaneos (hasta el límite en segundos).
        case esperarEscaneos(Double)
        case marca(String)
        case accion(() -> Void)
    }

    private static var pasos: [Paso] = []
    private static var marcadosAntes: [URL] = []
    private static var centro: Centro { Centro.compartido }

    static func arrancar() {
        guard let carpeta = carpeta else { return }
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let pedidos = (ProcessInfo.processInfo.environment["PULSAR_PRUEBA_TEMAS"] ?? "")
            .split(separator: ",").compactMap { TemaID(rawValue: String($0)) }
        let temas: [TemaID] = pedidos.isEmpty ? TemaID.allCases : pedidos
        let muestra = carpetaMuestra ?? Rutas.enInicio("Desktop")

        var lista: [Paso] = [
            .accion {
                Ajustes.compartidos.guiaVista = false
                Ajustes.compartidos.umbralGrandeMB = 100
                centro.carpetaMapa = muestra
                centro.carpetaArchivos = muestra
            },
            .esperar(2.5),
            .accion { NSApp.activate(ignoringOtherApps: true) },
            .esperar(0.5),
            .marca("0-arranque"),
            .accion {
                centro.escanearTodo()
                centro.escanear(.mapa)
            },
            .esperar(1.5),
            .marca("1-escaneando"),
            .esperarEscaneos(360),
            .esperar(1.0),
            .marca("1-resumen"),
        ]
        // 2. Cada sección con lo que encontró.
        for s in Seccion.allCases where s != .resumen {
            lista += [.accion { centro.seccion = s }, .esperar(1.4)]
            if s == .desinstalar {
                lista += [.accion {
                    if let app = centro.apps.max(by: { ($0.tamano ?? 0) < ($1.tamano ?? 0) }) { centro.elegirApp(app) }
                }, .esperar(4.0)]
            }
            lista.append(.marca("2-\(s.rawValue)"))
            if s == .mapa {
                lista += [.accion {
                    if let dentro = centro.rutaMapa.last?.hijos.first(where: { $0.esNavegable }) { centro.entrar(dentro) }
                }, .esperar(1.2), .marca("2-mapa-dentro"), .accion { centro.subir(a: 0) }]
            }
        }
        // 3. Ajustes.
        lista += [.accion { centro.mostrarAjustes = true }, .esperar(1.5), .marca("3-ajustes"),
                  .accion { centro.mostrarAjustes = false }, .esperar(0.8)]
        // 4. Cada tema en el resumen, el mapa y la basura.
        for tema in temas {
            lista += [.tema(tema), .accion { centro.seccion = .resumen }, .esperar(1.4), .marca("4-\(tema.rawValue)-resumen"),
                      .accion { centro.seccion = .mapa }, .esperar(1.0), .marca("4-\(tema.rawValue)-mapa"),
                      .accion { centro.seccion = .basura }, .esperar(1.0), .marca("4-\(tema.rawValue)-basura")]
        }
        // Cambios rápidos de tema.
        for _ in 0..<2 {
            for tema in temas { lista += [.tema(tema), .esperar(0.3)] }
        }
        lista += [.tema(.pulsar), .esperar(0.5)]
        // 5. Limpiar de verdad los duplicados de muestra y comprobar que se fueron a la Papelera.
        lista += [
            .accion { centro.seccion = .duplicados },
            .esperar(1.0),
            .accion {
                let ids = centro.marcados(.duplicados)
                marcadosAntes = centro.elementos(.duplicados).filter { ids.contains($0.id) }.map { $0.url }
                centro.limpiar(.duplicados)
            },
            .esperar(6.0),
            .accion { revisarPapelera() },
            .marca("5-despues-de-limpiar"),
            .marca("9-fin"),
            .accion { NSApp.terminate(nil) },
        ]
        pasos = lista
        siguiente()
    }

    private static func siguiente() {
        guard !pasos.isEmpty else { return }
        let paso = pasos.removeFirst()
        switch paso {
        case .tema(let id):
            Ajustes.compartidos.temaID = id
            DispatchQueue.main.async { siguiente() }
        case .esperar(let segundos):
            DispatchQueue.main.asyncAfter(deadline: .now() + segundos) { siguiente() }
        case .esperarEscaneos(let limite):
            esperarEscaneos(hasta: Date().addingTimeInterval(limite))
        case .marca(let nombre):
            marcar(nombre)
        case .accion(let hacer):
            hacer()
            DispatchQueue.main.async { siguiente() }
        }
    }

    private static func esperarEscaneos(hasta limite: Date) {
        if !centro.escaneandoAlgo || Date() > limite {
            if centro.escaneandoAlgo { anotar("Los escaneos no terminaron a tiempo.") }
            siguiente()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { esperarEscaneos(hasta: limite) }
    }

    /// Escribe el resultado de la limpieza: «ok» si los duplicados marcados ya no están en su lugar.
    private static func revisarPapelera() {
        let quedan = marcadosAntes.filter { FileManager.default.fileExists(atPath: $0.path) }
        let texto: String
        if marcadosAntes.isEmpty {
            texto = "sin duplicados marcados"
        } else if quedan.isEmpty {
            texto = "ok: \(marcadosAntes.count) duplicados en la Papelera"
        } else {
            texto = "falla: quedan \(quedan.map { $0.lastPathComponent })"
        }
        anotar("Papelera: " + texto)
        if let carpeta = carpeta {
            try? texto.write(to: carpeta.appendingPathComponent("papelera.txt"), atomically: true, encoding: .utf8)
        }
        // Resumen de lo que encontró cada sección, para el registro.
        let resumen = Seccion.allCases.map { s in "\(s.rawValue): \(centro.encontrado(s).map { Formato.bytes($0) } ?? "-")" }
        anotar(resumen.joined(separator: " · "))
        anotar("Apps: \(centro.apps.count) · dormidas: \(centro.appsDormidas.count) · restos: \(centro.restos.count) · duplicados: \(centro.duplicados.count) · grandes: \(centro.grandes.count)")
    }

    private static func anotar(_ texto: String) {
        print("[prueba] \(texto)")
        fflush(stdout)
    }

    /// Escribe <nombre>.listo con el número de la ventana visible y sigue cuando aparece <nombre>.hecho.
    private static func marcar(_ nombre: String) {
        guard let carpeta = carpeta else { return }
        let listo = carpeta.appendingPathComponent("\(nombre).listo")
        let hecho = carpeta.appendingPathComponent("\(nombre).hecho")
        try? "\(ventanaVisible())".write(to: listo, atomically: true, encoding: .utf8)
        esperarCaptura(hecho, intentos: 60)
    }

    private static func esperarCaptura(_ hecho: URL, intentos: Int) {
        if intentos <= 0 || FileManager.default.fileExists(atPath: hecho.path) {
            siguiente()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            esperarCaptura(hecho, intentos: intentos - 1)
        }
    }

    private static func ventanaVisible() -> Int {
        let principal = NSApp.windows.first { ventana in
            ventana.isVisible && ventana.styleMask.contains(.titled) && ventana.sheetParent == nil
        }
        if let hoja = principal?.attachedSheet {
            return hoja.windowNumber
        }
        return principal?.windowNumber ?? 0
    }
}
