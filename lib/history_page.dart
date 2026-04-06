import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Valve & Auto-Shutoff History',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0E1F3D),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      backgroundColor: const Color(0xFF0E1F3D),
      body: StreamBuilder<DatabaseEvent>(
        stream: _db.child('waterControl/logs').orderByKey().limitToLast(100).onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data?.snapshot.value == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No history yet. Valve open/close and auto-shutoff events will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            );
          }

          final raw = snapshot.data!.snapshot.value as Map;
          final entries = raw.entries.map((e) {
            final value = Map<String, dynamic>.from(e.value as Map);
            return _HistoryItem.fromMap(e.key.toString(), value);
          }).toList()
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = entries[index];
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      item.icon,
                      color: item.color,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.subtitle,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.timeText,
                            style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _HistoryItem {
  final DateTime timestamp;
  final String title;
  final String subtitle;
  final String timeText;
  final IconData icon;
  final Color color;

  _HistoryItem({
    required this.timestamp,
    required this.title,
    required this.subtitle,
    required this.timeText,
    required this.icon,
    required this.color,
  });

  factory _HistoryItem.fromMap(String key, Map<String, dynamic> data) {
    // Expected fields: type: open/close/auto_shutdown, reason, ts (ms), user/source
    final ts = data['ts'] as int? ?? DateTime.now().millisecondsSinceEpoch;
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    final type = (data['type'] as String? ?? 'unknown').toLowerCase();
    final source = data['source'] as String? ?? 'system';
    final reason = data['reason'] as String? ?? '';

    String title;
    IconData icon;
    Color color;
    switch (type) {
      case 'open':
        title = 'Valve Opened';
        icon = Icons.water_drop_rounded;
        color = Colors.lightBlueAccent;
        break;
      case 'close':
        title = 'Valve Closed';
        icon = Icons.water_damage_outlined;
        color = Colors.redAccent;
        break;
      case 'auto_shutdown':
        title = 'Auto Shutoff';
        icon = Icons.shield_moon_rounded;
        color = Colors.orangeAccent;
        break;
      default:
        title = 'Valve Event';
        icon = Icons.info_outline_rounded;
        color = Colors.white70;
    }

    final subtitle = [
      reason.isNotEmpty ? reason : null,
      'Source: $source',
    ].where((e) => e != null).join(' • ');

    final timeText = _fmt(dt);

    return _HistoryItem(
      timestamp: dt,
      title: title,
      subtitle: subtitle,
      timeText: timeText,
      icon: icon,
      color: color,
    );
  }
}

String _fmt(DateTime dt) {
  final two = (int v) => v.toString().padLeft(2, '0');
  final date = '${dt.year}-${two(dt.month)}-${two(dt.day)}';
  final time = '${two(dt.hour)}:${two(dt.minute)}';
  return '$date $time';
}
