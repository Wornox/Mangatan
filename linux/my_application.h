#ifndef FLUTTER_MY_APPLICATION_H_
#define FLUTTER_MY_APPLICATION_H_

#include <gtk/gtk.h>

G_DECLARE_FINAL_TYPE(MyApplication, my_application, MY, APPLICATION,
                     GtkApplication)

/**
 * my_application_new:
 *
 * @application_id: what makes the running app the only one of its kind.
 * @preview: whether this is a test build, which the window's title says.
 *
 * Creates a new Flutter-based application.
 *
 * Returns: a new #MyApplication.
 */
MyApplication* my_application_new(const gchar* application_id,
                                  gboolean preview);

#endif  // FLUTTER_MY_APPLICATION_H_
