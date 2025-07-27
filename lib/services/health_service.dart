import 'dart:io';
import 'package:flutter/services.dart';
import 'nexring_service.dart';
import 'bluetooth_service.dart';

class HealthService {
  static const MethodChannel _channel = MethodChannel('nexring_service');

  /// Get finger temperature reading from the connected device
  Future<double?> getFingerTemperature() async {
    try {
      // Additional safety check - this should be called after the provider check
      // but provides an extra layer of protection
      print('HealthService: Attempting to get finger temperature');

      if (Platform.isIOS) {
        return await _getFingerTemperatureIOS();
      } else {
        return await _getFingerTemperatureAndroid();
      }
    } catch (e) {
      print('HealthService: Error getting finger temperature: $e');
      return null;
    }
  }

  /// Measure SpO2 (blood oxygen saturation) from the connected device
  Future<int?> measureSpO2() async {
    try {
      print('HealthService: Attempting to measure SpO2');

      if (Platform.isIOS) {
        return await _measureSpO2iOS();
      } else {
        return await _measureSpO2Android();
      }
    } catch (e) {
      print('HealthService: Error measuring SpO2: $e');
      return null;
    }
  }

  /// Measure heart rate from the connected device
  Future<int?> measureHeartRate() async {
    try {
      print('HealthService: Attempting to measure heart rate');

      if (Platform.isIOS) {
        return await _measureHeartRateiOS();
      } else {
        return await _measureHeartRateAndroid();
      }
    } catch (e) {
      print('HealthService: Error measuring heart rate: $e');
      return null;
    }
  }

  /// Get finger temperature on iOS using NexRing SDK
  Future<double?> _getFingerTemperatureIOS() async {
    try {
      // Call the iOS native method to get finger temperature
      final result = await _channel.invokeMethod('getFingerTemperature');

      if (result != null && result is double) {
        return result;
      } else if (result != null && result is int) {
        return result.toDouble();
      }

      return null;
    } catch (e) {
      print('HealthService: iOS temperature error: $e');
      return null;
    }
  }

  /// Measure SpO2 on iOS using NexRing SDK
  Future<int?> _measureSpO2iOS() async {
    try {
      // Call the iOS native method to measure SpO2
      final result = await _channel.invokeMethod('measureSpO2');

      if (result != null && result is int) {
        return result;
      } else if (result != null && result is double) {
        return result.round();
      }

      return null;
    } catch (e) {
      print('HealthService: iOS SpO2 error: $e');
      return null;
    }
  }

