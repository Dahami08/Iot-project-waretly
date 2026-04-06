import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:firebase_database/firebase_database.dart';
import 'usage_stats_page.dart';
import 'settings_page.dart';
import 'notification_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  double _flowRate = 0;
  double _totalConsumption = 0;
  double _litersPerSec = 0;
  double _dailyLimit = 500;
  double _currentDailyLiters = 0;
  DateTime? _vacationStart;
  DateTime? _vacationEnd;
  bool _vacationEnabled = false;
  bool _valveLocked = false; 
  final double _leakMinLpm = 0.1; 
  final double _leakMaxLpm = 1.5; 
  final Duration _leakMinDuration = const Duration(minutes: 2);
  DateTime? _leakStartTime;
  bool _leakAlerted = false;
  bool _leakDetectionEnabled = true;
  List<FlSpot> _usageData = [FlSpot(0, 0)];
  int _dataPointCounter = 0;
  bool _isWaterOn = true;
  bool _limitAlerted = false;
  bool _vacationAlerted = false;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  List<String> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    _listenToFlowData();
    _listenToValveStatus();
    _listenToDailyLimit();
    _listenToVacationMode();
  }

  // real-time valve status 
  void _listenToValveStatus() {
    _database.child('waterControl/status').onValue.listen((event) {
      if (event.snapshot.exists) {
        setState(() {
          _isWaterOn = (event.snapshot.value as int) == 1;
        });
      }
    }, onError: (error) {
      print('Error listening to valve status: $error');
    });
  }

  // Listen to daily limit 
  void _listenToDailyLimit() {
    _database.child('settings/dailyLimit').onValue.listen((event) {
      if (event.snapshot.exists && mounted) {
        setState(() {
          _dailyLimit = (event.snapshot.value as num).toDouble();
          _valveLocked = false;
          _limitAlerted = false;
        });
      }
    }, onError: (error) {
      print('Error listening to daily limit: $error');
    });
  }

  void _listenToVacationMode() {
    _database.child('settings/vacationMode').onValue.listen((event) {
      if (event.snapshot.exists && mounted) {
        try {
          final data = Map<String, dynamic>.from(event.snapshot.value as Map);
          setState(() {
            _vacationEnabled = data['enabled'] == true;
            final startMs = data['startDateTime'];
            final endMs = data['endDateTime'];
            if (startMs is int) {
              _vacationStart = DateTime.fromMillisecondsSinceEpoch(startMs);
            }
            if (endMs is int) {
              _vacationEnd = DateTime.fromMillisecondsSinceEpoch(endMs);
            }
          });
        } catch (e) {
          print('Error parsing vacation mode: $e');
        }
      }
    }, onError: (error) {
      print('Error listening to vacation mode: $error');
    });
  }

  Future<void> _saveVacationMode() async {
    try {
      await _database.child('settings/vacationMode').set({
        'enabled': _vacationEnabled,
        'startDateTime': _vacationStart?.millisecondsSinceEpoch,
        'endDateTime': _vacationEnd?.millisecondsSinceEpoch,
      });
    } catch (e) {
      print('Error saving vacation mode: $e');
    }
  }

  bool _isWithinVacationPeriod(DateTime now) {
    if (_vacationStart == null || _vacationEnd == null) {
      return false;
    }
    return now.isAfter(_vacationStart!) && now.isBefore(_vacationEnd!);
  }

  void _addNotification(String message) {
    setState(() {
      _notifications.insert(0, message);
      if (_notifications.length > 10) {
        _notifications.removeLast();
      }
    });
    _saveNotifications();
  }

  Future<void> _loadNotifications() async {
    try {
      final snapshot = await _database.child('notifications').get();
      if (snapshot.exists && mounted) {
        final data = List<String>.from(snapshot.value as List);
        setState(() {
          _notifications = data;
        });
      }
    } catch (e) {
      debugPrint('Failed to load notifications: $e');
    }
  }

  Future<void> _saveNotifications() async {
    try {
      await _database.child('notifications').set(_notifications);
    } catch (e) {
      debugPrint('Failed to save notifications: $e');
    }
  }

  Future<void> _clearNotifications() async {
    setState(() {
      _notifications.clear();
    });
    try {
      await _database.child('notifications').set([]);
    } catch (e) {
      debugPrint('Failed to clear notifications: $e');
    }
  }

  Future<void> _logValveEvent({
    required String type,
    String reason = '',
    String source = 'app',
  }) async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      await _database.child('waterControl/logs').push().set({
        'type': type,
        'ts': ts,
        'reason': reason,
        'source': source,
      });
    } catch (e) {
      debugPrint('Failed to log valve event: $e');
    }
  }

  // Listen to real-time flow 
  void _listenToFlowData() {
    _database.child('flowData').orderByKey().limitToLast(1).onValue.listen((event) {
      print('DEBUG: Firebase flowData event received');
      print('DEBUG: Data exists: ${event.snapshot.exists}');
      print('DEBUG: Raw value: ${event.snapshot.value}');
      
      if (event.snapshot.exists && event.snapshot.value != null) {
        try {
          final data = Map<String, dynamic>.from(event.snapshot.value as Map);
          print('DEBUG: Parsed data: $data');
          
          if (data.isNotEmpty) {
            final lastKey = data.keys.last;
            final lastData = Map<String, dynamic>.from(data[lastKey] as Map);
            print('DEBUG: Last data entry ($lastKey): $lastData');
            
            if (lastData.containsKey('totalLiters') && 
                lastData['totalLiters'] != null && 
                lastData['totalLiters'] != 0 &&
                lastData.containsKey('flowRate_LPM') && 
                lastData['flowRate_LPM'] != null) {
              
              if (mounted) {
                setState(() {
                  _flowRate = (lastData['flowRate_LPM'] ?? 0.0).toDouble();
                  _totalConsumption = (lastData['totalLiters'] ?? 0.0).toDouble();
                  _litersPerSec = (lastData['litersPerSec'] ?? 0.0).toDouble();
                  _currentDailyLiters = (lastData['dailyLiters'] ?? 0.0).toDouble();
                  
                  print('DEBUG: Updated - Flow: $_flowRate L/min, Total: $_totalConsumption L');
                
                // Update usage graph 
                _usageData.add(FlSpot(_dataPointCounter.toDouble(), _flowRate));
                _dataPointCounter++;                
           
                if (_usageData.length > 30) {
                  _usageData.removeAt(0);
                }

                if (_currentDailyLiters < (_dailyLimit * 0.1)) {
                  _limitAlerted = false;
                  _valveLocked = false; 
                }

                // Auto shutoff is limit exceeded
                if (!_limitAlerted && _currentDailyLiters >= _dailyLimit && _isWaterOn) {
                  _limitAlerted = true;
                  _valveLocked = true; 
                  _database.child('waterControl/status').set(0);
                  _logValveEvent(
                    type: 'auto_shutdown',
                    reason: 'Daily limit reached',
                    source: 'system',
                  );
                  _addNotification("🚨 Daily limit reached. Valve closed at ${_currentDailyLiters.toStringAsFixed(1)} L");
                  
                  // Send push notification
                  NotificationService().showCriticalNotification(
                    title: '🚨 Daily Limit Reached',
                    body: 'Water valve closed. Used ${_currentDailyLiters.toStringAsFixed(1)} L of ${_dailyLimit.toStringAsFixed(0)} L limit.',
                    payload: 'daily_limit',
                  );
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Daily limit reached. Valve closed.'),
                        duration: Duration(seconds: 3),
                      ),
                    );
                  }
                }

                final now = DateTime.now();

                // Leak detection
                if (_leakDetectionEnabled) {
                  final isLeakRange = _flowRate >= _leakMinLpm && _flowRate <= _leakMaxLpm;
                  if (isLeakRange) {
                    _leakStartTime ??= now;
                    final leakDuration = now.difference(_leakStartTime!);
                    if (leakDuration >= _leakMinDuration && !_leakAlerted) {
                      _leakAlerted = true;
                      final minutes = leakDuration.inMinutes;
                      _addNotification("🚰 Possible leak detected: low steady flow ${_flowRate.toStringAsFixed(2)} L/min for ${minutes} min");
                      _logValveEvent(
                        type: 'auto_shutdown',
                        reason: 'Leak detection alert',
                        source: 'system',
                      );
                      NotificationService().showCriticalNotification(
                        title: '🚰 Possible Leak Detected',
                        body: 'Low steady flow (${_flowRate.toStringAsFixed(2)} L/min) for ${minutes} minutes. Check for leaks.',
                        payload: 'leak_alert',
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Possible leak: low steady flow detected.'),
                            duration: Duration(seconds: 4),
                          ),
                        );
                      }
                    }
                  } else {
                    _leakStartTime = null;
                    _leakAlerted = false;
                  }
                } else {
                  _leakStartTime = null;
                  _leakAlerted = false;
                }

                // Vacation mode 
                final inVacation = _vacationEnabled && _isWithinVacationPeriod(now);
                if (inVacation && _flowRate > 0 && !_vacationAlerted) {
                  _vacationAlerted = true;
                  final startStr = _vacationStart != null ? "${_vacationStart!.month}/${_vacationStart!.day} ${_vacationStart!.hour}:${_vacationStart!.minute.toString().padLeft(2, '0')}" : "N/A";
                  final endStr = _vacationEnd != null ? "${_vacationEnd!.month}/${_vacationEnd!.day} ${_vacationEnd!.hour}:${_vacationEnd!.minute.toString().padLeft(2, '0')}" : "N/A";
                  _addNotification("⚠️ Flow detected during vacation mode ($startStr - $endStr). Flow: ${_flowRate.toStringAsFixed(1)} L/min");
                  
                 
                  NotificationService().showCriticalNotification(
                    title: '⚠️ Vacation Mode Alert',
                    body: 'Water flow detected while you\'re away! Flow rate: ${_flowRate.toStringAsFixed(1)} L/min',
                    payload: 'vacation_alert',
                  );
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Flow detected during vacation mode!'),
                        duration: Duration(seconds: 3),
                      ),
                    );
                  }
                }
                if (!inVacation || _flowRate == 0) {
                  _vacationAlerted = false;
                }
                });
              } else {
                print('DEBUG: Skipping update - incomplete or zero data');
              }
            }
          }
        } catch (e) {
          print('Error parsing flow data: $e');
        }
      }
    }, onError: (error) {
      print('Error listening to flow data: $error');
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _showNotifications() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white.withOpacity(0.95),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Notifications",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await _clearNotifications();
                    if (mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.clear_all, color: Colors.redAccent),
                  label: const Text(
                    "Clear",
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
            ),
            const Divider(),
            ..._notifications.map(
              (n) => ListTile(
                leading:
                    const Icon(Icons.notifications_active, color: Colors.blue),
                title: Text(n),
              ),
            ),
            if (_notifications.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No notifications',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showLeakInfo() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        bool tempEnabled = _leakDetectionEnabled;
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Leak Detection'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Waterly watches for low, steady flow between 0.1 and 1.5 L/min. '
                    'If it stays steady for 2+ minutes, you get an instant alert so you can check for leaks before damage happens.',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Leak detection'),
                      Switch(
                        value: tempEnabled,
                        activeColor: Colors.lightBlueAccent,
                        onChanged: (v) {
                          setStateDialog(() => tempEnabled = v);
                          setState(() {
                            _leakDetectionEnabled = v;
                            if (!v) {
                              _leakStartTime = null;
                              _leakAlerted = false;
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showVacationModeSheet() async {
    DateTime? tempStart = _vacationStart;
    DateTime? tempEnd = _vacationEnd;
    bool tempEnabled = _vacationEnabled;

    final startDateController = TextEditingController(
      text: tempStart != null ? '${tempStart.month}/${tempStart.day}/${tempStart.year}' : '',
    );
    final startTimeController = TextEditingController(
      text: tempStart != null ? '${tempStart.hour}:${tempStart.minute.toString().padLeft(2, '0')}' : '',
    );
    final endDateController = TextEditingController(
      text: tempEnd != null ? '${tempEnd.month}/${tempEnd.day}/${tempEnd.year}' : '',
    );
    final endTimeController = TextEditingController(
      text: tempEnd != null ? '${tempEnd.hour}:${tempEnd.minute.toString().padLeft(2, '0')}' : '',
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: StatefulBuilder(
            builder: (context, setStateSheet) {
              void parseStartDateTime() {
                try {
                  final dateParts = startDateController.text.split('/');
                  final timeParts = startTimeController.text.split(':');
                  if (dateParts.length == 3 && timeParts.length == 2) {
                    final month = int.parse(dateParts[0]);
                    final day = int.parse(dateParts[1]);
                    final year = int.parse(dateParts[2]);
                    final hour = int.parse(timeParts[0]);
                    final minute = int.parse(timeParts[1]);
                    setStateSheet(() {
                      tempStart = DateTime(year, month, day, hour, minute);
                    });
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invalid start date/time format')),
                  );
                }
              }

              void parseEndDateTime() {
                try {
                  final dateParts = endDateController.text.split('/');
                  final timeParts = endTimeController.text.split(':');
                  if (dateParts.length == 3 && timeParts.length == 2) {
                    final month = int.parse(dateParts[0]);
                    final day = int.parse(dateParts[1]);
                    final year = int.parse(dateParts[2]);
                    final hour = int.parse(timeParts[0]);
                    final minute = int.parse(timeParts[1]);
                    setStateSheet(() {
                      tempEnd = DateTime(year, month, day, hour, minute);
                    });
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invalid end date/time format')),
                  );
                }
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Vacation Mode',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      Switch(
                        value: tempEnabled,
                        activeColor: Colors.lightBlueAccent,
                        onChanged: (v) => setStateSheet(() => tempEnabled = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Start Date & Time
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Start Date & Time',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: startDateController,
                          decoration: const InputDecoration(
                            hintText: 'MM/DD/YYYY',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onChanged: (v) => parseStartDateTime(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: startTimeController,
                          decoration: const InputDecoration(
                            hintText: 'HH:MM',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onChanged: (v) => parseStartDateTime(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // End Date & Time
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'End Date & Time',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: endDateController,
                          decoration: const InputDecoration(
                            hintText: 'MM/DD/YYYY',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onChanged: (v) => parseEndDateTime(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: endTimeController,
                          decoration: const InputDecoration(
                            hintText: 'HH:MM',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onChanged: (v) => parseEndDateTime(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.lightBlueAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        parseStartDateTime();
                        parseEndDateTime();
                        if (tempStart != null && tempEnd != null && tempEnd!.isAfter(tempStart!)) {
                          setState(() {
                            _vacationStart = tempStart;
                            _vacationEnd = tempEnd;
                            _vacationEnabled = tempEnabled;
                            _vacationAlerted = false;
                          });
                          await _saveVacationMode();
                          if (mounted) Navigator.of(context).pop();
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please set valid start and end dates (format: MM/DD/YYYY HH:MM)'),
                              duration: Duration(seconds: 3),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.save, color: Colors.white),
                      label: const Text(
                        'Save',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'If water flow is detected during your vacation period, you will be alerted.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              );
            },
          ),
        );
      },
    ).whenComplete(() {
      startDateController.dispose();
      startTimeController.dispose();
      endDateController.dispose();
      endTimeController.dispose();
    });
  }

  void _showRemoteControlPopup() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStatePopup) {
          return Dialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
            backgroundColor: const Color(0xFF0E1F3D).withOpacity(0.95),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.water_drop_rounded,
                      color: Colors.lightBlueAccent, size: 60),
                  const SizedBox(height: 12),
                  const Text(
                    "Water Line Control",
                    style: TextStyle(
                        fontSize: 20,
                        color: Colors.white,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _isWaterOn
                        ? "Current Status: 💧 ON"
                        : "Current Status: 🚫 OFF",
                    style: TextStyle(
                        fontSize: 16,
                        color: _isWaterOn
                            ? Colors.lightBlueAccent
                            : Colors.redAccent),
                  ),
                  const SizedBox(height: 25),
                  GestureDetector(
                    onTap: () async {
                      // Check if valve is locked due to daily limit
                      if (_valveLocked && !_isWaterOn) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text(
                              '🚫 Valve is locked - Daily limit exceeded! '
                              'Edit daily limit in Settings to unlock.',
                            ),
                            backgroundColor: Colors.redAccent,
                            duration: const Duration(seconds: 4),
                          ),
                        );
                        return;
                      }
                      
                      bool newState = !_isWaterOn;
                      try {
                        // Store as 1 (open/true) or 0 (closed/false) in Firebase
                        await _database.child('waterControl/status').set(newState ? 1 : 0);
                        _logValveEvent(
                          type: newState ? 'open' : 'close',
                          reason: 'Manual toggle',
                          source: 'app',
                        );
                        setState(() {
                          _isWaterOn = newState;
                        });
                        setStatePopup(() {});
                      } catch (e) {
                        // Handle error, maybe show a snackbar
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to update status: $e')),
                        );
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      height: 65,
                      width: 150,
                      decoration: BoxDecoration(
                        color: _valveLocked && !_isWaterOn
                            ? Colors.grey[600] // Locked state: grey
                            : (_isWaterOn
                                ? Colors.lightBlueAccent
                                : Colors.redAccent),
                        borderRadius: BorderRadius.circular(50),
                        boxShadow: [
                          BoxShadow(
                            color: _valveLocked && !_isWaterOn
                                ? Colors.grey.withOpacity(0.4)
                                : (_isWaterOn
                                    ? Colors.lightBlueAccent.withOpacity(0.6)
                                    : Colors.redAccent.withOpacity(0.6)),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Center(
                        child: _valveLocked && !_isWaterOn
                            ? const Icon(Icons.lock, color: Colors.white, size: 28)
                            : Text(
                                _isWaterOn ? "TURN OFF" : "TURN ON",
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18),
                              ),
                      ),
                    ).animate().scale(duration: 500.ms, curve: Curves.easeOut),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _valveLocked && !_isWaterOn
                        ? "Valve LOCKED - Daily limit exceeded 🔒"
                        : (_isWaterOn
                            ? "Water is flowing normally 💧"
                            : "Water line is now closed 🔒"),
                    style: TextStyle(
                        color: _valveLocked && !_isWaterOn
                            ? Colors.orangeAccent
                            : Colors.white70,
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: _valveLocked && !_isWaterOn
                            ? FontWeight.bold
                            : FontWeight.normal),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1F3D),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          "Waterly Dashboard 💧",
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.settings_rounded, color: Colors.white, size: 28),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const SettingsPage()),
            );
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_active, color: Colors.white, size: 28),
            onPressed: _showNotifications,
          ),
        ],
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF001845), Color(0xFF023E8A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Real-time Monitoring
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
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Text(
                        "Real-time Monitoring",
                        style: TextStyle(
                            fontSize: 20,
                            color: Colors.white,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 25),
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 180,
                            height: 180,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: _flowRate / 100),
                              duration: const Duration(milliseconds: 800),
                              builder: (context, value, _) =>
                                  CircularProgressIndicator(
                                value: value,
                                strokeWidth: 12,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                    Colors.lightBlueAccent),
                              ),
                            ),
                          ),
                          Column(
                            children: [
                              Text(
                                _flowRate.toStringAsFixed(1),
                                style: const TextStyle(
                                    fontSize: 42,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white),
                              ),
                              const Text("L/min",
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 18)),
                            ],
                          ),
                        ],
                      ).animate().scale(duration: 800.ms, curve: Curves.easeOut),
                      const SizedBox(height: 25),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Column(
                            children: [
                              const Text("Total",
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 14)),
                              Text(
                                "${_totalConsumption.toStringAsFixed(2)} L",
                                style: const TextStyle(
                                    fontSize: 18,
                                    color: Colors.lightBlueAccent,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          Container(
                            width: 1,
                            height: 40,
                            color: Colors.white24,
                          ),
                          Column(
                            children: [
                              const Text("L/s",
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 14)),
                              Text(
                                _litersPerSec.toStringAsFixed(3),
                                style: const TextStyle(
                                    fontSize: 18,
                                    color: Colors.cyanAccent,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          LineChartData(
                            minX: _usageData.isNotEmpty ? _usageData.first.x : 0,
                            maxX: _usageData.isNotEmpty ? _usageData.last.x : 30,
                            minY: 0,
                            maxY: 100,
                            gridData: FlGridData(show: false),
                            titlesData: FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: _usageData,
                                isCurved: true,
                                gradient: const LinearGradient(
                                  colors: [
                                    Colors.cyanAccent,
                                    Colors.lightBlueAccent
                                  ],
                                ),
                                barWidth: 4,
                                belowBarData: BarAreaData(
                                  show: true,
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.lightBlueAccent.withOpacity(0.4),
                                      Colors.transparent
                                    ],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  ),
                                ),
                                dotData: FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ).animate().fadeIn(duration: 1.seconds),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                // Feature Grid
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  children: [
                    _buildFeatureCard(
                      Icons.bar_chart_rounded,
                      "Usage Stats",
                      "View detailed analytics & history.",
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const UsageStatsPage()),
                        );
                      },
                    ),
                    _buildFeatureCard(
                      Icons.power_settings_new_rounded,
                      "Remote Control",
                      "Turn main water flow ON/OFF.",
                      onTap: _showRemoteControlPopup,
                    ),
                    _buildFeatureCard(
                      Icons.beach_access_rounded,
                      "Vacation Mode",
                      "Get alerts if water flows while you're away.",
                      onTap: _showVacationModeSheet,
                    ),
                    _buildFeatureCard(
                      Icons.water_damage_outlined,
                      "Leak Detection",
                      "Alerts on low, steady flow that hints a leak.",
                      onTap: _showLeakInfo,
                    ),
                  ],
                ),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureCard(IconData icon, String title, String desc,
      {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: Colors.white.withOpacity(0.12),
          border: Border.all(color: Colors.white24),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withOpacity(0.25),
              blurRadius: 10,
              offset: const Offset(0, 6),
            )
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 42, color: Colors.lightBlueAccent),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                desc,
                style: const TextStyle(
                    fontSize: 13, color: Colors.white70, height: 1.3),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
