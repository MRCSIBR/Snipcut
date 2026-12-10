namespace Snipcut {
    public errordomain TrimmerError {
        FAILED,
        INVALID_RANGE
    }

    public class Trimmer : Object {
        private static void validate_range (double start_sec, double end_sec) throws TrimmerError {
            if (start_sec < 0.0 || end_sec <= start_sec) {
                throw new TrimmerError.INVALID_RANGE (
                    "Intervalo temporal inválido: inicio %.3f s, fin %.3f s.".printf (start_sec, end_sec)
                );
            }
        }

        private static async void run_ffmpeg (string[] argv, Cancellable? cancellable) throws Error {
            var launcher = new SubprocessLauncher (
                SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_PIPE
            );
            var proc = launcher.spawnv (argv);

            string? stdout_buf = null;
            string? stderr_buf = null;
            yield proc.communicate_utf8_async (null, cancellable, out stdout_buf, out stderr_buf);

            if (!proc.get_successful ()) {
                string err_msg = stderr_buf != null ? stderr_buf : "Error desconocido en FFmpeg";
                throw new TrimmerError.FAILED ("Error en FFmpeg: %s".printf (err_msg));
            }
        }

        public static async void trim_lossless (
            string input_path,
            string output_path,
            double start_sec,
            double end_sec,
            Cancellable? cancellable = null
        ) throws Error {
            validate_range (start_sec, end_sec);

            string start_str = "%.3f".printf (start_sec);
            string duration_str = "%.3f".printf (end_sec - start_sec);

            string[] argv = {
                "ffmpeg",
                "-y",
                "-ss", start_str,
                "-i", input_path,
                "-t", duration_str,
                "-c", "copy",
                "-avoid_negative_ts", "make_zero",
                output_path
            };

            yield run_ffmpeg (argv, cancellable);
        }

        public static async void trim_accurate (
            string input_path,
            string output_path,
            double start_sec,
            double end_sec,
            Cancellable? cancellable = null
        ) throws Error {
            validate_range (start_sec, end_sec);

            string start_str = "%.3f".printf (start_sec);
            string duration_str = "%.3f".printf (end_sec - start_sec);

            string[] argv = {
                "ffmpeg",
                "-y",
                "-ss", start_str,
                "-i", input_path,
                "-t", duration_str,
                "-c:v", "libx264",
                "-crf", "18",
                "-preset", "medium",
                "-c:a", "aac",
                "-b:a", "192k",
                output_path
            };

            yield run_ffmpeg (argv, cancellable);
        }

        private static void cleanup_dir (string dir_path) {
            try {
                var dir = Dir.open (dir_path);
                string? name = null;
                while ((name = dir.read_name ()) != null) {
                    FileUtils.unlink (Path.build_filename (dir_path, name));
                }
            } catch (Error e) {
                // Ignorar error de limpieza
            }
            DirUtils.remove (dir_path);
        }

        private static string escape_concat_path (string path) {
            return path.replace ("'", "'\\''");
        }

        public static async void export_segments (
            string input_path,
            string output_path,
            GenericArray<Segment> segments,
            bool lossless,
            Cancellable? cancellable = null
        ) throws Error {
            if (segments.length == 0) {
                throw new TrimmerError.INVALID_RANGE ("No hay segmentos para exportar.");
            }

            if (segments.length == 1) {
                var seg = segments[0];
                if (lossless) {
                    yield trim_lossless (input_path, output_path, seg.start_sec, seg.end_sec, cancellable);
                } else {
                    yield trim_accurate (input_path, output_path, seg.start_sec, seg.end_sec, cancellable);
                }
                return;
            }

            string ext = ".mp4";
            string base_out = Path.get_basename (output_path);
            int dot = base_out.last_index_of_char ('.');
            if (dot > 0 && dot + 1 < base_out.length) {
                ext = base_out.substring (dot);
            }

            string temp_dir = DirUtils.make_tmp ("snipcut_concat_XXXXXX");
            try {
                var list_builder = new StringBuilder ();
                for (int i = 0; i < segments.length; i++) {
                    var seg = segments[i];
                    validate_range (seg.start_sec, seg.end_sec);
                    string part_path = Path.build_filename (temp_dir, "part_%03d%s".printf (i, ext));

                    if (lossless) {
                        yield trim_lossless (input_path, part_path, seg.start_sec, seg.end_sec, cancellable);
                    } else {
                        yield trim_accurate (input_path, part_path, seg.start_sec, seg.end_sec, cancellable);
                    }
                    list_builder.append ("file '%s'\n".printf (escape_concat_path (part_path)));
                }

                string list_path = Path.build_filename (temp_dir, "concat_list.txt");
                FileUtils.set_contents (list_path, list_builder.str);

                string[] concat_argv = {
                    "ffmpeg",
                    "-y",
                    "-f", "concat",
                    "-safe", "0",
                    "-i", list_path,
                    "-c", "copy",
                    output_path
                };
                yield run_ffmpeg (concat_argv, cancellable);
            } finally {
                cleanup_dir (temp_dir);
            }
        }
    }
}
