#ifndef FLUTTER_PLUGIN_CLIQ_DRAG_PLUGIN_H_
#define FLUTTER_PLUGIN_CLIQ_DRAG_PLUGIN_H_

#include <flutter_linux/flutter_linux.h>

G_BEGIN_DECLS

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __attribute__((visibility("default")))
#else
#define FLUTTER_PLUGIN_EXPORT
#endif

// Drags data between the windows of the app as native drags with a preview.
// The Dart side is lib/src/drag_controller.dart.
FLUTTER_PLUGIN_EXPORT void cliq_drag_plugin_register_with_registrar(
    FlPluginRegistrar* registrar);

G_END_DECLS

#endif  // FLUTTER_PLUGIN_CLIQ_DRAG_PLUGIN_H_
