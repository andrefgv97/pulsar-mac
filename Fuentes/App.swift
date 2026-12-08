import SwiftUI
import AppKit

@main
struct PulsarApp: App {
    @NSApplicationDelegateAdaptor(DelegadoApp.self) private var delegado
    @StateObject private var ajustes = Ajustes.compartidos
    @StateObject private var centro = Centro.compartido
    @StateObject private var actualizador = Actualizador.compartido

    var body: some Scene {
        WindowGroup(ajustes.t("Púlsar", "Pulsar")) {
            VistaPrincipal()
                .environmentObject(ajustes)
                .environmentObject(centro)
                .environmentObject(actualizador)
                .frame(minWidth: 1080, minHeight: 700)
        }
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(ajustes.t("Buscar actualizaciones…", "Check for Updates…")) {
                    actualizador.buscar(manual: true)
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button(ajustes.t("Ajustes…", "Settings…")) { centro.mostrarAjustes = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) {
                Button(ajustes.t("Escanear todo", "Scan Everything")) { centro.escanearTodo() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}

final class DelegadoApp: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Centro.compartido.arrancar()
        if ModoPrueba.activo {
            ModoPrueba.arrancar()
        } else {
            Actualizador.compartido.arrancar()
        }
        // Si la app sigue en pie a los pocos segundos, el arranque fue sano.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            Ajustes.arranqueSano()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Si hay una versión nueva lista, se instala al cerrar la app.
    func applicationWillTerminate(_ notification: Notification) {
        Ajustes.arranqueSano()
        if !ModoPrueba.activo {
            Actualizador.compartido.instalarAlSalir()
        }
    }
}
