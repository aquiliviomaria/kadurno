import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../foundation/foundation_service.dart';

Future<bool> saveFile(
  FoundationService service,
  String name,
  Uint8List bytes, {
  String mime = 'application/octet-stream',
}) => service.externalActivity(() async {
  if (Platform.isAndroid) {
    return await const MethodChannel('dev.kadurno/files').invokeMethod<bool>(
          'saveFile',
          {'name': name, 'mime': mime, 'bytes': bytes},
        ) ??
        false;
  }
  final location = await getSaveLocation(suggestedName: name);
  if (location == null) return false;
  await XFile.fromData(bytes, mimeType: mime, name: name).saveTo(location.path);
  return true;
});
Future<XFile?> selectFile(FoundationService service) =>
    service.externalActivity(() => openFile());
