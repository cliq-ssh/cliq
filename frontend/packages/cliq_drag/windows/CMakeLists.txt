cmake_minimum_required(VERSION 3.14)
project(cliq_drag LANGUAGES CXX)
cmake_policy(VERSION 3.14...3.25)

# the Flutter tooling expects this name
set(PLUGIN_NAME "cliq_drag_plugin")

add_library(${PLUGIN_NAME} SHARED
  "include/cliq_drag/cliq_drag_plugin.h"
  "cliq_drag_plugin.cpp"
)
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter flutter_wrapper_plugin ole32 shell32 uuid)

set(cliq_drag_bundled_libraries "" PARENT_SCOPE)
