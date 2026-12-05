import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> saveBytes(
  List<int> bytes,
  String fileName, {
  required String mimeType,
}) async {
  final directory = await getTemporaryDirectory();
  final file = File('${directory.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
