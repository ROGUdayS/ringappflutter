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
import 'services/health_service.dart';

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
        // Handle the comprehensive data here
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
            if (userId != null) {
              healthProvider.setCurrentUser(userId);
            }
          });
          return const DashboardScreen();
        }

        return const SplashScreen();
      },
    );
  }
}
