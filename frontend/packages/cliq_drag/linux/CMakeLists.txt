cmake_minimum_required(VERSION 3.10)
project(cliq_drag LANGUAGES CXX)

# the Flutter tooling expects this name
set(PLUGIN_NAME "cliq_drag_plugin")

add_library(${PLUGIN_NAME} SHARED "cliq_drag_plugin.cc")
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter PkgConfig::GTK)

set(cliq_drag_bundled_libraries "" PARENT_SCOPE)
