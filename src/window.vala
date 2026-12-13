namespace Snipcut {
    [GtkTemplate (ui = "/io/github/MRCSIBR/Snipcut/ui/window.ui")]
    public class Window : Adw.ApplicationWindow {
        private const double MIN_SEGMENT_SEC = 0.050;

        [GtkChild]
        private unowned Gtk.Button open_btn;

        [GtkChild]
        private unowned Adw.WindowTitle window_title;

        [GtkChild]
        private unowned Gtk.Button export_btn;

        [GtkChild]
        private unowned Gtk.MenuButton menu_btn;

        [GtkChild]
        private unowned Adw.ToastOverlay toast_overlay;

        [GtkChild]
        private unowned Gtk.Stack video_stack;

        [GtkChild]
        private unowned Gtk.Picture video_picture;

        [GtkChild]
        private unowned Gtk.Box preview_badge;

        [GtkChild]
        private unowned Gtk.Label current_time_label;

        [GtkChild]
        private unowned Gtk.Label total_time_label;

        [GtkChild]
        private unowned Gtk.Button prev_seg_btn;

        [GtkChild]
        private unowned Gtk.Button play_btn;

        [GtkChild]
        private unowned Gtk.Button next_seg_btn;

        [GtkChild]
        private unowned Gtk.ToggleButton loop_btn;

        [GtkChild]
        private unowned Gtk.Button mute_btn;

        [GtkChild]
        private unowned Gtk.Button fullscreen_btn;

        [GtkChild]
        private unowned Gtk.Label segment_count_badge;

        [GtkChild]
        private unowned Gtk.ListBox segments_list;

        [GtkChild]
        private unowned Gtk.Button add_segment_btn;

        [GtkChild]
        private unowned Gtk.Label active_seg_label;

        [GtkChild]
        private unowned Gtk.Entry start_entry;

        [GtkChild]
        private unowned Gtk.Entry end_entry;

        [GtkChild]
        private unowned Gtk.Button split_btn;

        [GtkChild]
        private unowned Gtk.Button zoom_out_btn;

        [GtkChild]
        private unowned Gtk.Scale zoom_scale;

        [GtkChild]
        private unowned Gtk.Adjustment zoom_adj;

        [GtkChild]
        private unowned Gtk.Button zoom_in_btn;

        [GtkChild]
        private unowned Gtk.ScrolledWindow timeline_scroll;

        [GtkChild]
        private unowned Timeline timeline;

        [GtkChild]
        private unowned Gtk.Label metadata_label;

        [GtkChild]
        private unowned Gtk.Label output_duration_label;

        private GLib.File? current_file = null;
        private Gtk.MediaFile? media_file = null;
        private Cancellable? inspect_cancellable = null;

        private ulong duration_handler_id = 0;
        private ulong prepared_handler_id = 0;
        private ulong timestamp_handler_id = 0;
        private ulong playing_handler_id = 0;
        private ulong ended_handler_id = 0;
        private ulong muted_handler_id = 0;
        private uint playback_timer_id = 0;

        private GenericArray<Segment> segments = new GenericArray<Segment> ();
        private int active_segment_index = -1;
        private bool auto_initialized = false;
        private bool thumbnails_started = false;
        private bool rebuilding_list = false;
        private bool loop_segment = true;
        private bool stop_at_seg_end = false;
        private bool loop_seek_pending = false;
        private bool user_wants_playing = false;
        private bool is_exporting = false;
        private int64 last_loop_seek_us = 0;

        static construct {
            typeof (Timeline).ensure ();
        }

        public Window (Gtk.Application app) {
            Object (application: app);

            install_custom_css ();
            setup_window_actions ();
            setup_drop_target ();

            timeline.seek_requested.connect (on_timeline_seek_requested);
            timeline.segment_selected.connect (on_timeline_segment_selected);
            timeline.segment_changed.connect (on_timeline_segment_changed);

            var click = new Gtk.GestureClick ();
            click.set_button (1);
            click.released.connect ((n_press, x, y) => {
                if (media_file != null && !is_exporting) {
                    toggle_playback ();
                }
            });
            video_picture.add_controller (click);

            var key_controller = new Gtk.EventControllerKey ();
            key_controller.propagation_phase = Gtk.PropagationPhase.CAPTURE;
            key_controller.key_pressed.connect (on_key_pressed);
            ((Gtk.Widget) this).add_controller (key_controller);

            this.close_request.connect (() => {
                cancel_inspection ();
                release_media_file ();
                return false;
            });

            video_stack.visible_child_name = "empty";
            update_all_ui ();
        }

        private void install_custom_css () {
            var provider = new Gtk.CssProvider ();
            provider.load_from_resource ("/io/github/MRCSIBR/Snipcut/style.css");
            var display = Gdk.Display.get_default ();
            if (display != null) {
                Gtk.StyleContext.add_provider_for_display (
                    display,
                    provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
                );
            }
        }

        private void setup_window_actions () {
            var about_action = new GLib.SimpleAction ("about", null);
            about_action.activate.connect (() => {
                show_about_dialog ();
            });
            this.add_action (about_action);

            var shortcuts_action = new GLib.SimpleAction ("shortcuts", null);
            shortcuts_action.activate.connect (() => {
                show_shortcuts_dialog ();
            });
            this.add_action (shortcuts_action);
        }

        private void setup_drop_target () {
            var drop_target = new Gtk.DropTarget (typeof (GLib.File), Gdk.DragAction.COPY);
            drop_target.enter.connect ((x, y) => {
                if (!is_exporting) {
                    video_stack.add_css_class ("drop-hover");
                }
                return Gdk.DragAction.COPY;
            });
            drop_target.leave.connect (() => {
                video_stack.remove_css_class ("drop-hover");
            });
            drop_target.drop.connect ((val, x, y) => {
                video_stack.remove_css_class ("drop-hover");
                if (is_exporting) {
                    return false;
                }
                var file = val.get_object () as GLib.File;
                if (file == null) {
                    return false;
                }
                load_media_file (file);
                return true;
            });
            ((Gtk.Widget) this).add_controller (drop_target);
        }

        private void show_about_dialog () {
            var about = new Adw.AboutDialog ();
            about.application_name = "Snipcut";
            about.application_icon = Config.APP_ID;
            about.developer_name = "MRCSIBR";
            about.version = Config.VERSION;
            about.comments = _("Native Linux video trimmer with multi-segment editing, GStreamer and FFmpeg.");
            about.website = "https://github.com/MRCSIBR/Snipcut";
            about.issue_url = "https://github.com/MRCSIBR/Snipcut/issues";
            about.license_type = Gtk.License.GPL_3_0;
            about.add_link (_("Support on Ko-fi"), "https://ko-fi.com/marcos_dev");
            about.present (this);
        }

        private void add_shortcut_row (Adw.PreferencesGroup group, string title, string keys) {
            var row = new Adw.ActionRow ();
            row.title = title;
            var key_lbl = new Gtk.Label (keys);
            key_lbl.valign = Gtk.Align.CENTER;
            key_lbl.add_css_class ("keycap");
            key_lbl.add_css_class ("numeric");
            row.add_suffix (key_lbl);
            group.add (row);
        }

        private void show_shortcuts_dialog () {
            var dialog = new Adw.Dialog ();
            dialog.title = _("Keyboard Shortcuts");
            dialog.content_width = 440;
            dialog.content_height = 500;

            var toolbar = new Adw.ToolbarView ();
            toolbar.add_top_bar (new Adw.HeaderBar ());

            var page = new Adw.PreferencesPage ();

            var playback_group = new Adw.PreferencesGroup ();
            playback_group.title = _("Playback");
            add_shortcut_row (playback_group, _("Play / Pause"), _("Space"));
            add_shortcut_row (playback_group, _("Loop active segment"), "L");
            add_shortcut_row (playback_group, _("Mute / Unmute"), "M");
            add_shortcut_row (playback_group, _("Fullscreen"), "F");
            add_shortcut_row (playback_group, _("Jump ±1 second"), "← / →");
            add_shortcut_row (playback_group, _("Fine nudge ±100 ms / ±10 ms / ±1 ms"), "Shift / Alt / Ctrl+Shift + ←/→");
            page.add (playback_group);

            var edit_group = new Adw.PreferencesGroup ();
            edit_group.title = _("Editing & Files");
            add_shortcut_row (edit_group, _("Mark segment start"), "I");
            add_shortcut_row (edit_group, _("Mark segment end"), "O");
            add_shortcut_row (edit_group, _("Split segment here"), "S");
            add_shortcut_row (edit_group, _("Open video"), "Ctrl + O");
            add_shortcut_row (edit_group, _("Export"), "Ctrl + E");
            add_shortcut_row (edit_group, _("View shortcuts"), "F1");
            page.add (edit_group);

            toolbar.content = page;
            dialog.child = toolbar;
            dialog.present (this);
        }

        private void cancel_inspection () {
            if (inspect_cancellable != null) {
                inspect_cancellable.cancel ();
                inspect_cancellable = null;
            }
        }

        private void stop_playback_timer () {
            if (playback_timer_id != 0) {
                GLib.Source.remove (playback_timer_id);
                playback_timer_id = 0;
            }
        }

        private void ensure_playback_timer () {
            if (playback_timer_id == 0) {
                playback_timer_id = GLib.Timeout.add (16, on_playback_tick);
            }
        }

        private Segment? get_active_segment () {
            if (active_segment_index >= 0 && active_segment_index < segments.length) {
                return segments[active_segment_index];
            }
            return null;
        }

        private double get_duration_sec () {
            if (media_file == null || media_file.duration <= 0) {
                return 0.0;
            }
            return (double) media_file.duration / 1000000.0;
        }

        private double get_current_position_sec () {
            if (media_file == null) {
                return 0.0;
            }
            return (double) media_file.timestamp / 1000000.0;
        }

        private void sync_playback_buttons (bool playing) {
            bool has_video = (current_file != null && !is_exporting);
            play_btn.sensitive = has_video;
            play_btn.icon_name = playing
                ? "media-playback-pause-symbolic"
                : "media-playback-start-symbolic";
            play_btn.tooltip_text = playing
                ? _("Pause (Space)")
                : _("Play (Space)");
        }

        private void release_media_file () {
            stop_playback_timer ();
            user_wants_playing = false;
            loop_seek_pending = false;
            if (media_file != null) {
                if (duration_handler_id != 0) {
                    SignalHandler.disconnect (media_file, duration_handler_id);
                    duration_handler_id = 0;
                }
                if (prepared_handler_id != 0) {
                    SignalHandler.disconnect (media_file, prepared_handler_id);
                    prepared_handler_id = 0;
                }
                if (timestamp_handler_id != 0) {
                    SignalHandler.disconnect (media_file, timestamp_handler_id);
                    timestamp_handler_id = 0;
                }
                if (playing_handler_id != 0) {
                    SignalHandler.disconnect (media_file, playing_handler_id);
                    playing_handler_id = 0;
                }
                if (ended_handler_id != 0) {
                    SignalHandler.disconnect (media_file, ended_handler_id);
                    ended_handler_id = 0;
                }
                if (muted_handler_id != 0) {
                    SignalHandler.disconnect (media_file, muted_handler_id);
                    muted_handler_id = 0;
                }
                media_file.pause ();
                media_file.clear ();
                media_file = null;
            }
            video_picture.paintable = null;
        }

        private void load_media_file (GLib.File file) {
            cancel_inspection ();
            release_media_file ();

            current_file = file;
            segments = new GenericArray<Segment> ();
            active_segment_index = -1;
            auto_initialized = false;
            thumbnails_started = false;
            user_wants_playing = false;
            stop_at_seg_end = false;
            loop_seek_pending = false;
            last_loop_seek_us = 0;

            zoom_adj.value = 1.0;
            timeline.reset ();

            string? basename = file.get_basename ();
            window_title.subtitle = basename != null ? basename : _("Video");
            video_stack.visible_child_name = "video";
            preview_badge.visible = true;
            metadata_label.label = _("Probing metadata…");

            media_file = Gtk.MediaFile.for_file (file);
            media_file.loop = false;
            video_picture.paintable = media_file;

            duration_handler_id = media_file.notify["duration"].connect (on_media_duration_ready);
            prepared_handler_id = media_file.notify["prepared"].connect (on_media_duration_ready);
            timestamp_handler_id = media_file.notify["timestamp"].connect (on_media_timestamp_changed);
            playing_handler_id = media_file.notify["playing"].connect (on_media_playing_changed);
            ended_handler_id = media_file.notify["ended"].connect (on_media_ended_changed);
            muted_handler_id = media_file.notify["muted"].connect (on_media_muted_changed);

            inspect_cancellable = new Cancellable ();
            string? local_path = file.get_path ();
            if (local_path != null) {
                probe_metadata_async.begin (local_path, inspect_cancellable);
            }

            on_media_duration_ready ();
            on_media_playing_changed ();
            on_media_muted_changed ();
            update_all_ui ();
        }

        private async void probe_metadata_async (string path, Cancellable cancellable) {
            var meta = yield MediaInspector.probe_video (path, cancellable);
            if (!cancellable.is_cancelled ()) {
                metadata_label.label = meta.to_summary ();
            }
        }

        private async void load_thumbnails_async (string path, double dur_sec, Cancellable cancellable) {
            var thumbs = yield MediaInspector.extract_thumbnails (path, dur_sec, 14, cancellable);
            if (!cancellable.is_cancelled () && thumbs.length > 0) {
                timeline.set_thumbnails (thumbs);
            }
        }

        private void on_media_duration_ready () {
            double dur_sec = get_duration_sec ();
            if (dur_sec <= 0.0) {
                return;
            }
            timeline.duration_sec = dur_sec;
            total_time_label.label = Segment.format_ms (dur_sec);

            if (!auto_initialized) {
                auto_initialized = true;
                segments = new GenericArray<Segment> ();
                segments.add (new Segment (0.0, dur_sec));
                active_segment_index = 0;
                rebuild_segments_list ();
                update_all_ui ();
            }

            if (!thumbnails_started && current_file != null && inspect_cancellable != null) {
                string? local_path = current_file.get_path ();
                if (local_path != null) {
                    thumbnails_started = true;
                    load_thumbnails_async.begin (local_path, dur_sec, inspect_cancellable);
                }
            }
        }

        private void enforce_segment_bounds (double pos_sec) {
            if (media_file == null || !user_wants_playing || timeline.is_dragging) {
                return;
            }
            var seg = get_active_segment ();
            if (seg == null || seg.duration_sec <= 0.0) {
                return;
            }

            int64 now_us = GLib.get_monotonic_time ();
            double rearm_threshold = seg.end_sec - double.min (0.180, seg.duration_sec * 0.40);

            if (loop_seek_pending) {
                if (pos_sec < rearm_threshold || (now_us - last_loop_seek_us) > 1500000) {
                    loop_seek_pending = false;
                } else {
                    return;
                }
            }

            if (media_file.seeking || !media_file.playing) {
                return;
            }

            if (pos_sec >= (seg.end_sec - 0.025)) {
                if (loop_segment) {
                    loop_seek_pending = true;
                    last_loop_seek_us = now_us;
                    seek_to_sec (seg.start_sec);
                } else if (stop_at_seg_end) {
                    stop_at_seg_end = false;
                    pause_playback ();
                    seek_to_sec (seg.end_sec);
                }
            }
        }

        private bool on_playback_tick () {
            if (media_file == null || !user_wants_playing) {
                playback_timer_id = 0;
                if (media_file != null && media_file.playing) {
                    media_file.set_playing (false);
                }
                sync_playback_buttons (false);
                return GLib.Source.REMOVE;
            }

            int64 now_us = GLib.get_monotonic_time ();
            if (!media_file.playing && !media_file.seeking && (now_us - last_loop_seek_us) > 250000) {
                if (media_file.ended && !loop_segment) {
                    pause_playback ();
                    return GLib.Source.REMOVE;
                }
                media_file.set_playing (true);
            }

            if (!timeline.is_dragging) {
                double pos_sec = (double) media_file.timestamp / 1000000.0;
                if (!loop_seek_pending) {
                    timeline.position_sec = pos_sec;
                    current_time_label.label = Segment.format_ms (pos_sec);
                }
                enforce_segment_bounds (pos_sec);
            }
            return GLib.Source.CONTINUE;
        }

        private void on_media_timestamp_changed () {
            if (media_file == null || timeline.is_dragging) {
                return;
            }
            double pos_sec = (double) media_file.timestamp / 1000000.0;
            if (!loop_seek_pending) {
                timeline.position_sec = pos_sec;
                current_time_label.label = Segment.format_ms (pos_sec);
            }
            enforce_segment_bounds (pos_sec);
        }

        private void on_media_ended_changed () {
            if (media_file == null || !media_file.ended) {
                return;
            }
            var seg = get_active_segment ();
            if (user_wants_playing && loop_segment && seg != null && seg.duration_sec > 0.0) {
                loop_seek_pending = true;
                last_loop_seek_us = GLib.get_monotonic_time ();
                seek_to_sec (seg.start_sec);
                media_file.set_playing (true);
                sync_playback_buttons (true);
                ensure_playback_timer ();
            } else {
                pause_playback ();
            }
        }

        private void on_media_playing_changed () {
            bool playing = (media_file != null && media_file.playing);
            if (playing && !user_wants_playing) {
                media_file.set_playing (false);
                sync_playback_buttons (false);
                stop_playback_timer ();
                return;
            }
            if (user_wants_playing) {
                sync_playback_buttons (true);
                ensure_playback_timer ();
            } else {
                sync_playback_buttons (false);
                stop_playback_timer ();
            }
        }

        private void on_media_muted_changed () {
            bool muted = (media_file != null && media_file.muted);
            mute_btn.icon_name = muted
                ? "audio-volume-muted-symbolic"
                : "audio-volume-high-symbolic";
        }

        private void seek_to_sec (double seconds) {
            if (media_file == null) {
                return;
            }
            double target = seconds < 0.0 ? 0.0 : seconds;
            double dur = get_duration_sec ();
            if (dur > 0.0 && target > dur) {
                target = dur;
            }
            media_file.seek ((int64) Math.round (target * 1000000.0));
            timeline.position_sec = target;
            current_time_label.label = Segment.format_ms (target);
        }

        private void start_playback () {
            if (media_file == null || is_exporting) {
                return;
            }
            double pos = get_current_position_sec ();
            var seg = get_active_segment ();
            if (seg != null && seg.duration_sec > 0.0) {
                if (loop_segment) {
                    if (pos < seg.start_sec || pos >= (seg.end_sec - 0.025)) {
                        loop_seek_pending = true;
                        last_loop_seek_us = GLib.get_monotonic_time ();
                        seek_to_sec (seg.start_sec);
                    }
                    stop_at_seg_end = false;
                } else {
                    if (pos >= (seg.end_sec - 0.025) && pos <= (seg.end_sec + 0.150)) {
                        last_loop_seek_us = GLib.get_monotonic_time ();
                        seek_to_sec (seg.start_sec);
                        stop_at_seg_end = true;
                    } else {
                        stop_at_seg_end = (pos >= seg.start_sec && pos < seg.end_sec);
                    }
                }
            }
            user_wants_playing = true;
            media_file.set_playing (true);
            sync_playback_buttons (true);
            ensure_playback_timer ();
        }

        private void pause_playback () {
            user_wants_playing = false;
            loop_seek_pending = false;
            stop_playback_timer ();
            if (media_file != null) {
                media_file.set_playing (false);
            }
            sync_playback_buttons (false);
        }

        private void toggle_playback () {
            if (media_file == null) {
                return;
            }
            if (user_wants_playing || media_file.playing) {
                pause_playback ();
            } else {
                start_playback ();
            }
        }

        private void sort_segments_keeping_active () {
            var active_obj = get_active_segment ();
            segments.sort ((a, b) => {
                if (a.start_sec < b.start_sec) return -1;
                if (a.start_sec > b.start_sec) return 1;
                return 0;
            });
            if (active_obj != null) {
                for (int i = 0; i < segments.length; i++) {
                    if (segments[i] == active_obj) {
                        active_segment_index = i;
                        break;
                    }
                }
            }
        }

        private void rebuild_segments_list () {
            rebuilding_list = true;
            Gtk.Widget? child = segments_list.get_first_child ();
            while (child != null) {
                var next = child.get_next_sibling ();
                segments_list.remove (child);
                child = next;
            }

            for (int i = 0; i < segments.length; i++) {
                var seg = segments[i];
                int seg_idx = i;

                var row_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
                row_box.valign = Gtk.Align.CENTER;

                var idx_lbl = new Gtk.Label ("%02d".printf (i + 1));
                idx_lbl.valign = Gtk.Align.CENTER;
                idx_lbl.add_css_class ("seg-index-badge");
                idx_lbl.add_css_class ("numeric");
                row_box.append (idx_lbl);

                var info_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
                info_box.hexpand = true;

                var range_lbl = new Gtk.Label (
                    "%s – %s".printf (Segment.format_ms (seg.start_sec), Segment.format_ms (seg.end_sec))
                );
                range_lbl.halign = Gtk.Align.START;
                range_lbl.add_css_class ("numeric");
                info_box.append (range_lbl);

                var dur_lbl = new Gtk.Label ("%.3f s".printf (seg.duration_sec));
                dur_lbl.halign = Gtk.Align.START;
                dur_lbl.add_css_class ("dim-label");
                dur_lbl.add_css_class ("caption");
                dur_lbl.add_css_class ("numeric");
                info_box.append (dur_lbl);

                row_box.append (info_box);

                var del_btn = new Gtk.Button.from_icon_name ("user-trash-symbolic");
                del_btn.valign = Gtk.Align.CENTER;
                del_btn.tooltip_text = _("Remove segment");
                del_btn.add_css_class ("flat");
                del_btn.add_css_class ("circular");
                del_btn.clicked.connect (() => {
                    delete_segment (seg_idx);
                });
                row_box.append (del_btn);

                var row = new Gtk.ListBoxRow ();
                row.child = row_box;
                segments_list.append (row);
            }

            if (active_segment_index >= 0 && active_segment_index < segments.length) {
                var selected_row = segments_list.get_row_at_index (active_segment_index);
                if (selected_row != null) {
                    segments_list.select_row (selected_row);
                }
            }
            rebuilding_list = false;
        }

        private void delete_segment (int index) {
            if (index < 0 || index >= segments.length || is_exporting) {
                return;
            }
            segments.remove_index (index);
            if (segments.length == 0) {
                active_segment_index = -1;
            } else if (active_segment_index >= segments.length) {
                active_segment_index = segments.length - 1;
            }
            rebuild_segments_list ();
            update_all_ui ();
        }

        private void sync_editor_fields () {
            var seg = get_active_segment ();
            if (seg == null) {
                active_seg_label.label = "--";
                start_entry.text = "00:00.000";
                end_entry.text = "00:00.000";
                start_entry.sensitive = false;
                end_entry.sensitive = false;
            } else {
                active_seg_label.label = "%02d".printf (active_segment_index + 1);
                start_entry.text = Segment.format_ms (seg.start_sec);
                end_entry.text = Segment.format_ms (seg.end_sec);
                start_entry.sensitive = !is_exporting;
                end_entry.sensitive = !is_exporting;
            }
        }

        private void update_all_ui () {
            double total_out = 0.0;
            for (int i = 0; i < segments.length; i++) {
                total_out += segments[i].duration_sec;
            }
            output_duration_label.label = Segment.format_ms (total_out);
            segment_count_badge.label = segments.length.to_string ();

            bool has_video = (current_file != null && !is_exporting);
            bool has_segments = (has_video && segments.length > 0 && total_out > 0.0);

            sync_playback_buttons (user_wants_playing);
            prev_seg_btn.sensitive = has_segments;
            next_seg_btn.sensitive = has_segments;
            loop_btn.sensitive = has_video;
            mute_btn.sensitive = has_video;
            fullscreen_btn.sensitive = !is_exporting;
            menu_btn.sensitive = !is_exporting;
            add_segment_btn.sensitive = has_video;
            split_btn.sensitive = has_video;
            zoom_out_btn.sensitive = has_video;
            zoom_scale.sensitive = has_video;
            zoom_in_btn.sensitive = has_video;
            export_btn.sensitive = has_segments;

            if (!has_video) {
                current_time_label.label = "00:00.000";
                total_time_label.label = "00:00.000";
            }

            sync_editor_fields ();
            timeline.set_segments (segments, active_segment_index);
        }

        private void show_alert (string heading, string body) {
            var alert = new Adw.AlertDialog (heading, body);
            alert.add_response ("ok", _("OK"));
            alert.default_response = "ok";
            alert.present (this);
        }

        private void show_export_toast (GLib.File dest_file, int seg_count) {
            string msg = (seg_count == 1)
                ? _("Clip exported successfully")
                : _("Joined and exported %d segments").printf (seg_count);
            var toast = new Adw.Toast (msg);
            toast.timeout = 7;
            toast.button_label = _("Open folder");
            toast.button_clicked.connect (() => {
                var launcher = new Gtk.FileLauncher (dest_file);
                launcher.open_containing_folder.begin (this, null, (obj, res) => {
                    try {
                        launcher.open_containing_folder.end (res);
                    } catch (Error e) {
                        // Ignorar cancelación del portal
                    }
                });
            });
            toast_overlay.add_toast (toast);
        }

        private void on_timeline_seek_requested (double seconds) {
            last_loop_seek_us = GLib.get_monotonic_time ();
            seek_to_sec (seconds);
        }

        private void on_timeline_segment_selected (int index) {
            if (index >= 0 && index < segments.length) {
                active_segment_index = index;
                rebuilding_list = true;
                var row = segments_list.get_row_at_index (index);
                if (row != null) {
                    segments_list.select_row (row);
                }
                rebuilding_list = false;
                update_all_ui ();
            }
        }

        private void on_timeline_segment_changed (int index, double start_sec, double end_sec) {
            if (index >= 0 && index < segments.length) {
                active_segment_index = index;
                last_loop_seek_us = GLib.get_monotonic_time ();
                rebuild_segments_list ();
                update_all_ui ();
            }
        }

        private void nudge_position (double delta_sec) {
            if (media_file == null) {
                return;
            }
            last_loop_seek_us = GLib.get_monotonic_time ();
            seek_to_sec (get_current_position_sec () + delta_sec);
        }

        private void mark_active_start_at_playhead () {
            var seg = get_active_segment ();
            if (seg == null) {
                return;
            }
            double pos = Segment.round_ms (get_current_position_sec ());
            double min_bound = (active_segment_index > 0) ? segments[active_segment_index - 1].end_sec : 0.0;
            double max_bound = double.max (min_bound, seg.end_sec - MIN_SEGMENT_SEC);
            seg.start_sec = pos < min_bound ? min_bound : (pos > max_bound ? max_bound : pos);
            rebuild_segments_list ();
            update_all_ui ();
        }

        private void mark_active_end_at_playhead () {
            var seg = get_active_segment ();
            if (seg == null) {
                return;
            }
            double pos = Segment.round_ms (get_current_position_sec ());
            double dur = get_duration_sec ();
            double max_bound = (active_segment_index + 1 < segments.length)
                ? segments[active_segment_index + 1].start_sec
                : dur;
            double min_bound = double.min (max_bound, seg.start_sec + MIN_SEGMENT_SEC);
            seg.end_sec = pos < min_bound ? min_bound : (pos > max_bound ? max_bound : pos);
            rebuild_segments_list ();
            update_all_ui ();
        }

        private bool on_key_pressed (uint keyval, uint keycode, Gdk.ModifierType state) {
            if (is_exporting || start_entry.has_focus || end_entry.has_focus) {
                return false;
            }

            if (keyval == Gdk.Key.F1) {
                show_shortcuts_dialog ();
                return true;
            }

            bool ctrl = (state & Gdk.ModifierType.CONTROL_MASK) != 0;
            bool shift = (state & Gdk.ModifierType.SHIFT_MASK) != 0;
            bool alt = (state & Gdk.ModifierType.ALT_MASK) != 0;

            if (ctrl && !shift && !alt) {
                if (keyval == Gdk.Key.o || keyval == Gdk.Key.O) {
                    on_open_clicked ();
                    return true;
                }
                if ((keyval == Gdk.Key.e || keyval == Gdk.Key.E) && export_btn.sensitive) {
                    on_export_clicked ();
                    return true;
                }
                return false;
            }

            if (keyval == Gdk.Key.f || keyval == Gdk.Key.F) {
                on_fullscreen_clicked ();
                return true;
            }

            if (current_file == null) {
                return false;
            }

            double step = 1.000;
            if (ctrl && shift) {
                step = 0.001;
            } else if (alt) {
                step = 0.010;
            } else if (shift) {
                step = 0.100;
            }

            switch (keyval) {
                case Gdk.Key.space:
                    toggle_playback ();
                    return true;
                case Gdk.Key.l:
                case Gdk.Key.L:
                    loop_btn.active = !loop_btn.active;
                    return true;
                case Gdk.Key.m:
                case Gdk.Key.M:
                    on_mute_clicked ();
                    return true;
                case Gdk.Key.s:
                case Gdk.Key.S:
                    on_split_clicked ();
                    return true;
                case Gdk.Key.i:
                case Gdk.Key.I:
                    mark_active_start_at_playhead ();
                    return true;
                case Gdk.Key.o:
                case Gdk.Key.O:
                    mark_active_end_at_playhead ();
                    return true;
                case Gdk.Key.Left:
                    nudge_position (-step);
                    return true;
                case Gdk.Key.Right:
                    nudge_position (step);
                    return true;
                default:
                    break;
            }
            return false;
        }

        [GtkCallback]
        private void on_open_clicked () {
            open_video_async.begin ();
        }

        private async void open_video_async () {
            var dialog = new Gtk.FileDialog ();
            dialog.title = _("Open video");

            var filter = new Gtk.FileFilter ();
            filter.name = _("Video files");
            filter.add_mime_type ("video/*");

            var filters = new GLib.ListStore (typeof (Gtk.FileFilter));
            filters.append (filter);
            dialog.filters = filters;

            try {
                var file = yield dialog.open (this, null);
                if (file != null) {
                    load_media_file (file);
                }
            } catch (Error e) {
                if (!(e is Gtk.DialogError.DISMISSED)) {
                    show_alert (_("Failed to open"), e.message);
                }
            }
        }

        [GtkCallback]
        private void on_play_clicked () {
            toggle_playback ();
        }

        [GtkCallback]
        private void on_prev_seg_clicked () {
            if (segments.length == 0) {
                return;
            }
            var cur = get_active_segment ();
            double pos = get_current_position_sec ();
            if (cur != null && pos > (cur.start_sec + 0.30)) {
                seek_to_sec (cur.start_sec);
                return;
            }
            if (active_segment_index > 0) {
                active_segment_index -= 1;
                rebuild_segments_list ();
                update_all_ui ();
            }
            var target = get_active_segment ();
            if (target != null) {
                seek_to_sec (target.start_sec);
            }
        }

        [GtkCallback]
        private void on_next_seg_clicked () {
            if (segments.length == 0) {
                return;
            }
            if (active_segment_index + 1 < segments.length) {
                active_segment_index += 1;
                rebuild_segments_list ();
                update_all_ui ();
                var target = get_active_segment ();
                if (target != null) {
                    seek_to_sec (target.start_sec);
                }
            } else {
                var cur = get_active_segment ();
                if (cur != null) {
                    seek_to_sec (cur.end_sec);
                }
            }
        }

        [GtkCallback]
        private void on_loop_toggled () {
            loop_segment = loop_btn.active;
            var seg = get_active_segment ();
            if (loop_segment && media_file != null && user_wants_playing && seg != null) {
                double pos = get_current_position_sec ();
                if (pos < seg.start_sec || pos >= (seg.end_sec - 0.025)) {
                    loop_seek_pending = true;
                    last_loop_seek_us = GLib.get_monotonic_time ();
                    seek_to_sec (seg.start_sec);
                }
            }
        }

        [GtkCallback]
        private void on_mute_clicked () {
            if (media_file != null) {
                media_file.set_muted (!media_file.muted);
            }
        }

        [GtkCallback]
        private void on_fullscreen_clicked () {
            if (this.fullscreened) {
                this.unfullscreen ();
            } else {
                this.fullscreen ();
            }
        }

        [GtkCallback]
        private void on_segment_row_selected (Gtk.ListBoxRow? row) {
            if (rebuilding_list || row == null) {
                return;
            }
            int idx = row.get_index ();
            if (idx >= 0 && idx < segments.length) {
                active_segment_index = idx;
                update_all_ui ();
                seek_to_sec (segments[idx].start_sec);
            }
        }

        [GtkCallback]
        private void on_add_segment_clicked () {
            double dur = get_duration_sec ();
            if (dur <= MIN_SEGMENT_SEC || is_exporting) {
                return;
            }

            double best_start = 0.0;
            double best_gap = 0.0;
            double cursor = 0.0;

            for (int i = 0; i < segments.length; i++) {
                double gap = segments[i].start_sec - cursor;
                if (gap > best_gap) {
                    best_gap = gap;
                    best_start = cursor;
                }
                cursor = double.max (cursor, segments[i].end_sec);
            }
            if ((dur - cursor) > best_gap) {
                best_gap = dur - cursor;
                best_start = cursor;
            }

            if (best_gap >= (MIN_SEGMENT_SEC * 2.0)) {
                double seg_len = double.min (best_gap, double.max (best_gap * 0.6, MIN_SEGMENT_SEC));
                double seg_end = double.min (dur, best_start + seg_len);
                var new_seg = new Segment (best_start, seg_end);
                segments.add (new_seg);
                active_segment_index = segments.length - 1;
                sort_segments_keeping_active ();
                rebuild_segments_list ();
                update_all_ui ();
                seek_to_sec (new_seg.start_sec);
                return;
            }

            int longest_idx = -1;
            double longest_dur = 0.0;
            for (int i = 0; i < segments.length; i++) {
                if (segments[i].duration_sec > longest_dur) {
                    longest_dur = segments[i].duration_sec;
                    longest_idx = i;
                }
            }
            if (longest_idx >= 0 && longest_dur >= (MIN_SEGMENT_SEC * 4.0)) {
                var base_seg = segments[longest_idx];
                double mid = Segment.round_ms ((base_seg.start_sec + base_seg.end_sec) / 2.0);
                double orig_end = base_seg.end_sec;
                base_seg.end_sec = Segment.round_ms (mid - MIN_SEGMENT_SEC);
                var second = new Segment (Segment.round_ms (mid + MIN_SEGMENT_SEC), orig_end);
                segments.add (second);
                active_segment_index = segments.length - 1;
                sort_segments_keeping_active ();
                rebuild_segments_list ();
                update_all_ui ();
                seek_to_sec (second.start_sec);
            } else {
                toast_overlay.add_toast (new Adw.Toast (_("Shorten an existing segment to add another")));
            }
        }

        [GtkCallback]
        private void on_split_clicked () {
            double dur = get_duration_sec ();
            if (dur <= 0.0 || is_exporting) {
                return;
            }
            double pos = Segment.round_ms (get_current_position_sec ());

            for (int i = 0; i < segments.length; i++) {
                var seg = segments[i];
                if (pos > (seg.start_sec + MIN_SEGMENT_SEC) && pos < (seg.end_sec - MIN_SEGMENT_SEC)) {
                    double orig_end = seg.end_sec;
                    seg.end_sec = pos;
                    var right_seg = new Segment (pos, orig_end);
                    segments.add (right_seg);
                    active_segment_index = segments.length - 1;
                    sort_segments_keeping_active ();
                    rebuild_segments_list ();
                    update_all_ui ();
                    return;
                }
            }

            double next_limit = dur;
            for (int i = 0; i < segments.length; i++) {
                if (segments[i].start_sec > pos && segments[i].start_sec < next_limit) {
                    next_limit = segments[i].start_sec;
                }
            }
            if ((next_limit - pos) >= MIN_SEGMENT_SEC) {
                double new_end = double.min (next_limit, pos + double.min (5.0, next_limit - pos));
                var created = new Segment (pos, new_end);
                segments.add (created);
                active_segment_index = segments.length - 1;
                sort_segments_keeping_active ();
                rebuild_segments_list ();
                update_all_ui ();
            }
        }

        [GtkCallback]
        private void on_start_entry_activate () {
            var seg = get_active_segment ();
            if (seg == null) {
                return;
            }
            double parsed = 0.0;
            if (!Segment.try_parse_timecode (start_entry.text, out parsed)) {
                sync_editor_fields ();
                return;
            }
            double min_bound = (active_segment_index > 0) ? segments[active_segment_index - 1].end_sec : 0.0;
            double max_bound = double.max (min_bound, seg.end_sec - MIN_SEGMENT_SEC);
            seg.start_sec = parsed < min_bound ? min_bound : (parsed > max_bound ? max_bound : parsed);
            rebuild_segments_list ();
            update_all_ui ();
            seek_to_sec (seg.start_sec);
        }

        [GtkCallback]
        private void on_end_entry_activate () {
            var seg = get_active_segment ();
            if (seg == null) {
                return;
            }
            double parsed = 0.0;
            if (!Segment.try_parse_timecode (end_entry.text, out parsed)) {
                sync_editor_fields ();
                return;
            }
            double dur = get_duration_sec ();
            double max_bound = (active_segment_index + 1 < segments.length)
                ? segments[active_segment_index + 1].start_sec
                : dur;
            double min_bound = double.min (max_bound, seg.start_sec + MIN_SEGMENT_SEC);
            seg.end_sec = parsed < min_bound ? min_bound : (parsed > max_bound ? max_bound : parsed);
            rebuild_segments_list ();
            update_all_ui ();
            seek_to_sec (seg.end_sec);
        }

        [GtkCallback]
        private void on_zoom_changed () {
            timeline.set_zoom (zoom_adj.value, timeline_scroll.get_width ());
        }

        [GtkCallback]
        private void on_zoom_out_clicked () {
            zoom_adj.value = double.max (zoom_adj.lower, zoom_adj.value - 0.5);
        }

        [GtkCallback]
        private void on_zoom_in_clicked () {
            zoom_adj.value = double.min (zoom_adj.upper, zoom_adj.value + 0.5);
        }

        [GtkCallback]
        private void on_export_clicked () {
            if (current_file == null || segments.length == 0) {
                return;
            }
            if (media_file != null && (user_wants_playing || media_file.playing)) {
                pause_playback ();
            }
            choose_mode_and_export_async.begin ();
        }

        private async void choose_mode_and_export_async () {
            string body = (segments.length == 1)
                ? _("Fast copy keeps the stream lossless on keyframes; frame-accurate mode re-encodes cleanly.")
                : _("All %d segments in the list will be joined into one file. Frame-accurate mode ensures clean cuts.").printf (segments.length);

            var mode_dialog = new Adw.AlertDialog (_("Export video"), body);
            mode_dialog.add_response ("cancel", _("Cancel"));
            mode_dialog.add_response ("lossless", _("Fast (lossless)"));
            mode_dialog.add_response ("accurate", _("Frame-accurate"));
            mode_dialog.set_response_appearance ("accurate", Adw.ResponseAppearance.SUGGESTED);
            mode_dialog.default_response = (segments.length > 1) ? "accurate" : "lossless";
            mode_dialog.close_response = "cancel";

            string choice = yield mode_dialog.choose (this, null);
            if (choice == "cancel") {
                return;
            }

            bool use_lossless = (choice == "lossless");
            var save_dialog = new Gtk.FileDialog ();
            save_dialog.title = _("Save trimmed video");
            save_dialog.initial_name = _("trimmed_clip.mp4");

            try {
                var dest_file = yield save_dialog.save (this, null);
                if (dest_file == null) {
                    return;
                }

                string? input_path = current_file.get_path ();
                string? output_path = dest_file.get_path ();
                if (input_path == null || output_path == null) {
                    show_alert (_("Non-local path"), _("Only local files accessible to FFmpeg are supported."));
                    return;
                }

                is_exporting = true;
                open_btn.sensitive = false;
                timeline.sensitive = false;
                update_all_ui ();

                var working_toast = new Adw.Toast (_("Exporting video…"));
                working_toast.timeout = 0;
                toast_overlay.add_toast (working_toast);

                try {
                    yield Trimmer.export_segments (input_path, output_path, segments, use_lossless);
                } finally {
                    working_toast.dismiss ();
                }

                show_export_toast (dest_file, segments.length);
            } catch (Error e) {
                if (!(e is Gtk.DialogError.DISMISSED)) {
                    show_alert (_("Export error"), e.message);
                }
            } finally {
                is_exporting = false;
                open_btn.sensitive = true;
                timeline.sensitive = true;
                update_all_ui ();
            }
        }
    }
}
