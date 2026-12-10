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

/// Prints a self-contained HTML page through the browser's print dialog,
/// from a hidden frame (no new tab, so pop-up blockers do not stop it).
void printHtml(String html) {
  final frame = web.HTMLIFrameElement()
    ..style.position = 'fixed'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0'
    ..style.visibility = 'hidden';
  frame.onload = ((web.Event _) {
    frame.contentWindow?.focus();
    frame.contentWindow?.print();
    // The print dialog blocks until closed in most browsers; remove the frame later.
    Timer(const Duration(minutes: 1), () => frame.remove());
  }).toJS;
  frame.srcdoc = html.toJS;
  web.document.body?.append(frame);
}

/// Saves a downloaded file through the browser.
void saveFile(
  DownloadedFile file, {
  String type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
}) {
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
