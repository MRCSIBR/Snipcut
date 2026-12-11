# Snipcut

Recortador de video ligero y nativo para Linux construido en **Vala**, **GTK 4**, **Libadwaita**, **GStreamer** y **FFmpeg**.

![Snipcut](docs/AppRecorte.png)

## Características

- **Edición multi-segmento:** marca varios tramos (`01`, `02`, ...) y exporta únicamente los segmentos seleccionados en un solo archivo.
- **Línea de tiempo visual:** miniaturas reales de fotogramas, tiradores arrastrables, división instantánea (`Dividir aquí`) y zoom (`1x` – `8x`).
- **Precisión de milisegundos:** ajuste visual o numérico (`MM:SS.mmm`) y bucle continuo del segmento activo.
- **Dos modos de exportación con FFmpeg:**
  - **Rápido (sin pérdida):** copia el flujo directamente (`-c copy`) en segundos.
  - **Exacto al fotograma:** recodifica limpiamente con `libx264 -crf 18`.
- **Metadatos reales:** inspección automática de formato, resolución y FPS mediante `ffprobe`.
- **Integración nativa:** adaptado automáticamente al tema del sistema y compatible con XDG Portals.

## Atajos de teclado

| Atajo | Acción |
| --- | --- |
| `Espacio` / clic en el video | Reproducir / Pausar |
| `I` / `O` | Marcar inicio / fin del segmento activo |
| `S` | Dividir segmento en la posición actual |
| `L` | Activar / desactivar bucle del segmento |
| `M` | Silenciar / activar sonido |
| `F` | Pantalla completa |
| `←` / `→` | Retroceder / avanzar 1 s (`Shift`: 100 ms · `Alt`: 10 ms · `Ctrl+Shift`: 1 ms) |
| `Ctrl + O` | Abrir video |
| `Ctrl + E` | Exportar |

## Dependencias

- `valac`, `meson`, `ninja`, `blueprint-compiler`
- `gtk4 >= 4.10`, `libadwaita-1 >= 1.5`, `glib-2.0 >= 2.76`
- `ffmpeg` (incluye `ffprobe`) y plugins de GStreamer

### Solus

```bash
sudo eopkg it -c system.devel
sudo eopkg it libgtk-4-devel libadwaita-devel glib2-devel blueprint-compiler ffmpeg
```

### Fedora

```bash
sudo dnf install vala meson ninja-build blueprint-compiler gtk4-devel libadwaita-devel ffmpeg
```

### Arch Linux

```bash
sudo pacman -S vala meson ninja blueprint-compiler gtk4 libadwaita ffmpeg
```

## Compilación e instalación local

```bash
git clone https://github.com/MRCSIBR/Snipcut.git
cd Snipcut
meson setup builddir --prefix="$HOME/.local"
meson install -C builddir
snipcut
```

Para desinstalar:

```bash
ninja -C builddir uninstall
```

## Apoyar el proyecto

Si Snipcut te ahorra tiempo y quieres apoyar su desarrollo:

[![Apoyar en Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/marcos_dev)

## Licencia

Distribuido bajo licencia **GPL-3.0-or-later**. Consulta el archivo [LICENSE](LICENSE).
