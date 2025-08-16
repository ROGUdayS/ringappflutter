import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/health_data.dart';

enum TimeFilter {
  oneHour,
  oneDay,
  oneWeek,
  oneMonth,
  threeMonths,
  sixMonths,
  oneYear,
}

class HealthChartWidget extends StatefulWidget {
  final List<dynamic> data;
  final String title;
  final String unit;
  final Color lineColor;
  final double minValue;
  final double maxValue;
  final String Function(DateTime) formatTimestamp;

  const HealthChartWidget({
    super.key,
    required this.data,
    required this.title,
    required this.unit,
    required this.lineColor,
    required this.minValue,
    required this.maxValue,
    required this.formatTimestamp,
  });

  @override
  State<HealthChartWidget> createState() => _HealthChartWidgetState();
}

class _HealthChartWidgetState extends State<HealthChartWidget> {
  TimeFilter _selectedFilter = TimeFilter.oneDay;
  List<FlSpot> _chartData = [];
  List<dynamic> _filteredData = []; // Store filtered data for tooltips

  @override
  void initState() {
    super.initState();
    _updateChartData();
  }

  @override
  void didUpdateWidget(HealthChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Always update chart data when widget updates (including when data changes)
    _updateChartData();
  }

  void _updateChartData() {
    final now = DateTime.now();
    final filteredData = _filterDataByTimeRange(now);
    final newChartData = _convertToChartData(filteredData);

    // Only update if data actually changed
    if (_hasDataChanged(newChartData)) {
      _filteredData = filteredData;
      _chartData = newChartData;
      setState(() {});
    }
  }

  bool _hasDataChanged(List<FlSpot> newData) {
    if (_chartData.length != newData.length) return true;

    // Check if any data points have changed
    for (int i = 0; i < _chartData.length && i < newData.length; i++) {
      if (_chartData[i].x != newData[i].x || _chartData[i].y != newData[i].y) {
        return true;
      }
    }

    return false;
  }

  List<dynamic> _filterDataByTimeRange(DateTime now) {
    final filteredData = <dynamic>[];

    for (final reading in widget.data) {
      final timestamp = reading.timestamp;
      final difference = now.difference(timestamp);

      bool shouldInclude = false;
      switch (_selectedFilter) {
        case TimeFilter.oneHour:
          shouldInclude = difference.inHours <= 1;
          break;
        case TimeFilter.oneDay:
          shouldInclude = difference.inDays <= 1;
          break;
        case TimeFilter.oneWeek:
          shouldInclude = difference.inDays <= 7;
          break;
        case TimeFilter.oneMonth:
          shouldInclude = difference.inDays <= 30;
          break;
        case TimeFilter.threeMonths:
          shouldInclude = difference.inDays <= 90;
          break;
        case TimeFilter.sixMonths:
          shouldInclude = difference.inDays <= 180;
          break;
        case TimeFilter.oneYear:
          shouldInclude = difference.inDays <= 365;
          break;
      }

      if (shouldInclude) {
        filteredData.add(reading);
      }
    }

    // Sort by timestamp
    filteredData.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return filteredData;
  }

