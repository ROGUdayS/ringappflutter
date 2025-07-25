import 'package:flutter/material.dart';
import 'dart:io';
import 'package:provider/provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import '../services/bluetooth_service.dart';
import '../services/nexring_service.dart';

class ConnectModal extends StatefulWidget {
  const ConnectModal({super.key});

  @override
  State<ConnectModal> createState() => _ConnectModalState();
}

class _ConnectModalState extends State<ConnectModal>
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

    // Initialize iOS services if on iOS
    if (Platform.isIOS) {
      _initializeIOSServices();
    } else {
      // Start scanning automatically when modal opens (Android)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Provider.of<BluetoothProvider>(context, listen: false).startScan();
      });
    }
  }

  Future<void> _initializeIOSServices() async {
    if (Platform.isIOS) {
      // Start scanning automatically when modal opens (iOS)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _startIOSScan();
      });
    }
  }

  Future<void> _startIOSScan() async {
    if (Platform.isIOS) {
      print('ConnectModal: Starting iOS scan...');
      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );

      try {
        final success = await iosProvider.startScan();
        print('ConnectModal: iOS scan started: $success');

        if (!success) {
          // If scan failed, it might be due to permissions
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Failed to start scan. Please check Bluetooth permissions.',
                ),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 3),
              ),
            );
          }
        }
      } catch (e) {
        print('ConnectModal: Error starting iOS scan: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error starting scan: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _stopIOSScan() async {
    if (Platform.isIOS) {
      print('ConnectModal: Stopping iOS scan...');
      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );
      await iosProvider.stopScan();
      print('ConnectModal: iOS scan stopped');
    }
  }

  Future<void> _requestIOSBluetoothPermission() async {
    if (Platform.isIOS) {
      try {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );

        // First check if we already have permissions
        final hasPermissions = await iosProvider.checkPermissionsOnly();
        if (hasPermissions) {
          // Start scanning if we already have permissions
          _startIOSScan();
          return;
        }

        // Request permissions
        final success = await iosProvider.nexRingService
            .requestBluetoothPermission();
        if (success) {
          // Start scanning after permission is granted
          _startIOSScan();
        } else {
          // Clear permission cache if request failed
          await iosProvider.clearPermissionCache();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Bluetooth permissions are required to scan for devices. Please grant permissions in Settings.',
                ),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 4),
              ),
            );
          }
        }
      } catch (e) {
        print('ConnectModal: Error requesting iOS permissions: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error requesting permissions: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _connectToIOSDevice(NexRingDevice device) async {
    if (Platform.isIOS) {
      print(
        'iOS: Attempting to connect to device: ${device.name} (${device.id})',
      );

      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );
      final success = await iosProvider.nexRingService.connect(device.id);
      print('iOS: Connect result: $success');

      if (success) {
        // Update connection info in provider
        iosProvider.updateConnectionInfo(device.id, device.name);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Connecting to ${device.name}...'),
            backgroundColor: const Color(0xFF4ECDC4),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );

        // Wait for connection to stabilize, then bind automatically
        Future.delayed(const Duration(seconds: 3), () async {
          print(
            'iOS: Checking connection state after delay: ${iosProvider.isConnected}',
          );
          if (iosProvider.isConnected) {
            print('iOS: Attempting to bind device');
            final bindSuccess = await iosProvider.bindDevice();
            print('iOS: Bind result: $bindSuccess');
            if (bindSuccess && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '${device.name} connected and bound successfully',
                  ),
                  backgroundColor: const Color(0xFF4ECDC4),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            }
          } else {
            print('iOS: Device not connected after delay, skipping bind');
          }
        });
      }
    }
  }

  Future<void> _disconnectIOSDevice() async {
    if (Platform.isIOS) {
      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );
      final success = await iosProvider.disconnect();
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Device disconnected'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _closeModal() async {
    // Stop scanning when modal closes
    if (Platform.isIOS) {
      _stopIOSScan();
    } else {
      Provider.of<BluetoothProvider>(context, listen: false).stopScan();
    }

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
                      height: MediaQuery.of(context).size.height * 0.7,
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
                            child: Platform.isIOS
                                ? _buildIOSContent()
                                : Consumer<BluetoothProvider>(
                                    builder:
                                        (context, bluetoothProvider, child) {
                                          return _buildAndroidContent(
                                            bluetoothProvider,
                                          );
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

  Widget _buildIOSContent() {
    return Consumer<IOSConnectionProvider>(
      builder: (context, iosProvider, child) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  // Bluetooth status indicator
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: iosProvider.isInitialized
                          ? const Color(0xFF4ECDC4).withOpacity(0.2)
                          : Colors.grey.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: iosProvider.isInitialized
                            ? const Color(0xFF4ECDC4)
                            : Colors.grey,
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      Icons.bluetooth,
                      color: iosProvider.isInitialized
                          ? const Color(0xFF4ECDC4)
                          : Colors.grey,
                      size: 20,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Connect Ring (iOS)',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  // Close button on the right
                  IconButton(
                    onPressed: _closeModal,
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // iOS Device list
              Expanded(child: _buildIOSDeviceList()),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAndroidContent(BluetoothProvider bluetoothProvider) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              // Bluetooth status indicator
              Consumer<BluetoothProvider>(
                builder: (context, bluetoothProvider, child) {
                  return Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color:
                          bluetoothProvider.bluetoothState == BluetoothState.on
                          ? const Color(0xFF4ECDC4).withOpacity(0.2)
                          : Colors.grey.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color:
                            bluetoothProvider.bluetoothState ==
                                BluetoothState.on
                            ? const Color(0xFF4ECDC4)
                            : Colors.grey,
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      Icons.bluetooth,
                      color:
                          bluetoothProvider.bluetoothState == BluetoothState.on
                          ? const Color(0xFF4ECDC4)
                          : Colors.grey,
                      size: 20,
                    ),
                  );
                },
              ),
              const Expanded(
                child: Text(
                  'Connect Ring',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              // Close button on the right
              IconButton(
                onPressed: _closeModal,
                icon: const Icon(Icons.close, color: Colors.white, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Device list
          Expanded(child: _buildDeviceList(bluetoothProvider)),
        ],
      ),
    );
  }

  Widget _buildIOSDeviceList() {
    return Consumer<IOSConnectionProvider>(
      builder: (context, iosProvider, child) {
        if (!iosProvider.isInitialized) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.grey.withOpacity(0.3),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.bluetooth_disabled,
                    size: 40,
                    color: Colors.grey.withOpacity(0.3),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Bluetooth Permission Required',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Bluetooth permissions are required to scan for devices',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 14),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _requestIOSBluetoothPermission,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4ECDC4),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text('Grant Permission'),
                ),
              ],
            ),
          );
        }

        if (iosProvider.discoveredDevices.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF4ECDC4).withOpacity(0.3),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.bluetooth_searching,
                    size: 40,
                    color: Colors.white.withOpacity(0.3),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  iosProvider.isScanning
                      ? 'Searching for devices...'
                      : 'No devices found',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  iosProvider.isScanning
                      ? 'Make sure your LinkHealth ring is nearby and turned on'
                      : 'Tap the scan button to start searching',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.5),
                    fontSize: 14,
                  ),
                ),
                if (!iosProvider.isScanning) ...[
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _startIOSScan,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4ECDC4),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Start Scan'),
                  ),
                ],
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Found ${iosProvider.discoveredDevices.length} device(s)',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: iosProvider.discoveredDevices.length,
                itemBuilder: (context, index) {
                  final device = iosProvider.discoveredDevices[index];

                  return _buildIOSDeviceTile(device);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildIOSDeviceTile(NexRingDevice device) {
    return Consumer<IOSConnectionProvider>(
      builder: (context, iosProvider, child) {
        final isConnected =
            iosProvider.isConnected &&
            (iosProvider.connectionState == 'connected' ||
                iosProvider.connectionState == 'ready');
        final isConnecting = iosProvider.connectionState == 'connecting';

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isConnected
                  ? const Color(0xFF4ECDC4)
                  : Colors.white.withOpacity(0.1),
              width: isConnected ? 2 : 1,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            title: Text(
              device.name,
              style: TextStyle(
                color: isConnected ? const Color(0xFF4ECDC4) : Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      'Signal: ${_getSignalStrengthIndicator(device.rssi)}',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'RSSI: ${device.rssi}',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                // Show NexRing device information if available
                if (device.batteryLevel != null ||
                    device.color != null ||
                    device.size != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (device.batteryLevel != null) ...[
                        Icon(
                          Icons.battery_full,
                          size: 10,
                          color: Colors.white.withOpacity(0.7),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${device.batteryLevel}%',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.7),
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (device.color != null) ...[
                        Icon(
                          Icons.palette,
                          size: 10,
                          color: Colors.white.withOpacity(0.7),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'C:${device.color}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.7),
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (device.size != null) ...[
                        Icon(
                          Icons.straighten,
                          size: 10,
                          color: Colors.white.withOpacity(0.7),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'S:${device.size}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.7),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                if (isConnected) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Connected',
                    style: const TextStyle(
                      color: Color(0xFF4ECDC4),
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
            trailing: _buildIOSActionButton(device, isConnected, isConnecting),
          ),
        );
      },
    );
  }

  Widget _buildIOSActionButton(
    NexRingDevice device,
    bool isConnected,
    bool isConnecting,
  ) {
    if (isConnecting) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
        ),
      );
    }

    if (isConnected) {
      return ElevatedButton(
        onPressed: _disconnectIOSDevice,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red.withOpacity(0.2),
          foregroundColor: Colors.red,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          minimumSize: const Size(60, 32),
        ),
        child: const Text('Disconnect', style: TextStyle(fontSize: 12)),
      );
    }

    return ElevatedButton(
      onPressed: device.isConnectable
          ? () => _connectToIOSDevice(device)
          : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: device.isConnectable
            ? const Color(0xFF4ECDC4)
            : Colors.grey.withOpacity(0.3),
        foregroundColor: device.isConnectable ? Colors.white : Colors.grey,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        minimumSize: const Size(60, 32),
      ),
      child: Text(
        device.isConnectable ? 'Connect' : 'Unavailable',
        style: const TextStyle(fontSize: 12),
      ),
    );
  }

  String _getSignalStrengthIndicator(int rssi) {
    if (rssi >= -50) return '●●●●●';
    if (rssi >= -60) return '●●●●○';
    if (rssi >= -70) return '●●●○○';
    if (rssi >= -80) return '●●○○○';
    return '●○○○○';
  }

  Widget _buildDeviceList(BluetoothProvider bluetoothProvider) {
    if (bluetoothProvider.discoveredDevices.isEmpty) {
      return _buildEmptyState(bluetoothProvider);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Found ${bluetoothProvider.discoveredDevices.length} device(s)',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: bluetoothProvider.discoveredDevices.length,
            itemBuilder: (context, index) {
              final device = bluetoothProvider.discoveredDevices[index];
              return _buildDeviceTile(bluetoothProvider, device);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BluetoothProvider bluetoothProvider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF4ECDC4).withOpacity(0.3),
                width: 2,
              ),
            ),
            child: Icon(
              Icons.bluetooth_searching,
              size: 40,
              color: Colors.white.withOpacity(0.3),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            bluetoothProvider.isScanning
                ? 'Searching for devices...'
                : bluetoothProvider.bluetoothState ==
                      BluetoothState.unauthorized
                ? 'Permission Required'
                : 'No devices found',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            bluetoothProvider.isScanning
                ? 'Make sure your LinkHealth ring is nearby and turned on'
                : bluetoothProvider.bluetoothState ==
                      BluetoothState.unauthorized
                ? 'Bluetooth permissions are required to scan for devices'
                : 'Tap the scan button to start searching',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.5),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceTile(
    BluetoothProvider bluetoothProvider,
    BluetoothDevice device,
  ) {
    final isConnected = bluetoothProvider.isConnectedDevice(device);
    final isConnecting =
        bluetoothProvider.isConnecting &&
        bluetoothProvider.connectedDeviceId == device.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isConnected
              ? const Color(0xFF4ECDC4)
              : Colors.white.withOpacity(0.1),
          width: isConnected ? 2 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text(
          device.name,
          style: TextStyle(
            color: isConnected ? const Color(0xFF4ECDC4) : Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  'Signal: ${bluetoothProvider.getSignalStrengthIndicator(device.rssi)}',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'RSSI: ${device.rssi}',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            // Show NexRing device information if available
            if (device.batteryLevel != null ||
                device.color != null ||
                device.size != null) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  if (device.batteryLevel != null) ...[
                    Icon(
                      Icons.battery_full,
                      size: 10,
                      color: Colors.white.withOpacity(0.7),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${device.batteryLevel}%',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (device.color != null) ...[
                    Icon(
                      Icons.palette,
                      size: 10,
                      color: Colors.white.withOpacity(0.7),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'C:${device.color}',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (device.size != null) ...[
                    Icon(
                      Icons.straighten,
                      size: 10,
                      color: Colors.white.withOpacity(0.7),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'S:${device.size}',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (isConnected) ...[
              const SizedBox(height: 2),
              Text(
                'Connected • ${bluetoothProvider.connectedDeviceBattery}%',
                style: const TextStyle(
                  color: Color(0xFF4ECDC4),
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
        trailing: _buildActionButton(
          bluetoothProvider,
          device,
          isConnected,
          isConnecting,
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BluetoothProvider bluetoothProvider,
    BluetoothDevice device,
    bool isConnected,
    bool isConnecting,
  ) {
    if (isConnecting) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
        ),
      );
    }

    if (isConnected) {
      return ElevatedButton(
        onPressed: () => _showDisconnectDialog(bluetoothProvider, device),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red.withOpacity(0.2),
          foregroundColor: Colors.red,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          minimumSize: const Size(60, 32),
        ),
        child: const Text('Disconnect', style: TextStyle(fontSize: 12)),
      );
    }

    return ElevatedButton(
      onPressed: device.isConnectable
          ? () => _connectToDevice(bluetoothProvider, device)
          : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: device.isConnectable
            ? const Color(0xFF4ECDC4)
            : Colors.grey.withOpacity(0.3),
        foregroundColor: device.isConnectable ? Colors.white : Colors.grey,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        minimumSize: const Size(60, 32),
      ),
      child: Text(
        device.isConnectable ? 'Connect' : 'Unavailable',
        style: const TextStyle(fontSize: 12),
      ),
    );
  }

  void _connectToDevice(
    BluetoothProvider bluetoothProvider,
    BluetoothDevice device,
  ) async {
    final success = await bluetoothProvider.connectToDevice(device);

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connected to ${device.name}'),
          backgroundColor: const Color(0xFF4ECDC4),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );

      // Close modal after successful connection
      Future.delayed(const Duration(seconds: 1), () {
        if (mounted) {
          _closeModal();
        }
      });
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to connect to ${device.name}'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  void _showDisconnectDialog(
    BluetoothProvider bluetoothProvider,
    BluetoothDevice device,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Disconnect Device',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Are you sure you want to disconnect from ${device.name}?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              bluetoothProvider.disconnect();
            },
            child: const Text(
              'Disconnect',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}
