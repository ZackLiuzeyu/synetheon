// Push to this device (APNs): ask iOS/macOS for a device token and register it with the backend
// this app is connected to, which then alerts this device when a decision is the person's.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'i18n.dart';

class PushClient {
  static const _channel = MethodChannel('synetheon/push');

  /// null: not tried; 'registered'; or why it failed (no push entitlement yet, denied…)
  String? status;
  ApiClient? _api;
  bool _listening = false;

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

  Future<void> start(ApiClient api) async {
    if (!supported) return;
    _api = api;
    if (!_listening) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'token') {
          final a = (call.arguments as Map).cast<String, dynamic>();
          try {
            await _api?.post('push/register', {...a, 'lang': I18n.lang});
            status = 'registered';
          } catch (e) {
            status = '$e';
          }
        } else if (call.method == 'error') {
          status = '${call.arguments}';
        }
      });
    }
    try {
      await _channel.invokeMethod('register');
    } catch (e) {
      status = '$e';
    }
  }
}
