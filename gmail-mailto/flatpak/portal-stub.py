#!/usr/bin/python3
# Stands in for the desktop's portals on the session bus: appends each link that
# the OpenURI portal is asked to open to the file given.
import sys

from gi.repository import Gio, GLib

INTERFACE = Gio.DBusNodeInfo.new_for_xml("""
<node>
  <interface name="org.freedesktop.portal.OpenURI">
    <method name="OpenURI">
      <arg type="s" name="parent_window" direction="in"/>
      <arg type="s" name="uri" direction="in"/>
      <arg type="a{sv}" name="options" direction="in"/>
      <arg type="o" name="handle" direction="out"/>
    </method>
    <property name="version" type="u" access="read"/>
  </interface>
</node>
""").interfaces[0]


def call(_bus, _sender, _path, _interface, _method, args, invocation):
    with open(sys.argv[1], "a") as log:
        log.write(args[1] + "\n")
    handle = "/org/freedesktop/portal/desktop/request/stub/1"
    invocation.return_value(GLib.Variant("(o)", (handle,)))


bus = Gio.bus_get_sync(Gio.BusType.SESSION)
bus.register_object("/org/freedesktop/portal/desktop", INTERFACE, call,
                    lambda *_: GLib.Variant("u", 4), None)
Gio.bus_own_name_on_connection(bus, "org.freedesktop.portal.Desktop",
                               Gio.BusNameOwnerFlags.NONE, None, None)
GLib.MainLoop().run()
