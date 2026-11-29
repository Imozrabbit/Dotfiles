"""Read the compositor lock state exposed by Hypridle's session-bus service."""
from gi.repository import Gio, GLib


def report(value=None):
    state = "unknown"
    if value is not None and value.get_type_string() == "(b)":
        state = "locked" if value.unpack()[0] else "unlocked"
    print(state, flush=True)


def main():
    name = "org.freedesktop.ScreenSaver"
    proxy = Gio.DBusProxy.new_for_bus_sync(
        Gio.BusType.SESSION, Gio.DBusProxyFlags.DO_NOT_AUTO_START | Gio.DBusProxyFlags.DO_NOT_LOAD_PROPERTIES,
        None, name, "/org/freedesktop/ScreenSaver", name, None)
    revision = 0

    def snapshot_ready(source, result, requested_revision):
        if requested_revision != revision:
            return
        try:
            report(source.call_finish(result))
        except GLib.Error:
            report()

    def owner_changed(*_):
        nonlocal revision
        revision += 1
        report()
        if proxy.get_name_owner():
            proxy.call("GetActive", None, Gio.DBusCallFlags.NO_AUTO_START, 2000, None, snapshot_ready, revision)

    def active_changed(source, sender, signal, value):
        nonlocal revision
        if signal == "ActiveChanged" and sender == source.get_name_owner():
            # A newer signal or owner change wins over an in-flight snapshot.
            revision += 1
            report(value)

    proxy.connect("notify::g-name-owner", owner_changed)
    proxy.connect("g-signal", active_changed)
    owner_changed()
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
