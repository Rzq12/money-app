// Taking a receipt photo, compressed as compressImage in src/logic.js does it (at most 1280 px on the
// long side, JPEG quality 0.7), returned as a data URL for PhotoStore.
import 'dart:convert';

import 'package:image_picker/image_picker.dart';

abstract class ReceiptCamera {
  /// A compressed photo as "data:image/jpeg;base64,…", or null when none was taken.
  Future<String?> take();

  /// The app's instance; tests swap in a fake.
  static ReceiptCamera instance = DeviceReceiptCamera();
}

class DeviceReceiptCamera implements ReceiptCamera {
  final _picker = ImagePicker();

  @override
  Future<String?> take() async {
    // The camera where the phone has one, the photo library otherwise (an emulator, a tablet).
    final source = _picker.supportsImageSource(ImageSource.camera) ? ImageSource.camera : ImageSource.gallery;
    final f = await _picker.pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 70, requestFullMetadata: false);
    if (f == null) return null;
    return 'data:image/jpeg;base64,${base64Encode(await f.readAsBytes())}';
  }
}
