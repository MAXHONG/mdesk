import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/main.dart';
import 'package:flutter_hbb/common.dart';

enum SystemWindowTheme { light, dark }

/// The platform channel for RustDesk.
class RdPlatformChannel {
  RdPlatformChannel._();

  static final RdPlatformChannel _windowUtil = RdPlatformChannel._();

  static RdPlatformChannel get instance => _windowUtil;

  final MethodChannel _hostMethodChannel =
      MethodChannel("org.rustdesk.rustdesk/host");

  bool _hasMenuBarItem = false;
  bool get hasMenuBarItem => _hasMenuBarItem;

  Future<void> installMacMenu() async {
    const menu = MethodChannel('com.8aai.mdesk/menu');
    menu.setMethodCallHandler((call) async {
      if (call.method == 'show') await windowOnTop(null);
    });
    try {
      final mark = await rootBundle.load('assets/mdesk_tray.png');
      _hasMenuBarItem = await menu.invokeMethod<bool>('install', {
            'icon': mark.buffer.asUint8List(mark.offsetInBytes, mark.lengthInBytes),
            'open': translate('Open'),
            'quit': translate('Quit'),
          }) ??
          false;
    } catch (e) {
      debugPrint('MDesk menu unavailable: $e');
    }
  }

  /// Bump the position of the mouse cursor, if applicable
  Future<bool> bumpMouse({required int dx, required int dy}) async {
    // No debug output; this call is too chatty.

    bool? result = await _hostMethodChannel
      .invokeMethod("bumpMouse", {"dx": dx, "dy": dy});

    return result ?? false;
  }

  /// Change the theme of the system window
  Future<void> changeSystemWindowTheme(SystemWindowTheme theme) {
    assert(isMacOS);
    if (kDebugMode) {
      print(
          "[Window ${kWindowId ?? 'Main'}] change system window theme to ${theme.name}");
    }
    return _hostMethodChannel
        .invokeMethod("setWindowTheme", {"themeName": theme.name});
  }

  /// Terminate .app manually.
  Future<void> terminate() {
    assert(isMacOS);
    return _hostMethodChannel.invokeMethod("terminate");
  }
}
