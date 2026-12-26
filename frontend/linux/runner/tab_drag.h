#ifndef RUNNER_TAB_DRAG_H_
#define RUNNER_TAB_DRAG_H_

#include <flutter_linux/flutter_linux.h>

// Drags tabs between windows as native drags with a preview.
// The Dart side is lib/shared/provider/tab_drag.provider.dart.
void tab_drag_register(FlView* view);

#endif  // RUNNER_TAB_DRAG_H_
