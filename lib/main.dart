import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/api_client.dart';

/// App entry. Brand: violet → blue gradient (matches assets/icon.png).
void main() {
  runApp(const ImgBedApp());
}

class ImgBedApp extends StatelessWidget {
  const ImgBedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ImgBed',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7C3AED), // violet, like the icon
          secondary: const Color(0xFF2563EB), // blue
        ),
        appBarTheme: const AppBarTheme(centerTitle: true),
      ),
      home: const RootScreen(),
    );
  }
}

/// Bottom navigation: Upload / Files / Settings.
/// Login is shown first when there is no admin session.
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _index = 0;
  late final ImgBedApi _api;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    ImgBedApi.load().then((api) {
      _api = api;
      setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return HomeScreen(api: _api, index: _index, onNavigate: (i) {
      setState(() => _index = i);
    });
  }
}
