import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

const _scopes = ['https://www.googleapis.com/auth/drive.appdata'];
const _fileName = 'minipocket_backup.json';

/// Google sign-in plus a single backup file in the app's private Drive folder.
class CloudService {
  bool _inited = false;
  String serverClientId = '';
  GoogleSignInAccount? user;
  bool allowUi = false;

  Future<void> _init() async {
    if (_inited) return;
    await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    _inited = true;
  }

  /// Restores a previous session without any UI. Returns null if none.
  Future<String?> silent() async {
    await _init();
    final a = await GoogleSignIn.instance.attemptLightweightAuthentication();
    user = a;
    return a?.email;
  }

  Future<String> signIn() async {
    await _init();
    user = await GoogleSignIn.instance.authenticate();
    await _token();
    return user!.email;
  }

  Future<void> signOut() async {
    await _init();
    await GoogleSignIn.instance.signOut();
    user = null;
  }

  Future<String> _token() async {
    await _init();
    var a = await (user?.authorizationClient ?? GoogleSignIn.instance.authorizationClient).authorizationForScopes(_scopes);
    if (a == null) {
      if (!allowUi) throw StateError('needs-auth');
      user ??= await GoogleSignIn.instance.attemptLightweightAuthentication() ?? await GoogleSignIn.instance.authenticate();
      a = await user!.authorizationClient.authorizeScopes(_scopes);
    }
    return a.accessToken;
  }

  Future<Map<String, String>> _headers() async => {'Authorization': 'Bearer ${await _token()}'};

  Future<String?> _findId() async {
    final r = await http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'spaces': 'appDataFolder',
        'q': "name='$_fileName'",
        'fields': 'files(id,modifiedTime)',
      }),
      headers: await _headers(),
    );
    if (r.statusCode != 200) throw Exception('Drive ${r.statusCode}');
    final files = (jsonDecode(r.body)['files'] as List);
    return files.isEmpty ? null : files.first['id'] as String;
  }

  Future<bool> hasBackup() async => await _findId() != null;

  Future<void> upload(String json) async {
    final id = await _findId();
    final boundary = 'mp${DateTime.now().microsecondsSinceEpoch}';
    final meta = id == null
        ? jsonEncode({'name': _fileName, 'parents': ['appDataFolder']})
        : jsonEncode({'name': _fileName});
    final body = '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$json\r\n--$boundary--';
    final uri = id == null
        ? Uri.https('www.googleapis.com', '/upload/drive/v3/files', {'uploadType': 'multipart'})
        : Uri.https('www.googleapis.com', '/upload/drive/v3/files/$id', {'uploadType': 'multipart'});
    final h = {...await _headers(), 'Content-Type': 'multipart/related; boundary=$boundary'};
    final r = id == null
        ? await http.post(uri, headers: h, body: utf8.encode(body))
        : await http.patch(uri, headers: h, body: utf8.encode(body));
    if (r.statusCode != 200) throw Exception('Drive upload ${r.statusCode}');
  }

  Future<String?> download() async {
    final id = await _findId();
    if (id == null) return null;
    final r = await http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files/$id', {'alt': 'media'}),
      headers: await _headers(),
    );
    if (r.statusCode != 200) throw Exception('Drive download ${r.statusCode}');
    return utf8.decode(r.bodyBytes);
  }
}
