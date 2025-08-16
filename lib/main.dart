import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/bluetooth_provider.dart';
import 'providers/ios_connection_provider.dart';
import 'providers/health_provider.dart';
import 'screens/splash_screen.dart';
import 'screens/dashboard_screen.dart';
import 'services/local_storage_service.dart';
// import 'services/health_service.dart';
import 'models/health_data.dart';

// Global key to access the navigator for provider access
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize local storage service
  await LocalStorageService().initialize();

  // Set up method channel for comprehensive data sync
  const MethodChannel channel = MethodChannel('nexring_service');
  channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'onComprehensiveDataReceived':
        final data = call.arguments as Map<String, dynamic>;
        print('Main: Received comprehensive data from device');
        // Handle the comprehensive data here
        // You can access the health service or provider to process the data
        break;
      case 'onSleepDataReceived':
        final data = call.arguments as Map<String, dynamic>;
        print('Main: Received sleep data from device');
        // Handle sleep data here
        break;
      default:
        print('Main: Unknown method call: ${call.method}');
    }
  });

  // Set up method channel for bluetooth service sync
  const MethodChannel bluetoothChannel = MethodChannel('bluetooth_service');
  bluetoothChannel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'onComprehensiveDataReceived':
        final data = call.arguments as Map<String, dynamic>;
        print('Main: Received comprehensive data from bluetooth service');
        // Process comprehensive data and update providers
        await _processComprehensiveData(data);
        break;
      case 'onSleepDataReceived':
        final data = call.arguments as Map<String, dynamic>;
        print('Main: Received sleep data from bluetooth service');
        // Handle sleep data here
        break;
      default:
        print('Main: Unknown bluetooth service method call: ${call.method}');
    }
  });

  runApp(const MyApp());
}

/// Refresh HealthProvider data from storage
Future<void> _refreshHealthProviderData() async {
  try {
    // Access the HealthProvider through the navigator context
    final context = navigatorKey.currentContext;
    if (context != null) {
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      await healthProvider.refreshDataAfterSync();
      print('Main: HealthProvider data refreshed successfully');
    } else {
      print('Main: No navigator context available for HealthProvider refresh');
    }
  } catch (e) {
    print('Main: Error refreshing HealthProvider data: $e');
  }
}

