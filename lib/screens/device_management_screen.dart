import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bluetooth_provider.dart';

class DeviceManagementScreen extends StatefulWidget {
  const DeviceManagementScreen({super.key});

  @override
  State<DeviceManagementScreen> createState() => _DeviceManagementScreenState();
}

class _DeviceManagementScreenState extends State<DeviceManagementScreen> {
  bool _isBackgroundServiceRunning = false;

  @override
  void initState() {
    super.initState();
    // Refresh device information when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = Provider.of<BluetoothProvider>(context, listen: false);
      await provider.refreshDeviceInfo();

      // Check background service status
      final isRunning = await provider.isBackgroundServiceRunning();
      setState(() {
        _isBackgroundServiceRunning = isRunning;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A2E),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Device Management',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          // Test SDK button
          IconButton(
            onPressed: () async {
              final success = await Provider.of<BluetoothProvider>(
                context,
                listen: false,
              ).bluetoothService.testSDK();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    success ? 'SDK Test Successful' : 'SDK Test Failed',
                  ),
                  backgroundColor: success ? Colors.green : Colors.red,
                ),
              );
            },
            icon: const Icon(Icons.bug_report, color: Colors.white, size: 20),
            tooltip: 'Test SDK',
          ),
          // Refresh button
          IconButton(
            onPressed: () async {
              print('DeviceManagementScreen: Refresh button pressed');
              await Provider.of<BluetoothProvider>(
                context,
                listen: false,
              ).refreshDeviceInfo();
              print('DeviceManagementScreen: Refresh completed');
            },
            icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
            tooltip: 'Refresh Info',
          ),
        ],
      ),
      body: Consumer<BluetoothProvider>(
        builder: (context, bluetoothProvider, child) {
          // Debug: Print current device data
          print(
            'DeviceManagementScreen: Device data - Battery: ${bluetoothProvider.connectedDeviceBattery}%, Firmware: ${bluetoothProvider.deviceFirmwareVersion}, Size: ${bluetoothProvider.deviceSize}, Color: ${bluetoothProvider.deviceColor}',
          );

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Device Header Card
              _buildDeviceHeaderCard(bluetoothProvider),
              const SizedBox(height: 20),

              // Device Information Section
              _buildSectionCard(
                'Device Information',
                Icons.info_outline,
                _buildDeviceInfoList(bluetoothProvider),
              ),
              const SizedBox(height: 20),

              // Background Service Section
              _buildSectionCard(
                'Background Service',
                Icons.settings_system_daydream,
                _buildBackgroundServiceSection(bluetoothProvider),
              ),
              const SizedBox(height: 20),

              // Device Management Section
              _buildSectionCard(
                'Device Management',
                Icons.settings,
                _buildManagementActionsList(bluetoothProvider),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDeviceHeaderCard(BluetoothProvider bluetoothProvider) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4ECDC4), Color(0xFF44A08D)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Device icon
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.circle, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 20),
          // Device info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bluetoothProvider.connectedDeviceName ?? 'LinkHealth Ring',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Connected',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.8),
                  ),
                ),
                const SizedBox(height: 8),
                // Battery indicator
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getBatteryIcon(
                          bluetoothProvider.connectedDeviceBattery,
                        ),
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${bluetoothProvider.connectedDeviceBattery}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard(String title, IconData icon, Widget content) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Icon(icon, color: const Color(0xFF4ECDC4), size: 24),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          // Section content
          content,
        ],
      ),
    );
  }

  Widget _buildBackgroundServiceSection(BluetoothProvider bluetoothProvider) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.settings_system_daydream,
                color: const Color(0xFF4ECDC4),
                size: 20,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Keep Connected',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isBackgroundServiceRunning
                          ? 'Background service is running'
                          : 'Background service is stopped',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _isBackgroundServiceRunning,
                onChanged: (value) async {
                  setState(() {
                    _isBackgroundServiceRunning = value;
                  });

                  if (value) {
                    // Start background service
                    final success = await bluetoothProvider
                        .startBackgroundService();
                    if (!success) {
                      setState(() {
                        _isBackgroundServiceRunning = false;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Failed to start background service'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Background service started'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  } else {
                    // Stop background service
                    final success = await bluetoothProvider
                        .stopBackgroundService();
                    if (!success) {
                      setState(() {
                        _isBackgroundServiceRunning = true;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Failed to stop background service'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Background service stopped'),
                          backgroundColor: Colors.orange,
                        ),
                      );
                    }
                  }
                },
                activeColor: const Color(0xFF4ECDC4),
                activeTrackColor: const Color(0xFF4ECDC4).withOpacity(0.3),
                inactiveThumbColor: Colors.white.withOpacity(0.7),
                inactiveTrackColor: Colors.white.withOpacity(0.1),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF4ECDC4).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF4ECDC4).withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: const Color(0xFF4ECDC4),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'When enabled, your smart ring will stay connected even when the app is closed or cleared from recent apps.',
                    style: TextStyle(
                      fontSize: 12,
                      color: const Color(0xFF4ECDC4).withOpacity(0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceInfoList(BluetoothProvider bluetoothProvider) {
    final deviceInfoItems = [
      {
        'label': 'Device ID',
        'value': bluetoothProvider.connectedDeviceId ?? 'Unknown',
        'icon': Icons.device_hub,
      },
      {
        'label': 'Firmware Version',
        'value': bluetoothProvider.deviceFirmwareVersion ?? 'Unknown',
        'icon': Icons.system_update,
      },
      {
        'label': 'Device Size',
        'value': bluetoothProvider.deviceSize != null
            ? 'Size ${bluetoothProvider.deviceSize}'
            : 'Unknown',
        'icon': Icons.straighten,
      },
      {
        'label': 'Device Color',
        'value': _getDeviceColorName(bluetoothProvider.deviceColor),
        'icon': Icons.palette,
      },
      {
        'label': 'Charging Mode',
        'value': _getChargingModeName(bluetoothProvider.deviceChargingMode),
        'icon': Icons.battery_charging_full,
      },
      {
        'label': 'Charging State',
        'value': _getChargingStateName(bluetoothProvider.deviceBatteryState),
        'icon': Icons.bolt,
      },
      {
        'label': 'Last Sync',
        'value': bluetoothProvider.getTimeSinceLastSync(),
        'icon': Icons.sync,
      },
    ];

    return Column(
      children: deviceInfoItems.map((item) {
        return _buildInfoListItem(
          item['label'] as String,
          item['value'] as String,
          item['icon'] as IconData,
        );
      }).toList(),
    );
  }

  Widget _buildInfoListItem(String label, String value, IconData icon) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF4ECDC4), size: 20),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.7),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManagementActionsList(BluetoothProvider bluetoothProvider) {
    final managementActions = [
      {
        'title': 'Reboot Device',
        'subtitle': 'Restart the device',
        'icon': Icons.restart_alt,
        'color': const Color(0xFF4ECDC4),
        'action': () => _showConfirmationDialog(
          'Reboot Device',
          'Are you sure you want to reboot the device?',
          () {
            bluetoothProvider.rebootDevice();
            Navigator.of(context).pop();
          },
        ),
      },
      {
        'title': 'Shutdown Device',
        'subtitle': 'Turn off the device',
        'icon': Icons.power_settings_new,
        'color': Colors.orange,
        'action': () => _showConfirmationDialog(
          'Shutdown Device',
          'Are you sure you want to shutdown the device?',
          () {
            bluetoothProvider.shutdownDevice();
            Navigator.of(context).pop();
          },
        ),
      },
      {
        'title': 'Factory Reset',
        'subtitle': 'Erase all data and reset to factory settings',
        'icon': Icons.refresh,
        'color': Colors.red,
        'action': () => _showConfirmationDialog(
          'Factory Reset',
          'This will erase all data on the device. Are you sure?',
          () {
            bluetoothProvider.factoryResetDevice();
            Navigator.of(context).pop();
          },
        ),
      },
      {
        'title': 'Bind New Device',
        'subtitle': 'Bind to a new device',
        'icon': Icons.link,
        'color': const Color(0xFF9C27B0),
        'action': () => _showConfirmationDialog(
          'Bind New Device',
          'Are you sure you want to bind to a new device?',
          () {
            bluetoothProvider.bindNewDevice();
            Navigator.of(context).pop();
          },
        ),
      },
      {
        'title': 'Disconnect Device',
        'subtitle': 'Disconnect from the current device',
        'icon': Icons.bluetooth_disabled,
        'color': Colors.orange,
        'action': () => _showConfirmationDialog(
          'Disconnect Device',
          'Are you sure you want to disconnect from the device? You can reconnect later.',
          () async {
            final success = await bluetoothProvider.disconnectDevice();
            if (success) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Device disconnected successfully'),
                  backgroundColor: Colors.green,
                ),
              );
              Navigator.of(context).pop();
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Failed to disconnect device'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        ),
      },
      {
        'title': 'Forget Device',
        'subtitle': 'Remove device binding and connection history',
        'icon': Icons.delete_forever,
        'color': Colors.red,
        'action': () => _showConfirmationDialog(
          'Forget Device',
          'This will remove the device binding and connection history. You will need to reconnect and bind the device again. Are you sure?',
          () async {
            final success = await bluetoothProvider.forgetDevice();
            if (success) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Device forgotten successfully'),
                  backgroundColor: Colors.green,
                ),
              );
              Navigator.of(context).pop();
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Failed to forget device'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        ),
      },
      {
        'title': 'Check Firmware Update',
        'subtitle': 'Check device charging mode for correct firmware',
        'icon': Icons.system_update_alt,
        'color': const Color(0xFF2196F3),
        'action': () async {
          try {
            final result = await bluetoothProvider.bluetoothService
                .checkFirmwareUpdate();
            if (result != null && result is Map) {
              if (result.containsKey('error')) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error: ${result['error']}'),
                    backgroundColor: Colors.red,
                  ),
                );
              } else {
                final message =
                    result['message'] as String? ?? 'Firmware check completed';
                final chargingMode = result['chargingMode'] as int?;
                final firmwareVersion = result['firmwareVersion'] as String?;

                showDialog(
                  context: context,
                  builder: (BuildContext context) {
                    return AlertDialog(
                      backgroundColor: const Color(0xFF1A1A2E),
                      title: const Text(
                        'Firmware Information',
                        style: TextStyle(color: Colors.white),
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            message,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 10),
                          if (firmwareVersion != null)
                            Text(
                              'Current Firmware: $firmwareVersion',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          const SizedBox(height: 10),
                          const Text(
                            'Important: Select the correct firmware based on your device\'s charging mode to avoid damage.',
                            style: TextStyle(
                              color: Color(0xFF4ECDC4),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text(
                            'OK',
                            style: TextStyle(color: Color(0xFF4ECDC4)),
                          ),
                        ),
                      ],
                    );
                  },
                );
              }
            }
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error checking firmware: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        },
      },
    ];

    return Column(
      children: managementActions.map((action) {
        return _buildActionListItem(
          action['title'] as String,
          action['subtitle'] as String,
          action['icon'] as IconData,
          action['color'] as Color,
          action['action'] as VoidCallback,
        );
      }).toList(),
    );
  }

  Widget _buildActionListItem(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.05)),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.white.withOpacity(0.5),
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showConfirmationDialog(
    String title,
    String message,
    VoidCallback onConfirm,
  ) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          title: Text(title, style: const TextStyle(color: Colors.white)),
          content: Text(message, style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onConfirm();
              },
              child: const Text(
                'Confirm',
                style: TextStyle(color: Color(0xFF4ECDC4)),
              ),
            ),
          ],
        );
      },
    );
  }

  Color _getBatteryColor(int batteryLevel) {
    if (batteryLevel >= 50) return Colors.green;
    if (batteryLevel >= 20) return Colors.orange;
    return Colors.red;
  }

  IconData _getBatteryIcon(int batteryLevel) {
    if (batteryLevel >= 80) return Icons.battery_full;
    if (batteryLevel >= 60) return Icons.battery_6_bar;
    if (batteryLevel >= 40) return Icons.battery_4_bar;
    if (batteryLevel >= 20) return Icons.battery_2_bar;
    if (batteryLevel >= 10) return Icons.battery_1_bar;
    return Icons.battery_0_bar;
  }

  String _getDeviceColorName(int? color) {
    if (color == null) return 'Unknown';
    switch (color) {
      case 0:
        return 'Black';
      case 1:
        return 'White';
      case 2:
        return 'Silver';
      case 3:
        return 'Gold';
      case 4:
        return 'Rose Gold';
      default:
        return 'Unknown';
    }
  }

  String _getChargingModeName(int? chargingMode) {
    if (chargingMode == null) return 'Unknown';
    switch (chargingMode) {
      case 0:
        return 'Unknown';
      case 1:
        return 'Magnetic';
      case 2:
        return 'Wireless';
      case 3:
        return 'NFC';
      default:
        return 'Unknown';
    }
  }

  String _getChargingStateName(int? state) {
    if (state == null) return 'Unknown';
    switch (state) {
      case 0:
        return 'Discharging';
      case 1:
        return 'Charging';
      default:
        return 'Unknown';
    }
  }
}
