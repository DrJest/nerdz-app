#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "files.h"
#include "flutter/generated_plugin_registrant.h"
#include "video.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkCssProvider* titlebar_css;
  FlMethodChannel* window_channel;
  GtkWindow* window;
  // The size of the window when it is not maximized, and if it is.
  gint width;
  gint height;
  gboolean maximized;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// The preferences of the window: they are needed before Flutter starts.
static gchar* window_settings_path() {
  return g_build_filename(g_get_user_config_dir(), APPLICATION_ID,
                          "window.ini", nullptr);
}

// Empty without the file: the keys that are not there read as false and 0.
static GKeyFile* load_window_settings() {
  g_autofree gchar* path = window_settings_path();
  GKeyFile* settings = g_key_file_new();
  g_key_file_load_from_file(settings, path, G_KEY_FILE_NONE, nullptr);
  return settings;
}

static gboolean save_window_settings(GKeyFile* settings, GError** error) {
  g_autofree gchar* path = window_settings_path();
  g_autofree gchar* folder = g_path_get_dirname(path);
  // a failure shows when the file is written
  g_mkdir_with_parents(folder, 0700);
  return g_key_file_save_to_file(settings, path, error);
}

// The user wants the title bar of the desktop, not the one of the app.
static gboolean uses_system_titlebar() {
  g_autoptr(GKeyFile) settings = load_window_settings();
  return g_key_file_get_boolean(settings, "window", "system-titlebar", nullptr);
}

static gboolean save_system_titlebar(gboolean system, GError** error) {
  g_autoptr(GKeyFile) settings = load_window_settings();
  g_key_file_set_boolean(settings, "window", "system-titlebar", system);
  return save_window_settings(settings, error);
}

// Opens the window as it was when the app was closed.
static void restore_window_size(MyApplication* self) {
  g_autoptr(GKeyFile) settings = load_window_settings();
  self->width = g_key_file_get_integer(settings, "window", "width", nullptr);
  self->height = g_key_file_get_integer(settings, "window", "height", nullptr);
  if (self->width < 200 || self->height < 200) {
    self->width = 1280;
    self->height = 860;
  }
  gtk_window_set_default_size(self->window, self->width, self->height);
  self->maximized =
      g_key_file_get_boolean(settings, "window", "maximized", nullptr);
  if (self->maximized) gtk_window_maximize(self->window);
}

static void save_window_size(MyApplication* self) {
  if (self->width == 0) return;  // no window was opened
  g_autoptr(GKeyFile) settings = load_window_settings();
  g_key_file_set_integer(settings, "window", "width", self->width);
  g_key_file_set_integer(settings, "window", "height", self->height);
  g_key_file_set_boolean(settings, "window", "maximized", self->maximized);
  g_autoptr(GError) error = nullptr;
  if (!save_window_settings(settings, &error)) {
    g_warning("Failed to save the size of the window: %s", error->message);
  }
}

// The desktop decides the size: maximized, full screen, or next to an edge.
static gboolean has_fixed_size(GtkWindow* window) {
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_window == nullptr) return gtk_window_is_maximized(window);
  const int fixed = GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
                    GDK_WINDOW_STATE_TILED;
  return (gdk_window_get_state(gdk_window) & fixed) != 0;
}

static void window_size_cb(MyApplication* self) {
  if (self->window == nullptr || !gtk_widget_get_mapped(GTK_WIDGET(self->window)))
    return;
  self->maximized = gtk_window_is_maximized(self->window);
  if (!has_fixed_size(self->window)) {
    gtk_window_get_size(self->window, &self->width, &self->height);
  }
}

// Makes the window wider, on the right, up to the width of the screen.
static void grow_window(MyApplication* self, gint by) {
  if (self->window == nullptr || by <= 0 || has_fixed_size(self->window)) return;
  GtkWidget* widget = GTK_WIDGET(self->window);
  GdkMonitor* monitor = gdk_display_get_monitor_at_window(
      gtk_widget_get_display(widget), gtk_widget_get_window(widget));
  GdkRectangle area;
  gdk_monitor_get_workarea(monitor, &area);
  gint width, height;
  gtk_window_get_size(self->window, &width, &height);
  if (width >= area.width) return;
  gtk_window_resize(self->window, MIN(width + by, area.width), height);
}

// Starts another instance of the app, with the same arguments.
static gboolean start_again(MyApplication* self, GError** error) {
  g_autofree gchar* binary = g_file_read_link("/proc/self/exe", error);
  if (binary == nullptr) return FALSE;
  g_autoptr(GStrvBuilder) argv = g_strv_builder_new();
  g_strv_builder_add(argv, binary);
  g_strv_builder_addv(
      argv, const_cast<const char**>(self->dart_entrypoint_arguments));
  g_auto(GStrv) args = g_strv_builder_end(argv);
  return g_spawn_async(nullptr, args, nullptr, G_SPAWN_DEFAULT, nullptr,
                       nullptr, nullptr, error);
}

