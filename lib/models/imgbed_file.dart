/// ImgBed file record, as returned by GET /api/manage/list
/// (see FEATURES.md §3 for the full field list).
class ImgBedFile {
  final String id; // "<timestamp>_<filename>" — also the /file/<id> path
  final String fileName;
  final String fileType; // e.g. image/png
  final String fileSize; // human-readable, e.g. "0.01"
  final int fileSizeBytes;
  final String channel; // TelegramNew, CloudflareR2, S3, Discord, ...
  final String channelName;
  final String directory;
  final int? width;
  final int? height;
  final int timeStamp; // ms epoch
  final String listType; // None / Blocked / White
  final List<String> tags;

  const ImgBedFile({
    required this.id,
    required this.fileName,
    required this.fileType,
    required this.fileSize,
    required this.fileSizeBytes,
    required this.channel,
    required this.channelName,
    required this.directory,
    this.width,
    this.height,
    required this.timeStamp,
    required this.listType,
    required this.tags,
  });

  bool get isImage => fileType.startsWith('image/');
  bool get isVideo => fileType.startsWith('video/');
  bool get isAudio => fileType.startsWith('audio/');

  DateTime get uploadedAt =>
      DateTime.fromMillisecondsSinceEpoch(timeStamp);

  factory ImgBedFile.fromJson(Map<String, dynamic> json) {
    final meta = (json['metadata'] as Map<String, dynamic>?) ?? json;
    return ImgBedFile(
      id: (json['id'] ?? meta['id'] ?? '').toString(),
      fileName: (meta['FileName'] ?? '').toString(),
      fileType: (meta['FileType'] ?? '').toString(),
      fileSize: (meta['FileSize'] ?? '').toString(),
      fileSizeBytes: (meta['FileSizeBytes'] is num)
          ? (meta['FileSizeBytes'] as num).toInt()
          : int.tryParse('${meta['FileSizeBytes'] ?? 0}') ?? 0,
      channel: (meta['Channel'] ?? '').toString(),
      channelName: (meta['ChannelName'] ?? '').toString(),
      directory: (meta['Directory'] ?? '').toString(),
      width: (meta['Width'] as num?)?.toInt(),
      height: (meta['Height'] as num?)?.toInt(),
      timeStamp: (meta['TimeStamp'] is num)
          ? (meta['TimeStamp'] as num).toInt()
          : int.tryParse('${meta['TimeStamp'] ?? 0}') ?? 0,
      listType: (meta['ListType'] ?? 'None').toString(),
      tags: ((meta['Tags'] as List?) ?? [])
          .map((t) => t.toString())
          .toList(),
    );
  }
}

/// A configured upload channel, from GET /api/channels.
class UploadChannel {
  final String type; // telegram, cfr2, s3, discord, huggingface, webdav
  final String name;
  final bool enabled;

  const UploadChannel({
    required this.type,
    required this.name,
    required this.enabled,
  });

  factory UploadChannel.fromJson(Map<String, dynamic> json) => UploadChannel(
        type: (json['type'] ?? json['channel'] ?? '').toString(),
        name: (json['name'] ?? json['channelName'] ?? '').toString(),
        enabled: json['enabled'] != false,
      );
}
