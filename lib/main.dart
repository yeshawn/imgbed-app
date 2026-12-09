import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// ImgBed app — system WebView shell.
///
/// The native API client (lib/services/api_client.dart) uses Dart's socket
/// HttpClient, whose DNS lookups go through the phone's system resolver.
/// On this phone that resolver cannot resolve the server hostname
/// ("Failed host lookup") while the browser opens the same site fine,
/// because the browser (Chrome / Android System WebView) resolves DNS
/// itself. So the app now loads the site in the Android System WebView
/// (Chrome's engine), exactly like the browser — same DNS, same proxy
/// handling. Native screens are kept in lib/screens/ for later use.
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
      home: const WebShell(),
    );
  }
}

class WebShell extends StatefulWidget {
  const WebShell({super.key});

  @override
  State<WebShell> createState() => _WebShellState();
}

class _WebShellState extends State<WebShell> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) {
              setState(() => _loading = false);
            }
          },
        ),
      )
      ..loadRequest(
        Uri.parse('https://imgbed.austinmillervance.de5.net/'),
      );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          return;
        }
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_loading)
                const Center(child: CircularProgressIndicator()),
            ],
          ),
        ),
      ),
    );
  }
}
