#ifndef NERDZ_VIDEO_H_
#define NERDZ_VIDEO_H_

#include <flutter_linux/flutter_linux.h>

// Plays the videos of the app with GStreamer (lib/state/linux_video.dart).
// WebKitGTK, of the login page, already needs it.
void video_init(FlView* view);

#endif  // NERDZ_VIDEO_H_
