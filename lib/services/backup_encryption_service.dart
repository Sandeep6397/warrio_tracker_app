import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../utils/app_logger.dart';

/// Base type for all errors raised by [BackupEncryptionService].
sealed class BackupEncryptionException implements Exception {
  final String message;
  const BackupEncryptionException(this.message);

  @override
  String toString() => message;
}

/// The passphrase was wrong, OR the encrypted backup bytes were corrupted /
/// tampered with. AES-GCM authentication cannot distinguish between the two
/// cases, so callers must show a single, non-specific error for both to avoid
/// leaking information to an attacker.
class WrongPassphraseOrCorruptedDataException
    extends BackupEncryptionException {
  const WrongPassphraseOrCorruptedDataException()
    : super(
        'Incorrect passphrase, or this backup file is corrupted/tampered '
        'with.',
      );
}

/// The supplied bytes are not a recognizable Warrio Tracker encrypted
/// backup (wrong magic header, truncated, or an unsupported future format
/// version).
class InvalidBackupFormatException extends BackupEncryptionException {
  const InvalidBackupFormatException(super.message);
}

/// Thrown when a passphrase does not meet the minimum safety bar required
/// before we will use it to protect a backup.
class WeakPassphraseException extends BackupEncryptionException {
  const WeakPassphraseException(super.message);
}

/// Qualitative passphrase strength used to drive setup-screen UI feedback.
enum PassphraseStrength { tooShort, weak, acceptable, strong }

/// Client-side encryption for Google Drive backups.
///
/// Nothing in this class ever talks to the network - it only ever
/// transforms bytes already in memory. The passphrase (and the key derived
/// from it) never leave the device; Google only ever sees the final
/// ciphertext blob produced by [encryptBytes].
///
/// ## Format (all integers big-endian / network order is irrelevant - every
/// field is a fixed-size byte blob):
/// ```
/// [ magic "WTBK" (4B) ][ version (1B) ][ salt (16B) ][ nonce (12B) ]
/// [ cipherText (N bytes) ][ GCM tag / mac (16B) ]
/// ```
/// `salt` and `nonce` are not secret - they are stored alongside the
/// ciphertext (standard practice) and are freshly randomized on every call
/// to [encryptBytes] so the same plaintext+passphrase never produces the
/// same bytes twice.
class BackupEncryptionService {
  static const List<int> _magic = [0x57, 0x54, 0x42, 0x4B]; // "WTBK"
  static const int _formatVersion = 1;
  static const int _saltLength = 16;
  static const int _nonceLength = 12; // AesGcm.defaultNonceLength
  static const int _macLength = 16; // AES-GCM tag length
  static const int _headerLength =
      4 /* magic */ + 1 /* version */ + _saltLength + _nonceLength;
  static const int _minimumEncryptedLength = _headerLength + _macLength;

  /// Minimum passphrase length we will accept at all. Below this we refuse
  /// to even attempt encryption, since the backup would be trivially
  /// brute-forceable.
  static const int minPassphraseLength = 8;

  /// Argon2id tuning. Chosen as a mobile-friendly balance between security
  /// and not freezing the UI for too long on low-end devices (a handful of
  /// seconds at most). Exposed so tests can inject cheaper parameters.
  final int _argonMemoryKiB;
  final int _argonIterations;
  final int _argonParallelism;
  final Random _random;

  BackupEncryptionService({
    int argonMemoryKiB = 19456, // 19 MiB
    int argonIterations = 3,
    int argonParallelism = 1,
    Random? random,
  }) : _argonMemoryKiB = argonMemoryKiB,
       _argonIterations = argonIterations,
       _argonParallelism = argonParallelism,
       _random = random ?? Random.secure();

  Argon2id get _kdf => Argon2id(
    memory: _argonMemoryKiB,
    parallelism: _argonParallelism,
    iterations: _argonIterations,
    hashLength: 32, // 256-bit key for AES-256-GCM
  );

  AesGcm get _cipher => AesGcm.with256bits(nonceLength: _nonceLength);

  /// Checks passphrase strength for UI feedback. Does not throw - callers
  /// decide how strict to be (see [validatePassphraseOrThrow] for the hard
  /// gate used before actually encrypting).
  static PassphraseStrength checkPassphraseStrength(String passphrase) {
    if (passphrase.length < minPassphraseLength) {
      return PassphraseStrength.tooShort;
    }

    final hasLower = passphrase.contains(RegExp(r'[a-z]'));
    final hasUpper = passphrase.contains(RegExp(r'[A-Z]'));
    final hasDigit = passphrase.contains(RegExp(r'[0-9]'));
    final hasSymbol = passphrase.contains(RegExp(r'[^a-zA-Z0-9]'));
    final varietyScore = [
      hasLower,
      hasUpper,
      hasDigit,
      hasSymbol,
    ].where((b) => b).length;

    if (passphrase.length >= 16 && varietyScore >= 3) {
      return PassphraseStrength.strong;
    }
    if (passphrase.length >= 12 && varietyScore >= 2) {
      return PassphraseStrength.acceptable;
    }
    if (passphrase.length >= minPassphraseLength) {
      return PassphraseStrength.weak;
    }
    return PassphraseStrength.tooShort;
  }

