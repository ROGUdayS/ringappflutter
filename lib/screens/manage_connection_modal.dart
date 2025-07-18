import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bluetooth_provider.dart';

class ManageConnectionModal extends StatefulWidget {
  const ManageConnectionModal({super.key});

  @override
  State<ManageConnectionModal> createState() => _ManageConnectionModalState();
}

class _ManageConnectionModalState extends State<ManageConnectionModal>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _slideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _slideAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 0.5).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _animationController.forward();

    // Refresh device information when modal opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<BluetoothProvider>(
        context,
        listen: false,
      ).refreshDeviceInfo();
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _closeModal() async {
    await _animationController.reverse();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        await _closeModal();
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AnimatedBuilder(
          animation: _animationController,
          builder: (context, child) {
            return Stack(
              children: [
                // Backdrop
                Positioned.fill(
                  child: GestureDetector(
                    onTap: _closeModal,
                    child: Container(
                      color: Colors.black.withOpacity(_fadeAnimation.value),
                    ),
                  ),
                ),
                // Modal content
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Transform.translate(
                    offset: Offset(0, 100 * _slideAnimation.value),
                    child: Container(
                      height: MediaQuery.of(context).size.height * 0.8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1A1A2E),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(25),
                          topRight: Radius.circular(25),
                        ),
                      ),
                      child: Column(
                        children: [
                          // Handle bar
                          Container(
                            margin: const EdgeInsets.only(top: 12),
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          // Content
                          Expanded(
                            child: Consumer<BluetoothProvider>(
                              builder: (context, bluetoothProvider, child) {
                                return _buildContent(bluetoothProvider);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(BluetoothProvider bluetoothProvider) {
    // Debug: Print current device data
    print(
      'ManageConnectionModal: Device data - Battery: ${bluetoothProvider.connectedDeviceBattery}%, Firmware: ${bluetoothProvider.deviceFirmwareVersion}, Size: ${bluetoothProvider.deviceSize}, Color: ${bluetoothProvider.deviceColor}',
    );

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with battery indicator
          Row(
            children: [
              // Device icon
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0xFF4ECDC4).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.watch,
                  color: Color(0xFF4ECDC4),
                  size: 24,
                ),
              ),
              const SizedBox(width: 15),
              // Device info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bluetoothProvider.connectedDeviceName ??
                          'LinkHealth Ring',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Connected',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              // Battery indicator
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _getBatteryColor(
                    bluetoothProvider.connectedDeviceBattery,
                  ).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _getBatteryColor(
                      bluetoothProvider.connectedDeviceBattery,
                    ),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getBatteryIcon(bluetoothProvider.connectedDeviceBattery),
                      color: _getBatteryColor(
                        bluetoothProvider.connectedDeviceBattery,
                      ),
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${bluetoothProvider.connectedDeviceBattery}%',
                      style: TextStyle(
                        color: _getBatteryColor(
                          bluetoothProvider.connectedDeviceBattery,
                        ),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              // Close button
              IconButton(
                onPressed: _closeModal,
                icon: const Icon(Icons.close, color: Colors.white, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 30),

          // Device Information Section
          Row(
            children: [
              Expanded(child: _buildSectionTitle('Device Information')),
              // Test SDK button
              IconButton(
                onPressed: () async {
                  final success = await bluetoothProvider.bluetoothService
                      .testSDK();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success ? 'SDK Test Successful' : 'SDK Test Failed',
                      ),
                      backgroundColor: success ? Colors.green : Colors.red,
                    ),
                  );
                },
                icon: const Icon(
                  Icons.bug_report,
                  color: Colors.white,
                  size: 20,
                ),
                tooltip: 'Test SDK',
              ),
              // Refresh button
              IconButton(
                onPressed: () async {
                  print('ManageConnectionModal: Refresh button pressed');
                  await bluetoothProvider.refreshDeviceInfo();
                  print('ManageConnectionModal: Refresh completed');
                },
                icon: const Icon(Icons.refresh, color: Colors.white, size: 20),
                tooltip: 'Refresh Info',
              ),
            ],
          ),
          const SizedBox(height: 15),
          _buildDeviceInfo(bluetoothProvider),
          const SizedBox(height: 30),

          // Background Connectivity Section (Android only)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 30),
              _buildSectionTitle('Background Connectivity'),
              const SizedBox(height: 15),
              _buildBackgroundConnectivitySection(bluetoothProvider),
            ],
          ),

          // Management Actions Section
          _buildSectionTitle('Device Management'),
          const SizedBox(height: 15),
          Expanded(child: _buildManagementActions(bluetoothProvider)),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
  }

  Widget _buildDeviceInfo(BluetoothProvider bluetoothProvider) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          _buildInfoRow(
            'Device ID',
            bluetoothProvider.connectedDeviceId ?? 'Unknown',
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            'Firmware Version',
            bluetoothProvider.deviceFirmwareVersion ?? 'Unknown',
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            'Device Size',
            bluetoothProvider.deviceSize != null
                ? 'Size ${bluetoothProvider.deviceSize}'
                : 'Unknown',
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            'Device Color',
            _getDeviceColorName(bluetoothProvider.deviceColor),
          ),
          const SizedBox(height: 12),
          _buildInfoRow('Last Sync', bluetoothProvider.getTimeSinceLastSync()),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(0.7)),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildBackgroundConnectivitySection(
    BluetoothProvider bluetoothProvider,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          // Service Status
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Background Service',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: bluetoothProvider.isForegroundServiceRunning
                      ? Colors.green.withOpacity(0.2)
                      : Colors.red.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  bluetoothProvider.isForegroundServiceRunning
                      ? 'Running'
                      : 'Stopped',
                  style: TextStyle(
                    fontSize: 12,
                    color: bluetoothProvider.isForegroundServiceRunning
                        ? Colors.green
                        : Colors.red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Connection Status
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Background Connection',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                bluetoothProvider.getBackgroundConnectionStatusText(),
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Action Buttons
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: bluetoothProvider.isForegroundServiceRunning
                      ? null
                      : () async {
                          if (bluetoothProvider.connectedDeviceId != null) {
                            await bluetoothProvider
                                .startForegroundServiceAndConnect(
                                  bluetoothProvider.connectedDeviceId!,
                                );
                          }
                        },
                  icon: const Icon(Icons.play_arrow, size: 16),
                  label: const Text('Start Service'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4ECDC4),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: bluetoothProvider.isForegroundServiceRunning
                      ? () async {
                          await bluetoothProvider.stopForegroundService();
                        }
                      : null,
                  icon: const Icon(Icons.stop, size: 16),
                  label: const Text('Stop Service'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Background Data
          if (bluetoothProvider.backgroundHealthData != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.03),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Background Health Data',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (bluetoothProvider
                              .backgroundHealthData!['heartRate'] !=
                          null)
                        Expanded(
                          child: _buildDataItem(
                            'HR',
                            '${bluetoothProvider.backgroundHealthData!['heartRate']}',
                            Icons.favorite,
                            Colors.red,
                          ),
                        ),
                      if (bluetoothProvider.backgroundHealthData!['spo2'] !=
                          null)
                        Expanded(
                          child: _buildDataItem(
                            'SpO2',
                            '${bluetoothProvider.backgroundHealthData!['spo2']}%',
                            Icons.air,
                            Colors.blue,
                          ),
                        ),
                      if (bluetoothProvider.backgroundHealthData!['hrv'] !=
                          null)
                        Expanded(
                          child: _buildDataItem(
                            'HRV',
                            '${bluetoothProvider.backgroundHealthData!['hrv']}',
                            Icons.timeline,
                            Colors.green,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDataItem(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: Colors.white.withOpacity(0.7),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildManagementActions(BluetoothProvider bluetoothProvider) {
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.2,
      children: [
        _buildActionCard(
          'Reboot',
          Icons.restart_alt,
          const Color(0xFF4ECDC4),
          () => _showConfirmationDialog(
            'Reboot Device',
            'Are you sure you want to reboot the device?',
            () {
              bluetoothProvider.rebootDevice();
              Navigator.of(context).pop();
            },
          ),
        ),
        _buildActionCard(
          'Shutdown',
          Icons.power_settings_new,
          Colors.orange,
          () => _showConfirmationDialog(
            'Shutdown Device',
            'Are you sure you want to shutdown the device?',
            () {
              bluetoothProvider.shutdownDevice();
              Navigator.of(context).pop();
            },
          ),
        ),
        _buildActionCard(
          'Factory Reset',
          Icons.refresh,
          Colors.red,
          () => _showConfirmationDialog(
            'Factory Reset',
            'This will erase all data on the device. Are you sure?',
            () {
              bluetoothProvider.factoryResetDevice();
              Navigator.of(context).pop();
            },
          ),
        ),
        _buildActionCard(
          'Bind New',
          Icons.link,
          const Color(0xFF4ECDC4),
          () => _showConfirmationDialog(
            'Bind New Device',
            'Are you sure you want to bind a new device?',
            () {
              bluetoothProvider.bindNewDevice();
              Navigator.of(context).pop();
            },
          ),
        ),
        _buildActionCard(
          'Firmware Update',
          Icons.system_update,
          Colors.blue,
          () => _showFirmwareUpdateDialog(bluetoothProvider),
        ),
        _buildActionCard(
          'Disconnect',
          Icons.bluetooth_disabled,
          Colors.grey,
          () => _showConfirmationDialog(
            'Disconnect Device',
            'Are you sure you want to disconnect?',
            () {
              bluetoothProvider.disconnect();
              Navigator.of(context).pop();
              _closeModal();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildActionCard(
    String title,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ],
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
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: Text(message, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: onConfirm,
            child: const Text(
              'Confirm',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
        ],
      ),
    );
  }

  void _showFirmwareUpdateDialog(BluetoothProvider bluetoothProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Firmware Update',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Check for firmware updates?',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            const Text(
              'Current Version: 1.2.7',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              bluetoothProvider.checkFirmwareUpdate();
            },
            child: const Text(
              'Check Update',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
        ],
      ),
    );
  }

  Color _getBatteryColor(int batteryLevel) {
    if (batteryLevel > 50) return Colors.green;
    if (batteryLevel > 20) return Colors.orange;
    return Colors.red;
  }

  IconData _getBatteryIcon(int batteryLevel) {
    if (batteryLevel > 80) return Icons.battery_full;
    if (batteryLevel > 60) return Icons.battery_6_bar;
    if (batteryLevel > 40) return Icons.battery_4_bar;
    if (batteryLevel > 20) return Icons.battery_2_bar;
    return Icons.battery_alert;
  }

  String _getDeviceColorName(int? color) {
    if (color == null) return 'Unknown';
    switch (color) {
      case 0:
        return 'Deep Black';
      case 1:
        return 'Silver';
      case 2:
        return 'Golden';
      case 3:
        return 'Rose Gold';
      default:
        return 'Unknown';
    }
  }
}
