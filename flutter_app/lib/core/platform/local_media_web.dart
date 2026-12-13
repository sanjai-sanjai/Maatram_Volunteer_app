import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart' show XFile;

/// The browser recorder ignores the path and returns a `blob:` URL.
Future<String> tempMediaPath(String ext) async => '';

/// Stores PNG [bytes] as a `blob:` URL for [localImageProvider].
Future<String> savePngBytes(Uint8List bytes) async =>
    XFile.fromData(bytes, mimeType: 'image/png').path;

ImageProvider localImageProvider(String path) => NetworkImage(path);

Source localAudioSource(String path) => UrlSource(path);
