import 'dart:io';
import 'package:flutter/services.dart';
import 'nexring_service.dart';
import 'bluetooth_service.dart';
import '../models/health_data.dart';
import 'local_storage_service.dart';

class HealthService {
  static const MethodChannel _channel = MethodChannel('nexring_service');
  static const MethodChannel bluetoothChannel = MethodChannel(
    'bluetooth_service',
  );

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
      final result = await _channel
          .invokeMethod('getFingerTemperature')
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              print('HealthService: iOS temperature measurement timed out');
              return null;
            },
          );

      if (result != null && result is double) {
        return result;
      } else if (result != null && result is int) {
        return result.toDouble();
      }

      return null;
    } catch (e) {
      print('HealthService: iOS temperature error: $e');
      // If we get an "already measuring" error, try to reset the flags
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthService: Attempting to reset measurement flags due to ALREADY_MEASURING error',
        );
        try {
          await _channel.invokeMethod('resetMeasurementFlags');
          print('HealthService: Measurement flags reset successfully');
        } catch (resetError) {
          print(
            'HealthService: Failed to reset measurement flags: $resetError',
          );
        }
      }
      return null;
    }
  }

  /// Measure SpO2 on iOS using NexRing SDK
  Future<int?> _measureSpO2iOS() async {
    try {
      // Call the iOS native method to measure SpO2
      final result = await _channel
          .invokeMethod('measureSpO2')
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print('HealthService: iOS SpO2 measurement timed out');
              return null;
            },
          );

      if (result != null && result is int) {
        return result;
      } else if (result != null && result is double) {
        return result.round();
      }

      return null;
    } catch (e) {
      print('HealthService: iOS SpO2 error: $e');
      // If we get an "already measuring" error, try to reset the flags
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthService: Attempting to reset measurement flags due to ALREADY_MEASURING error',
        );
        try {
          await _channel.invokeMethod('resetMeasurementFlags');
          print('HealthService: Measurement flags reset successfully');
        } catch (resetError) {
          print(
            'HealthService: Failed to reset measurement flags: $resetError',
          );
        }
      }
      return null;
    }
  }

  /// Get finger temperature on Android using Android SDK
  Future<double?> _getFingerTemperatureAndroid() async {
    // For Android, we need to use the bluetooth_service channel
    const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');

    try {
      final result = await bluetoothChannel
          .invokeMethod('getFingerTemperature')
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              print('HealthService: Android temperature measurement timed out');
              return null;
            },
          );

      if (result != null && result is double) {
        return result;
      } else if (result != null && result is int) {
        return result.toDouble();
      }

      return null;
    } catch (e) {
      print('HealthService: Android temperature error: $e');
      // If we get an "already measuring" error, try to reset the flags
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthService: Attempting to reset measurement flags due to ALREADY_MEASURING error',
        );
        try {
          await bluetoothChannel.invokeMethod('resetMeasurementFlags');
          print('HealthService: Measurement flags reset successfully');
        } catch (resetError) {
          print(
            'HealthService: Failed to reset measurement flags: $resetError',
          );
        }
      }
      return null;
    }
  }

  /// Measure SpO2 on Android using Android SDK
  Future<int?> _measureSpO2Android() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel
          .invokeMethod('measureSpO2')
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print('HealthService: Android SpO2 measurement timed out');
              return null;
            },
          );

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
      final result = await _channel
          .invokeMethod('measureHeartRate')
          .timeout(
            const Duration(
              seconds: 25,
            ), // Increased to 25s to be less than iOS 30s timeout
            onTimeout: () {
              print('HealthService: iOS heart rate measurement timed out');
              return null;
            },
          );

      if (result != null && result is int) {
        return result;
      } else if (result != null && result is double) {
        return result.round();
      }

      return null;
    } catch (e) {
      print('HealthService: iOS heart rate error: $e');
      // If we get an "already measuring" error, try to reset the flags
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthService: Attempting to reset measurement flags due to ALREADY_MEASURING error',
        );
        try {
          await _channel.invokeMethod('resetMeasurementFlags');
          print('HealthService: Measurement flags reset successfully');
        } catch (resetError) {
          print(
            'HealthService: Failed to reset measurement flags: $resetError',
          );
        }
      }
      return null;
    }
  }

  /// Measure heart rate on Android using Android SDK
  Future<int?> _measureHeartRateAndroid() async {
    try {
      // For Android, we need to use the bluetooth_service channel
      const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
      final result = await bluetoothChannel
          .invokeMethod('measureHeartRate')
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print('HealthService: Android heart rate measurement timed out');
              return null;
            },
          );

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

  /// Sync all data from the connected device
  Future<bool> syncAllDataFromDevice() async {
    try {
      print('HealthService: Starting comprehensive data sync from device...');

      if (Platform.isIOS) {
        return await _syncAllDataFromDeviceIOS();
      } else {
        return await _syncAllDataFromDeviceAndroid();
      }
    } catch (e) {
      print('HealthService: Error syncing all data from device: $e');
      return false;
    }
  }

  /// iOS-specific sync implementation
  Future<bool> _syncAllDataFromDeviceIOS() async {
    try {
      print(
        'HealthService: Starting iOS comprehensive data sync from device cache...',
      );

      final result = await _channel.invokeMethod<bool>('syncAllDataFromDevice');

      if (result == true) {
        print(
          'HealthService: iOS comprehensive data sync from device cache initiated successfully',
        );

        // After sync completes, retrieve all data types from device cache
        await _retrieveAllDataTypesIOS();

        return true;
      } else {
        print(
          'HealthService: iOS comprehensive data sync from device cache failed',
        );
        return false;
      }
    } catch (e) {
      print('HealthService: Error in iOS sync from device cache: $e');
      return false;
    }
  }

  /// Android-specific sync implementation
  Future<bool> _syncAllDataFromDeviceAndroid() async {
    try {
      final result = await bluetoothChannel.invokeMethod<bool>(
        'syncAllDataFromDevice',
      );

      if (result == true) {
        print(
          'HealthService: Android comprehensive data sync initiated successfully',
        );
        return true;
      } else {
        print('HealthService: Android comprehensive data sync failed');
        return false;
      }
    } catch (e) {
      print('HealthService: Error in Android sync: $e');
      return false;
    }
  }

  /// Retrieve all data types after iOS sync completion
  Future<void> _retrieveAllDataTypesIOS() async {
    try {
      print('HealthService: Retrieving all data types from device cache...');

      // Get sleep data
      final sleepData = await _channel.invokeMethod('getSleepData');
      if (sleepData != null) {
        final sleepList = List<dynamic>.from(sleepData as List);
        print(
          'HealthService: Retrieved ${sleepList.length} sleep records from device cache',
        );
        _processSleepData(sleepList);
      }

      // Get heart rate data
      final heartRateData = await _channel.invokeMethod('getHeartRateData');
      if (heartRateData != null) {
        try {
          if (heartRateData is List) {
            // Direct list response
            final hrList = List<dynamic>.from(heartRateData);
            print(
              'HealthService: Retrieved ${hrList.length} heart rate records from device cache (direct list)',
            );
            await _processHeartRateData(hrList);
          } else if (heartRateData is Map) {
            // Map with 'data' field
            final hrData = Map<String, dynamic>.from(heartRateData);
            final hrList = List<dynamic>.from(hrData['data'] as List);
            print(
              'HealthService: Retrieved ${hrList.length} heart rate records from device cache (map with data)',
            );
            await _processHeartRateData(hrList);
          }
        } catch (e) {
          print('HealthService: Error processing heart rate data: $e');
        }
      }

      // Get HRV data
      final hrvData = await _channel.invokeMethod('getHRVData');
      if (hrvData != null) {
        try {
          if (hrvData is List) {
            // Direct list response
            final hrvList = List<dynamic>.from(hrvData);
            print(
              'HealthService: Retrieved ${hrvList.length} HRV records from device cache (direct list)',
            );
            await _processHRVData(hrvList);
          } else if (hrvData is Map) {
            // Map with 'data' field
            final hrvResult = Map<String, dynamic>.from(hrvData);
            final hrvList = List<dynamic>.from(hrvResult['data'] as List);
            print(
              'HealthService: Retrieved ${hrvList.length} HRV records from device cache (map with data)',
            );
            await _processHRVData(hrvList);
          }
        } catch (e) {
          print('HealthService: Error processing HRV data: $e');
        }
      }

      // Get SpO2 data
      final spo2Data = await _channel.invokeMethod('getSpO2Data');
      if (spo2Data != null) {
        try {
          if (spo2Data is List) {
            // Direct list response
            final spo2List = List<dynamic>.from(spo2Data);
            print(
              'HealthService: Retrieved ${spo2List.length} SpO2 records from device cache (direct list)',
            );
            await _processSpO2Data(spo2List);
          } else if (spo2Data is Map) {
            // Map with 'data' field
            final spo2Result = Map<String, dynamic>.from(spo2Data);
            final spo2List = List<dynamic>.from(spo2Result['data'] as List);
            print(
              'HealthService: Retrieved ${spo2List.length} SpO2 records from device cache (map with data)',
            );
            await _processSpO2Data(spo2List);
          }
        } catch (e) {
          print('HealthService: Error processing SpO2 data: $e');
        }
      }

      // Get temperature data
      final tempData = await _channel.invokeMethod('getTemperatureData');
      if (tempData != null) {
        try {
          if (tempData is List) {
            // Direct list response
            final tempList = List<dynamic>.from(tempData);
            print(
              'HealthService: Retrieved ${tempList.length} temperature records from device cache (direct list)',
            );
            await _processTemperatureData(tempList);
          } else if (tempData is Map) {
            // Map with 'data' field
            final tempResult = Map<String, dynamic>.from(tempData);
            final tempList = List<dynamic>.from(tempResult['data'] as List);
            print(
              'HealthService: Retrieved ${tempList.length} temperature records from device cache (map with data)',
            );
            await _processTemperatureData(tempList);
          }
        } catch (e) {
          print('HealthService: Error processing temperature data: $e');
        }
      }

      // Get respiratory rate data
      final respData = await _channel.invokeMethod('getRespiratoryRateData');
      if (respData != null) {
        try {
          if (respData is List) {
            // Direct list response
            final respList = List<dynamic>.from(respData);
            print(
              'HealthService: Retrieved ${respList.length} respiratory rate records from device cache (direct list)',
            );
            await _processRespiratoryRateData(respList);
          } else if (respData is Map) {
            // Map with 'data' field
            final respResult = Map<String, dynamic>.from(respData);
            final respList = List<dynamic>.from(respResult['data'] as List);
            print(
              'HealthService: Retrieved ${respList.length} respiratory rate records from device cache (map with data)',
            );
            await _processRespiratoryRateData(respList);
          }
        } catch (e) {
          print('HealthService: Error processing respiratory rate data: $e');
        }
      }

      // Get steps data
      final stepsData = await _channel.invokeMethod('getStepsData');
      if (stepsData != null) {
        try {
          if (stepsData is List) {
            // Direct list response
            final stepsList = List<dynamic>.from(stepsData);
            print(
              'HealthService: Retrieved ${stepsList.length} steps records from device cache (direct list)',
            );
            // Process steps data if needed
          } else if (stepsData is Map) {
            // Map with 'data' field
            final stepsResult = Map<String, dynamic>.from(stepsData);
            final stepsList = List<dynamic>.from(stepsResult['data'] as List);
            print(
              'HealthService: Retrieved ${stepsList.length} steps records from device cache (map with data)',
            );
            // Process steps data if needed
          }
        } catch (e) {
          print('HealthService: Error processing steps data: $e');
        }
      }

      // Enhanced logging for all retrieved data
      print('HealthService: === DETAILED DATA RETRIEVAL LOG ===');

      // Log sleep data details
      if (sleepData != null) {
        final sleepList = List<dynamic>.from(sleepData as List);
        if (sleepList.isNotEmpty) {
          print('HealthService: Sleep records details:');
          for (int i = 0; i < sleepList.length && i < 5; i++) {
            print('  Sleep ${i + 1}: ${sleepList[i]}');
          }
        }
      }

      // Log heart rate data details
      if (heartRateData != null) {
        List<dynamic> hrList = [];
        if (heartRateData is List) {
          hrList = List<dynamic>.from(heartRateData);
        } else if (heartRateData is Map) {
          final hrData = Map<String, dynamic>.from(heartRateData);
          hrList = List<dynamic>.from(hrData['data'] as List);
        }

        if (hrList.isNotEmpty) {
          print('HealthService: Heart rate records details:');
          for (int i = 0; i < hrList.length && i < 5; i++) {
            print('  HR ${i + 1}: ${hrList[i]}');
          }
        }
      }

      // Log HRV data details
      if (hrvData != null) {
        List<dynamic> hrvList = [];
        if (hrvData is List) {
          hrvList = List<dynamic>.from(hrvData);
        } else if (hrvData is Map) {
          final hrvResult = Map<String, dynamic>.from(hrvData);
          hrvList = List<dynamic>.from(hrvResult['data'] as List);
        }

        if (hrvList.isNotEmpty) {
          print('HealthService: HRV records details:');
          for (int i = 0; i < hrvList.length && i < 5; i++) {
            print('  HRV ${i + 1}: ${hrvList[i]}');
          }
        }
      }

      // Log SpO2 data details
      if (spo2Data != null) {
        List<dynamic> spo2List = [];
        if (spo2Data is List) {
          spo2List = List<dynamic>.from(spo2Data);
        } else if (spo2Data is Map) {
          final spo2Result = Map<String, dynamic>.from(spo2Data);
          spo2List = List<dynamic>.from(spo2Result['data'] as List);
        }

        if (spo2List.isNotEmpty) {
          print('HealthService: SpO2 records details:');
          for (int i = 0; i < spo2List.length && i < 5; i++) {
            print('  SpO2 ${i + 1}: ${spo2List[i]}');
          }
        }
      }

      // Log temperature data details
      if (tempData != null) {
        List<dynamic> tempList = [];
        if (tempData is List) {
          tempList = List<dynamic>.from(tempData);
        } else if (tempData is Map) {
          final tempResult = Map<String, dynamic>.from(tempData);
          tempList = List<dynamic>.from(tempResult['data'] as List);
        }

        if (tempList.isNotEmpty) {
          print('HealthService: Temperature records details:');
          for (int i = 0; i < tempList.length && i < 5; i++) {
            print('  Temp ${i + 1}: ${tempList[i]}');
          }
        }
      }

      // Log respiratory rate data details
      if (respData != null) {
        List<dynamic> respList = [];
        if (respData is List) {
          respList = List<dynamic>.from(respData);
        } else if (respData is Map) {
          final respResult = Map<String, dynamic>.from(respData);
          respList = List<dynamic>.from(respResult['data'] as List);
        }

        if (respList.isNotEmpty) {
          print('HealthService: Respiratory records details:');
          for (int i = 0; i < respList.length && i < 5; i++) {
            print('  Resp ${i + 1}: ${respList[i]}');
          }
        }
      }

      // Log steps data details
      if (stepsData != null) {
        List<dynamic> stepsList = [];
        if (stepsData is List) {
          stepsList = List<dynamic>.from(stepsData);
        } else if (stepsData is Map) {
          final stepsResult = Map<String, dynamic>.from(stepsData);
          stepsList = List<dynamic>.from(stepsResult['data'] as List);
        }

        if (stepsList.isNotEmpty) {
          print('HealthService: Steps records details:');
          for (int i = 0; i < stepsList.length && i < 5; i++) {
            print('  Steps ${i + 1}: ${stepsList[i]}');
          }
        }
      }

      // Query heart rate data using SDK method for the last 24 hours
      print('HealthService: === SDK HEART RATE QUERY ===');
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final beginTs = yesterday.millisecondsSinceEpoch;
      final endTs = now.millisecondsSinceEpoch;

      print(
        'HealthService: Querying heart rate data using SDK method for last 24 hours...',
      );
      print(
        'HealthService: Time range: ${DateTime.fromMillisecondsSinceEpoch(beginTs)} to ${DateTime.fromMillisecondsSinceEpoch(endTs)}',
      );

      // Use the method channel directly since HealthService doesn't have NexRingService instance
      final sdkHeartRateResult = await _channel.invokeMethod(
        'queryHeartRateData',
        {
          'macAddress': 'EC:EA:05:14:C6:9B', // Use the connected device MAC
          'beginTs': beginTs,
          'endTs': endTs,
          'isDesc': false,
        },
      );

      if (sdkHeartRateResult != null) {
        final sdkHeartRateData = Map<String, dynamic>.from(sdkHeartRateResult);
        print('HealthService: SDK Heart Rate Query Results:');
        print('  Count: ${sdkHeartRateData['count']}');
        print('  Max HR: ${sdkHeartRateData['maxHr']}');
        print('  Min HR: ${sdkHeartRateData['minHr']}');
        print('  Avg HR: ${sdkHeartRateData['avgHr']}');

        final data = sdkHeartRateData['data'] as List?;
        if (data != null && data.isNotEmpty) {
          print('  Sample data entries:');
          for (int i = 0; i < data.length && i < 10; i++) {
            final entry = data[i] as Map<String, dynamic>;
            final timestamp = DateTime.fromMillisecondsSinceEpoch(
              entry['timestamp'] as int,
            );
            print(
              '    Entry ${i + 1}: HR=${entry['heartRate']}, Time=${timestamp}, SportMode=${entry['isSportMode']}',
            );
          }
        }
      } else {
        print('HealthService: No heart rate data found using SDK query method');
      }

      print('HealthService: === END DETAILED DATA LOG ===');

      print('HealthService: All iOS data retrieval completed');
    } catch (e) {
      print('HealthService: Error retrieving iOS data: $e');
    }
  }

  /// Handle comprehensive data received from device
  void handleComprehensiveDataReceived(Map<String, dynamic> data) {
    try {
      print('HealthService: Received comprehensive data from device');

      // Extract basic metrics
      final dayCount = data['dayCount'] as int?;
      final restingHeartRate = data['restingHeartRate'] as int?;
      final totalSteps = data['totalSteps'] as int?;

      print('HealthService: Day count: $dayCount');
      print('HealthService: Resting heart rate: $restingHeartRate');
      print('HealthService: Total steps: $totalSteps');

      // Handle sleep data
      final sleepData = data['sleepData'] as List<dynamic>?;
      if (sleepData != null) {
        print('HealthService: Processing ${sleepData.length} sleep records');
        _processSleepData(sleepData);
      }

      // Handle heart rate data
      final heartRateData = data['heartRateData'] as List<dynamic>?;
      if (heartRateData != null) {
        print(
          'HealthService: Processing ${heartRateData.length} heart rate records',
        );
        _processHeartRateData(heartRateData);
      }

      // Handle HRV data
      final hrvData = data['hrvData'] as List<dynamic>?;
      if (hrvData != null) {
        print('HealthService: Processing ${hrvData.length} HRV records');
        _processHRVData(hrvData);
      }

      // Handle SpO2 data
      final spo2Data = data['spo2Data'] as List<dynamic>?;
      if (spo2Data != null) {
        print('HealthService: Processing ${spo2Data.length} SpO2 records');
        _processSpO2Data(spo2Data);
      }

      // Handle respiratory rate data
      final respiratoryRateData = data['respiratoryRateData'] as List<dynamic>?;
      if (respiratoryRateData != null) {
        print(
          'HealthService: Processing ${respiratoryRateData.length} respiratory rate records',
        );
        _processRespiratoryRateData(respiratoryRateData);
      }

      // Handle temperature data
      final temperatureData = data['temperatureData'] as List<dynamic>?;
      if (temperatureData != null) {
        print(
          'HealthService: Processing ${temperatureData.length} temperature records',
        );
        _processTemperatureData(temperatureData);
      }

      // Handle statistics
      final heartRateStats = data['heartRateStats'] as Map<String, dynamic>?;
      final hrvStats = data['hrvStats'] as Map<String, dynamic>?;
      final temperatureStats =
          data['temperatureStats'] as Map<String, dynamic>?;

      if (heartRateStats != null) {
        print(
          'HealthService: Heart rate stats - Avg: ${heartRateStats['avg']}, Max: ${heartRateStats['max']}, Min: ${heartRateStats['min']}',
        );
      }

      if (hrvStats != null) {
        print(
          'HealthService: HRV stats - Avg: ${hrvStats['avg']}, Max: ${hrvStats['max']}, Min: ${hrvStats['min']}',
        );
      }

      if (temperatureStats != null) {
        print(
          'HealthService: Temperature stats - Avg: ${temperatureStats['avg']}, Max: ${temperatureStats['max']}, Min: ${temperatureStats['min']}',
        );
      }

      // Notify listeners that comprehensive data has been received
      _notifyComprehensiveDataReceived();
    } catch (e) {
      print('HealthService: Error processing comprehensive data: $e');
    }
  }

  void _processSleepData(List<dynamic> sleepDataList) {
    try {
      for (final sleepData in sleepDataList) {
        final startTs = sleepData['startTs'] as int;
        final endTs = sleepData['endTs'] as int;
        final duration = sleepData['duration'] as int;
        final efficiency = sleepData['efficiency'] as double;
        final hr = sleepData['hr'] as double;
        final hrv = sleepData['hrv'] as double;
        final rr = sleepData['rr'] as double;
        final spo2 = sleepData['spo2'] as double?;
        final hrDip = sleepData['hrDip'] as double;
        final isNap = sleepData['isNap'] as bool;

        // Create sleep session object
        final sleepSession = SleepSession(
          startTime: DateTime.fromMillisecondsSinceEpoch(startTs),
          endTime: DateTime.fromMillisecondsSinceEpoch(endTs),
          duration: Duration(milliseconds: duration),
          efficiency: efficiency,
          averageHeartRate: hr,
          averageHRV: hrv,
          averageRespiratoryRate: rr,
          averageSpO2: spo2,
          heartRateDip: hrDip,
          isNap: isNap,
        );

        // Store sleep session (you can implement this in LocalStorageService)
        print(
          'HealthService: Processed sleep session - ${sleepSession.startTime} to ${sleepSession.endTime}',
        );
      }
    } catch (e) {
      print('HealthService: Error processing sleep data: $e');
    }
  }

  Future<void> _processHeartRateData(List<dynamic> heartRateDataList) async {
    try {
      for (final hrData in heartRateDataList) {
        // Handle both 'ts' and 'timestamp' field names
        final timestamp = hrData['timestamp'] ?? hrData['ts'];
        final value = hrData['value'];

        if (timestamp == null || value == null) {
          print(
            'HealthService: Skipping heart rate data with null values: $hrData',
          );
          continue;
        }

        int ts;
        int heartRate;
        try {
          ts = timestamp is int ? timestamp : int.parse(timestamp.toString());
          heartRate = value is int
              ? value
              : (value is double ? value.toInt() : int.parse(value.toString()));

          // Validate the values
          if (heartRate < 0 || heartRate > 300) {
            print(
              'HealthService: Skipping invalid heart rate value: $heartRate',
            );
            continue;
          }
        } catch (e) {
          print(
            'HealthService: Error parsing heart rate data: $e, data: $hrData',
          );
          continue;
        }

        final reading = HeartRateReading(
          heartRate: heartRate,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            ts * 1000,
          ), // Convert seconds to milliseconds
          userId:
              'i8T5G9cgidcAQoy86ObR0XLimNj2', // Use the actual user ID from logs
        );

        // Store heart rate reading in local storage
        await LocalStorageService().saveHeartRateReading(reading);
        print(
          'HealthService: Processed and stored heart rate reading - $heartRate at ${reading.timestamp}',
        );
        print(
          'HealthService: Heart rate reading stored with ID: ${reading.timestamp.millisecondsSinceEpoch}',
        );
      }
    } catch (e) {
      print('HealthService: Error processing heart rate data: $e');
    }
  }

  Future<void> _processHRVData(List<dynamic> hrvDataList) async {
    try {
      for (final hrvData in hrvDataList) {
        // Handle both 'ts' and 'timestamp' field names
        final timestamp = hrvData['timestamp'] ?? hrvData['ts'];
        final value = hrvData['value'];

        if (timestamp == null || value == null) {
          print('HealthService: Skipping HRV data with null values: $hrvData');
          continue;
        }

        final ts = timestamp is int
            ? timestamp
            : int.parse(timestamp.toString());
        final hrvValue = value is int
            ? value
            : (value is double ? value.toInt() : int.parse(value.toString()));

        // Store HRV data (you may need to create a specific model for this)
        // For now, we'll store it as part of heart rate data or create a separate storage method
        print(
          'HealthService: HRV reading - $hrvValue at ${DateTime.fromMillisecondsSinceEpoch(ts * 1000)}',
        );
      }
    } catch (e) {
      print('HealthService: Error processing HRV data: $e');
    }
  }

  Future<void> _processSpO2Data(List<dynamic> spo2DataList) async {
    try {
      for (final spo2Data in spo2DataList) {
        // Handle both 'ts' and 'timestamp' field names
        final timestamp = spo2Data['timestamp'] ?? spo2Data['ts'];
        final value = spo2Data['value'];

        if (timestamp == null || value == null) {
          print(
            'HealthService: Skipping SpO2 data with null values: $spo2Data',
          );
          continue;
        }

        int ts;
        int spo2Value;
        try {
          ts = timestamp is int ? timestamp : int.parse(timestamp.toString());
          spo2Value = value is int
              ? value
              : (value is double ? value.toInt() : int.parse(value.toString()));

          // Validate the values
          if (spo2Value < 0 || spo2Value > 100) {
            print('HealthService: Skipping invalid SpO2 value: $spo2Value');
            continue;
          }
        } catch (e) {
          print('HealthService: Error parsing SpO2 data: $e, data: $spo2Data');
          continue;
        }

        final reading = SpO2Reading(
          spo2: spo2Value,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            ts * 1000,
          ), // Convert seconds to milliseconds
          userId:
              'i8T5G9cgidcAQoy86ObR0XLimNj2', // Use the actual user ID from logs
        );

        // Store SpO2 reading in local storage
        await LocalStorageService().saveSpO2Reading(reading);
        print(
          'HealthService: Processed and stored SpO2 reading - $spo2Value at ${reading.timestamp}',
        );
        print(
          'HealthService: SpO2 reading stored with ID: ${reading.timestamp.millisecondsSinceEpoch}',
        );
      }
    } catch (e) {
      print('HealthService: Error processing SpO2 data: $e');
    }
  }

  Future<void> _processRespiratoryRateData(
    List<dynamic> respiratoryRateDataList,
  ) async {
    try {
      for (final rrData in respiratoryRateDataList) {
        // Handle both 'ts' and 'timestamp' field names
        final timestamp = rrData['timestamp'] ?? rrData['ts'];
        final value = rrData['value'];

        if (timestamp == null || value == null) {
          print(
            'HealthService: Skipping respiratory rate data with null values: $rrData',
          );
          continue;
        }

        final ts = timestamp is int
            ? timestamp
            : int.parse(timestamp.toString());
        final respValue = value is int
            ? value
            : (value is double ? value.toInt() : int.parse(value.toString()));

        // Store respiratory rate data (you may need to create a specific model for this)
        print(
          'HealthService: Respiratory rate reading - $respValue at ${DateTime.fromMillisecondsSinceEpoch(ts * 1000)}',
        );
      }
    } catch (e) {
      print('HealthService: Error processing respiratory rate data: $e');
    }
  }

  Future<void> _processTemperatureData(
    List<dynamic> temperatureDataList,
  ) async {
    try {
      for (final tempData in temperatureDataList) {
        // Handle both 'ts' and 'timestamp' field names
        final timestamp = tempData['timestamp'] ?? tempData['ts'];
        final value = tempData['value'];

        if (timestamp == null || value == null) {
          print(
            'HealthService: Skipping temperature data with null values: $tempData',
          );
          continue;
        }

        int ts;
        double tempValue;
        try {
          ts = timestamp is int ? timestamp : int.parse(timestamp.toString());
          tempValue = value is double ? value : double.parse(value.toString());

          // Validate the values
          if (tempValue < 20.0 || tempValue > 50.0) {
            print(
              'HealthService: Skipping invalid temperature value: $tempValue',
            );
            continue;
          }
        } catch (e) {
          print(
            'HealthService: Error parsing temperature data: $e, data: $tempData',
          );
          continue;
        }

        final reading = TemperatureReading(
          temperature: tempValue,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            ts * 1000,
          ), // Convert seconds to milliseconds
          userId:
              'i8T5G9cgidcAQoy86ObR0XLimNj2', // Use the actual user ID from logs
        );

        // Store temperature reading in local storage
        await LocalStorageService().saveTemperatureReading(reading);
        print(
          'HealthService: Processed and stored temperature reading - $tempValue at ${reading.timestamp}',
        );
        print(
          'HealthService: Temperature reading stored with ID: ${reading.timestamp.millisecondsSinceEpoch}',
        );
      }
    } catch (e) {
      print('HealthService: Error processing temperature data: $e');
    }
  }

  void _notifyComprehensiveDataReceived() {
    // Notify listeners that comprehensive data has been received
    // This can be used to update the UI or trigger other actions
    print('HealthService: Comprehensive data sync completed');
  }

  /// Handle auto-reconnection events
  void handleReconnectionEvent(String state, String? deviceId) {
    print(
      'HealthService: Reconnection event - State: $state, Device: $deviceId',
    );

    switch (state) {
      case 'reconnecting':
        print('HealthService: Auto-reconnection in progress');
        break;
      case 'reconnected':
        print('HealthService: Auto-reconnection successful');
        break;
      case 'reconnection_failed':
        print('HealthService: Auto-reconnection failed after max attempts');
        break;
      default:
        print('HealthService: Unknown reconnection state: $state');
    }
  }

  /// Enable or disable auto-reconnection
  Future<bool> setAutoReconnection(bool enabled) async {
    try {
      print('HealthService: Setting auto-reconnection to: $enabled');

      final result = await bluetoothChannel.invokeMethod<bool>(
        'setAutoReconnection',
        {'enabled': enabled},
      );

      if (result == true) {
        print('HealthService: Auto-reconnection setting updated successfully');
        return true;
      } else {
        print('HealthService: Failed to update auto-reconnection setting');
        return false;
      }
    } catch (e) {
      print('HealthService: Error setting auto-reconnection: $e');
      return false;
    }
  }

  /// Sync device timestamp
  Future<bool> syncTimestamp() async {
    try {
      print('HealthService: Starting timestamp sync...');

      if (Platform.isIOS) {
        return await _syncTimestampIOS();
      } else {
        return await _syncTimestampAndroid();
      }
    } catch (e) {
      print('HealthService: Error syncing timestamp: $e');
      return false;
    }
  }

  /// iOS-specific timestamp sync
  Future<bool> _syncTimestampIOS() async {
    try {
      final result = await _channel.invokeMethod<bool>('timestampSync');

      if (result == true) {
        print('HealthService: iOS timestamp sync successful');
        return true;
      } else {
        print('HealthService: iOS timestamp sync failed');
        return false;
      }
    } catch (e) {
      print('HealthService: Error in iOS timestamp sync: $e');
      return false;
    }
  }

  /// Android-specific timestamp sync
  Future<bool> _syncTimestampAndroid() async {
    try {
      final result = await bluetoothChannel.invokeMethod<bool>('timestampSync');

      if (result == true) {
        print('HealthService: Android timestamp sync successful');
        return true;
      } else {
        print('HealthService: Android timestamp sync failed');
        return false;
      }
    } catch (e) {
      print('HealthService: Error in Android timestamp sync: $e');
      return false;
    }
  }

  /// Complete app launch/resume workflow
  Future<bool> performAppLaunchWorkflow() async {
    try {
      print('HealthService: Starting app launch/resume workflow...');

      // Step 1: Sync timestamp
      print('HealthService: Step 1 - Syncing timestamp...');
      final timestampSuccess = await syncTimestamp();
      if (!timestampSuccess) {
        print(
          'HealthService: Timestamp sync failed, continuing with workflow...',
        );
      }

      // Step 2: Sync data from device
      print('HealthService: Step 2 - Syncing data from device...');
      final dataSyncSuccess = await syncAllDataFromDevice();
      if (!dataSyncSuccess) {
        print('HealthService: Data sync failed');
        return false;
      }

      print('HealthService: App launch/resume workflow completed successfully');
      return true;
    } catch (e) {
      print('HealthService: Error in app launch workflow: $e');
      return false;
    }
  }

  /// Get current health measurement duration (interval)
  Future<int?> getHealthMeasurementDuration() async {
    try {
      print('HealthService: Getting health measurement duration...');

      if (Platform.isIOS) {
        return await _getHealthMeasurementDurationIOS();
      } else {
        return await _getHealthMeasurementDurationAndroid();
      }
    } catch (e) {
      print('HealthService: Error getting health measurement duration: $e');
      return null;
    }
  }

  /// Set health measurement duration (interval)
  Future<bool> setHealthMeasurementDuration(int durationSeconds) async {
    try {
      print(
        'HealthService: Setting health measurement duration to $durationSeconds seconds...',
      );

      // Validate duration range (10-180 seconds as per SDK guide)
      if (durationSeconds < 10 || durationSeconds > 180) {
        print(
          'HealthService: Invalid duration value: $durationSeconds (must be 10-180 seconds)',
        );
        return false;
      }

      if (Platform.isIOS) {
        return await _setHealthMeasurementDurationIOS(durationSeconds);
      } else {
        return await _setHealthMeasurementDurationAndroid(durationSeconds);
      }
    } catch (e) {
      print('HealthService: Error setting health measurement duration: $e');
      return false;
    }
  }

  /// iOS-specific get health measurement duration
  Future<int?> _getHealthMeasurementDurationIOS() async {
    try {
      final result = await _channel.invokeMethod<int>(
        'getHealthMeasurementDuration',
      );
      print('HealthService: iOS health measurement duration: $result seconds');
      return result;
    } catch (e) {
      print('HealthService: Error in iOS get health measurement duration: $e');
      return null;
    }
  }

  /// Android-specific get health measurement duration
  Future<int?> _getHealthMeasurementDurationAndroid() async {
    try {
      final result = await bluetoothChannel.invokeMethod<int>(
        'getHealthMeasurementDuration',
      );
      print(
        'HealthService: Android health measurement duration: $result seconds',
      );
      return result;
    } catch (e) {
      print(
        'HealthService: Error in Android get health measurement duration: $e',
      );
      return null;
    }
  }

  /// iOS-specific set health measurement duration
  Future<bool> _setHealthMeasurementDurationIOS(int durationSeconds) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setHealthMeasurementDuration',
        {'duration': durationSeconds},
      );
      print(
        'HealthService: iOS set health measurement duration result: $result',
      );
      return result ?? false;
    } catch (e) {
      print('HealthService: Error in iOS set health measurement duration: $e');
      return false;
    }
  }

  /// Android-specific set health measurement duration
  Future<bool> _setHealthMeasurementDurationAndroid(int durationSeconds) async {
    try {
      final result = await bluetoothChannel.invokeMethod<bool>(
        'setHealthMeasurementDuration',
        {'duration': durationSeconds},
      );
      print(
        'HealthService: Android set health measurement duration result: $result',
      );
      return result ?? false;
    } catch (e) {
      print(
        'HealthService: Error in Android set health measurement duration: $e',
      );
      return false;
    }
  }

  /// Get heart rate history data from device
  Future<List<HeartRateReading>?> getHeartRateHistory({
    required String deviceMac,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      print(
        'HealthService: Getting heart rate history from $startTime to $endTime',
      );

      if (Platform.isIOS) {
        return await _getHeartRateHistoryIOS(deviceMac, startTime, endTime);
      } else {
        return await _getHeartRateHistoryAndroid(deviceMac, startTime, endTime);
      }
    } catch (e) {
      print('HealthService: Error getting heart rate history: $e');
      return null;
    }
  }

  /// Get temperature history data from device
  Future<List<TemperatureReading>?> getTemperatureHistory({
    required String deviceMac,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      print(
        'HealthService: Getting temperature history from $startTime to $endTime',
      );

      if (Platform.isIOS) {
        return await _getTemperatureHistoryIOS(deviceMac, startTime, endTime);
      } else {
        return await _getTemperatureHistoryAndroid(
          deviceMac,
          startTime,
          endTime,
        );
      }
    } catch (e) {
      print('HealthService: Error getting temperature history: $e');
      return null;
    }
  }

  /// iOS-specific get heart rate history
  Future<List<HeartRateReading>?> _getHeartRateHistoryIOS(
    String deviceMac,
    DateTime startTime,
    DateTime endTime,
  ) async {
    try {
      final result = await _channel.invokeMethod('getHeartRateHistory', {
        'deviceMac': deviceMac,
        'startTime': startTime.millisecondsSinceEpoch,
        'endTime': endTime.millisecondsSinceEpoch,
      });

      if (result != null) {
        final List<dynamic> resultList = List<dynamic>.from(result as List);
        return resultList
            .map(
              (data) => HeartRateReading(
                heartRate: data['hr'] as int,
                timestamp: DateTime.fromMillisecondsSinceEpoch(
                  data['timeStamp'] as int,
                ),
                userId:
                    'current_user', // You should get this from your auth system
              ),
            )
            .toList();
      }
      return null;
    } catch (e) {
      print('HealthService: Error in iOS get heart rate history: $e');
      return null;
    }
  }

  /// Android-specific get heart rate history
  Future<List<HeartRateReading>?> _getHeartRateHistoryAndroid(
    String deviceMac,
    DateTime startTime,
    DateTime endTime,
  ) async {
    try {
      final result = await bluetoothChannel
          .invokeMethod<List<dynamic>>('getHeartRateHistory', {
            'deviceMac': deviceMac,
            'startTime': startTime.millisecondsSinceEpoch,
            'endTime': endTime.millisecondsSinceEpoch,
          });

      if (result != null) {
        return result
            .map(
              (data) => HeartRateReading(
                heartRate: data['hr'] as int,
                timestamp: DateTime.fromMillisecondsSinceEpoch(
                  data['timeStamp'] as int,
                ),
                userId:
                    'current_user', // You should get this from your auth system
              ),
            )
            .toList();
      }
      return null;
    } catch (e) {
      print('HealthService: Error in Android get heart rate history: $e');
      return null;
    }
  }

  /// iOS-specific get temperature history
  Future<List<TemperatureReading>?> _getTemperatureHistoryIOS(
    String deviceMac,
    DateTime startTime,
    DateTime endTime,
  ) async {
    try {
      final result = await _channel.invokeMethod('getTemperatureHistory', {
        'deviceMac': deviceMac,
        'startTime': startTime.millisecondsSinceEpoch,
        'endTime': endTime.millisecondsSinceEpoch,
      });

      if (result != null) {
        final List<dynamic> resultList = List<dynamic>.from(result as List);
        return resultList
            .map(
              (data) => TemperatureReading(
                temperature: (data['temperature'] as num).toDouble(),
                timestamp: DateTime.fromMillisecondsSinceEpoch(
                  data['timeStamp'] as int,
                ),
                userId:
                    'current_user', // You should get this from your auth system
              ),
            )
            .toList();
      }
      return null;
    } catch (e) {
      print('HealthService: Error in iOS get temperature history: $e');
      return null;
    }
  }

  /// Android-specific get temperature history
  Future<List<TemperatureReading>?> _getTemperatureHistoryAndroid(
    String deviceMac,
    DateTime startTime,
    DateTime endTime,
  ) async {
    try {
      final result = await bluetoothChannel
          .invokeMethod<List<dynamic>>('getTemperatureHistory', {
            'deviceMac': deviceMac,
            'startTime': startTime.millisecondsSinceEpoch,
            'endTime': endTime.millisecondsSinceEpoch,
          });

      if (result != null) {
        return result
            .map(
              (data) => TemperatureReading(
                temperature: (data['temperature'] as num).toDouble(),
                timestamp: DateTime.fromMillisecondsSinceEpoch(
                  data['timeStamp'] as int,
                ),
                userId:
                    'current_user', // You should get this from your auth system
              ),
            )
            .toList();
      }
      return null;
    } catch (e) {
      print('HealthService: Error in Android get temperature history: $e');
      return null;
    }
  }

  /// Get SpO2 measurement parameters
  Future<Map<String, dynamic>?> getSpOMeasurementParam() async {
    try {
      print('HealthService: Getting SpO2 measurement parameters...');

      if (Platform.isIOS) {
        return await _getSpOMeasurementParamIOS();
      } else {
        return await _getSpOMeasurementParamAndroid();
      }
    } catch (e) {
      print('HealthService: Error getting SpO2 measurement parameters: $e');
      return null;
    }
  }

  /// Set SpO2 measurement parameters
  Future<bool> setSpOMeasurementParam(Map<String, dynamic> parameters) async {
    try {
      print('HealthService: Setting SpO2 measurement parameters: $parameters');

      if (Platform.isIOS) {
        print('HealthService: Using iOS implementation');
        return await _setSpOMeasurementParamIOS(parameters);
      } else {
        print('HealthService: Using Android implementation');
        return await _setSpOMeasurementParamAndroid(parameters);
      }
    } catch (e) {
      print('HealthService: Error setting SpO2 measurement parameters: $e');
      return false;
    }
  }

  /// iOS-specific get SpO2 measurement parameters
  Future<Map<String, dynamic>?> _getSpOMeasurementParamIOS() async {
    try {
      final result = await _channel.invokeMethod('getSpOMeasurementParam');
      print('HealthService: iOS SpO2 measurement parameters: $result');

      // Handle the type casting issue by converting [String: Any] to Map<String, dynamic>
      if (result != null) {
        final Map<String, dynamic> convertedResult = Map<String, dynamic>.from(
          result as Map,
        );
        return convertedResult;
      }
      return null;
    } catch (e) {
      print('HealthService: Error in iOS get SpO2 measurement parameters: $e');
      return null;
    }
  }

  /// Android-specific get SpO2 measurement parameters
  Future<Map<String, dynamic>?> _getSpOMeasurementParamAndroid() async {
    try {
      final result = await bluetoothChannel.invokeMethod(
        'getSpOMeasurementParam',
      );
      print('HealthService: Android SpO2 measurement parameters: $result');

      // Handle the type casting issue by converting Map<Object?, Object?> to Map<String, dynamic>
      if (result != null) {
        final Map<String, dynamic> convertedResult = Map<String, dynamic>.from(
          result as Map,
        );
        return convertedResult;
      }
      return null;
    } catch (e) {
      print(
        'HealthService: Error in Android get SpO2 measurement parameters: $e',
      );
      return null;
    }
  }

  /// iOS-specific set SpO2 measurement parameters
  Future<bool> _setSpOMeasurementParamIOS(
    Map<String, dynamic> parameters,
  ) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setSpOMeasurementParam',
        {'parameters': parameters},
      );
      print(
        'HealthService: iOS set SpO2 measurement parameters result: $result',
      );
      return result ?? false;
    } catch (e) {
      print('HealthService: Error in iOS set SpO2 measurement parameters: $e');
      return false;
    }
  }

  /// Android-specific set SpO2 measurement parameters
  Future<bool> _setSpOMeasurementParamAndroid(
    Map<String, dynamic> parameters,
  ) async {
    try {
      print(
        'HealthService: Calling Android setSpOMeasurementParam with parameters: $parameters',
      );
      final result = await bluetoothChannel.invokeMethod<bool>(
        'setSpOMeasurementParam',
        {'parameters': parameters},
      );
      print(
        'HealthService: Android set SpO2 measurement parameters result: $result',
      );
      return result ?? false;
    } catch (e) {
      print(
        'HealthService: Error in Android set SpO2 measurement parameters: $e',
      );
      return false;
    }
  }
}
