import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:psbc_api/psbc_api.dart';
import 'package:web/web.dart' as web;

/// A file chosen in the browser.
class PickedFile {
  PickedFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Opens the browser's file chooser for .xlsx files.
Future<PickedFile?> pickXlsx() {
  final completer = Completer<PickedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  input.onchange = ((web.Event _) {
    final file = input.files?.item(0);
    if (file == null) {
      completer.complete(null);
      return;
    }
    _read(file, completer);
  }).toJS;
  input.click();
  return completer.future;
}

/// Saves a downloaded file through the browser.
void saveFile(DownloadedFile file, {String type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'}) {
  final blob = web.Blob([file.bytes.toJS].toJS, web.BlobPropertyBag(type: type));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = file.name;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  Timer(const Duration(seconds: 5), () => web.URL.revokeObjectURL(url));
}

Future<void> _read(web.File file, Completer<PickedFile?> completer) async {
  try {
    final buffer = await file.arrayBuffer().toDart;
    completer.complete(PickedFile(file.name, buffer.toDart.asUint8List()));
  } catch (e) {
    completer.completeError(e);
  }
}
