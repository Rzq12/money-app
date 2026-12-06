// Receipt photos: compressed JPEGs kept on this device only and never synced, as the web keeps them in
// IndexedDB. A photo is handed around as a data URL ("data:image/jpeg;base64,…"), the form the
// backup file stores, so a backup moves photos between the web and the phone.
import 'dart:io';

/// Where receipt photos live, by bill id.
abstract class PhotoStore {
  Future<String?> get(String id);
  Future<void> put(String id, String dataUrl);
  Future<void> remove(String id);

  /// The app's store: files on the phone (set in main.dart), memory in tests.
  static PhotoStore instance = MemoryPhotoStore();
}

/// One file per bill in [dir], holding the data URL.
class FilePhotoStore implements PhotoStore {
  FilePhotoStore(this.dir);
  final Directory dir;

  // A bill id is a uuid or "rec-…"; anything else is refused rather than used in a path.
  File _file(String id) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) throw ArgumentError.value(id, 'id');
    return File('${dir.path}${Platform.pathSeparator}$id.txt');
  }

  @override
  Future<String?> get(String id) async {
    final f = _file(id);
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> put(String id, String dataUrl) async {
    await dir.create(recursive: true);
    await _file(id).writeAsString(dataUrl, flush: true);
  }

  @override
  Future<void> remove(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }
}

class MemoryPhotoStore implements PhotoStore {
  final Map<String, String> photos = {};

  @override
  Future<String?> get(String id) async => photos[id];

  @override
  Future<void> put(String id, String dataUrl) async => photos[id] = dataUrl;

  @override
  Future<void> remove(String id) async => photos.remove(id);
}
