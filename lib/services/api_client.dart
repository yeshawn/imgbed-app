import 'dart:convert';
import 'dart:io';

import 'package:cronet_http/cronet_http.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/imgbed_file.dart';

/// HTTP client for the CloudFlare-ImgBed backend.
/// Endpoint map: see FEATURES.md. Auth is the HttpOnly `admin_session`
/// cookie from POST /api/auth/adminLogin; this client keeps the cookie
/// in-memory and sends it with every request.
///
/// No credentials are ever written to disk by this class except the
/// server URL (SharedPreferences) — the password is held only for the
/// duration of the login call.
///
/// Networking goes through Cronet (Chrome's network engine) on Android
/// instead of Dart's socket HttpClient, so DNS resolution and proxy
/// handling behave like the system browser. On a phone whose system DNS
/// cannot resolve the server hostname, the socket client fails with
/// "Failed host lookup" while the browser works — Cronet fixes that.
/// The embedded Cronet build is used (see workflow dart-define
/// cronetHttpNoPlay), so no Google Play Services are needed.
http.Client createHttpClient() {
  if (Platform.isAndroid) {
    final engine = CronetEngine.build(
      cacheMode: CacheMode.memory,
      cacheMaxSize: 2 * 1024 * 1024,
      userAgent: 'ImgBedApp/0.1 (Flutter)',
    );
    return CronetClient.fromCronetEngine(engine, closeEngine: true);
  }
  return IOClient(HttpClient()..userAgent = 'ImgBedApp/0.1 (Flutter)');
}

class ImgBedApi {
  static const String defaultBaseUrl =
      'https://imgbed.austinmillervance.de5.net';
  static const String _baseUrlKey = 'imgbed_base_url';

  final http.Client _http;
  String baseUrl;
  String? _cookie; // "admin_session=..."

  ImgBedApi({this.baseUrl = defaultBaseUrl, http.Client? client})
      : _http = client ?? http.Client();

