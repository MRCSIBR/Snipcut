m_dep = meson.get_compiler('c').find_library('m', required: false)

snipcut_sources = [
  'main.vala',
  'segment.vala',
  'media_info.vala',
  'timeline.vala',
  'trimmer.vala',
  'window.vala',
]

snipcut_deps = [
  m_dep,
  gtk_dep,
  adw_dep,
  glib_dep,
  gio_dep,
]

executable('snipcut',
  snipcut_sources,
  snipcut_resources,
  dependencies: snipcut_deps,
  vala_args: [
    '--gresources=' + meson.project_source_root() / 'data' / 'snipcut.gresource.xml',
    '--gresourcesdir=' + meson.project_build_root() / 'data',
  ],
  install: true,
)
