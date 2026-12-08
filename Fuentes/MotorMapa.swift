import Foundation

/// Arma el árbol de lo que ocupa cada carpeta, para el mapa del disco.
enum MotorMapa {
    /// Los archivos más chicos que esto se juntan en un solo cuadro de «archivos pequeños».
    static let minimoArchivo: Int64 = 4 * 1_048_576
    /// Las carpetas más chicas que esto no guardan su contenido (no vale la pena entrar).
    static let minimoCarpeta: Int64 = 8 * 1_048_576

    static func escanear(_ raiz: URL, progreso: Progreso) -> Nodo {
        let nombre = FileManager.default.displayName(atPath: raiz.path)
        let nodo = Nodo(url: raiz, nombre: nombre, tipo: .carpeta)
        recorrer(nodo, progreso: progreso, profundidad: 0)
        return nodo
    }

    private static func recorrer(_ nodo: Nodo, progreso: Progreso, profundidad: Int) {
        if progreso.cancelado { return }
        let contenido: [URL]
        do {
            contenido = try FileManager.default.contentsOfDirectory(at: nodo.url, includingPropertiesForKeys: Medidor.claves,
                                                                    options: [])
        } catch {
            nodo.sinAcceso = true
            return
        }
        progreso.avanzar(contenido.count, ruta: profundidad <= 3 ? nodo.url.path : nil)
        var sueltos: Int64 = 0
        var cantidadSueltos = 0
        var hijos: [Nodo] = []
        for url in contenido {
            if progreso.cancelado { return }
            guard let v = Medidor.valores(url) else { continue }
            if v.isSymbolicLink == true { continue }
            // Otros discos montados dentro de la carpeta (por ejemplo, al revisar /Volumes) no se cuentan aquí.
            if v.isVolume == true { continue }
            if v.isDirectory == true {
                if v.isPackage == true {
                    let paquete = Nodo(url: url, nombre: url.lastPathComponent, tipo: .paquete)
                    paquete.tamano = Medidor.tamano(url, progreso: progreso)
                    paquete.padre = nodo
                    hijos.append(paquete)
                } else {
                    let carpeta = Nodo(url: url, nombre: url.lastPathComponent, tipo: .carpeta)
                    carpeta.padre = nodo
                    recorrer(carpeta, progreso: progreso, profundidad: profundidad + 1)
                    hijos.append(carpeta)
                }
            } else {
                let bytes = Medidor.bytes(v)
                if bytes >= minimoArchivo {
                    let archivo = Nodo(url: url, nombre: url.lastPathComponent, tipo: .archivo)
                    archivo.tamano = bytes
                    archivo.padre = nodo
                    hijos.append(archivo)
                } else {
                    sueltos += bytes
                    cantidadSueltos += 1
                }
            }
        }
        if cantidadSueltos > 0 {
            let grupo = Nodo(url: nodo.url, nombre: "", tipo: .sueltos)
            grupo.tamano = sueltos
            grupo.cantidadSueltos = cantidadSueltos
            grupo.padre = nodo
            hijos.append(grupo)
        }
        nodo.tamano = hijos.reduce(0) { $0 + $1.tamano }
        // Las carpetas chicas se quedan como una sola pieza: no hace falta guardar su contenido.
        if nodo.tamano < minimoCarpeta && profundidad > 0 {
            nodo.hijos = []
        } else {
            nodo.hijos = hijos.filter { $0.tamano > 0 }.sorted { $0.tamano > $1.tamano }
        }
    }

    /// Quita un elemento del árbol (después de mandarlo a la Papelera) y descuenta su tamaño hacia arriba.
    static func quitar(_ nodo: Nodo) {
        guard let padre = nodo.padre else { return }
        padre.hijos.removeAll { $0 === nodo }
        var actual: Nodo? = padre
        while let n = actual {
            n.tamano = max(0, n.tamano - nodo.tamano)
            actual = n.padre
        }
    }
}

/// Reparte un rectángulo en cuadros proporcionales a cada valor, lo más cuadrados posible (treemap «squarified»).
enum Treemap {
    static func distribuir(_ valores: [Double], en rect: CGRect) -> [CGRect] {
        let total = valores.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else {
            return valores.map { _ in .zero }
        }
        let escala = Double(rect.width * rect.height) / total
        let areas = valores.map { $0 * escala }
        var resultado = [CGRect](repeating: .zero, count: valores.count)
        var restante = rect
        var inicio = 0
        while inicio < areas.count {
            let lado = Double(min(restante.width, restante.height))
            var fin = inicio + 1
            var peor = peorProporcion(areas[inicio..<fin], lado: lado)
            while fin < areas.count {
                let siguiente = peorProporcion(areas[inicio..<(fin + 1)], lado: lado)
                if siguiente > peor { break }
                peor = siguiente
                fin += 1
            }
            let fila = areas[inicio..<fin]
            let suma = fila.reduce(0, +)
            if restante.width >= restante.height {
                // Columna a la izquierda.
                let ancho = lado > 0 ? CGFloat(suma / lado) : 0
                var y = restante.minY
                for i in inicio..<fin {
                    let alto = ancho > 0 ? CGFloat(areas[i]) / ancho : 0
                    resultado[i] = CGRect(x: restante.minX, y: y, width: ancho, height: alto)
                    y += alto
                }
                restante = CGRect(x: restante.minX + ancho, y: restante.minY,
                                  width: max(0, restante.width - ancho), height: restante.height)
            } else {
                // Fila arriba.
                let alto = lado > 0 ? CGFloat(suma / lado) : 0
                var x = restante.minX
                for i in inicio..<fin {
                    let ancho = alto > 0 ? CGFloat(areas[i]) / alto : 0
                    resultado[i] = CGRect(x: x, y: restante.minY, width: ancho, height: alto)
                    x += ancho
                }
                restante = CGRect(x: restante.minX, y: restante.minY + alto,
                                  width: restante.width, height: max(0, restante.height - alto))
            }
            inicio = fin
        }
        return resultado
    }

    private static func peorProporcion(_ fila: ArraySlice<Double>, lado: Double) -> Double {
        let suma = fila.reduce(0, +)
        guard suma > 0, lado > 0, let maximo = fila.max(), let minimo = fila.min(), minimo > 0 else { return .infinity }
        let s2 = suma * suma
        let l2 = lado * lado
        return max(l2 * maximo / s2, s2 / (l2 * minimo))
    }
}
