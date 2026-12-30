#ifndef FLUTTER_PLUGIN_CLIQ_DRAG_PLUGIN_H_
#define FLUTTER_PLUGIN_CLIQ_DRAG_PLUGIN_H_

#include <flutter_plugin_registrar.h>

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __declspec(dllexport)
#else
#define FLUTTER_PLUGIN_EXPORT __declspec(dllimport)
#endif

#if defined(__cplusplus)
extern "C" {
#endif

// Drags data between the windows of the app as native OLE drags with a
// preview. The Dart side is lib/src/drag_controller.dart.
FLUTTER_PLUGIN_EXPORT void CliqDragPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar);

#if defined(__cplusplus)
}  // extern "C"
#endif

#endif  // FLUTTER_PLUGIN_CLIQ_DRAG_PLUGIN_H_
