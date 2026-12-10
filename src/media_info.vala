namespace Snipcut {
    public class VideoMetadata : Object {
        public string container { get; set; default = "VIDEO"; }
        public int width { get; set; default = 0; }
        public int height { get; set; default = 0; }
        public double fps { get; set; default = 0.0; }

        public string to_summary () {
            if (width > 0 && height > 0 && fps > 0.0) {
                if (Math.fabs (fps - Math.round (fps)) < 0.05) {
                    return "%s · %d × %d · %.0f fps".printf (container, width, height, Math.round (fps));
                }
                return "%s · %d × %d · %.2f fps".printf (container, width, height, fps);
            }
            if (width > 0 && height > 0) {
                return "%s · %d × %d".printf (container, width, height);
            }
            return container;
        }
    }

    public class MediaInspector : Object {
        public static async VideoMetadata probe_video (
            string input_path,
            Cancellable? cancellable = null
        ) {
            var meta = new VideoMetadata ();
            string basename = Path.get_basename (input_path);
            int dot = basename.last_index_of_char ('.');
            if (dot > 0 && dot + 1 < basename.length) {
                meta.container = basename.substring (dot + 1).up ();
            }

            string[] argv = {
                "ffprobe",
                "-v", "error",
                "-select_streams", "v:0",
                "-show_entries", "stream=width,height,r_frame_rate",
                "-of", "default=noprint_wrappers=1:nokey=1",
                input_path
            };

            try {
                var launcher = new SubprocessLauncher (
                    SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_PIPE
                );
                var proc = launcher.spawnv (argv);
                string? stdout_buf = null;
                string? stderr_buf = null;
                yield proc.communicate_utf8_async (null, cancellable, out stdout_buf, out stderr_buf);

                if (proc.get_successful () && stdout_buf != null) {
                    string[] lines = stdout_buf.strip ().split ("\n");
                    if (lines.length >= 2) {
                        meta.width = int.parse (lines[0].strip ());
                        meta.height = int.parse (lines[1].strip ());
                    }
                    if (lines.length >= 3) {
                        string rate = lines[2].strip ();
                        string[] frac = rate.split ("/");
                        if (frac.length == 2) {
                            double num = double.parse (frac[0]);
                            double den = double.parse (frac[1]);
                            if (den > 0.0) {
                                meta.fps = num / den;
                            }
                        } else {
                            meta.fps = double.parse (rate);
                        }
                    }
                }
            } catch (Error e) {
                // Mantiene el formato de contenedor detectado
            }
            return meta;
        }

        private static void remove_temp_dir (string dir_path) {
            try {
                var dir = Dir.open (dir_path);
                string? name = null;
                while ((name = dir.read_name ()) != null) {
                    FileUtils.unlink (Path.build_filename (dir_path, name));
                }
            } catch (Error e) {
                // Ignorar error menor de limpieza
            }
            DirUtils.remove (dir_path);
        }

        public static async GenericArray<Gdk.Texture> extract_thumbnails (
            string input_path,
            double duration_sec,
            int count = 14,
            Cancellable? cancellable = null
        ) {
            var textures = new GenericArray<Gdk.Texture> ();
            if (duration_sec <= 0.1 || count <= 0) {
                return textures;
            }

            string? temp_dir = null;
            try {
                temp_dir = DirUtils.make_tmp ("snipcut_thumbs_XXXXXX");
                double fps = (double) count / duration_sec;
                if (fps > 2.0) {
                    fps = 2.0;
                }
                string vf = "fps=%.5f,scale=160:-1:flags=fast_bilinear".printf (fps);
                string out_pattern = Path.build_filename (temp_dir, "thumb_%03d.jpg");

                string[] argv = {
                    "ffmpeg",
                    "-v", "error",
                    "-i", input_path,
                    "-vf", vf,
                    "-frames:v", count.to_string (),
                    "-q:v", "6",
                    out_pattern
                };

                var launcher = new SubprocessLauncher (
                    SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_PIPE
                );
                var proc = launcher.spawnv (argv);
                string? stdout_buf = null;
                string? stderr_buf = null;
                yield proc.communicate_utf8_async (null, cancellable, out stdout_buf, out stderr_buf);

                if (proc.get_successful () && (cancellable == null || !cancellable.is_cancelled ())) {
                    var paths = new GenericArray<string> ();
                    var dir = Dir.open (temp_dir);
                    string? name = null;
                    while ((name = dir.read_name ()) != null) {
                        if (name.has_suffix (".jpg")) {
                            paths.add (Path.build_filename (temp_dir, name));
                        }
                    }
                    paths.sort (strcmp);

                    for (int i = 0; i < paths.length; i++) {
                        var file = GLib.File.new_for_path (paths[i]);
                        var tex = Gdk.Texture.from_file (file);
                        textures.add (tex);
                    }
                }
            } catch (Error e) {
                // Devuelve miniaturas ya cargadas si falla o se cancela
            } finally {
                if (temp_dir != null) {
                    remove_temp_dir (temp_dir);
                }
            }
            return textures;
        }
    }
}
