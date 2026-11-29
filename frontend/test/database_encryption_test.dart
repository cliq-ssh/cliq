import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('SQLite3MultipleCiphers encrypts and reopens database files', () async {
    final directory = await Directory.systemTemp.createTemp();
    addTearDown(() => directory.delete(recursive: true));

    final file = File('${directory.path}${Platform.pathSeparator}encrypted.db');
    const key = 'test-database-key';

    final database = sqlite3.open(file.path);
    try {
      expect(database.select('PRAGMA cipher;'), isNotEmpty);
      database.execute("PRAGMA key = '$key'");
      database.execute('CREATE TABLE test (value TEXT)');
      database.execute("INSERT INTO test VALUES ('encrypted')");
    } finally {
      database.close();
    }

    final unkeyedDatabase = sqlite3.open(file.path);
    try {
      expect(
        () => unkeyedDatabase.select('SELECT * FROM test'),
        throwsA(isA<SqliteException>()),
      );
    } finally {
      unkeyedDatabase.close();
    }

    final keyedDatabase = sqlite3.open(file.path);
    try {
      keyedDatabase.execute("PRAGMA key = '$key'");
      expect(
        keyedDatabase.select('SELECT value FROM test').single['value'],
        'encrypted',
      );
    } finally {
      keyedDatabase.close();
    }
  });
}
