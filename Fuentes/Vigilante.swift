import Foundation
import CoreServices

/// Vigilancia en tiempo real: avisa cuando aparece o cambia un archivo en las carpetas vigiladas (con FSEvents de
/// macOS, sin extensiones del sistema ni permisos especiales). Solo funciona mientras Púlsar está abierta.
final class Vigilante {
    static let compartido = Vigilante()

    /// Recibe, en el hilo principal, los archivos nuevos o cambiados (juntados cada 2 segundos).
    var alCambiar: (([URL]) -> Void)?

    private var flujo: FSEventStreamRef?
    private let cola = DispatchQueue(label: "com.andromedaphantom.pulsar.vigilante")
    private var pendientes = Set<String>()
    private var programado = false
    /// Descargas a medias: se revisan cuando el navegador les pone su nombre final.
    private let incompletas: Set<String> = ["download", "crdownload", "part", "partial", "tmp"]

    var encendido: Bool { flujo != nil }

    func encender(_ carpetas: [URL]) {
        apagar()
        let rutas = carpetas.map { $0.path }.filter { FileManager.default.fileExists(atPath: $0) }
        guard !rutas.isEmpty else { return }
        var contexto = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                            retain: nil, release: nil, copyDescription: nil)
        let llamada: FSEventStreamCallback = { _, info, cuantos, rutasCrudas, banderas, _ in
            guard let info = info else { return }
            let yo = Unmanaged<Vigilante>.fromOpaque(info).takeUnretainedValue()
            let lista = (Unmanaged<CFArray>.fromOpaque(rutasCrudas).takeUnretainedValue() as? [String]) ?? []
            let esArchivo = UInt32(kFSEventStreamEventFlagItemIsFile)
            let cambio = UInt32(kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemModified
                | kFSEventStreamEventFlagItemRenamed | kFSEventStreamEventFlagItemInodeMetaMod)
            var nuevas: [String] = []
            for i in 0..<min(cuantos, lista.count) {
                let b = banderas[i]
                if b & esArchivo != 0 && b & cambio != 0 {
                    nuevas.append(lista[i])
                }
            }
            yo.recibir(nuevas)
        }
        let banderas = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard let nuevo = FSEventStreamCreate(kCFAllocatorDefault, llamada, &contexto, rutas as CFArray,
                                              FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0, banderas) else { return }
        FSEventStreamSetDispatchQueue(nuevo, cola)
        FSEventStreamStart(nuevo)
        flujo = nuevo
    }

    func apagar() {
        guard let f = flujo else { return }
        FSEventStreamStop(f)
        FSEventStreamInvalidate(f)
        FSEventStreamRelease(f)
        flujo = nil
    }

    /// Corre en la cola del vigilante.
    private func recibir(_ rutas: [String]) {
        for ruta in rutas {
            let url = URL(fileURLWithPath: ruta)
            if incompletas.contains(url.pathExtension.lowercased()) || url.lastPathComponent.hasPrefix(".") { continue }
            pendientes.insert(ruta)
        }
        guard !pendientes.isEmpty, !programado else { return }
        programado = true
        cola.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self else { return }
            let lote = self.pendientes.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
            self.pendientes.removeAll()
            self.programado = false
            guard !lote.isEmpty else { return }
            DispatchQueue.main.async { self.alCambiar?(lote) }
        }
    }
}
