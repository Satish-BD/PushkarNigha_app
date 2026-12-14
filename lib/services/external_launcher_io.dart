import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('in.gov.ap.pushkara/location');

Future<bool> openExternalUrlImpl(String url) async {
  try {
    final res = await _channel.invokeMethod<bool>('openExternalUrl', {'url': url});
    return res ?? true;
  } catch (_) {
    return false;
  }
}

Future<({double lat, double lng, double accuracy})?> getWebPositionImpl() async =>
    null;
