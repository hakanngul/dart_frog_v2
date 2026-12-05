import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

void main() {
  group('DatabaseCapabilities', () {
    test('flags default to false', () {
      const caps = DatabaseCapabilities(
        dialect: 'sqlite',
        positionalPlaceholder: PositionalPlaceholder.questionMark,
      );
      expect(caps.transactionalDdl, isFalse);
      expect(caps.returning, isFalse);
      expect(caps.savepoints, isFalse);
      expect(caps.lastInsertId, isFalse);
      expect(caps.concurrentWriters, isFalse);
    });

    test('exposes given dialect and flags', () {
      const caps = DatabaseCapabilities(
        dialect: 'postgres',
        positionalPlaceholder: PositionalPlaceholder.dollarNumbered,
        transactionalDdl: true,
        returning: true,
        savepoints: true,
        lastInsertId: true,
        concurrentWriters: true,
      );
      expect(caps.dialect, 'postgres');
      expect(
        caps.positionalPlaceholder,
        PositionalPlaceholder.dollarNumbered,
      );
      expect(caps.transactionalDdl, isTrue);
      expect(caps.returning, isTrue);
      expect(caps.savepoints, isTrue);
      expect(caps.lastInsertId, isTrue);
      expect(caps.concurrentWriters, isTrue);
    });
  });
}
