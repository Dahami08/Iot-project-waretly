import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:firebase_database/firebase_database.dart';

class UsageStatsPage extends StatefulWidget {
  const UsageStatsPage({super.key});

  @override
  State<UsageStatsPage> createState() => _UsageStatsPageState();
}

class _UsageStatsPageState extends State<UsageStatsPage> {
  String _selectedTab = "Hourly";
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // data from Firebase
  List<FlSpot> _hourlyData = [];
  List<FlSpot> _dailyData = [];
  List<FlSpot> _recentData = [];
  List<Map<String, String>> _usageHistory = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFirebaseData();
  }

  void _loadFirebaseData() async {
    try {
      final snapshot = await _database.child('flowData').get();
      
      if (snapshot.exists && mounted) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        
        
        List<MapEntry<String, dynamic>> entries = data.entries.map((e) {
          return MapEntry(e.key, Map<String, dynamic>.from(e.value as Map));
        }).toList();
        
        
        entries.sort((a, b) => a.key.compareTo(b.key));
        
        
        Map<int, double> hourlyMap = {};
        Map<int, List<double>> hourlyLitersMap = {};
        Map<String, double> dailyMap = {};
        List<Map<String, String>> historyList = [];
        
        for (var entry in entries) {
          final timestamp = entry.key;
          final flowData = entry.value;
          
          // Extract date and time from 
          try {
            final parts = timestamp.split('_');
            if (parts.length == 2) {
              final datePart = parts[0];
              final timePart = parts[1].split('-');
              
              if (timePart.length >= 1) {
                final hour = int.parse(timePart[0]);
                final flowRate = (flowData['flowRate_LPM'] ?? 0.0).toDouble();
                final dailyLiters = (flowData['dailyLiters'] ?? 0.0).toDouble();
                
                // Hourly flow rate 
                hourlyMap[hour] = (hourlyMap[hour] ?? 0) + flowRate;
                
                // Track daily liters
                if (!hourlyLitersMap.containsKey(hour)) {
                  hourlyLitersMap[hour] = [];
                }
                hourlyLitersMap[hour]!.add(dailyLiters);
                
                // Daily consumption 
                dailyMap[datePart] = dailyLiters > (dailyMap[datePart] ?? 0) 
                    ? dailyLiters 
                    : (dailyMap[datePart] ?? 0);
              }
            }
          } catch (e) {
            print('Error parsing timestamp: $e');
          }
        }
        
        // Build hourly usage history 
        for (int hour = 0; hour < 24; hour++) {
          if (hourlyLitersMap.containsKey(hour) && hourlyLitersMap[hour]!.isNotEmpty) {
            final avgLiters = hourlyLitersMap[hour]!.reduce((a, b) => a + b) / hourlyLitersMap[hour]!.length;
            String status = 'Normal';
            if (hourlyMap[hour]! > 50) {
              status = 'High';
            } else if (hourlyMap[hour]! < 10) {
              status = 'Low';
            }
            
            historyList.add({
              "hour": "${hour.toString().padLeft(2, '0')}:00",
              "usage": "${avgLiters.toStringAsFixed(2)} L",
              "flowRate": "${hourlyMap[hour]!.toStringAsFixed(1)} L/min",
              "status": status,
            });
          }
        }
        
        // Convert 
        List<FlSpot> hourlySpots = [];
        for (int i = 0; i < 24; i++) {
          hourlySpots.add(FlSpot(i.toDouble(), hourlyMap[i] ?? 0));
        }
        
        // Convert daily map 
        List<MapEntry<String, double>> sortedDailyEntries = dailyMap.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        
        List<FlSpot> dailySpots = [];
        int dayIndex = 0;
        int maxDays = 7;
        int startIndex = sortedDailyEntries.length > maxDays 
            ? sortedDailyEntries.length - maxDays 
            : 0;
        
        for (int i = startIndex; i < sortedDailyEntries.length; i++) {
          dailySpots.add(FlSpot(dayIndex.toDouble(), sortedDailyEntries[i].value));
          dayIndex++;
        }
        
        // Get recent 30 data 
        List<FlSpot> recentSpots = [];
        int count = 0;
        for (var entry in entries.reversed) {
          if (count >= 30) break;
          final flowRate = (entry.value['flowRate_LPM'] ?? 0.0).toDouble();
          recentSpots.insert(0, FlSpot(count.toDouble(), flowRate));
          count++;
        }
        
        setState(() {
          _hourlyData = hourlySpots;
          _dailyData = dailySpots.isNotEmpty ? dailySpots : [FlSpot(0, 0)];
          _recentData = recentSpots.isNotEmpty ? recentSpots : [FlSpot(0, 0)];
          _usageHistory = historyList;
          _isLoading = false;
        });
      } else {
        setState(() {
          _hourlyData = [FlSpot(0, 0)];
          _dailyData = [FlSpot(0, 0)];
          _recentData = [FlSpot(0, 0)];
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading Firebase data: $e');
      setState(() {
        _hourlyData = [FlSpot(0, 0)];
        _dailyData = [FlSpot(0, 0)];
        _recentData = [FlSpot(0, 0)];
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1F3D),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Usage Statistics 💧",
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              setState(() => _isLoading = true);
              _loadFirebaseData();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: Colors.lightBlueAccent,
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildTabButtons(),
                  const SizedBox(height: 20),

                  // Chart Section
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(25),
                      color: Colors.white.withOpacity(0.1),
                      border: Border.all(color: Colors.white24, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.blue.withOpacity(0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          "$_selectedTab Water Usage",
                          style: const TextStyle(
                              fontSize: 18,
                              color: Colors.white,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 250,
                          child: LineChart(_buildLineChartData()),
                        ).animate().fadeIn(duration: 800.ms),
                      ],
                    ),
            ),

            const SizedBox(height: 30),

            // History Section
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(25),
                color: Colors.white.withOpacity(0.1),
                border: Border.all(color: Colors.white24),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Hourly Usage Summary 📊",
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18),
                  ),
                  const Divider(color: Colors.white24),
                  ...(_usageHistory.isEmpty
                      ? [
                          const ListTile(
                            leading: Icon(Icons.info_outline,
                                color: Colors.white70),
                            title: Text(
                              "No data available yet",
                              style: TextStyle(color: Colors.white70),
                            ),
                          )
                        ]
                      : _usageHistory.map(
                          (entry) => ListTile(
                            leading: const Icon(Icons.access_time_rounded,
                                color: Colors.lightBlueAccent),
                            title: Text(
                              entry["hour"]!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            subtitle: Text(
                              "Avg: ${entry["usage"]} | Flow: ${entry["flowRate"]}",
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: entry["status"] == "High"
                                    ? Colors.redAccent.withOpacity(0.2)
                                    : entry["status"] == "Low"
                                        ? Colors.orangeAccent.withOpacity(0.2)
                                        : Colors.lightGreenAccent.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: entry["status"] == "High"
                                      ? Colors.redAccent
                                      : entry["status"] == "Low"
                                          ? Colors.orangeAccent
                                          : Colors.lightGreenAccent,
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                entry["status"]!,
                                style: TextStyle(
                                    color: entry["status"] == "High"
                                        ? Colors.redAccent
                                        : entry["status"] == "Low"
                                            ? Colors.orangeAccent
                                            : Colors.lightGreenAccent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12),
                              ),
                            ),
                          ),
                        )),
                ],
              ),
            ).animate().fadeIn(duration: 900.ms),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButtons() {
    final List<String> tabs = ["Hourly", "Daily", "Recent"];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: tabs.map((tab) {
        final bool isSelected = _selectedTab == tab;
        return GestureDetector(
          onTap: () {
            setState(() => _selectedTab = tab);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 6),
            padding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? Colors.lightBlueAccent
                  : Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(25),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                          color: Colors.lightBlueAccent.withOpacity(0.5),
                          blurRadius: 10)
                    ]
                  : [],
            ),
            child: Text(
              tab,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white70,
                fontWeight:
                    isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 16,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  LineChartData _buildLineChartData() {
    List<FlSpot> selectedData;
    String xAxisLabel;
    String unit;
    
    switch (_selectedTab) {
      case "Daily":
        selectedData = _dailyData;
        xAxisLabel = "Last 7 Days";
        unit = "L";
        break;
      case "Recent":
        selectedData = _recentData;
        xAxisLabel = "Recent Readings";
        unit = "L/min";
        break;
      default:
        selectedData = _hourlyData;
        xAxisLabel = "Hour of Day";
        unit = "L/min";
    }

    if (selectedData.isEmpty) {
      selectedData = [FlSpot(0, 0)];
    }

    // Max and Min points
    FlSpot maxSpot = selectedData.reduce((a, b) => a.y > b.y ? a : b);
    FlSpot minSpot = selectedData.reduce((a, b) => a.y < b.y ? a : b);

    return LineChartData(
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        drawHorizontalLine: true,
        horizontalInterval: _selectedTab == "Daily" ? 50 : (_selectedTab == "Hourly" ? 20 : 10),
        getDrawingHorizontalLine: (value) => FlLine(
          color: Colors.white.withOpacity(0.1),
          strokeWidth: 1,
          dashArray: [5, 5],
        ),
      ),
      titlesData: FlTitlesData(
        rightTitles: AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        topTitles: AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        leftTitles: AxisTitles(
          axisNameWidget: Text(
            unit,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          axisNameSize: 20,
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 40,
            interval: _selectedTab == "Daily" ? 50 : (_selectedTab == "Hourly" ? 20 : 10),
            getTitlesWidget: (value, _) => Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                value.toInt().toString(),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          axisNameWidget: Text(
            xAxisLabel,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          axisNameSize: 24,
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 30,
            interval: _selectedTab == "Daily" ? 1 : (_selectedTab == "Hourly" ? 4 : 5),
            getTitlesWidget: (value, _) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _selectedTab == "Hourly" 
                    ? "${value.toInt()}h"
                    : _selectedTab == "Daily"
                        ? "D${(value.toInt() + 1)}"
                        : value.toInt().toString(),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
      borderData: FlBorderData(
        show: true,
        border: Border(
          bottom: BorderSide(color: Colors.white.withOpacity(0.3), width: 1),
          left: BorderSide(color: Colors.white.withOpacity(0.3), width: 1),
          right: BorderSide.none,
          top: BorderSide.none,
        ),
      ),
      minY: 0,
      maxY: maxSpot.y > 0 ? maxSpot.y * 1.2 : 100,
      lineBarsData: [
        LineChartBarData(
          spots: selectedData,
          isCurved: true,
          curveSmoothness: 0.35,
          gradient: const LinearGradient(
            colors: [Colors.cyanAccent, Colors.lightBlueAccent],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, percent, barData, index) {
              if (spot == maxSpot) {
                return FlDotCirclePainter(
                  radius: 5,
                  color: Colors.red,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              } else if (spot == minSpot && minSpot.y > 0) {
                return FlDotCirclePainter(
                  radius: 5,
                  color: Colors.orange,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              }
              return FlDotCirclePainter(
                radius: 2.5,
                color: Colors.white,
                strokeWidth: 0,
              );
            },
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [
                Colors.lightBlueAccent.withOpacity(0.3),
                Colors.lightBlueAccent.withOpacity(0.05),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ],
      lineTouchData: LineTouchData(
        enabled: true,
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (touchedSpot) => Colors.blueGrey.shade900,
          tooltipBorder: BorderSide(color: Colors.transparent),
          tooltipPadding: const EdgeInsets.all(10),
          tooltipMargin: 10,
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((touchedSpot) {
              String label;
              if (_selectedTab == "Hourly") {
                label = '\n${touchedSpot.x.toInt()}:00';
              } else if (_selectedTab == "Daily") {
                label = '\nDay ${touchedSpot.x.toInt() + 1}';
              } else {
                label = '\n#${touchedSpot.x.toInt()}';
              }
              
              return LineTooltipItem(
                '${touchedSpot.y.toStringAsFixed(1)} ${_selectedTab == "Daily" ? "L" : "L/min"}',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
                children: [
                  TextSpan(
                    text: label,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              );
            }).toList();
          },
        ),
        getTouchedSpotIndicator: (barData, spotIndexes) {
          return spotIndexes.map((spotIndex) {
            return TouchedSpotIndicatorData(
              FlLine(
                color: Colors.white.withOpacity(0.5),
                strokeWidth: 2,
                dashArray: [5, 5],
              ),
              FlDotData(
                getDotPainter: (spot, percent, barData, index) {
                  return FlDotCirclePainter(
                    radius: 6,
                    color: Colors.lightBlueAccent,
                    strokeWidth: 3,
                    strokeColor: Colors.white,
                  );
                },
              ),
            );
          }).toList();
        },
      ),
    );
  }
}
