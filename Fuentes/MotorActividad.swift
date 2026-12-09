import Foundation
import Darwin
import IOKit

/// Un proceso en ejecución, con su consumo medido entre dos muestras.
struct Proceso: Identifiable, Hashable {
    let id: Int32
    var ppid: Int32 = 0
    var nombre: String = ""
    var ruta: String = ""
    var uid: UInt32 = 0
    var usuario: String = ""
    /// Porcentaje de un núcleo (como el Monitor de Actividad: puede pasar de 100).
    var cpu: Double = 0
    /// Memoria física que le cuenta (huella), o residente si macOS no deja ver la huella.
    var memoria: Int64 = 0
    var hilos: Int = 0
    var discoLectura: Double = 0
    var discoEscritura: Double = 0
    var redEntrada: Double = 0
    var redSalida: Double = 0
    var despertares: Double = 0
    var inicio: Date?
    var suspendido = false
    var esApp = false
    /// macOS dejó leer todos sus datos (los procesos de otros usuarios solo dan lo básico).
    var detallado = false
    /// Nivel en la vista de árbol.
    var profundidad = 0

    var pid: Int32 { id }
    var red: Double { redEntrada + redSalida }
    var disco: Double { discoLectura + discoEscritura }
    var esDelSistema: Bool { uid == 0 || ruta.hasPrefix("/System/") || ruta.hasPrefix("/usr/") || ruta.hasPrefix("/sbin/") }
}

struct Conexion: Identifiable, Hashable {
    let pid: Int32
    let proceso: String
    let protocolo: String
    let local: String
    let remoto: String
    let estado: String

    var id: String { "\(pid)|\(protocolo)|\(local)|\(remoto)" }
    var escuchando: Bool { remoto.isEmpty }
}

struct EstadoSistema: Equatable {
    var cpuTotal: Double = 0
    var cpuNucleos: [Double] = []
    var memoriaTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var memoriaApps: UInt64 = 0
    var memoriaFija: UInt64 = 0
    var memoriaComprimida: UInt64 = 0
    var memoriaCache: UInt64 = 0
    var swapUsado: UInt64 = 0
    var swapTotal: UInt64 = 0
    /// 1 normal, 2 aviso, 4 crítica (kern.memorystatus_vm_pressure_level).
    var presion: Int = 1
    var gpu: Double?
    var redEntrada: Double = 0
    var redSalida: Double = 0
    var discoLectura: Double = 0
    var discoEscritura: Double = 0
    var carga: [Double] = [0, 0, 0]
    var encendidoDesde: Date?
    var termico: Int = 0

    var memoriaUsada: UInt64 { memoriaApps + memoriaFija + memoriaComprimida }
}

// MARK: - Procesos

/// Toma muestras de todos los procesos con libproc (sin permisos especiales) y calcula su consumo por segundo.
final class MuestreadorProcesos {
    private struct Previo {
        var cpu: UInt64
        var lectura: UInt64
        var escritura: UInt64
        var despertares: UInt64
    }

    private var previos: [Int32: Previo] = [:]
    private var momentoPrevio: UInt64 = 0
    private var red: [Int32: (UInt64, UInt64)] = [:]
    private var momentoRed: Date?
    private var tasasRed: [Int32: (Double, Double)] = [:]
    private var usuarios: [UInt32: String] = [:]
    private let base: mach_timebase_info_data_t

    init() {
        var b = mach_timebase_info_data_t()
        mach_timebase_info(&b)
        base = b
    }

    /// Los tiempos de libproc vienen en unidades del reloj de la máquina (en Apple Silicon no son nanosegundos).
    private func nanosegundos(_ marcas: UInt64) -> UInt64 {
        marcas / UInt64(base.denom) &* UInt64(base.numer) + (marcas % UInt64(base.denom)) &* UInt64(base.numer) / UInt64(base.denom)
    }

