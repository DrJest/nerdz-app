#include "video.h"

#include <gst/app/gstappsink.h>
#include <gst/gst.h>
#include <gst/video/video.h>

#include <cstring>
#include <initializer_list>

// ---- the texture: the last frame, for the render thread of Flutter ---------

struct _VideoTexture {
  FlPixelBufferTexture parent_instance;
  GMutex mutex;
  // The frame to show from the next time Flutter draws. The mutex guards it.
  GstSample* next;
  // The one Flutter reads, only touched by its thread.
  GstSample* shown;
  GstVideoFrame frame;
  // The rows without padding, for the frames that have it.
  GByteArray* rows;
};

G_DECLARE_FINAL_TYPE(VideoTexture, video_texture, NERDZ, VIDEO_TEXTURE,
                     FlPixelBufferTexture)
G_DEFINE_TYPE(VideoTexture, video_texture, fl_pixel_buffer_texture_get_type())

static void release_shown(VideoTexture* self) {
  if (self->shown == nullptr) return;
  gst_video_frame_unmap(&self->frame);
  g_clear_pointer(&self->shown, gst_sample_unref);
}

static void show_sample(VideoTexture* self, GstSample* sample) {
  GstVideoInfo info;
  if (!gst_video_info_from_caps(&info, gst_sample_get_caps(sample))) {
    gst_sample_unref(sample);
    return;
  }
  release_shown(self);
  if (gst_video_frame_map(&self->frame, &info, gst_sample_get_buffer(sample),
                          GST_MAP_READ)) {
    self->shown = sample;
  } else {
    gst_sample_unref(sample);
  }
}

static gboolean video_texture_copy_pixels(FlPixelBufferTexture* texture,
                                          const uint8_t** buffer,
                                          uint32_t* width, uint32_t* height,
                                          GError** error) {
  VideoTexture* self = NERDZ_VIDEO_TEXTURE(texture);
  g_mutex_lock(&self->mutex);
  GstSample* next = self->next;
  self->next = nullptr;
  g_mutex_unlock(&self->mutex);
  if (next != nullptr) show_sample(self, next);
  if (self->shown == nullptr) {
    g_set_error_literal(error, g_quark_from_static_string("nerdz-video"), 0,
                        "No frame yet");
    return FALSE;
  }
  const gint w = GST_VIDEO_FRAME_WIDTH(&self->frame);
  const gint h = GST_VIDEO_FRAME_HEIGHT(&self->frame);
  const gint stride = GST_VIDEO_FRAME_PLANE_STRIDE(&self->frame, 0);
  const guint8* data = static_cast<const guint8*>(
      GST_VIDEO_FRAME_PLANE_DATA(&self->frame, 0));
  *width = w;
  *height = h;
  if (stride == w * 4) {
    *buffer = data;
    return TRUE;
  }
  g_byte_array_set_size(self->rows, w * 4 * h);
  for (gint y = 0; y < h; y++) {
    memcpy(self->rows->data + y * w * 4, data + y * stride, w * 4);
  }
  *buffer = self->rows->data;
  return TRUE;
}

static void video_texture_finalize(GObject* object) {
  VideoTexture* self = NERDZ_VIDEO_TEXTURE(object);
  release_shown(self);
  g_clear_pointer(&self->next, gst_sample_unref);
  g_byte_array_unref(self->rows);
  g_mutex_clear(&self->mutex);
  G_OBJECT_CLASS(video_texture_parent_class)->finalize(object);
}

static void video_texture_class_init(VideoTextureClass* klass) {
  FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels = video_texture_copy_pixels;
  G_OBJECT_CLASS(klass)->finalize = video_texture_finalize;
}

static void video_texture_init(VideoTexture* self) {
  g_mutex_init(&self->mutex);
  self->rows = g_byte_array_new();
}

// ---- the players -----------------------------------------------------------

static FlTextureRegistrar* registrar;
static FlMethodChannel* channel;
// By the id of their texture.
static GHashTable* players;

typedef struct {
  gint64 id;
  GstElement* pipeline;
  VideoTexture* texture;
  guint watch;
  // The size is known, and the app too.
  gboolean ready;
  gboolean playing;
  gboolean buffering;
  // A seek is in progress, to [target]; the one asked meanwhile, or -1.
  gboolean seeking;
  gint64 target;
  gint64 next_seek;
} Player;

// Sends an event of [player] to the app. Takes [args], a map or null.
static void send(Player* player, const gchar* event, FlValue* args) {
  g_autoptr(FlValue) message = args != nullptr ? args : fl_value_new_map();
  fl_value_set_string_take(message, "id", fl_value_new_int(player->id));
  fl_method_channel_invoke_method(channel, event, message, nullptr, nullptr,
                                  nullptr);
}

