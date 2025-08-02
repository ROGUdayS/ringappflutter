import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import '../providers/auth_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import '../providers/health_provider.dart';
import '../services/health_service.dart';

import 'auth_screen.dart';
import 'connect_modal.dart';
import 'device_management_screen.dart';
import 'temperature_test_screen.dart';
import 'spo2_test_screen.dart';
import 'heart_rate_test_screen.dart';
import 'health_history_screen.dart';
import 'user_profile_screen.dart';
import 'workout_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    // Ensure iOS SDK is initialized when dashboard loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        // Ensure SDK is initialized
        if (!iosProvider.isInitialized) {
          print('DashboardScreen: Initializing iOS SDK');
          iosProvider.nexRingService.initialize();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF1A1A2E),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          if (!authProvider.isAuthenticated) {
            return const AuthScreen();
          }

          return _buildDashboard(authProvider);
        },
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildDashboard(AuthProvider authProvider) {
    return SafeArea(
      child: Column(
        children: [
          if (_selectedIndex == 0) _buildHeader(authProvider),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                _buildHomeTab(),
                _buildHealthTab(),
                _buildWorkoutTab(),
                _buildSettingsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AuthProvider authProvider) {
    final user = authProvider.user;
    final String userName = user?.displayName ?? 'User';

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hello, $userName',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          _buildRingStatus(),
        ],
      ),
    );
  }

  Widget _buildRingStatus() {
    if (Platform.isIOS) {
      return Consumer<IOSConnectionProvider>(
        builder: (context, iosProvider, child) {
          final isConnected = iosProvider.isConnected;
          final deviceName =
              iosProvider.connectedDeviceName ?? 'Smart Ring One';
          final batteryLevel = iosProvider.connectedDeviceBattery;
          final lastSync = 'Just now'; // iOS doesn't have last sync time yet

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 44, 44, 59),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                // Ring icon
                Container(
                  width: 48,
                  height: 48,
                  child: Image.asset(
                    'assets/icons/cyan-green.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                // Device info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deviceName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        isConnected ? 'Connected' : 'Not connected',
                        style: TextStyle(
                          fontSize: 14,
                          color: isConnected ? Colors.green : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        isConnected
                            ? 'Last synced: $lastSync'
                            : 'Tap to connect',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                // Battery indicator or Connect button
                if (isConnected && batteryLevel > 0) ...[
                  _buildCupertinoBatteryIndicator(
                    batteryLevel,
                    iosProvider.batteryInfo?['isCharging'] ?? false,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$batteryLevel%',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ] else ...[
                  ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const ConnectModal(),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Connect'),
                  ),
                ],
              ],
            ),
          );
        },
      );
    } else {
      return Consumer<BluetoothProvider>(
        builder: (context, bluetoothProvider, child) {
          final isConnected = bluetoothProvider.isConnected;
          final deviceName =
              bluetoothProvider.connectedDeviceName ?? 'Smart Ring One';
          final batteryLevel = bluetoothProvider.connectedDeviceBattery ?? 85;
          final lastSync = bluetoothProvider.getTimeSinceLastSync();

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 44, 44, 59),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                // Ring icon
                Container(
                  width: 48,
                  height: 48,
                  child: Image.asset(
                    'assets/icons/cyan-green.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                // Device info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deviceName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        isConnected ? 'Connected' : 'Not connected',
                        style: TextStyle(
                          fontSize: 14,
                          color: isConnected ? Colors.green : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        isConnected
                            ? 'Last synced: $lastSync'
                            : 'Tap to connect',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                // Battery indicator
                if (isConnected) ...[
                  _buildCupertinoBatteryIndicator(
                    batteryLevel,
                    bluetoothProvider.deviceBatteryState == 1,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$batteryLevel%',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ] else ...[
                  ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const ConnectModal(),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Connect'),
                  ),
                ],
              ],
            ),
          );
        },
      );
    }
  }

  Widget _buildHomeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildQuickActions(),
          const SizedBox(height: 30),
          _buildTodaysOverview(),
          const SizedBox(height: 30),
          _buildWellnessTip(),
          const SizedBox(height: 30),
          _buildRecentUpdates(),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Actions',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildActionCard('Health Stats', Icons.favorite_outline),
            ),
            const SizedBox(width: 12),
            Expanded(child: _buildActionCard('Sleep Data', Icons.bedtime)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildActionCard('Activity', Icons.directions_run)),
            const SizedBox(width: 12),
            Expanded(child: _buildActionCard('Settings', Icons.settings)),
          ],
        ),
      ],
    );
  }

  Widget _buildActionCard(String title, IconData icon) {
    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 32),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTodaysOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today\'s Overview',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildOverviewCard('8,542', 'steps', Icons.directions_run),
            ),
            const SizedBox(width: 12),
            Expanded(child: _buildOverviewCard('72', 'bpm', Icons.favorite)),
            const SizedBox(width: 12),
            Expanded(
              child: _buildOverviewCard('7h 32m', 'sleep', Icons.bedtime),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOverviewCard(String value, String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildWellnessTip() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.blue[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.lightbulb_outline,
              color: Colors.blue,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Wellness Tip',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Remember to move every hour to maintain good circulation',
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentUpdates() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent Updates',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        _buildUpdateItem(
          'New sleep analysis available',
          '2h ago',
          Icons.bedtime,
        ),
        const SizedBox(height: 12),
        _buildUpdateItem('Daily goal achieved', '4h ago', Icons.directions_run),
        const SizedBox(height: 12),
        _buildUpdateItem('Battery level: 85%', '5h ago', Icons.battery_full),
      ],
    );
  }

  Widget _buildUpdateItem(String title, String time, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
              Text(
                time,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHealthTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Health Analytics',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          _buildHealthActions(),
          const SizedBox(height: 20),
          _buildHealthOverview(),
        ],
      ),
    );
  }

  Widget _buildHealthActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Health Testing',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildHealthActionCard(
                'Temperature',
                'Measure finger temperature',
                Icons.thermostat,
                () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const TemperatureTestScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildHealthActionCard(
                'Heart Rate',
                'Monitor heart rate',
                Icons.favorite,
                () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const HeartRateTestScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildHealthActionCard(
                'Blood Oxygen',
                'Check SpO2 levels',
                Icons.air,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SpO2TestScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildHealthActionCard(
                'Sleep Data',
                'View sleep analytics',
                Icons.bedtime,
                () {
                  // TODO: Implement sleep data viewing
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Sleep analytics coming soon!'),
                      backgroundColor: Colors.blue,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildHealthActionCard(
                'Sync Data',
                'Sync all data from device',
                Icons.sync,
                () async {
                  final healthService = HealthService();
                  final success = await healthService.syncAllDataFromDevice();
                  if (success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Data sync initiated successfully!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Failed to sync data. Please try again.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildHealthActionCard(
                'Health History',
                'View detailed health data',
                Icons.history,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const HealthHistoryScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHealthActionCard(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color.fromARGB(255, 44, 44, 59),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: const Color(0xFF4ECDC4), size: 32),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey[400]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkoutTab() {
    return const WorkoutScreen();
  }

  Widget _buildHealthOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today\'s Health Summary',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color.fromARGB(255, 44, 44, 59),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Last Temperature Reading',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Text(
                    '--°C',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Average Heart Rate',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Text(
                    '-- bpm',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Sleep Quality',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Text(
                    '--',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Settings',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          _buildSettingsSection(),
          const SizedBox(height: 20),
          _buildSignOutButton(),
        ],
      ),
    );
  }

  Widget _buildSettingsSection() {
    return Container(
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          _buildSettingsItem('Profile', Icons.person, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const UserProfileScreen(),
              ),
            );
          }),
          _buildSettingsItem('Notifications', Icons.notifications, () {}),
          _buildSettingsItem('Privacy', Icons.security, () {}),
          _buildSettingsItem('Help & Support', Icons.help, () {}),
          _buildSettingsItem('Health History', Icons.history, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const HealthHistoryScreen(),
              ),
            );
          }),
          _buildSettingsItem('About', Icons.info, () {}),
          _buildClearDataItem(),
          _buildSettingsItem('Device Management', Icons.bluetooth, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const DeviceManagementScreen(),
              ),
            );
          }),
          _buildSettingsItem('Debug Bluetooth', Icons.bluetooth, () async {
            final bluetoothProvider = context.read<BluetoothProvider>();
            final result = await bluetoothProvider.bluetoothService
                .testPlugin();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Plugin test result: $result'),
                  backgroundColor: result != null ? Colors.green : Colors.red,
                ),
              );
            }
          }),
        ],
      ),
    );
  }

  Widget _buildSettingsItem(String title, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: title == 'About'
          ? Container(
              width: 24,
              height: 24,
              child: ClipOval(
                child: Image.asset(
                  'assets/icons/cyan-green.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            )
          : Icon(icon, color: Colors.white),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios,
        color: Colors.grey,
        size: 16,
      ),
      onTap: onTap,
    );
  }

  Widget _buildClearDataItem() {
    return Consumer<HealthProvider>(
      builder: (context, healthProvider, child) {
        final hasData =
            healthProvider.temperatureHistory.isNotEmpty ||
            healthProvider.spo2History.isNotEmpty ||
            healthProvider.heartRateHistory.isNotEmpty;

        return ListTile(
          leading: Icon(
            Icons.delete_forever,
            color: hasData ? Colors.red : Colors.grey,
          ),
          title: Text(
            'Clear Data',
            style: TextStyle(
              color: hasData ? Colors.white : Colors.grey,
              fontSize: 16,
            ),
          ),
          subtitle: hasData
              ? const Text(
                  'Tap to delete all health data',
                  style: TextStyle(color: Colors.red, fontSize: 12),
                )
              : const Text(
                  'No data to clear',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
          trailing: hasData
              ? const Icon(Icons.arrow_forward_ios, color: Colors.red, size: 16)
              : const Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.grey,
                  size: 16,
                ),
          onTap: hasData ? () => _showClearDataDialog() : null,
        );
      },
    );
  }

  Widget _buildSignOutButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => _showSignOutDialog(),
        icon: const Icon(Icons.logout),
        label: const Text('Sign Out'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        border: Border(
          top: BorderSide(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.transparent,
        selectedItemColor: const Color(0xFF4ECDC4),
        unselectedItemColor: Colors.white.withOpacity(0.5),
        elevation: 0,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          const BottomNavigationBarItem(
            icon: Icon(Icons.favorite),
            label: 'Health',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.fitness_center),
            label: 'Workout',
          ),
          BottomNavigationBarItem(
            icon: Container(
              width: 24,
              height: 24,
              child: ClipOval(
                child: Image.asset(
                  'assets/icons/cyan-green.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _showSignOutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('Sign Out', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Are you sure you want to sign out?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await context.read<AuthProvider>().signOut();
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (context) => const AuthScreen()),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Clear Health Data',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'This will permanently delete all your stored health data (temperature, SpO2, and heart rate readings). This action cannot be undone.\n\nAre you sure you want to continue?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await _clearUserData();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear Data'),
          ),
        ],
      ),
    );
  }

  Future<void> _clearUserData() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final healthProvider = context.read<HealthProvider>();
      final userId = authProvider.currentUserId;

      if (userId != null) {
        // Show loading indicator
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const AlertDialog(
            backgroundColor: Color(0xFF1A1A2E),
            content: Row(
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                ),
                SizedBox(width: 20),
                Text('Clearing data...', style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
        );

        // Clear all data from storage service
        await healthProvider.clearAllHealthData();

        // Close loading dialog
        if (mounted) {
          Navigator.of(context).pop();
        }

        // Show success message
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('All health data has been cleared successfully'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      // Close loading dialog if still showing
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      // Show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error clearing data: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Widget _buildCupertinoBatteryIndicator(int batteryLevel, bool isCharging) {
    final color = _getBatteryColor(batteryLevel, isCharging ? 1 : 0);
    final batteryWidth = 20.0;
    final batteryHeight = 10.0;
    final fillWidth =
        (batteryLevel / 100.0) * (batteryWidth - 2); // Account for border

    return Container(
      width: batteryWidth,
      height: batteryHeight,
      child: Stack(
        children: [
          // Battery outline
          Container(
            width: batteryWidth - 2,
            height: batteryHeight,
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Battery fill
          Positioned(
            left: 1,
            top: 1,
            child: Container(
              width: fillWidth,
              height: batteryHeight - 2,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          // Battery tip
          Positioned(
            right: 0,
            top: 2,
            child: Container(
              width: 2,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          // Charging lightning bolt
          if (isCharging)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: Icon(Icons.bolt, color: Colors.white, size: 6),
              ),
            ),
        ],
      ),
    );
  }

  Color _getBatteryColor(int batteryLevel, int? batteryState) {
    // If charging, show green regardless of battery level (except when 100%)
    if (batteryState == 1) {
      return Colors.green;
    }
    // If 100% charged, show green
    if (batteryLevel == 100) {
      return Colors.green;
    }
    // If less than 25%, show red
    else if (batteryLevel < 25) {
      return Colors.red;
    }
    // If between 25-99% and not charging, show white
    else {
      return Colors.white;
    }
  }
}
