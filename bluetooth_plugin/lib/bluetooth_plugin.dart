
import 'bluetooth_plugin_platform_interface.dart';

class BluetoothPlugin {
  Future<String?> getPlatformVersion() {
    return BluetoothPluginPlatform.instance.getPlatformVersion();
  }
}
