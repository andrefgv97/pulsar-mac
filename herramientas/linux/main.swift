// Prueba del motor en Linux: crea archivos de muestra y revisa lo que encuentra cada parte.
import Foundation

func revisar(_ condicion: Bool, _ texto: String) {
    print((condicion ? "OK   " : "FALLA") + " " + texto)
    if !condicion { fallas += 1 }
}
var fallas = 0
let raiz = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/pulsar-muestra")
let fm = FileManager.default
try? fm.removeItem(at: raiz)
try! fm.createDirectory(at: raiz.appendingPathComponent("a/b"), withIntermediateDirectories: true)
try! fm.createDirectory(at: raiz.appendingPathComponent("node_modules/x"), withIntermediateDirectories: true)
func escribir(_ ruta: String, _ mb: Int, semilla: UInt8) {
    var datos = Data(count: mb * 1_048_576)
    datos.withUnsafeMutableBytes { p in for i in 0..<p.count { p[i] = UInt8(truncatingIfNeeded: i &* 31) &+ semilla } }
    fm.createFile(atPath: raiz.appendingPathComponent(ruta).path, contents: datos)
}
escribir("a/video.mov", 12, semilla: 1)
escribir("a/b/copia-video.mov", 12, semilla: 1)
escribir("copia2.mov", 12, semilla: 1)
escribir("otro.mov", 12, semilla: 2)     // mismo tamaño, otro contenido
escribir("node_modules/x/igual.mov", 12, semilla: 1) // se ignora
escribir("a/chico.txt", 0, semilla: 0)
fm.createFile(atPath: raiz.appendingPathComponent("a/chico.txt").path, contents: Data("hola".utf8))
escribir("viejo.zip", 60, semilla: 3)
try! fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_500_000_000)],
                      ofItemAtPath: raiz.appendingPathComponent("viejo.zip").path)

let p = Progreso()
let mapa = MotorMapa.escanear(raiz, progreso: p)
print("Mapa:", mapa.nombre, Formato.bytes(mapa.tamano), mapa.hijos.map { "\($0.nombre)=\(Formato.bytes($0.tamano))" })
revisar(mapa.tamano >= 120 * 1_048_576, "el mapa suma todo")
revisar(mapa.hijos.first?.nombre == "viejo.zip", "el más grande va primero")

let grupos = MotorArchivos.duplicados(raiz: raiz, progreso: Progreso())
print("Duplicados:", grupos.map { g in g.archivos.map { "\($0.rutaCorta) \($0.notas)" } })
revisar(grupos.count == 1 && grupos[0].archivos.count == 3, "un grupo de 3 copias (sin node_modules ni el distinto)")
revisar(grupos.first?.archivos.filter { $0.marcadoPorOmision }.count == 2, "dos copias marcadas, el original no")

let gv = MotorArchivos.grandesYViejos(.init(raiz: raiz, umbralGrande: 50 * 1_048_576, diasViejo: 365), progreso: Progreso())
print("Grandes y viejos:", gv.map { "\($0.nombre) \($0.notas)" })
revisar(gv.first { $0.nombre == "viejo.zip" }?.notas == [.grande, .viejo], "viejo.zip es grande y viejo (en Linux los tamaños salen inflados)")

revisar(MotorApps.nombreLimpio(URL(fileURLWithPath: "/x/UBF8T346G9.com.microsoft.office")) == "com.microsoft.office", "quita el prefijo de equipo")
revisar(MotorApps.nombreLimpio(URL(fileURLWithPath: "/x/com.foo.Bar.plist")) == "com.foo.Bar", "quita .plist")
revisar(MotorApps.nombreLimpio(URL(fileURLWithPath: "/x/group.com.foo.bar")) == "com.foo.bar", "quita group.")
revisar(MotorApps.esDeApple(MotorApps.nombreLimpio(URL(fileURLWithPath: "/x/243LU875E5.groups.com.apple.podcasts")).lowercased()), "grupos de Apple")
revisar(MotorApps.esDeApple(MotorApps.nombreLimpio(URL(fileURLWithPath: "/x/group.is.workflow.shortcuts")).lowercased()), "Atajos es de Apple")
revisar(MotorBasura.protegida("PassKit") && !MotorBasura.protegida("Spotify"), "cachés de macOS protegidas")
revisar(MotorApps.pareceIdentificador("com.foo.bar"), "com.foo.bar parece identificador")
revisar(!MotorApps.pareceIdentificador("Google"), "Google no")
revisar(!MotorApps.pareceIdentificador("1.2.3"), "1.2.3 no")
revisar(!MotorApps.pareceIdentificador("Mi carpeta.con.puntos"), "nombres con espacios no")
revisar(MotorApps.fabricante("com.google.chrome.helper") == "com.google", "fabricante")

let rects = Treemap.distribuir([6, 6, 4, 3, 2, 2, 1], en: CGRect(x: 0, y: 0, width: 600, height: 400))
let area = rects.reduce(0.0) { $0 + Double($1.width * $1.height) }
revisar(abs(area - 240_000) < 1, "el treemap llena todo el rectángulo")
revisar(rects.allSatisfy { $0.minX >= -0.01 && $0.maxX <= 600.01 && $0.minY >= -0.01 && $0.maxY <= 400.01 }, "y no se sale")
print("Basura (en Linux casi no hay):", MotorBasura.escanear(progreso: Progreso(), appsAbiertas: []).map { "\($0.categoria) \($0.elementos.count)" })
print(fallas == 0 ? "Todo bien" : "\(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
