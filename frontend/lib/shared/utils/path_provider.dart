import 'dart:io';

import 'package:cliq/shared/data/database.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart' as pp;

/// A wrapper around the `path_provider` package to separate debug and release builds.
final class PathProvider {
  /// Path to a directory where the application may place application-specific cache files.
  ///
  /// In debug mode this is a `debug` subfolder of what [pp.getApplicationCacheDirectory] returns.
  static final Future<Directory> applicationSupportDirectory =
      _resolveApplicationCacheDirectory();

  static Future<Directory> _resolveApplicationCacheDirectory() async {
    final cache = await pp.getApplicationCacheDirectory();
    final base = kDebugMode ? Directory('${cache.path}/debug') : cache;

    // the non-sandboxed macOS build keeps using the database of an earlier
    // sandboxed install, found in the App Sandbox container
    if (Platform.isMacOS) {
      final sandboxed = _sandboxContainerOf(base, cache);
      if (sandboxed != null &&
          File('${sandboxed.path}/$kDbFileName').existsSync()) {
        return sandboxed;
      }
    }

    return base.create(recursive: true);
  }

  /// [dir] inside the App Sandbox container, null if it already is there
  static Directory? _sandboxContainerOf(Directory dir, Directory cache) {
    final home = Platform.environment['HOME'];
    if (home == null || !dir.path.startsWith('$home/')) return null;
    if (dir.path.startsWith('$home/Library/Containers/')) return null;

    final bundleId = cache.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    return Directory(
      '$home/Library/Containers/$bundleId/Data${dir.path.substring(home.length)}',
    );
  }
}