static gboolean frame_cb(gpointer texture) {
  // false when the player is gone
  fl_texture_registrar_mark_texture_frame_available(registrar,
                                                    FL_TEXTURE(texture));
  return G_SOURCE_REMOVE;
}

// In a thread of GStreamer.
static void take_sample(VideoTexture* texture, GstSample* sample) {
  if (sample == nullptr) return;
  g_mutex_lock(&texture->mutex);
  GstSample* old = texture->next;
  texture->next = sample;
  g_mutex_unlock(&texture->mutex);
  // one that Flutter had no time to draw
  if (old != nullptr) gst_sample_unref(old);
  g_idle_add_full(G_PRIORITY_DEFAULT, frame_cb, g_object_ref(texture),
                  g_object_unref);
}

static GstFlowReturn preroll_cb(GstAppSink* sink, gpointer texture) {
  take_sample(NERDZ_VIDEO_TEXTURE(texture), gst_app_sink_pull_preroll(sink));
  return GST_FLOW_OK;
}

static GstFlowReturn sample_cb(GstAppSink* sink, gpointer texture) {
  take_sample(NERDZ_VIDEO_TEXTURE(texture), gst_app_sink_pull_sample(sink));
  return GST_FLOW_OK;
}

static void apply_state(Player* player) {
  gst_element_set_state(player->pipeline, player->playing && !player->buffering
                                              ? GST_STATE_PLAYING
                                              : GST_STATE_PAUSED);
}

static void seek(Player* player, gint64 to) {
  if (player->seeking) {
    // a drag asks for many: only the last one matters
    player->next_seek = to;
    return;
  }
  player->target = to;
  player->seeking = gst_element_seek_simple(
      player->pipeline, GST_FORMAT_TIME,
      static_cast<GstSeekFlags>(GST_SEEK_FLAG_FLUSH | GST_SEEK_FLAG_ACCURATE),
      to);
}

static gint64 position_of(Player* player) {
  gint64 position = 0;
  if (player->next_seek >= 0) return player->next_seek;
  if (player->seeking) return player->target;
  if (!gst_element_query_position(player->pipeline, GST_FORMAT_TIME, &position))
    return 0;
  return position;
}

// The first frame is there.
static void send_ready(Player* player) {
  g_autoptr(GstElement) sink = nullptr;
  g_object_get(player->pipeline, "video-sink", &sink, nullptr);
  g_autoptr(GstPad) pad = gst_element_get_static_pad(sink, "sink");
  g_autoptr(GstCaps) caps = gst_pad_get_current_caps(pad);
  GstVideoInfo info;
  gint width = 0, height = 0;
  if (caps != nullptr && gst_video_info_from_caps(&info, caps)) {
    height = GST_VIDEO_INFO_HEIGHT(&info);
    // as it is shown, also when its pixels are not square
    width = gst_util_uint64_scale_int(GST_VIDEO_INFO_WIDTH(&info),
                                      GST_VIDEO_INFO_PAR_N(&info),
                                      GST_VIDEO_INFO_PAR_D(&info));
  }
  gint64 duration = 0;
  if (!gst_element_query_duration(player->pipeline, GST_FORMAT_TIME, &duration))
    duration = 0;
  FlValue* args = fl_value_new_map();
  fl_value_set_string_take(args, "width", fl_value_new_int(width));
  fl_value_set_string_take(args, "height", fl_value_new_int(height));
  fl_value_set_string_take(args, "duration",
                           fl_value_new_int(duration / GST_MSECOND));
  send(player, "initialized", args);
}

// The video cannot go on.
static void fail(Player* player, const gchar* error) {
  FlValue* args = fl_value_new_map();
  fl_value_set_string_take(args, "message", fl_value_new_string(error));
  send(player, "error", args);
  player->playing = FALSE;
  gst_element_set_state(player->pipeline, GST_STATE_NULL);
}

// Whether [message] says that no decoder is installed for the images of the video.
// GStreamer would play the sound alone.
static gboolean misses_video_decoder(GstMessage* message) {
  const GstStructure* missing = gst_message_get_structure(message);
  if (missing == nullptr || !gst_structure_has_name(missing, "missing-plugin") ||
      g_strcmp0(gst_structure_get_string(missing, "type"), "decoder") != 0)
    return FALSE;
  const GValue* detail = gst_structure_get_value(missing, "detail");
  if (detail == nullptr || !GST_VALUE_HOLDS_CAPS(detail)) return FALSE;
  const GstCaps* caps = gst_value_get_caps(detail);
  return !gst_caps_is_any(caps) && !gst_caps_is_empty(caps) &&
         g_str_has_prefix(
             gst_structure_get_name(gst_caps_get_structure(caps, 0)), "video/");
}

