# Hoja de Ruta — LimpiaMac

Ruta oficial de evolución para **LimpiaMac** (macOS 13+, Universal Apple Silicon + Intel, SwiftUI nativo sin dependencias).

## ✅ v1.0 — Base de Limpieza Inteligente
- **Cuidado Inteligente (`Smart Care`)**: escaneo paralelo en un clic con resumen visual y limpieza segura.
- **Cachés**: `~/Library/Caches`, navegadores (Chrome, Firefox, Brave, Edge, Arc) y apps Electron.
- **Registros y Basura**: `~/Library/Logs`, `CrashReporter`, adjuntos de Mail, descargas incompletas y estados guardados.
- **Papelera**: vista previa y vaciado seguro de `~/.Trash`.
- **Desarrollador**: Xcode (`DerivedData`, cachés, `CoreSimulator`, `Archives`, `iOS DeviceSupport`), Homebrew, npm, pnpm, Yarn, pip, CocoaPods, Gradle, Cargo y Go.
- **Ajustes y Seguridad**: modo seguro (Mover a la Papelera), exclusiones persistentes, comprobación de Acceso total al disco e historial.

## ✅ v1.1 — Desinstalador, Archivos Grandes y Barra de Menú
- **Desinstalador de Apps (`Aplicaciones`)**:
  - Inventario de apps en `/Applications` y `~/Applications` con icono nativo, versión y tamaño real.
  - Detección automática de restos en `~/Library` (`Application Support`, `Caches`, `Preferences`, `Containers`, `Saved Application State`, `Logs`, `HTTPStorages`, `LaunchAgents`).
  - Desinstalación limpia enviando la app y sus restos seleccionados a la Papelera.
- **Archivos Grandes y Antiguos (`Archivos Grandes`)**:
  - Escaneo configurable (`50 MB` – `1 GB`) en `~/Downloads`, `~/Documents`, `~/Desktop`, `~/Movies` y `~/Pictures`.
  - Etiquetas de antigüedad (`> 6 meses`, `> 1 año`) y selección consciente (desmarcados por defecto para máxima seguridad).
- **Monitor en Barra de Menú (`NSStatusItem`)**:
  - Métricas reales de **CPU**, **RAM** y **disco libre** junto al reloj.
  - Acciones rápidas: abrir LimpiaMac, iniciar análisis y salir.

## ✅ v1.2 — Rendimiento y Duplicados
- Gestor de elementos de inicio (`LaunchAgents` de usuario) con opción de activar/desactivar.
- Monitor de procesos con mayor consumo de CPU/RAM.
- Tareas rápidas de mantenimiento (vaciar caché DNS, reconstruir Launch Services y Quick Look).
- Buscador de archivos duplicados exactos mediante hash **SHA-256**.
- **Restos de Apps Eliminadas (`Restos de Apps`)**: detecta datos huérfanos en `~/Library` (`Application Support`, `Caches`, `Containers`, `Group Containers`, `Application Scripts`, `Saved Application State`, `Preferences`, `Logs`, `HTTPStorages`, `WebKit` y `LaunchAgents`) comparando contra tus apps instaladas, extensiones y en ejecución.
- **Limpieza automática del instalador**: ofrece expulsar el DMG montado y mover `LimpiaMac*.dmg`/`.zip`/`.pkg` a la Papelera tras instalar.

## ✅ v1.3 — Space Lens y Actualizaciones Automáticas (Completada)
- Comprobador y actualizador automático desde GitHub Releases dentro de la app (`Ajustes → Actualizaciones`).
- Firma estable con certificado `.p12` en CI (`MACOS_SIGNING_CERT_P12` + `MACOS_SIGNING_CERT_PASSWORD`) para conservar permisos de privacidad entre versiones.
- **Mapa visual interactivo de disco (*Space Lens*)**: barra proporcional, tarjetas de carpetas por tamaño, navegación interactiva por niveles y envío seguro a la Papelera.
- **Recordatorio opcional de limpieza semanal**: configurable en `Ajustes`, con banner discreto en `Cuidado Inteligente` e indicador en la barra lateral.
- **Soporte de tema automático claro/oscuro**: modos `Automático`, `Oscuro` y `Claro` con paleta adaptativa en toda la app.

## ✅ v1.4 — Limpieza Programada y Notificaciones Nativas (Completada)
- **Notificaciones nativas de macOS (`UNUserNotificationCenter`)**: permisos gestionados desde `Ajustes`, alertas de prueba, estado en vivo (`Activas` / `Pausadas` / `Denegadas`) y acción rápida **Analizar ahora** desde la notificación.
- **Programación flexible de recordatorios**: frecuencia `Desactivada`, `Diaria`, `Semanal` (día y hora configurables) o `Mensual` (día 1 de cada mes) con vista previa de la próxima ejecución.
- **Limpieza automática segura en segundo plano** (opcional): ejecuta un análisis y solo mueve cachés y registros seguros a la Papelera; nunca vacía la Papelera ni borra permanentemente.
- **Alertas inteligentes**: notificación al completar una limpieza (manual o programada) y alerta opcional de espacio libre bajo (`10 GB`, `20 GB` o `50 GB`, máx. 1 vez cada 24 h).
- **Integración con Barra de Menú**: muestra la próxima limpieza programada junto a las métricas del sistema.

