import 'package:shared_preferences/shared_preferences.dart';

class BindingService {
  static const String _bindingKey = 'device_binding_state';
  static const String _boundDeviceIdKey = 'bound_device_id';
  static const String _boundDeviceNameKey = 'bound_device_name';
  static const String _bindingTimestampKey = 'binding_timestamp';

  /// Check if a device is bound
  Future<bool> isDeviceBound(String deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    final boundDeviceId = prefs.getString(_boundDeviceIdKey);
    return boundDeviceId == deviceId;
  }

  /// Get the currently bound device ID
  Future<String?> getBoundDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_boundDeviceIdKey);
  }

  /// Get the currently bound device name
  Future<String?> getBoundDeviceName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_boundDeviceNameKey);
  }

  /// Get the binding timestamp
  Future<DateTime?> getBindingTimestamp() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_bindingTimestampKey);
    return timestamp != null
        ? DateTime.fromMillisecondsSinceEpoch(timestamp)
        : null;
  }

  /// Bind a device
  Future<void> bindDevice(String deviceId, String deviceName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_boundDeviceIdKey, deviceId);
    await prefs.setString(_boundDeviceNameKey, deviceName);
    await prefs.setInt(
      _bindingTimestampKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    await prefs.setBool(_bindingKey, true);
  }

  /// Unbind the current device
  Future<void> unbindDevice() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_boundDeviceIdKey);
    await prefs.remove(_boundDeviceNameKey);
    await prefs.remove(_bindingTimestampKey);
    await prefs.setBool(_bindingKey, false);
  }

  /// Check if any device is bound
  Future<bool> hasBoundDevice() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_bindingKey) ?? false;
  }

  /// Get binding information
  Future<Map<String, dynamic>?> getBindingInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final isBound = prefs.getBool(_bindingKey) ?? false;

    if (!isBound) {
      return null;
    }

    final deviceId = prefs.getString(_boundDeviceIdKey);
    final deviceName = prefs.getString(_boundDeviceNameKey);
    final timestamp = prefs.getInt(_bindingTimestampKey);

    if (deviceId == null) {
      return null;
    }

    return {
      'deviceId': deviceId,
      'deviceName': deviceName ?? 'Unknown Device',
      'timestamp': timestamp != null
          ? DateTime.fromMillisecondsSinceEpoch(timestamp)
          : null,
      'isBound': true,
    };
  }

  /// Clear all binding data (for app uninstall or factory reset)
  Future<void> clearAllBindingData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_bindingKey);
    await prefs.remove(_boundDeviceIdKey);
    await prefs.remove(_boundDeviceNameKey);
    await prefs.remove(_bindingTimestampKey);
  }
}
