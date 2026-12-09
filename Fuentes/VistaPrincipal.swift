import SwiftUI

struct VistaPrincipal: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @EnvironmentObject var actualizador: Actualizador
    @EnvironmentObject var antivirus: Antivirus
    @EnvironmentObject var actividad: Actividad

    var body: some View {
        ZStack {
            FondoAnimado()
            HStack(alignment: .top, spacing: 14) {
                BarraLateral()
                    .frame(width: 252)
                contenido
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(14)
            if let mensaje = centro.trabajando {
                Color.black.opacity(0.25).ignoresSafeArea()
                AvisoTrabajando(mensaje: mensaje)
            }
            if let aviso = centro.aviso {
                VStack {
                    BannerAviso(aviso: aviso)
                        .padding(.top, 22)
                        .padding(.leading, 266)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
                .id(aviso.id)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: centro.aviso)
        .sheet(isPresented: $centro.mostrarAjustes) {
            VistaAjustes()
                .environmentObject(ajustes)
                .environmentObject(centro)
                .environmentObject(actualizador)
                .environmentObject(antivirus)
                .environmentObject(actividad)
        }
        .preferredColorScheme(ajustes.tema.oscuro ? .dark : .light)
        .tint(ajustes.tema.acento)
    }

    @ViewBuilder
    private var contenido: some View {
        switch centro.seccion {
        case .resumen: VistaResumen()
        case .mapa: VistaMapa()
        case .basura: VistaBasura()
        case .desinstalar: VistaDesinstalador()
        case .restos: VistaRestos()
        case .grandes: VistaGrandes()
        case .duplicados: VistaDuplicados()
        case .dormidas: VistaDormidas()
        case .antivirus: VistaAntivirus()
        case .actividad: VistaActividad()
        }
    }
}

struct BarraLateral: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @EnvironmentObject var actualizador: Actualizador

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                LogoPulsar().frame(width: 40, height: 40)
                    .shadow(color: tema.acento.opacity(0.45), radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(ajustes.t("Púlsar", "Pulsar"))
                        .font(tema.titulo(23))
                        .foregroundStyle(tema.texto)
                    Rotulo(texto: ajustes.t("para Mac", "for Mac"), tamano: 10)
                }
            }
            .padding(.bottom, 4)

            VStack(spacing: 3) {
                ForEach(Seccion.allCases) { s in
                    if s == .antivirus {
                        Divider().opacity(0.4).padding(.vertical, 3)
                    }
                    BotonSeccion(seccion: s)
                }
            }

            Spacer(minLength: 8)

            // Disco y Papelera.
            VStack(alignment: .leading, spacing: 8) {
                Rotulo(texto: ajustes.t("Disco", "Disk"), tamano: 10)
                BarraProporcion(fraccion: centro.disco.fraccionUsada,
                                color: centro.disco.fraccionUsada > 0.9 ? tema.peligro : tema.acento, alto: 7)
                Text(ajustes.t("\(Formato.bytes(centro.disco.disponible)) libres de \(Formato.bytes(centro.disco.total))",
                               "\(Formato.bytes(centro.disco.disponible)) free of \(Formato.bytes(centro.disco.total))"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(tema.textoSuave)
                HStack(spacing: 8) {
                    Image(systemName: "trash")
                        .foregroundStyle(tema.textoSuave)
                    Text(ajustes.t("Papelera: ", "Trash: ") + textoPapelera)
                        .font(.system(size: 11.5))
                        .foregroundStyle(tema.textoSuave)
                    Spacer()
                    Button(ajustes.t("Vaciar", "Empty")) { centro.vaciarPapelera() }
                        .buttonStyle(BotonPulsar(compacto: true))
                        .disabled(centro.papelera == 0)
                }
            }
            .notaConsola()

            HStack(spacing: 8) {
                Button {
                    centro.mostrarAjustes = true
                } label: {
                    Label(ajustes.t("Ajustes", "Settings"), systemImage: "gearshape")
                }
                .buttonStyle(BotonPulsar(compacto: true))
                Spacer()
                if actualizador.versionLista != nil {
                    Button(ajustes.t("Actualizar", "Update")) { actualizador.reiniciarYActualizar() }
                        .buttonStyle(BotonPulsar(tipo: .principal, compacto: true))
                } else {
                    Text("v\(Actualizador.versionActual)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(tema.textoSuave)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .panelConsola()
    }
}

extension BarraLateral {
    fileprivate var textoPapelera: String {
        guard let bytes = centro.papelera else { return "—" }
        return bytes == 0 ? ajustes.t("vacía", "empty") : Formato.bytes(bytes)
    }
}

private struct BotonSeccion: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    @EnvironmentObject var antivirus: Antivirus
    let seccion: Seccion
    @State private var encima = false

    var body: some View {
        let tema = ajustes.tema
        let elegida = centro.seccion == seccion
        Button {
            centro.seccion = seccion
        } label: {
            HStack(spacing: 10) {
                Image(systemName: seccion.simbolo)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 20)
                    .foregroundStyle(elegida ? tema.textoSobreAcento : tema.acento)
                Text(seccion.titulo(ajustes.es))
                    .font(.system(size: 13.5, weight: elegida ? .bold : .medium))
                    .foregroundStyle(elegida ? tema.textoSobreAcento : tema.texto)
                Spacer(minLength: 4)
                if centro.estado(seccion) == .escaneando || (seccion == .resumen && centro.escaneandoAlgo) {
                    ProgressView().controlSize(.mini)
                } else if seccion == .antivirus {
                    let r = antivirus.resumen(ajustes.es)
                    Circle()
                        .fill(!antivirus.amenazas.isEmpty ? tema.peligro : (r.alerta ? Color.orange : tema.exito))
                        .frame(width: 8, height: 8)
                        .shadow(color: (!antivirus.amenazas.isEmpty ? tema.peligro : tema.exito).opacity(0.7), radius: 3)
                } else if seccion != .resumen && seccion != .mapa, let bytes = centro.encontrado(seccion), bytes > 0 {
                    Text(Formato.bytes(bytes))
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(elegida ? tema.textoSobreAcento.opacity(0.8) : tema.textoSuave)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                let forma = RoundedRectangle(cornerRadius: 9, style: .continuous)
                if elegida {
                    ZStack {
                        forma.fill(tema.acento)
                        forma.fill(LinearGradient(colors: [Color.white.opacity(0.25), Color.black.opacity(0.15)],
                                                  startPoint: .top, endPoint: .bottom))
                        TexturaGrano(opacidad: 0.08).clipShape(forma)
                    }
                    .shadow(color: tema.acento.opacity(0.4), radius: 6)
                } else if encima {
                    forma.fill(tema.oscuro ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { encima = $0 }
    }
}
