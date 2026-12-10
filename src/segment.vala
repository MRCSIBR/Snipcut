namespace Snipcut {
    public class Segment : Object {
        public double start_sec { get; set; default = 0.0; }
        public double end_sec { get; set; default = 0.0; }

        public double duration_sec {
            get { return double.max (0.0, end_sec - start_sec); }
        }

        public Segment (double start_sec, double end_sec) {
            this.start_sec = round_ms (start_sec < 0.0 ? 0.0 : start_sec);
            this.end_sec = round_ms (end_sec < this.start_sec ? this.start_sec : end_sec);
        }

        public static double round_ms (double seconds) {
            return Math.round (seconds * 1000.0) / 1000.0;
        }

        public static string format_ms (double seconds) {
            double clamped = seconds < 0.0 ? 0.0 : seconds;
            int64 total_ms = (int64) Math.round (clamped * 1000.0);
            int mins = (int) (total_ms / 60000);
            int secs = (int) ((total_ms % 60000) / 1000);
            int ms = (int) (total_ms % 1000);
            return "%02d:%02d.%03d".printf (mins, secs, ms);
        }

        public static string format_ruler (double seconds) {
            double clamped = seconds < 0.0 ? 0.0 : seconds;
            int64 total_s = (int64) Math.round (clamped);
            int mins = (int) (total_s / 60);
            int secs = (int) (total_s % 60);
            return "%02d:%02d".printf (mins, secs);
        }

        public static bool try_parse_timecode (string raw, out double seconds) {
            seconds = 0.0;
            string text = raw.strip ().replace (",", ".");
            if (text.length == 0) {
                return false;
            }

            string[] parts = text.split (":");
            if (parts.length == 1) {
                double val = 0.0;
                if (!double.try_parse (parts[0], out val) || val < 0.0) {
                    return false;
                }
                seconds = round_ms (val);
                return true;
            }
            if (parts.length == 2) {
                int64 mins = 0;
                double secs = 0.0;
                if (!int64.try_parse (parts[0], out mins) || mins < 0) {
                    return false;
                }
                if (!double.try_parse (parts[1], out secs) || secs < 0.0) {
                    return false;
                }
                seconds = round_ms (((double) mins * 60.0) + secs);
                return true;
            }
            if (parts.length == 3) {
                int64 hrs = 0;
                int64 mins = 0;
                double secs = 0.0;
                if (!int64.try_parse (parts[0], out hrs) || hrs < 0) {
                    return false;
                }
                if (!int64.try_parse (parts[1], out mins) || mins < 0) {
                    return false;
                }
                if (!double.try_parse (parts[2], out secs) || secs < 0.0) {
                    return false;
                }
                seconds = round_ms (((double) hrs * 3600.0) + ((double) mins * 60.0) + secs);
                return true;
            }
            return false;
        }
    }
}
