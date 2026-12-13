m_dep = meson.get_compiler('c').find_library('m', required: false)

conf_data = configuration_data()
conf_data.set_quoted('APP_ID', app_id)
conf_data.set_quoted('VERSION', meson.project_version())
conf_data.set_quoted('GETTEXT_PACKAGE', meson.project_name())
conf_data.set_quoted('LOCALEDIR', get_option('prefix') / get_option('localedir'))

config_vala = configure_file(
  input: 'config.vala.in',
  output: 'config.vala',
  configuration: conf_data,
)

snipcut_sources = [
  config_vala,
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
