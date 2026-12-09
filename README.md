# Púlsar para Mac

Limpiador, antivirus y administrador de tareas para Mac, gratis y de código abierto, sin telemetría. Es la versión de Mac de Púlsar, el limpiador de Windows 11 de Andromeda Phantom.

*Free, open-source Mac cleaner, antivirus and task manager with no telemetry. Spanish and English.*

## Qué hace

| Sección | Qué encuentra |
|---|---|
| **Resumen** | Espacio del disco, la Papelera y un botón para escanear todo |
| **Mapa del disco** | Qué carpetas y archivos ocupan más (mosaico y lista; se puede entrar en cada carpeta) |
| **Basura** | Cachés de apps, registros, Xcode (DerivedData, símbolos de dispositivos, simuladores que ya no sirven), Homebrew, npm, pip, Gradle, Cargo, navegadores, instaladores viejos y actualizaciones de iOS |
| **Desinstalador** | Borra una app junto con lo que dejó en Library |
| **Restos de apps** | Carpetas y preferencias de apps que ya no están, y agentes de inicio sin programa |
| **Grandes y viejos** | Archivos pesados o que no abres hace mucho (tú eliges los límites) |
| **Duplicados** | Archivos con el mismo contenido exacto; detecta los clones APFS, que no ocupan espacio extra |
| **Apps dormidas** | Apps que no abres hace más de 100 días (ajustable), para desinstalarlas |
| **Antivirus** | Análisis rápido, completo o de una carpeta con YARA y las firmas de Apple XProtect, Elastic y Púlsar; revisa lo que arranca solo; cuarentena; vigilancia en tiempo real de Descargas, Escritorio y LaunchAgents |
| **Administrador de tareas** | Procesos (CPU, memoria, hilos, disco, red, firma, árbol; cerrar, forzar, suspender, prioridad), gráficas de rendimiento (CPU por núcleo, memoria, GPU, red, disco), conexiones de red e ítems de inicio |

## Antivirus sin telemetría

- **Motor:** [YARA](https://github.com/VirusTotal/yara) 4.5.5 (BSD-3), compilado por `antivirus/construir-yara.sh` desde un commit fijo y comprobado, sin OpenSSL (usa CommonCrypto de macOS) y sin el módulo `cuckoo`. YARA no tiene código de red.
- **Firmas:** las de **Apple XProtect** se leen de tu propio Mac (las actualiza macOS); las de **Elastic** (Elastic License 2.0, `antivirus/reglas/elastic`) y las de **Púlsar** van dentro de la app. Nada se descarga al analizar.
- **No usa ClamAV:** su actualizador manda un identificador fijo (UUID) en cada conexión.
- La revisión de firmas de código usa Security.framework de macOS, sin conectarse a nada.

## Seguridad

- **Todo va a la Papelera.** Nada se borra para siempre hasta que tú la vacías. (La excepción son los simuladores de Xcode que ya no sirven: se borran con `xcrun simctl delete`.)
- No toca nada de Apple (`com.apple.*`) ni el interior de paquetes, ni las bibliotecas de Fotos, Música o TV.
- Lo que pertenece a una app abierta, lo que comparte fabricante con una app instalada y tus propios archivos vienen **sin marcar**.
- **Sin telemetría ni cuentas.** La única conexión a internet es para buscar versiones nuevas en las Releases de este repositorio (se puede apagar en Ajustes).

## Instalar

Descarga `Pulsar-mac.zip` de [Releases](../../releases), descomprímelo y arrastra **Púlsar** a Aplicaciones. La primera vez: clic derecho → Abrir. Después se actualiza sola.

## Compilar

Sin Xcode, solo con las herramientas de línea de comandos de Apple (`xcode-select --install`). La primera vez también compila YARA, que pide `brew install autoconf automake libtool`:

```bash
./construir.sh --instalar
```

GitHub compila y prueba cada cambio a `main` (`.github/workflows/compilar-mac.yml`): la prueba abre la app, escanea de verdad, recorre todas las pantallas y temas, y limpia unos duplicados de muestra. Las capturas quedan en la rama `registro-prueba`. Para publicar una versión, sube `CFBundleShortVersionString` en `Recursos/Info.plist`.

El motor se puede probar en Linux, sin la interfaz: `herramientas/linux/revisar-motor.sh`.

## Código

- `Fuentes/Motor*.swift`: el mapa (`MotorMapa`), la basura (`MotorBasura`), las apps y sus restos (`MotorApps`), y los archivos grandes, viejos y duplicados (`MotorArchivos`).
- `Fuentes/Plataforma.swift`: lo que se le pide a macOS (Spotlight, Papelera, Finder).
- `Fuentes/Centro.swift`: el estado de la app y las acciones de limpiar.
- `Fuentes/Vista*.swift`: la interfaz (SwiftUI), con siete temas.
- `Fuentes/Actualizador.swift`: se actualiza sola desde Releases, revisando la huella SHA-256 y la firma.
- `Fuentes/MotorAntivirus.swift`, `Antivirus.swift`, `Vigilante.swift`, `Firmas.swift`, `MotorInicio.swift`: el antivirus.
- `Fuentes/MotorActividad.swift`, `Actividad.swift`: el administrador de tareas (libproc, host_statistics, IOKit, nettop y lsof).
- `antivirus/`: la receta de YARA y las reglas.

## Licencia

MIT: puedes usar, copiar, modificar y redistribuir el código, también con fines comerciales, siempre que conserves el aviso de copyright. Se ofrece sin garantía. El texto completo está en [LICENSE](LICENSE).

Lo de terceros conserva su licencia: YARA (BSD-3-Clause, `LICENCIA-YARA.txt` dentro de la app) y las reglas de Elastic (Elastic License 2.0, `antivirus/reglas/elastic/LICENCIA-Elastic-2.0.txt`).
