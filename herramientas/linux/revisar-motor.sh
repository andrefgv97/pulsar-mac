#!/bin/bash
# Compila y prueba el motor de Púlsar en Linux (sin la interfaz): Modelos, Utilidades y los motores,
# con PlataformaLinux.swift en lugar de Plataforma.swift.
#   SWIFTC=/ruta/a/swiftc herramientas/linux/revisar-motor.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
SWIFTC="${SWIFTC:-swiftc}"
mkdir -p /tmp/pulsar-linux
"$SWIFTC" -swift-version 5 -O -o /tmp/pulsar-linux/motor \
  Fuentes/Modelos.swift Fuentes/Utilidades.swift Fuentes/MotorMapa.swift Fuentes/MotorBasura.swift \
  Fuentes/MotorApps.swift Fuentes/MotorArchivos.swift herramientas/linux/PlataformaLinux.swift herramientas/linux/main.swift
/tmp/pulsar-linux/motor
