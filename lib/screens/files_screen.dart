import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/imgbed_file.dart';
import '../services/api_client.dart';
import 'file_detail_screen.dart';

/// Files tab: list (GET /api/manage/list), search, filter by type and
/// channel, folders, pull-to-refresh, tap a file for preview / detail.
class FilesScreen extends StatefulWidget {
  final ImgBedApi api;
  const FilesScreen({super.key, required this.api});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  List<ImgBedFile> _files = [];
  bool _loading = true;
  String _search = '';
  String _fileType = '';
  final String _dir = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final files = await widget.api.listFiles(
        search: _search,
        fileType: _fileType,
        dir: _dir,
        recursive: _dir.isEmpty,
      );
      if (mounted) setState(() => _files = files);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Load failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search files…',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24)),
            ),
            onSubmitted: (v) {
              _search = v;
              _load();
            },
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final t in const ['', 'image', 'video', 'audio', 'other'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(t.isEmpty ? 'All' : t),
                    selected: _fileType == t,
                    onSelected: (_) {
                      _fileType = t;
                      _load();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _files.isEmpty
                  ? const Center(child: Text('No files yet.'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: _files.length,
                        itemBuilder: (context, i) {
                          final f = _files[i];
                          return InkWell(
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => FileDetailScreen(
                                      api: widget.api, file: f),
                                ),
                              );
                              _load();
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: f.isImage
                                  ? CachedNetworkImage(
                                      imageUrl: widget.api.fileUrl(f.id),
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) => Container(
                                          color: Colors.grey.shade200),
                                      errorWidget: (_, __, ___) =>
                                          const Icon(Icons.broken_image),
                                    )
                                  : Container(
                                      color: Colors.grey.shade200,
                                      child: Icon(
                                        f.isVideo
                                            ? Icons.play_circle
                                            : Icons.insert_drive_file,
                                        size: 36,
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
