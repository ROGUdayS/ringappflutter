import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';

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
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        await iosProvider.getDeviceInfo();
        await iosProvider.getBatteryInfo();
      } else {
        final provider = Provider.of<BluetoothProvider>(context, listen: false);
        await provider.refreshDeviceInfo();

        // Check background service status (Android only)
        final isRunning = await provider.isBackgroundServiceRunning();
        setState(() {
          _isBackgroundServiceRunning = isRunning;
        });
      }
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
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Device Management',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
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
              if (Platform.isIOS) {
                final iosProvider = Provider.of<IOSConnectionProvider>(
                  context,
                  listen: false,
                );
                await iosProvider.getDeviceInfo();
                await iosProvider.getBatteryInfo();
                print('DeviceManagementScreen: iOS refresh completed');
              } else {
                await Provider.of<BluetoothProvider>(
                  context,
                  listen: false,
                ).refreshDeviceInfo();
                print('DeviceManagementScreen: Android refresh completed');
              }
            },
            icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
            tooltip: 'Refresh Info',
          ),
        ],
      ),
      body: Platform.isIOS
          ? Consumer<IOSConnectionProvider>(
              builder: (context, iosProvider, child) {
                return _buildDeviceContent(iosProvider);
              },
            )
          : Consumer<BluetoothProvider>(
              builder: (context, bluetoothProvider, child) {
                return _buildDeviceContent(bluetoothProvider);
              },
            ),
    );
  }

  Widget _buildDeviceHeader(dynamic provider) {
    return Column(
      children: [
        // Device Icon using custom image
        Container(
          width: 120,
          height: 120,
          child: Image.asset(
            'assets/icons/cyan-green.png',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 20),

        // Device Name
        Text(
          provider.connectedDeviceName ?? '--',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),

        // Connection Status and Battery
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Connection Status
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Connected',
                  style: TextStyle(fontSize: 16, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(width: 30),

            // Battery Level
            Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    _buildCupertinoBatteryIndicator(
                      provider.connectedDeviceBattery,
                      Platform.isIOS
                          ? (provider.batteryInfo?['isCharging'] ?? false)
                          : (provider.deviceBatteryState == 1),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Text(
                  provider.connectedDeviceBattery > 0
                      ? '${provider.connectedDeviceBattery}%'
                      : '--',
                  style: const TextStyle(fontSize: 16, color: Colors.white),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDeviceInformationSection(dynamic provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Device Information',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),

        _buildInfoRow('Device Information', _getDeviceInfoText(provider)),
        _buildInfoRow('Model Number', provider.connectedDeviceId ?? '--'),
        _buildInfoRow(
          'Firmware Version',
          Platform.isIOS
              ? _getIOSFirmwareVersion(provider.deviceInfo?['firmwareVersion'])
              : (provider.deviceFirmwareVersion ?? '--'),
        ),
        _buildInfoRow(
          'Charging Mode',
          Platform.isIOS
              ? _getIOSChargingModeName(provider.deviceInfo?['chargingMode'])
              : _getChargingModeName(provider.deviceChargingMode),
        ),
      ],
    );
  }

  String _getDeviceInfoText(dynamic provider) {
    if (Platform.isIOS) {
      // iOS provider has deviceInfo map
      final deviceInfo = provider.deviceInfo;
      if (deviceInfo != null) {
        final color = deviceInfo['colorName'];
        final size = deviceInfo['size'];
        if (color != null && size != null) {
          return '$color - Size $size';
        } else if (color != null) {
          return color;
        } else if (size != null) {
          return 'Size $size';
        }
      }
      return '--';
    } else {
      // Android provider has separate properties
      final color = _getDeviceColorName(provider.deviceColor);
      final size = provider.deviceSize;

      if (color == 'Unknown' && size == null) {
        return '--';
      } else if (color == 'Unknown') {
        return 'Size $size';
      } else if (size == null) {
        return color;
      } else {
        return '$color - Size $size';
      }
    }
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 16, color: Colors.white),
          ),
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
    );
  }

  Widget _buildQuickActionsSection(dynamic provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'QUICK ACTIONS',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),

        // Health Measurement Interval Settings
        

        // Auto-Connect Toggle (Android only)
        if (!Platform.isIOS) ...[
          _buildAutoConnectToggle(provider),
          const SizedBox(height: 16),
        ],

        // Platform-specific actions
        if (Platform.isIOS) ...[
          // iOS-specific actions - now including all Android actions
          _buildSimpleActionItem(
            'Factory Reset',
            () => _showConfirmationDialog(
              'Factory Reset',
              'This will erase all data on the device. Are you sure?',
              () async {
                final success = await provider.factoryResetDevice();
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Device factory reset successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to factory reset device'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem(
            'Shutdown Device',
            () => _showConfirmationDialog(
              'Shutdown Device',
              'Are you sure you want to shutdown the device?',
              () async {
                final success = await provider.shutdownDevice();
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Device shutdown successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to shutdown device'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem(
            'Reboot Device',
            () => _showConfirmationDialog(
              'Reboot Device',
              'Are you sure you want to reboot the device?',
              () async {
                final success = await provider.rebootDevice();
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Device rebooted successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to reboot device'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem(
            'Bind New',
            () => _showConfirmationDialog(
              'Bind New Device',
              'Are you sure you want to bind to a new device?',
              () async {
                final success = await provider.bindNewDevice();
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('New device bound successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to bind new device'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem('Firmware Update', () async {
            try {
              final result = await provider.checkFirmwareUpdate();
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
                      result['message'] as String? ??
                      'Firmware check completed';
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
          }),
        ] else ...[
          // Android-specific actions
          _buildSimpleActionItem(
            'Factory Reset',
            () => _showConfirmationDialog(
              'Factory Reset',
              'This will erase all data on the device. Are you sure?',
              () {
                provider.factoryResetDevice();
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem(
            'Shutdown Device',
            () => _showConfirmationDialog(
              'Shutdown Device',
              'Are you sure you want to shutdown the device?',
              () {
                provider.shutdownDevice();
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem(
            'Reboot Device',
            () => _showConfirmationDialog(
              'Reboot Device',
              'Are you sure you want to reboot the device?',
              () {
                provider.rebootDevice();
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem(
            'Bind New',
            () => _showConfirmationDialog(
              'Bind New Device',
              'Are you sure you want to bind to a new device?',
              () {
                provider.bindNewDevice();
                Navigator.of(context).pop();
              },
            ),
          ),
          _buildSimpleActionItem('Firmware Update', () async {
            try {
              final result = await provider.bluetoothService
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
                      result['message'] as String? ??
                      'Firmware check completed';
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
          }),
        ],

        // Common disconnect action for both platforms
        _buildSimpleActionItem(
          'Disconnect',
          () => _showConfirmationDialog(
            'Disconnect Device',
            'Are you sure you want to disconnect from the device? You can reconnect later.',
            () async {
              final success = await provider.disconnect();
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
        ),
      ],
    );
  }

  Widget _buildAutoConnectToggle(dynamic provider) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          const Icon(Icons.bluetooth, color: Color(0xFF4ECDC4), size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Auto-Connect',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Connect automatically when in range',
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
                final success = await provider.startBackgroundService();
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
                final success = await provider.stopBackgroundService();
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
    );
  }

  Widget _buildSimpleActionItem(String title, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: Colors.white54,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForgetDeviceButton(dynamic provider) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: () => _showConfirmationDialog(
          'Forget Device',
          'This will remove the device binding and connection history. You will need to reconnect and bind the device again. Are you sure?',
          () async {
            bool success = false;
            String errorMessage = '';

            if (Platform.isIOS) {
              // For iOS, use the combined forgetDevice method
              print(
                'DeviceManagementScreen: Starting forget device process for iOS',
              );

              try {
                success = await provider.forgetDevice();
                if (!success) {
                  errorMessage = 'Failed to forget device';
                }
              } catch (e) {
                print('DeviceManagementScreen: Error during forget device: $e');
                errorMessage = 'Error: $e';
                success = false;
              }
            } else {
              // For Android, use the forgetDevice method
              print(
                'DeviceManagementScreen: Starting forget device process for Android',
              );
              try {
                success = await provider.forgetDevice();
                if (!success) {
                  errorMessage = 'Failed to forget device';
                }
              } catch (e) {
                print('DeviceManagementScreen: Error during forget device: $e');
                errorMessage = 'Error: $e';
                success = false;
              }
            }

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
                SnackBar(
                  content: Text(
                    errorMessage.isNotEmpty
                        ? errorMessage
                        : 'Failed to forget device',
                  ),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        child: const Text(
          'Forget Device',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.red,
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

  Widget _buildCupertinoBatteryIndicator(int batteryLevel, bool isCharging) {
    final color = _getBatteryColor(batteryLevel, isCharging ? 1 : 0);
    final batteryWidth = 24.0;
    final batteryHeight = 12.0;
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
            top: 3,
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
                child: Icon(Icons.bolt, color: Colors.white, size: 8),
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
    if (chargingMode == null) return '--';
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
        return '--';
    }
  }

  String _getIOSChargingModeName(dynamic chargingMode) {
    if (chargingMode == null) return '--';

    // Handle both string and int values
    if (chargingMode is String) {
      return chargingMode;
    } else if (chargingMode is int) {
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
          return '--';
      }
    }
    return '--';
  }

  String _getIOSFirmwareVersion(String? firmwareVersion) {
    if (firmwareVersion == null || firmwareVersion.isEmpty) {
      return '--';
    }
    return firmwareVersion;
  }



  Widget _buildDeviceContent(dynamic provider) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Device Icon and Name
          _buildDeviceHeader(provider),
          const SizedBox(height: 40),

          // Device Information Section
          _buildDeviceInformationSection(provider),
          const SizedBox(height: 30),

          // Quick Actions Section
          _buildQuickActionsSection(provider),
          const SizedBox(height: 40),

          // Forget Device Button
          _buildForgetDeviceButton(provider),
        ],
      ),
    );
  }
}