  /// Get finger temperature on Android using Android SDK
  Future<double?> _getFingerTemperatureAndroid() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'getFingerTemperature',
      );

      if (result != null && result is double) {
        return result;
      } else if (result != null && result is int) {
        return result.toDouble();
      }

      return null;
    } catch (e) {
      print('HealthService: Android temperature error: $e');
      return null;
    }
  }

  /// Measure SpO2 on Android using Android SDK
  Future<int?> _measureSpO2Android() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod('measureSpO2');

      if (result != null && result is int) {
        return result;
      } else if (result != null && result is double) {
        return result.round();
      }

      return null;
    } catch (e) {
      print('HealthService: Android SpO2 error: $e');
      return null;
    }
  }

  /// Measure heart rate on iOS using NexRing SDK
  Future<int?> _measureHeartRateiOS() async {
    try {
      // Call the iOS native method to measure heart rate
      final result = await _channel.invokeMethod('measureHeartRate');

      if (result != null && result is int) {
        return result;
      } else if (result != null && result is double) {
        return result.round();
      }

      return null;
    } catch (e) {
      print('HealthService: iOS heart rate error: $e');
      return null;
    }
  }

  /// Measure heart rate on Android using Android SDK
  Future<int?> _measureHeartRateAndroid() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod('measureHeartRate');

      if (result != null && result is int) {
        return result;
      } else if (result != null && result is double) {
        return result.round();
      }

      return null;
    } catch (e) {
      print('HealthService: Android heart rate error: $e');
      return null;
    }
  }

  /// Stop heart rate monitoring
  Future<bool> stopHeartRateMonitoring() async {
    try {
      print('HealthService: Stopping heart rate monitoring');

      if (Platform.isIOS) {
        return await _stopHeartRateMonitoringiOS();
      } else {
        return await _stopHeartRateMonitoringAndroid();
      }
    } catch (e) {
      print('HealthService: Error stopping heart rate monitoring: $e');
      return false;
    }
  }

  /// Stop heart rate monitoring on iOS
  Future<bool> _stopHeartRateMonitoringiOS() async {
    try {
      const MethodChannel channel = MethodChannel('nexring_service');
      final result = await channel.invokeMethod('stopHeartRateMonitoring');
      return result == true;
    } catch (e) {
      print('HealthService: iOS stop heart rate error: $e');
      return false;
    }
  }

  /// Stop heart rate monitoring on Android
  Future<bool> _stopHeartRateMonitoringAndroid() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'stopHeartRateMonitoring',
      );
      return result == true;
    } catch (e) {
      print('HealthService: Android stop heart rate error: $e');
      return false;
    }
  }

  /// Measure blood glucose from the connected device
  Future<Map<String, double>?> measureBloodGlucose({
    bool fasting = false,
    bool within2HrsMeal = false,
  }) async {
    try {
      print('HealthService: Attempting to measure blood glucose');

      if (Platform.isIOS) {
        return await _measureBloodGlucoseiOS(
          fasting: fasting,
          within2HrsMeal: within2HrsMeal,
        );
      } else {
        return await _measureBloodGlucoseAndroid(
          fasting: fasting,
          within2HrsMeal: within2HrsMeal,
        );
      }
    } catch (e) {
      print('HealthService: Error measuring blood glucose: $e');
      return null;
    }
  }

  /// Measure blood glucose on iOS using NexRing SDK
  Future<Map<String, double>?> _measureBloodGlucoseiOS({
    bool fasting = false,
    bool within2HrsMeal = false,
  }) async {
    try {
      // Call the iOS native method to start blood glucose PPG measurement
      final result = await _channel.invokeMethod('measureBloodGlucose', {
        'fasting': fasting,
        'within2HrsMeal': within2HrsMeal,
      });

      if (result != null && result is Map) {
        final lowerBound = result['lowerBound'] as double?;
        final upperBound = result['upperBound'] as double?;

        if (lowerBound != null && upperBound != null) {
          return {'lowerBound': lowerBound, 'upperBound': upperBound};
        }
      }

      return null;
    } catch (e) {
      print('HealthService: iOS blood glucose error: $e');
      return null;
    }
  }

  /// Measure blood glucose on Android using Android SDK and BGEM API
  Future<Map<String, double>?> _measureBloodGlucoseAndroid({
    bool fasting = false,
    bool within2HrsMeal = false,
  }) async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'measureBloodGlucose',
        {'fasting': fasting, 'within2HrsMeal': within2HrsMeal},
      );

      if (result != null && result is Map) {
        final lowerBound = result['lowerBound'] as double?;
        final upperBound = result['upperBound'] as double?;

        if (lowerBound != null && upperBound != null) {
          return {'lowerBound': lowerBound, 'upperBound': upperBound};
        }
      }

      return null;
    } catch (e) {
      print('HealthService: Android blood glucose error: $e');
      return null;
    }
  }

  /// Stop blood glucose monitoring
  Future<bool> stopBloodGlucoseMonitoring() async {
    try {
      print('HealthService: Stopping blood glucose monitoring');

      if (Platform.isIOS) {
        return await _stopBloodGlucoseMonitoringiOS();
      } else {
        return await _stopBloodGlucoseMonitoringAndroid();
      }
    } catch (e) {
      print('HealthService: Error stopping blood glucose monitoring: $e');
      return false;
    }
  }

  /// Stop blood glucose monitoring on iOS
  Future<bool> _stopBloodGlucoseMonitoringiOS() async {
    try {
      const MethodChannel channel = MethodChannel('nexring_service');
      final result = await channel.invokeMethod('stopBloodGlucoseMonitoring');
      return result == true;
    } catch (e) {
      print('HealthService: iOS stop blood glucose error: $e');
      return false;
    }
  }

  /// Stop blood glucose monitoring on Android
  Future<bool> _stopBloodGlucoseMonitoringAndroid() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'stopBloodGlucoseMonitoring',
      );
      return result == true;
    } catch (e) {
      print('HealthService: Android stop blood glucose error: $e');
      return false;
    }
  }

  /// Start real-time health monitoring
  Future<bool> startHealthMonitoring() async {
    try {
      if (Platform.isIOS) {
        return await _startHealthMonitoringIOS();
      } else {
        return await _startHealthMonitoringAndroid();
      }
    } catch (e) {
      print('HealthService: Error starting health monitoring: $e');
      return false;
    }
  }

  /// Start health monitoring on iOS
  Future<bool> _startHealthMonitoringIOS() async {
    try {
      final result = await _channel.invokeMethod('startHealthMonitoring');
      return result == true;
    } catch (e) {
      print('HealthService: iOS health monitoring error: $e');
      return false;
    }
  }

  /// Start health monitoring on Android
  Future<bool> _startHealthMonitoringAndroid() async {
    try {
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'startHealthMonitoring',
      );
      return result == true;
    } catch (e) {
      print('HealthService: Android health monitoring error: $e');
      return false;
    }
  }

  /// Stop real-time health monitoring
  Future<bool> stopHealthMonitoring() async {
    try {
      if (Platform.isIOS) {
        return await _stopHealthMonitoringIOS();
      } else {
        return await _stopHealthMonitoringAndroid();
      }
    } catch (e) {
      print('HealthService: Error stopping health monitoring: $e');
      return false;
    }
  }

  /// Stop health monitoring on iOS
  Future<bool> _stopHealthMonitoringIOS() async {
    try {
      final result = await _channel.invokeMethod('stopHealthMonitoring');
      return result == true;
    } catch (e) {
      print('HealthService: iOS stop health monitoring error: $e');
      return false;
    }
  }

  /// Stop health monitoring on Android
  Future<bool> _stopHealthMonitoringAndroid() async {
    try {
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'stopHealthMonitoring',
      );
      return result == true;
    } catch (e) {
      print('HealthService: Android stop health monitoring error: $e');
      return false;
    }
  }

  /// Get device health capabilities
  Future<Map<String, dynamic>?> getDeviceCapabilities() async {
    try {
      if (Platform.isIOS) {
        return await _getDeviceCapabilitiesIOS();
      } else {
        return await _getDeviceCapabilitiesAndroid();
      }
    } catch (e) {
      print('HealthService: Error getting device capabilities: $e');
      return null;
    }
  }

  /// Get device capabilities on iOS
  Future<Map<String, dynamic>?> _getDeviceCapabilitiesIOS() async {
    try {
      final result = await _channel.invokeMethod('getDeviceCapabilities');
      if (result is Map<String, dynamic>) {
        return result;
      }
      return null;
    } catch (e) {
      print('HealthService: iOS device capabilities error: $e');
      return null;
    }
  }

  /// Get device capabilities on Android
  Future<Map<String, dynamic>?> _getDeviceCapabilitiesAndroid() async {
    try {
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel.invokeMethod(
        'getDeviceCapabilities',
      );
      if (result is Map<String, dynamic>) {
        return result;
      }
      return null;
    } catch (e) {
      print('HealthService: Android device capabilities error: $e');
      return null;
    }
  }
}
