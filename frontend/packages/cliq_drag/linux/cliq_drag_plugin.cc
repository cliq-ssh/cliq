#include "include/cliq_drag/cliq_drag_plugin.h"

#include <gtk/gtk.h>

#include <cstring>

namespace {

constexpr char kChannel[] = "sh.cliq.cliq_drag";
const GtkTargetEntry kTarget = {const_cast<gchar*>("application/x-cliq-drag"),
                                GTK_TARGET_SAME_APP, 0};

FlMethodChannel* g_channel = nullptr;
// The press a drag starts with, while the button is held.
GdkEvent* g_press = nullptr;
// The running drag.
GdkDragContext* g_context = nullptr;
// Whether the pointer is over one of the windows, until it is dropped.
bool g_inside = false;
bool g_cancelled = false;

GtkWidget* find_fl_view(GtkWidget* widget) {
  if (FL_IS_VIEW(widget)) return widget;
  if (!GTK_IS_CONTAINER(widget)) return nullptr;
  g_autoptr(GList) children = gtk_container_get_children(GTK_CONTAINER(widget));
  for (GList* l = children; l; l = l->next) {
    if (GtkWidget* view = find_fl_view(GTK_WIDGET(l->data))) return view;
  }
  return nullptr;
}

void send_event(const char* method, FlValue* args) {
  fl_method_channel_invoke_method(g_channel, method, args, nullptr, nullptr,
                                  nullptr);
}

void send_position(const char* method, GtkWidget* view, gint x, gint y) {
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "view",
                           fl_value_new_int(fl_view_get_id(FL_VIEW(view))));
  fl_value_set_string_take(args, "x", fl_value_new_float(x));
  fl_value_set_string_take(args, "y", fl_value_new_float(y));
  send_event(method, args);
}

gboolean on_drag_motion(GtkWidget* view, GdkDragContext* context, gint x,
                        gint y, guint time, gpointer) {
  g_inside = true;
  gdk_drag_status(context, GDK_ACTION_MOVE, time);
  send_position("move", view, x, y);
  return TRUE;
}

void on_drag_leave(GtkWidget*, GdkDragContext*, guint, gpointer) {
  g_inside = false;
  send_event("leave", nullptr);
}

gboolean on_drag_drop(GtkWidget* view, GdkDragContext* context, gint x, gint y,
                      guint time, gpointer) {
  send_position("drop", view, x, y);
  gtk_drag_finish(context, TRUE, FALSE, time);
  return TRUE;
}

gboolean on_drag_failed(GtkWidget*, GdkDragContext*, GtkDragResult result,
                        gpointer) {
  // Wayland doesn't tell why, but a drop inside a window never fails
  g_cancelled = result == GTK_DRAG_RESULT_USER_CANCELLED || g_inside;
  return TRUE;  // no animation
}

void on_drag_end(GtkWidget*, GdkDragContext*, gpointer) {
  g_context = nullptr;
  g_autoptr(FlValue) cancelled = fl_value_new_bool(g_cancelled);
  send_event("end", cancelled);
}

// Makes all windows open by now take part in drags.
void prepare_views() {
  g_autoptr(GList) toplevels = gtk_window_list_toplevels();
  for (GList* l = toplevels; l; l = l->next) {
    GtkWidget* view = find_fl_view(GTK_WIDGET(l->data));
    if (!view || gtk_drag_dest_get_target_list(view)) continue;
    gtk_drag_dest_set(view, static_cast<GtkDestDefaults>(0), &kTarget, 1,
                      GDK_ACTION_MOVE);
    g_signal_connect(view, "drag-motion", G_CALLBACK(on_drag_motion), nullptr);
    g_signal_connect(view, "drag-leave", G_CALLBACK(on_drag_leave), nullptr);
    g_signal_connect(view, "drag-drop", G_CALLBACK(on_drag_drop), nullptr);
    g_signal_connect(view, "drag-failed", G_CALLBACK(on_drag_failed), nullptr);
    g_signal_connect(view, "drag-end", G_CALLBACK(on_drag_end), nullptr);
  }
}

gboolean on_button_event(GSignalInvocationHint*, guint, const GValue* values,
                         gpointer) {
  auto* event = static_cast<GdkEvent*>(g_value_get_boxed(&values[1]));
  if (event->button.button != 1) return TRUE;
  g_clear_pointer(&g_press, gdk_event_free);
  if (event->type == GDK_BUTTON_PRESS) g_press = gdk_event_copy(event);
  return TRUE;
}

// Starts a drag with the last press, shown as the given image.
bool start_drag(FlValue* args) {
  if (g_context || !g_press) return false;
  GtkWidget* view = find_fl_view(
      gtk_widget_get_toplevel(gtk_get_event_widget(g_press)));
  prepare_views();

  g_autoptr(GtkTargetList) targets = gtk_target_list_new(&kTarget, 1);
  g_autoptr(GdkEvent) press = gdk_event_copy(g_press);
  // the drag swallows the release, Flutter would see the button as held forever
  g_autoptr(GdkEvent) release = gdk_event_copy(g_press);
  release->type = GDK_BUTTON_RELEASE;
  gtk_main_do_event(release);

  g_inside = g_cancelled = false;
  g_context = gtk_drag_begin_with_coordinates(view, targets, GDK_ACTION_MOVE, 1,
                                              press, -1, -1);
  if (!g_context) return false;

  auto get_int = [args](const char* key) {
    return static_cast<int>(
        fl_value_get_int(fl_value_lookup_string(args, key)));
  };
  FlValue* pixels = fl_value_lookup_string(args, "pixels");
  const int width = get_int("width");
  g_autoptr(GBytes) bytes = g_bytes_new(fl_value_get_uint8_list(pixels),
                                        fl_value_get_length(pixels));
  g_autoptr(GdkPixbuf) pixbuf =
      gdk_pixbuf_new_from_bytes(bytes, GDK_COLORSPACE_RGB, TRUE, 8, width,
                                get_int("height"), width * 4);
  cairo_surface_t* icon = gdk_cairo_surface_create_from_pixbuf(
      pixbuf, gtk_widget_get_scale_factor(view), nullptr);
  cairo_surface_set_device_offset(icon, -get_int("x"), -get_int("y"));
  gtk_drag_set_icon_surface(g_context, icon);
  cairo_surface_destroy(icon);
  return true;
}

void on_method_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  if (strcmp(fl_method_call_get_name(call), "start") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  g_autoptr(FlValue) started =
      fl_value_new_bool(start_drag(fl_method_call_get_args(call)));
  fl_method_call_respond_success(call, started, nullptr);
}

}  // namespace

void cliq_drag_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  // one engine serves all windows
  if (g_channel) return;

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(registrar), kChannel,
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(g_channel, on_method_call, nullptr,
                                            nullptr);

  g_signal_add_emission_hook(
      g_signal_lookup("button-press-event", GTK_TYPE_WIDGET), 0,
      on_button_event, nullptr, nullptr);
  g_signal_add_emission_hook(
      g_signal_lookup("button-release-event", GTK_TYPE_WIDGET), 0,
      on_button_event, nullptr, nullptr);
}
