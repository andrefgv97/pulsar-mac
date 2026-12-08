import SwiftUI
import AppKit

struct VistaMapa: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro

    var body: some View {
        let tema = ajustes.tema
        VStack(spacing: 12) {
            CabeceraSeccion(seccion: .mapa,
                            descripcion: ajustes.t("Cada cuadro es una carpeta o archivo, del tamaño de lo que ocupa. Haz clic en una carpeta para entrar.",
                                                   "Each tile is a folder or file, sized by the space it takes. Click a folder to go inside.")) {
                SelectorCarpeta(paraMapa: true)
            }
            if let actual = centro.rutaMapa.last {
                // Migas de pan: dónde estás dentro del mapa.
                HStack(spacing: 4) {
                    if centro.rutaMapa.count > 1 {
                        Button {
                            centro.subir(a: centro.rutaMapa.count - 2)
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .buttonStyle(BotonPulsar(compacto: true))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(Array(centro.rutaMapa.enumerated()), id: \.offset) { i, nodo in
                                if i > 0 {
                                    Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(tema.textoSuave)
                                }
                                Button(nodo.nombre) { centro.subir(a: i) }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 12.5, weight: i == centro.rutaMapa.count - 1 ? .bold : .regular))
                                    .foregroundStyle(i == centro.rutaMapa.count - 1 ? tema.texto : tema.textoSuave)
                            }
                        }
                    }
                    Spacer()
                    Text(Formato.bytes(actual.tamano))
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(tema.lectura)
                }
                .notaConsola()

                HStack(alignment: .top, spacing: 12) {
                    MosaicoMapa(nodo: actual)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .panelConsola(relleno: 10)
                    ListaMapa(nodo: actual)
                        .frame(width: 320)
                        .panelConsola(relleno: 12)
                }
            } else {
                EstadoVacio(simbolo: "square.grid.3x3.square",
                            titulo: centro.estado(.mapa) == .escaneando ? ajustes.t("Midiendo carpetas…", "Measuring folders…")
                                                                     : ajustes.t("Elige una carpeta y pulsa «Escanear»", "Pick a folder and press “Scan”"),
                            texto: ajustes.t("Empieza por tu carpeta personal: ahí suele estar lo que más pesa.",
                                             "Start with your home folder: that's usually where the heavy stuff is."))
                    .panelConsola()
            }
        }
    }
}

/// Un cuadro del mapa por cada carpeta o archivo (los 60 más grandes; el resto va junto en «Otros»).
private struct MosaicoMapa: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let nodo: Nodo

    var body: some View {
        let piezas = Array(nodo.hijos.prefix(60))
        let resto = nodo.hijos.dropFirst(60).reduce(Int64(0)) { $0 + $1.tamano }
        GeometryReader { geo in
            let valores = piezas.map { Double(max($0.tamano, 1)) } + (resto > 0 ? [Double(resto)] : [])
            let rects = Treemap.distribuir(valores, en: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(piezas.enumerated()), id: \.element.id) { i, hijo in
                    CuadroMapa(nodo: hijo, rect: rects[i], color: color(hijo, i))
                }
                if resto > 0, let ultimo = rects.last {
                    CuadroOtros(bytes: resto, cuantos: nodo.hijos.count - piezas.count, rect: ultimo)
                }
            }
        }
        .id(nodo.id)
    }

    private func color(_ hijo: Nodo, _ i: Int) -> Color {
        let paleta = ajustes.tema.paleta
        switch hijo.tipo {
        case .sueltos: return ajustes.tema.textoSuave
        case .archivo: return paleta[(i + 3) % paleta.count]
        case .paquete: return paleta[(i + 1) % paleta.count]
        case .carpeta: return paleta[i % paleta.count]
        }
    }
}