    func muestrear(apps: Set<Int32>) -> [Proceso] {
        let ahora = mach_absolute_time()
        let pasado = momentoPrevio == 0 ? 0 : nanosegundos(ahora &- momentoPrevio)
        let segundos = Double(pasado) / 1e9
        var respaldo: [Int32: (Double, Int64)]?
        var nuevos: [Int32: Previo] = [:]
        var resultado: [Proceso] = []
        for pid in MotorActividad.pids() {
            var p = Proceso(id: pid)
            p.ruta = MotorActividad.ruta(pid)
            var todo = proc_taskallinfo()
            let tamTodo = Int32(MemoryLayout<proc_taskallinfo>.size)
            if proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &todo, tamTodo) == tamTodo {
                llenar(&p, todo.pbsd)
                let t = todo.ptinfo
                p.hilos = Int(t.pti_threadnum)
                p.memoria = Int64(t.pti_resident_size)
                p.detallado = true
                var previo = Previo(cpu: nanosegundos(t.pti_total_user &+ t.pti_total_system), lectura: 0, escritura: 0, despertares: 0)
                if let uso = MotorActividad.uso(pid) {
                    p.memoria = Int64(uso.ri_phys_footprint)
                    previo.lectura = uso.ri_diskio_bytesread
                    previo.escritura = uso.ri_diskio_byteswritten
                    previo.despertares = uso.ri_interrupt_wkups &+ uso.ri_pkg_idle_wkups
                }
                if let a = previos[pid], segundos > 0 {
                    if previo.cpu >= a.cpu { p.cpu = Double(previo.cpu - a.cpu) / Double(pasado) * 100 }
                    if previo.lectura >= a.lectura { p.discoLectura = Double(previo.lectura - a.lectura) / segundos }
                    if previo.escritura >= a.escritura { p.discoEscritura = Double(previo.escritura - a.escritura) / segundos }
                    if previo.despertares >= a.despertares { p.despertares = Double(previo.despertares - a.despertares) / segundos }
                }
                nuevos[pid] = previo
            } else {
                var bsd = proc_bsdinfo()
                let tamBSD = Int32(MemoryLayout<proc_bsdinfo>.size)
                if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, tamBSD) == tamBSD {
                    llenar(&p, bsd)
                }
                // Procesos de otros usuarios (root): el uso sale de ps, que sí puede verlo.
                if respaldo == nil { respaldo = MotorActividad.respaldoPS() }
                if let r = respaldo?[pid] {
                    p.cpu = r.0
                    p.memoria = r.1
                }
            }
            if p.nombre.isEmpty { p.nombre = p.ruta.isEmpty ? "(\(pid))" : URL(fileURLWithPath: p.ruta).lastPathComponent }
            p.usuario = usuario(p.uid)
            p.esApp = apps.contains(pid)
            if let r = tasasRed[pid] {
                p.redEntrada = r.0
                p.redSalida = r.1
            }
            resultado.append(p)
        }
        previos = nuevos
        momentoPrevio = ahora
        return resultado
    }

    private func llenar(_ p: inout Proceso, _ bsd: proc_bsdinfo) {
        p.ppid = Int32(bsd.pbi_ppid)
        p.uid = bsd.pbi_uid
        p.nombre = MotorActividad.texto(bsd.pbi_name)
        if p.nombre.isEmpty { p.nombre = MotorActividad.texto(bsd.pbi_comm) }
        p.inicio = Date(timeIntervalSince1970: TimeInterval(bsd.pbi_start_tvsec))
        p.suspendido = bsd.pbi_status == 4  // SSTOP
    }

    private func usuario(_ uid: UInt32) -> String {
        if let ya = usuarios[uid] { return ya }
        var nombre = "\(uid)"
        if let pw = getpwuid(uid) { nombre = String(cString: pw.pointee.pw_name) }
        usuarios[uid] = nombre
        return nombre
    }

    /// Bytes por proceso según nettop (de macOS); se calcula la velocidad contra la lectura anterior.
    func leerRed() {
        let salida = Comando.correr("/usr/bin/nettop", ["-P", "-L", "1", "-n", "-x", "-J", "bytes_in,bytes_out"]).texto
        let lineas = salida.split(separator: "\n")
        guard let cabecera = lineas.first else { return }
        let columnas = cabecera.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let iEntrada = columnas.firstIndex(of: "bytes_in"), let iSalida = columnas.firstIndex(of: "bytes_out") else { return }
        var totales: [Int32: (UInt64, UInt64)] = [:]
        for linea in lineas.dropFirst() {
            let campos = linea.split(separator: ",", omittingEmptySubsequences: false)
            guard campos.count > max(iEntrada, iSalida),
                  let nombre = campos.first(where: { campo in
                      guard let punto = campo.lastIndex(of: ".") else { return false }
                      return Int32(campo[campo.index(after: punto)...]) != nil
                  }),
                  let punto = nombre.lastIndex(of: "."),
                  let pid = Int32(nombre[nombre.index(after: punto)...]),
                  let entrada = UInt64(campos[iEntrada].trimmingCharacters(in: .whitespaces)),
                  let salidaBytes = UInt64(campos[iSalida].trimmingCharacters(in: .whitespaces)) else { continue }
            let previo = totales[pid] ?? (0, 0)
            totales[pid] = (previo.0 + entrada, previo.1 + salidaBytes)
        }
        let ahora = Date()
        var tasas: [Int32: (Double, Double)] = [:]
        if let antes = momentoRed {
            let dt = max(0.5, ahora.timeIntervalSince(antes))
            for (pid, t) in totales {
                if let a = red[pid], t.0 >= a.0, t.1 >= a.1 {
                    tasas[pid] = (Double(t.0 - a.0) / dt, Double(t.1 - a.1) / dt)
                }
            }
        }
        red = totales
        momentoRed = ahora
        tasasRed = tasas
    }
}

