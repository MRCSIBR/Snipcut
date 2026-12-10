project('snipcut', ['vala', 'c'],
  version: '0.1.0',
  meson_version: '>= 0.62.0',
  default_options: [
    'warning_level=2',
    'werror=false',
  ],
)

gnome = import('gnome')

app_id = 'io.github.MRCSIBR.Snipcut'

gtk_dep = dependency('gtk4', version: '>= 4.10')
adw_dep = dependency('libadwaita-1', version: '>= 1.5')
glib_dep = dependency('glib-2.0', version: '>= 2.76')
gio_dep = dependency('gio-2.0', version: '>= 2.76')

blueprint_compiler = find_program('blueprint-compiler', required: true)

subdir('data')
subdir('src')

gnome.post_install(
  gtk_update_icon_cache: false,
  update_desktop_database: true,
)
