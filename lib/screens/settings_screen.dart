import 'package:flutter/material.dart';

import '../services/api_client.dart';

/// Settings tab: channels, security/password, users & API tokens,
/// page settings, stats/quota, AI. All backed by the sysConfig APIs
/// (FEATURES.md §7–10). AI tagging is a thin stub over the mapped
/// endpoints — full AI provider setup stays a TODO (README).
class SettingsScreen extends StatefulWidget {
  final ImgBedApi api;
  const SettingsScreen({super.key, required this.api});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _quota;
  List<dynamic> _channels = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final quota = await widget.api.getQuota();
      final channels = await widget.api.listChannels();
      if (mounted) {
        setState(() {
          _quota = quota;
          _channels = channels.map((c) => {'type': c.type, 'name': c.name, 'enabled': c.enabled}).toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _changePassword() async {
    final userCtrl = TextEditingController(text: 'admin');
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Change admin password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Admin username')),
            TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
            TextField(controller: confirmCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm password')),
            const SizedBox(height: 8),
            const Text('Changing the password logs out all admin sessions — you will need to log in again.',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    if (passCtrl.text != confirmCtrl.text || passCtrl.text.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Passwords do not match or are empty')));
      return;
    }
    try {
      final cfg = await widget.api.getSysConfig('security');
      cfg['auth'] ??= {};
      cfg['auth']['admin'] ??= {};
      cfg['auth']['admin']['adminUsername'] = userCtrl.text.trim();
      cfg['auth']['admin']['adminPassword'] = passCtrl.text;
      await widget.api.saveSysConfig('security', cfg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed — please log in again')));
        await widget.api.logout();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _openSysConfig(String section, String title) async {
    Map<String, dynamic>? cfg;
    try {
      cfg = await widget.api.getSysConfig(section);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Load failed: $e')));
      return;
    }
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Text(cfg.toString(), style: const TextStyle(fontSize: 12)),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Upload channels', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        if (_channels.isEmpty)
          const ListTile(title: Text('No channels loaded (check login).'))
        else
          for (final c in _channels)
            ListTile(
              leading: Icon(c['enabled'] == true ? Icons.check_circle : Icons.cancel, color: c['enabled'] == true ? Colors.green : Colors.grey),
              title: Text('${c['type']} — ${c['name']}'),
              subtitle: Text(c['enabled'] == true ? 'Enabled' : 'Disabled'),
            ),
        const Divider(),
        const Text('Security', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ListTile(
          leading: const Icon(Icons.lock),
          title: const Text('Change admin password'),
          onTap: _changePassword,
        ),
        ListTile(
          leading: const Icon(Icons.key),
          title: const Text('API tokens'),
          subtitle: const Text('Managed via /api/manage/apiTokens'),
          onTap: () => _openSysConfig('security', 'Security settings'),
        ),
        const Divider(),
        const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ListTile(leading: const Icon(Icons.web), title: const Text('Page settings'), onTap: () => _openSysConfig('page', 'Page settings')),
        ListTile(leading: const Icon(Icons.cloud_upload), title: const Text('Upload settings'), onTap: () => _openSysConfig('upload', 'Upload settings')),
        ListTile(leading: const Icon(Icons.psychology), title: const Text('AI settings'), subtitle: const Text('Providers & auto-tagging (stub — see README)'), onTap: () => _openSysConfig('ai', 'AI settings')),
        ListTile(leading: const Icon(Icons.more_horiz), title: const Text('Other settings'), onTap: () => _openSysConfig('others', 'Other settings')),
        const Divider(),
        const Text('Usage', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ListTile(
          leading: const Icon(Icons.bar_chart),
          title: const Text('Quota / usage'),
          subtitle: Text(_quota == null ? 'Loading…' : _quota.toString()),
        ),
        ListTile(
          leading: const Icon(Icons.casino),
          title: const Text('Random image'),
          subtitle: const Text('Opens a random image from your bed'),
          onTap: () => showDialog(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Random image URL'),
              content: SelectableText(widget.api.randomUrl()),
              actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Server: ${widget.api.baseUrl}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const Text('ImgBed App v0.1.0 — Android first, iOS later.', style: TextStyle(color: Colors.grey, fontSize: 12)),
      ],
    );
  }
}