  static Future<ImgBedApi> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ImgBedApi(
      baseUrl: prefs.getString(_baseUrlKey) ?? defaultBaseUrl,
      client: createHttpClient(),
    );
  }

  Future<void> saveBaseUrl(String url) async {
    var u = url.trim().replaceAll(RegExp(r'/$'), '');
    if (!u.contains('://')) {
      u = 'https://$u';
    }
    baseUrl = u;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, baseUrl);
  }

  Uri _u(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Map<String, String> get _headers => {
        if (_cookie != null) 'Cookie': _cookie!,
        'User-Agent': 'ImgBedApp/0.1 (Flutter)',
      };

  void _storeCookie(http.Response res) {
    final setCookie = res.headers['set-cookie'];
    if (setCookie != null && setCookie.contains('admin_session')) {
      _cookie = setCookie.split(';').first;
    }
  }

  // ---------- Auth ----------

  /// POST /api/auth/adminLogin — returns true on success.
  Future<bool> adminLogin(String username, String password) async {
    final res = await _http.post(
      _u('/api/auth/adminLogin'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );
    if (res.statusCode == 200) {
      _storeCookie(res);
      return jsonDecode(res.body)['success'] == true;
    }
    return false;
  }

  /// POST /api/auth/login — user (upload-code) login.
  Future<bool> userLogin(String authCode) async {
    final res = await _http.post(
      _u('/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'authCode': authCode}),
    );
    if (res.statusCode == 200) {
      _storeCookie(res);
      return true;
    }
    return false;
  }

  Future<bool> checkSession() async {
    try {
      final res = await _http
          .get(_u('/api/auth/sessionCheck'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    await _http.post(_u('/api/auth/logout'), headers: _headers);
    _cookie = null;
  }

  // ---------- Upload ----------

  /// POST /upload (multipart). Always sends uploadChannel + channelName
  /// explicitly — the server's default-channel setting alone did not take
  /// effect on this deployment while R2 was enabled (FEATURES.md §7).
  /// Returns the file URL (e.g. <base>/file/<id>).
  Future<String> uploadFile(
    File file, {
    String uploadChannel = 'telegram',
    String channelName = '',
    String uploadFolder = '',
    bool serverCompress = true,
    void Function(int sent, int total)? onProgress,
  }) async {
    final uri = _u('/upload', {
      'uploadChannel': uploadChannel,
      if (channelName.isNotEmpty) 'channelName': channelName,
      if (uploadFolder.isNotEmpty) 'uploadFolder': uploadFolder,
      if (!serverCompress) 'serverCompress': 'false',
    });
    final req = http.MultipartRequest('POST', uri)
      ..headers.addAll(_headers)
      ..files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await _http.send(req);
    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      throw HttpException('Upload failed (${streamed.statusCode}): $body');
    }
    final data = jsonDecode(body) as Map<String, dynamic>;
    return (data['src'] ?? data['url'] ?? '').toString();
  }

  /// URL upload — POST /upload?uploadChannel=external, form field `url`.
  Future<String> uploadFromUrl(String url) async {
    final uri = _u('/upload', {'uploadChannel': 'external'});
    final req = http.MultipartRequest('POST', uri)
      ..headers.addAll(_headers)
      ..fields['url'] = url;
    final streamed = await _http.send(req);
    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      throw HttpException('URL upload failed: $body');
    }
    return (jsonDecode(body)['src'] ?? '').toString();
  }

  /// Chunked upload (large files): init → chunks → merge.
  /// See FEATURES.md §2. Progress is per-chunk; resume = re-send the
  /// missing chunk indexes (server keeps the session by uploadId).
  Future<String> uploadChunked(
    File file, {
    String uploadChannel = 'telegram',
    String channelName = '',
    int chunkSize = 16 * 1024 * 1024, // 16 MB — Telegram Bot getFile limit
    void Function(int chunk, int totalChunks)? onChunk,
  }) async {
    final bytes = await file.readAsBytes();
    final totalChunks = (bytes.length / chunkSize).ceil();
    final uploadId = DateTime.now().millisecondsSinceEpoch.toString();
    final fileName = file.path.split('/').last;

    // init
    final initRes = await _http.post(
      _u('/upload', {
        'initChunked': 'true',
        'uploadChannel': uploadChannel,
        if (channelName.isNotEmpty) 'channelName': channelName,
        'uploadId': uploadId,
        'totalChunks': '$totalChunks',
        'fileName': fileName,
      }),
      headers: _headers,
    );
    if (initRes.statusCode != 200) {
      throw HttpException('Chunked init failed: ${initRes.body}');
    }
    // chunks
    for (var i = 0; i < totalChunks; i++) {
      final start = i * chunkSize;
      final end = (start + chunkSize).clamp(0, bytes.length);
      final chunk = bytes.sublist(start, end);
      final uri = _u('/upload', {
        'chunked': 'true',
        'uploadChannel': uploadChannel,
        if (channelName.isNotEmpty) 'channelName': channelName,
        'uploadId': uploadId,
        'chunkIndex': '$i',
        'totalChunks': '$totalChunks',
        'fileName': fileName,
      });
      final req = http.MultipartRequest('POST', uri)
        ..headers.addAll(_headers)
        ..files.add(http.MultipartFile.fromBytes('file', chunk,
            filename: fileName));
      final streamed = await _http.send(req);
      await streamed.stream.bytesToString();
      if (streamed.statusCode != 200) {
        throw HttpException('Chunk $i failed (${streamed.statusCode})');
      }
      onChunk?.call(i + 1, totalChunks);
    }
    // merge
    final mergeRes = await _http.post(
      _u('/upload', {
        'chunked': 'true',
        'merge': 'true',
        'uploadChannel': uploadChannel,
        if (channelName.isNotEmpty) 'channelName': channelName,
        'uploadId': uploadId,
        'totalChunks': '$totalChunks',
        'fileName': fileName,
      }),
      headers: _headers,
    );
    if (mergeRes.statusCode != 200) {
      throw HttpException('Chunk merge failed: ${mergeRes.body}');
    }
    return (jsonDecode(mergeRes.body)['src'] ?? '').toString();
  }

  // ---------- Files ----------

  /// GET /api/manage/list
  Future<List<ImgBedFile>> listFiles({
    int start = 0,
    int count = 50,
    String dir = '',
    String search = '',
    String channel = '',
    String channelName = '',
    String fileType = '', // image | video | audio | other
    String listType = '',
    bool recursive = false,
  }) async {
    final res = await _http.get(
      _u('/api/manage/list', {
        'start': '$start',
        'count': '$count',
        if (dir.isNotEmpty) 'dir': dir,
        if (search.isNotEmpty) 'search': search,
        if (channel.isNotEmpty) 'channel': channel,
        if (channelName.isNotEmpty) 'channelName': channelName,
        if (fileType.isNotEmpty) 'fileType': fileType,
        if (listType.isNotEmpty) 'listType': listType,
        'recursive': '$recursive',
      }),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw HttpException('List failed (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final items = (data is Map ? (data['files'] ?? data['data'] ?? []) : data)
        as List;
    return items
        .map((e) => ImgBedFile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /api/public/list — public gallery (no admin session needed).
  Future<List<ImgBedFile>> publicList({String dir = '', String search = ''}) async {
    final res = await _http.get(_u('/api/public/list', {
      if (dir.isNotEmpty) 'dir': dir,
      if (search.isNotEmpty) 'search': search,
    }));
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final items = (data is Map ? (data['files'] ?? []) : data) as List;
    return items
        .map((e) => ImgBedFile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /api/directoryTree
  Future<List<String>> directoryTree() async {
    final res = await _http.get(_u('/api/directoryTree'), headers: _headers);
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    return ((data is Map ? (data['dirs'] ?? data['tree'] ?? []) : data) as List)
        .map((e) => e.toString())
        .toList();
  }

  String fileUrl(String fileId) => '$baseUrl/file/$fileId';

  /// DELETE /api/manage/delete/<id>
  Future<void> deleteFile(String fileId, {String folder = ''}) async {
    final res = await _http.delete(
      _u('/api/manage/delete/$fileId',
          {if (folder.isNotEmpty) 'folder': folder}),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw HttpException('Delete failed (${res.statusCode}): ${res.body}');
    }
  }

  /// POST /api/manage/delete/batch
  Future<void> deleteBatch(List<String> ids) async {
    final res = await _http.post(
      _u('/api/manage/delete/batch'),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'ids': ids}),
    );
    if (res.statusCode != 200) {
      throw HttpException('Batch delete failed: ${res.body}');
    }
  }

  Future<void> renameFile(String fileId, String newName) async {
    final res = await _http.post(
      _u('/api/manage/rename/$fileId'),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'newName': newName}),
    );
    if (res.statusCode != 200) {
      throw HttpException('Rename failed: ${res.body}');
    }
  }

  Future<void> moveFile(String fileId, String dist, {String folder = ''}) async {
    final res = await _http.post(
      _u('/api/manage/move/$fileId',
          {'dist': dist, if (folder.isNotEmpty) 'folder': folder}),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw HttpException('Move failed: ${res.body}');
    }
  }

  /// POST /api/manage/block/<id> / white/<id>
  Future<void> setListType(String fileId, {required bool blocked}) async {
    final res = await _http.post(
      _u('/api/manage/${blocked ? 'block' : 'white'}/$fileId'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw HttpException('Block/white failed: ${res.body}');
    }
  }

  /// GET|POST /api/manage/tags/<id>
  Future<List<String>> getTags(String fileId) async {
    final res = await _http.get(_u('/api/manage/tags/$fileId'), headers: _headers);
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    return ((data is Map ? (data['tags'] ?? []) : data) as List)
        .map((e) => e.toString())
        .toList();
  }

  Future<void> setTags(String fileId, List<String> tags) async {
    final res = await _http.post(
      _u('/api/manage/tags/$fileId'),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'tags': tags}),
    );
    if (res.statusCode != 200) {
      throw HttpException('Set tags failed: ${res.body}');
    }
  }

  /// PATCH /api/manage/metadata/<id>
  Future<void> updateMetadata(String fileId, Map<String, dynamic> fields) async {
    final res = await _http.patch(
      _u('/api/manage/metadata/$fileId'),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(fields),
    );
    if (res.statusCode != 200) {
      throw HttpException('Metadata update failed: ${res.body}');
    }
  }

  // ---------- Channels / settings ----------

  Future<List<UploadChannel>> listChannels({bool includeDisabled = true}) async {
    final res = await _http.get(
      _u('/api/channels', {'includeDisabled': '$includeDisabled'}),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final items = (data is Map ? (data['channels'] ?? data['data'] ?? []) : data) as List;
    return items
        .map((e) => UploadChannel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> getSysConfig(String section) async {
    final res = await _http.get(
      _u('/api/manage/sysConfig/$section'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw HttpException('Get $section failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Sections: upload, page, security, ai, others.
  /// For security: empty adminPassword = keep existing; `_clear: true`
  /// clears the admin password + username.
  Future<Map<String, dynamic>> saveSysConfig(
      String section, Map<String, dynamic> config) async {
    final res = await _http.post(
      _u('/api/manage/sysConfig/$section'),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(config),
    );
    if (res.statusCode != 200) {
      throw HttpException('Save $section failed: ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getQuota() async {
    final res = await _http.get(_u('/api/manage/quota'), headers: _headers);
    if (res.statusCode != 200) return {};
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// GET /random — random image/video URL.
  String randomUrl({String content = 'image', String dir = ''}) =>
      '$baseUrl/random?content=$content${dir.isNotEmpty ? '&dir=$dir' : ''}';

  void dispose() => _http.close();
}
