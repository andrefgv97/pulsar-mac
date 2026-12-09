**Púlsar para Mac 1.1.1** · limpiador, antivirus y administrador de tareas, gratis, sin telemetría y de código abierto.

**Instalar:** descarga `Pulsar-mac.zip`, descomprímelo y arrastra **Púlsar** a Aplicaciones. La primera vez, haz clic derecho → Abrir. Si ya tienes la 1.0, se actualiza sola.

**Nuevo en la 1.1**

- **Antivirus** con el motor YARA 4.5.5 (dentro de la app) y tres juegos de firmas: las de **Apple XProtect** que ya están en tu Mac (las actualiza macOS), **96 reglas de Elastic** para malware de Mac (Atomic, Banshee, puertas traseras, mineros…) y las de prueba de Púlsar (EICAR).
  - Análisis rápido, completo o de una carpeta.
  - Revisa lo que arranca solo y lo que corre desde carpetas raras: sin firma, con la firma alterada, escondido o que descarga y ejecuta al arrancar.
  - **Cuarentena:** aísla la amenaza (o la app que la contiene), le quita el permiso de ejecutarse y la puedes regresar.
  - **Vigilancia en tiempo real** de Descargas, Escritorio y LaunchAgents mientras Púlsar está abierta, con notificaciones locales.
  - Nada se sube a internet: ni tus archivos, ni sus huellas, ni lo que se encuentra.
- **Administrador de tareas**
  - **Procesos:** CPU, memoria, hilos, disco, red y firma de cada uno; vista de árbol; cerrar, forzar, suspender y reanudar, prioridad, archivos abiertos y argumentos.
  - **Rendimiento:** gráficas de CPU (y cada núcleo), memoria y presión, GPU, red y disco; carga, temperatura y tiempo encendida.
  - **Red:** las conexiones abiertas de cada app.
  - **Inicio:** agentes y servicios que arrancan solos, con su firma, y un interruptor para desactivarlos.

**1.1.1:** un agente de inicio que usa un programa del sistema (como /bin/bash) ya no aparece «corriendo» solo porque bash está abierto; el desglose de memoria se acomoda en dos filas.