enum MotorActividad {
    static func pids() -> [Int32] {
        let cuantos = proc_listallpids(nil, 0)
        guard cuantos > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(cuantos) + 64)
        let n = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        return Array(pids.prefix(Int(max(0, n)))).filter { $0 > 0 }
    }

    static func ruta(_ pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: 4 * 1024)
        let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return n > 0 ? String(cString: buffer) : ""
    }

    /// Texto de un arreglo de C de tamaño fijo (los nombres de proc_bsdinfo).
    static func texto<T>(_ tupla: T) -> String {
        withUnsafeBytes(of: tupla) { bytes in
            String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }

    static func uso(_ pid: Int32) -> rusage_info_v4? {
        var info = rusage_info_v4()
        let r = withUnsafeMutablePointer(to: &info) { puntero in
            puntero.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return r == 0 ? info : nil
    }

    /// CPU (%) y memoria residente de todos los procesos, según ps.
    static func respaldoPS() -> [Int32: (Double, Int64)] {
        let salida = Comando.correr("/bin/ps", ["-axo", "pid=,pcpu=,rss="]).texto
        var resultado: [Int32: (Double, Int64)] = [:]
        for linea in salida.split(separator: "\n") {
            let campos = linea.split(separator: " ", omittingEmptySubsequences: true)
            guard campos.count >= 3, let pid = Int32(campos[0]) else { continue }
            let cpu = Double(campos[1].replacingOccurrences(of: ",", with: ".")) ?? 0
            let kb = Int64(campos[2]) ?? 0
            resultado[pid] = (cpu, kb * 1024)
        }
        return resultado
    }

    /// Ruta del ejecutable → PID de todo lo que está corriendo.
    static func rutasEnEjecucion() -> [String: Int32] {
        var resultado: [String: Int32] = [:]
        for pid in pids() {
            let r = ruta(pid)
            if !r.isEmpty { resultado[r] = pid }
        }
        return resultado
    }

    /// Los argumentos con que se lanzó (solo de tus propios procesos).
    static func argumentos(_ pid: Int32) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var tam = 0
        guard sysctl(&mib, 3, nil, &tam, nil, 0) == 0, tam > MemoryLayout<Int32>.size else { return [] }
        var datos = [UInt8](repeating: 0, count: tam)
        guard sysctl(&mib, 3, &datos, &tam, nil, 0) == 0 else { return [] }
        let argc = datos.withUnsafeBytes { $0.load(as: Int32.self) }
        var i = MemoryLayout<Int32>.size
        while i < tam && datos[i] != 0 { i += 1 }   // la ruta del ejecutable
        while i < tam && datos[i] == 0 { i += 1 }
        var argumentos: [String] = []
        while argumentos.count < Int(argc) && i < tam {
            var j = i
            while j < tam && datos[j] != 0 { j += 1 }
            argumentos.append(String(decoding: datos[i..<j], as: UTF8.self))
            i = j + 1
        }
        return argumentos
    }

    /// Conexiones de red abiertas (lsof; sin contraseña solo se ven las de tus procesos).
    static func conexiones() -> [Conexion] {
        let salida = Comando.correr("/usr/sbin/lsof", ["-nP", "-i", "-F", "pcPnT"]).texto
        var resultado: [Conexion] = []
        var pid: Int32 = 0
        var comando = ""
        var protocolo = ""
        var nombre = ""
        var estado = ""
        var abierto = false
        func guardar() {
            guard abierto, !nombre.isEmpty else { return }
            let partes = nombre.components(separatedBy: "->")
            resultado.append(Conexion(pid: pid, proceso: comando, protocolo: protocolo, local: partes[0],
                                      remoto: partes.count > 1 ? partes[1] : "", estado: estado))
        }
        for linea in salida.split(separator: "\n") {
            guard let letra = linea.first else { continue }
            let valor = String(linea.dropFirst())
            switch letra {
            case "p":
                guardar()
                abierto = false
                pid = Int32(valor) ?? 0
            case "c":
                comando = valor
            case "f":
                guardar()
                abierto = true
                protocolo = ""
                nombre = ""
                estado = ""
            case "P":
                protocolo = valor
            case "n":
                nombre = valor
            case "T":
                if valor.hasPrefix("ST=") { estado = String(valor.dropFirst(3)) }
            default:
                break
            }
        }
        guardar()
        var vistas = Set<String>()
        return resultado.filter { vistas.insert($0.id).inserted }
    }

    /// Archivos que tiene abiertos un proceso.
    static func archivosAbiertos(_ pid: Int32) -> [String] {
        let salida = Comando.correr("/usr/sbin/lsof", ["-nP", "-p", "\(pid)", "-F", "tn"]).texto
        var resultado: [String] = []
        var tipo = ""
        for linea in salida.split(separator: "\n") {
            if linea.hasPrefix("t") { tipo = String(linea.dropFirst()) }
            if linea.hasPrefix("n"), tipo == "REG" || tipo == "DIR" {
                resultado.append(String(linea.dropFirst()))
            }
        }
        return Array(Set(resultado)).sorted()
    }

    /// Manda una señal (terminar, forzar, suspender, reanudar). Devuelve el error de errno, o 0.
    static func senal(_ pid: Int32, _ s: Int32) -> Int32 {
        kill(pid, s) == 0 ? 0 : errno
    }

    static func cambiarPrioridad(_ pid: Int32, _ valor: Int32) -> Bool {
        setpriority(PRIO_PROCESS, id_t(pid), valor) == 0
    }
}

