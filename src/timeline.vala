namespace Snipcut {
    public class Timeline : Gtk.Widget {
        private enum DragMode {
            NONE,
            SEG_START,
            SEG_END,
            PLAYHEAD
        }

        private const float PAD_X = 16.0f;
        private const float RULER_Y = 24.0f;
        private const float STRIP_Y = 38.0f;
        private const float STRIP_H = 48.0f;
        private const float HANDLE_W = 10.0f;
        private const double HIT_RADIUS = 12.0;
        private const double MIN_GAP_SEC = 0.050;

        private double _duration_sec = 0.0;
        private double _position_sec = 0.0;
        private double _zoom_level = 1.0;
        private int _active_index = -1;

        private GenericArray<Segment> _segments = new GenericArray<Segment> ();
        private GenericArray<Gdk.Texture> _thumbnails = new GenericArray<Gdk.Texture> ();

        private DragMode drag_mode = DragMode.NONE;
        private int drag_seg_index = -1;
        private double drag_start_x = 0.0;

        public bool is_dragging {
            get { return drag_mode != DragMode.NONE; }
        }

        public signal void seek_requested (double seconds);
        public signal void segment_selected (int index);
        public signal void segment_changed (int index, double start_sec, double end_sec);

        public double duration_sec {
            get { return _duration_sec; }
            set {
                _duration_sec = value < 0.0 ? 0.0 : value;
                _position_sec = clamp_sec (_position_sec);
                queue_draw ();
            }
        }

        public double position_sec {
            get { return _position_sec; }
            set {
                _position_sec = clamp_sec (value);
                queue_draw ();
            }
        }

        construct {
            height_request = 114;
            hexpand = true;
            focusable = false;

            var style_manager = Adw.StyleManager.get_default ();
            style_manager.notify["accent-color"].connect (queue_draw);
            style_manager.notify["dark"].connect (queue_draw);

            var drag = new Gtk.GestureDrag ();
            drag.set_button (1);
            drag.drag_begin.connect (on_drag_begin);
            drag.drag_update.connect (on_drag_update);
            drag.drag_end.connect (on_drag_end);
            add_controller (drag);

            var motion = new Gtk.EventControllerMotion ();
            motion.motion.connect (on_motion);
            motion.leave.connect (on_leave);
            add_controller (motion);
        }

        public void set_segments (GenericArray<Segment> segments, int active_index) {
            _segments = segments;
            _active_index = active_index;
            queue_draw ();
        }

        public void set_thumbnails (GenericArray<Gdk.Texture> textures) {
            _thumbnails = textures;
            queue_draw ();
        }

        public void set_zoom (double zoom, int viewport_width) {
            _zoom_level = zoom < 1.0 ? 1.0 : (zoom > 8.0 ? 8.0 : zoom);
            if (_zoom_level <= 1.01) {
                width_request = -1;
            } else {
                int base_w = viewport_width > 300 ? viewport_width : 880;
                width_request = (int) Math.round ((double) base_w * _zoom_level);
            }
            queue_draw ();
        }

        public void reset () {
            _duration_sec = 0.0;
            _position_sec = 0.0;
            _active_index = -1;
            _segments = new GenericArray<Segment> ();
            _thumbnails = new GenericArray<Gdk.Texture> ();
            drag_mode = DragMode.NONE;
            drag_seg_index = -1;
            width_request = -1;
            queue_draw ();
        }

        private double clamp_sec (double sec) {
            if (_duration_sec <= 0.0) {
                return 0.0;
            }
            if (sec < 0.0) {
                return 0.0;
            }
            if (sec > _duration_sec) {
                return _duration_sec;
            }
            return sec;
        }

        private float track_width () {
            float w = (float) get_width () - (2.0f * PAD_X);
            return w > 1.0f ? w : 1.0f;
        }

        private float sec_to_x (double sec) {
            if (_duration_sec <= 0.0) {
                return PAD_X;
            }
            return PAD_X + (float) ((clamp_sec (sec) / _duration_sec) * track_width ());
        }

        private double x_to_sec (double x) {
            if (_duration_sec <= 0.0) {
                return 0.0;
            }
            double rel = (x - PAD_X) / (double) track_width ();
            if (rel < 0.0) {
                rel = 0.0;
            } else if (rel > 1.0) {
                rel = 1.0;
            }
            return Segment.round_ms (rel * _duration_sec);
        }

        private void hit_test (double x, double y, out DragMode mode, out int seg_idx) {
            mode = DragMode.NONE;
            seg_idx = -1;
            if (_duration_sec <= 0.0) {
                return;
            }

            if (y < STRIP_Y) {
                mode = DragMode.PLAYHEAD;
                return;
            }

            double best_dist = HIT_RADIUS + 1.0;
            for (int i = 0; i < _segments.length; i++) {
                var seg = _segments[i];
                double d_start = Math.fabs (x - sec_to_x (seg.start_sec));
                double d_end = Math.fabs (x - sec_to_x (seg.end_sec));
                double bonus = (i == _active_index) ? 1.5 : 0.0;

                if (d_start <= HIT_RADIUS && (d_start - bonus) < best_dist) {
                    best_dist = d_start - bonus;
                    mode = DragMode.SEG_START;
                    seg_idx = i;
                }
                if (d_end <= HIT_RADIUS && (d_end - bonus) < best_dist) {
                    best_dist = d_end - bonus;
                    mode = DragMode.SEG_END;
                    seg_idx = i;
                }
            }
            if (mode != DragMode.NONE) {
                return;
            }

            for (int i = 0; i < _segments.length; i++) {
                var seg = _segments[i];
                float xs = sec_to_x (seg.start_sec);
                float xe = sec_to_x (seg.end_sec);
                if (x >= xs && x <= xe && y >= STRIP_Y && y <= (STRIP_Y + STRIP_H + 22.0)) {
                    seg_idx = i;
                    break;
                }
            }
            mode = DragMode.PLAYHEAD;
        }

        private void apply_drag (double x) {
            double sec = x_to_sec (x);
            if (drag_mode == DragMode.SEG_START && drag_seg_index >= 0 && drag_seg_index < _segments.length) {
                var seg = _segments[drag_seg_index];
                double min_bound = (drag_seg_index > 0) ? _segments[drag_seg_index - 1].end_sec : 0.0;
                double max_bound = double.max (min_bound, seg.end_sec - MIN_GAP_SEC);
                double next_start = sec < min_bound ? min_bound : (sec > max_bound ? max_bound : sec);
                seg.start_sec = Segment.round_ms (next_start);
                _position_sec = seg.start_sec;
                segment_changed (drag_seg_index, seg.start_sec, seg.end_sec);
                seek_requested (seg.start_sec);
                queue_draw ();
            } else if (drag_mode == DragMode.SEG_END && drag_seg_index >= 0 && drag_seg_index < _segments.length) {
                var seg = _segments[drag_seg_index];
                double max_bound = (drag_seg_index + 1 < _segments.length)
                    ? _segments[drag_seg_index + 1].start_sec
                    : _duration_sec;
                double min_bound = double.min (max_bound, seg.start_sec + MIN_GAP_SEC);
                double next_end = sec < min_bound ? min_bound : (sec > max_bound ? max_bound : sec);
                seg.end_sec = Segment.round_ms (next_end);
                _position_sec = seg.end_sec;
                segment_changed (drag_seg_index, seg.start_sec, seg.end_sec);
                seek_requested (seg.end_sec);
                queue_draw ();
            } else if (drag_mode == DragMode.PLAYHEAD) {
                _position_sec = sec;
                seek_requested (_position_sec);
                queue_draw ();
            }
        }

        private void on_drag_begin (double start_x, double start_y) {
            if (_duration_sec <= 0.0) {
                drag_mode = DragMode.NONE;
                return;
            }
            drag_start_x = start_x;
            DragMode mode;
            int idx;
            hit_test (start_x, start_y, out mode, out idx);
            drag_mode = mode;
            drag_seg_index = idx;

            if (idx >= 0 && idx != _active_index) {
                _active_index = idx;
                segment_selected (idx);
            }
            apply_drag (start_x);
        }

        private void on_drag_update (double offset_x, double offset_y) {
            if (drag_mode == DragMode.NONE) {
                return;
            }
            apply_drag (drag_start_x + offset_x);
        }

        private void on_drag_end (double offset_x, double offset_y) {
            drag_mode = DragMode.NONE;
            drag_seg_index = -1;
            queue_draw ();
        }

        private void on_motion (double x, double y) {
            if (_duration_sec <= 0.0) {
                set_cursor_from_name (null);
                return;
            }
            DragMode mode;
            int idx;
            hit_test (x, y, out mode, out idx);
            if (mode == DragMode.SEG_START || mode == DragMode.SEG_END) {
                set_cursor_from_name ("ew-resize");
            } else {
                set_cursor_from_name ("pointer");
            }
        }

        private void on_leave () {
            if (drag_mode == DragMode.NONE) {
                set_cursor_from_name (null);
            }
        }

        private static Graphene.Rect make_rect (float x, float y, float w, float h) {
            var r = Graphene.Rect ();
            r.init (x, y, w, h);
            return r;
        }

        private static Gdk.RGBA with_alpha (Gdk.RGBA c, float alpha) {
            return Gdk.RGBA () { red = c.red, green = c.green, blue = c.blue, alpha = alpha };
        }

        private static Gdk.RGBA brighten (Gdk.RGBA c, float factor) {
            return Gdk.RGBA () {
                red = c.red + ((1.0f - c.red) * factor),
                green = c.green + ((1.0f - c.green) * factor),
                blue = c.blue + ((1.0f - c.blue) * factor),
                alpha = c.alpha
            };
        }

        private Gdk.RGBA resolve_accent () {
            var accent = Adw.StyleManager.get_default ().get_accent_color_rgba ();
            if (accent.alpha <= 0.01f) {
                return Gdk.RGBA () { red = 0.32f, green = 0.58f, blue = 0.89f, alpha = 1.0f };
            }
            return with_alpha (accent, 1.0f);
        }

        private static void draw_rounded_box (
            Gtk.Snapshot snapshot,
            float x,
            float y,
            float w,
            float h,
            float radius,
            Gdk.RGBA color
        ) {
            if (w <= 0.0f || h <= 0.0f) {
                return;
            }
            var bounds = make_rect (x, y, w, h);
            var rrect = Gsk.RoundedRect ();
            rrect.init_from_rect (bounds, radius);
            snapshot.push_rounded_clip (rrect);
            snapshot.append_color (color, bounds);
            snapshot.pop ();
        }

        private void draw_text_at (
            Gtk.Snapshot snapshot,
            string text,
            string font_str,
            float x,
            float y,
            Gdk.RGBA color,
            bool center_x
        ) {
            var layout = create_pango_layout (text);
            layout.set_font_description (Pango.FontDescription.from_string (font_str));
            int tw = 0;
            int th = 0;
            layout.get_pixel_size (out tw, out th);

            float draw_x = center_x ? (x - ((float) tw / 2.0f)) : x;
            snapshot.save ();
            var pt = Graphene.Point ();
            pt.init (draw_x, y);
            snapshot.translate (pt);
            snapshot.append_layout (layout, color);
            snapshot.restore ();
        }

        private void draw_playhead_pill (Gtk.Snapshot snapshot, float x_pos, double seconds) {
            string label = Segment.format_ms (seconds);
            var layout = create_pango_layout (label);
            layout.set_font_description (Pango.FontDescription.from_string ("Sans Bold 8"));
            int tw = 0;
            int th = 0;
            layout.get_pixel_size (out tw, out th);

            float pad_x = 8.0f;
            float pad_y = 3.0f;
            float box_w = (float) tw + (2.0f * pad_x);
            float box_h = (float) th + (2.0f * pad_y);

            float widget_w = (float) get_width ();
            float bx = x_pos - (box_w / 2.0f);
            if (bx < 4.0f) {
                bx = 4.0f;
            } else if (bx + box_w > widget_w - 4.0f) {
                bx = widget_w - box_w - 4.0f;
            }
            float by = 2.0f;

            var pill_bg = Gdk.RGBA () { red = 0.94f, green = 0.96f, blue = 0.98f, alpha = 0.98f };
            var pill_fg = Gdk.RGBA () { red = 0.08f, green = 0.11f, blue = 0.16f, alpha = 1.0f };
            draw_rounded_box (snapshot, bx, by, box_w, box_h, 5.0f, pill_bg);

            snapshot.save ();
            var pt = Graphene.Point ();
            pt.init (bx + pad_x, by + pad_y);
            snapshot.translate (pt);
            snapshot.append_layout (layout, pill_fg);
            snapshot.restore ();
        }

        private double choose_ruler_step (float tw) {
            if (_duration_sec <= 0.0) {
                return 10.0;
            }
            double[] candidates = { 1.0, 2.0, 5.0, 10.0, 12.0, 15.0, 20.0, 30.0, 60.0, 120.0, 300.0 };
            foreach (double step in candidates) {
                double px_per_step = (step / _duration_sec) * (double) tw;
                if (px_per_step >= 78.0) {
                    return step;
                }
            }
            return _duration_sec / 4.0;
        }

        public override void snapshot (Gtk.Snapshot snapshot) {
            float tw = track_width ();
            var fg = get_color ();
            var accent = resolve_accent ();
            var accent_bright = brighten (accent, 0.20f);
            var tick_color = with_alpha (fg, 0.35f);
            var label_color = with_alpha (fg, 0.58f);

            if (_duration_sec > 0.0) {
                double major_step = choose_ruler_step (tw);
                double minor_step = major_step / 4.0;

                for (double t = 0.0; t <= _duration_sec + 0.001; t += minor_step) {
                    float tx = sec_to_x (t);
                    bool is_major = Math.fabs ((t / major_step) - Math.round (t / major_step)) < 0.02;
                    float tick_h = is_major ? 8.0f : 4.0f;
                    snapshot.append_color (tick_color, make_rect (tx - 0.5f, RULER_Y + (8.0f - tick_h), 1.0f, tick_h));
                    if (is_major) {
                        draw_text_at (
                            snapshot,
                            Segment.format_ruler (t),
                            "Sans 8",
                            tx,
                            8.0f,
                            label_color,
                            t > 0.01 && t < (_duration_sec - 0.01)
                        );
                    }
                }
            }

            var strip_bounds = make_rect (PAD_X, STRIP_Y, tw, STRIP_H);
            var strip_rrect = Gsk.RoundedRect ();
            strip_rrect.init_from_rect (strip_bounds, 6.0f);
            snapshot.push_rounded_clip (strip_rrect);

            snapshot.append_color (with_alpha (fg, 0.10f), strip_bounds);

            if (_thumbnails.length > 0) {
                float tile_w = tw / (float) _thumbnails.length;
                for (int i = 0; i < _thumbnails.length; i++) {
                    float tile_x = PAD_X + ((float) i * tile_w);
                    snapshot.append_texture (_thumbnails[i], make_rect (tile_x, STRIP_Y, tile_w + 0.5f, STRIP_H));
                }
            }

            var dim_mask = Gdk.RGBA () { red = 0.06f, green = 0.08f, blue = 0.12f, alpha = 0.62f };
            snapshot.append_color (dim_mask, strip_bounds);

            for (int i = 0; i < _segments.length; i++) {
                var seg = _segments[i];
                float xs = sec_to_x (seg.start_sec);
                float xe = sec_to_x (seg.end_sec);
                if (xe <= xs) {
                    continue;
                }
                var seg_rect = make_rect (xs, STRIP_Y, xe - xs, STRIP_H);
                snapshot.push_clip (seg_rect);
                if (_thumbnails.length > 0) {
                    float tile_w = tw / (float) _thumbnails.length;
                    for (int j = 0; j < _thumbnails.length; j++) {
                        float tile_x = PAD_X + ((float) j * tile_w);
                        snapshot.append_texture (_thumbnails[j], make_rect (tile_x, STRIP_Y, tile_w + 0.5f, STRIP_H));
                    }
                } else {
                    snapshot.append_color (with_alpha (accent, 0.25f), seg_rect);
                }
                snapshot.append_color (with_alpha (accent, (i == _active_index) ? 0.16f : 0.08f), seg_rect);
                snapshot.pop ();
            }
            snapshot.pop ();

            if (_duration_sec <= 0.0) {
                return;
            }

            for (int i = 0; i < _segments.length; i++) {
                var seg = _segments[i];
                float xs = sec_to_x (seg.start_sec);
                float xe = sec_to_x (seg.end_sec);
                if (xe < xs) {
                    continue;
                }
                bool is_active = (i == _active_index);
                var frame_color = is_active ? accent_bright : with_alpha (accent, 0.80f);

                snapshot.append_color (frame_color, make_rect (xs, STRIP_Y, xe - xs, 2.5f));
                snapshot.append_color (frame_color, make_rect (xs, STRIP_Y + STRIP_H - 2.5f, xe - xs, 2.5f));

                var grip_col = Gdk.RGBA () { red = 0.08f, green = 0.12f, blue = 0.18f, alpha = 0.72f };
                draw_rounded_box (snapshot, xs - (HANDLE_W / 2.0f), STRIP_Y - 1.0f, HANDLE_W, STRIP_H + 2.0f, 4.0f, frame_color);
                snapshot.append_color (grip_col, make_rect (xs - 1.0f, STRIP_Y + 14.0f, 2.0f, STRIP_H - 28.0f));

                draw_rounded_box (snapshot, xe - (HANDLE_W / 2.0f), STRIP_Y - 1.0f, HANDLE_W, STRIP_H + 2.0f, 4.0f, frame_color);
                snapshot.append_color (grip_col, make_rect (xe - 1.0f, STRIP_Y + 14.0f, 2.0f, STRIP_H - 28.0f));

                string badge_txt = "%02d".printf (i + 1);
                var badge_bg = is_active ? with_alpha (accent, 0.28f) : with_alpha (fg, 0.14f);
                var badge_fg = is_active ? accent_bright : with_alpha (fg, 0.78f);
                float bx = xs - 2.0f;
                float by = STRIP_Y + STRIP_H + 6.0f;
                draw_rounded_box (snapshot, bx, by, 24.0f, 17.0f, 4.0f, badge_bg);
                draw_text_at (snapshot, badge_txt, "Sans Bold 8", bx + 12.0f, by + 2.0f, badge_fg, true);
            }

            float x_pos = sec_to_x (_position_sec);
            var playhead_col = Gdk.RGBA () { red = 0.96f, green = 0.98f, blue = 1.0f, alpha = 0.96f };
            snapshot.append_color (playhead_col, make_rect (x_pos - 1.0f, RULER_Y - 2.0f, 2.0f, (STRIP_Y - RULER_Y) + STRIP_H + 14.0f));
            draw_playhead_pill (snapshot, x_pos, _position_sec);
        }
    }
}
