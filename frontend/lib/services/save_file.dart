import 'dart:typed_data';
import 'save_file_io.dart' if (dart.library.js_interop) 'save_file_web.dart'
    as impl;

const xlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Hands a finished file to the person: a download in the browser, the
/// share sheet on a phone (to save it or send it on).
Future<void> saveFile(Uint8List bytes,
        {required String name, required String mime}) =>
    impl.saveFile(bytes, name: name, mime: mime);
