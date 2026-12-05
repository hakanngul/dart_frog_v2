import 'dart:io';
import 'package:ormed_sqlite/ormed_sqlite.dart';
Future<void> main() async {
  final db = await SqliteDatabase.connect();
  print(await db.queryRaw('SELECT 1 AS one'));
  await db.close();
  exit(0);
}
