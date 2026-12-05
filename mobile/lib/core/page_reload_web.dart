import 'dart:js_interop';

@JS('location')
external _Location get _location;

extension type _Location(JSObject _) implements JSObject {
  external void reload();
}

/// Tai lai ca trang (nap lai main.dart.js), khac voi keo xuong lam moi chi nap lai du lieu.
void reloadPage() => _location.reload();
