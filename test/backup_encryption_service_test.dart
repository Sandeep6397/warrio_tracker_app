import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:warrio_tracker/services/backup_encryption_service.dart';

void main() {
  // Cheap Argon2id params so the whole suite runs fast; production defaults
  // are exercised separately in the "uses safe production defaults" test.
  final fastService = BackupEncryptionService(
    argonMemoryKiB: 8,
    argonIterations: 1,
    argonParallelism: 1,
    random: Random(42), // deterministic for reproducible test runs
  );

  Uint8List bytesOf(String s) => Uint8List.fromList(s.codeUnits);

  group('BackupEncryptionService round-trip', () {
    test('decrypts exactly what was encrypted', () async {
      final plain = bytesOf('{"products": ["drill", "fridge"]}');
      final encrypted = await fastService.encryptBytes(
        plainBytes: plain,
        passphrase: 'correct horse battery staple',
      );
      final decrypted = await fastService.decryptBytes(
        encryptedBytes: encrypted,
        passphrase: 'correct horse battery staple',
      );
      expect(decrypted, equals(plain));
    });

    test('round-trips empty data', () async {
      final plain = Uint8List(0);
      final encrypted = await fastService.encryptBytes(
        plainBytes: plain,
        passphrase: 'a-reasonable-passphrase',
      );
      final decrypted = await fastService.decryptBytes(
        encryptedBytes: encrypted,
        passphrase: 'a-reasonable-passphrase',
      );
      expect(decrypted, isEmpty);
    });

    test('round-trips large data', () async {
      final plain = Uint8List.fromList(
        List<int>.generate(500000, (i) => i % 256),
      );
      final encrypted = await fastService.encryptBytes(
        plainBytes: plain,
        passphrase: 'a-reasonable-passphrase',
      );
      final decrypted = await fastService.decryptBytes(
        encryptedBytes: encrypted,
        passphrase: 'a-reasonable-passphrase',
      );
      expect(decrypted, equals(plain));
    });

    test(
      'every encryption uses a fresh salt/nonce (non-deterministic output)',
      () async {
        final plain = bytesOf('same plaintext every time');
        final a = await fastService.encryptBytes(
          plainBytes: plain,
          passphrase: 'same-passphrase-123',
        );
        final b = await fastService.encryptBytes(
          plainBytes: plain,
          passphrase: 'same-passphrase-123',
        );
        expect(a, isNot(equals(b)));
      },
    );
  });

  group('BackupEncryptionService edge cases', () {
    test(
      'wrong passphrase fails with WrongPassphraseOrCorruptedDataException',
      () async {
        final encrypted = await fastService.encryptBytes(
          plainBytes: bytesOf('secret product list'),
          passphrase: 'the-real-passphrase',
        );

        expect(
          () => fastService.decryptBytes(
            encryptedBytes: encrypted,
            passphrase: 'a-totally-wrong-passphrase',
          ),
          throwsA(isA<WrongPassphraseOrCorruptedDataException>()),
        );
      },
    );

    test('tampered ciphertext is rejected', () async {
      final encrypted = await fastService.encryptBytes(
        plainBytes: bytesOf('some data worth protecting'),
        passphrase: 'the-real-passphrase',
      );

      final tampered = Uint8List.fromList(encrypted);
      // Flip a byte roughly in the middle of the ciphertext region.
      final flipIndex = tampered.length - 20;
      tampered[flipIndex] = tampered[flipIndex] ^ 0xFF;

      expect(
        () => fastService.decryptBytes(
          encryptedBytes: tampered,
          passphrase: 'the-real-passphrase',
        ),
        throwsA(isA<WrongPassphraseOrCorruptedDataException>()),
      );
    });

    test('tampered salt is rejected (wrong derived key)', () async {
      final encrypted = await fastService.encryptBytes(
        plainBytes: bytesOf('some data worth protecting'),
        passphrase: 'the-real-passphrase',
      );

      final tampered = Uint8List.fromList(encrypted);
      // Salt starts right after the 5-byte header (magic + version).
      tampered[5] = tampered[5] ^ 0xFF;

      expect(
        () => fastService.decryptBytes(
          encryptedBytes: tampered,
          passphrase: 'the-real-passphrase',
        ),
        throwsA(isA<WrongPassphraseOrCorruptedDataException>()),
      );
    });

    test('truncated/garbage input is rejected as invalid format', () async {
      expect(
        () => fastService.decryptBytes(
          encryptedBytes: Uint8List.fromList([1, 2, 3]),
          passphrase: 'anything',
        ),
        throwsA(isA<InvalidBackupFormatException>()),
      );
    });

    test('wrong magic header is rejected as invalid format', () async {
      final encrypted = await fastService.encryptBytes(
        plainBytes: bytesOf('data'),
        passphrase: 'the-real-passphrase',
      );
      final corruptedHeader = Uint8List.fromList(encrypted);
      corruptedHeader[0] = 0x00;

      expect(
        () => fastService.decryptBytes(
          encryptedBytes: corruptedHeader,
          passphrase: 'the-real-passphrase',
        ),
        throwsA(isA<InvalidBackupFormatException>()),
      );
    });

    test('unsupported future format version is rejected', () async {
      final encrypted = await fastService.encryptBytes(
        plainBytes: bytesOf('data'),
        passphrase: 'the-real-passphrase',
      );
      final futureVersion = Uint8List.fromList(encrypted);
      futureVersion[4] = 99;

      expect(
        () => fastService.decryptBytes(
          encryptedBytes: futureVersion,
          passphrase: 'the-real-passphrase',
        ),
        throwsA(isA<InvalidBackupFormatException>()),
      );
    });

    test('empty passphrase is rejected before encrypting', () async {
      expect(
        () => fastService.encryptBytes(
          plainBytes: bytesOf('data'),
          passphrase: '',
        ),
        throwsA(isA<WeakPassphraseException>()),
      );
    });

    test('too-short passphrase is rejected before encrypting', () async {
      expect(
        () => fastService.encryptBytes(
          plainBytes: bytesOf('data'),
          passphrase: '1234',
        ),
        throwsA(isA<WeakPassphraseException>()),
      );
    });
  });

  group('BackupEncryptionService.checkPassphraseStrength', () {
    test('flags short passphrases as tooShort', () {
      expect(
        BackupEncryptionService.checkPassphraseStrength('short1'),
        PassphraseStrength.tooShort,
      );
    });

    test('flags long-but-simple passphrases as weak', () {
      expect(
        BackupEncryptionService.checkPassphraseStrength('alllowercase'),
        PassphraseStrength.weak,
      );
    });

    test('flags passphrases with good length+variety as acceptable/strong', () {
      final result = BackupEncryptionService.checkPassphraseStrength(
        'Tr0ub4dor&3xtra',
      );
      expect(
        result,
        anyOf(PassphraseStrength.acceptable, PassphraseStrength.strong),
      );
    });

    test('flags very long high-variety passphrases as strong', () {
      expect(
        BackupEncryptionService.checkPassphraseStrength(
          'C0rrect-Horse-Battery-Staple!',
        ),
        PassphraseStrength.strong,
      );
    });
  });

  test(
    'uses safe production defaults and still round-trips',
    () async {
      final service = BackupEncryptionService();
      final plain = bytesOf('production parameters sanity check');
      final encrypted = await service.encryptBytes(
        plainBytes: plain,
        passphrase: 'a-reasonably-strong-passphrase-1',
      );
      final decrypted = await service.decryptBytes(
        encryptedBytes: encrypted,
        passphrase: 'a-reasonably-strong-passphrase-1',
      );
      expect(decrypted, equals(plain));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
