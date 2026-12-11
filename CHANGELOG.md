# Changelog

Todos los cambios relevantes de **Snipcut** se documentan en este archivo.

El formato se basa en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el proyecto sigue [Versionado Semántico](https://semver.org/lang/es/).

## [0.2.2] - 2026-12-11

### Added
- Soporte de arrastrar y soltar archivos de video (`Gtk.DropTarget`) con indicador visual.
- Pantalla de bienvenida (`Adw.StatusPage`) cuando no hay ningún video cargado.
- Notificación no bloqueante (`Adw.ToastOverlay`) al finalizar la exportación con botón **Abrir carpeta** vía `Gtk.FileLauncher`.
- Menú principal en la barra superior con diálogo **Acerca de Snipcut** (`Adw.AboutDialog`, licencia GPL-3.0 y enlace a Ko-fi) y ventana de **Atajos de teclado** (`F1`).
- Configuración de GitHub Sponsors (`.github/FUNDING.yml`) y metadatos AppStream completos para Flathub.

## [0.2.0] - 2026-12-11

### Added
- Rediseño completo de la interfaz (panel lateral **Segmentos**, lienzo limpio con badge `VISTA PREVIA`, barra de transporte unificada y dock inferior).
- Edición y exportación **multi-segmento** con concatenación automática en FFmpeg (`-f concat`).
- Línea de tiempo personalizada con `Gtk.Snapshot`, tira real de miniaturas extraídas en segundo plano, regla temporal adaptativa, botón **Dividir aquí** (`S`) y **Zoom (`1x`–`8x`)**.
- Precisión de milisegundos (`MM:SS.mmm`) con campos editables de `Inicio` / `Fin` y atajos de micro-ajuste (`Shift`, `Alt`, `Ctrl+Shift` + flechas).
- Inspección real de metadatos de video mediante `ffprobe` (contenedor, resolución y FPS).
- Iconos oficiales de aplicación (`128x128`, `256x256`, `512x512`) y empaquetado Flatpak con `x264` y `ffmpeg`.

### Fixed
- Botón único **Play / Pausa** con estado determinista sincronizado con `Gtk.MediaFile`.
- Bucle continuo estricto dentro del segmento activo sin cortes durante *seeks* asíncronos de GStreamer.
- Contraste en modo oscuro y temas GTK externos (Arc-Darker) usando CSS Custom Properties de Libadwaita.

## [0.1.0] - 2026-12-11

### Added
- Versión inicial en Vala, GTK 4, Libadwaita y Blueprint con reproducción vía GStreamer.
- Recorte asíncrono vía `GLib.Subprocess` + FFmpeg en modo rápido sin pérdida (`-c copy`) y exacto al fotograma (`libx264 -crf 18`).

[0.2.2]: https://github.com/MRCSIBR/Snipcut/compare/v0.2.0...v0.2.2
[0.2.0]: https://github.com/MRCSIBR/Snipcut/releases/tag/v0.2.0
[0.1.0]: https://github.com/MRCSIBR/Snipcut/releases/tag/v0.1.0
