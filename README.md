# LimpiaMac

Aplicación nativa para **macOS 13 Ventura o superior** (Universal: Apple Silicon M1–M4 e Intel), desarrollada en **SwiftUI** sin dependencias externas, inspirada en el flujo de limpieza de CleanMyMac.

## Qué incluye

- **Cuidado Inteligente (`Smart Care`)**: escaneo paralelo en un clic de todas las categorías con resumen visual y limpieza segura.
- **Cachés de apps y navegadores**: `~/Library/Caches`, cachés de Chrome, Firefox, Brave, Edge y Arc, además de cachés temporales de apps Electron (`Cache`, `Code Cache`, `GPUCache`). *Nunca toca contraseñas, marcadores ni historial.*
- **Registros y basura del sistema**: `~/Library/Logs`, informes de fallos (`CrashReporter`), adjuntos temporales de Mail, descargas incompletas (`.download`, `.part`, `.crdownload`) y estados guardados.
- **Papelera**: inspección y vaciado de `~/.Trash`.
- **Restos de desarrollador**: Xcode (`DerivedData`, cachés, `CoreSimulator`, `Archives` e `iOS DeviceSupport` desmarcados por defecto para revisión), Homebrew, npm, pnpm, Yarn, pip, CocoaPods, Gradle, Cargo y Go.
- **Desinstalador de apps y archivos grandes**: inventario de apps con restos en `~/Library` y buscador de archivos pesados configurables (`50 MB` – `1 GB`).
- **Rendimiento y mantenimiento (v1.2)**: gestor de `LaunchAgents` de usuario (activar/desactivar), monitor de procesos con mayor consumo de CPU/RAM y tareas rápidas (caché DNS, Launch Services y Quick Look).
- **Buscador de duplicados (v1.2)**: detección exacta por contenido con hash **SHA-256** (pre-filtro por tamaño y hash parcial) y envío seguro a la Papelera.
- **Space Lens y tema adaptativo (v1.3)**: mapa visual interactivo de disco por carpetas, actualizador desde GitHub Releases y tema `Automático / Oscuro / Claro`.
- **Limpieza programada y notificaciones nativas (v1.4)**: recordatorios programables (`Diaria`, `Semanal`, `Mensual`) con `UNUserNotificationCenter`, botón rápido **Analizar ahora**, alertas de espacio libre bajo y limpieza automática segura opcional (solo cachés y registros hacia la Papelera).
- **Ajustes y seguridad**:
  - Modo seguro por defecto: **Mover a la Papelera** (o eliminación permanente con confirmación).
  - **Lista de exclusiones** persistente.
  - **Acceso total al disco** con enlace directo a Ajustes del Sistema.
  - **Historial de limpiezas** acumulado.

## Cómo instalar en tus Macs

1. Ve a la pestaña **Releases** de este repositorio y descarga `LimpiaMac-Universal.dmg` (o `LimpiaMac-Universal.zip`).
2. Arrastra **LimpiaMac.app** a **Aplicaciones**.
3. Como es una compilación personal sin notarización de Apple Developer ID, la primera vez ábrela con **clic derecho → Abrir**, o ejecuta en Terminal:
   ```bash
   xattr -cr /Applications/LimpiaMac.app
   ```
4. (Recomendado) Activa **LimpiaMac** en **Ajustes del Sistema → Privacidad y seguridad → Acceso total al disco** para poder analizar y vaciar la Papelera sin restricciones.

## Compilar localmente en un Mac

Si alguna vez quieres compilarla en tu propio Mac (requiere Command Line Tools o Xcode):

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

Generará `dist/LimpiaMac.app`, `dist/LimpiaMac-Universal.zip` y `dist/LimpiaMac-Universal.dmg`.

## Licencia

Este proyecto está licenciado bajo la **GNU General Public License v3.0 (GPL-3.0)**. Puedes usarlo, estudiarlo, modificarlo y redistribuirlo libremente, siempre que cualquier obra derivada se mantenga bajo la misma licencia de código abierto. Consulta el archivo [LICENSE](LICENSE) para ver el texto completo.
