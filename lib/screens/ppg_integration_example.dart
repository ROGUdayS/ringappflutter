import 'package:flutter/material.dart';
import '../services/bluetooth_service.dart';

/// Example showing how to integrate PPG functionality into an existing screen
/// This demonstrates how to add PPG monitoring to any screen in your app
class PPGIntegrationExample extends StatefulWidget {
  const PPGIntegrationExample({super.key});

  @override
  State<PPGIntegrationExample> createState() => _PPGIntegrationExampleState();
}

class _PPGIntegrationExampleState extends State<PPGIntegrationExample> {
  final BluetoothService _bluetoothService = BluetoothService();

  // PPG state variables
  bool _isPPGActive = false;
  Map<String, dynamic>? _currentReading;
  List<Map<String, dynamic>> _readings = [];

  // UI state variables
  bool _showPPGWidget = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _setupPPGListener();
  }

  void _setupPPGListener() {
    // Listen to PPG events
    _bluetoothService.ppgEventStream.listen((event) {
      if (!mounted) return;

      setState(() {
        switch (event['type']) {
          case 'started':
            _isPPGActive = true;
            break;
          case 'readings':
            _currentReading = event['data'];
            _readings.add(event['data']);
            // Keep only last 5 readings
            if (_readings.length > 5) {
              _readings.removeAt(0);
            }
            break;
          case 'canceled':
            _isPPGActive = false;
            break;
          case 'error':
            _isPPGActive = false;
            _showErrorSnackBar(
              'PPG Error: ${event['data']?['errorCode'] ?? 'Unknown error'}',
            );
            break;
        }
      });
    });
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _togglePPG() async {
    setState(() {
      _isLoading = true;
    });

    try {
      if (_isPPGActive) {
        await _bluetoothService.stopPPGReadings();
      } else {
        await _bluetoothService.startPPGReadings(onlyHeartRate: false);
      }
    } catch (e) {
      _showErrorSnackBar('Error: $e');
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
        title: const Text('PPG Integration Example'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          // PPG Toggle Button in App Bar
          IconButton(
            onPressed: _isLoading ? null : _togglePPG,
            icon: Icon(_isPPGActive ? Icons.stop : Icons.play_arrow),
            tooltip: _isPPGActive ? 'Stop PPG' : 'Start PPG',
          ),
        ],
      ),
      body: Column(
        children: [
          // Main Content Area
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Your existing content goes here
                  _buildMainContent(),

                  const SizedBox(height: 16),

                  // PPG Widget Toggle
                  _buildPPGWidgetToggle(),

                  // PPG Widget (conditionally shown)
                  if (_showPPGWidget) ...[
                    const SizedBox(height: 16),
                    _buildPPGWidget(),
                  ],
                ],
              ),
            ),
          ),

          // PPG Status Bar (always visible at bottom)
          _buildPPGStatusBar(),
        ],
      ),
    );
  }

  Widget _buildMainContent() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Text(
              'Your Main Content',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            const Text(
              'This is where your existing screen content would go. '
              'The PPG functionality is integrated as an additional feature '
              'that can be toggled on/off.',
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                // Your existing button functionality
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Main content button pressed')),
                );
              },
              child: const Text('Your Existing Button'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPPGWidgetToggle() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'PPG Monitoring',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Switch(
                  value: _showPPGWidget,
                  onChanged: (value) {
                    setState(() {
                      _showPPGWidget = value;
                    });
                  },
                ),
              ],
            ),
            if (_showPPGWidget) ...[
              const SizedBox(height: 8),
              Text(
                'PPG widget is now visible. Use the play/stop button in the app bar to control PPG readings.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPPGWidget() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  Icons.favorite,
                  color: _isPPGActive ? Colors.red : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  'PPG Monitor',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                if (_isLoading)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),

            const SizedBox(height: 16),

            if (_currentReading != null) ...[
              _buildCurrentReading(),
              const SizedBox(height: 16),
            ],

            _buildReadingsHistory(),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentReading() {
    final heartRate = _currentReading!['heartRate']?.toString() ?? 'N/A';
    final spo2 = _currentReading!['spo2']?.toString() ?? 'N/A';
    final hrv = _currentReading!['hrv']?.toString() ?? 'N/A';

    return Row(
      children: [
        Expanded(
          child: _buildMetricCard('Heart Rate', '$heartRate BPM', Colors.red),
        ),
        const SizedBox(width: 8),
        Expanded(child: _buildMetricCard('SpO2', '$spo2%', Colors.blue)),
        const SizedBox(width: 8),
        Expanded(child: _buildMetricCard('HRV', '$hrv ms', Colors.green)),
      ],
    );
  }

  Widget _buildReadingsHistory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recent Readings (${_readings.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (_readings.isEmpty)
          const Text('No readings yet', style: TextStyle(color: Colors.grey))
        else
          ...(_readings.reversed.map((reading) {
            final heartRate = reading['heartRate']?.toString() ?? 'N/A';
            final spo2 = reading['spo2']?.toString() ?? 'N/A';
            final timestamp = DateTime.fromMillisecondsSinceEpoch(
              reading['timestamp'] ?? 0,
            );

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.0),
              child: Row(
                children: [
                  Text(
                    '${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(width: 8),
                  Text('HR: $heartRate'),
                  const SizedBox(width: 8),
                  Text('SpO2: $spo2%'),
                ],
              ),
            );
          })),
      ],
    );
  }

  Widget _buildMetricCard(String label, String value, Color color) {
    return Card(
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
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPPGStatusBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: _isPPGActive
          ? Colors.green.withOpacity(0.1)
          : Colors.grey.withOpacity(0.1),
      child: Row(
        children: [
          Icon(
            _isPPGActive ? Icons.favorite : Icons.favorite_border,
            color: _isPPGActive ? Colors.red : Colors.grey,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            _isPPGActive ? 'PPG Active' : 'PPG Inactive',
            style: TextStyle(
              color: _isPPGActive ? Colors.green : Colors.grey,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          if (_currentReading != null)
            Text(
              'HR: ${_currentReading!['heartRate'] ?? 'N/A'}',
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    // Stop PPG readings when leaving the screen
    if (_isPPGActive) {
      _bluetoothService.stopPPGReadings();
    }
    super.dispose();
  }
}

/// Example of how to add PPG functionality to an existing widget
class PPGWidget extends StatefulWidget {
  final bool showHistory;
  final int maxHistoryItems;

  const PPGWidget({
    super.key,
    this.showHistory = true,
    this.maxHistoryItems = 5,
  });

  @override
  State<PPGWidget> createState() => _PPGWidgetState();
}

class _PPGWidgetState extends State<PPGWidget> {
  final BluetoothService _bluetoothService = BluetoothService();
  bool _isPPGActive = false;
  Map<String, dynamic>? _currentReading;
  List<Map<String, dynamic>> _readings = [];

  @override
  void initState() {
    super.initState();
    _setupPPGListener();
  }

  void _setupPPGListener() {
    _bluetoothService.ppgEventStream.listen((event) {
      if (!mounted) return;

      setState(() {
        switch (event['type']) {
          case 'started':
            _isPPGActive = true;
            break;
          case 'readings':
            _currentReading = event['data'];
            if (widget.showHistory) {
              _readings.add(event['data']);
              if (_readings.length > widget.maxHistoryItems) {
                _readings.removeAt(0);
              }
            }
            break;
          case 'canceled':
            _isPPGActive = false;
            break;
        }
      });
    });
  }

  Future<void> _togglePPG() async {
    if (_isPPGActive) {
      await _bluetoothService.stopPPGReadings();
    } else {
      await _bluetoothService.startPPGReadings(onlyHeartRate: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  Icons.favorite,
                  color: _isPPGActive ? Colors.red : Colors.grey,
                ),
                const SizedBox(width: 8),
                const Text('PPG Monitor'),
                const Spacer(),
                IconButton(
                  onPressed: _togglePPG,
                  icon: Icon(_isPPGActive ? Icons.stop : Icons.play_arrow),
                  tooltip: _isPPGActive ? 'Stop PPG' : 'Start PPG',
                ),
              ],
            ),

            if (_currentReading != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'HR: ${_currentReading!['heartRate'] ?? 'N/A'} BPM',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'SpO2: ${_currentReading!['spo2'] ?? 'N/A'}%',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ],

            if (widget.showHistory && _readings.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Recent Readings:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...(_readings.reversed.map((reading) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.0),
                  child: Text(
                    'HR: ${reading['heartRate'] ?? 'N/A'} | SpO2: ${reading['spo2'] ?? 'N/A'}%',
                    style: const TextStyle(fontSize: 12),
                  ),
                );
              })),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (_isPPGActive) {
      _bluetoothService.stopPPGReadings();
    }
    super.dispose();
  }
}
