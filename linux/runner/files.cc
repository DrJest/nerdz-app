#include "files.h"

#include <gtk/gtk.h>

// The paths of the local files among [uris].
static FlValue* paths_of(gchar** uris) {
  FlValue* paths = fl_value_new_list();
  for (gchar** uri = uris; uri != nullptr && *uri != nullptr; uri++) {
    g_autofree gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
    if (path != nullptr && g_utf8_validate(path, -1, nullptr)) {
      fl_value_append_take(paths, fl_value_new_string(path));
    }
  }
  return paths;
}

static FlValue* point_of(gint x, gint y) {
  FlValue* point = fl_value_new_list();
  fl_value_append_take(point, fl_value_new_float(x));
  fl_value_append_take(point, fl_value_new_float(y));
  return point;
}

static void send(gpointer channel, const gchar* event, FlValue* args) {
  fl_method_channel_invoke_method(FL_METHOD_CHANNEL(channel), event, args,
                                  nullptr, nullptr, nullptr);
}

// ---- drops: GTK accepts and ends them (GTK_DEST_DEFAULT_ALL) ---------------

static gboolean drag_motion_cb(GtkWidget* widget, GdkDragContext* context,
                               gint x, gint y, guint time, gpointer channel) {
  g_autoptr(FlValue) point = point_of(x, y);
  send(channel, "dragMove", point);
  return TRUE;
}

// Also right before a drop.
static void drag_leave_cb(GtkWidget* widget, GdkDragContext* context,
                          guint time, gpointer channel) {
  send(channel, "dragLeave", nullptr);
}

static void drag_data_received_cb(GtkWidget* widget, GdkDragContext* context,
                                  gint x, gint y, GtkSelectionData* data,
                                  guint info, guint time, gpointer channel) {
  g_auto(GStrv) uris = gtk_selection_data_get_uris(data);
  g_autoptr(FlValue) drop = fl_value_new_map();
  fl_value_set_string_take(drop, "at", point_of(x, y));
  fl_value_set_string_take(drop, "files", paths_of(uris));
  send(channel, "drop", drop);
}

// ---- the clipboard ---------------------------------------------------------

// Answers [call], and releases it. Takes [result].
static void respond(FlMethodCall* call, FlValue* result) {
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond_success(call, result, &error)) {
    g_warning("Failed to respond: %s", error->message);
  }
  if (result != nullptr) fl_value_unref(result);
  g_object_unref(call);
}

static void image_cb(GtkClipboard* clipboard, GdkPixbuf* image,
                     gpointer user_data) {
  g_autofree gchar* png = nullptr;
  gsize length = 0;
  FlValue* result = nullptr;
  if (image != nullptr && gdk_pixbuf_save_to_buffer(image, &png, &length, "png",
                                                    nullptr, nullptr)) {
    result = fl_value_new_map();
    fl_value_set_string_take(
        result, "image",
        fl_value_new_uint8_list(reinterpret_cast<const uint8_t*>(png), length));
  }
  respond(FL_METHOD_CALL(user_data), result);
}

static void uris_cb(GtkClipboard* clipboard, gchar** uris, gpointer user_data) {
  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(result, "files", paths_of(uris));
  respond(FL_METHOD_CALL(user_data), result);
}

// The files first: they are copied with their paths as text. Then the text,
// which the text field pastes: some apps copy it with a picture of it.
static void targets_cb(GtkClipboard* clipboard, GdkAtom* targets, gint n,
                       gpointer user_data) {
  if (targets != nullptr && gtk_targets_include_uri(targets, n)) {
    gtk_clipboard_request_uris(clipboard, uris_cb, user_data);
  } else if (targets != nullptr && !gtk_targets_include_text(targets, n) &&
             gtk_targets_include_image(targets, n, FALSE)) {
    gtk_clipboard_request_image(clipboard, image_cb, user_data);
  } else {
    respond(FL_METHOD_CALL(user_data), nullptr);
  }
}

static void call_cb(FlMethodChannel* channel, FlMethodCall* call,
                    gpointer user_data) {
  if (g_strcmp0(fl_method_call_get_name(call), "getCopied") == 0) {
    gtk_clipboard_request_targets(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD),
                                  targets_cb, g_object_ref(call));
    return;
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond_not_implemented(call, &error)) {
    g_warning("Failed to respond: %s", error->message);
  }
}

void files_init(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "eu.nerdz.app/files", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, call_cb, nullptr, nullptr);
  // the view owns it
  g_object_set_data_full(G_OBJECT(view), "nerdz-files", channel,
                         g_object_unref);

  GtkWidget* widget = GTK_WIDGET(view);
  gtk_drag_dest_set(widget, GTK_DEST_DEFAULT_ALL, nullptr, 0, GDK_ACTION_COPY);
  gtk_drag_dest_add_uri_targets(widget);
  g_signal_connect(widget, "drag-motion", G_CALLBACK(drag_motion_cb), channel);
  g_signal_connect(widget, "drag-leave", G_CALLBACK(drag_leave_cb), channel);
  g_signal_connect(widget, "drag-data-received",
                   G_CALLBACK(drag_data_received_cb), channel);
}
