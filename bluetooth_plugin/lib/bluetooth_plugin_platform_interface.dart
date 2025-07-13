import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'bluetooth_plugin_method_channel.dart';

abstract class BluetoothPluginPlatform extends PlatformInterface {
  /// Constructs a BluetoothPluginPlatform.
  BluetoothPluginPlatform() : super(token: _token);

  static final Object _token = Object();

  static BluetoothPluginPlatform _instance = MethodChannelBluetoothPlugin();

  /// The default instance of [BluetoothPluginPlatform] to use.
  ///
  /// Defaults to [MethodChannelBluetoothPlugin].
  static BluetoothPluginPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [BluetoothPluginPlatform] when
  /// they register themselves.
  static set instance(BluetoothPluginPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }
}
