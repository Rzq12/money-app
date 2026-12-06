// Picking a file and handing one to the share sheet, the phone's counterparts of the web's
// <input type="file"> and download (saveFile in src/native.js does the same in the Capacitor app).
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// A file the user picked: its name and contents.
typedef PickedFile = ({String name, Uint8List bytes});

abstract class FileIO {
  /// A file with one of [extensions], or null when the picker was closed.
  Future<PickedFile?> pick(List<String> extensions);

  /// Hands [bytes] to the share sheet as [name], so it can be saved to Files or sent on.
  Future<void> share(String name, Uint8List bytes, String mime);

  /// The app's instance; tests swap in a fake.
  static FileIO instance = DeviceFileIO();
}

class DeviceFileIO implements FileIO {
  @override
  Future<PickedFile?> pick(List<String> extensions) async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: extensions);
    if (f == null) return null;
    return (name: f.name, bytes: await f.readAsBytes());
  }

  @override
  Future<void> share(String name, Uint8List bytes, String mime) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: mime)], fileNameOverrides: [name]));
  }
}
