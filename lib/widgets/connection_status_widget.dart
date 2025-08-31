import 'package:flutter/material.dart';
import '../providers/bluetooth_provider.dart';

class ConnectionStatusWidget extends StatelessWidget {
  final BluetoothProvider bluetoothProvider;

  const ConnectionStatusWidget({super.key, required this.bluetoothProvider});

  @override
  Widget build(BuildContext context) {
    final isConnected = bluetoothProvider.isConnected;
    final isConnecting = bluetoothProvider.isConnecting;
    final lastSync = bluetoothProvider.getTimeSinceLastSync();
    final connectionProgress = bluetoothProvider.currentConnectionProgress;

    // Connection status with progress
    if (isConnecting && connectionProgress != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  connectionProgress.stepName,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF4ECDC4),
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Step ${connectionProgress.currentStep} of ${connectionProgress.totalSteps}',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
        ],
      );
    }

    // Regular status
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isConnected ? 'Connected' : isConnecting ? 'Connecting...' : 'Not connected',
          style: TextStyle(
            fontSize: 14,
            color: isConnected ? Colors.green : isConnecting ? const Color(0xFF4ECDC4) : Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          isConnected
              ? 'Last synced: $lastSync'
              : isConnecting
                  ? 'Establishing connection...'
                  : 'Tap to connect',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
    );
  }
}