static gboolean bus_cb(GstBus* bus, GstMessage* message, gpointer user_data) {
  Player* player = static_cast<Player*>(user_data);
  switch (GST_MESSAGE_TYPE(message)) {
    case GST_MESSAGE_ASYNC_DONE:
      player->seeking = FALSE;
      if (!player->ready) {
        player->ready = TRUE;
        send_ready(player);
      }
      if (player->next_seek >= 0) {
        const gint64 to = player->next_seek;
        player->next_seek = -1;
        seek(player, to);
      }
      break;
    case GST_MESSAGE_BUFFERING: {
      gint percent = 100;
      gst_message_parse_buffering(message, &percent);
      const gboolean buffering = percent < 100;
      if (buffering == player->buffering) break;
      player->buffering = buffering;
      apply_state(player);
      send(player, buffering ? "bufferingStart" : "bufferingEnd", nullptr);
      break;
    }
    case GST_MESSAGE_CLOCK_LOST:
      gst_element_set_state(player->pipeline, GST_STATE_PAUSED);
      apply_state(player);
      break;
    case GST_MESSAGE_EOS:
      send(player, "completed", nullptr);
      break;
    case GST_MESSAGE_ELEMENT:
      if (misses_video_decoder(message))
        fail(player, "No decoder for this video is installed");
      break;
    case GST_MESSAGE_ERROR: {
      g_autoptr(GError) error = nullptr;
      g_autofree gchar* details = nullptr;
      gst_message_parse_error(message, &error, &details);
      g_warning("Video: %s (%s)", error->message, details);
      fail(player, error->message);
      break;
    }
    default:
      break;
  }
  return G_SOURCE_CONTINUE;
}

static void player_free(gpointer data) {
  Player* player = static_cast<Player*>(data);
  g_source_remove(player->watch);
  gst_element_set_state(player->pipeline, GST_STATE_NULL);
  gst_object_unref(player->pipeline);
  fl_texture_registrar_unregister_texture(registrar,
                                          FL_TEXTURE(player->texture));
  g_object_unref(player->texture);
  g_free(player);
}

// Where the sound goes: PulseAudio (PipeWire too), or ALSA, or nowhere. Not the
// choice of GStreamer: without a sound server it tries them all, and OpenAL
// crashes the app.
static GstElement* audio_sink_new() {
  for (const gchar* name : {"pulsesink", "alsasink"}) {
    GstElement* sink = gst_element_factory_make(name, nullptr);
    if (sink == nullptr) continue;
    const gboolean works = gst_element_set_state(sink, GST_STATE_READY) !=
                           GST_STATE_CHANGE_FAILURE;
    gst_element_set_state(sink, GST_STATE_NULL);
    if (works) return sink;
    gst_object_unref(sink);
  }
  GstElement* silence = gst_element_factory_make("fakesink", nullptr);
  if (silence != nullptr) g_object_set(silence, "sync", TRUE, nullptr);
  return silence;
}

// Null if GStreamer has no player.
static Player* player_new(const gchar* url) {
  if (!gst_init_check(nullptr, nullptr, nullptr)) return nullptr;
  GstElement* pipeline = gst_element_factory_make("playbin", nullptr);
  GstElement* sink = gst_element_factory_make("appsink", nullptr);
  if (pipeline == nullptr || sink == nullptr) {
    g_clear_object(&pipeline);
    g_clear_object(&sink);
    return nullptr;
  }
  Player* player = g_new0(Player, 1);
  player->next_seek = -1;
  player->pipeline = GST_ELEMENT(gst_object_ref_sink(pipeline));
  player->texture =
      NERDZ_VIDEO_TEXTURE(g_object_new(video_texture_get_type(), nullptr));
  fl_texture_registrar_register_texture(registrar, FL_TEXTURE(player->texture));
  player->id = fl_texture_get_id(FL_TEXTURE(player->texture));

  g_autoptr(GstCaps) caps =
      gst_caps_from_string("video/x-raw,format=RGBA");
  g_object_set(sink, "caps", caps, "max-buffers", 1, "drop", TRUE, "sync", TRUE,
               nullptr);
  GstAppSinkCallbacks callbacks = {};
  callbacks.new_preroll = preroll_cb;
  callbacks.new_sample = sample_cb;
  gst_app_sink_set_callbacks(GST_APP_SINK(sink), &callbacks,
                             g_object_ref(player->texture), g_object_unref);
  g_object_set(pipeline, "uri", url, "video-sink", sink, "audio-sink",
               audio_sink_new(), nullptr);

  g_autoptr(GstBus) bus = gst_element_get_bus(pipeline);
  player->watch = gst_bus_add_watch(bus, bus_cb, player);
  gst_element_set_state(pipeline, GST_STATE_PAUSED);
  return player;
}

