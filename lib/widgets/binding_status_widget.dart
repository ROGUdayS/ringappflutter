import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bluetooth_provider.dart';

class BindingStatusWidget extends StatelessWidget {
  const BindingStatusWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<BluetoothProvider>(
      builder: (context, bluetoothProvider, child) {
        if (!bluetoothProvider.isConnected) {
          return const SizedBox.shrink();
        }

        return Card(
          margin: const EdgeInsets.all(8.0),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      bluetoothProvider.isDeviceBound
                          ? Icons.link
                          : Icons.link_off,
                      color: bluetoothProvider.isDeviceBound
                          ? Colors.green
                          : Colors.orange,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Device Binding',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  bluetoothProvider.isDeviceBound
                      ? 'Device is bound and will maintain connection when app is closed'
                      : 'Device is not bound. Binding is required for persistent connection.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: bluetoothProvider.isDeviceBound
                            ? null
                            : () async {
                                await bluetoothProvider.bindNewDevice();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Binding device...'),
                                    ),
                                  );
                                }
                              },
                        icon: const Icon(Icons.link),
                        label: const Text('Bind Device'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: bluetoothProvider.isDeviceBound
                            ? () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Unbind Device'),
                                    content: const Text(
                                      'Are you sure you want to unbind this device? '
                                      'This will remove the persistent connection.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(true),
                                        child: const Text('Unbind'),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirmed == true && context.mounted) {
                                  await bluetoothProvider.unbindDevice();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Device unbound'),
                                      ),
                                    );
                                  }
                                }
                              }
                            : null,
                        icon: const Icon(Icons.link_off),
                        label: const Text('Unbind Device'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                if (bluetoothProvider.boundDeviceId != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Bound Device: ${bluetoothProvider.boundDeviceId}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
