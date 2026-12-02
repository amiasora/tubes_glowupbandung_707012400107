import 'dart:js_interop';
import 'dart:typed_data';

import 'unduh_foto_bukti.dart';

/// Implementasi unduhan file di browser (Flutter Web) menggunakan Blob + `<a download>`.
Future<HasilSimpanUnduhan> unduhBerkasFotoImpl({
  required Uint8List bytes,
  required String namaBerkas,
  String mimeType = 'image/png',
}) async {
  final salinan = Uint8List.fromList(bytes);
  final blob = _Blob(
    <JSAny>[salinan.toJS].toJS,
    _BlobOptions(type: mimeType.toJS),
  );
  final url = _urlApi.createObjectURL(blob);
  final tautan = _document.createElement('a'.toJS);
  tautan.href = url;
  tautan.download = namaBerkas.toJS;
  tautan.style.display = 'none'.toJS;
  _document.body.appendChild(tautan);
  tautan.click();
  tautan.remove();
  // Tunda pencabutan blob URL agar browser sempat memulai unduhan.
  Future<void>.delayed(const Duration(seconds: 2), () {
    _urlApi.revokeObjectURL(url);
  });
  return (namaBerkas: namaBerkas, jalurFile: null);
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external _Blob(JSArray<JSAny> parts, _BlobOptions options);
}

@JS()
extension type _BlobOptions._(JSObject _) implements JSObject {
  external _BlobOptions({required JSString type});
}

@JS('URL')
external _UrlApi get _urlApi;

extension type _UrlApi._(JSObject _) implements JSObject {
  external JSString createObjectURL(_Blob blob);
  external void revokeObjectURL(JSString url);
}

@JS('document')
external _Document get _document;

extension type _Document._(JSObject _) implements JSObject {
  external _Body get body;
  external _AnchorElement createElement(JSString tagName);
}

extension type _Body._(JSObject _) implements JSObject {
  external void appendChild(_AnchorElement child);
}

extension type _AnchorElement._(JSObject _) implements JSObject {
  external set href(JSString value);
  external set download(JSString value);
  external _CssStyle get style;
  external void click();
  external void remove();
}

extension type _CssStyle._(JSObject _) implements JSObject {
  external set display(JSString value);
}
