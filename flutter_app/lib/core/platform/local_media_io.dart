import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

Future<String> tempMediaPath(String ext) async {
  final dir = await getTemporaryDirectory();
  return '${dir.path}/maatram_${DateTime.now().microsecondsSinceEpoch}.$ext';
}

/// Stores PNG [bytes] and returns a path for [localImageProvider].
Future<String> savePngBytes(Uint8List bytes) async {
  final path = await tempMediaPath('png');
  await File(path).writeAsBytes(bytes);
  return path;
}

ImageProvider localImageProvider(String path) => FileImage(File(path));

Source localAudioSource(String path) => DeviceFileSource(path);