  List<FlSpot> _convertToChartData(List<dynamic> data) {
    if (data.isEmpty) return [];

    final spots = <FlSpot>[];
    final now = DateTime.now();

    for (int i = 0; i < data.length; i++) {
      final reading = data[i];
      final timestamp = reading.timestamp;

      // Calculate x position based on time filter
      double x = 0;
      switch (_selectedFilter) {
        case TimeFilter.oneHour:
          x = timestamp
              .difference(now.subtract(const Duration(hours: 1)))
              .inMinutes
              .toDouble();
          break;
        case TimeFilter.oneDay:
          x = timestamp
              .difference(now.subtract(const Duration(days: 1)))
              .inHours
              .toDouble();
          break;
        case TimeFilter.oneWeek:
          x = timestamp
              .difference(now.subtract(const Duration(days: 7)))
              .inDays
              .toDouble();
          break;
        case TimeFilter.oneMonth:
          x = timestamp
              .difference(now.subtract(const Duration(days: 30)))
              .inDays
              .toDouble();
          break;
        case TimeFilter.threeMonths:
          x = timestamp
              .difference(now.subtract(const Duration(days: 90)))
              .inDays
              .toDouble();
          break;
        case TimeFilter.sixMonths:
          x = timestamp
              .difference(now.subtract(const Duration(days: 180)))
              .inDays
              .toDouble();
          break;
        case TimeFilter.oneYear:
          x = timestamp
              .difference(now.subtract(const Duration(days: 365)))
              .inDays
              .toDouble();
          break;
      }

      // Get y value based on reading type
      double y = 0;
      if (reading is HeartRateReading) {
        y = reading.heartRate.toDouble();
      } else if (reading is SpO2Reading) {
        y = reading.spo2.toDouble();
      } else if (reading is TemperatureReading) {
        y = reading.temperature;
      } else if (reading is BloodGlucoseReading) {
        y = reading.glucoseMgPerDl.toDouble();
      }

      // Only add valid data points
      if (x >= 0 && y > 0) {
        spots.add(FlSpot(x, y));
      }
    }

    return spots;
  }

  String _getFilterTitle(TimeFilter filter) {
    switch (filter) {
      case TimeFilter.oneHour:
        return '1H';
      case TimeFilter.oneDay:
        return '1D';
      case TimeFilter.oneWeek:
        return '1W';
      case TimeFilter.oneMonth:
        return '1M';
      case TimeFilter.threeMonths:
        return '3M';
      case TimeFilter.sixMonths:
        return '6M';
      case TimeFilter.oneYear:
        return '1Y';
    }
  }

  String _getTimeRangeTitle() {
    switch (_selectedFilter) {
      case TimeFilter.oneHour:
        return 'Last Hour';
      case TimeFilter.oneDay:
        return 'Last 24 Hours';
      case TimeFilter.oneWeek:
        return 'Last Week';
      case TimeFilter.oneMonth:
        return 'Last Month';
      case TimeFilter.threeMonths:
        return 'Last 3 Months';
      case TimeFilter.sixMonths:
        return 'Last 6 Months';
      case TimeFilter.oneYear:
        return 'Last Year';
    }
  }

