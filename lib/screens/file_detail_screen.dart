import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_view/photo_view.dart';
import 'package:share_plus/share_plus.dart';

import '../models/imgbed_file.dart';
import '../services/api_client.dart';
import '../services/link_formats.dart';

/// File detail: big preview, copy links in 4 formats, rename, move,
/// tags, blacklist/whitelist, delete. APIs: FEATURES.md §4–6.
class FileDetailScreen extends StatefulWidget {
  final ImgBedApi api;
  final ImgBedFile file;
  const FileDetailScreen({super.key, required this.api, required this.file});

  @override
  State<FileDetailScreen> createState() => _FileDetailScreenState();
}

class _FileDetailScreenState extends State<FileDetailScreen> {
  LinkFormat _format = LinkFormat.markdown;
  List<String> _tags = [];
  bool _loadingTags = true;

  @override
  void initState() {
    super.initState();
    widget.api.getTags(widget.file.id).then((tags) {
      if (mounted) {
        setState(() {
          _tags = tags;
          _loadingTags = false;
        });
      }
    }).catchError((_) {
      if (mounted) {
        setState(() => _loadingTags = false);
      }
    });
  }

  String get _url => widget.api.fileUrl(widget.file.id);

  void _copyLink() {
    Clipboard.setData(
        ClipboardData(text: _format.format(_url, widget.file.fileName)));
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_format.label} link copied')));
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this file?'),
        content: Text(widget.file.fileName),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteFile(widget.file.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    }
  }

  Future<void> _rename() async {
    final ctrl = TextEditingController(text: widget.file.fileName);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(controller: ctrl),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == widget.file.fileName) return;
    try {
      await widget.api.renameFile(widget.file.id, name);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Renamed')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Rename failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.file;
    return Scaffold(
      appBar: AppBar(
        title: Text(f.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(icon: const Icon(Icons.share), onPressed: () => Share.share(_url)),
          IconButton(icon: const Icon(Icons.delete), onPressed: _confirmDelete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (f.isImage)
            SizedBox(
              height: 320,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PhotoView(
                  imageProvider: CachedNetworkImageProvider(_url),
                  minScale: PhotoViewComputedScale.contained,
                ),
              ),
            )
          else
            ListTile(
              leading: Icon(f.isVideo ? Icons.play_circle : Icons.insert_drive_file, size: 40),
              title: Text(f.fileName),
              subtitle: Text('${f.fileType} · ${f.fileSize} MB'),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: LinkFormat.values
                .map((fmt) => ChoiceChip(
                      label: Text(fmt.label),
                      selected: _format == fmt,
                      onSelected: (_) => setState(() => _format = fmt),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          SelectableText(_format.format(_url, f.fileName)),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _copyLink,
            icon: const Icon(Icons.copy),
            label: Text('Copy ${_format.label} link'),
          ),
          const SizedBox(height: 16),
          ListTile(
            title: const Text('Channel'),
            subtitle: Text('${f.channel} — ${f.channelName}'),
          ),
          ListTile(
            title: const Text('Uploaded'),
            subtitle: Text(f.uploadedAt.toLocal().toString()),
          ),
          ListTile(
            title: const Text('Size'),
            subtitle: Text('${f.fileSize} MB (${f.fileSizeBytes} bytes)'),
          ),
          if (f.width != null)
            ListTile(
              title: const Text('Dimensions'),
              subtitle: Text('${f.width} × ${f.height}'),
            ),
          ListTile(
            title: const Text('Directory'),
            subtitle: Text(f.directory.isEmpty ? '/' : f.directory),
          ),
          ListTile(
            title: const Text('Tags'),
            subtitle: _loadingTags
                ? const Text('Loading…')
                : Text(_tags.isEmpty ? 'No tags' : _tags.join(', ')),
            trailing: IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final ctrl = TextEditingController(text: _tags.join(', '));
                final input = await showDialog<String>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Tags (comma separated)'),
                    content: TextField(controller: ctrl),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
                    ],
                  ),
                );
                if (input == null) return;
                final tags = input.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
                try {
                  await widget.api.setTags(f.id, tags);
                  setState(() => _tags = tags);
                } catch (e) {
                  if (mounted) messenger.showSnackBar(SnackBar(content: Text('Tags failed: $e')));
                }
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: _rename, child: const Text('Rename'))),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await widget.api.setListType(f.id, blocked: true);
                      if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Added to blacklist')));
                    } catch (e) {
                      if (mounted) messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                    }
                  },
                  child: const Text('Blacklist'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