// Whether playbin finds a decoder of [format].
static gboolean decodes(const gchar* format) {
  g_autoptr(GstCaps) caps = gst_caps_from_string(format);
  GList* decoders = gst_element_factory_list_get_elements(
      GST_ELEMENT_FACTORY_TYPE_DECODER, GST_RANK_MARGINAL);
  GList* able =
      gst_element_factory_list_filter(decoders, caps, GST_PAD_SINK, FALSE);
  const gboolean found = able != nullptr;
  gst_plugin_feature_list_free(able);
  gst_plugin_feature_list_free(decoders);
  return found;
}

// Whether the usual video files play: H.264 and AAC, not in the "good" plugins.
// They come with gst-libav or the "bad" ones, as each distribution builds them:
// the decoders count, not the packages.
static gboolean plays_files() {
  return gst_init_check(nullptr, nullptr, nullptr) && decodes("video/x-h264") &&
         decodes("audio/mpeg,mpegversion=4");
}

// The number at [key] of [args], or 0.
static double number_at(FlValue* args, const gchar* key) {
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr) return 0;
  switch (fl_value_get_type(value)) {
    case FL_VALUE_TYPE_INT:
      return static_cast<double>(fl_value_get_int(value));
    case FL_VALUE_TYPE_FLOAT:
      return fl_value_get_float(value);
    default:
      return 0;
  }
}

static FlMethodResponse* create(FlValue* args) {
  FlValue* url = fl_value_lookup_string(args, "url");
  Player* player =
      url != nullptr && fl_value_get_type(url) == FL_VALUE_TYPE_STRING
          ? player_new(fl_value_get_string(url))
          : nullptr;
  if (player == nullptr) {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "create", "GStreamer cannot play videos", nullptr));
  }
  g_hash_table_insert(players, &player->id, player);
  g_autoptr(FlValue) id = fl_value_new_int(player->id);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(id));
}

static FlMethodResponse* control(const gchar* name, FlValue* args) {
  const gint64 id = static_cast<gint64>(number_at(args, "id"));
  Player* player = static_cast<Player*>(g_hash_table_lookup(players, &id));
  g_autoptr(FlValue) result = nullptr;
  if (player == nullptr) {
    // it was disposed of while the call came
  } else if (g_strcmp0(name, "play") == 0 || g_strcmp0(name, "pause") == 0) {
    player->playing = g_strcmp0(name, "play") == 0;
    apply_state(player);
  } else if (g_strcmp0(name, "seek") == 0) {
    seek(player, static_cast<gint64>(number_at(args, "to")) * GST_MSECOND);
  } else if (g_strcmp0(name, "volume") == 0) {
    const double volume = number_at(args, "to");
    // the sound server remembers the volume of the app: silence is not one
    g_object_set(player->pipeline, "mute", volume <= 0, nullptr);
    if (volume > 0) g_object_set(player->pipeline, "volume", volume, nullptr);
  } else if (g_strcmp0(name, "position") == 0) {
    result = fl_value_new_int(position_of(player) / GST_MSECOND);
  } else if (g_strcmp0(name, "dispose") == 0) {
    g_hash_table_remove(players, &id);
  } else {
    return FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

static void call_cb(FlMethodChannel* channel, FlMethodCall* call,
                    gpointer user_data) {
  const gchar* name = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (g_strcmp0(name, "init") == 0) {
    // the app started again (a hot restart)
    g_hash_table_remove_all(players);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(name, "playsFiles") == 0) {
    g_autoptr(FlValue) plays = fl_value_new_bool(plays_files());
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(plays));
  } else if (fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  } else if (g_strcmp0(name, "create") == 0) {
    response = create(args);
  } else {
    response = control(name, args);
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(call, response, &error)) {
    g_warning("Failed to respond: %s", error->message);
  }
}

// The window closes: the threads of GStreamer end before the ones of Flutter.
static void view_destroy_cb(GtkWidget* view, gpointer user_data) {
  g_hash_table_remove_all(players);
}

void video_init(FlView* view) {
  FlEngine* engine = fl_view_get_engine(view);
  registrar = FL_TEXTURE_REGISTRAR(
      g_object_ref(fl_engine_get_texture_registrar(engine)));
  players = g_hash_table_new_full(g_int64_hash, g_int64_equal, nullptr,
                                  player_free);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(fl_engine_get_binary_messenger(engine),
                                  "eu.nerdz.app/video", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, call_cb, nullptr, nullptr);
  g_signal_connect(view, "destroy", G_CALLBACK(view_destroy_cb), nullptr);
}
