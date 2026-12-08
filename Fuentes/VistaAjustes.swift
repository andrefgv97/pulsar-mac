import SwiftUI

struct VistaAjustes: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @EnvironmentObject var actualizador: Actualizador

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(ajustes.t("Ajustes", "Settings"))
                    .font(tema.titulo(26))
                    .foregroundStyle(tema.texto)
                Spacer()
                Button(ajustes.t("Listo", "Done")) { centro.mostrarAjustes = false }
                    .buttonStyle(BotonPulsar(tipo: .principal))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(20)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    apartado(ajustes.t("Apariencia", "Appearance")) {
                        fila(ajustes.t("Idioma", "Language")) {
                            Picker("", selection: $ajustes.idioma) {
                                Text("Español").tag(Idioma.es)
                                Text("English").tag(Idioma.en)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 200)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                            ForEach(TemaID.allCases) { id in
                                MuestraTema(tema: Tema.de(id), elegido: ajustes.temaID == id) { ajustes.temaID = id }
                            }
                        }
                        fila(ajustes.t("Transparencia de los paneles", "Panel transparency")) {
                            Slider(value: Binding(get: { 1 - ajustes.opacidadPaneles }, set: { ajustes.opacidadPaneles = 1 - $0 }),
                                   in: 0...0.6)
                                .frame(width: 200)
                        }
                        fila(ajustes.t("Fondo animado (el púlsar y las estrellas)", "Animated background (pulsar and stars)")) {
                            Toggle("", isOn: $ajustes.fondoAnimado).toggleStyle(.switch)
                        }
                    }

                    apartado(ajustes.t("Qué buscar", "What to look for")) {
                        fila(ajustes.t("Archivo grande desde", "Large file from")) {
                            Picker("", selection: $ajustes.umbralGrandeMB) {
                                ForEach([100, 250, 500, 1000, 2000], id: \.self) { mb in
                                    Text(mb >= 1000 ? "\(mb / 1000) GB" : "\(mb) MB").tag(mb)
                                }
                            }
                            .frame(width: 140)
                        }
                        fila(ajustes.t("Archivo viejo: sin abrir en", "Old file: not opened in")) {
                            Picker("", selection: $ajustes.diasViejo) {
                                ForEach([90, 180, 365, 730], id: \.self) { d in
                                    Text(ajustes.t("\(d) días", "\(d) days")).tag(d)
                                }
                            }
                            .frame(width: 140)
                        }
                        fila(ajustes.t("App dormida: sin abrir en", "Sleeping app: not opened in")) {
                            Picker("", selection: $ajustes.diasDormida) {
                                ForEach([30, 60, 100, 180, 365], id: \.self) { d in
                                    Text(ajustes.t("\(d) días", "\(d) days")).tag(d)
                                }
                            }
                            .frame(width: 140)
                        }
                    }

                    apartado(ajustes.t("Permisos", "Permissions")) {
                        fila(ajustes.t("Acceso total al disco", "Full Disk Access")) {
                            HStack(spacing: 10) {
                                Text(estadoAcceso)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(centro.accesoTotal == true ? tema.exito : tema.textoSuave)
                                Button(ajustes.t("Abrir", "Open")) { Plataforma.abrirAccesoTotal() }
                                    .buttonStyle(BotonPulsar(compacto: true))
                            }
                        }
                        Text(ajustes.t("Es opcional: deja ver los cachés de Safari y Mail y los respaldos de iPhone. Después de cada actualización, macOS puede pedir que lo vuelvas a activar.",
                                       "Optional: lets Pulsar see Safari and Mail caches and iPhone backups. After each update, macOS may ask you to turn it on again."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(tema.textoSuave)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    apartado(ajustes.t("Actualizaciones", "Updates")) {
                        fila(ajustes.t("Actualizarse sola desde GitHub", "Update itself from GitHub")) {
                            Toggle("", isOn: $ajustes.actualizarSola).toggleStyle(.switch)
                        }
                        HStack {
                            Text(actualizador.textoEstado(ajustes))
                                .font(.system(size: 12))
                                .foregroundStyle(tema.textoSuave)
                            Spacer()
                            if actualizador.versionLista != nil {
                                Button(ajustes.t("Reiniciar y actualizar", "Restart and update")) { actualizador.reiniciarYActualizar() }
                                    .buttonStyle(BotonPulsar(tipo: .principal, compacto: true))
                            } else {
                                Button(ajustes.t("Buscar ahora", "Check now")) { actualizador.buscar(manual: true) }
                                    .buttonStyle(BotonPulsar(compacto: true))
                                    .disabled(actualizador.ocupado)
                            }
                        }
                        if let aviso = actualizador.avisoInstalacion {
                            Text(aviso).font(.system(size: 11.5)).foregroundStyle(tema.peligro)
                        }
                    }

                    apartado(ajustes.t("Privacidad", "Privacy")) {
                        Text(ajustes.t("Púlsar no envía datos a nadie: no tiene telemetría ni cuentas. Solo se conecta a GitHub para buscar versiones nuevas (puedes apagarlo arriba). Todo lo que limpia va primero a la Papelera.",
                                       "Pulsar sends data to no one: no telemetry, no accounts. It only connects to GitHub to look for new versions (you can turn that off above). Everything it cleans goes to the Trash first."))
                            .font(.system(size: 12))
                            .foregroundStyle(tema.texto)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding([.horizontal, .bottom], 20)
            }
        }
        .frame(width: 640, height: 640)
        .background {
            ZStack {
                tema.fondo
                TexturaGrano(opacidad: tema.oscuro ? 0.07 : 0.05)
            }
        }
        .preferredColorScheme(tema.oscuro ? .dark : .light)
        .tint(tema.acento)
    }

    private var estadoAcceso: String {
        switch centro.accesoTotal {
        case .some(true): return ajustes.t("Activado", "On")
        case .some(false): return ajustes.t("Desactivado", "Off")
        case .none: return ajustes.t("No se sabe", "Unknown")
        }
    }

    private func apartado<C: View>(_ titulo: String, @ViewBuilder _ contenido: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Rotulo(texto: titulo)
            contenido()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelConsola()
    }

    private func fila<C: View>(_ etiqueta: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack {
            Text(etiqueta)
                .font(.system(size: 13))
                .foregroundStyle(ajustes.tema.texto)
            Spacer()
            control()
        }
    }
}

/// Una muestra de cada tema: su fondo, su panel y su color de acento.
private struct MuestraTema: View {
    @EnvironmentObject var ajustes: Ajustes
    let tema: Tema
    let elegido: Bool
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 8).fill(tema.fondo)
                    RoundedRectangle(cornerRadius: 5).fill(tema.panel).frame(width: 52, height: 26).padding(8)
                    Circle().fill(tema.acento).frame(width: 12, height: 12)
                        .shadow(color: tema.acento, radius: 4)
                        .offset(x: 70, y: -14)
                    TexturaGrano(opacidad: 0.08).clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .frame(height: 54)
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(elegido ? ajustes.tema.acento : Color.white.opacity(0.15), lineWidth: elegido ? 2.5 : 1))
                Text(tema.nombre(ajustes.idioma))
                    .font(.system(size: 11.5, weight: elegido ? .bold : .medium))
                    .foregroundStyle(ajustes.tema.texto)
            }
        }
        .buttonStyle(.plain)
    }
}
