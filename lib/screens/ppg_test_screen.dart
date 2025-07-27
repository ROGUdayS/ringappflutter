import 'package:flutter/material.dart';
import '../services/bluetooth_service.dart';

class PPGTestScreen extends StatefulWidget {
  const PPGTestScreen({super.key});

  @override
  State<PPGTestScreen> createState() => _PPGTestScreenState();
}

class _PPGTestScreenState extends State<PPGTestScreen> {
  final BluetoothService _bluetoothService = BluetoothService();
  bool _isPPGActive = false;
  bool _isLoading = false;
  Map<String, dynamic>? _lastPPGReading;
  List<Map<String, dynamic>> _ppgHistory = [];

  @override
  void initState() {
    super.initState();
    _setupPPGListener();
  }

  void _setupPPGListener() {
    _bluetoothService.ppgEventStream.listen((event) {
      print('PPG Event received: $event');
      setState(() {
        if (event['type'] == 'readings' && event['data'] != null) {
          _lastPPGReading = event['data'];
          _ppgHistory.add(event['data']);
          // Keep only last 10 readings
          if (_ppgHistory.length > 10) {
            _ppgHistory.removeAt(0);
          }
        } else if (event['type'] == 'started') {
          _isPPGActive = true;
        } else if (event['type'] == 'canceled') {
          _isPPGActive = false;
        } else if (event['type'] == 'error') {
          _isPPGActive = false;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'PPG Error: ${event['data']?['errorCode'] ?? 'Unknown error'}',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      });
    });
  }

  Future<void> _startPPGReadings({bool onlyHeartRate = false}) async {
    setState(() {
      _isLoading = true;
    });

    try {
      final success = await _bluetoothService.startPPGReadings(
        onlyHeartRate: onlyHeartRate,
      );

      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to start PPG readings'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _stopPPGReadings() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final success = await _bluetoothService.stopPPGReadings();

      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to stop PPG readings'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PPG Test Screen'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Text(
                      'PPG Status',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _buildStatusIndicator('Active', _isPPGActive),
                        _buildStatusIndicator('Loading', _isLoading),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Control Buttons
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Text(
                      'Controls',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _isLoading
                                ? null
                                : () => _startPPGReadings(onlyHeartRate: true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Start HR Only'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _isLoading
                                ? null
                                : () => _startPPGReadings(onlyHeartRate: false),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Start HR + SpO2'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _stopPPGReadings,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Stop PPG'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Latest Reading
            if (_lastPPGReading != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      Text(
                        'Latest Reading',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      _buildReadingDisplay(_lastPPGReading!),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // History
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      Text(
                        'History (Last 10)',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _ppgHistory.length,
                          itemBuilder: (context, index) {
                            final reading =
                                _ppgHistory[_ppgHistory.length - 1 - index];
                            return ListTile(
                              title: Text(
                                'Reading ${_ppgHistory.length - index}',
                              ),
                              subtitle: _buildReadingDisplay(
                                reading,
                                compact: true,
                              ),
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
        ),
      ),
    );
  }

  Widget _buildStatusIndicator(String label, bool isActive) {
    return Column(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive ? Colors.green : Colors.red,
          ),
        ),
        const SizedBox(height: 4),
        Text(label),
      ],
    );
  }

  Widget _buildReadingDisplay(
    Map<String, dynamic> reading, {
    bool compact = false,
  }) {
    final heartRate = reading['heartRate']?.toString() ?? 'N/A';
    final spo2 = reading['spo2']?.toString() ?? 'N/A';
    final hrv = reading['hrv']?.toString() ?? 'N/A';
    final state = reading['state']?.toString() ?? 'N/A';

    if (compact) {
      return Text(
        'HR: ${heartRate} | SpO2: ${spo2}% | HRV: ${hrv} | State: ${state}',
      );
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildMetricCard('Heart Rate', '$heartRate BPM', Colors.red),
            _buildMetricCard('SpO2', '$spo2%', Colors.blue),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildMetricCard('HRV', '$hrv ms', Colors.green),
            _buildMetricCard('State', state, Colors.orange),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricCard(String label, String value, Color color) {
    return Expanded(
      child: Card(
        color: color.withOpacity(0.1),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    // Stop PPG readings when leaving the screen
    _bluetoothService.stopPPGReadings();
    super.dispose();
  }
}
