import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/imgbed_file.dart';
import '../services/api_client.dart';
import 'files_screen.dart';
import 'login_screen.dart';
import 'settings_screen.dart';

/// Home shell: bottom nav Upload / Files / Settings.
/// Upload tab: gallery, camera, files, paste-URL. Channel is picked
/// explicitly per upload (see FEATURES.md §7 — the server default alone
/// did not take effect on this deployment).
class HomeScreen extends StatefulWidget {
  final ImgBedApi api;
  final int index;
  final ValueChanged<int> onNavigate;

  const HomeScreen({
    super.key,
    required this.api,
    required this.index,
    required this.onNavigate,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loggedIn = false;
  bool _checking = true;
  List<UploadChannel> _channels = [];
  String _channelType = 'telegram';
  String _channelName = '';
  final List<_UploadJob> _jobs = [];
  final _urlCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final ok = await widget.api.checkSession();
    if (mounted) {
      setState(() {
        _loggedIn = ok;
        _checking = false;
      });
      if (ok) _loadChannels();
    }
  }

  Future<void> _loadChannels() async {
    try {
      final channels = await widget.api.listChannels();
      if (mounted) {
        setState(() {
          _channels = channels.where((c) => c.enabled).toList();
          if (_channels.isNotEmpty) {
            _channelType = _channels.first.type;
            _channelName = _channels.first.name;
          }
        });
      }
    } catch (_) {
      // Channels are optional — upload falls back to server default.
    }
  }

  Future<void> _uploadFiles(List<File> files) async {
    for (final file in files) {
      final job = _UploadJob(file: file);
      setState(() => _jobs.insert(0, job));
      try {
        final url = file.lengthSync() > 16 * 1024 * 1024
            ? await widget.api.uploadChunked(file,
                uploadChannel: _channelType, channelName: _channelName)
            : await widget.api.uploadFile(file,
                uploadChannel: _channelType, channelName: _channelName);
        setState(() {
          job.url = url;
          job.done = true;
        });
      } catch (e) {
        setState(() {
          job.error = e.toString();
          job.done = true;
        });
      }
    }
  }

  Future<void> _pickGallery() async {
    final picker = ImagePicker();
    final images = await picker.pickMultiImage();
    if (images.isNotEmpty) {
      await _uploadFiles(images.map((x) => File(x.path)).toList());
    }
  }

  Future<void> _takePhoto() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera);
    if (photo != null) await _uploadFiles([File(photo.path)]);
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result != null) {
      await _uploadFiles(result.files
          .where((f) => f.path != null)
          .map((f) => File(f.path!))
          .toList());
    }
  }

  Future<void> _uploadUrl() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;
    try {
      final link = await widget.api.uploadFromUrl(url);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Uploaded: $link')));
      _urlCtrl.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('URL upload failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_loggedIn) {
      return LoginScreen(
        api: widget.api,
        onLoggedIn: () => setState(() {
          _loggedIn = true;
          _loadChannels();
        }),
      );
    }
    final pages = [
      _uploadTab(),
      FilesScreen(api: widget.api),
      SettingsScreen(api: widget.api),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('ImgBed'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: () async {
              await widget.api.logout();
              setState(() => _loggedIn = false);
            },
          ),
        ],
      ),
      body: pages[widget.index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: widget.index,
        onDestinationSelected: widget.onNavigate,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.cloud_upload), label: 'Upload'),
          NavigationDestination(icon: Icon(Icons.photo_library), label: 'Files'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }

  Widget _uploadTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_channels.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue: _channelName,
            decoration: const InputDecoration(
              labelText: 'Upload channel',
              border: OutlineInputBorder(),
            ),
            items: _channels
                .map((c) => DropdownMenuItem(
                      value: c.name,
                      child: Text('${c.type} — ${c.name}'),
                    ))
                .toList(),
            onChanged: (name) {
              final c = _channels.firstWhere((c) => c.name == name);
              setState(() {
                _channelName = c.name;
                _channelType = c.type;
              });
            },
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: _pickGallery,
              icon: const Icon(Icons.photo_library),
              label: const Text('Gallery'),
            ),
            FilledButton.icon(
              onPressed: _takePhoto,
              icon: const Icon(Icons.camera_alt),
              label: const Text('Camera'),
            ),
            OutlinedButton.icon(
              onPressed: _pickFiles,
              icon: const Icon(Icons.attach_file),
              label: const Text('Files'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _urlCtrl,
          decoration: InputDecoration(
            labelText: 'Or paste an image URL',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: const Icon(Icons.upload),
              onPressed: _uploadUrl,
            ),
          ),
          onSubmitted: (_) => _uploadUrl(),
        ),
        const SizedBox(height: 16),
        const Text('Recent uploads',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_jobs.isEmpty)
          const Text('Nothing uploaded yet in this session.',
              style: TextStyle(color: Colors.grey)),
        for (final job in _jobs)
          Card(
            child: ListTile(
              leading: const Icon(Icons.image),
              title: Text(job.file.path.split('/').last),
              subtitle: job.done
                  ? (job.url != null
                      ? Text(job.url!, maxLines: 1)
                      : Text('Failed: ${job.error}',
                          style: const TextStyle(color: Colors.red)))
                  : const Text('Uploading…'),
              trailing: job.url == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.copy),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: job.url!));
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Link copied')));
                      },
                    ),
            ),
          ),
      ],
    );
  }
}

class _UploadJob {
  final File file;
  String? url;
  String? error;
  bool done = false;
  _UploadJob({required this.file});
}
