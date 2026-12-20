import 'dart:convert';

/// Outgoing connections only. Never rewrite this device's own ID/relay or keys.
class MDeskServer {
  final String host;
  final String publicKey;
  final String name;
  const MDeskServer._(this.host, this.publicKey, this.name);

  factory MDeskServer(String endpoint, String key, [String label = '']) {
    final address = endpoint.trim().toLowerCase();
    final match = RegExp(r'^([a-z0-9.-]+|\[[0-9a-f:]+\])(?::([0-9]{1,5}))?$')
        .firstMatch(address);
    if (match == null) throw const FormatException('host');
    final host = match[1]!;
    final port = int.parse(match[2] ?? '21116');
    if (host == 'public' || host.length > 253 || port < 1 || port > 65535) {
      throw const FormatException('host');
    }
    if (host.startsWith('[')) {
      Uri.parseIPv6Address(host.substring(1, host.length - 1));
    } else if (host.split('.').any((s) =>
        s.isEmpty || s.length > 63 || s.startsWith('-') || s.endsWith('-'))) {
      throw const FormatException('host');
    }
    final value = key.trim();
    if (!RegExp(r'^[A-Za-z0-9+/]{43}=$').hasMatch(value) ||
        base64.decode(value).length != 32) {
      throw const FormatException('key');
    }
    final name = label.trim();
    if (name.length > 48 || name.contains(RegExp(r'[\x00-\x1f]'))) {
      throw const FormatException('name');
    }
    return MDeskServer._('$host:$port', value, name);
  }

  String get title => name.isEmpty ? host : name;
  Map<String, String> toJson() =>
      {'host': host, 'key': publicKey, 'name': name};
}

class MDeskDestinations {
  static const storageKey = 'mdesk-destinations-v1';
  static const primary = '';
  static const community = 'public';

  final servers = <String, MDeskServer>{};
  final _remembered = <String, String>{};
  String? _manual;

  MDeskDestinations([String data = '']) {
    if (data.isEmpty) return;
    try {
      final obj = jsonDecode(data);
      if (obj is! Map || obj['version'] != 1) return;
      final entries = obj['servers'];
      if (entries is List) {
        for (final item in entries) {
          if (item is! Map ||
              item['host'] is! String ||
              item['key'] is! String ||
              item['name'] is! String) continue;
          try {
            final server = MDeskServer(item['host'], item['key'], item['name']);
            servers[server.host] = server;
          } on FormatException {
            // A malformed preference must never become a connection target.
          }
        }
      }
      final recent = obj['recent'];
      if (recent is Map) {
        for (final item in recent.entries) {
          if (item.key is String &&
              item.value is String &&
              _numeric.hasMatch(item.key) &&
              _known(item.value)) {
            _remembered[item.key] = item.value;
          }
        }
      }
    } on FormatException {
      // A corrupt or obsolete preferences file must not block startup.
    }
  }

  static final _numeric = RegExp(r'^[0-9]{6,16}$');
  static final _peer = RegExp(r'^[A-Za-z0-9_-]+(?:/r)?$');
  static final _magicDns = RegExp(
      r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.){2,}ts\.net$',
      caseSensitive: false);
  bool _known(String id) =>
      id == primary || id == community || servers.containsKey(id);

  static String shortId(String input) =>
      input.replaceAll(RegExp(r'\s'), '').split('@').first;
  static String _identity(String input) =>
      shortId(input).replaceFirst(RegExp(r'/r$'), '');

  String selected(String input) {
    if (input.contains('@')) return input.split('@').last.split('?').first;
    return _manual ?? _remembered[_identity(input)] ?? primary;
  }

  void select(String profile) {
    if (!_known(profile)) throw const FormatException('server');
    _manual = profile;
  }

  void remove(String profile) {
    servers.remove(profile);
    _remembered.removeWhere((_, host) => host == profile);
    if (_manual == profile) _manual = null;
  }

  /// Resolve once, locally. No online probes, retries on other hosts or
  /// changes to direct IP destinations. User-supplied full addresses win.
  String resolve(String input) {
    final id = input.replaceAll(RegExp(r'\s'), '');
    if (id.length <= 253 && _magicDns.hasMatch(id)) return '$id:21118';
    if (id.isEmpty || id.contains('@') || !_peer.hasMatch(id)) return id;
    final profile = selected(id);
    if (profile == primary) return id;
    if (profile == community) return '$id@public';
    final server = servers[profile];
    if (server == null) throw const FormatException('server');
    return '$id@${server.host}?key=${server.publicKey}';
  }

  void remember(String input) {
    final id = _identity(input);
    final profile = selected(input);
    if (!_numeric.hasMatch(id) || !_known(profile)) return;
    _remembered.remove(id);
    if (profile != primary) _remembered[id] = profile;
    while (_remembered.length > 100) {
      _remembered.remove(_remembered.keys.first);
    }
    _manual = null;
  }

  String encode() => jsonEncode({
        'version': 1,
        'servers': servers.values.toList(),
        'recent': _remembered
      });
}