/// Process comprehensive data received from the device and update providers
Future<void> _processComprehensiveData(Map<String, dynamic> data) async {
  try {
    print('Main: Processing comprehensive data from device');

    // Extract data from the payload
    final heartRateData = data['heartRateData'] as List<dynamic>? ?? [];
    final temperatureData = data['temperatureData'] as List<dynamic>? ?? [];
    final hrvData = data['hrvData'] as List<dynamic>? ?? [];
    final spo2Data = data['spo2Data'] as List<dynamic>? ?? [];
    final respiratoryRateData =
        data['respiratoryRateData'] as List<dynamic>? ?? [];

    print(
      'Main: Extracted data - HR: ${heartRateData.length}, Temp: ${temperatureData.length}, HRV: ${hrvData.length}, SpO2: ${spo2Data.length}, RR: ${respiratoryRateData.length}',
    );

    // Store synced data in app storage for unified access
    final storageService = LocalStorageService();

    // Get current user ID from auth provider
    final context = navigatorKey.currentContext;
    String userId = 'current_user'; // Default fallback
    if (context != null) {
      try {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        userId = authProvider.currentUserId ?? 'current_user';
      } catch (e) {
        print('Main: Error getting user ID from AuthProvider: $e');
      }
    }

    // Process and store heart rate data from sync
    print(
      'Main: Storing ${heartRateData.length} heart rate readings from sync',
    );
    for (int i = 0; i < heartRateData.length; i++) {
      final hrEntry = heartRateData[i];
      final rawTimestamp = hrEntry['timeStamp'] as int;
      final timestamp = DateTime.fromMillisecondsSinceEpoch(rawTimestamp);
      final value = hrEntry['hr'] as int;

      print(
        'Main: HR Entry $i - Raw timestamp from device: $rawTimestamp, Converted: $timestamp, Value: $value',
      );

      final reading = HeartRateReading(
        heartRate: value,
        timestamp: timestamp,
        userId: userId,
        deviceId: 'device',
      );

      // Store the reading
      await storageService.saveHeartRateReading(reading);
      print(
        'Main: HR Entry $i - Stored to database with timestamp: ${reading.timestamp}',
      );
    }

    // Process and store temperature data from sync
    print(
      'Main: Storing ${temperatureData.length} temperature readings from sync',
    );
    for (int i = 0; i < temperatureData.length; i++) {
      final tempEntry = temperatureData[i];
      final rawTimestamp = tempEntry['timeStamp'] as int;
      final timestamp = DateTime.fromMillisecondsSinceEpoch(rawTimestamp);
      final value = tempEntry['temperature'] as double;

      print(
        'Main: Temp Entry $i - Raw timestamp from device: $rawTimestamp, Converted: $timestamp, Value: $value',
      );

      final reading = TemperatureReading(
        temperature: value,
        timestamp: timestamp,
        userId: userId,
        deviceId: 'device',
      );

      // Store the reading
      await storageService.saveTemperatureReading(reading);
      print(
        'Main: Temp Entry $i - Stored to database with timestamp: ${reading.timestamp}',
      );
    }

    // Process SpO2 data (if you have a SpO2Reading model)
    for (final spo2Entry in spo2Data) {
      final timestamp = DateTime.fromMillisecondsSinceEpoch(
        spo2Entry['timeStamp'] as int,
      );
      final value = spo2Entry['spo2'] as int;

      // TODO: Create SpO2Reading model and save it
      print('Main: SpO2 data - $value at $timestamp');
    }

    // Process HRV data (if you have an HRVReading model)
    for (final hrvEntry in hrvData) {
      final timestamp = DateTime.fromMillisecondsSinceEpoch(
        hrvEntry['timeStamp'] as int,
      );
      final value = hrvEntry['hrv'] as int;

      // TODO: Create HRVReading model and save it
      print('Main: HRV data - $value at $timestamp');
    }

    print('Main: Comprehensive data processed and stored in app storage');

    // Store the processed data count for debugging
    print('Main: Stored ${heartRateData.length} heart rate readings from sync');
    print(
      'Main: Stored ${temperatureData.length} temperature readings from sync',
    );
    print('Main: Processed ${spo2Data.length} SpO2 readings from sync');
    print('Main: Processed ${hrvData.length} HRV readings from sync');
    print(
      'Main: Processed ${respiratoryRateData.length} respiratory rate readings from sync',
    );

    // Refresh HealthProvider to load the newly stored data
    await _refreshHealthProviderData();
  } catch (e) {
    print('Main: Error processing comprehensive data: $e');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => BluetoothProvider()),
        ChangeNotifierProvider(create: (_) => IOSConnectionProvider()),
        ChangeNotifierProvider(create: (_) => HealthProvider()),
      ],
      child: MaterialApp(
        title: 'LinkHealth',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          primarySwatch: Colors.blue,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF1A1A2E),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF1A1A2E),
            elevation: 0,
          ),
        ),
        home: const AuthWrapper(),
        navigatorKey: navigatorKey,
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        if (authProvider.isLoading) {
          return const Scaffold(
            backgroundColor: Color(0xFF1A1A2E),
            body: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
              ),
            ),
          );
        }

        if (authProvider.isAuthenticated) {
          // Set the current user in health provider
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final healthProvider = Provider.of<HealthProvider>(
              context,
              listen: false,
            );
            final userId = authProvider.currentUserId;
            print('AuthWrapper: Setting user ID in health provider: $userId');
            if (userId != null) {
              healthProvider.setCurrentUser(userId);
            } else {
              print(
                'AuthWrapper: Warning - User ID is null despite being authenticated',
              );
            }
          });
          return const DashboardScreen();
        }

        return const SplashScreen();
      },
    );
  }
}
