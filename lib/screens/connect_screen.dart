import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bluetooth_provider.dart';
import '../services/bluetooth_service.dart';
import '../widgets/binding_status_widget.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  @override
  void initState() {
    super.initState();
    // Start scanning when screen loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BluetoothProvider>().startScan();
    });
  }

  @override
  void dispose() {
    // Stop scanning when leaving screen
    context.read<BluetoothProvider>().stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Connect Ring',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          Consumer<BluetoothProvider>(
            builder: (context, bluetoothProvider, child) {
              return IconButton(
                icon: Icon(
                  bluetoothProvider.isScanning ? Icons.stop : Icons.refresh,
                  color: Colors.white,
                ),
                onPressed: () {
                  if (bluetoothProvider.isScanning) {
                    bluetoothProvider.stopScan();
                  } else {
                    bluetoothProvider.startScan();
                  }
                },
              );
            },
          ),
        ],
      ),
      body: Consumer<BluetoothProvider>(
        builder: (context, bluetoothProvider, child) {
          return Column(
            children: [
              _buildHeader(bluetoothProvider),
              // Show binding status when connected
              if (bluetoothProvider.isConnected) const BindingStatusWidget(),
              Expanded(child: _buildDeviceList(bluetoothProvider)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(BluetoothProvider bluetoothProvider) {
    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Bluetooth status
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: _getBluetoothStatusColor(bluetoothProvider.bluetoothState),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _getBluetoothStatusIcon(bluetoothProvider.bluetoothState),
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  bluetoothProvider.getBluetoothStateText(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Scanning status
          if (bluetoothProvider.isScanning) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFF4ECDC4),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Scanning for devices...',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ] else ...[
            Text(
              'Found ${bluetoothProvider.discoveredDevices.length} device(s)',
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }

  Widget _buildDeviceList(BluetoothProvider bluetoothProvider) {
    if (bluetoothProvider.discoveredDevices.isEmpty) {
      return _buildEmptyState(bluetoothProvider);
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: bluetoothProvider.discoveredDevices.length,
      itemBuilder: (context, index) {
        final device = bluetoothProvider.discoveredDevices[index];
        return _buildDeviceTile(bluetoothProvider, device);
      },
    );
  }

  Widget _buildEmptyState(BluetoothProvider bluetoothProvider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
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
              size: 60,
              color: Colors.white.withOpacity(0.3),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            bluetoothProvider.isScanning
                ? 'Searching for devices...'
                : bluetoothProvider.bluetoothState ==
                      BluetoothState.unauthorized
                ? 'Permission Required'
                : 'No devices found',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            bluetoothProvider.isScanning
                ? 'Make sure your LinkHealth ring is nearby and turned on'
                : bluetoothProvider.bluetoothState ==
                      BluetoothState.unauthorized
                ? 'Bluetooth permissions are required to scan for devices'
                : 'Tap the refresh button to start scanning',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.5),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 32),
          if (!bluetoothProvider.isScanning) ...[
            if (bluetoothProvider.bluetoothState == BluetoothState.unauthorized)
              Column(
                children: [
                  ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        final success = await bluetoothProvider
                            .checkAndRequestPermissions();
                        if (!success) {
                          // Clear permission cache if request failed
                          await bluetoothProvider.clearPermissionCache();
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
                        print(
                          'ConnectScreen: Error requesting permissions: $e',
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Error requesting permissions: $e'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.security),
                    label: const Text('Grant Permissions'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bluetooth permissions are required to scan for devices',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              )
            else
              ElevatedButton.icon(
                onPressed: () => bluetoothProvider.startScan(),
                icon: const Icon(Icons.refresh),
                label: const Text('Start Scan'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4ECDC4),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
              ),
          ],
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
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isConnected
              ? const Color(0xFF4ECDC4)
              : Colors.white.withOpacity(0.1),
          width: isConnected ? 2 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),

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
    // Show connection progress dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _ConnectionProgressDialog(
        bluetoothProvider: bluetoothProvider,
        device: device,
        onConnectionComplete: (success) {
          Navigator.of(dialogContext).pop();
          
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

            // Navigate back to dashboard after successful connection
            Future.delayed(const Duration(seconds: 1), () {
              if (mounted) {
                Navigator.of(context).pop();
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
        },
      ),
    );

    // Start the connection process
    await bluetoothProvider.connectToDevice(device);
  }

  void _showDisconnectDialog(
    BluetoothProvider bluetoothProvider,
    BluetoothDevice device,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2A2A3E),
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
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              final success = await bluetoothProvider.disconnect();
              if (success && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Disconnected from ${device.name}'),
                    backgroundColor: Colors.orange,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
  }

  Color _getBluetoothStatusColor(BluetoothState state) {
    switch (state) {
      case BluetoothState.on:
        return const Color(0xFF4ECDC4);
      case BluetoothState.unauthorized:
        return Colors.orange;
      case BluetoothState.off:
      case BluetoothState.unavailable:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getBluetoothStatusIcon(BluetoothState state) {
    switch (state) {
      case BluetoothState.on:
        return Icons.bluetooth;
      case BluetoothState.unauthorized:
        return Icons.bluetooth_disabled;
      case BluetoothState.off:
      case BluetoothState.unavailable:
        return Icons.bluetooth_disabled;
      default:
        return Icons.bluetooth_searching;
    }
  }
}

class _ConnectionProgressDialog extends StatefulWidget {
  final BluetoothProvider bluetoothProvider;
  final BluetoothDevice device;
  final Function(bool success) onConnectionComplete;

  const _ConnectionProgressDialog({
    required this.bluetoothProvider,
    required this.device,
    required this.onConnectionComplete,
  });

  @override
  State<_ConnectionProgressDialog> createState() => _ConnectionProgressDialogState();
}

class _ConnectionProgressDialogState extends State<_ConnectionProgressDialog> {
  ConnectionProgress? _currentProgress;
  String? _error;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _listenToProgress();
  }

  void _listenToProgress() {
    widget.bluetoothProvider.connectionProgressStream.listen((progress) {
      if (mounted) {
        setState(() {
          _currentProgress = progress;
          _error = progress.errorMessage;
        });

        // Check if connection completed
        if (progress.state == DetailedConnectionState.connected && !_completed) {
          _completed = true;
          Future.delayed(const Duration(seconds: 1), () {
            if (mounted) {
              widget.onConnectionComplete(true);
            }
          });
        } else if (progress.state == DetailedConnectionState.failed && !_completed) {
          _completed = true;
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) {
              widget.onConnectionComplete(false);
            }
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF2A2A3E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                Icon(
                  Icons.bluetooth_connected,
                  color: const Color(0xFF4ECDC4),
                  size: 32,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Connecting to Ring',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        widget.device.name,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.7),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_currentProgress?.canCancel == true && !_completed)
                  IconButton(
                    onPressed: () async {
                      await widget.bluetoothProvider.cancelConnection();
                      widget.onConnectionComplete(false);
                    },
                    icon: const Icon(Icons.close),
                    color: Colors.white.withOpacity(0.7),
                  ),
              ],
            ),
            const SizedBox(height: 32),

            // Progress Stepper
            if (_currentProgress != null) ...[
              _buildProgressStepper(_currentProgress!),
              const SizedBox(height: 24),
            ],

            // Current Step Info
            if (_currentProgress != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (_currentProgress!.state == DetailedConnectionState.failed)
                          const Icon(Icons.error, color: Colors.red, size: 20)
                        else if (_currentProgress!.state == DetailedConnectionState.connected)
                          const Icon(Icons.check_circle, color: Colors.green, size: 20)
                        else
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _currentProgress!.stepName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _currentProgress!.description,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 14,
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Progress Bar
              LinearProgressIndicator(
                value: _currentProgress!.progress,
                backgroundColor: Colors.white.withOpacity(0.1),
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
              ),
              const SizedBox(height: 8),
              Text(
                'Step ${_currentProgress!.currentStep} of ${_currentProgress!.totalSteps}',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 12,
                ),
              ),
            ],

            // Retry button for failed connections
            if (_currentProgress?.canRetry == true && _error != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  setState(() {
                    _error = null;
                    _completed = false;
                  });
                  await widget.bluetoothProvider.connectToDevice(widget.device);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4ECDC4),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Retry Connection'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgressStepper(ConnectionProgress progress) {
    final steps = [
      'Connecting',
      'Authenticating', 
      'Discovering Services',
      'Registering Ring',
      'Syncing Time',
      'Setup Complete',
    ];

    return Column(
      children: steps.asMap().entries.map((entry) {
        final index = entry.key;
        final stepName = entry.value;
        final isActive = progress.currentStep - 1 == index;
        final isCompleted = progress.currentStep - 1 > index;
        final isFailed = progress.state == DetailedConnectionState.failed && isActive;

        return Row(
          children: [
            // Step indicator
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isFailed
                    ? Colors.red
                    : isCompleted
                        ? const Color(0xFF4ECDC4)
                        : isActive
                            ? const Color(0xFF4ECDC4).withOpacity(0.3)
                            : Colors.white.withOpacity(0.1),
                border: Border.all(
                  color: isFailed
                      ? Colors.red
                      : isCompleted || isActive
                          ? const Color(0xFF4ECDC4)
                          : Colors.white.withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: Icon(
                isFailed
                    ? Icons.close
                    : isCompleted
                        ? Icons.check
                        : isActive
                            ? Icons.radio_button_unchecked
                            : Icons.radio_button_unchecked,
                size: 12,
                color: isFailed
                    ? Colors.white
                    : isCompleted
                        ? Colors.white
                        : isActive
                            ? const Color(0xFF4ECDC4)
                            : Colors.white.withOpacity(0.3),
              ),
            ),
            const SizedBox(width: 12),
            
            // Step name
            Expanded(
              child: Text(
                stepName,
                style: TextStyle(
                  color: isFailed
                      ? Colors.red
                      : isCompleted || isActive
                          ? Colors.white
                          : Colors.white.withOpacity(0.5),
                  fontSize: 14,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            
            // Connecting line (except for last step)
            if (index < steps.length - 1)
              Container(
                width: 2,
                height: 20,
                color: isCompleted
                    ? const Color(0xFF4ECDC4)
                    : Colors.white.withOpacity(0.1),
              ),
          ],
        );
      }).toList(),
    );
  }
}
