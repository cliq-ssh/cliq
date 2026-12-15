import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:cliq/modules/connections/data/connection_credentials.repository.dart';
import 'package:cliq/modules/connections/data/connections.repository.dart';
import 'package:cliq/modules/connections/model/connection_icons.model.dart';
import 'package:cliq/modules/credentials/data/credentials.repository.dart';
import 'package:cliq/modules/credentials/model/credential_type.model.dart';
import 'package:cliq/modules/identities/data/identities.repository.dart';
import 'package:cliq/modules/identities/data/identity_credentials.repository.dart';
import 'package:cliq/modules/keys/data/key.repository.dart';
import 'package:cliq/modules/settings/data/custom_terminal_themes.repository.dart';
import 'package:cliq/modules/settings/data/known_hosts.repository.dart';
import 'package:cliq/modules/settings/data/logs.repository.dart';
import 'package:cliq/modules/settings/model/terminal_typography.model.dart';
import 'package:cliq/modules/vaults/data/vaults.repository.dart';
import 'package:cliq/shared/data/converters/color_converter.dart';
import 'package:cliq/shared/data/converters/terminal_typography_converter.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/utils/path_provider.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

part 'database.g.dart';

/// A type alias for database identifiers, represented as strings (uuids)
typedef DbId = String;

const kDbFileName = 'cliq_db.sqlite';
final Future<File> databaseFile = PathProvider.applicationSupportDirectory.then(
  (directory) => File(CliqDatabase.buildDbFilePath(directory.path)),
);

const _encryptedDatabaseBackupSuffix = '.unencrypted.bak';
const _encryptedDatabaseTempSuffix = '.encrypted.tmp';

// encryption key generation
const _databaseEncryptionKeyLengthBytes = 32;
const _bitsPerByte = 8;
const _hexadecimalRadix = 16;
const _hexadecimalCharactersPerByte = 2;

@DriftDatabase(
  include: {
    '../../modules/connections/data/connections.drift',
    '../../modules/credentials/data/credentials.drift',
    '../../modules/identities/data/identities.drift',
    '../../modules/keys/data/keys.drift',
    '../../modules/settings/data/custom_terminal_themes.drift',
    '../../modules/settings/data/known_hosts.drift',
    '../../modules/settings/data/logs.drift',
    '../../modules/vaults/data/vaults.drift',
  },
)
final class CliqDatabase extends _$CliqDatabase {
  static late CliqDatabase instance;
  static String? _databaseEncryptionKey;

  late final keysRepository = KeyRepository(this);
  late final credentialsRepository = CredentialsRepository(this);
  late final identitiesRepository = IdentitiesRepository(this);
  late final connectionsRepository = ConnectionsRepository(this);
  late final customTerminalThemesRepository = CustomTerminalThemesRepository(
    this,
  );
  late final knownHostsRepository = KnownHostsRepository(this);
  late final logsRepository = LogsRepository(this);
  late final vaultsRepository = VaultsRepository(this);

  late final identityCredentialsRepository = IdentityCredentialsRepository(
    this,
  );
  late final connectionsCredentialsRepository = ConnectionCredentialsRepository(
    this,
  );

  new([QueryExecutor? executor]) : super(executor ?? _openConnection());

  static Future<void> initializeEncryption() async {
    if (kDebugMode) return;

    final storedKey = await StoreKey.databaseEncryptionKey.readAsync();
    final key = storedKey ?? _generateEncryptionKey();
    if (storedKey == null) {
      await StoreKey.databaseEncryptionKey.writeAsync(key);
    }

    _databaseEncryptionKey = key;
    await _encryptExistingDatabase(key);
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<void> deleteAllTables() async {
    await customStatement('PRAGMA foreign_keys = OFF');
    for (final table in allTables) {
      await delete(table).go();
    }
    await customStatement('PRAGMA foreign_keys = ON');
  }

  Future<void> deleteDatabaseFile() async {
    await executor.close();
    final dbFile = await databaseFile;
    if (dbFile.existsSync()) {
      dbFile.deleteSync();
    }
  }

  static QueryExecutor _openConnection() {
    final key = _databaseEncryptionKey;
    if (!kDebugMode && key == null) {
      throw StateError(
        'The encrypted database key was not initialized before opening the database.',
      );
    }

    return driftDatabase(
      name: 'cliq_db',
      native: DriftNativeOptions(
        databaseDirectory: () => PathProvider.applicationSupportDirectory,
        setup: kDebugMode
            ? null
            : (database) {
                if (database.select('PRAGMA cipher;').isEmpty) {
                  throw StateError(
                    'SQLite3MultipleCiphers is unavailable; refusing to open an unencrypted release database.',
                  );
                }
                database.execute("PRAGMA key = '${_escapeSqlString(key!)}'");
              },
      ),
    );
  }

  static String _generateEncryptionKey() {
    final random = Random.secure();
    return List.generate(
      _databaseEncryptionKeyLengthBytes,
      (_) => random
          .nextInt(1 << _bitsPerByte)
          .toRadixString(_hexadecimalRadix)
          .padLeft(_hexadecimalCharactersPerByte, '0'),
    ).join();
  }

  static Future<void> _encryptExistingDatabase(String key) async {
    final file = await databaseFile;
    final backup = File('${file.path}$_encryptedDatabaseBackupSuffix');
    final temporary = File('${file.path}$_encryptedDatabaseTempSuffix');

    if (!file.existsSync() && backup.existsSync()) {
      await backup.rename(file.path);
    }
    if (!file.existsSync()) return;

    if (_isReadableDatabase(file.path)) {
      if (temporary.existsSync()) temporary.deleteSync();

      final plaintext = sqlite.sqlite3.open(file.path);
      try {
        plaintext.execute("VACUUM INTO '${_escapeSqlString(temporary.path)}'");
      } finally {
        plaintext.close();
      }

      final encrypted = sqlite.sqlite3.open(temporary.path);
      try {
        encrypted.execute("PRAGMA rekey = '${_escapeSqlString(key)}'");
        encrypted.select('SELECT count(*) FROM sqlite_master');
      } finally {
        encrypted.close();
      }

      if (_isReadableDatabase(temporary.path) ||
          !_isReadableDatabase(temporary.path, key: key)) {
        throw StateError(
          'Failed to encrypt the existing database; the original database was left untouched.',
        );
      }

      if (backup.existsSync()) backup.deleteSync();
      await file.rename(backup.path);
      try {
        await temporary.rename(file.path);
      } catch (_) {
        await backup.rename(file.path);
        rethrow;
      }
      await backup.delete();
      return;
    }

    if (!_isReadableDatabase(file.path, key: key)) {
      throw StateError(
        'The database cannot be opened with its stored encryption key. '
        'The database file or secure-storage key may be unavailable.',
      );
    }

    if (backup.existsSync()) backup.deleteSync();
  }

  static bool _isReadableDatabase(String path, {String? key}) {
    final database = sqlite.sqlite3.open(path);
    try {
      if (key != null) {
        database.execute("PRAGMA key = '${_escapeSqlString(key)}'");
      }
      database.select('SELECT count(*) FROM sqlite_master');
      return true;
    } on sqlite.SqliteException {
      return false;
    } finally {
      database.close();
    }
  }

  static String _escapeSqlString(String value) =>
      value.replaceAll('\'', '\'\'');

  static String buildDbFilePath(String supportPath) {
    return '$supportPath${Platform.pathSeparator}$kDbFileName';
  }
}