  // Find the data point closest to the given x position
  dynamic _findDataPointAtX(double x) {
    if (_filteredData.isEmpty) return null;

    // Find the closest data point
    double minDistance = double.infinity;
    dynamic closestData = null;

    for (int i = 0; i < _chartData.length && i < _filteredData.length; i++) {
      final distance = (x - _chartData[i].x).abs();
      if (distance < minDistance) {
        minDistance = distance;
        closestData = _filteredData[i];
      }
    }

    return closestData;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filter buttons only
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: TimeFilter.values.map((filter) {
            final isSelected = _selectedFilter == filter;
            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedFilter = filter;
                  _updateChartData();
                });
              },
              child: Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF4ECDC4)
                      : const Color(0xFF2C2C3E),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _getFilterTitle(filter),
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.white70,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),

        // Chart container
        Container(
          height: 200,
          decoration: BoxDecoration(
            color: const Color(0xFF2C2C3E),
            borderRadius: BorderRadius.circular(8),
          ),
          child: _chartData.isEmpty
              ? Center(
                  child: Text(
                    'No data available for ${_getTimeRangeTitle()}',
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: LineChart(
                    LineChartData(
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval:
                            (widget.maxValue - widget.minValue) / 4,
                        getDrawingHorizontalLine: (value) {
                          return FlLine(
                            color: Colors.white.withOpacity(0.1),
                            strokeWidth: 1,
                          );
                        },
                      ),
                      titlesData: FlTitlesData(
                        show: true,
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            interval: _getXAxisInterval(),
                            getTitlesWidget: (value, meta) {
                              return Text(
                                _getXAxisLabel(value),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                ),
                              );
                            },
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: (widget.maxValue - widget.minValue) / 4,
                            getTitlesWidget: (value, meta) {
                              return Text(
                                '${value.toInt()}${widget.unit}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                ),
                              );
                            },
                            reservedSize: 40,
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      minX: 0,
                      maxX: _getMaxX(),
                      minY: widget.minValue,
                      maxY: widget.maxValue,
                      lineTouchData: LineTouchData(
                        enabled: true,
                        touchTooltipData: LineTouchTooltipData(
                          tooltipBorder: BorderSide(
                            color: const Color(0xFF4ECDC4),
                          ),
                          tooltipRoundedRadius: 8,
                          tooltipPadding: const EdgeInsets.all(8),
                          tooltipMargin: 8,
                          getTooltipItems: (List<LineBarSpot> touchedBarSpots) {
                            return touchedBarSpots.map((barSpot) {
                              final dataPoint = _findDataPointAtX(barSpot.x);
                              if (dataPoint == null) return null;

                              String value = '';
                              if (dataPoint is HeartRateReading) {
                                value = '${dataPoint.heartRate} BPM';
                              } else if (dataPoint is SpO2Reading) {
                                value = '${dataPoint.spo2}%';
                              } else if (dataPoint is TemperatureReading) {
                                value =
                                    '${dataPoint.temperature.toStringAsFixed(1)}°C';
                              } else if (dataPoint is BloodGlucoseReading) {
                                value = '${dataPoint.glucoseMgPerDl} mg/dL';
                              }

                              return LineTooltipItem(
                                '${widget.formatTimestamp(dataPoint.timestamp)}\n$value',
                                const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: _chartData,
                          isCurved: true,
                          gradient: LinearGradient(
                            colors: [
                              widget.lineColor.withOpacity(0.8),
                              widget.lineColor.withOpacity(0.3),
                            ],
                          ),
                          barWidth: 2,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (spot, percent, barData, index) {
                              return FlDotCirclePainter(
                                radius: 4,
                                color: widget.lineColor,
                                strokeWidth: 2,
                                strokeColor: Colors.white,
                              );
                            },
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              colors: [
                                widget.lineColor.withOpacity(0.3),
                                widget.lineColor.withOpacity(0.1),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  double _getMaxX() {
    switch (_selectedFilter) {
      case TimeFilter.oneHour:
        return 60; // 60 minutes
      case TimeFilter.oneDay:
        return 24; // 24 hours
      case TimeFilter.oneWeek:
        return 7; // 7 days
      case TimeFilter.oneMonth:
        return 30; // 30 days
      case TimeFilter.threeMonths:
        return 90; // 90 days
      case TimeFilter.sixMonths:
        return 180; // 180 days
      case TimeFilter.oneYear:
        return 365; // 365 days
    }
  }

  double _getXAxisInterval() {
    switch (_selectedFilter) {
      case TimeFilter.oneHour:
        return 15; // Every 15 minutes
      case TimeFilter.oneDay:
        return 6; // Every 6 hours
      case TimeFilter.oneWeek:
        return 1; // Every day
      case TimeFilter.oneMonth:
        return 5; // Every 5 days
      case TimeFilter.threeMonths:
        return 15; // Every 15 days
      case TimeFilter.sixMonths:
        return 30; // Every 30 days
      case TimeFilter.oneYear:
        return 60; // Every 60 days
    }
  }

  String _getXAxisLabel(double value) {
    switch (_selectedFilter) {
      case TimeFilter.oneHour:
        return '${value.toInt()}m';
      case TimeFilter.oneDay:
        return '${value.toInt()}h';
      case TimeFilter.oneWeek:
        return '${value.toInt()}d';
      case TimeFilter.oneMonth:
        return '${value.toInt()}d';
      case TimeFilter.threeMonths:
        return '${value.toInt()}d';
      case TimeFilter.sixMonths:
        return '${value.toInt()}d';
      case TimeFilter.oneYear:
        return '${value.toInt()}d';
    }
  }
}
