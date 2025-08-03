import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../models/health_data.dart';

class HealthHistoryScreen extends StatefulWidget {
  const HealthHistoryScreen({super.key});

  @override
  State<HealthHistoryScreen> createState() => _HealthHistoryScreenState();
}

class _HealthHistoryScreenState extends State<HealthHistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadHealthData();
  }

  Future<void> _loadHealthData() async {
    try {
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      final bluetoothProvider = Provider.of<BluetoothProvider>(
        context,
        listen: false,
      );

      // Get connected device ID
      String? deviceMac;
      if (bluetoothProvider.isConnected) {
        deviceMac = bluetoothProvider.connectedDeviceId;
      }

      if (deviceMac != null) {
        // Load data from the last 7 days
        final endTime = DateTime.now();
        final startTime = endTime.subtract(const Duration(days: 7));

        // Load heart rate and temperature history
        await healthProvider.loadHeartRateHistory(
          deviceMac: deviceMac,
          startTime: startTime,
          endTime: endTime,
        );

        await healthProvider.loadTemperatureHistory(
          deviceMac: deviceMac,
          startTime: startTime,
          endTime: endTime,
        );

        print('HealthHistoryScreen: Health data loaded successfully');
      } else {
        print(
          'HealthHistoryScreen: No device connected, loading from app storage only',
        );
        // Load from app storage only if no device connected
        await healthProvider.refreshDataAfterSync();
      }
    } catch (e) {
      print('HealthHistoryScreen: Error loading health data: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text('Health History'),
        backgroundColor: const Color(0xFF1A1A2E),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF4ECDC4),
          labelColor: const Color(0xFF4ECDC4),
          unselectedLabelColor: Colors.grey,
          tabs: const [
            Tab(text: 'Temperature'),
            Tab(text: 'SpO2'),
            Tab(text: 'Heart Rate'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTemperatureHistory(),
          _buildSpO2History(),
          _buildHeartRateHistory(),
        ],
      ),
    );
  }

  Widget _buildTemperatureHistory() {
    return Consumer<HealthProvider>(
      builder: (context, healthProvider, child) {
        final history = healthProvider.temperatureHistory;

        if (history.isEmpty) {
          return const Center(
            child: Text(
              'No temperature readings yet',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final reading = history[index];
            return Card(
              color: const Color(0xFF16213E),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.thermostat, color: Color(0xFF4ECDC4)),
                title: Text(
                  '${reading.temperature.toStringAsFixed(1)}°C',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  _formatDateTime(reading.timestamp),
                  style: const TextStyle(color: Colors.grey),
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.grey,
                  size: 16,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSpO2History() {
    return Consumer<HealthProvider>(
      builder: (context, healthProvider, child) {
        final history = healthProvider.spo2History;

        if (history.isEmpty) {
          return const Center(
            child: Text(
              'No SpO2 readings yet',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final reading = history[index];
            return Card(
              color: const Color(0xFF16213E),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.favorite, color: Colors.red),
                title: Text(
                  '${reading.spo2}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  _formatDateTime(reading.timestamp),
                  style: const TextStyle(color: Colors.grey),
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.grey,
                  size: 16,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeartRateHistory() {
    return Consumer<HealthProvider>(
      builder: (context, healthProvider, child) {
        final history = healthProvider.heartRateHistory;

        if (history.isEmpty) {
          return const Center(
            child: Text(
              'No heart rate readings yet',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final reading = history[index];
            return Card(
              color: const Color(0xFF16213E),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.favorite, color: Colors.red),
                title: Text(
                  '${reading.heartRate} BPM',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  _formatDateTime(reading.timestamp),
                  style: const TextStyle(color: Colors.grey),
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.grey,
                  size: 16,
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays == 1 ? '' : 's'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours == 1 ? '' : 's'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes == 1 ? '' : 's'} ago';
    } else {
      return 'Just now';
    }
  }
}
