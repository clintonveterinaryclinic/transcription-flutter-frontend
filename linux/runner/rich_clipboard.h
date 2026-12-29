#ifndef RUNNER_RICH_CLIPBOARD_H_
#define RUNNER_RICH_CLIPBOARD_H_

#include <flutter_linux/flutter_linux.h>

// Lets lib/util/rich_clipboard.dart copy HTML and plain text together, as long
// as the view exists.
void rich_clipboard_register(FlView* view);

#endif  // RUNNER_RICH_CLIPBOARD_H_
