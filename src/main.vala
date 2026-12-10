namespace Snipcut {
    public class Application : Adw.Application {
        public Application () {
            Object (
                application_id: "io.github.MRCSIBR.Snipcut",
                flags: ApplicationFlags.DEFAULT_FLAGS
            );
        }

        public override void activate () {
            base.activate ();
            var win = this.active_window;
            if (win == null) {
                win = new Window (this);
            }
            win.present ();
        }

        public static int main (string[] args) {
            var app = new Application ();
            return app.run (args);
        }
    }
}
