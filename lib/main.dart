import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'loading_page.dart';
import 'notification_service.dart';

//myone

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await NotificationService().initialize();
  runApp(WaterlyApp());
}

class WaterlyApp extends StatelessWidget {
  const WaterlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Waterly",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const LoadingPage(),
    );
  }
}