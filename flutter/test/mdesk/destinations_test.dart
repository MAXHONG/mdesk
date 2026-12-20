import 'dart:convert';
import '../../lib/mdesk/destinations.dart';

void check(bool value) {
  if (!value) throw StateError('Unexpected destination');
}

void main() {
  final key = base64.encode(List.filled(32, 251));
  final server = MDeskServer('Example.Test:23116', key, 'Lab');
  final p = MDeskDestinations();
  p.servers[server.host] = server;
  const id = '123 456 780';
  check(p.resolve(id) == '123456780');
  p.select(server.host);
  check(p.resolve(id) == '123456780@example.test:23116?key=$key');
  check(p.resolve('$id/r') == '123456780/r@example.test:23116?key=$key');
  check(p.resolve('192.0.2.1:21118') == '192.0.2.1:21118');
  check(p.resolve('100.72.0.8') == '100.72.0.8');
  check(p.resolve('office.example.ts.net') == 'office.example.ts.net:21118');
  check(p.resolve('office.example.ts.net:31234') == 'office.example.ts.net:31234');
  check(p.resolve('123456780@example.ts.net') == '123456780@example.ts.net');
  check(p.resolve('123456780@public') == '123456780@public');
  p.remember(id);
  final saved = MDeskDestinations(p.encode());
  check(saved.selected(id) == server.host);
  check(saved.resolve('123456781') == '123456781');
  saved.select('public');
  check(saved.resolve(id) == '123456780@public');
  saved.remember(id);
  check(MDeskDestinations(saved.encode()).selected(id) == 'public');
  saved.select('');
  saved.remember(id);
  check(saved.resolve(id) == '123456780');
  p.remove(server.host);
  check(p.resolve(id) == '123456780');
  check(MDeskDestinations('bad json').servers.isEmpty);
  check(MDeskServer('[::1]', key).host == '[::1]:21116');
  for (final host in [
    'public',
    'https://host',
    'example.test@public',
    'host?key=x',
    'x:0',
    'x:65536',
    'a b',
    'host/path',
    'name..test'
  ]) {
    try {
      MDeskServer(host, key);
      throw StateError('Accepted invalid host');
    } on FormatException {/* expected */}
  }
  for (final badKey in ['', 'not-a-key', '$key&secret=1']) {
    try {
      MDeskServer('test.example', badKey);
      throw StateError('Accepted invalid key');
    } on FormatException {/* expected */}
  }
  print('MDesk destination selection and persistence passed');
}