// Gives the title bar the colours of the app bars (lib/theme.dart).
static void set_titlebar_dark(MyApplication* self, gboolean dark) {
  // the theme's own buttons and icons follow
  g_object_set(gtk_settings_get_default(), "gtk-application-prefer-dark-theme",
               dark, nullptr);
  const char* background = dark ? "#171a20" : "#ffffff";
  const char* text = dark ? "#e7e9ee" : "#16181d";
  const char* border = dark ? "#2a2f38" : "#e3e6eb";
  g_autofree gchar* css = g_strdup_printf(
      "#nerdz-titlebar { background: %s; color: %s; min-height: 36px;"
      " padding: 0 6px; border-width: 0 0 1px 0; border-style: solid;"
      " border-color: %s; box-shadow: none; }"
      "#nerdz-titlebar .title { color: %s; }",
      background, text, border, text);
  g_autoptr(GError) error = nullptr;
  if (!gtk_css_provider_load_from_data(self->titlebar_css, css, -1, &error)) {
    g_warning("Failed to style the title bar: %s", error->message);
  }
}

// Handles the calls of lib/widgets/title_bar.dart.
// The text that a click with the middle button pastes.
static GtkClipboard* primary_selection() {
  return gtk_clipboard_get(GDK_SELECTION_PRIMARY);
}

// Answers the call that asked for the primary selection. Another app gives the
// text, so it takes a while.
static void primary_text_cb(GtkClipboard* clipboard, const gchar* text,
                            gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autoptr(FlValue) result =
      text != nullptr ? fl_value_new_string(text) : fl_value_new_null();
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond_success(call, result, &error)) {
    g_warning("Failed to respond: %s", error->message);
  }
}

// The names of the font families of the system.
static FlValue* font_families() {
  g_autofree PangoFontFamily** families = nullptr;
  gint n = 0;
  pango_font_map_list_families(pango_cairo_font_map_get_default(), &families,
                               &n);
  FlValue* names = fl_value_new_list();
  for (gint i = 0; i < n; i++) {
    fl_value_append_take(
        names, fl_value_new_string(pango_font_family_get_name(families[i])));
  }
  return names;
}

static void window_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  FlValue* args = fl_method_call_get_args(call);
  const gchar* name = fl_method_call_get_name(call);
  const gboolean has_bool = fl_value_get_type(args) == FL_VALUE_TYPE_BOOL;
  g_autoptr(FlMethodResponse) response = nullptr;
  gboolean quit = FALSE;
  if (g_strcmp0(name, "setDark") == 0 && has_bool) {
    set_titlebar_dark(self, fl_value_get_bool(args));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(name, "grow") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_INT) {
    grow_window(self, static_cast<gint>(fl_value_get_int(args)));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(name, "setPrimary") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    gtk_clipboard_set_text(primary_selection(), fl_value_get_string(args), -1);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(name, "getPrimary") == 0) {
    gtk_clipboard_request_text(primary_selection(), primary_text_cb,
                               g_object_ref(call));
    return;
  } else if (g_strcmp0(name, "getFonts") == 0) {
    g_autoptr(FlValue) result = font_families();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (g_strcmp0(name, "getSystemTitleBar") == 0) {
    g_autoptr(FlValue) result = fl_value_new_bool(uses_system_titlebar());
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (g_strcmp0(name, "setSystemTitleBar") == 0 && has_bool) {
    g_autoptr(GError) save_error = nullptr;
    if (save_system_titlebar(fl_value_get_bool(args), &save_error)) {
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "save", save_error->message, nullptr));
    }
  } else if (g_strcmp0(name, "restart") == 0) {
    g_autoptr(GError) start_error = nullptr;
    // the new instance reads it
    save_window_size(self);
    quit = start_again(self, &start_error);
    if (quit) {
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "restart", start_error->message, nullptr));
    }
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(call, response, &error)) {
    g_warning("Failed to respond: %s", error->message);
  }
  if (quit) g_application_quit(G_APPLICATION(self));
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  g_object_add_weak_pointer(G_OBJECT(window),
                            reinterpret_cast<gpointer*>(&self->window));
  restore_window_size(self);
  g_signal_connect_object(window, "size-allocate", G_CALLBACK(window_size_cb),
                          self,
                          static_cast<GConnectFlags>(G_CONNECT_SWAPPED |
                                                     G_CONNECT_AFTER));

  // Client side decorations, unless the user chose the ones of the desktop: the
  // title bar is ours, in the colours of the app. GTK gives it the buttons in
  // the order the desktop is set to. It can't change once the window is
  // realized, so the choice applies from the next start.
  if (!uses_system_titlebar()) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_set_name(GTK_WIDGET(header_bar), "nerdz-titlebar");
    gtk_header_bar_set_title(header_bar, "NERDZ");
    gtk_header_bar_set_has_subtitle(header_bar, FALSE);
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  }
  self->titlebar_css = gtk_css_provider_new();
  gtk_style_context_add_provider_for_screen(
      gtk_widget_get_screen(GTK_WIDGET(window)),
      GTK_STYLE_PROVIDER(self->titlebar_css),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  set_titlebar_dark(self, TRUE);

  gtk_window_set_title(window, "NERDZ");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  files_init(view);
  video_init(view);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->window_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "eu.nerdz.app/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->window_channel,
                                            window_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  save_window_size(MY_APPLICATION(application));
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_weak_pointer(&self->window);
  g_clear_object(&self->titlebar_css);
  g_clear_object(&self->window_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
