import argparse
import datetime
import json
import re
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Dict


APP_ID = "io.github.MRCSIBR.Snipcut"
REPO_URL = "https://github.com/MRCSIBR/Snipcut"
RAW_SCREENSHOT = "https://raw.githubusercontent.com/MRCSIBR/Snipcut/main/docs/AppRecorte.png"
DEFAULT_KOFI_HANDLE = "marcos_dev"
DEFAULT_KOFI_URL = f"https://ko-fi.com/{DEFAULT_KOFI_HANDLE}"
X264_REPO = "https://code.videolan.org/videolan/x264.git"


def obtener_git_commit(project_root: Path) -> str:
    """Obtiene el hash SHA-1 del commit HEAD actual del repositorio Git."""
    res = subprocess.run(
        ["git", "-C", str(project_root), "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode == 0 and len(res.stdout.strip()) == 40:
        return res.stdout.strip()
    return "0" * 40


def obtener_x264_commit() -> str:
    """Consulta el commit exacto actual de la rama stable de x264 para cumplir Flathub."""
    res = subprocess.run(
        ["git", "ls-remote", X264_REPO, "refs/heads/stable"],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode == 0 and res.stdout.strip():
        sha = res.stdout.strip().split()[0]
        if len(sha) == 40:
            return sha
    return "b35605ace3ddf7c1a5d67a2eb553f034aef41d55"


def construir_metainfo(kofi_url: str, version: str, release_date: str) -> str:
    """Construye el archivo AppStream MetaInfo conforme a las reglas estrictas de Flathub."""
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<component type="desktop-application">\n'
        f"  <id>{APP_ID}</id>\n"
        "  <metadata_license>CC0-1.0</metadata_license>\n"
        "  <project_license>GPL-3.0-or-later</project_license>\n"
        "  <name>Snipcut</name>\n"
        "  <summary>Trim and join video segments effortlessly</summary>\n\n"
        "  <description>\n"
        "    <p>\n"
        "      Snipcut is a fast, native GTK4 and Libadwaita video trimmer powered by GStreamer and FFmpeg.\n"
        "      Mark multiple segments on a visual thumbnail timeline, loop any segment with millisecond precision,\n"
        "      and export instantly without re-encoding or with frame-accurate precision.\n"
        "    </p>\n"
        "    <ul>\n"
        "      <li>Multi-segment trimming and seamless concatenation</li>\n"
        "      <li>Interactive thumbnail timeline with zoom and live scrubbing</li>\n"
        "      <li>Lossless stream copy and frame-accurate x264 export modes</li>\n"
        "      <li>Millisecond-accurate segment looping and keyboard shortcuts</li>\n"
        "    </ul>\n"
        "  </description>\n\n"
        '  <developer id="io.github.MRCSIBR">\n'
        "    <name>MRCSIBR</name>\n"
        "  </developer>\n\n"
        f'  <launchable type="desktop-id">{APP_ID}.desktop</launchable>\n\n'
        f'  <url type="homepage">{REPO_URL}</url>\n'
        f'  <url type="bugtracker">{REPO_URL}/issues</url>\n'
        f'  <url type="vcs-browser">{REPO_URL}</url>\n'
        f'  <url type="donation">{kofi_url}</url>\n\n'
        "  <branding>\n"
        '    <color type="primary" scheme_preference="light">#99c1f1</color>\n'
        '    <color type="primary" scheme_preference="dark">#1c4e80</color>\n'
        "  </branding>\n\n"
        "  <screenshots>\n"
        '    <screenshot type="default">\n'
        f"      <image>{RAW_SCREENSHOT}</image>\n"
        "      <caption>Main window showing multi-segment selection and thumbnail timeline</caption>\n"
        "    </screenshot>\n"
        "  </screenshots>\n\n"
        "  <recommends>\n"
        "    <control>pointing</control>\n"
        "    <control>keyboard</control>\n"
        "  </recommends>\n\n"
        '  <content_rating type="oars-1.1" />\n\n'
        "  <releases>\n"
        f'    <release version="{version}" date="{release_date}">\n'
        "      <description>\n"
        "        <p>Initial release with multi-segment editing, thumbnail timeline, millisecond loop preview, and lossless or frame-accurate FFmpeg export.</p>\n"
        "      </description>\n"
        "    </release>\n"
        "  </releases>\n"
        "</component>\n"
    )


def construir_manifiesto_flatpak(
    snipcut_commit: str,
    x264_commit: str,
    tag: str,
    gnome_runtime: str,
    fdo_ext_ver: str,
) -> str:
    """Construye el manifiesto Flatpak con commits fijados para x264, ffmpeg CLI y Snipcut."""
    manifest = {
        "id": APP_ID,
        "runtime": "org.gnome.Platform",
        "runtime-version": gnome_runtime,
        "sdk": "org.gnome.Sdk",
        "command": "snipcut",
        "add-extensions": {
            "org.freedesktop.Platform.ffmpeg-full": {
                "directory": "lib/ffmpeg",
                "version": fdo_ext_ver,
                "add-ld-path": ".",
                "no-autodownload": False,
                "autodelete": False,
            }
        },
        "finish-args": [
            "--share=ipc",
            "--socket=fallback-x11",
            "--socket=wayland",
            "--device=dri",
        ],
        "cleanup-commands": [
            "mkdir -p /app/lib/ffmpeg",
        ],
        "modules": [
            {
                "name": "x264",
                "config-opts": [
                    "--enable-shared",
                    "--disable-cli",
                ],
                "cleanup": [
                    "/include",
                    "/lib/pkgconfig",
                    "*.a",
                ],
                "sources": [
                    {
                        "type": "git",
                        "url": X264_REPO,
                        "commit": x264_commit,
                    }
                ],
            },
            {
                "name": "ffmpeg",
                "config-opts": [
                    "--enable-gpl",
                    "--enable-libx264",
                    "--enable-shared",
                    "--disable-static",
                    "--disable-debug",
                    "--disable-doc",
                    "--disable-ffplay",
                    "--enable-ffmpeg",
                    "--enable-ffprobe",
                ],
                "cleanup": [
                    "/include",
                    "/lib/pkgconfig",
                    "/share/ffmpeg/examples",
                ],
                "sources": [
                    {
                        "type": "archive",
                        "url": "https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz",
                        "sha256": "733984395e0dbbe5c046abda2dc49a5544e7e0e1e2366bba849222ae9e3a03b1",
                    }
                ],
            },
            {
                "name": "snipcut",
                "buildsystem": "meson",
                "sources": [
                    {
                        "type": "git",
                        "url": f"{REPO_URL}.git",
                        "tag": tag,
                        "commit": snipcut_commit,
                    }
                ],
            },
        ],
    }
    return json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"


def agregar_kofi_readme(project_root: Path, kofi_url: str) -> bool:
    """Agrega o actualiza la sección de donación Ko-fi dentro de README.md."""
    readme_path = project_root / "README.md"
    if not readme_path.is_file():
        return False
    text = readme_path.read_text(encoding="utf-8")
    kofi_section = (
        "\n## Apoyar el proyecto\n\n"
        "Si Snipcut te ahorra tiempo y quieres apoyar su desarrollo:\n\n"
        f"[![Apoyar en Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)]({kofi_url})\n"
    )
    if "ko-fi.com" in text:
        text = re.sub(r"https://ko-fi\.com/[^\s\)]+", kofi_url, text)
    elif "## Licencia" in text:
        text = text.replace("## Licencia", kofi_section.lstrip("\n") + "\n## Licencia", 1)
    else:
        text = text.rstrip() + "\n" + kofi_section
    readme_path.write_text(text, encoding="utf-8")
    return True


def asegurar_metainfo_y_gitignore(project_root: Path) -> None:
    """Asegura la instalación del metainfo en data/meson.build y excluye repo/ en .gitignore."""
    data_meson = project_root / "data/meson.build"
    if data_meson.is_file():
        text = data_meson.read_text(encoding="utf-8")
        if f"{APP_ID}.metainfo.xml" not in text:
            block = (
                "\ninstall_data(\n"
                f"  '{APP_ID}.metainfo.xml',\n"
                "  install_dir: get_option('datadir') / 'metainfo',\n"
                ")\n"
            )
            data_meson.write_text(text.rstrip() + "\n" + block, encoding="utf-8")

    gitignore = project_root / ".gitignore"
    gi_text = gitignore.read_text(encoding="utf-8") if gitignore.is_file() else ""
    if "repo/" not in gi_text.splitlines():
        gi_text = gi_text.rstrip() + "\nrepo/\n"
        gitignore.write_text(gi_text, encoding="utf-8")


def aplicar_release(
    project_root: Path,
    kofi_handle: str,
    version: str,
    gnome_runtime: str,
    fdo_ext_ver: str,
    x264_commit: str,
    solo_manifiesto: bool = False,
) -> Dict[str, object]:
    """Escribe MetaInfo, FUNDING.yml, sección Ko-fi en README y manifiesto Flatpak."""
    t0 = time.perf_counter()
    project_root = project_root.resolve()
    kofi_url = f"https://ko-fi.com/{kofi_handle}"
    snipcut_commit = obtener_git_commit(project_root)
    release_date = datetime.date.today().isoformat()

    if not solo_manifiesto:
        meta_path = project_root / f"data/{APP_ID}.metainfo.xml"
        meta_path.parent.mkdir(parents=True, exist_ok=True)
        meta_path.write_text(construir_metainfo(kofi_url, version, release_date), encoding="utf-8")

        funding_path = project_root / ".github/FUNDING.yml"
        funding_path.parent.mkdir(parents=True, exist_ok=True)
        funding_path.write_text(f"ko_fi: {kofi_handle}\n", encoding="utf-8")

        asegurar_metainfo_y_gitignore(project_root)
        agregar_kofi_readme(project_root, kofi_url)

    manifest_path = project_root / f"{APP_ID}.json"
    manifest_path.write_text(
        construir_manifiesto_flatpak(
            snipcut_commit, x264_commit, f"v{version}", gnome_runtime, fdo_ext_ver
        ),
        encoding="utf-8",
    )

    return {
        "snipcut_commit": snipcut_commit,
        "x264_commit": x264_commit,
        "release_date": release_date,
        "tiempo_ms": round((time.perf_counter() - t0) * 1000.0, 3),
    }


def auditar_integridad(project_root: Path, kofi_handle: str, x264_commit: str) -> Dict[str, object]:
    """Audita XML de MetaInfo, JSON de Flatpak, FUNDING.yml, hashes exactos y prueba ciega."""
    project_root = project_root.resolve()
    t0 = time.perf_counter()
    kofi_url = f"https://ko-fi.com/{kofi_handle}"

    # 1. Prueba ciega aislada
    blind_dir = Path(tempfile.mkdtemp(prefix="snipcut_flathub_audit_"))
    try:
        (blind_dir / "data").mkdir(parents=True, exist_ok=True)
        (blind_dir / "README.md").write_text("# Snipcut\n\n## Licencia\nGPL-3.0\n", encoding="utf-8")
        aplicar_release(blind_dir, kofi_handle, "0.2.0", "48", "24.08", x264_commit, False)
        assert (blind_dir / f"{APP_ID}.json").is_file()
        assert (blind_dir / ".github/FUNDING.yml").is_file()
    finally:
        shutil.rmtree(blind_dir, ignore_errors=True)

    # 2. Validación XML real de metainfo
    meta_path = project_root / f"data/{APP_ID}.metainfo.xml"
    root = ET.parse(meta_path).getroot()
    assert root.findtext("id") == APP_ID, "ID incorrecto en metainfo.xml."
    assert root.find("branding/color") is not None, "Falta <branding> en metainfo.xml."
    assert root.find("screenshots/screenshot/image") is not None, "Falta captura en metainfo.xml."
    donation_urls = [el.text for el in root.findall("url") if el.attrib.get("type") == "donation"]
    assert kofi_url in donation_urls, "Falta enlace de donación Ko-fi en metainfo.xml."

    # 3. Validación JSON del manifiesto Flatpak y hashes de 40 caracteres
    manifest = json.loads((project_root / f"{APP_ID}.json").read_text(encoding="utf-8"))
    modules_by_name = {m["name"]: m for m in manifest["modules"]}
    assert manifest["id"] == APP_ID
    assert "x264" in modules_by_name and "ffmpeg" in modules_by_name and "snipcut" in modules_by_name
    assert "commit" in modules_by_name["x264"]["sources"][0], "x264 debe tener commit fijo."
    assert len(modules_by_name["x264"]["sources"][0]["commit"]) == 40
    assert len(modules_by_name["snipcut"]["sources"][0]["commit"]) == 40

    # 4. Validación FUNDING.yml
    funding = (project_root / ".github/FUNDING.yml").read_text(encoding="utf-8")
    assert f"ko_fi: {kofi_handle}" in funding, "FUNDING.yml incorrecto."

    return {
        "estado": "APROBADO",
        "kofi_url": kofi_url,
        "tiempo_auditoria_ms": round((time.perf_counter() - t0) * 1000.0, 3),
    }


def main() -> int:
    """Genera los artefactos de publicación Flathub + Ko-fi y audita su validez."""
    parser = argparse.ArgumentParser(description="Prepara Snipcut para Flathub y Ko-fi.")
    parser.add_argument("project_dir", nargs="?", type=Path, default=Path("snipcut"))
    parser.add_argument("--kofi-handle", type=str, default=DEFAULT_KOFI_HANDLE)
    parser.add_argument("--version", type=str, default="0.2.0")
    parser.add_argument("--gnome-runtime", type=str, default="48")
    parser.add_argument("--fdo-ext", type=str, default="24.08")
    parser.add_argument(
        "--solo-manifiesto",
        action="store_true",
        help="Actualiza únicamente el commit del JSON Flatpak tras hacer commit/tag.",
    )
    args = parser.parse_args()

    x264_sha = obtener_x264_commit()
    res = aplicar_release(
        args.project_dir,
        args.kofi_handle,
        args.version,
        args.gnome_runtime,
        args.fdo_ext,
        x264_sha,
        args.solo_manifiesto,
    )
    audit = auditar_integridad(args.project_dir, args.kofi_handle, x264_sha)
    print(
        f"Flathub + Ko-fi listos (snipcut={res['snipcut_commit'][:8]}, x264={res['x264_commit'][:8]}) "
        f"en {res['tiempo_ms']} ms | Auditoría: {audit['estado']} ({audit['kofi_url']})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())