  /// Hard gate used right before encrypting. We allow "weak" (just refuse
  /// "tooShort") so we don't block users who understand the risk, but a
  /// short/empty passphrase is never allowed since it defeats the purpose
  /// of encrypting at all.
  static void validatePassphraseOrThrow(String passphrase) {
    if (checkPassphraseStrength(passphrase) == PassphraseStrength.tooShort) {
      throw WeakPassphraseException(
        'Passphrase must be at least $minPassphraseLength characters long.',
      );
    }
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  /// Encrypts [plainBytes] (e.g. a zipped backup archive) with a key derived
  /// from [passphrase]. Every call uses a fresh random salt and nonce, so
  /// the output is never the same twice even for identical input.
  ///
  /// Throws [WeakPassphraseException] if the passphrase is too short.
  Future<Uint8List> encryptBytes({
    required Uint8List plainBytes,
    required String passphrase,
  }) async {
    validatePassphraseOrThrow(passphrase);

    final salt = _randomBytes(_saltLength);
    final nonce = _randomBytes(_nonceLength);

    AppLogger.info(
      '[BackupEncryption] Deriving key (Argon2id, memory=${_argonMemoryKiB}KiB, '
      'iterations=$_argonIterations)...',
    );
    final secretKey = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );

    final secretBox = await _cipher.encrypt(
      plainBytes,
      secretKey: secretKey,
      nonce: nonce,
    );

    final output = BytesBuilder(copy: false)
      ..add(_magic)
      ..add([_formatVersion])
      ..add(salt)
      ..add(nonce)
      ..add(secretBox.cipherText)
      ..add(secretBox.mac.bytes);

    AppLogger.info(
      '[BackupEncryption] Encrypted ${plainBytes.length} bytes -> '
      '${output.length} bytes',
    );
    return output.toBytes();
  }

  /// Decrypts bytes produced by [encryptBytes].
  ///
  /// Throws:
  /// - [InvalidBackupFormatException] if the bytes are too short, don't
  ///   start with the expected magic header, or declare an unsupported
  ///   format version (e.g. a backup from a newer app version).
  /// - [WrongPassphraseOrCorruptedDataException] if the passphrase is wrong
  ///   or the ciphertext/tag has been corrupted or tampered with.
  Future<Uint8List> decryptBytes({
    required Uint8List encryptedBytes,
    required String passphrase,
  }) async {
    if (encryptedBytes.length < _minimumEncryptedLength) {
      throw const InvalidBackupFormatException(
        'Backup file is too small to be valid.',
      );
    }

    final magic = encryptedBytes.sublist(0, 4);
    for (var i = 0; i < _magic.length; i++) {
      if (magic[i] != _magic[i]) {
        throw const InvalidBackupFormatException(
          'This file is not a Warrio Tracker backup.',
        );
      }
    }

    final version = encryptedBytes[4];
    if (version != _formatVersion) {
      throw InvalidBackupFormatException(
        'This backup was created by an unsupported app version '
        '(format v$version). Please update Warrio Tracker.',
      );
    }

    var offset = 5;
    final salt = encryptedBytes.sublist(offset, offset + _saltLength);
    offset += _saltLength;
    final nonce = encryptedBytes.sublist(offset, offset + _nonceLength);
    offset += _nonceLength;

    final cipherTextAndMac = encryptedBytes.sublist(offset);
    if (cipherTextAndMac.length < _macLength) {
      throw const InvalidBackupFormatException('Backup file is truncated.');
    }
    final cipherText = cipherTextAndMac.sublist(
      0,
      cipherTextAndMac.length - _macLength,
    );
    final macBytes = cipherTextAndMac.sublist(
      cipherTextAndMac.length - _macLength,
    );

    AppLogger.info('[BackupEncryption] Deriving key for decryption...');
    final secretKey = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );

    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));

    try {
      final clearText = await _cipher.decrypt(secretBox, secretKey: secretKey);
      AppLogger.info(
        '[BackupEncryption] Decrypted ${encryptedBytes.length} bytes -> '
        '${clearText.length} bytes',
      );
      return Uint8List.fromList(clearText);
    } on SecretBoxAuthenticationError {
      // Wrong passphrase and tampering look identical here by design - AES-GCM
      // authentication failures must not reveal which one occurred.
      AppLogger.warning(
        '[BackupEncryption] Decryption failed authentication check',
      );
      throw const WrongPassphraseOrCorruptedDataException();
    } catch (e, stackTrace) {
      // Any other low-level failure (malformed lengths etc.) is also treated
      // as "can't trust this data" rather than crashing the restore flow.
      AppLogger.error(
        '[BackupEncryption] Unexpected decryption error',
        error: e,
        stackTrace: stackTrace,
      );
      throw const WrongPassphraseOrCorruptedDataException();
    }
  }
}
