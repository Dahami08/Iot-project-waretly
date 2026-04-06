import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'history_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _notificationsEnabled = true;
  double _dailyLimit = 500; 
  bool _isDarkTheme = true;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  bool _savingLimit = false;
  late final TextEditingController _limitController;

  @override
  void initState() {
    super.initState();
    _limitController = TextEditingController(text: _dailyLimit.toStringAsFixed(0));
    _loadDailyLimit();
  }

  @override
  void dispose() {
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _loadDailyLimit() async {
    try {
      final snapshot = await _database.child('settings/dailyLimit').get();
      if (snapshot.exists && mounted) {
        setState(() {
          _dailyLimit = (snapshot.value as num).toDouble();
          _limitController.text = _dailyLimit.toStringAsFixed(0);
        });
      }
    } catch (e) {
      debugPrint('Failed to load daily limit: $e');
    }
  }

  Future<void> _saveDailyLimit(double value) async {
    setState(() => _savingLimit = true);
    try {
      await _database.child('settings/dailyLimit').set(value);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Daily limit set to ${value.toStringAsFixed(0)} L'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save limit: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingLimit = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Settings Dashboard",
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0E1F3D),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      backgroundColor: _isDarkTheme ? const Color(0xFF0E1F3D) : Colors.white,
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            _buildSwitchTile(
              Icons.notifications,
              "Notifications",
              "Enable or disable app notifications",
              _notificationsEnabled,
              (val) => setState(() => _notificationsEnabled = val),
            ),
            _buildSliderTile(
              Icons.today,
              "Daily Usage Limit",
              "Set maximum daily water consumption in liters",
              _dailyLimit,
              0,
              2000,
              (val) => setState(() => _dailyLimit = val),
            ),
            _buildNavTile(
              Icons.history_rounded,
              "Valve & Auto-Shutoff History",
              "See when the valve opened, closed, and auto shutoff times",
              () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HistoryPage()),
                );
              },
            ),
            _buildInfoTile(
              Icons.info,
              "About",
              "Waterly App v1.0\nDeveloped by PDP",
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile(
      IconData icon, String title, String subtitle, bool value, Function(bool) onChanged) {
    return Card(
      color: _isDarkTheme ? Colors.white12 : Colors.grey[200],
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: SwitchListTile(
        secondary: Icon(icon, color: Colors.lightBlueAccent, size: 32),
        title: Text(title,
            style: TextStyle(
                color: _isDarkTheme ? Colors.white : Colors.black,
                fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle,
            style: TextStyle(
                color: _isDarkTheme ? Colors.white70 : Colors.black54,
                fontSize: 13)),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildSliderTile(IconData icon, String title, String subtitle,
      double value, double min, double max, Function(double) onChanged) {
    return Card(
      color: _isDarkTheme ? Colors.white12 : Colors.grey[200],
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.lightBlueAccent, size: 32),
                const SizedBox(width: 10),
                Text(title,
                    style: TextStyle(
                        color: _isDarkTheme ? Colors.white : Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
              ],
            ),
            const SizedBox(height: 5),
            Text(subtitle,
                style: TextStyle(
                    color: _isDarkTheme ? Colors.white70 : Colors.black54,
                    fontSize: 13)),
            Slider(
              value: value,
              min: min,
              max: max,
              divisions: (max - min).toInt(),
              label: "${value.toStringAsFixed(0)}",
              activeColor: Colors.lightBlueAccent,
              inactiveColor:
                  _isDarkTheme ? Colors.white24 : Colors.grey.shade400,
              onChanged: (v) {
                onChanged(v);
                _limitController.text = v.toStringAsFixed(0);
              },
              onChangeEnd: _savingLimit ? null : (v) => _saveDailyLimit(v),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _limitController,
              keyboardType: const TextInputType.numberWithOptions(decimal: false),
              decoration: InputDecoration(
                labelText: 'Daily limit (L)',
                labelStyle: TextStyle(
                  color: _isDarkTheme ? Colors.white70 : Colors.black54,
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: _isDarkTheme ? Colors.white24 : Colors.grey,
                  ),
                ),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.lightBlueAccent),
                ),
              ),
              style: TextStyle(
                color: _isDarkTheme ? Colors.white : Colors.black,
                fontWeight: FontWeight.w600,
              ),
              onSubmitted: (text) {
                final parsed = double.tryParse(text);
                if (parsed == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enter a valid number.')),
                  );
                  _limitController.text = _dailyLimit.toStringAsFixed(0);
                  return;
                }

                final clamped = parsed.clamp(min, max);
                setState(() {
                  _dailyLimit = clamped;
                  _limitController.text = clamped.toStringAsFixed(0);
                });
                if (!_savingLimit) {
                  _saveDailyLimit(clamped);
                }
              },
            ),
            if (_savingLimit)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Saving...',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoTile(IconData icon, String title, String info) {
    return Card(
      color: _isDarkTheme ? Colors.white12 : Colors.grey[200],
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        leading: Icon(icon, color: Colors.lightBlueAccent, size: 32),
        title: Text(title,
            style: TextStyle(
                color: _isDarkTheme ? Colors.white : Colors.black,
                fontWeight: FontWeight.bold)),
        subtitle: Text(info,
            style: TextStyle(
                color: _isDarkTheme ? Colors.white70 : Colors.black54,
                fontSize: 13)),
      ),
    );
  }

  Widget _buildNavTile(
      IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      color: _isDarkTheme ? Colors.white12 : Colors.grey[200],
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        leading: Icon(icon, color: Colors.lightBlueAccent, size: 32),
        title: Text(title,
            style: TextStyle(
                color: _isDarkTheme ? Colors.white : Colors.black,
                fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle,
            style: TextStyle(
                color: _isDarkTheme ? Colors.white70 : Colors.black54,
                fontSize: 13)),
        trailing: const Icon(Icons.chevron_right, color: Colors.lightBlueAccent),
        onTap: onTap,
      ),
    );
  }
}