// MARK: - Sistema

/// CPU por núcleo, memoria, GPU, red y disco de toda la Mac.
final class MuestreadorSistema {
    private var previosCPU: [[UInt32]] = []
    private var previosRed: [String: (UInt32, UInt32)] = [:]
    private var previoDisco: (UInt64, UInt64)?
    private var momento: Date?

    func muestrear() -> EstadoSistema {
        var e = EstadoSistema()
        let ahora = Date()
        let dt = momento.map { max(0.2, ahora.timeIntervalSince($0)) }
        (e.cpuTotal, e.cpuNucleos) = cpu()
        memoria(&e)
        e.gpu = gpu()
        let (entrada, salida) = red()
        let (lectura, escritura) = MuestreadorSistema.disco()
        if let dt = dt {
            e.redEntrada = Double(entrada) / dt
            e.redSalida = Double(salida) / dt
            if let p = previoDisco, lectura >= p.0, escritura >= p.1 {
                e.discoLectura = Double(lectura - p.0) / dt
                e.discoEscritura = Double(escritura - p.1) / dt
            }
        }
        previoDisco = (lectura, escritura)
        var carga = [Double](repeating: 0, count: 3)
        getloadavg(&carga, 3)
        e.carga = carga
        var arranque = timeval()
        var tam = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &arranque, &tam, nil, 0) == 0 {
            e.encendidoDesde = Date(timeIntervalSince1970: TimeInterval(arranque.tv_sec))
        }
        e.termico = ProcessInfo.processInfo.thermalState.rawValue
        momento = ahora
        return e
    }

    private func cpu() -> (Double, [Double]) {
        var cpus: natural_t = 0
        var info: processor_info_array_t?
        var cuenta: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpus, &info, &cuenta) == KERN_SUCCESS,
              let info = info else { return (0, []) }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(cuenta) * MemoryLayout<integer_t>.stride))
        }
        var actuales: [[UInt32]] = []
        for i in 0..<Int(cpus) {
            let b = Int(CPU_STATE_MAX) * i
            actuales.append([UInt32(bitPattern: info[b + Int(CPU_STATE_USER)]), UInt32(bitPattern: info[b + Int(CPU_STATE_SYSTEM)]),
                             UInt32(bitPattern: info[b + Int(CPU_STATE_IDLE)]), UInt32(bitPattern: info[b + Int(CPU_STATE_NICE)])])
        }
        var nucleos: [Double] = []
        var usado = 0.0
        var total = 0.0
        if previosCPU.count == actuales.count {
            for (a, p) in zip(actuales, previosCPU) {
                let u = Double(a[0] &- p[0]) + Double(a[1] &- p[1]) + Double(a[3] &- p[3])
                let t = u + Double(a[2] &- p[2])
                nucleos.append(t > 0 ? u / t * 100 : 0)
                usado += u
                total += t
            }
        }
        previosCPU = actuales
        return (total > 0 ? usado / total * 100 : 0, nucleos)
    }

    private func memoria(_ e: inout EstadoSistema) {
        var pagina: vm_size_t = 0
        host_page_size(mach_host_self(), &pagina)
        var stats = vm_statistics64_data_t()
        var cuenta = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) { puntero in
            puntero.withMemoryRebound(to: integer_t.self, capacity: Int(cuenta)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &cuenta)
            }
        }
        if r == KERN_SUCCESS {
            let p = UInt64(pagina)
            let internas = UInt64(stats.internal_page_count)
            let purgables = UInt64(stats.purgeable_count)
            e.memoriaApps = (internas > purgables ? internas - purgables : 0) * p
            e.memoriaFija = UInt64(stats.wire_count) * p
            e.memoriaComprimida = UInt64(stats.compressor_page_count) * p
            e.memoriaCache = (UInt64(stats.external_page_count) + purgables) * p
        }
        var swap = xsw_usage()
        var tam = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &tam, nil, 0) == 0 {
            e.swapUsado = swap.xsu_used
            e.swapTotal = swap.xsu_total
        }
        var nivel: Int32 = 1
        var tamNivel = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &nivel, &tamNivel, nil, 0) == 0 {
            e.presion = Int(nivel)
        }
    }

    /// Bytes recibidos y enviados desde la muestra anterior, por todas las interfaces menos la local.
    private func red() -> (UInt64, UInt64) {
        var lista: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&lista) == 0, let primero = lista else { return (0, 0) }
        defer { freeifaddrs(lista) }
        var actuales: [String: (UInt32, UInt32)] = [:]
        var puntero: UnsafeMutablePointer<ifaddrs>? = primero
        while let i = puntero {
            if let direccion = i.pointee.ifa_addr, direccion.pointee.sa_family == UInt8(AF_LINK), let datos = i.pointee.ifa_data {
                let nombre = String(cString: i.pointee.ifa_name)
                if !nombre.hasPrefix("lo") {
                    let d = datos.assumingMemoryBound(to: if_data.self).pointee
                    actuales[nombre] = (d.ifi_ibytes, d.ifi_obytes)
                }
            }
            puntero = i.pointee.ifa_next
        }
        var entrada: UInt64 = 0
        var salida: UInt64 = 0
        for (nombre, a) in actuales {
            if let p = previosRed[nombre] {
                // Los contadores son de 32 bits: la resta con desbordamiento sigue siendo correcta.
                entrada += UInt64(a.0 &- p.0)
                salida += UInt64(a.1 &- p.1)
            }
        }
        previosRed = actuales
        return (entrada, salida)
    }

    /// Bytes leídos y escritos por los discos desde que arrancó la Mac (IOKit).
    static func disco() -> (UInt64, UInt64) {
        var lectura: UInt64 = 0
        var escritura: UInt64 = 0
        recorrer("IOBlockStorageDriver") { propiedades in
            if let estadisticas = propiedades["Statistics"] as? [String: Any] {
                lectura += (estadisticas["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                escritura += (estadisticas["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            }
        }
        return (lectura, escritura)
    }

    /// Uso de la GPU según su controlador (en Apple Silicon y en la mayoría de las Mac con Intel).
    private func gpu() -> Double? {
        var resultado: Double?
        MuestreadorSistema.recorrer("IOAccelerator") { propiedades in
            if let estadisticas = propiedades["PerformanceStatistics"] as? [String: Any],
               let uso = (estadisticas["Device Utilization %"] as? NSNumber) ?? (estadisticas["GPU Activity(%)"] as? NSNumber) {
                resultado = max(resultado ?? 0, uso.doubleValue)
            }
        }
        return resultado
    }

    private static func recorrer(_ clase: String, _ cuerpo: ([String: Any]) -> Void) {
        var iterador: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(clase), &iterador) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterador) }
        var servicio = IOIteratorNext(iterador)
        while servicio != 0 {
            var propiedades: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(servicio, &propiedades, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let d = propiedades?.takeRetainedValue() as? [String: Any] {
                cuerpo(d)
            }
            IOObjectRelease(servicio)
            servicio = IOIteratorNext(iterador)
        }
    }
}
