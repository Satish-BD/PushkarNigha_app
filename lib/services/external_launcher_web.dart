import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool> openExternalUrlImpl(String url) async {
  web.window.open(url, '_blank');
  return true;
}

Future<({double lat, double lng, double accuracy})?> getWebPositionImpl() {
  final completer =
      Completer<({double lat, double lng, double accuracy})?>();
  try {
    final geo = web.window.navigator.geolocation;
    geo.getCurrentPosition(
      ((web.GeolocationPosition pos) {
        if (!completer.isCompleted) {
          completer.complete((
            lat: pos.coords.latitude.toDouble(),
            lng: pos.coords.longitude.toDouble(),
            accuracy: pos.coords.accuracy.toDouble(),
          ));
        }
      }).toJS,
      ((web.GeolocationPositionError err) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }).toJS,
      web.PositionOptions(
        enableHighAccuracy: true,
        timeout: 8000,
      ),
    );
  } catch (_) {
    if (!completer.isCompleted) completer.complete(null);
  }
  return completer.future.timeout(
    const Duration(seconds: 9),
    onTimeout: () => null,
  );
}
