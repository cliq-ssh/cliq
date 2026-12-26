import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Recursively collects all translation keys from the given [translations] map.
/// If [includeBranches] is true, it will also include keys that have nested maps as values.
Set<String> _translationKeys(
  Map<String, dynamic> translations, {
  String prefix = '',
  bool includeBranches = false,
}) {
  final keys = <String>{};

  for (final entry in translations.entries) {
    final path = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
    final value = entry.value;
    if (value is Map<String, dynamic>) {
      if (includeBranches) keys.add(path);
      keys.addAll(
        _translationKeys(value, prefix: path, includeBranches: includeBranches),
      );
    } else {
      keys.add(path);
    }
  }

  return keys;
}

/// Reads the translation file with the given [fileName] and returns its contents as a Map.
Future<Map<String, dynamic>> _readTranslations(String fileName) async {
  final content = await File('assets/translations/$fileName').readAsString();
  return jsonDecode(content) as Map<String, dynamic>;
}

/// Recursively checks that the keys in [translations] are sorted alphabetically.
void _expectSorted(
  Map<String, dynamic> translations,
  String fileName, [
  String prefix = '',
]) {
  final keys = translations.keys.toList();
  final sortedKeys = [...keys]..sort();
  final path = prefix.isEmpty ? fileName : '$fileName:$prefix';

  expect(keys, sortedKeys, reason: '$path is not alphabetically sorted');

  for (final entry in translations.entries) {
    if (entry.value is Map<String, dynamic>) {
      _expectSorted(
        entry.value as Map<String, dynamic>,
        fileName,
        prefix.isEmpty ? entry.key : '$prefix.${entry.key}',
      );
    }
  }
}

void main() {
  final files = Directory('assets/translations')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList(growable: false);

  test('all translation files are alphabetically sorted', () async {
    for (final file in files) {
      final translations =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _expectSorted(translations, file.uri.pathSegments.last);
    }
  });

  test('translation keys match the english base', () async {
    final baseTranslations = await _readTranslations('en-US.json');
    final base = _translationKeys(baseTranslations);
    final basePaths = _translationKeys(baseTranslations, includeBranches: true);

    for (final locale
        in files
            .where((file) => file.uri.pathSegments.last != 'en-US.json')
            .map((file) => file.uri.pathSegments.last)) {
      final localeTranslations = await _readTranslations(locale);
      final translations = _translationKeys(localeTranslations);
      final localePaths = _translationKeys(
        localeTranslations,
        includeBranches: true,
      );
      final unexpected = localePaths.difference(basePaths);
      expect(
        unexpected.isEmpty,
        isTrue,
        reason: '$locale contains keys not in en-US.json',
      );

      // ignore: avoid_print
      print(
        '$locale: ${base.difference(translations).length} missing translation keys',
      );
    }
  });
}
