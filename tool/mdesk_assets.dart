// MDesk application artwork, generated from geometry in a clean build checkout.
// Runs with the bundled Dart SDK. No fonts or downloaded graphic assets.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter/lib/mdesk/destinations.dart';

List<int> _u32(int n, [Endian order = Endian.big]) =>
    (ByteData(4)..setUint32(0, n, order)).buffer.asUint8List();

final _crc = List<int>.generate(256, (int n) {
  for (int i = 0; i < 8; i++) {
    n = (n.isOdd ? 0xedb88320 : 0) ^ (n >> 1);
  }
  return n;
});
List<int> _chunk(String tag, List<int> data) {
  final payload = [...ascii.encode(tag), ...data];
  int crc = 0xffffffff;
  for (final b in payload) {
    crc = _crc[(crc ^ b) & 255] ^ (crc >> 8);
  }
  return [..._u32(data.length), ...payload, ..._u32(crc ^ 0xffffffff)];
}

const _navy = 0x102155;
const _mint = 0x67f9d5;
const _white = 0xffffff;
int _color(double x, double y, bool rounded, bool foreground) {
  if (rounded) {
    final a = math.max(0.0, x.abs() - 0.56);
    final b = math.max(0.0, y.abs() - 0.56);
    if (a * a + b * b > 0.32 * 0.32) return -1;
  }
  if (foreground) {
    x *= 1.15;
    y *= 1.15;
  }
  // Folded M with a horizon beneath it. Coordinates are relative to centre.
  final u = x.abs();
  if (u < .535 &&
      y >= -.398 &&
      y < .285 &&
      (u >= .348 || ((u + y) >= -.042 && (u + y) < .212))) {
    return x > 0 ? _mint : _white;
  }
  if (u < .30 && y >= .385 && y < .487) return _mint;
  if (foreground) return -1;
  final t = (.52 - .21 * x - .27 * y).clamp(0.0, 1.0);
  return _navy +
      ((t * 17).round() << 16) +
      ((t * 60).round() << 8) +
      (t * 134).round();
}

final _cache = <String, List<int>>{};
List<int> png(int n,
    {bool rounded = false, bool foreground = false, bool tray = false}) {
  return _cache.putIfAbsent('$n-$rounded-$foreground-$tray', () {
    final alpha = rounded || foreground;
    final row = n * (alpha ? 4 : 3) + 1;
    final raw = Uint8List(n * row);
    final samples = n < 192 ? 4 : 2;
    final scale = tray ? .55 : 1.0;
    for (int j = 0; j < n; j++) {
      int ptr = j * row + 1;
      for (int i = 0; i < n; i++) {
        int r = 0, g = 0, b = 0, a = 0;
        for (int sy = 0; sy < samples; sy++) {
          for (int sx = 0; sx < samples; sx++) {
            final c = _color(
                (2 * (i + (sx + .5) / samples) / n - 1) * scale,
                (2 * (j + (sy + .5) / samples) / n - 1) * scale,
                rounded,
                foreground);
            if (c < 0) continue;
            r += c >> 16;
            g += (c >> 8) & 255;
            b += c & 255;
            a++;
          }
        }
        int count = a == 0 ? 1 : a;
        raw[ptr++] = r ~/ count;
        raw[ptr++] = g ~/ count;
        raw[ptr++] = b ~/ count;
        if (alpha) raw[ptr++] = 255 * a ~/ (samples * samples);
      }
    }
    return [
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      ..._chunk('IHDR', [..._u32(n), ..._u32(n), 8, alpha ? 6 : 2, 0, 0, 0]),
      ..._chunk('IDAT', zlib.encode(raw)),
      ..._chunk('IEND', [])
    ];
  });
}

void save(String path, List<int> bytes) {
  final f = File(path);
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(bytes);
}

void main() {
  final env = Platform.environment;
  final host = env['MDESK_ID_SERVER'] ?? '';
  final key = env['MDESK_SERVER_PUBLIC_KEY'] ?? '';
  final relay = env['MDESK_RELAY_SERVER'] ?? '';
  final mode = env['MDESK_TRANSPORT'] ?? '';
  if ([host, key, relay, mode].any((s) => s.isNotEmpty)) {
    MDeskServer(host, key);
    if (relay.isNotEmpty) MDeskServer(relay, key);
    if (!['', 'udp', 'tcp'].contains(mode)) throw FormatException('transport');
  }
  save('flutter/assets/mdesk.png', png(256, rounded: true));
  if (Platform.isMacOS) {
    final mark = png(36, foreground: true, tray: true);
    save('flutter/assets/mdesk_tray.png', mark);
    save('res/mac-tray-dark-x2.png', mark);
  }
  final icns = <int>[];
  for (final e in {
    'icp4': 16,
    'icp5': 32,
    'icp6': 64,
    'ic07': 128,
    'ic08': 256,
    'ic09': 512,
    'ic10': 1024,
    'ic11': 32,
    'ic12': 64,
    'ic13': 256,
    'ic14': 512
  }.entries) {
    final b = png(e.value, rounded: true);
    icns.addAll([...ascii.encode(e.key), ..._u32(b.length + 8), ...b]);
  }
  save('flutter/macos/Runner/AppIcon.icns',
      [...ascii.encode('icns'), ..._u32(icns.length + 8), ...icns]);
  const sizes = [16, 24, 32, 48, 64, 128, 256];
  final entries = <int>[0, 0, 1, 0, sizes.length, 0];
  final contents = <int>[];
  for (final n in sizes) {
    final b = png(n, rounded: true);
    entries.addAll([
      n & 255,
      n & 255,
      0,
      0,
      1,
      0,
      32,
      0,
      ..._u32(b.length, Endian.little),
      ..._u32(6 + sizes.length * 16 + contents.length, Endian.little)
    ]);
    contents.addAll(b);
  }
  save('flutter/windows/runner/resources/app_icon.ico',
      [...entries, ...contents]);
  const dir = 'flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset';
  final manifest = jsonDecode(File('$dir/Contents.json').readAsStringSync());
  for (final item in manifest['images']) {
    if (item['filename'] == null) continue;
    final n =
        (double.parse(item['size'].split('x')[0]) * int.parse(item['scale'][0]))
            .round();
    save('$dir/${item["filename"]}', png(n));
  }
  const res = 'flutter/android/app/src/main/res';
  for (final e in {
    'mdpi': 1.0,
    'hdpi': 1.5,
    'xhdpi': 2.0,
    'xxhdpi': 3.0,
    'xxxhdpi': 4.0
  }.entries) {
    final name = '$res/mipmap-${e.key}/ic_launcher';
    save('$name.png', png((48 * e.value).round(), rounded: true));
    save('${name}_round.png', png((48 * e.value).round(), rounded: true));
    save('${name}_foreground.png',
        png((108 * e.value).round(), foreground: true));
  }
  File('$res/values/ic_launcher_background.xml').writeAsStringSync(
      '<resources><color name="ic_launcher_background">#1B398D</color></resources>\n');
  print('Generated MDesk 1.0 icons for five native platforms.');
}
