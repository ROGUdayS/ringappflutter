import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/health_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import '../widgets/health_chart_widget.dart';
import '../services/bgem_service.dart';
import '../services/nexring_service.dart';
import '../services/local_storage_service.dart';
import '../providers/auth_provider.dart';
import '../services/health_service.dart';

class BloodGlucoseTestScreen extends StatefulWidget {
  const BloodGlucoseTestScreen({super.key});

  @override
  State<BloodGlucoseTestScreen> createState() => _BloodGlucoseTestScreenState();
}

class _BloodGlucoseTestScreenState extends State<BloodGlucoseTestScreen> {
  StreamSubscription<Map<String, dynamic>>? _ppgSub;
  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      healthProvider.initialize();

      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        healthProvider.setConnectionStatus(iosProvider.isConnected);
      } else {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        healthProvider.setConnectionStatus(bluetoothProvider.isConnected);
      }
    });
  }

  @override
  void dispose() {
    _ppgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text(
          'Blood Glucose',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF1A1A2E),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Platform.isIOS
          ? Consumer<HealthProvider>(
              builder: (context, hp, _) => _buildBody(hp),
            )
          : Consumer2<HealthProvider, BluetoothProvider>(
              builder: (context, hp, bt, _) {
                return _buildBody(hp);
              },
            ),
    );
  }

  Widget _buildBody(HealthProvider healthProvider) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCurrentSection(healthProvider),
          const SizedBox(height: 32),
          _buildTodaysReadings(healthProvider),
          const SizedBox(height: 32),
          _buildRecentHistory(healthProvider),
          const SizedBox(height: 32),
          _buildInsight(),
        ],
      ),
    );
  }

  Widget _buildCurrentSection(HealthProvider healthProvider) {
    return Column(
      children: [
        if (healthProvider.isCharging) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C3E),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFFC107)),
            ),
            child: Row(
              children: const [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFFFC107),
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Device is charging. Health measurements are disabled for safety.',
                    style: TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (healthProvider.isMeasuringBloodGlucose) ...[
          Center(
            child: Column(
              children: [
                const CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                ),
                const SizedBox(height: 12),
                Text(
                  healthProvider.measurementStatus ??
                      'Measuring blood glucose...',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ] else if (healthProvider.latestBloodGlucose != null) ...[
          Center(
            child: Column(
              children: [
                Text(
                  '${healthProvider.latestBloodGlucose}',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'mg/dL',
                  style: TextStyle(fontSize: 16, color: Colors.white70),
                ),
                const SizedBox(height: 8),
                if (healthProvider.bloodGlucoseTimestamp != null) ...[
                  Text(
                    'Last updated: ${_formatTimestamp(healthProvider.bloodGlucoseTimestamp!)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ] else ...[
          Center(
            child: Column(
              children: const [
                Text(
                  '--',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'mg/dL',
                  style: TextStyle(fontSize: 16, color: Colors.white70),
                ),
                SizedBox(height: 8),
                Text(
                  'No blood glucose data available',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 24),

        // Measurement button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: healthProvider.canPerformHealthMeasurement()
                ? () async {
                    // Clear buffer and subscribe to PPG events
                    healthProvider.clearBgemBuffer();
                    _ppgSub?.cancel();
                    _ppgSub = NexRingService().deviceEventStream.listen((
                      event,
                    ) {
                      final type = event['type'];
                      if (type == 'bgemPpg') {
                        healthProvider.handleBgemPpgEvent(
                          Map<String, dynamic>.from(event),
                        );
                      } else if (type == 'bgemStatus') {
                        healthProvider.handleBgemStatusEvent(
                          Map<String, dynamic>.from(event),
                        );
                      }
                    });

                    // Start capture; remain in measuring state until user presses Stop
                    await healthProvider.measureBloodGlucose();
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: healthProvider.canPerformHealthMeasurement()
                  ? const Color(0xFF4ECDC4)
                  : const Color(0xFF2C2C3E),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              healthProvider.isMeasuringBloodGlucose
                  ? 'Measuring... (tap Stop below)'
                  : 'Start PPG Measurement',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (healthProvider.isMeasuringBloodGlucose)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () async {
                // Stop native capture explicitly
                await HealthService().endBloodGlucosePPG();
                await Future.delayed(const Duration(milliseconds: 500));
                // Cancel subscription and end measuring state
                await _ppgSub?.cancel();
                _ppgSub = null;
                healthProvider.endBloodGlucoseCapture();

                // Build and validate frames
                var packets = healthProvider.takeBgemPacketsSnapshot();
                if (packets.isEmpty) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No PPG data available. Please start measurement first.',
                        ),
                        backgroundColor: Colors.orange,
                      ),
                    );
                  }
                  return;
                }

                // Use stored profile
                final auth = context.read<AuthProvider>();
                final userId = auth.currentUserId ?? 'default_user';
                final profile = await LocalStorageService()
                    .getUserPersonalProfile(userId);

                final bgem = BgemService();
                final sn = await bgem.getDeviceSn();
                if (sn == null) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('No device SN'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                  return;
                }

                final genderStr =
                    (profile?.gender ?? 'Male').toLowerCase().startsWith('f')
                    ? 'F'
                    : 'M';
                final age = (profile?.age ?? 30).clamp(1, 115);
                final height = ((profile?.height ?? 170.0).round()).clamp(
                  120,
                  300,
                );
                final weight = ((profile?.weight ?? 60.0).round()).clamp(
                  30,
                  200,
                );

                var ltk = await bgem.ensureRegistered(
                  sn: sn,
                  gender: genderStr,
                  age: age,
                  height: height,
                  weight: weight,
                  familyHistory: false,
                  highCholesterol: false,
                );
                if (ltk == null) {
                  ltk = await bgem.ensureRegistered(
                    sn: sn,
                    gender: genderStr,
                    age: age,
                    height: height,
                    weight: weight,
                    familyHistory: true,
                    highCholesterol: false,
                  );
                }
                if (ltk == null) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Registration failed'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                  return;
                }

                final start = (packets.first['timestamp'] as num).toInt();
                final end = (packets.last['timestamp'] as num).toInt();

                final bluetoothProvider = context.read<BluetoothProvider>();
                final mid = await bgem.uploadPpg(
                  ltk: ltk,
                  fasting: true,
                  within2HrsMeal: false,
                  start: start,
                  end: end,
                  packets: packets,
                  deviceModel: bluetoothProvider.deviceModelString,
                  firmwareVersion: bluetoothProvider.deviceFirmwareVersion,
                );

                if (mid == null) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Upload failed'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                  return;
                }

                // Poll result up to ~90s
                Map<String, dynamic>? res;
                for (int i = 0; i < 45; i++) {
                  res = await bgem.requestResult(mid);
                  if (res != null && res.isNotEmpty) break;
                  await Future.delayed(const Duration(seconds: 2));
                }

                if (!mounted) return;
                String text = 'No result yet';
                int? bgValue;
                if (res != null) {
                  text = res.toString();
                  final map = res;
                  dynamic v;
                  for (final key in [
                    'bg',
                    'glucose',
                    'glu',
                    'value',
                    'result',
                    'bg_value',
                    'glucose_value',
                  ]) {
                    if (map.containsKey(key)) {
                      v = map[key];
                      break;
                    }
                  }
                  if (v is num) {
                    bgValue = v.toInt();
                  } else if (v is String) {
                    bgValue = int.tryParse(v);
                  } else if (map.containsKey('data') && map['data'] is Map) {
                    final data = Map<String, dynamic>.from(map['data']);
                    for (final key in [
                      'bg',
                      'glucose',
                      'glu',
                      'value',
                      'bg_value',
                      'glucose_value',
                    ]) {
                      final dv = data[key];
                      if (dv is num) {
                        bgValue = dv.toInt();
                        break;
                      }
                      if (dv is String) {
                        final p = int.tryParse(dv);
                        if (p != null) {
                          bgValue = p;
                          break;
                        }
                      }
                    }
                  }
                }

                if (bgValue != null) {
                  await healthProvider.saveBloodGlucoseResult(bgValue);
                }

                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('BGEM result: $text')));
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF4ECDC4),
                side: const BorderSide(color: Color(0xFF4ECDC4)),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Stop Measurement & Send Data'),
            ),
          ),

        ElevatedButton(
          onPressed: () async {
            // Get previously captured real PPG data from persistent storage
            final packets = await healthProvider.getPreviousPpgData();
            if (packets == null || packets.isEmpty) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'No previous PPG data available. Please start measurement first.',
                    ),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
              return;
            }

            final duration = packets.length; // Each packet is 1 second
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Sending ${duration}s of real PPG data to API...',
                  ),
                  backgroundColor: Colors.blue,
                ),
              );
            }

            try {
              // Create BgemService instance
              final bgem = BgemService();

              // Get device SN for registration
              final sn = await bgem.getDeviceSn();
              if (sn == null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to get device SN'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }

              // Get user profile for registration
              final authProvider = context.read<AuthProvider>();
              final userId = authProvider.currentUserId;
              if (userId == null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('User not authenticated'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }

              final profile = await LocalStorageService()
                  .getUserPersonalProfile(userId);
              if (profile == null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('User profile not found'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }

              // Register with server
              final genderStr =
                  (profile.gender ?? 'Male').toLowerCase() == 'female'
                  ? 'F'
                  : 'M';
              final age = (profile.age ?? 30).clamp(1, 115);
              final height = ((profile.height ?? 170.0).round()).clamp(
                120,
                300,
              );
              final weight = ((profile.weight ?? 60.0).round()).clamp(30, 200);

              var ltk = await bgem.ensureRegistered(
                sn: sn,
                gender: genderStr,
                age: age,
                height: height,
                weight: weight,
                familyHistory: false,
                highCholesterol: false,
              );
              if (ltk == null) {
                ltk = await bgem.ensureRegistered(
                  sn: sn,
                  gender: genderStr,
                  age: age,
                  height: height,
                  weight: weight,
                  familyHistory: true,
                  highCholesterol: false,
                );
              }
              if (ltk == null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Registration failed'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }

              final start = (packets.first['timestamp'] as num).toInt();
              final end = (packets.last['timestamp'] as num).toInt();

              final bluetoothProvider = context.read<BluetoothProvider>();
              final mid = await bgem.uploadPpg(
                ltk: ltk,
                fasting: true,
                within2HrsMeal: false,
                start: start,
                end: end,
                packets: packets,
                deviceModel: bluetoothProvider.deviceModelString,
                firmwareVersion: bluetoothProvider.deviceFirmwareVersion,
              );

              if (mid == null) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Upload failed'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Upload successful! Message ID: $mid'),
                    backgroundColor: Colors.green,
                  ),
                );
              }

              // Poll result up to ~90s
              Map<String, dynamic>? res;
              for (int i = 0; i < 45; i++) {
                res = await bgem.requestResult(mid);
                if (res != null && res.isNotEmpty) break;
                await Future.delayed(const Duration(seconds: 2));
              }

              if (!mounted) return;
              String text = 'No result yet';
              int? bgValue;
              if (res != null) {
                text = res.toString();
                final map = res;
                dynamic v;
                for (final key in [
                  'bg',
                  'glucose',
                  'glu',
                  'value',
                  'result',
                  'bg_value',
                  'glucose_value',
                ]) {
                  if (map.containsKey(key)) {
                    v = map[key];
                    break;
                  }
                }
                if (v is num) {
                  bgValue = v.toInt();
                } else if (v is String) {
                  bgValue = int.tryParse(v);
                } else if (map.containsKey('data') && map['data'] is Map) {
                  final data = Map<String, dynamic>.from(map['data']);
                  for (final key in [
                    'bg',
                    'glucose',
                    'glu',
                    'value',
                    'bg_value',
                    'glucose_value',
                  ]) {
                    final dv = data[key];
                    if (dv is num) {
                      bgValue = dv.toInt();
                      break;
                    }
                    if (dv is String) {
                      final p = int.tryParse(dv);
                      if (p != null) {
                        bgValue = p;
                        break;
                      }
                    }
                  }
                }
              }

              if (bgValue != null) {
                await healthProvider.saveBloodGlucoseResult(bgValue);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Blood glucose result: ${bgValue} mg/dL'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } else {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'No blood glucose value found in response: $text',
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
              }
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error: $e'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('Send Stored PPG Data'),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildTodaysReadings(HealthProvider healthProvider) {
    return HealthChartWidget(
      data: healthProvider.bloodGlucoseHistory,
      title: "",
      unit: ' mg/dL',
      lineColor: const Color(0xFF4ECDC4),
      minValue: 60,
      maxValue: 200,
      formatTimestamp: _formatTimestamp,
    );
  }

  Widget _buildRecentHistory(HealthProvider healthProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent History',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        if (healthProvider.bloodGlucoseHistory.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C3E),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Text(
                'No blood glucose history available',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
          ),
        ] else ...[
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C3E),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: healthProvider.bloodGlucoseHistory.take(3).map((
                reading,
              ) {
                return Column(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Text(
                        '${reading.glucoseMgPerDl} mg/dL',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        _formatTimestamp(reading.timestamp),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (reading !=
                        healthProvider.bloodGlucoseHistory.take(3).last)
                      Divider(color: Colors.white.withOpacity(0.1), height: 1),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildInsight() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2C3E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            'Health Insight',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Normal fasting blood glucose is typically 70-99 mg/dL. Consult a healthcare professional for interpretation.',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
