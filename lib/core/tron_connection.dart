import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TronConnection {
  static const defaults = TronConnection();
  final String nodeUrl, historyUrl, apiKey;
  const TronConnection({
    this.nodeUrl = 'https://api.trongrid.io',
    this.historyUrl = 'https://api.trongrid.io',
    this.apiKey = '',
  });
  static String validateUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    final local = uri?.host == 'localhost' || uri?.host == '127.0.0.1';
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && !(local && uri.scheme == 'http')) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('请输入 HTTPS 服务地址（本机节点可使用 HTTP），不要包含查询参数');
    }
    return uri.toString().replaceFirst(RegExp(r'/+$'), '');
  }

  factory TronConnection.validated(
    String nodeUrl,
    String historyUrl,
    String key,
  ) {
    if (key.contains('\n') || key.contains('\r')) {
      throw const FormatException('API Key 格式无效');
    }
    return TronConnection(
      nodeUrl: validateUrl(nodeUrl),
      historyUrl: validateUrl(historyUrl),
      apiKey: key.trim(),
    );
  }
}

/// Endpoint configuration and credentials stay in the local macOS Keychain.
class TronConnectionStore {
  static final instance = TronConnectionStore();
  static const storageKey = 'linkwallet.tron.connection.v1';
  final FlutterSecureStorage storage;
  TronConnection current = TronConnection.defaults;
  String? error;
  TronConnectionStore({FlutterSecureStorage? storage})
    : storage =
          storage ??
          const FlutterSecureStorage(
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          );
  Future<void> load() async {
    try {
      final value = await storage.read(key: storageKey);
      if (value != null) {
        final json = jsonDecode(value) as Map;
        current = TronConnection.validated(
          json['nodeUrl'] as String,
          json['historyUrl'] as String,
          json['apiKey'] as String,
        );
      }
      error = null;
    } catch (_) {
      error = 'TRON 查询配置读取失败，请在设置中重新保存';
    }
  }

  Future<void> save(TronConnection connection) async {
    await storage.write(
      key: storageKey,
      value: jsonEncode({
        'nodeUrl': connection.nodeUrl,
        'historyUrl': connection.historyUrl,
        'apiKey': connection.apiKey,
      }),
    );
    current = connection;
    error = null;
  }
}
