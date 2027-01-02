#include "my_application.h"

#include <string.h>

// A test build has own-profile.txt next to it. See
// lib/services/preview_profile.dart.
static gboolean is_preview_build() {
  g_autofree gchar* self = g_file_read_link("/proc/self/exe", nullptr);
  if (!self) return FALSE;
  g_autofree gchar* folder = g_path_get_dirname(self);
  g_autofree gchar* marker = g_build_filename(folder, "own-profile.txt", nullptr);
  return g_file_test(marker, G_FILE_TEST_EXISTS);
}

// Waits until the app that started this one again has closed. Before that, this
// one would only bring the closing window to the front and end.
static void wait_for_exit_of(const gchar* application_id) {
  g_autoptr(GDBusConnection) bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  for (int i = 0; bus && i < 100; i++) {
    g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
        bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
        "org.freedesktop.DBus", "NameHasOwner",
        g_variant_new("(s)", application_id), G_VARIANT_TYPE("(b)"),
        G_DBUS_CALL_FLAGS_NONE, 1000, nullptr, nullptr);
    gboolean open = FALSE;
    if (reply) g_variant_get(reply, "(b)", &open);
    if (!open) return;
    g_usleep(100 * 1000);
  }
}

int main(int argc, char** argv) {
  const gboolean preview = is_preview_build();
  // With the id of the installed app, a test build would only bring that app
  // to the front when it is open.
  const gchar* application_id =
      preview ? APPLICATION_ID ".preview" : APPLICATION_ID;
  // The name window managers know the window by.
  if (preview) g_set_prgname("mangatan-preview");
  if (argc == 2 && strcmp(argv[1], "--restarted") == 0) {
    argv[--argc] = nullptr;
    wait_for_exit_of(application_id);
  }
  g_autoptr(MyApplication) app = my_application_new(application_id, preview);
  return g_application_run(G_APPLICATION(app), argc, argv);
}
