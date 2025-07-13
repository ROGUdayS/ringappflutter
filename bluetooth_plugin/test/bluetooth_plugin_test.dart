import 'package:flutter_test/flutter_test.dart';
import 'package:bluetooth_plugin/bluetooth_plugin.dart';
import 'package:bluetooth_plugin/bluetooth_plugin_platform_interface.dart';
import 'package:bluetooth_plugin/bluetooth_plugin_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockBluetoothPluginPlatform
    with MockPlatformInterfaceMixin
    implements BluetoothPluginPlatform {

  @override
  Future<String?> getPlatformVersion() => Future.value('42');
}

void main() {
  final BluetoothPluginPlatform initialPlatform = BluetoothPluginPlatform.instance;

  test('$MethodChannelBluetoothPlugin is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelBluetoothPlugin>());
  });

  test('getPlatformVersion', () async {
    BluetoothPlugin bluetoothPlugin = BluetoothPlugin();
    MockBluetoothPluginPlatform fakePlatform = MockBluetoothPluginPlatform();
    BluetoothPluginPlatform.instance = fakePlatform;

    expect(await bluetoothPlugin.getPlatformVersion(), '42');
  });
}
