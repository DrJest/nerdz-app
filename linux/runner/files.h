#ifndef NERDZ_FILES_H_
#define NERDZ_FILES_H_

#include <flutter_linux/flutter_linux.h>

// Gives the app the files dropped on [view], and the files and images copied
// in the other apps (lib/widgets/media_drop.dart).
void files_init(FlView* view);

#endif  // NERDZ_FILES_H_
