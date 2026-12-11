blueprints = custom_target('blueprints',
  input: files(
    'ui/window.blp',
  ),
  output: '.',
  command: [
    blueprint_compiler,
    'batch-compile',
    '@OUTPUT@',
    '@CURRENT_SOURCE_DIR@',
    '@INPUT@',
  ],
)

snipcut_resources = gnome.compile_resources(
  'snipcut-resources',
  'snipcut.gresource.xml',
  dependencies: blueprints,
  c_name: 'snipcut',
)

desktop_conf = configuration_data()
desktop_conf.set('APP_ID', app_id)

configure_file(
  input: 'io.github.MRCSIBR.Snipcut.desktop.in',
  output: 'io.github.MRCSIBR.Snipcut.desktop',
  configuration: desktop_conf,
  install: true,
  install_dir: get_option('datadir') / 'applications',
)

install_data(
  'icons/hicolor/128x128/apps/io.github.MRCSIBR.Snipcut.png',
  install_dir: get_option('datadir') / 'icons' / 'hicolor' / '128x128' / 'apps',
)

install_data(
  'icons/hicolor/256x256/apps/io.github.MRCSIBR.Snipcut.png',
  install_dir: get_option('datadir') / 'icons' / 'hicolor' / '256x256' / 'apps',
)

install_data(
  'icons/hicolor/512x512/apps/io.github.MRCSIBR.Snipcut.png',
  install_dir: get_option('datadir') / 'icons' / 'hicolor' / '512x512' / 'apps',
)

install_data(
  'io.github.MRCSIBR.Snipcut.metainfo.xml',
  install_dir: get_option('datadir') / 'metainfo',
)
