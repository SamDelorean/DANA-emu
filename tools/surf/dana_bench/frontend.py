"""GTK3 launcher for the Dana test bench (dana-diag in its own SDL window)."""
import sys
from pathlib import Path

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

from . import backend  # noqa: E402


class BenchWindow(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="Dana test bench")
        self.session = backend.Session()
        self.set_default_size(640, 460)
        self._build_ui()                      # build everything before any signal can fire
        GLib.timeout_add(1000, self._tick)

    # -- UI -----------------------------------------------------------------
    def _chooser(self, title, path=None):
        b = Gtk.FileChooserButton(title=title, action=Gtk.FileChooserAction.OPEN)
        b.set_hexpand(True)
        if path and Path(path).is_file():
            b.set_filename(str(path))
        return b

    def _build_ui(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.add(outer)
        bar = Gtk.MenuBar()
        fm = Gtk.MenuItem(label="File")
        fmenu = Gtk.Menu()
        fm.set_submenu(fmenu)
        for label, cb in (("Create DANAPALM / DANATOS cards...", self._on_cards),
                          ("Open captures folder", self._on_captures),
                          ("Quit", lambda *_: self.close())):
            it = Gtk.MenuItem(label=label)
            it.connect("activate", cb)
            fmenu.append(it)
        bar.append(fm)
        outer.pack_start(bar, False, False, 0)

        grid = Gtk.Grid(column_spacing=8, row_spacing=6, margin=10)
        outer.pack_start(grid, False, False, 0)
        self.rom = self._chooser("UK1.5 firmware", backend.DEFAULT_ROM)
        self.sd1 = self._chooser("SD1 image")
        self.sd2 = self._chooser("SD2 image")
        self.brec = self._chooser("B-record file")
        rows = (("Firmware (UK1.5 raw)", self.rom), ("SD slot 1", self.sd1),
                ("SD slot 2", self.sd2), ("Bootstrap B-record", self.brec))
        for i, (label, w) in enumerate(rows):
            lab = Gtk.Label(label=label, xalign=0)
            grid.attach(lab, 0, i, 1, 1)
            grid.attach(w, 1, i, 1, 1)
            if w is not self.rom:
                clr = Gtk.Button(label="Clear")
                clr.connect("clicked", lambda _b, ch=w: ch.unselect_all())
                grid.attach(clr, 2, i, 1, 1)
        self.boot_low = Gtk.CheckButton(label="Hold EMUBRK low at reset (silicon UART bootstrap)")
        self.sd_write = Gtk.CheckButton(label="Allow writes to the SD images")
        self.throttle = Gtk.CheckButton(label="Real-time throttle")
        self.throttle.set_active(True)
        for i, w in enumerate((self.boot_low, self.sd_write, self.throttle)):
            grid.attach(w, 1, len(rows) + i, 2, 1)

        btns = Gtk.Box(spacing=8, margin=10)
        self.start = Gtk.Button(label="Start")
        self.stop = Gtk.Button(label="Stop")
        self.start.connect("clicked", self._on_start)
        self.stop.connect("clicked", self._on_stop)
        btns.pack_start(self.start, False, False, 0)
        btns.pack_start(self.stop, False, False, 0)
        self.state = Gtk.Label(label="Stopped", xalign=0)
        btns.pack_start(self.state, True, True, 8)
        outer.pack_start(btns, False, False, 0)

        sw = Gtk.ScrolledWindow()
        sw.set_vexpand(True)
        self.logview = Gtk.TextView(editable=False, monospace=True)
        sw.add(self.logview)
        outer.pack_start(sw, True, True, 0)

    # -- actions ------------------------------------------------------------
    def _path(self, chooser):
        f = chooser.get_filename()
        return Path(f) if f else None

    def _options(self):
        brec = self._path(self.brec)
        return backend.Options(
            rom=self._path(self.rom) or backend.DEFAULT_ROM, sd1=self._path(self.sd1),
            sd2=self._path(self.sd2), sd_write=self.sd_write.get_active(),
            bootstrap_low=self.boot_low.get_active(), brec=brec,
            throttle=self.throttle.get_active())

    def _message(self, text, kind=Gtk.MessageType.INFO):
        d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=kind,
                              buttons=Gtk.ButtonsType.OK, text=text)
        d.run()
        d.destroy()

    def _on_start(self, _b):
        try:
            self.session.start(self._options())
        except Exception as e:  # shown, never swallowed
            self._message(str(e), Gtk.MessageType.ERROR)

    def _on_stop(self, _b):
        self.session.stop()

    def _on_captures(self, _i):
        Gtk.show_uri_on_window(self, "file://" + str(backend.CAPTURES), 0)

    def _on_cards(self, _i):
        d = Gtk.FileChooserDialog(title="Select emutos-dana.rom", transient_for=self,
                                  action=Gtk.FileChooserAction.OPEN)
        d.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Create", Gtk.ResponseType.OK)
        ok = d.run() == Gtk.ResponseType.OK
        path = d.get_filename()
        d.destroy()
        if not ok:
            return
        try:
            palm, tos = backend.make_cards(Path(path))
            self.sd1.set_filename(str(palm))
            self.sd2.set_filename(str(tos))
            self._message(f"Created:\n{palm}\n{tos}")
        except Exception as e:
            self._message(str(e), Gtk.MessageType.ERROR)

    def _tick(self):
        run = self.session.running()
        self.start.set_sensitive(not run)
        self.stop.set_sensitive(run)
        rc = self.session.proc.poll() if self.session.proc else None
        self.state.set_text("Running" if run else ("Stopped" if rc is None else f"Exited ({rc})"))
        log = backend.LOGS / "dana-bench.log"
        if log.is_file():
            tail = log.read_text(errors="replace").splitlines()[-60:]
            self.logview.get_buffer().set_text("\n".join(tail))
        return True

    def do_delete_event(self, *_):
        self.session.stop()
        return False


class BenchApp(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.samdelorean.dana-bench")

    def do_activate(self):
        win = self.props.active_window or BenchWindow(self)
        win.show_all()                       # GTK3 shows nothing without this
        win.present()


def main():
    return BenchApp().run(sys.argv)