private struct CuadroMapa: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let nodo: Nodo
    let rect: CGRect
    let color: Color
    @State private var encima = false

    var body: some View {
        let marco = rect.insetBy(dx: 2, dy: 2)
        let forma = RoundedRectangle(cornerRadius: min(10, max(2, min(marco.width, marco.height) / 6)), style: .continuous)
        ZStack(alignment: .topLeading) {
            forma.fill(LinearGradient(colors: [color.opacity(encima ? 0.95 : 0.78), color.opacity(encima ? 0.6 : 0.42)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            TexturaGrano(opacidad: 0.16).clipShape(forma)
            forma.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.55), Color.black.opacity(0.35)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1)
            if marco.width > 70 && marco.height > 34 {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if nodo.esNavegable { Image(systemName: "folder.fill").font(.system(size: 9)) }
                        Text(nombre).font(.system(size: 11.5, weight: .bold)).lineLimit(1)
                    }
                    Text(Formato.bytes(nodo.tamano)).font(.system(size: 10.5, weight: .medium, design: .monospaced))
                }
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.6), radius: 1.5, x: 0, y: 1)
                .padding(7)
            }
        }
        .frame(width: max(0, marco.width), height: max(0, marco.height))
        .offset(x: marco.minX, y: marco.minY)
        .shadow(color: Color.black.opacity(encima ? 0.4 : 0.2), radius: encima ? 6 : 2, x: 0, y: 2)
        .onHover { encima = $0 }
        .onTapGesture { centro.entrar(nodo) }
        .help("\(nombre) · \(Formato.bytes(nodo.tamano))")
        .contextMenu { MenuNodo(nodo: nodo) }
    }

    private var nombre: String {
        nodo.tipo == .sueltos
            ? ajustes.t("\(nodo.cantidadSueltos) archivos pequeños", "\(nodo.cantidadSueltos) small files")
            : nodo.nombre
    }
}

private struct CuadroOtros: View {
    @EnvironmentObject var ajustes: Ajustes
    let bytes: Int64
    let cuantos: Int
    let rect: CGRect

    var body: some View {
        let marco = rect.insetBy(dx: 2, dy: 2)
        let forma = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            forma.fill(ajustes.tema.textoSuave.opacity(0.25))
            TexturaGrano(opacidad: 0.12).clipShape(forma)
            forma.strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
        }
        .frame(width: max(0, marco.width), height: max(0, marco.height))
        .offset(x: marco.minX, y: marco.minY)
        .help(ajustes.t("Otros \(cuantos) elementos · \(Formato.bytes(bytes))", "\(cuantos) other items · \(Formato.bytes(bytes))"))
    }
}

/// La misma carpeta en lista, con una barra por elemento.
private struct ListaMapa: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let nodo: Nodo

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 8) {
            Rotulo(texto: ajustes.t("Lo que más ocupa", "Biggest items"))
            if nodo.sinAcceso {
                Text(ajustes.t("macOS no dejó entrar en esta carpeta.", "macOS didn't allow access to this folder."))
                    .font(.system(size: 12))
                    .foregroundStyle(tema.textoSuave)
            }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(nodo.hijos) { hijo in
                        FilaMapa(hijo: hijo, maximo: nodo.hijos.first?.tamano ?? 1)
                    }
                }
            }
        }
    }
}

private struct FilaMapa: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let hijo: Nodo
    let maximo: Int64
    @State private var encima = false

    var body: some View {
        let tema = ajustes.tema
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if hijo.tipo == .sueltos {
                    Image(systemName: "doc.on.doc").foregroundStyle(tema.textoSuave).frame(width: 18)
                } else {
                    IconoArchivo(url: hijo.url, lado: 18)
                }
                Text(hijo.tipo == .sueltos ? ajustes.t("\(hijo.cantidadSueltos) archivos pequeños", "\(hijo.cantidadSueltos) small files") : hijo.nombre)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tema.texto)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text(Formato.bytes(hijo.tamano))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(tema.textoSuave)
                if hijo.esNavegable {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(tema.textoSuave)
                }
            }
            BarraProporcion(fraccion: maximo > 0 ? Double(hijo.tamano) / Double(maximo) : 0, alto: 4)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 7).fill(encima ? tema.acento.opacity(0.10) : .clear))
        .contentShape(Rectangle())
        .onHover { encima = $0 }
        .onTapGesture { centro.entrar(hijo) }
        .contextMenu { MenuNodo(nodo: hijo) }
    }
}

private struct MenuNodo: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var centro: Centro
    let nodo: Nodo

    var body: some View {
        Button(ajustes.t("Mostrar en el Finder", "Show in Finder")) { Plataforma.mostrarEnFinder([nodo.url]) }
        if nodo.esNavegable {
            Button(ajustes.t("Entrar", "Open")) { centro.entrar(nodo) }
        }
        if nodo.tipo != .sueltos {
            Divider()
            Button(ajustes.t("Mover a la Papelera…", "Move to Trash…")) { centro.papeleraDesdeMapa(nodo) }
        }
    }
}
