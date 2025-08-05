import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'bluetooth_plugin_platform_interface.dart';

/// An implementation of [BluetoothPluginPlatform] that uses method channels.
class MethodChannelBluetoothPlugin extends BluetoothPluginPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('bluetooth_plugin');

  @override
  Future<String?> getPlatformVersion() async {
    final version = await methodChannel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version;
  }
}
